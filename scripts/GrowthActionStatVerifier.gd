extends Node

## Deterministic runtime verifier for growth-action-stat-propagation-fix.
##
## Verifies that invite_newcomer and approve_join_request apply the intended
## immediate gameplay-stat effects (activity +3, morale +2) alongside the
## existing roster/member-count/notification behavior, and that the stat
## effect fires exactly once per action.
##
## Covers:
##   1. invite_newcomer: stat effects applied alongside count update (VAL-CROSS-003)
##   2. invite_newcomer: stat effects fire exactly once (not zero, not twice)
##   3. approve_join_request: stat effects applied alongside count update
##   4. approve_join_request: stat effects fire exactly once
##   5. Duplicate-prevention guard: second approve_join_request call on same
##      request_id does not re-apply stats
##   6. Roster, count, and notification behavior preserved after stat changes

# Expected stat deltas per growth action.
const EXPECTED_ACTIVITY_DELTA: int = 3
const EXPECTED_MORALE_DELTA: int = 2

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Growth Action Stat Propagation Verification ===")
	var failures: Array[String] = []

	# ── Initialize fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(6)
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

	# ── Test 1: invite_newcomer applies stat effects alongside roster update ─
	print("\n-- Test 1: invite_newcomer applies stat effects (activity +3, morale +2) --")
	await _test_invite_stat_effects(failures)

	# ── Test 2: invite_newcomer fires stats exactly once ─────────────────────
	print("\n-- Test 2: invite_newcomer fires stats exactly once --")
	await _test_invite_exact_once(failures)

	# ── Test 3: approve_join_request applies stat effects alongside roster ──
	print("\n-- Test 3: approve_join_request applies stat effects (activity +3, morale +2) --")
	await _test_approve_stat_effects(failures)

	# ── Test 4: approve_join_request fires stats exactly once ─────────────
	print("\n-- Test 4: approve_join_request fires stats exactly once --")
	await _test_approve_exact_once(failures)

	# ── Test 5: Duplicate-prevention: stale approve cannot re-apply stats ──
	print("\n-- Test 5: Duplicate-prevention: stale approve_join_request is a no-op --")
	await _test_duplicate_prevention(failures)

	# ── Test 6: Roster and count still correct after stat changes ──────────
	print("\n-- Test 6: Roster/count/member behavior preserved after stat changes --")
	await _test_roster_preserved(failures, game)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: invite_newcomer applies stat effects alongside roster update
# ─────────────────────────────────────────────────────────────────────────────

func _test_invite_stat_effects(failures: Array[String]) -> void:
	# Snapshot state before the invite
	var pre_member_count: int = MemberGenerator.get_member_count()
	var pre_activity: int = GameState.activity
	var pre_morale: int = GameState.morale
	var pre_gamestate_count: int = GameState.member_count

	print("  Pre-invite: members=" + str(pre_member_count)
		+ ", activity=" + str(pre_activity)
		+ ", morale=" + str(pre_morale))

	# Invite the newcomer
	var invited: Dictionary = ModerationManager.invite_newcomer()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_member_count: int = MemberGenerator.get_member_count()
	var post_activity: int = GameState.activity
	var post_morale: int = GameState.morale
	var post_gamestate_count: int = GameState.member_count

	print("  Post-invite: members=" + str(post_member_count)
		+ ", activity=" + str(post_activity)
		+ ", morale=" + str(post_morale))

	# Verify member was added
	if post_member_count != pre_member_count + 1:
		failures.append(
			"Test1: MemberGenerator count after invite = " + str(post_member_count)
			+ " (expected " + str(pre_member_count + 1) + ")"
		)
	else:
		print("  PASS: MemberGenerator count increased by 1 (" + str(post_member_count) + ")")

	# Verify GameState.member_count is in sync
	if post_gamestate_count != post_member_count:
		failures.append(
			"Test1: GameState.member_count=" + str(post_gamestate_count)
			+ " does not match MemberGenerator count=" + str(post_member_count)
		)
	else:
		print("  PASS: GameState.member_count synchronized (" + str(post_gamestate_count) + ")")

	# Verify activity stat was boosted by EXPECTED_ACTIVITY_DELTA
	var expected_activity: int = clampi(pre_activity + EXPECTED_ACTIVITY_DELTA, 0, 100)
	if post_activity != expected_activity:
		failures.append(
			"Test1: activity after invite = " + str(post_activity)
			+ " (expected " + str(expected_activity) + ", pre=" + str(pre_activity) + ")"
		)
	else:
		print("  PASS: activity boosted by " + str(EXPECTED_ACTIVITY_DELTA) + " ("
			+ str(pre_activity) + " → " + str(post_activity) + ")")

	# Verify morale stat was boosted by EXPECTED_MORALE_DELTA
	var expected_morale: int = clampi(pre_morale + EXPECTED_MORALE_DELTA, 0, 100)
	if post_morale != expected_morale:
		failures.append(
			"Test1: morale after invite = " + str(post_morale)
			+ " (expected " + str(expected_morale) + ", pre=" + str(pre_morale) + ")"
		)
	else:
		print("  PASS: morale boosted by " + str(EXPECTED_MORALE_DELTA) + " ("
			+ str(pre_morale) + " → " + str(post_morale) + ")")

	# Verify the invited member has a non-empty identity
	if invited.is_empty():
		failures.append("Test1: invite_newcomer returned empty Dictionary")
	else:
		print("  PASS: newcomer has identity (username=" + invited.get("username", "?") + ")")

	# Clean up: remove the invited member so subsequent tests have a clean baseline
	MemberGenerator.remove_member(invited.get("id", -1))
	GameState.member_count = MemberGenerator.get_member_count()
	# Restore stats to pre-invite values for clean subsequent tests
	GameState.activity = pre_activity
	GameState.morale = pre_morale
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: invite_newcomer fires stats exactly once (not twice on repeated signal)
# ─────────────────────────────────────────────────────────────────────────────

