extends Node

## Headless moderation verifier.
## Covers:
##   VAL-MOD-001: Temp ban removes target immediately, counts down, persists, restores once
##   VAL-MOD-002: Kick removes target immediately, no scheduled return
##   VAL-MOD-003: Invite newcomer adds one unique actionable roster entry
##   VAL-MOD-004: Open registration is visibly time-limited, changes admission behavior
##   VAL-MOD-005: Join requests stay pending until approved, not targetable as active
##   VAL-MOD-006: Approving a join request admits exactly one participant, no duplicates
##   VAL-CROSS-002: Moderation outcomes propagate once across feed/roster/stats
##   VAL-CROSS-003: Growth actions update feedback, roster, stats without reload

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Moderation & Growth Actions Verification ===")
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

	var initial_count: int = MemberGenerator.get_member_count()
	print("Initial member count: " + str(initial_count))

	# ── VAL-MOD-001: Temporary ban ────────────────────────────────────────────
	print("\n-- VAL-MOD-001: Temporary ban --")
	await _test_temp_ban(failures, game)

	# ── VAL-MOD-002: Kick ────────────────────────────────────────────────────
	print("\n-- VAL-MOD-002: Kick --")
	await _test_kick(failures, game)

	# ── VAL-MOD-003: Invite newcomer ──────────────────────────────────────────
	print("\n-- VAL-MOD-003: Invite newcomer --")
	await _test_invite_newcomer(failures, game)

	# ── VAL-MOD-004: Open registration ────────────────────────────────────────
	print("\n-- VAL-MOD-004: Open registration --")
	await _test_open_registration(failures)

	# ── VAL-MOD-005 + VAL-MOD-006: Join requests ──────────────────────────────
	print("\n-- VAL-MOD-005 / VAL-MOD-006: Join requests --")
	await _test_join_requests(failures, game)

	# ── VAL-CROSS-002: Moderation propagation ─────────────────────────────────
	print("\n-- VAL-CROSS-002: Moderation propagation --")
	await _test_moderation_propagation(failures, game)

	# ── VAL-CROSS-003: Growth actions without reload ───────────────────────────
	print("\n-- VAL-CROSS-003: Growth actions without reload --")
	await _test_growth_without_reload(failures, game)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# VAL-MOD-001: Temporary ban
# ─────────────────────────────────────────────────────────────────────────────

