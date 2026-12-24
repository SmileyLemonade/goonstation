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

	/// Powernet ID for communicating with a mainframe print server.
	VAR_PRIVATE/net_id = null
	/// Linked data terminal on our turf, if any.
	VAR_PRIVATE/obj/machinery/power/data_terminal/link = null
	/// Connected mainframe print server net ID.
	VAR_PRIVATE/server_netid = null
	/// Whether we currently have an active session with a mainframe print server.
	VAR_PRIVATE/print_server_connected = FALSE
	/// Network printer names reported by the print server.
	VAR_PRIVATE/list/known_printers = null
	/// Currently selected network printer name (null = local thermal printer).
	VAR_PRIVATE/selected_printer = null

	VAR_PRIVATE/static/list/actions_by_database = list(
		"General" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE),
		"Security" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE),
		"Ticket" = list(AUDIT_ACTION_CITATION_ISSUE),
		"Fine" = list(AUDIT_ACTION_CITATION_ISSUE, AUDIT_ACTION_CITATION_APPROVE),
		"Arrest Warrant" = list(AUDIT_ACTION_CITATION_ISSUE, AUDIT_ACTION_CITATION_CLOSE),
		"Medical" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE),
		"Bank" = list(AUDIT_ACTION_EDIT, AUDIT_ACTION_CREATE, AUDIT_ACTION_DELETE, AUDIT_ACTION_BONUS_ISSUE),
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

/obj/machinery/computer/audit_console/New()
	. = ..()
	src.known_printers = list()
	src.net_id = global.generate_net_id(src)
	SPAWN(1 SECOND)
		if (!src || src.disposed)
			return
		src.check_data_link()

/obj/machinery/computer/audit_console/disposing()
	src.disconnect_print_server()
	if (src.link && (src.link.master == src))
		src.link.set_master(null)
	src.link = null
	src.known_printers = null
	. = ..()

/// Checks or establishes a link to a powernet data terminal on our turf.
/obj/machinery/computer/audit_console/proc/check_data_link()
	if (istype(src.link) && DATA_TERMINAL_IS_VALID_MASTER(src.link, src.link.master))
		if (src.link.master == src)
			return TRUE
		src.link = null
		return FALSE

	src.link = null
	var/turf/T = get_turf(src)
	var/obj/machinery/power/data_terminal/test_link = locate() in T
	if (test_link && !DATA_TERMINAL_IS_VALID_MASTER(test_link, test_link.master))
		src.link = test_link
		src.link.set_master(src, src.net_id)
		return TRUE

	return FALSE

/// Pings the powernet for a mainframe print server.
/obj/machinery/computer/audit_console/proc/ping_print_server()
	if (src.print_server_connected || !src.check_data_link() || !src.net_id)
		return FALSE

	var/datum/signal/signal = global.get_free_signal()
	signal.source = src
	signal.transmission_method = TRANSMISSION_WIRE
	signal.data["address_1"] = "ping"
	signal.data["sender"] = src.net_id
	src.link.post_signal(src, signal)
	return TRUE

/// Opens a print-service session with a mainframe at `address`.
/obj/machinery/computer/audit_console/proc/connect_print_server(address)
	if (src.print_server_connected || !address || !src.check_data_link() || !src.net_id)
		return FALSE

	var/datum/signal/signal = global.get_free_signal()
	signal.source = src
	signal.transmission_method = TRANSMISSION_WIRE
	signal.data["address_1"] = address
	signal.data["sender"] = src.net_id
	signal.data["command"] = "term_connect"
	signal.data["device"] = "SRV_TERMINAL"

	var/datum/computer/file/record/udat = new()
	udat.fields["userid"] = "audit_console"
	udat.fields["access"] = list2params(src.req_access)
	udat.fields["service"] = "print"
	signal.data_file = udat

	src.link.post_signal(src, signal)
	return TRUE

/// Closes the active print server session, if any.
/obj/machinery/computer/audit_console/proc/disconnect_print_server()
	if (src.server_netid && src.link && src.net_id)
		var/datum/signal/signal = global.get_free_signal()
		signal.source = src
		signal.transmission_method = TRANSMISSION_WIRE
		signal.data["address_1"] = src.server_netid
		signal.data["sender"] = src.net_id
		signal.data["command"] = "term_disconnect"
		src.link.post_signal(src, signal)

	src.print_server_connected = FALSE
	src.server_netid = null
	src.selected_printer = null
	if (islist(src.known_printers))
		src.known_printers.Cut()

/// Sends a message (and optional file) to the connected mainframe print server.
/obj/machinery/computer/audit_console/proc/send_print_server_message(message, datum/computer/file/to_send = null)
	if (!src.print_server_connected || !src.server_netid || !message || !src.check_data_link())
		return FALSE

	var/datum/signal/signal = global.get_free_signal()
	signal.source = src
	signal.transmission_method = TRANSMISSION_WIRE
	signal.data["address_1"] = src.server_netid
	signal.data["sender"] = src.net_id
	signal.data["command"] = "term_message"
	signal.data["data"] = message
	if (to_send)
		signal.data_file = to_send

	src.link.post_signal(src, signal)
	return TRUE

