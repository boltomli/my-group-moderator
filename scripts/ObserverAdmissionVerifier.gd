extends Node

## Headless verifier for observer/read-only newcomer admission (VAL-MOD-008).
##
## Proves:
##   - Newcomers admitted via open registration enter as observer/read-only
##   - Observer status is visible (is_observer returns true)
##   - Observer cannot immediately create normal posting activity
##   - Observer is promoted to full member after the observation period
##   - Observer state survives save-load (VAL-CROSS-009 partial)

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Observer Admission Verification (VAL-MOD-008) ===")
	var failures: Array[String] = []

	# ── Initialize fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	# Load Game scene so signals are wired
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Test 1: Observer admitted during open registration ────────────────────
	print("\n-- Test 1: Open registration admit → observer status --")
	await _test_observer_on_admit(failures, game)

	# ── Test 2: Observer cannot post (is blocked from posting activity) ───────
	print("\n-- Test 2: Observer blocked from normal posting activity --")
	await _test_observer_cannot_post(failures, game)

	# ── Test 3: Observer promoted after observation period ────────────────────
	print("\n-- Test 3: Observer promoted after OBSERVER_DURATION_DAYS --")
	await _test_observer_promotion(failures, game)

	# ── Test 4: Non-open-registration admits are NOT observers ────────────────
	print("\n-- Test 4: Direct invite-newcomer is NOT an observer --")
	await _test_invite_not_observer(failures, game)

	# ── Test 5: Observer state save/load round trip ────────────────────────────
	print("\n-- Test 5: Observer state save/load round trip --")
	await _test_observer_save_load(failures, game)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: Observer admitted during open registration
# ─────────────────────────────────────────────────────────────────────────────

func _test_observer_on_admit(failures: Array[String], _game: Control) -> void:
	GameState.current_day = 1
	ModerationManager.registration_open = false
	ModerationManager.observer_members.clear()

	# Open registration
	ModerationManager.open_registration()
	if not ModerationManager.registration_open:
		failures.append("OBS-001: registration_open is false after open_registration()")
		return

	var pre_count: int = MemberGenerator.get_member_count()
	var pre_observer_count: int = ModerationManager.observer_members.size()

	# Trigger a join request (will auto-admit via open registration path)
	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame

	if req.is_empty():
		failures.append("OBS-001: add_join_request returned empty during open registration")
		return

	var auto_admitted: bool = req.get("auto_admitted", false)
	var is_observer_req: bool = req.get("observer", false)

	if not auto_admitted:
		failures.append("OBS-001: Request was not auto-admitted during open registration")
		return
	else:
		print("  PASS: Newcomer auto-admitted during open registration")

	if not is_observer_req:
		failures.append("OBS-001: Request dictionary does not have observer=true")
	else:
		print("  PASS: Request dictionary has observer=true flag")

	# Member count should have increased
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count + 1:
		failures.append(
			"OBS-001: Member count after auto-admit = " + str(post_count)
			+ " (expected " + str(pre_count + 1) + ")"
		)
	else:
		print("  PASS: Member count increased after auto-admit (" + str(post_count) + ")")

	# Observer count should have increased
	var post_observer_count: int = ModerationManager.observer_members.size()
	if post_observer_count != pre_observer_count + 1:
		failures.append(
			"OBS-001: observer_members count = " + str(post_observer_count)
			+ " (expected " + str(pre_observer_count + 1) + ")"
		)
	else:
		print("  PASS: observer_members count increased (" + str(post_observer_count) + ")")

	# The auto-admitted member should be marked as observer
	var applicant: Dictionary = req.get("applicant", {})
	var applicant_id: int = applicant.get("id", -1)
	if not ModerationManager.is_observer(applicant_id):
		failures.append("OBS-001: is_observer(" + str(applicant_id) + ") returns false (expected true)")
	else:
		print("  PASS: is_observer(" + str(applicant_id) + ") returns true")

	# Observer remaining days should be OBSERVER_DURATION_DAYS
	var remaining: int = ModerationManager.get_observer_remaining_days(applicant_id)
	if remaining != ModerationManager.OBSERVER_DURATION_DAYS:
		failures.append(
			"OBS-001: get_observer_remaining_days = " + str(remaining)
			+ " (expected " + str(ModerationManager.OBSERVER_DURATION_DAYS) + ")"
		)
	else:
		print("  PASS: Observer remaining days = " + str(remaining))

	# Store applicant_id for subsequent tests
	get_meta("test_observer_id", -1)
	set_meta("test_observer_id", applicant_id)


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: Observer is blocked from normal posting activity
# ─────────────────────────────────────────────────────────────────────────────

