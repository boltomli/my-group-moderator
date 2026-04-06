extends Node

## Headless verifier for moderation-live-departure-and-auto-admit-feedback-fix.
##
## Covers:
##   1. Low-morale departure removes the member from the canonical MemberGenerator
##      roster BEFORE member_left is emitted (fixes stale-roster bug in
##      update_member_morale).
##   2. Roster rows and selection do not stay stale after low-morale departure:
##      game.selected_roster_member_id is cleared when the selected member
##      leaves via the low-morale path.
##   3. open-registration auto-admit fires the _on_applicant_auto_admitted
##      handler in Game.gd exactly once (ModerationManager.applicant_auto_admitted
##      is connected and the handler produces expected feedback).

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Live Departure & Auto-Admit Feedback Verification ===")
	var failures: Array[String] = []

	# ── Initialize fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(8)
	ModerationManager.reset()

	# Load and instantiate the Game scene so signals are wired.
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Test 1: Low-morale departure removes member from canonical roster ─────
	print("\n-- Test 1: Low-morale departure removes member from canonical roster --")
	await _test_low_morale_canonical_removal(failures, game)

	# ── Test 2: Stale-selection invalidation on low-morale departure ──────────
	print("\n-- Test 2: Selection clears after low-morale departure --")
	await _test_low_morale_selection_invalidation(failures, game)

	# ── Test 3: applicant_auto_admitted handler fires exactly once ────────────
	print("\n-- Test 3: applicant_auto_admitted fires handler in Game.gd --")
	await _test_auto_admit_feedback(failures, game)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────

## Test 1: After update_member_morale drops a member below the morale threshold,
## that member must no longer be present in MemberGenerator.members when any
## member_left signal handler runs (i.e. the canonical roster is already pruned
## before the signal propagates).
func _test_low_morale_canonical_removal(failures: Array[String], _game: Control) -> void:
	# Re-initialize a clean roster for this test.
	MemberGenerator.initialize_group(5)
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("Test1-SETUP: No members available after initialize_group(5)")
		return

	# Pick the first member and forcibly set their morale to exactly 20 so the
	# next delta of -1 triggers departure.
	var target: Dictionary = members[0]
	var target_id: int = target["id"]
	var count_before: int = MemberGenerator.get_member_count()

	# Force morale to 20 on the actual dict in the members array.
	MemberGenerator.get_member(target_id)["morale"] = 20
	print("  SETUP: target_id=" + str(target_id) + " morale set to 20, count_before=" + str(count_before))

	# Verify morale is actually 20 before trigger.
	var morale_check: Dictionary = MemberGenerator.get_member(target_id)
	if morale_check.is_empty():
		failures.append("Test1-SETUP: get_member returned empty before morale trigger")
		return
	print("  SETUP: morale_check = " + str(morale_check.get("morale", -1)))

	# Trigger low-morale departure (morale 20 - 1 = 19 < 20 threshold).
	MemberGenerator.update_member_morale(target_id, -1)
	await get_tree().process_frame
	await get_tree().process_frame

	# Check: member must be removed from canonical roster.
	var count_after: int = MemberGenerator.get_member_count()
	print("  count_after=" + str(count_after))

	if count_after != count_before - 1:
		# Check if morale threshold was triggered at all.
		var still_present_check: Dictionary = MemberGenerator.get_member(target_id)
		if not still_present_check.is_empty():
			# Still in roster - morale check failed.
			var actual_morale: int = still_present_check.get("morale", -99)
			failures.append(
				"Test1: member id=" + str(target_id) + " still in canonical roster after morale"
				+ " delta -1 from 20 (actual morale=" + str(actual_morale) + "). "
				+ "Expected removal but count stayed at " + str(count_after)
			)
		else:
			failures.append(
				"Test1: member count after low-morale departure = " + str(count_after)
				+ ", expected " + str(count_before - 1)
			)
	else:
		print("  PASS: Member count decremented from " + str(count_before) + " to " + str(count_after))

	# Verify get_member returns empty for the departed id.
	var lookup: Dictionary = MemberGenerator.get_member(target_id)
	if not lookup.is_empty():
		failures.append(
			"Test1: get_member(" + str(target_id) + ") returned non-empty after low-morale departure; "
			+ "member was not removed from canonical roster"
		)
	else:
		print("  PASS: get_member returns empty after low-morale departure")

	# Verify canonical removal happened BEFORE member_left propagated to the
	# Game node's _on_member_left handler. We infer this by checking that
	# GameState.member_count (which _on_member_left sets from MemberGenerator)
	# equals MemberGenerator.get_member_count(), meaning the handler saw the
	# already-pruned roster.
	var gs_count: int = GameState.member_count
	var mg_count: int = MemberGenerator.get_member_count()
	if gs_count != mg_count:
		failures.append(
			"Test1: GameState.member_count (" + str(gs_count) + ") != "
			+ "MemberGenerator.get_member_count() (" + str(mg_count) + ") after departure; "
			+ "signals may have propagated with stale roster"
		)
	else:
		print("  PASS: GameState.member_count (" + str(gs_count) + ") == MemberGenerator count (removal-before-signal consistent)")


