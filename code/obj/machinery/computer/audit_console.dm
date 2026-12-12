#define AUDIT_CONSOLE_PAGE_SIZE 25
#define AUDIT_CONSOLE_MAX_QUERY_LEN 100
#define AUDIT_CONSOLE_PRINT_COOLDOWN (3 SECONDS)

/// Read-only TGUI console for reviewing append-only Nanotrasen database audit logs.
/obj/machinery/computer/audit_console
	name = "database audit console"
	desc = "A secure read-only console for reviewing Nanotrasen database modification logs."
	icon_state = "datasec"
	circuit_type = /obj/item/circuitboard/audit_console
	req_access = list(access_forensics_lockers)
	light_r = 0.8
	light_g = 0.7
	light_b = 1

	/// Currently active database filter (null for all databases).
	VAR_PRIVATE/filter_database = null
	/// Currently active action filter (null for all actions).
	VAR_PRIVATE/filter_action = null
	/// Currently active free-text search query.
	VAR_PRIVATE/search_query = ""
	/// Current 1-based pagination index.
	VAR_PRIVATE/page = 1

	VAR_PRIVATE/static/list/actions_by_database = list(
		"General" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE),
		"Security" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE),
		"Medical" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE),
		"Bank" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE, AUDIT_ACTION_BONUS_ISSUE),
		"Ticket" = list(AUDIT_ACTION_CITATION_ISSUE),
		"Fine" = list(AUDIT_ACTION_CITATION_ISSUE, AUDIT_ACTION_CITATION_APPROVE),
		"Arrest Warrant" = list(AUDIT_ACTION_CITATION_ISSUE, AUDIT_ACTION_CITATION_CLOSE),
		"Budget" = list(AUDIT_ACTION_BUDGET_TRANSFER, AUDIT_ACTION_PAYROLL_TOGGLE),
	)
	VAR_PRIVATE/static/list/valid_actions = list(
		AUDIT_ACTION_EDIT,
		AUDIT_ACTION_CREATE,
		AUDIT_ACTION_DELETE,
		AUDIT_ACTION_CITATION_ISSUE,
		AUDIT_ACTION_CITATION_APPROVE,
		AUDIT_ACTION_CITATION_CLOSE,
		AUDIT_ACTION_BUDGET_TRANSFER,
		AUDIT_ACTION_PAYROLL_TOGGLE,
		AUDIT_ACTION_BONUS_ISSUE,
	)

/obj/machinery/computer/audit_console/console_upper
	icon = 'icons/obj/computerpanel.dmi'
	icon_state = "securitycomputer1"

/obj/machinery/computer/audit_console/console_lower
	icon = 'icons/obj/computerpanel.dmi'
	icon_state = "securitycomputer2"

/// Returns TRUE if `user` is permitted to read database audit logs.
/obj/machinery/computer/audit_console/proc/can_access_logs(mob/user)
	return src.allowed(user)

/obj/machinery/computer/audit_console/emag_act(mob/user, obj/item/card/emag/used_emag)
	boutput(user, SPAN_ALERT("[src] rejects the cryptographic sequencer; its audit interface is hardware read-only."))
	playsound(src.loc, 'sound/machines/buzz-two.ogg', 50, 1)
	return FALSE

/obj/machinery/computer/audit_console/ui_interact(mob/user, datum/tgui/ui)
	if (src.status & (NOPOWER | BROKEN))
		return

	if (!isobserver(user) && !src.can_access_logs(user))
		if (ui)
			ui.close()
		else
			boutput(user, SPAN_ALERT("Access denied. Forensics access required."))
			playsound(src.loc, 'sound/machines/airlock_deny.ogg', 30, 0)
		return

	ui = tgui_process.try_update_ui(user, src, ui)
	if (!ui)
		ui = new(user, src, "AuditConsole", src.name)
		ui.open()

/obj/machinery/computer/audit_console/ui_static_data(mob/user)
	. = list()
	var/list/databases = list()
	for (var/db_name as anything in src.actions_by_database)
		databases += db_name

	.["databases"] = databases
	.["actions"] = src.valid_actions
	.["actions_by_database"] = src.actions_by_database
	.["page_size"] = AUDIT_CONSOLE_PAGE_SIZE