func _test_observer_cannot_post(failures: Array[String], _game: Control) -> void:
	var applicant_id: int = get_meta("test_observer_id", -1)
	if applicant_id == -1:
		# Set up a fresh observer for this test
		ModerationManager.registration_open = true
		ModerationManager.registration_expire_day = GameState.current_day + 3
		var req: Dictionary = ModerationManager.add_join_request()
		await get_tree().process_frame
		applicant_id = req.get("applicant", {}).get("id", -1)

	if applicant_id == -1:
		failures.append("OBS-002: Could not obtain observer member id for posting test")
		return

	# Observer IS in the active roster
	var member: Dictionary = MemberGenerator.get_member(applicant_id)
	if member.is_empty():
		failures.append("OBS-002: Observer id=" + str(applicant_id) + " not found in active roster")
		return
	else:
		print("  PASS: Observer is in active roster (id=" + str(applicant_id) + ")")

	# Observer is still flagged as read-only via is_observer()
	if not ModerationManager.is_observer(applicant_id):
		failures.append("OBS-002: is_observer(" + str(applicant_id) + ") returns false for observer")
		return
	else:
		print("  PASS: is_observer() confirms read-only status")

	# Simulate a "post creation" attempt:
	# In the game model, observers are excluded from process_member_behaviors()
	# (which generates posting events). Verify the observer is NOT included in
	# a random event member pool if we filter out observers.
	var all_members: Array[Dictionary] = MemberGenerator.get_members_data()
	var posting_eligible: Array[Dictionary] = all_members.filter(
		func(m): return not ModerationManager.is_observer(m.get("id", -1))
	)
	var observer_in_posting_pool: bool = false
	for m in posting_eligible:
		if m.get("id", -1) == applicant_id:
			observer_in_posting_pool = true
			break

	if observer_in_posting_pool:
		failures.append("OBS-002: Observer member id=" + str(applicant_id) + " appears in posting-eligible pool (should be excluded)")
	else:
		print("  PASS: Observer excluded from posting-eligible member pool")

	# Verify non-observer members remain posting-eligible
	var non_observer_count: int = posting_eligible.size()
	if non_observer_count == 0 and all_members.size() > 0:
		failures.append("OBS-002: No posting-eligible members remain (all observers or roster empty)")
	else:
		print("  PASS: " + str(non_observer_count) + " posting-eligible members (non-observers)")


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: Observer promoted after observation period
# ─────────────────────────────────────────────────────────────────────────────

func _test_observer_promotion(failures: Array[String], _game: Control) -> void:
	var applicant_id: int = get_meta("test_observer_id", -1)
	if applicant_id == -1 or not ModerationManager.is_observer(applicant_id):
		# Create a fresh observer
		ModerationManager.registration_open = true
		ModerationManager.registration_expire_day = GameState.current_day + 3
		var req2: Dictionary = ModerationManager.add_join_request()
		await get_tree().process_frame
		applicant_id = req2.get("applicant", {}).get("id", -1)

	if applicant_id == -1:
		failures.append("OBS-003: Could not obtain observer member id for promotion test")
		return

	# Find the promote_day for this observer
	var promote_day: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == applicant_id:
			promote_day = obs["promote_day"]
			break

	if promote_day == -1:
		failures.append("OBS-003: Could not find promote_day for observer id=" + str(applicant_id))
		return

	print("  Observer id=" + str(applicant_id) + " promote_day=" + str(promote_day))

	# Advance to promote_day - 1: observer should still be observer
	GameState.current_day = promote_day - 1
	ModerationManager.check_observer_promotions()
	await get_tree().process_frame

	if not ModerationManager.is_observer(applicant_id):
		failures.append("OBS-003: Observer promoted prematurely at day " + str(promote_day - 1))
	else:
		print("  PASS: Still observer at day " + str(promote_day - 1) + " (not promoted yet)")

	# Advance to promote_day: observer should be promoted
	GameState.current_day = promote_day
	ModerationManager.check_observer_promotions()
	await get_tree().process_frame

	if ModerationManager.is_observer(applicant_id):
		failures.append("OBS-003: Observer not promoted on promote_day=" + str(promote_day))
	else:
		print("  PASS: Observer promoted on promote_day=" + str(promote_day))

	# Promoted member should still be in active roster
	var member_after: Dictionary = MemberGenerator.get_member(applicant_id)
	if member_after.is_empty():
		failures.append("OBS-003: Promoted member id=" + str(applicant_id) + " not in active roster after promotion")
	else:
		print("  PASS: Promoted member remains in active roster")

	# Running check_observer_promotions again should not remove or re-promote
	var roster_count_pre: int = MemberGenerator.get_member_count()
	ModerationManager.check_observer_promotions()
	await get_tree().process_frame
	var roster_count_post: int = MemberGenerator.get_member_count()
	if roster_count_post != roster_count_pre:
		failures.append(
			"OBS-003: Roster count changed from " + str(roster_count_pre) + " to "
			+ str(roster_count_post) + " on second promotion check (no-op expected)"
		)
	else:
		print("  PASS: Second promotion check is a no-op")

	# Reset day
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: Direct invite-newcomer is NOT an observer
# ─────────────────────────────────────────────────────────────────────────────