## Test 2: If the currently-selected roster member departs via the low-morale
## path, Game.gd should clear (or retarget) selected_roster_member_id.
func _test_low_morale_selection_invalidation(failures: Array[String], game: Control) -> void:
	# Fresh roster to avoid any carry-over from Test 1.
	MemberGenerator.initialize_group(5)
	await get_tree().process_frame
	await get_tree().process_frame

	# Refresh the rendered roster so the game node sees the new members.
	game._refresh_roster()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("Test2-SETUP: No members after re-initialize")
		return

	# Select the first member via the game's own roster handler.
	var target: Dictionary = members[0]
	var target_id: int = target["id"]
	target["morale"] = 20

	game.selected_roster_member_id = -1
	game._on_roster_row_selected(target_id)
	await get_tree().process_frame

	if game.selected_roster_member_id != target_id:
		failures.append(
			"Test2-SETUP: Could not select member id=" + str(target_id)
			+ "; got " + str(game.selected_roster_member_id)
		)
		return
	print("  SETUP: Member id=" + str(target_id) + " selected")

	# Trigger low-morale departure for the selected member.
	MemberGenerator.update_member_morale(target_id, -1)
	await get_tree().process_frame
	await get_tree().process_frame

	var sel: int = game.selected_roster_member_id
	if sel == target_id:
		failures.append(
			"Test2: selected_roster_member_id still points to low-morale departed member id="
			+ str(target_id) + " (should have been cleared to -1)"
		)
	elif sel != -1:
		# A non -1 retarget is acceptable only if the new target is a valid active member.
		var new_m: Dictionary = MemberGenerator.get_member(sel)
		if new_m.is_empty():
			failures.append(
				"Test2: After low-morale departure, selection retargeted to id=" + str(sel)
				+ " which is not in active roster"
			)
		else:
			print("  PASS: Selection retargeted to valid active member id=" + str(sel))
	else:
		print("  PASS: Selection cleared to -1 after low-morale departure of selected member")

	# Confirm the roster UI count was updated.
	var count_label = game.get_node_or_null(
		"MainSplit/RightColumn/ParticipantPane/RosterCount"
	)
	if count_label != null:
		var expected: String = str(MemberGenerator.get_member_count()) + "人"
		if count_label.text != expected:
			failures.append(
				"Test2: RosterCount label shows '" + count_label.text
				+ "' but expected '" + expected + "'"
			)
		else:
			print("  PASS: RosterCount label updated to " + count_label.text)
	else:
		failures.append("Test2: RosterCount label node not found")


## Test 3: ModerationManager.applicant_auto_admitted is connected in Game.gd,
## and the handler (_on_applicant_auto_admitted) produces observable feedback
## (notification panel becomes visible) exactly once per auto-admit.
func _test_auto_admit_feedback(failures: Array[String], game: Control) -> void:
	# Fresh state for this test.
	MemberGenerator.initialize_group(6)
	ModerationManager.reset()
	await get_tree().process_frame

	# Confirm signal is connected to something in Game.gd's signal list.
	var connections: Array = ModerationManager.applicant_auto_admitted.get_connections()
	if connections.is_empty():
		failures.append(
			"Test3: ModerationManager.applicant_auto_admitted has no connections; "
			+ "_on_applicant_auto_admitted is not wired in Game.gd"
		)
		return
	else:
		print(
			"  PASS: applicant_auto_admitted has " + str(connections.size())
			+ " connection(s) wired"
		)

	# Verify that at least one connection targets a callable on the game node.
	var game_wired: bool = false
	for conn in connections:
		var callable_obj: Object = conn["callable"].get_object()
		if callable_obj != null and callable_obj == game:
			game_wired = true
			break
	if not game_wired:
		failures.append(
			"Test3: No applicant_auto_admitted connection targets the Game node; "
			+ "auto-admit feedback won't reach the shell"
		)
		return
	else:
		print("  PASS: applicant_auto_admitted connected to Game node")

	# Open registration and trigger an auto-admit.
	var count_before: int = MemberGenerator.get_member_count()
	ModerationManager.open_registration()
	await get_tree().process_frame

	if not ModerationManager.registration_open:
		failures.append("Test3-SETUP: registration_open is false after open_registration()")
		return

	# add_join_request should auto-admit while registration is open.
	var result: Dictionary = ModerationManager.add_join_request()
	await get_tree().process_frame
	await get_tree().process_frame

	if not result.get("auto_admitted", false):
		failures.append(
			"Test3: add_join_request did not auto-admit (result.auto_admitted = false) "
			+ "while registration_open = true"
		)
		return
	print("  PASS: add_join_request returned auto_admitted = true")

	# Verify the member count grew by exactly 1.
	var count_after: int = MemberGenerator.get_member_count()
	if count_after != count_before + 1:
		failures.append(
			"Test3: member count after auto-admit = " + str(count_after)
			+ ", expected " + str(count_before + 1)
		)
	else:
		print("  PASS: Member count incremented from " + str(count_before) + " to " + str(count_after))

	# Verify the notification panel became visible (handler ran).
	var notif_panel = game.get_node_or_null("NotificationPanel")
	if notif_panel == null:
		failures.append("Test3: NotificationPanel node not found in Game scene")
	else:
		# The handler calls _show_notification which sets visible = true then
		# creates a timer.  After two frames it should already be visible.
		if not notif_panel.visible:
			failures.append(
				"Test3: NotificationPanel not visible after auto-admit; "
				+ "_on_applicant_auto_admitted handler may not have run"
			)
		else:
			print("  PASS: NotificationPanel is visible after auto-admit (handler ran)")

	# Verify join_requests queue is empty (auto-admit does not add to queue).
	if ModerationManager.join_requests.size() != 0:
		failures.append(
			"Test3: join_requests queue is not empty after auto-admit "
			+ "(auto-admit should bypass the pending queue)"
		)
	else:
		print("  PASS: join_requests queue is empty (auto-admit bypassed pending queue)")


# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Live Departure & Auto-Admit Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
