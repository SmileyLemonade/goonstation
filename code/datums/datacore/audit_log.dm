#define AUDIT_ACTION_EDIT "EDIT"
#define AUDIT_ACTION_CREATE "CREATE"
#define AUDIT_ACTION_DELETE "DELETE"
#define AUDIT_ACTION_CITATION_ISSUE "CITATION_ISSUE"
#define AUDIT_ACTION_CITATION_APPROVE "CITATION_APPROVE"
#define AUDIT_ACTION_CITATION_CLOSE "CITATION_CLOSE"
#define AUDIT_ACTION_BUDGET_TRANSFER "BUDGET_TRANSFER"
#define AUDIT_ACTION_PAYROLL_TOGGLE "PAYROLL_TOGGLE"
#define AUDIT_ACTION_BONUS_ISSUE "BONUS_ISSUE"

/// Separates the source and destination budgets in the target of an AUDIT_ACTION_BUDGET_TRANSFER entry.
#define AUDIT_TRANSFER_SEPARATOR " -> "

/// Rows longer than this many characters print their value below the label instead of beside it.
#define AUDIT_RECEIPT_ROW_LENGTH 46

/// Returns the active station audit log storage.
/// Centralized here so storage can be relocated out of `global.data_core` in the future.
/proc/get_audit_log()
	RETURN_TYPE(/datum/audit_log)
	return global.data_core?.audit_log

/// An immutable, append-only entry representing a single database modification.
/datum/audit_log_entry
	/// Sequential numeric ID of this entry.
	VAR_PRIVATE/id = 0
	/// In-character ISO-8601 timestamp when the action was recorded.
	VAR_PRIVATE/timestamp = null
	/// Short HH:MM:SS display time extracted from `timestamp`.
	VAR_PRIVATE/display_time = null
	/// Name of the application that performed the action (e.g. SecMate, MedTrak, BankBoss).
	VAR_PRIVATE/app = null
	/// Action category constant (AUDIT_ACTION_*).
	VAR_PRIVATE/action = null
	/// Registered ID name (or AIUSR) logged into the terminal.
	VAR_PRIVATE/actor = null
	/// Assignment of the logged-in ID (or Station AI).
	VAR_PRIVATE/actor_job = null
	/// Name of the terminal where the action occurred.
	VAR_PRIVATE/terminal_name = null
	/// Area name where the terminal is located.
	VAR_PRIVATE/location = null
	/// Target database or record section name (e.g. Security, Medical, Bank, Fine).
	VAR_PRIVATE/database = null
	/// Short display string of the affected record or target.
	VAR_PRIVATE/target = null
	/// Optional display name of the modified field.
	VAR_PRIVATE/field = null
	/// Optional previous value before the edit.
	VAR_PRIVATE/old_value = null
	/// Optional new value after the edit.
	VAR_PRIVATE/new_value = null
	/// Optional display string of the money involved.
	VAR_PRIVATE/amount = null
	/// Optional reason (or resolution) entered by the user.
	VAR_PRIVATE/reason = null
	/// Optional additional human-readable details.
	VAR_PRIVATE/details = null

/datum/audit_log_entry/New(
	id,
	app,
	action,
	actor,
	actor_job,
	terminal_name,
	location,
	database,
	target,
	field = null,
	old_value = null,
	new_value = null,
	amount = null,
	reason = null,
	details = null,
)
	. = ..()
	src.id = id
	src.timestamp = global.toIso8601InCharacter(world.timeofday)
	src.display_time = copytext(src.timestamp, 12, 20)
	src.app = app || "Unknown"
	src.action = action || AUDIT_ACTION_EDIT
	src.actor = actor || "Unknown"
	src.actor_job = actor_job || "Unknown"
	src.terminal_name = terminal_name || "Unknown Terminal"
	src.location = location || "Unknown"
	src.database = database || "Unknown"
	src.target = target || "Unknown"
	src.field = field
	src.old_value = old_value
	src.new_value = new_value
	src.amount = amount
	src.reason = reason
	src.details = details

/// Returns the sequential ID of this entry.
/datum/audit_log_entry/proc/get_id()
	SHOULD_NOT_OVERRIDE(TRUE)
	return src.id

/// Returns the app name of this entry.
/datum/audit_log_entry/proc/get_app()
	SHOULD_NOT_OVERRIDE(TRUE)
	return src.app

/// Returns the database name of this entry.
/datum/audit_log_entry/proc/get_database()
	SHOULD_NOT_OVERRIDE(TRUE)
	return src.database

/// Returns the action type of this entry.
/datum/audit_log_entry/proc/get_action()
	SHOULD_NOT_OVERRIDE(TRUE)
	return src.action

/// Returns TRUE if any searchable field of this entry contains `query` (case-insensitive).
/datum/audit_log_entry/proc/matches_query(query)
	if (!query)
		return TRUE

	if (findtext(src.actor, query) \
		|| findtext(src.actor_job, query) \
		|| findtext(src.target, query) \
		|| findtext(src.database, query) \
		|| findtext(src.location, query) \
		|| findtext(src.terminal_name, query) \
	)
		return TRUE

	if (src.field && findtext(src.field, query))
		return TRUE

	if (src.old_value && findtext(src.old_value, query))
		return TRUE

	if (src.new_value && findtext(src.new_value, query))
		return TRUE

	if (src.amount && findtext(src.amount, query))
		return TRUE

	if (src.reason && findtext(src.reason, query))
		return TRUE

	if (src.details && findtext(src.details, query))
		return TRUE

	return FALSE