func _test_temp_ban(failures: Array[String], _game: Control) -> void:
	var pre_count: int = MemberGenerator.get_member_count()
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("VAL-MOD-001: No members available for ban test")
		return

	var target: Dictionary = members[0]
	var target_id: int = target["id"]
	var target_username: String = target.get("username", "?")
	print("  Banning member id=" + str(target_id) + " (" + target_username + ") for 2 days")

	var ban_day: int = GameState.current_day
	var ok: bool = ModerationManager.apply_temp_ban(target_id, 2)
	if not ok:
		failures.append("VAL-MOD-001: apply_temp_ban returned false for member id=" + str(target_id))
		return

	await get_tree().process_frame

	# Member should be absent from active roster immediately
	var post_ban_count: int = MemberGenerator.get_member_count()
	if post_ban_count != pre_count - 1:
		failures.append(
			"VAL-MOD-001: After ban, member count = " + str(post_ban_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS: Member removed immediately on ban (" + str(post_ban_count) + " members)")

	# is_banned should return true
	if not ModerationManager.is_banned(target_id):
		failures.append("VAL-MOD-001: is_banned(" + str(target_id) + ") returned false after ban")
	else:
		print("  PASS: is_banned returns true for banned member")

	# Remaining days should be 2
	var remaining: int = ModerationManager.get_ban_remaining_days(target_id)
	if remaining != 2:
		failures.append(
			"VAL-MOD-001: get_ban_remaining_days = " + str(remaining) + " (expected 2)"
		)
	else:
		print("  PASS: Remaining ban days = 2")

	# Simulate passage of 2 days (ban duration)
	GameState.current_day = ban_day + 2
	ModerationManager.check_ban_expirations()
	await get_tree().process_frame

	# Member should be restored exactly once
	var post_restore_count: int = MemberGenerator.get_member_count()
	if post_restore_count != pre_count:
		failures.append(
			"VAL-MOD-001: After ban expiry, member count = " + str(post_restore_count)
			+ " (expected " + str(pre_count) + " – restored once)"
		)
	else:
		print("  PASS: Member restored after ban expiry (count=" + str(post_restore_count) + ")")

	# is_banned should now be false
	if ModerationManager.is_banned(target_id):
		failures.append("VAL-MOD-001: is_banned still true after ban expiry")
	else:
		print("  PASS: is_banned returns false after expiry")

	# Restored member should be in the active roster with same identity
	var restored_member: Dictionary = MemberGenerator.get_member(target_id)
	if restored_member.is_empty():
		failures.append("VAL-MOD-001: Restored member id=" + str(target_id) + " not found in active roster")
	elif restored_member.get("username", "") != target_username:
		failures.append(
			"VAL-MOD-001: Restored member has different username: '"
			+ restored_member.get("username", "") + "' (expected '" + target_username + "')"
		)
	else:
		print("  PASS: Restored member has correct identity (id=" + str(target_id) + ", username=" + target_username + ")")

	# Double-check ban cannot fire again (not in active_bans)
	var second_ban_result: bool = ModerationManager.is_banned(target_id)
	if second_ban_result:
		failures.append("VAL-MOD-001: Member still appears banned after restoration")
	else:
		print("  PASS: Member is not double-banned after restoration")

	# Verify ban did not schedule a second restoration (run expiry again)
	var count_before_second_check: int = MemberGenerator.get_member_count()
	ModerationManager.check_ban_expirations()
	await get_tree().process_frame
	var count_after_second_check: int = MemberGenerator.get_member_count()
	if count_after_second_check != count_before_second_check:
		failures.append(
			"VAL-MOD-001: Running check_ban_expirations a second time changed count from "
			+ str(count_before_second_check) + " to " + str(count_after_second_check)
			+ " (should not restore again)"
		)
	else:
		print("  PASS: Second expiry check does not duplicate restoration")

	# Reset day to 1 for subsequent tests
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# VAL-MOD-002: Kick
# ─────────────────────────────────────────────────────────────────────────────

func _test_kick(failures: Array[String], _game: Control) -> void:
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("VAL-MOD-002: No members available for kick test")
		return

	var pre_count: int = members.size()
	var target: Dictionary = members[0]
	var target_id: int = target["id"]
	print("  Kicking member id=" + str(target_id) + " (" + target.get("username", "?") + ")")

	var ok: bool = ModerationManager.kick_member(target_id)
	if not ok:
		failures.append("VAL-MOD-002: kick_member returned false for id=" + str(target_id))
		return

	await get_tree().process_frame

	# Member absent immediately
	var post_kick_count: int = MemberGenerator.get_member_count()
	if post_kick_count != pre_count - 1:
		failures.append(
			"VAL-MOD-002: After kick, member count = " + str(post_kick_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS: Member removed immediately on kick (" + str(post_kick_count) + " members)")

	# Kicked member not in active roster
	var kicked_member: Dictionary = MemberGenerator.get_member(target_id)
	if not kicked_member.is_empty():
		failures.append("VAL-MOD-002: Kicked member id=" + str(target_id) + " still in active roster")
	else:
		print("  PASS: Kicked member absent from active roster")

	# No return timer / active ban for kicked member
	if ModerationManager.is_banned(target_id):
		failures.append("VAL-MOD-002: Kicked member id=" + str(target_id) + " appears in ban list (should not be)")
	else:
		print("  PASS: Kicked member is not in ban list (no timed return)")

	# Simulate day pass: member should not return
	GameState.current_day = GameState.current_day + 10
	ModerationManager.on_day_advanced()
	await get_tree().process_frame
	var after_advance_count: int = MemberGenerator.get_member_count()
	if after_advance_count != post_kick_count:
		failures.append(
			"VAL-MOD-002: After day advance, count changed from " + str(post_kick_count)
			+ " to " + str(after_advance_count) + " (kicked member should not return)"
		)
	else:
		print("  PASS: Kicked member does not return after day advance")

	# Restore day
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# VAL-MOD-003: Invite newcomer
# ─────────────────────────────────────────────────────────────────────────────

func _test_invite_newcomer(failures: Array[String], _game: Control) -> void:
	# Collect all IDs before invite
	var pre_members: Array[Dictionary] = MemberGenerator.get_members_data()
	var pre_ids: Dictionary = {}
	for m in pre_members:
		pre_ids[m["id"]] = true
	var pre_count: int = pre_members.size()

	var new_member: Dictionary = ModerationManager.invite_newcomer()
	await get_tree().process_frame

	if new_member.is_empty():
		failures.append("VAL-MOD-003: invite_newcomer returned empty dictionary")
		return

	# Count increased by exactly 1
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count + 1:
		failures.append(
			"VAL-MOD-003: After invite, member count = " + str(post_count)
			+ " (expected " + str(pre_count + 1) + ")"
		)
	else:
		print("  PASS: Member count increased by 1 after invite (" + str(post_count) + ")")

	# Newcomer has a unique ID not in the pre-existing set
	var new_id: int = new_member.get("id", -1)
	if new_id in pre_ids:
		failures.append("VAL-MOD-003: Newcomer id=" + str(new_id) + " is not unique (already existed)")
	else:
		print("  PASS: Newcomer has unique id=" + str(new_id))

	# Newcomer is findable in active roster
	var found: Dictionary = MemberGenerator.get_member(new_id)
	if found.is_empty():
		failures.append("VAL-MOD-003: Newcomer id=" + str(new_id) + " not found in active roster after invite")
	else:
		print("  PASS: Newcomer is in active roster (username=" + found.get("username", "?") + ")")

	# Invite again: second newcomer should have a different ID
	var new_member2: Dictionary = ModerationManager.invite_newcomer()
	await get_tree().process_frame
	if new_member2.get("id", -1) == new_id:
		failures.append("VAL-MOD-003: Second invite produced same id as first newcomer (not unique)")
	else:
		print("  PASS: Second invite produces distinct newcomer id=" + str(new_member2.get("id", -1)))

	# Remove the second newcomer to keep test roster stable
	MemberGenerator.remove_member(new_member2.get("id", -1))
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# VAL-MOD-004: Open registration
# ─────────────────────────────────────────────────────────────────────────────

func _test_open_registration(failures: Array[String]) -> void:
	GameState.current_day = 1
	ModerationManager.registration_open = false

	# Open registration
	ModerationManager.open_registration()

	if not ModerationManager.registration_open:
		failures.append("VAL-MOD-004: registration_open is false immediately after open_registration()")
		return
	else:
		print("  PASS: registration_open is true after open_registration()")

	# Remaining days should match duration
	var remaining: int = ModerationManager.get_registration_remaining_days()
	if remaining != ModerationManager.REGISTRATION_DURATION_DAYS:
		failures.append(
			"VAL-MOD-004: Remaining days = " + str(remaining)
			+ " (expected " + str(ModerationManager.REGISTRATION_DURATION_DAYS) + ")"
		)
	else:
		print("  PASS: Remaining registration days = " + str(remaining))

	# Advance 1 day: should still be open
	GameState.current_day = 2
	ModerationManager.check_registration_expiry()
	if not ModerationManager.registration_open:
		failures.append("VAL-MOD-004: Registration closed prematurely after 1 day")
	else:
		var rem2: int = ModerationManager.get_registration_remaining_days()
		print("  PASS: Still open after 1 day (remaining=" + str(rem2) + " days)")

	# Advance to expire day: should close automatically
	GameState.current_day = ModerationManager.registration_expire_day
	ModerationManager.check_registration_expiry()
	if ModerationManager.registration_open:
		failures.append("VAL-MOD-004: Registration still open after expire_day reached")
	else:
		print("  PASS: Registration closed automatically on expire day")

	# Remaining should now be 0
	var rem_after: int = ModerationManager.get_registration_remaining_days()
	if rem_after != 0:
		failures.append("VAL-MOD-004: get_registration_remaining_days = " + str(rem_after) + " (expected 0 after close)")
	else:
		print("  PASS: Remaining days = 0 after close")

	# Reset
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# VAL-MOD-005 + VAL-MOD-006: Join requests
# ─────────────────────────────────────────────────────────────────────────────

func _test_join_requests(failures: Array[String], _game: Control) -> void:
	# Reset moderation request state for this subtest
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()

	var pre_count: int = MemberGenerator.get_member_count()

	# Add a join request
	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame

	if req.is_empty():
		failures.append("VAL-MOD-005: add_join_request returned empty dictionary")
		return

	var req_id: String = req.get("request_id", "")
	var applicant: Dictionary = req.get("applicant", {})
	var applicant_id: int = applicant.get("id", -1)

	# VAL-MOD-005: Applicant should not be in active roster yet
	var found_before: Dictionary = MemberGenerator.get_member(applicant_id)
	if not found_before.is_empty():
		failures.append(
			"VAL-MOD-005: Applicant id=" + str(applicant_id) + " is in active roster before approval"
		)
	else:
		print("  PASS: Applicant not in active roster before approval")

	# Applicant not targetable by active-roster moderation controls
	# (since they're not in MemberGenerator.members, kick/ban will return false)
	var can_ban: bool = ModerationManager.apply_temp_ban(applicant_id, 1)
	if can_ban:
		failures.append("VAL-MOD-005: Pending applicant id=" + str(applicant_id) + " could be temp-banned (should not be)")
	else:
		print("  PASS: Pending applicant is not targetable by temp-ban")

	var can_kick: bool = ModerationManager.kick_member(applicant_id)
	if can_kick:
		failures.append("VAL-MOD-005: Pending applicant id=" + str(applicant_id) + " could be kicked (should not be)")
	else:
		print("  PASS: Pending applicant is not targetable by kick")

	# Active member count unchanged
	var mid_count: int = MemberGenerator.get_member_count()
	if mid_count != pre_count:
		failures.append(
			"VAL-MOD-005: Member count changed before approval: " + str(mid_count)
			+ " (expected " + str(pre_count) + ")"
		)
	else:
		print("  PASS: Active member count unchanged before approval (" + str(mid_count) + ")")

	# VAL-MOD-006: Approve the request
	var admitted: bool = ModerationManager.approve_join_request(req_id)
	await get_tree().process_frame

	if not admitted:
		failures.append("VAL-MOD-006: approve_join_request returned false for valid request_id=" + req_id)
		return

	# Applicant now in active roster exactly once
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count + 1:
		failures.append(
			"VAL-MOD-006: After approval, member count = " + str(post_count)
			+ " (expected " + str(pre_count + 1) + ")"
		)
	else:
		print("  PASS: Applicant admitted once (count=" + str(post_count) + ")")

	var found_after: Dictionary = MemberGenerator.get_member(applicant_id)
	if found_after.is_empty():
		failures.append("VAL-MOD-006: Applicant id=" + str(applicant_id) + " not found in active roster after approval")
	else:
		print("  PASS: Applicant in active roster after approval")

	# Applicant removed from pending queue
	if ModerationManager.join_requests.any(func(r): return r.get("request_id", "") == req_id):
		failures.append("VAL-MOD-006: Request id=" + req_id + " still in join_requests queue after approval")
	else:
		print("  PASS: Request removed from pending queue after approval")

	# Duplicate approval should return false (stale-path guard)
	var dup_admitted: bool = ModerationManager.approve_join_request(req_id)
	if dup_admitted:
		failures.append("VAL-MOD-006: Duplicate approve_join_request returned true (should be false)")
	else:
		print("  PASS: Duplicate approval returns false (stale-path guard works)")

	# Member count should not have changed from the duplicate attempt
	var post_dup_count: int = MemberGenerator.get_member_count()
	if post_dup_count != post_count:
		failures.append(
			"VAL-MOD-006: Member count changed after duplicate approval: "
			+ str(post_dup_count) + " (expected " + str(post_count) + ")"
		)
	else:
		print("  PASS: Member count unchanged after duplicate approval attempt")

	# Remove the admitted member to keep stable count for next tests
	MemberGenerator.remove_member(applicant_id)
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# VAL-CROSS-002: Moderation propagation once across feed/roster/stats
# ─────────────────────────────────────────────────────────────────────────────

func _test_moderation_propagation(failures: Array[String], game: Control) -> void:
	# Verify that after a ban, the feed contains a ban-related message and
	# the roster/stat count reflects the change exactly once.
	var pre_feed_count: int = game.feed_items.size()
	var pre_stat_count: int = GameState.member_count
	var pre_roster_count: int = MemberGenerator.get_member_count()
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("VAL-CROSS-002: No members for propagation test")
		return

	var target: Dictionary = members[0]
	var target_id: int = target["id"]
	ModerationManager.apply_temp_ban(target_id, 2)
	await get_tree().process_frame
	await get_tree().process_frame

	# Feed should have grown by at least 1 (the ban notification)
	var post_feed_count: int = game.feed_items.size()
	if post_feed_count <= pre_feed_count:
		failures.append(
			"VAL-CROSS-002: Feed did not grow after ban (pre=" + str(pre_feed_count)
			+ ", post=" + str(post_feed_count) + ")"
		)
	else:
		print("  PASS: Feed grew after ban (+" + str(post_feed_count - pre_feed_count) + " entries)")

	# Roster count decreased by exactly 1
	var post_roster_count: int = MemberGenerator.get_member_count()
	if post_roster_count != pre_roster_count - 1:
		failures.append(
			"VAL-CROSS-002: Roster count after ban = " + str(post_roster_count)
			+ " (expected " + str(pre_roster_count - 1) + ")"
		)
	else:
		print("  PASS: Roster count decreased by 1 after ban")

	# Stat count should match roster count (GameState.member_count in sync)
	var post_stat_count: int = GameState.member_count
	if post_stat_count != post_roster_count:
		failures.append(
			"VAL-CROSS-002: GameState.member_count=" + str(post_stat_count)
			+ " does not match MemberGenerator count=" + str(post_roster_count) + " after ban"
		)
	else:
		print("  PASS: GameState.member_count synchronized with roster (" + str(post_stat_count) + ")")

	# Restore the banned member
	GameState.current_day = GameState.current_day + 3
	ModerationManager.check_ban_expirations()
	await get_tree().process_frame
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# VAL-CROSS-003: Growth actions update without reload
# ─────────────────────────────────────────────────────────────────────────────

func _test_growth_without_reload(failures: Array[String], game: Control) -> void:
	var pre_count: int = MemberGenerator.get_member_count()
	var pre_stat: int = GameState.member_count
	var pre_feed: int = game.feed_items.size()

	# Invite newcomer – should update roster+stats+feed in same scene instance
	ModerationManager.invite_newcomer()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_count: int = MemberGenerator.get_member_count()
	var post_stat: int = GameState.member_count
	var post_feed: int = game.feed_items.size()

	if post_count != pre_count + 1:
		failures.append(
			"VAL-CROSS-003: Roster count after invite = " + str(post_count)
			+ " (expected " + str(pre_count + 1) + ")"
		)
	else:
		print("  PASS: Roster count increased after invite without reload")

	if post_stat != pre_count + 1:
		failures.append(
			"VAL-CROSS-003: GameState.member_count after invite = " + str(post_stat)
			+ " (expected " + str(pre_count + 1) + ")"
		)
	else:
		print("  PASS: Stats updated after invite without reload (" + str(post_stat) + ")")

	if post_feed <= pre_feed:
		failures.append(
			"VAL-CROSS-003: Feed did not update after invite (pre=" + str(pre_feed)
			+ ", post=" + str(post_feed) + ")"
		)
	else:
		print("  PASS: Feed updated after invite (+" + str(post_feed - pre_feed) + " entries)")

	# Now test join-request approval similarly
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	var req: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame
	var req_id: String = req.get("request_id", "")
	var pre_count2: int = MemberGenerator.get_member_count()
	var pre_stat2: int = GameState.member_count
	var pre_feed2: int = game.feed_items.size()

	ModerationManager.approve_join_request(req_id)
	await get_tree().process_frame
	await get_tree().process_frame

	var post_count2: int = MemberGenerator.get_member_count()
	var post_stat2: int = GameState.member_count
	var post_feed2: int = game.feed_items.size()

	if post_count2 != pre_count2 + 1:
		failures.append(
			"VAL-CROSS-003: Roster count after approval = " + str(post_count2)
			+ " (expected " + str(pre_count2 + 1) + ")"
		)
	else:
		print("  PASS: Roster count increased after approval without reload")

	if post_stat2 != pre_count2 + 1:
		failures.append(
			"VAL-CROSS-003: GameState.member_count after approval = " + str(post_stat2)
			+ " (expected " + str(pre_count2 + 1) + ")"
		)
	else:
		print("  PASS: Stats updated after approval without reload (" + str(post_stat2) + ")")

	if post_feed2 <= pre_feed2:
		failures.append(
			"VAL-CROSS-003: Feed did not update after approval (pre=" + str(pre_feed2)
			+ ", post=" + str(post_feed2) + ")"
		)
	else:
		print("  PASS: Feed updated after approval (+" + str(post_feed2 - pre_feed2) + " entries)")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Moderation Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
