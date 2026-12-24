/datum/unit_test/audit_log
	var/datum/audit_log/log_store = null

/datum/unit_test/audit_log/Run()
	TEST_ASSERT(istype(global.get_audit_log(), /datum/audit_log), "global.get_audit_log() did not return an /datum/audit_log instance.")

	src.log_store = new()

	var/datum/audit_log_entry/first = src.log_store.record_entry(
		app = "SecMate",
		action = AUDIT_ACTION_EDIT,
		actor = "John Doe",
		actor_job = "Security Officer",
		terminal_name = "Security computer",
		location = "Security Wing",
		database = "Security",
		target = "Jane Smith (a1b2c3)",
		field = "Criminal Status",
		old_value = "None",
		new_value = "Arrest",
	)
	var/datum/audit_log_entry/second = src.log_store.record_entry(
		app = "BankBoss",
		action = AUDIT_ACTION_BUDGET_TRANSFER,
		actor = "Alice Bob",
		actor_job = "Head of Personnel",
		terminal_name = "Bank computer",
		location = "Head of Personnel's Office",
		database = "Budget",
		target = "Payroll -> Supply",
		amount = "500cr",
		reason = "Supply shortage",
	)

	TEST_ASSERT_EQUAL(first.get_id(), 1, "First audit entry did not receive sequential ID 1.")
	TEST_ASSERT_EQUAL(second.get_id(), 2, "Second audit entry did not receive sequential ID 2.")
	TEST_ASSERT_EQUAL(src.log_store.get_entry_count(), 2, "Audit log entry count did not match recorded entries.")
	TEST_ASSERT_EQUAL(src.log_store.get_entry_by_id(1), first, "get_entry_by_id(1) did not return first entry.")
	TEST_ASSERT(isnull(src.log_store.get_entry_by_id(99)), "Out-of-bounds get_entry_by_id() should return null.")

	// Verify newest-first ordering and defensive copy (append-only / tamper-proof).
	var/list/datum/audit_log_entry/all_entries = src.log_store.get_entries()
	TEST_ASSERT_EQUAL(length(all_entries), 2, "get_entries() returned wrong count.")
	TEST_ASSERT_EQUAL(all_entries[1], second, "get_entries() should return entries newest-first.")
	all_entries.Cut()
	TEST_ASSERT_EQUAL(src.log_store.get_entry_count(), 2, "Mutating returned list affected internal audit log storage.")

	// Verify filtering by database, action, and search query.
	var/list/datum/audit_log_entry/security_only = src.log_store.get_entries(database_filter = "Security")
	TEST_ASSERT_EQUAL(length(security_only), 1, "Database filter did not narrow results.")
	TEST_ASSERT_EQUAL(security_only[1], first, "Database filter returned wrong entry.")

	var/list/datum/audit_log_entry/transfer_only = src.log_store.get_entries(action_filter = AUDIT_ACTION_BUDGET_TRANSFER)
	TEST_ASSERT_EQUAL(length(transfer_only), 1, "Action filter did not narrow results.")
	TEST_ASSERT_EQUAL(transfer_only[1], second, "Action filter returned wrong entry.")

	var/list/datum/audit_log_entry/query_match = src.log_store.get_entries(search_query = "Jane Smith")
	TEST_ASSERT_EQUAL(length(query_match), 1, "Search query did not match target.")
	TEST_ASSERT_EQUAL(query_match[1], first, "Search query returned wrong entry.")

	query_match = src.log_store.get_entries(search_query = "shortage")
	TEST_ASSERT_EQUAL(length(query_match), 1, "Search query did not match reason.")
	TEST_ASSERT_EQUAL(query_match[1], second, "Reason search returned wrong entry.")

	// Verify the labelled rows shared by the console slip and the printed receipt.
	var/list/expected_rows = list("From" = "Payroll", "To" = "Supply", "Amount" = "500cr", "Reason" = "Supply shortage", "Logged in as" = "Alice Bob", "Location" = "Head of Personnel's Office")
	var/list/actual_rows = list()
	for (var/list/rows as anything in second.get_sections())
		for (var/list/row as anything in rows)
			actual_rows[row["label"]] = row["value"]
	for (var/label in expected_rows)
		TEST_ASSERT_EQUAL(actual_rows[label], expected_rows[label], "Unexpected value for detail row \"[label]\".")
	TEST_ASSERT_EQUAL(first.get_title(), "Record edited", "Edit entry has the wrong title.")
	TEST_ASSERT_EQUAL(second.get_title(), "Budget transfer", "Budget transfer entry has the wrong title.")

	// Verify thermal printout and network print record builders.
	var/obj/item/paper/thermal/receipt = first.build_paper_receipt()
	TEST_ASSERT(istype(receipt, /obj/item/paper/thermal), "build_paper_receipt() should return /obj/item/paper/thermal.")
	TEST_ASSERT(findtext(receipt.info, "Record edited"), "Thermal audit printout should contain the entry title.")
	TEST_ASSERT(receipt.sealed, "Thermal audit printout should be sealed.")
	qdel(receipt)

	var/datum/computer/file/record/print_record = first.build_print_record()
	TEST_ASSERT(istype(print_record, /datum/computer/file/record), "build_print_record() should return /datum/computer/file/record.")
	TEST_ASSERT_EQUAL(length(print_record.fields), 2, "Print record should contain title and body fields.")
	qdel(print_record)

	qdel(src.log_store)
	src.log_store = null

	// Verify Audit Console access control (Forensics access only).
	var/obj/machinery/computer/audit_console/console = src.allocate(/obj/machinery/computer/audit_console)
	var/obj/item/card/id/test_card = src.allocate(/obj/item/card/id)

	var/list/allowed_jobs = list("Detective", "Head of Security", "Captain")
	for (var/job in allowed_jobs)
		test_card.access = global.get_access(job)
		TEST_ASSERT(console.check_access(test_card), "Expected [job] to have Audit Console access.")

	var/list/denied_jobs = list(
		"Nanotrasen Security Consultant",
		"Security Officer",
		"Head of Personnel",
		"Medical Doctor",
		"Staff Assistant",
	)
	for (var/job in denied_jobs)
		test_card.access = global.get_access(job)
		TEST_ASSERT(!console.check_access(test_card), "Expected [job] to be denied Audit Console access.")