/// Returns a short readable summary of what happened.
/datum/audit_log_entry/proc/get_title()
	switch (src.action)
		if (AUDIT_ACTION_EDIT)
			return "Record edited"
		if (AUDIT_ACTION_CREATE)
			return "Record created"
		if (AUDIT_ACTION_DELETE)
			return "Record deleted"
		if (AUDIT_ACTION_CITATION_ISSUE)
			return "[capitalize(lowertext(src.database))] issued"
		if (AUDIT_ACTION_CITATION_APPROVE)
			return "[capitalize(lowertext(src.database))] approved"
		if (AUDIT_ACTION_CITATION_CLOSE)
			return "[capitalize(lowertext(src.database))] closed"
		if (AUDIT_ACTION_BUDGET_TRANSFER)
			return "Budget transfer"
		if (AUDIT_ACTION_PAYROLL_TOGGLE)
			return (src.new_value == "Suspended") ? "Payroll suspended" : "Payroll resumed"
		if (AUDIT_ACTION_BONUS_ISSUE)
			return "Bonus issued"
	return src.action

/// Returns the label describing what `target` is for this kind of entry.
/datum/audit_log_entry/proc/get_target_label()
	PRIVATE_PROC(TRUE)
	switch (src.action)
		if (AUDIT_ACTION_CITATION_ISSUE, AUDIT_ACTION_CITATION_APPROVE, AUDIT_ACTION_CITATION_CLOSE)
			return "Recipient"
		if (AUDIT_ACTION_BONUS_ISSUE)
			return "Team"
		if (AUDIT_ACTION_PAYROLL_TOGGLE)
			return "Setting"
	return "Record"

/// Returns the ordered label/value rows describing what was changed.
/datum/audit_log_entry/proc/get_detail_rows()
	PRIVATE_PROC(TRUE)
	RETURN_TYPE(/list)
	. = list()
	var/list/budgets = (src.action == AUDIT_ACTION_BUDGET_TRANSFER) ? splittext(src.target, AUDIT_TRANSFER_SEPARATOR) : null
	if (length(budgets) == 2)
		. += list(list("label" = "From", "value" = budgets[1]))
		. += list(list("label" = "To", "value" = budgets[2]))
	else
		. += list(list("label" = src.get_target_label(), "value" = src.target))

	if (src.field)
		. += list(list("label" = "Field", "value" = src.field))
	if (!isnull(src.old_value) || !isnull(src.new_value))
		. += list(list("label" = "Before", "value" = isnull(src.old_value) ? "None" : "[src.old_value]"))
		. += list(list("label" = "After", "value" = isnull(src.new_value) ? "None" : "[src.new_value]"))
	if (src.amount)
		. += list(list("label" = "Amount", "value" = src.amount))
	if (src.reason)
		. += list(list("label" = (src.action == AUDIT_ACTION_CITATION_CLOSE) ? "Resolution" : "Reason", "value" = src.reason))
	if (src.details)
		. += list(list("label" = "Details", "value" = src.details))

/// Returns the ordered label/value rows describing who made the change and where.
/datum/audit_log_entry/proc/get_source_rows()
	PRIVATE_PROC(TRUE)
	RETURN_TYPE(/list)
	return list(
		list("label" = "Logged in as", "value" = src.actor),
		// Unlabelled, as it continues the row above.
		list("label" = "", "value" = src.actor_job),
		list("label" = "Location", "value" = src.location),
		list("label" = "Terminal", "value" = src.terminal_name),
		list("label" = "Program", "value" = src.app),
	)

/// Returns the groups of label/value rows describing this entry.
/// Shared by the console's paper slip and the printed receipt so that both always match.
/datum/audit_log_entry/proc/get_sections()
	RETURN_TYPE(/list)
	return list(
		list(list("label" = "Database", "value" = src.database)),
		src.get_detail_rows(),
		src.get_source_rows(),
	)

/// Serializes this entry into a plain associative list for TGUI.
/datum/audit_log_entry/proc/to_ui_data()
	RETURN_TYPE(/list)
	return list(
		"id" = src.id,
		"timestamp" = src.timestamp,
		"display_time" = src.display_time,
		"app" = src.app,
		"action" = src.action,
		"actor" = src.actor,
		"actor_job" = src.actor_job,
		"terminal_name" = src.terminal_name,
		"location" = src.location,
		"database" = src.database,
		"target" = src.target,
		"field" = src.field,
		"old_value" = src.old_value,
		"new_value" = src.new_value,
		"amount" = src.amount,
		"reason" = src.reason,
		"details" = src.details,
		"title" = src.get_title(),
		"sections" = src.get_sections(),
	)