/obj/machinery/computer/audit_console/ui_data(mob/user)
	. = list()
	var/datum/audit_log/audit_log = global.get_audit_log()
	var/list/datum/audit_log_entry/matching = audit_log ? audit_log.get_entries(src.filter_database, src.filter_action, src.search_query) : list()

	var/filtered_count = length(matching)
	var/total_pages = max(1, ceil(filtered_count / AUDIT_CONSOLE_PAGE_SIZE))
	src.page = clamp(src.page, 1, total_pages)

	var/start_index = ((src.page - 1) * AUDIT_CONSOLE_PAGE_SIZE) + 1
	var/end_index = min(filtered_count, start_index + AUDIT_CONSOLE_PAGE_SIZE - 1)

	var/list/serialized = list()
	if (filtered_count && (start_index <= filtered_count))
		for (var/i in start_index to end_index)
			var/datum/audit_log_entry/entry = matching[i]
			serialized += list(entry.to_ui_data())

	.["entries"] = serialized
	.["total_count"] = audit_log ? audit_log.get_entry_count() : 0
	.["filtered_count"] = filtered_count
	.["page"] = src.page
	.["total_pages"] = total_pages
	.["filter_database"] = src.filter_database
	.["filter_action"] = src.filter_action
	.["search_query"] = src.search_query
	.["print_cooldown"] = GET_COOLDOWN(src, "audit_print")

/obj/machinery/computer/audit_console/ui_act(action, list/params, datum/tgui/ui)
	. = ..()
	if (.)
		return

	var/mob/user = ui.user
	if (!src.can_access_logs(user))
		boutput(user, SPAN_ALERT("Access denied. Forensics access required."))
		playsound(src.loc, 'sound/machines/airlock_deny.ogg', 30, 0)
		return TRUE

	switch (action)
		if ("set_filter")
			if ("database" in params)
				var/requested_db = params["database"]
				src.filter_database = (requested_db in src.actions_by_database) ? requested_db : null

			var/list/allowed_actions = src.filter_database ? src.actions_by_database[src.filter_database] : src.valid_actions
			if ("action" in params)
				var/requested_action = params["action"]
				src.filter_action = (requested_action in allowed_actions) ? requested_action : null
			else if (src.filter_action && !(src.filter_action in allowed_actions))
				src.filter_action = null

			if ("query" in params)
				var/raw_query = istext(params["query"]) ? trimtext(params["query"]) : ""
				src.search_query = copytext(raw_query, 1, AUDIT_CONSOLE_MAX_QUERY_LEN + 1)

			src.page = 1
			return TRUE

		if ("clear_filters")
			src.filter_database = null
			src.filter_action = null
			src.search_query = ""
			src.page = 1
			return TRUE

		if ("set_page")
			var/requested_page = global.text2num_safe(params["page"])
			if (isnum(requested_page))
				src.page = max(1, round(requested_page))
			return TRUE

		if ("refresh")
			return TRUE

		if ("print_entry")
			if (ON_COOLDOWN(src, "audit_print", AUDIT_CONSOLE_PRINT_COOLDOWN))
				boutput(user, SPAN_ALERT("[src]'s printer is still spooling."))
				return TRUE

			var/entry_id = global.text2num_safe(params["id"])
			var/datum/audit_log/audit_log = global.get_audit_log()
			var/datum/audit_log_entry/entry = audit_log?.get_entry_by_id(entry_id)
			if (!istype(entry))
				return TRUE

			var/obj/item/paper/paper = entry.build_paper_receipt()
			paper.set_loc(get_turf(src))
			playsound(src.loc, 'sound/machines/printer_thermal.ogg', 50, TRUE)
			src.visible_message(SPAN_NOTICE("[src] prints out [paper]."))
			return TRUE

#undef AUDIT_CONSOLE_PAGE_SIZE
#undef AUDIT_CONSOLE_MAX_QUERY_LEN
#undef AUDIT_CONSOLE_PRINT_COOLDOWN