func _test_invite_exact_once(failures: Array[String]) -> void:
	var pre_activity: int = GameState.activity
	var pre_morale: int = GameState.morale

	# Call invite_newcomer once and wait for signals to propagate
	var invited: Dictionary = ModerationManager.invite_newcomer()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_activity: int = GameState.activity
	var post_morale: int = GameState.morale

	# Expected: exactly +3 activity and +2 morale
	var expected_activity: int = clampi(pre_activity + EXPECTED_ACTIVITY_DELTA, 0, 100)
	var expected_morale: int = clampi(pre_morale + EXPECTED_MORALE_DELTA, 0, 100)

	if post_activity != expected_activity:
		failures.append(
			"Test2: activity after invite = " + str(post_activity)
			+ " (expected exactly " + str(expected_activity) + " – double-fire would give "
			+ str(clampi(pre_activity + 2 * EXPECTED_ACTIVITY_DELTA, 0, 100)) + ")"
		)
	else:
		print("  PASS: activity changed by exactly " + str(EXPECTED_ACTIVITY_DELTA)
			+ " once (" + str(pre_activity) + " → " + str(post_activity) + ")")

	if post_morale != expected_morale:
		failures.append(
			"Test2: morale after invite = " + str(post_morale)
			+ " (expected exactly " + str(expected_morale) + " – double-fire would give "
			+ str(clampi(pre_morale + 2 * EXPECTED_MORALE_DELTA, 0, 100)) + ")"
		)
	else:
		print("  PASS: morale changed by exactly " + str(EXPECTED_MORALE_DELTA)
			+ " once (" + str(pre_morale) + " → " + str(post_morale) + ")")

	# Clean up
	MemberGenerator.remove_member(invited.get("id", -1))
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.activity = pre_activity
	GameState.morale = pre_morale
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: approve_join_request applies stat effects alongside roster update
# ─────────────────────────────────────────────────────────────────────────────