/// Builds the HTML body for a printed audit receipt.
/datum/audit_log_entry/proc/format_receipt_html()
	var/display_date = copytext(src.timestamp, 1, 11) + " " + src.display_time
	var/divider = "<div style=\"border-top: 1px dashed #262626; margin: 5px 0\"></div>"
	var/list/sections = list()
	for (var/list/rows as anything in src.get_sections())
		var/section = "<table width=\"365px\">"
		for (var/list/row as anything in rows)
			var/value = html_encode("[row["value"]]")
			if (length_char(row["label"]) + length_char("[row["value"]]") > AUDIT_RECEIPT_ROW_LENGTH)
				section += "<tr><td colspan=\"2\">[row["label"]]<br>[value]</td></tr>"
			else
				section += "<tr><td>[row["label"]]</td><td style=\"text-align: right\">[value]</td></tr>"
		sections += "[section]</table>"

	var/barcode_id = "AUD-[global.add_zero(src.id, 6)]"
	return {"\
		<div style="width: 365px; margin: 0 auto">\
		<font face="Monospace" color="262626">\
		<center>\
		<font size="4">NANOTRASEN DATABASE AUDIT RECORD</font><br>\
		<font size="3">[global.station_name]</font><br><br>\
		</center>\
		<table width="365px"><tr><td>Entry #[src.id]</td><td style="text-align: right">[display_date]</td></tr></table>\
		[divider]\
		<div style="padding: 0 3px"><b>[html_encode(src.get_title())]</b></div>\
		[jointext(sections, divider)]\
		[divider]\
		<center>\
		<font size="2">VERIFIED APPEND-ONLY AUDIT EXTRACT</font><br>\
		[global.string_to_barcode(barcode_id, 20, "262626")]\
		</center>\
		</font>\
		</div>\
	"}

/// Formats this entry as an official printed thermal audit printout.
/datum/audit_log_entry/proc/build_paper_receipt()
	RETURN_TYPE(/obj/item/paper/thermal)
	var/obj/item/paper/thermal/paper = new()
	paper.name = "Database Audit Record #[src.id] ([src.app])"
	paper.info = src.format_receipt_html()
	return paper

/// Formats this entry as a computer record file suitable for mainframe network printers.
/datum/audit_log_entry/proc/build_print_record()
	RETURN_TYPE(/datum/computer/file/record)
	var/datum/computer/file/record/print_record = new()
	print_record.fields += "title=Database Audit Record #[src.id] ([src.app])"
	print_record.fields += src.format_receipt_html()
	return print_record


/// Append-only, tamper-proof container for database audit log entries.
/// Exposes no edit, delete, or clear operations.
/datum/audit_log
	/// Ordered list of recorded audit log entries (oldest to newest).
	VAR_PRIVATE/list/datum/audit_log_entry/entries = null
	/// Next sequential entry ID to assign.
	VAR_PRIVATE/next_id = 1

/datum/audit_log/New()
	. = ..()
	src.entries = list()

/datum/audit_log/disposing()
	for (var/datum/audit_log_entry/entry as anything in src.entries)
		qdel(entry)

	src.entries = null
	. = ..()

/// Appends a new immutable audit entry and returns it.
/datum/audit_log/proc/record_entry(
	app,
	action,
	actor,
	actor_job,
	terminal_name,
	location,
	database,
	target,
	field = null,
	old_value = null,
	new_value = null,
	amount = null,
	reason = null,
	details = null,
)
	SHOULD_NOT_OVERRIDE(TRUE)
	RETURN_TYPE(/datum/audit_log_entry)

	var/datum/audit_log_entry/entry = new(
		id = src.next_id++,
		app = app,
		action = action,
		actor = actor,
		actor_job = actor_job,
		terminal_name = terminal_name,
		location = location,
		database = database,
		target = target,
		field = field,
		old_value = old_value,
		new_value = new_value,
		amount = amount,
		reason = reason,
		details = details,
	)
	src.entries += entry
	return entry

/// Returns a new list of matching entries ordered newest-first.
/// Never returns a direct reference to the internal list.
/datum/audit_log/proc/get_entries(database_filter = null, action_filter = null, search_query = null)
	SHOULD_NOT_OVERRIDE(TRUE)
	RETURN_TYPE(/list/datum/audit_log_entry)

	. = list()
	var/total = length(src.entries)
	if (!total)
		return

	for (var/i = total, i >= 1, i--)
		var/datum/audit_log_entry/entry = src.entries[i]
		if (database_filter && (entry.get_database() != database_filter))
			continue
		if (action_filter && (entry.get_action() != action_filter))
			continue
		if (search_query && !entry.matches_query(search_query))
			continue

		. += entry

/// Returns the entry with the given sequential ID, or null if not found.
/datum/audit_log/proc/get_entry_by_id(id)
	SHOULD_NOT_OVERRIDE(TRUE)
	RETURN_TYPE(/datum/audit_log_entry)

	if (!isnum(id) || (id < 1) || (id > length(src.entries)))
		return null

	return src.entries[id]

/// Returns the total number of recorded audit log entries.
/datum/audit_log/proc/get_entry_count()
	SHOULD_NOT_OVERRIDE(TRUE)
	return length(src.entries)
