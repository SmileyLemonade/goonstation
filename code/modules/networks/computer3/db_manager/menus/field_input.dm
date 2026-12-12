/datum/db_manager_menu/field_input
	add_to_user_journey = FALSE
	var/datum/db_record/record = null
	VAR_PRIVATE/key = null
	VAR_PRIVATE/database_id = null
	VAR_PRIVATE/datum/record_field/field = null

/datum/db_manager_menu/field_input/load(datum/db_record/record, key, database_id = null)
	src.key = key
	src.record = record
	src.database_id = database_id
	src.field = src.record.get_field_datum(src.key)

	src.parent.print_text({"\
		<b>Editing [src.record.to_display_string()]</b><br>\
		<b>Field:</b>  [src.field.name]<br>\
		<b>Value:</b>  [src.field.get_display_value()]<br>\
	"})

	src.field.input_load(src)

/datum/db_manager_menu/field_input/unload()
	src.record = null
	src.database_id = null
	src.field = null

/datum/db_manager_menu/field_input/input_text(text)
	var/target_display = src.record.to_display_string()
	var/old_value = src.field.get_value()
	var/old_display = "[src.field.get_display_value()]"

	if (src.field.input_text(src, text))
		if (src.field.get_value() != old_value)
			src.parent.log_audit_action(
				action = AUDIT_ACTION_EDIT,
				database = src.database_id || "Record",
				target = target_display,
				field = src.field.name,
				old_value = old_display,
				new_value = "[src.field.get_display_value()]",
			)
		src.parent.previous_menu()