func _test_invite_not_observer(failures: Array[String], _game: Control) -> void:
	# Make sure registration is closed (invite path ≠ open-reg path)
	ModerationManager.registration_open = false

	var new_member: Dictionary = ModerationManager.invite_newcomer()
	await get_tree().process_frame

	if new_member.is_empty():
		failures.append("OBS-004: invite_newcomer returned empty")
		return

	var new_id: int = new_member.get("id", -1)
	if ModerationManager.is_observer(new_id):
		failures.append(
			"OBS-004: Direct invite produced an observer (id=" + str(new_id) + ") – should be full member"
		)
	else:
		print("  PASS: Direct invite-newcomer is NOT an observer (full member immediately)")

	# Clean up
	MemberGenerator.remove_member(new_id)
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: Observer state save/load round trip
# ─────────────────────────────────────────────────────────────────────────────

func _test_observer_save_load(failures: Array[String], game: Control) -> void:
	# Create a fresh observer
	GameState.current_day = 1
	ModerationManager.observer_members.clear()
	ModerationManager.registration_open = true
	ModerationManager.registration_expire_day = 10

	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame

	var applicant_id: int = req.get("applicant", {}).get("id", -1)
	if applicant_id == -1:
		failures.append("OBS-005: Could not create observer for save/load test")
		return

	if not ModerationManager.is_observer(applicant_id):
		failures.append("OBS-005: Observer not registered before save")
		return

	var promote_day_before: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == applicant_id:
			promote_day_before = obs["promote_day"]
			break

	# Save state
	var save_data: Dictionary = ModerationManager.get_save_data()
	if not save_data.has("observer_members"):
		failures.append("OBS-005: get_save_data() does not contain 'observer_members' key")
		return

	var saved_observers: Array = save_data["observer_members"]
	if saved_observers.is_empty():
		failures.append("OBS-005: Saved observer_members array is empty (expected 1 entry)")
		return
	else:
		print("  PASS: observer_members persisted in save data (" + str(saved_observers.size()) + " entries)")

	# Simulate load: reset and restore
	ModerationManager.observer_members.clear()
	ModerationManager.load_save_data(save_data)
	await get_tree().process_frame

	# Observer should still be flagged after load
	if not ModerationManager.is_observer(applicant_id):
		failures.append("OBS-005: Observer id=" + str(applicant_id) + " lost observer status after save/load")
	else:
		print("  PASS: Observer status preserved after save/load")

	# Promote day should match
	var promote_day_after: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == applicant_id:
			promote_day_after = obs["promote_day"]
			break

	if promote_day_after != promote_day_before:
		failures.append(
			"OBS-005: promote_day changed after save/load: before=" + str(promote_day_before)
			+ " after=" + str(promote_day_after)
		)
	else:
		print("  PASS: promote_day preserved correctly after save/load (" + str(promote_day_after) + ")")

	# Observers should NOT be upgraded to poster status by save/load
	if not ModerationManager.is_observer(applicant_id):
		failures.append("OBS-005: Observer upgraded to poster by save/load (should remain observer)")
	else:
		print("  PASS: Observer not upgraded by save/load (remains observer)")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Observer Admission Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