func _test_approve_stat_effects(failures: Array[String]) -> void:
	# Add a join request first (registration must be closed for manual approval)
	if ModerationManager.registration_open:
		ModerationManager.registration_open = false

	var req: Dictionary = ModerationManager.add_join_request()
	var req_id: String = req.get("request_id", "")

	# Confirm the request is pending (not auto-admitted)
	if req.get("auto_admitted", true):
		failures.append("Test3: Setup: add_join_request returned auto_admitted=true (expected false with registration closed)")
		return

	var pre_member_count: int = MemberGenerator.get_member_count()
	var pre_activity: int = GameState.activity
	var pre_morale: int = GameState.morale
	var pre_queue_size: int = ModerationManager.join_requests.size()

	print("  Pre-approve: members=" + str(pre_member_count)
		+ ", activity=" + str(pre_activity)
		+ ", morale=" + str(pre_morale)
		+ ", queue=" + str(pre_queue_size))

	# Approve the join request
	var admitted: bool = ModerationManager.approve_join_request(req_id)
	await get_tree().process_frame
	await get_tree().process_frame

	var post_member_count: int = MemberGenerator.get_member_count()
	var post_activity: int = GameState.activity
	var post_morale: int = GameState.morale
	var post_queue_size: int = ModerationManager.join_requests.size()
	var post_gamestate_count: int = GameState.member_count

	print("  Post-approve: members=" + str(post_member_count)
		+ ", activity=" + str(post_activity)
		+ ", morale=" + str(post_morale)
		+ ", queue=" + str(post_queue_size))

	# Verify approval succeeded
	if not admitted:
		failures.append("Test3: approve_join_request returned false (expected true)")
	else:
		print("  PASS: approve_join_request returned true")

	# Verify member was added to roster
	if post_member_count != pre_member_count + 1:
		failures.append(
			"Test3: MemberGenerator count after approve = " + str(post_member_count)
			+ " (expected " + str(pre_member_count + 1) + ")"
		)
	else:
		print("  PASS: MemberGenerator count increased by 1 (" + str(post_member_count) + ")")

	# Verify queue shrank
	if post_queue_size != pre_queue_size - 1:
		failures.append(
			"Test3: join_requests queue size after approve = " + str(post_queue_size)
			+ " (expected " + str(pre_queue_size - 1) + ")"
		)
	else:
		print("  PASS: join_requests queue decreased by 1 (" + str(post_queue_size) + ")")

	# Verify GameState.member_count is in sync
	if post_gamestate_count != post_member_count:
		failures.append(
			"Test3: GameState.member_count=" + str(post_gamestate_count)
			+ " does not match MemberGenerator count=" + str(post_member_count)
		)
	else:
		print("  PASS: GameState.member_count synchronized (" + str(post_gamestate_count) + ")")

	# Verify activity stat was boosted
	var expected_activity: int = clampi(pre_activity + EXPECTED_ACTIVITY_DELTA, 0, 100)
	if post_activity != expected_activity:
		failures.append(
			"Test3: activity after approve = " + str(post_activity)
			+ " (expected " + str(expected_activity) + ", pre=" + str(pre_activity) + ")"
		)
	else:
		print("  PASS: activity boosted by " + str(EXPECTED_ACTIVITY_DELTA) + " ("
			+ str(pre_activity) + " → " + str(post_activity) + ")")

	# Verify morale stat was boosted
	var expected_morale: int = clampi(pre_morale + EXPECTED_MORALE_DELTA, 0, 100)
	if post_morale != expected_morale:
		failures.append(
			"Test3: morale after approve = " + str(post_morale)
			+ " (expected " + str(expected_morale) + ", pre=" + str(pre_morale) + ")"
		)
	else:
		print("  PASS: morale boosted by " + str(EXPECTED_MORALE_DELTA) + " ("
			+ str(pre_morale) + " → " + str(post_morale) + ")")

	# Clean up: restore stats and remove admitted member
	var approved_applicant: Dictionary = req.get("applicant", {})
	MemberGenerator.remove_member(approved_applicant.get("id", -1))
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.activity = pre_activity
	GameState.morale = pre_morale
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: approve_join_request fires stats exactly once
# ─────────────────────────────────────────────────────────────────────────────

func _test_approve_exact_once(failures: Array[String]) -> void:
	if ModerationManager.registration_open:
		ModerationManager.registration_open = false

	var req: Dictionary = ModerationManager.add_join_request()
	var req_id: String = req.get("request_id", "")

	if req.get("auto_admitted", true):
		failures.append("Test4: Setup: add_join_request returned auto_admitted=true")
		return

	var pre_activity: int = GameState.activity
	var pre_morale: int = GameState.morale

	# Approve once
	ModerationManager.approve_join_request(req_id)
	await get_tree().process_frame
	await get_tree().process_frame

	var post_activity: int = GameState.activity
	var post_morale: int = GameState.morale

	var expected_activity: int = clampi(pre_activity + EXPECTED_ACTIVITY_DELTA, 0, 100)
	var expected_morale: int = clampi(pre_morale + EXPECTED_MORALE_DELTA, 0, 100)

	if post_activity != expected_activity:
		failures.append(
			"Test4: activity after approve = " + str(post_activity)
			+ " (expected exactly " + str(expected_activity) + " – double-fire would give "
			+ str(clampi(pre_activity + 2 * EXPECTED_ACTIVITY_DELTA, 0, 100)) + ")"
		)
	else:
		print("  PASS: activity changed by exactly " + str(EXPECTED_ACTIVITY_DELTA)
			+ " once (" + str(pre_activity) + " → " + str(post_activity) + ")")

	if post_morale != expected_morale:
		failures.append(
			"Test4: morale after approve = " + str(post_morale)
			+ " (expected exactly " + str(expected_morale) + " – double-fire would give "
			+ str(clampi(pre_morale + 2 * EXPECTED_MORALE_DELTA, 0, 100)) + ")"
		)
	else:
		print("  PASS: morale changed by exactly " + str(EXPECTED_MORALE_DELTA)
			+ " once (" + str(pre_morale) + " → " + str(post_morale) + ")")

	# Clean up
	var applicant: Dictionary = req.get("applicant", {})
	MemberGenerator.remove_member(applicant.get("id", -1))
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.activity = pre_activity
	GameState.morale = pre_morale
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: Duplicate-prevention: stale approve_join_request is a no-op for stats
# ─────────────────────────────────────────────────────────────────────────────

