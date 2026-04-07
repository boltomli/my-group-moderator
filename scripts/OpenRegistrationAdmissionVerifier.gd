extends Node

## Headless verifier for the open-registration admission-behavior fix.
##
## Tests:
##   1. Closed-registration path: add_join_request still queues applicants for
##      manual approval when registration_open is false.
##   2. Open-registration path: add_join_request auto-admits applicants
##      immediately when registration_open is true.
##   3. Timer scoping: admission behavior stops after registration window expires
##      (further add_join_request calls revert to the pending-queue path).
##   4. Duplicate protection parity: auto-admitted request_id is marked as
##      admitted and cannot be re-approved via the stale approval path.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Open-Registration Admission Behavior Verification ===")
	var failures: Array[String] = []

	# ── Initialize fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(8)
	ModerationManager.reset()

	# Load and instantiate the Game scene so signals are wired
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	print("Initial member count: " + str(MemberGenerator.get_member_count()))

	# ── Test 1: Closed-registration keeps pending-queue path ──────────────────
	print("\n-- Test 1: Closed-registration still queues applicants (pending path) --")
	await _test_closed_path(failures, game)

	# ── Test 2: Open-registration auto-admits applicants ─────────────────────
	print("\n-- Test 2: Open-registration auto-admits applicants --")
	await _test_open_path(failures, game)

	# ── Test 3: Admission reverts to pending after timer expires ─────────────
	print("\n-- Test 3: Admission reverts to pending after timer expires --")
	await _test_timer_scoped(failures, game)

	# ── Test 4: Duplicate protection on auto-admitted requests ───────────────
	print("\n-- Test 4: Duplicate protection parity for auto-admitted requests --")
	await _test_dup_protection(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: Closed registration → pending queue
# ─────────────────────────────────────────────────────────────────────────────

func _test_closed_path(failures: Array[String], game: Control) -> void:
	# Ensure registration is closed
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()

	var pre_count: int = MemberGenerator.get_member_count()

	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame

	if req.is_empty():
		failures.append("Test1: add_join_request returned empty dict with registration closed")
		return

	# auto_admitted must be false
	if req.get("auto_admitted", false):
		failures.append("Test1: auto_admitted=true when registration was closed")
	else:
		print("  PASS: auto_admitted=false when registration closed")

	# Applicant should NOT be in active roster
	var applicant_id: int = req.get("applicant", {}).get("id", -1)
	var found: Dictionary = MemberGenerator.get_member(applicant_id)
	if not found.is_empty():
		failures.append(
			"Test1: Applicant id=" + str(applicant_id) + " is in active roster before approval (closed reg)"
		)
	else:
		print("  PASS: Applicant not admitted to active roster with registration closed")

	# Active member count unchanged
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count:
		failures.append(
			"Test1: Member count changed without approval: pre=" + str(pre_count)
			+ " post=" + str(post_count)
		)
	else:
		print("  PASS: Member count unchanged (no auto-admit, count=" + str(post_count) + ")")

	# Request is in join_requests queue
	var in_queue: bool = ModerationManager.join_requests.any(
		func(r): return r.get("request_id", "") == req.get("request_id", "")
	)
	if not in_queue:
		failures.append("Test1: Request not found in join_requests queue when registration closed")
	else:
		print("  PASS: Request is in pending join_requests queue")

	# Feed should NOT have received a join message (applicant not admitted)
	var pre_feed_size: int = game.feed_items.size()
	# (feed growth check: no _on_member_joined fired means no feed entry added here)
	# We check by verifying applicant_id not announced
	var auto_admit_in_feed: bool = false
	for fi in game.feed_items:
		if "🚀" in fi.get("text", "") and req.get("applicant", {}).get("username", "XXXXXX") in fi.get("text", ""):
			auto_admit_in_feed = true
	if auto_admit_in_feed:
		failures.append("Test1: Feed contains auto-admit message when registration was closed")
	else:
		print("  PASS: Feed has no auto-admit message when registration closed")

	# Clean up: remove from queue
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: Open registration → auto-admit
# ─────────────────────────────────────────────────────────────────────────────

func _test_open_path(failures: Array[String], game: Control) -> void:
	# Reset and open registration
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	GameState.current_day = 1
	ModerationManager.registration_open = false
	ModerationManager.open_registration()

	if not ModerationManager.registration_open:
		failures.append("Test2: Could not open registration (pre-condition failure)")
		return

	var pre_count: int = MemberGenerator.get_member_count()
	var pre_feed: int = game.feed_items.size()

	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame
	await get_tree().process_frame

	if req.is_empty():
		failures.append("Test2: add_join_request returned empty dict with registration open")
		return

	# auto_admitted must be true
	if not req.get("auto_admitted", false):
		failures.append("Test2: auto_admitted=false when registration was open")
	else:
		print("  PASS: auto_admitted=true when registration is open")

	# Applicant should be in active roster immediately
	var applicant_id: int = req.get("applicant", {}).get("id", -1)
	var found: Dictionary = MemberGenerator.get_member(applicant_id)
	if found.is_empty():
		failures.append(
			"Test2: Applicant id=" + str(applicant_id) + " NOT in active roster after auto-admit"
		)
	else:
		print("  PASS: Applicant admitted to active roster immediately (open reg)")

	# Active member count increased by 1
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count + 1:
		failures.append(
			"Test2: Member count after auto-admit = " + str(post_count)
			+ " (expected " + str(pre_count + 1) + ")"
		)
	else:
		print("  PASS: Member count increased by 1 after auto-admit (" + str(post_count) + ")")

	# GameState.member_count synchronized
	if GameState.member_count != post_count:
		failures.append(
			"Test2: GameState.member_count=" + str(GameState.member_count)
			+ " not synced with roster=" + str(post_count) + " after auto-admit"
		)
	else:
		print("  PASS: GameState.member_count synced (" + str(GameState.member_count) + ")")

	# Request should NOT be in join_requests queue (auto-admitted, not pending)
	var in_queue: bool = ModerationManager.join_requests.any(
		func(r): return r.get("request_id", "") == req.get("request_id", "")
	)
	if in_queue:
		failures.append("Test2: Auto-admitted request still in pending join_requests queue")
	else:
		print("  PASS: Auto-admitted request not in pending queue")

	# Feed should have grown (member_joined → _on_member_joined → feed entry)
	var post_feed: int = game.feed_items.size()
	if post_feed <= pre_feed:
		failures.append(
			"Test2: Feed did not grow after auto-admit (pre=" + str(pre_feed)
			+ ", post=" + str(post_feed) + ")"
		)
	else:
		print("  PASS: Feed grew after auto-admit (+" + str(post_feed - pre_feed) + " entries)")

	# Second applicant while still open should also be auto-admitted
	var pre_count2: int = MemberGenerator.get_member_count()
	var req2: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame
	if not req2.get("auto_admitted", false):
		failures.append("Test2: Second applicant not auto-admitted while registration still open")
	else:
		var post_count2: int = MemberGenerator.get_member_count()
		if post_count2 != pre_count2 + 1:
			failures.append(
				"Test2: Second auto-admit count=" + str(post_count2)
				+ " (expected " + str(pre_count2 + 1) + ")"
			)
		else:
			print("  PASS: Second applicant also auto-admitted (count=" + str(post_count2) + ")")
		# Remove to keep stable
		MemberGenerator.remove_member(req2.get("applicant", {}).get("id", -1))
		await get_tree().process_frame

	# Remove first auto-admitted member to keep stable count for next tests
	MemberGenerator.remove_member(applicant_id)
	await get_tree().process_frame

	# Close registration to avoid polluting next tests
	ModerationManager.registration_open = false
	ModerationManager.admitted_request_ids.clear()


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: Timer-scoped – admission stops after expiry
# ─────────────────────────────────────────────────────────────────────────────

func _test_timer_scoped(failures: Array[String], _game: Control) -> void:
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	GameState.current_day = 1
	ModerationManager.registration_open = false

	# Open registration
	ModerationManager.open_registration()
	if not ModerationManager.registration_open:
		failures.append("Test3: Could not open registration (pre-condition failure)")
		return
	print("  Registration opened; expire_day=" + str(ModerationManager.registration_expire_day))

	# Advance day to expiry
	GameState.current_day = ModerationManager.registration_expire_day
	ModerationManager.check_registration_expiry()
	if ModerationManager.registration_open:
		failures.append("Test3: Registration still open after expiry day reached")
	else:
		print("  PASS: Registration closed automatically on expire_day")

	# Now add_join_request must revert to pending path (NOT auto-admit)
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	var pre_count: int = MemberGenerator.get_member_count()

	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame

	if req.get("auto_admitted", false):
		failures.append("Test3: auto_admitted=true after registration window expired")
	else:
		print("  PASS: auto_admitted=false after timer expired (reverted to pending path)")

	var applicant_id: int = req.get("applicant", {}).get("id", -1)
	var found: Dictionary = MemberGenerator.get_member(applicant_id)
	if not found.is_empty():
		failures.append(
			"Test3: Applicant id=" + str(applicant_id) + " auto-admitted after expiry (should be pending)"
		)
	else:
		print("  PASS: Applicant not admitted to roster after expiry (pending)")

	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count:
		failures.append(
			"Test3: Member count changed after expiry path: pre=" + str(pre_count)
			+ " post=" + str(post_count)
		)
	else:
		print("  PASS: Member count unchanged after expiry (pending path, count=" + str(post_count) + ")")

	# Clean up
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: Duplicate-protection parity for auto-admitted paths
# ─────────────────────────────────────────────────────────────────────────────

func _test_dup_protection(failures: Array[String]) -> void:
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	GameState.current_day = 1
	ModerationManager.registration_open = false
	ModerationManager.open_registration()

	var pre_count: int = MemberGenerator.get_member_count()

	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame

	var req_id: String = req.get("request_id", "")

	# The request_id should already be in admitted_request_ids
	if not ModerationManager.is_request_admitted(req_id):
		failures.append("Test4: Auto-admitted request_id=" + req_id + " not in admitted_request_ids (dup protection missing)")
	else:
		print("  PASS: Auto-admitted request_id is in admitted_request_ids (dup protection active)")

	# Trying to approve the same request_id via approve_join_request should be a no-op
	var post_dup: bool = ModerationManager.approve_join_request(req_id)
	if post_dup:
		failures.append("Test4: approve_join_request returned true for already auto-admitted request_id=" + req_id)
	else:
		print("  PASS: approve_join_request returns false for already auto-admitted id (no double-add)")

	# Member count should still be pre_count + 1 (only admitted once)
	await get_tree().process_frame
	var final_count: int = MemberGenerator.get_member_count()
	if final_count != pre_count + 1:
		failures.append(
			"Test4: Final member count=" + str(final_count)
			+ " (expected " + str(pre_count + 1) + " – should not have been double-admitted)"
		)
	else:
		print("  PASS: Member count=" + str(final_count) + " – applicant admitted exactly once")

	# Clean up
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	# Remove the admitted member
	MemberGenerator.remove_member(req.get("applicant", {}).get("id", -1))
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Open-Registration Admission Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
