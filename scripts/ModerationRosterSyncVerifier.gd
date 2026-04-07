extends Node

## Deterministic runtime verifier for moderation-roster-sync-and-fresh-start-fix.
##
## Covers:
##   1. member_joined signal path syncs GameState.member_count with MemberGenerator roster
##   2. member_left signal path syncs GameState.member_count with MemberGenerator roster
##   3. Selection invalidation still works correctly after join/leave sync changes
##   4. ModerationManager.reset() clears all moderation state so fresh games start clean

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Moderation Roster Sync & Fresh-Start Verification ===")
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

	# ── Test 1: member_joined syncs GameState.member_count ───────────────────
	print("\n-- Test 1: member_joined signal syncs GameState.member_count --")
	await _test_join_sync(failures)

	# ── Test 2: member_left syncs GameState.member_count ────────────────────
	print("\n-- Test 2: member_left signal syncs GameState.member_count --")
	await _test_leave_sync(failures)

	# ── Test 3: Selection invalidation after join/leave sync ─────────────────
	print("\n-- Test 3: Selection invalidation still works after join/leave sync --")
	await _test_selection_after_sync(failures, game)

	# ── Test 4: ModerationManager.reset() clears all moderation state ────────
	print("\n-- Test 4: Fresh-start clears moderation state --")
	_test_fresh_start(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: member_joined signal path syncs GameState.member_count
# ─────────────────────────────────────────────────────────────────────────────

func _test_join_sync(failures: Array[String]) -> void:
	var pre_member_gen_count: int = MemberGenerator.get_member_count()
	var pre_gamestate_count: int = GameState.member_count

	print("  Pre-join: MemberGenerator=" + str(pre_member_gen_count)
		+ ", GameState.member_count=" + str(pre_gamestate_count))

	# Use MemberGenerator.add_member() directly (bypassing ModerationManager)
	# to verify that the raw member_joined signal path syncs GameState.
	var new_member: Dictionary = MemberGenerator.add_member()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_member_gen_count: int = MemberGenerator.get_member_count()
	var post_gamestate_count: int = GameState.member_count

	print("  Post-join: MemberGenerator=" + str(post_member_gen_count)
		+ ", GameState.member_count=" + str(post_gamestate_count))

	# MemberGenerator count should have grown by 1
	if post_member_gen_count != pre_member_gen_count + 1:
		failures.append(
			"Test1: MemberGenerator count after add_member = " + str(post_member_gen_count)
			+ " (expected " + str(pre_member_gen_count + 1) + ")"
		)
	else:
		print("  PASS: MemberGenerator count increased by 1 (" + str(post_member_gen_count) + ")")

	# GameState.member_count should exactly match MemberGenerator count
	if post_gamestate_count != post_member_gen_count:
		failures.append(
			"Test1: GameState.member_count=" + str(post_gamestate_count)
			+ " does not match MemberGenerator count=" + str(post_member_gen_count)
			+ " after member_joined signal"
		)
	else:
		print("  PASS: GameState.member_count synchronized (" + str(post_gamestate_count) + ")")

	# Clean up: remove the member we added
	MemberGenerator.remove_member(new_member.get("id", -1))
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: member_left signal path syncs GameState.member_count
# ─────────────────────────────────────────────────────────────────────────────

func _test_leave_sync(failures: Array[String]) -> void:
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("Test2: No members available for leave test")
		return

	var pre_member_gen_count: int = MemberGenerator.get_member_count()
	var pre_gamestate_count: int = GameState.member_count

	print("  Pre-leave: MemberGenerator=" + str(pre_member_gen_count)
		+ ", GameState.member_count=" + str(pre_gamestate_count))

	# Use MemberGenerator.remove_member() directly (bypassing ModerationManager)
	# to verify that the raw member_left signal path syncs GameState.
	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var removed: bool = MemberGenerator.remove_member(target_id)
	if not removed:
		failures.append("Test2: MemberGenerator.remove_member(" + str(target_id) + ") returned false")
		return

	await get_tree().process_frame
	await get_tree().process_frame

	var post_member_gen_count: int = MemberGenerator.get_member_count()
	var post_gamestate_count: int = GameState.member_count

	print("  Post-leave: MemberGenerator=" + str(post_member_gen_count)
		+ ", GameState.member_count=" + str(post_gamestate_count))

	# MemberGenerator count should have decreased by 1
	if post_member_gen_count != pre_member_gen_count - 1:
		failures.append(
			"Test2: MemberGenerator count after remove_member = " + str(post_member_gen_count)
			+ " (expected " + str(pre_member_gen_count - 1) + ")"
		)
	else:
		print("  PASS: MemberGenerator count decreased by 1 (" + str(post_member_gen_count) + ")")

	# GameState.member_count should exactly match MemberGenerator count
	if post_gamestate_count != post_member_gen_count:
		failures.append(
			"Test2: GameState.member_count=" + str(post_gamestate_count)
			+ " does not match MemberGenerator count=" + str(post_member_gen_count)
			+ " after member_left signal"
		)
	else:
		print("  PASS: GameState.member_count synchronized (" + str(post_gamestate_count) + ")")

	# Re-add member to restore state for subsequent tests
	MemberGenerator.members.append(target)
	if target_id not in MemberGenerator._member_id_pool:
		MemberGenerator._member_id_pool.append(target_id)
	MemberGenerator.next_member_id = max(MemberGenerator.next_member_id, target_id + 1)
	# Don't emit member_joined again to avoid double-counting; just sync counts.
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: Selection invalidation still works after join/leave sync changes
# ─────────────────────────────────────────────────────────────────────────────

func _test_selection_after_sync(failures: Array[String], game: Control) -> void:
	if not "selected_roster_member_id" in game:
		failures.append("Test3: Game node does not have 'selected_roster_member_id' property")
		return

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("Test3: No members available for selection test")
		return

	# Select a member
	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	game.selected_roster_member_id = -1
	game._on_roster_row_selected(target_id)
	await get_tree().process_frame

	if game.selected_roster_member_id != target_id:
		failures.append(
			"Test3: Setup: could not select target member id=" + str(target_id)
			+ " (got " + str(game.selected_roster_member_id) + ")"
		)
		return
	print("  PASS: Setup: target selected (id=" + str(target_id) + ")")

	# Now remove the selected member via MemberGenerator (triggers member_left signal)
	var pre_count: int = MemberGenerator.get_member_count()
	var removed: bool = MemberGenerator.remove_member(target_id)
	if not removed:
		failures.append("Test3: MemberGenerator.remove_member(" + str(target_id) + ") returned false")
		return

	await get_tree().process_frame
	await get_tree().process_frame

	# Selection should have been cleared (invalidated)
	if game.selected_roster_member_id == target_id:
		failures.append(
			"Test3: selected_roster_member_id still points to removed member id="
			+ str(target_id) + " (should have been cleared)"
		)
	else:
		print("  PASS: Selection cleared after member left (id=-1 or retargeted)")

	# GameState.member_count should still be synchronized
	var post_gen_count: int = MemberGenerator.get_member_count()
	var post_state_count: int = GameState.member_count
	if post_state_count != post_gen_count:
		failures.append(
			"Test3: GameState.member_count=" + str(post_state_count)
			+ " != MemberGenerator count=" + str(post_gen_count)
			+ " after leave+selection-invalidation"
		)
	else:
		print("  PASS: GameState.member_count still synchronized after selection invalidation ("
			+ str(post_state_count) + ")")

	# Now add a new member via MemberGenerator (triggers member_joined signal)
	var new_member: Dictionary = MemberGenerator.add_member()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_join_gen: int = MemberGenerator.get_member_count()
	var post_join_state: int = GameState.member_count
	if post_join_state != post_join_gen:
		failures.append(
			"Test3: GameState.member_count=" + str(post_join_state)
			+ " != MemberGenerator count=" + str(post_join_gen)
			+ " after new member join post-invalidation"
		)
	else:
		print("  PASS: GameState.member_count synchronized after join post-invalidation ("
			+ str(post_join_state) + ")")

	# Clean up
	MemberGenerator.remove_member(new_member.get("id", -1))
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: ModerationManager.reset() clears all moderation state (fresh-start)
# ─────────────────────────────────────────────────────────────────────────────

func _test_fresh_start(failures: Array[String]) -> void:
	# Simulate a prior session with active moderation state.
	print("  Seeding prior-session moderation state...")

	# Seed a ban
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if not members.is_empty():
		ModerationManager.apply_temp_ban(members[0].get("id", -1), 3)
	# Sync back so roster is consistent
	GameState.member_count = MemberGenerator.get_member_count()

	# Seed a join request
	ModerationManager.add_join_request()

	# Seed open registration
	ModerationManager.open_registration()

	print("  Prior session: active_bans=" + str(ModerationManager.active_bans.size())
		+ ", join_requests=" + str(ModerationManager.join_requests.size())
		+ ", registration_open=" + str(ModerationManager.registration_open))

	# Verify state is dirty
	var bans_seeded: bool = not ModerationManager.active_bans.is_empty()
	var requests_seeded: bool = not ModerationManager.join_requests.is_empty()
	var reg_seeded: bool = ModerationManager.registration_open

	if not bans_seeded:
		failures.append("Test4: Setup: active_bans not seeded (no members to ban?)")
	if not requests_seeded:
		failures.append("Test4: Setup: join_requests not seeded")
	if not reg_seeded:
		failures.append("Test4: Setup: registration_open not seeded")

	# Simulate new-game initialization: reinitialize GameState + MemberGenerator + reset ModerationManager
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(50)
	ModerationManager.reset()

	print("  After reset: active_bans=" + str(ModerationManager.active_bans.size())
		+ ", join_requests=" + str(ModerationManager.join_requests.size())
		+ ", registration_open=" + str(ModerationManager.registration_open))

	# Verify all moderation state is cleared
	if not ModerationManager.active_bans.is_empty():
		failures.append(
			"Test4: active_bans not cleared after reset (size="
			+ str(ModerationManager.active_bans.size()) + ")"
		)
	else:
		print("  PASS: active_bans is empty after reset")

	if not ModerationManager.join_requests.is_empty():
		failures.append(
			"Test4: join_requests not cleared after reset (size="
			+ str(ModerationManager.join_requests.size()) + ")"
		)
	else:
		print("  PASS: join_requests is empty after reset")

	if ModerationManager.registration_open:
		failures.append("Test4: registration_open is true after reset (should be false)")
	else:
		print("  PASS: registration_open is false after reset")

	if not ModerationManager.admitted_request_ids.is_empty():
		failures.append(
			"Test4: admitted_request_ids not cleared after reset (size="
			+ str(ModerationManager.admitted_request_ids.size()) + ")"
		)
	else:
		print("  PASS: admitted_request_ids is empty after reset")

	if ModerationManager.registration_expire_day != 0:
		failures.append(
			"Test4: registration_expire_day=" + str(ModerationManager.registration_expire_day)
			+ " (expected 0 after reset)"
		)
	else:
		print("  PASS: registration_expire_day is 0 after reset")

	# GameState should also be fresh
	if GameState.current_day != 1:
		failures.append(
			"Test4: GameState.current_day=" + str(GameState.current_day) + " (expected 1 after new game init)"
		)
	else:
		print("  PASS: GameState.current_day=1 after new game init")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Moderation Roster Sync & Fresh-Start Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