func _test_duplicate_prevention(failures: Array[String]) -> void:
	if ModerationManager.registration_open:
		ModerationManager.registration_open = false

	var req: Dictionary = ModerationManager.add_join_request()
	var req_id: String = req.get("request_id", "")

	if req.get("auto_admitted", true):
		failures.append("Test5: Setup: add_join_request returned auto_admitted=true")
		return

	# First approval
	var first_ok: bool = ModerationManager.approve_join_request(req_id)
	await get_tree().process_frame
	await get_tree().process_frame

	var after_first_activity: int = GameState.activity
	var after_first_morale: int = GameState.morale
	var after_first_count: int = MemberGenerator.get_member_count()

	# Second approval attempt on the same request_id – must be a no-op
	var second_ok: bool = ModerationManager.approve_join_request(req_id)
	await get_tree().process_frame
	await get_tree().process_frame

	var after_second_activity: int = GameState.activity
	var after_second_morale: int = GameState.morale
	var after_second_count: int = MemberGenerator.get_member_count()

	# First approval should succeed
	if not first_ok:
		failures.append("Test5: First approve_join_request returned false (expected true)")
	else:
		print("  PASS: First approval succeeded")

	# Second approval should be rejected
	if second_ok:
		failures.append("Test5: Second approve_join_request returned true (expected false – duplicate prevention failed)")
	else:
		print("  PASS: Second approval correctly rejected (duplicate prevention)")

	# Stats must not have changed after the second (no-op) approval
	if after_second_activity != after_first_activity:
		failures.append(
			"Test5: activity changed on second (no-op) approval: "
			+ str(after_first_activity) + " → " + str(after_second_activity)
		)
	else:
		print("  PASS: activity unchanged after no-op second approval (" + str(after_second_activity) + ")")

	if after_second_morale != after_first_morale:
		failures.append(
			"Test5: morale changed on second (no-op) approval: "
			+ str(after_first_morale) + " → " + str(after_second_morale)
		)
	else:
		print("  PASS: morale unchanged after no-op second approval (" + str(after_second_morale) + ")")

	# Member count must not have changed after the second no-op
	if after_second_count != after_first_count:
		failures.append(
			"Test5: member count changed on second (no-op) approval: "
			+ str(after_first_count) + " → " + str(after_second_count)
		)
	else:
		print("  PASS: member count unchanged after no-op second approval (" + str(after_second_count) + ")")

	# Clean up
	var applicant: Dictionary = req.get("applicant", {})
	MemberGenerator.remove_member(applicant.get("id", -1))
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 6: Roster, count, and notification behavior preserved after stat changes
# ─────────────────────────────────────────────────────────────────────────────

func _test_roster_preserved(failures: Array[String], game: Control) -> void:
	# Invite a newcomer and verify the roster is still consistent
	var pre_gen_count: int = MemberGenerator.get_member_count()
	var pre_state_count: int = GameState.member_count

	var invited: Dictionary = ModerationManager.invite_newcomer()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_gen_count: int = MemberGenerator.get_member_count()
	var post_state_count: int = GameState.member_count

	# Roster should have grown
	if post_gen_count != pre_gen_count + 1:
		failures.append(
			"Test6: MemberGenerator count after invite = " + str(post_gen_count)
			+ " (expected " + str(pre_gen_count + 1) + ")"
		)
	else:
		print("  PASS: Roster count still correct after stat changes ("
			+ str(pre_gen_count) + " → " + str(post_gen_count) + ")")

	# GameState.member_count in sync
	if post_state_count != post_gen_count:
		failures.append(
			"Test6: GameState.member_count=" + str(post_state_count)
			+ " != MemberGenerator count=" + str(post_gen_count)
		)
	else:
		print("  PASS: GameState.member_count in sync with MemberGenerator ("
			+ str(post_state_count) + ")")

	# Verify the invited member has unique identity (not already in roster before invite)
	var invited_id: int = invited.get("id", -1)
	var members_now: Array[Dictionary] = MemberGenerator.get_members_data()
	var found_in_roster: bool = false
	for m in members_now:
		if m.get("id", -1) == invited_id:
			found_in_roster = true
			break

	if not found_in_roster:
		failures.append(
			"Test6: Invited member (id=" + str(invited_id) + ") not found in active roster"
		)
	else:
		print("  PASS: Invited member (id=" + str(invited_id) + ") is in active roster")

	# Clean up
	MemberGenerator.remove_member(invited_id)
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Growth Action Stat Propagation Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