/// Requests an updated list of mounted network printers from the print server.
/obj/machinery/computer/audit_console/proc/refresh_printers()
	return src.send_print_server_message("command=print&args=index")

/obj/machinery/computer/audit_console/receive_signal(datum/signal/signal)
	if ((src.status & (NOPOWER | BROKEN)) || !signal || !src.net_id)
		return
	if (signal.transmission_method != TRANSMISSION_WIRE)
		return

	if (signal.data["address_1"] != src.net_id)
		if ((signal.data["address_1"] == "ping") && signal.data["sender"] && src.link)
			var/datum/signal/pingsignal = global.get_free_signal()
			pingsignal.source = src
			pingsignal.transmission_method = TRANSMISSION_WIRE
			pingsignal.data["address_1"] = signal.data["sender"]
			pingsignal.data["sender"] = src.net_id
			pingsignal.data["netid"] = src.net_id
			pingsignal.data["device"] = "PNET_AUDIT_LOG"
			pingsignal.data["command"] = "ping_reply"
			src.link.post_signal(src, pingsignal)
		return

	var/sender = ckey(signal.data["sender"])
	if (!sender)
		return

	if (!src.print_server_connected)
		if ((signal.data["command"] == "ping_reply") && (signal.data["device"] == "PNET_MAINFRAME") && is_hex(signal.data["sender"]))
			src.connect_print_server(signal.data["sender"])
			return

		if (signal.data["command"] == "term_connect")
			src.server_netid = sender
			src.print_server_connected = TRUE
			if ((signal.data["data"] != "noreply") && src.link)
				var/datum/signal/reply = global.get_free_signal()
				reply.source = src
				reply.transmission_method = TRANSMISSION_WIRE
				reply.data["address_1"] = signal.data["sender"]
				reply.data["sender"] = src.net_id
				reply.data["command"] = "term_connect"
				reply.data["device"] = "SRV_TERMINAL"
				reply.data["data"] = "noreply"
				src.link.post_signal(src, reply)
			src.refresh_printers()
		return

	if (sender != src.server_netid)
		return

	switch (lowertext(signal.data["command"]))
		if ("term_message", "term_file")
			var/list/data = params2list(signal.data["data"])
			if (!data || !data["command"])
				return

			var/list/command_list = splittext(data["command"], "|n")
			var/list_length = length(command_list)
			if (!list_length || (command_list[1] != "print_index"))
				return

			src.known_printers = (list_length > 1) ? command_list.Copy(2) : list()
			if (src.selected_printer && !(src.selected_printer in src.known_printers))
				src.selected_printer = null

		if ("term_disconnect")
			src.print_server_connected = FALSE
			src.server_netid = null
			src.selected_printer = null
			src.known_printers = list()

		if ("term_ping")
			if ((signal.data["data"] == "reply") && src.link)
				var/datum/signal/reply = global.get_free_signal()
				reply.source = src
				reply.transmission_method = TRANSMISSION_WIRE
				reply.data["address_1"] = signal.data["sender"]
				reply.data["sender"] = src.net_id
				reply.data["command"] = "term_ping"
				src.link.post_signal(src, reply)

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
	.["has_data_link"] = src.check_data_link()
	.["print_server_connected"] = src.print_server_connected
	.["known_printers"] = islist(src.known_printers) ? src.known_printers.Copy() : list()
	.["selected_printer"] = src.selected_printer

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

		if ("connect_print_server")
			if (!src.check_data_link())
				boutput(user, SPAN_ALERT("[src] has no powernet data terminal underneath it."))
				return TRUE
			src.ping_print_server()
			return TRUE

		if ("disconnect_print_server")
			src.disconnect_print_server()
			return TRUE

		if ("refresh_printers")
			if (src.print_server_connected)
				src.refresh_printers()
			return TRUE

		if ("select_printer")
			var/requested_printer = params["printer"]
			if (!requested_printer)
				src.selected_printer = null
			else if (src.print_server_connected && (requested_printer in src.known_printers))
				src.selected_printer = requested_printer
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

			if (src.print_server_connected && src.selected_printer && src.server_netid)
				if (src.send_print_server_message("command=print&args=print [src.selected_printer]", entry.build_print_record()))
					boutput(user, SPAN_NOTICE("[src] sends Audit Record #[entry.get_id()] to network printer '[src.selected_printer]'."))
					return TRUE

			var/obj/item/paper/thermal/paper = entry.build_paper_receipt()
			paper.set_loc(get_turf(src))
			playsound(src.loc, 'sound/machines/printer_thermal.ogg', 50, TRUE)
			src.visible_message(SPAN_NOTICE("[src] prints out [paper]."))
			return TRUE

#undef AUDIT_CONSOLE_PAGE_SIZE
#undef AUDIT_CONSOLE_MAX_QUERY_LEN
#undef AUDIT_CONSOLE_PRINT_COOLDOWN
