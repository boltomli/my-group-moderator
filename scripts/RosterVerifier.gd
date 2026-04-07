extends Node

## Headless roster verifier.
## Covers:
##   VAL-ROSTER-001: Visible roster entries map to active member identities;
##                   visible count matches active member population.
##   VAL-ROSTER-002: Selection is single-target, updates management target,
##                   and clears deterministically when selected member leaves.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Roster Identity & Selection Verification ===")
	var failures: Array[String] = []

	# ── Initialize fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(6)

	# Load and instantiate the Game scene
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── VAL-ROSTER-001: Roster entries map to active member identities ────────
	print("\n-- VAL-ROSTER-001: Roster identity mapping --")

	var active_members: Array[Dictionary] = MemberGenerator.get_members_data()
	var active_count: int = active_members.size()

	# Collect displayed usernames from the rendered roster rows.
	var roster_list = game.get_node_or_null(
		"MainSplit/RightColumn/ParticipantPane/RosterScroll/RosterList"
	)
	if roster_list == null:
		failures.append("VAL-ROSTER-001: RosterList node not found")
		_report(failures)
		return

	var displayed_names: Array[String] = []
	for child in roster_list.get_children():
		# Each row is a Panel containing one Label.
		for sub in child.get_children():
			if sub is Label:
				# Strip leading "● " / "  " prefix used to mark selected row.
				var raw: String = sub.text.strip_edges()
				if raw.begins_with("● "):
					raw = raw.substr(2)
				elif raw.begins_with("  "):
					raw = raw.substr(2)
				displayed_names.append(raw.strip_edges())

	# Build canonical username set from MemberGenerator.
	var canonical_names: Dictionary = {}
	for m in active_members:
		canonical_names[m.get("username", "")] = true

	# Check visible count matches active member population (up to 30 shown).
	var expected_display: int = min(active_count, 30)
	if displayed_names.size() != expected_display:
		failures.append(
			"VAL-ROSTER-001: Expected " + str(expected_display) + " displayed roster rows, got "
			+ str(displayed_names.size())
		)
	else:
		print("  PASS: Displayed row count matches expected (" + str(displayed_names.size()) + ")")

	# Check each displayed name corresponds to a real active member.
	var mismatches: Array[String] = []
	for dname in displayed_names:
		if not canonical_names.has(dname):
			mismatches.append(dname)
	if not mismatches.is_empty():
		failures.append(
			"VAL-ROSTER-001: Displayed names not in active member roster: "
			+ str(mismatches)
		)
	else:
		print("  PASS: All displayed roster names map to active members")

	# Check RosterCount label shows correct total.
	var roster_count_label = game.get_node_or_null(
		"MainSplit/RightColumn/ParticipantPane/RosterCount"
	)
	if roster_count_label != null:
		var count_text: String = roster_count_label.text.strip_edges()
		var expected_count_text: String = str(active_count) + "人"
		if count_text != expected_count_text:
			failures.append(
				"VAL-ROSTER-001: RosterCount label shows '" + count_text
				+ "' but expected '" + expected_count_text + "'"
			)
		else:
			print("  PASS: RosterCount label matches active member count (" + count_text + ")")
	else:
		failures.append("VAL-ROSTER-001: RosterCount label node not found")

	# ── VAL-ROSTER-002: Single-target selection ───────────────────────────────
	print("\n-- VAL-ROSTER-002: Single-target selection --")

	# Verify game script exposes selected_roster_member_id.
	if not "selected_roster_member_id" in game:
		failures.append("VAL-ROSTER-002: Game node does not have 'selected_roster_member_id' property")
		_report(failures)
		return

	# Initially no member should be selected.
	if game.selected_roster_member_id != -1:
		failures.append(
			"VAL-ROSTER-002: Initial selected_roster_member_id is not -1 (got "
			+ str(game.selected_roster_member_id) + ")"
		)
	else:
		print("  PASS: Initial selection is -1 (none)")

	# Select the first member.
	var first_member: Dictionary = active_members[0]
	var first_id: int = first_member["id"]
	game._on_roster_row_selected(first_id)
	await get_tree().process_frame

	if game.selected_roster_member_id != first_id:
		failures.append(
			"VAL-ROSTER-002: After selecting first member (id=" + str(first_id)
			+ "), selected_roster_member_id = " + str(game.selected_roster_member_id)
		)
	else:
		print("  PASS: First member selected (id=" + str(first_id) + ")")

	# Select a second member – should replace first (single-target).
	if active_members.size() < 2:
		failures.append("VAL-ROSTER-002: Need at least 2 members to test single-target replacement")
	else:
		var second_member: Dictionary = active_members[1]
		var second_id: int = second_member["id"]
		game._on_roster_row_selected(second_id)
		await get_tree().process_frame

		if game.selected_roster_member_id != second_id:
			failures.append(
				"VAL-ROSTER-002: After selecting second member (id=" + str(second_id)
				+ "), selected_roster_member_id = " + str(game.selected_roster_member_id)
				+ " (should have replaced first)"
			)
		else:
			print("  PASS: Second member replaces first selection (id=" + str(second_id) + ")")

		# First member should no longer be considered selected.
		if game.selected_roster_member_id == first_id:
			failures.append(
				"VAL-ROSTER-002: First member id=" + str(first_id)
				+ " is still 'selected' after selecting second"
			)
		else:
			print("  PASS: First member is no longer selected after second is chosen")

	# ── VAL-ROSTER-002: Selection invalidation when selected member leaves ────
	print("\n-- VAL-ROSTER-002: Selection invalidation on member departure --")

	# Ensure a member is selected; use active_members[2] if available to avoid
	# reusing the member already selected in the previous step (id=2), which
	# would toggle-deselect instead of selecting.
	var departure_member: Dictionary = {}
	var departure_idx: int = -1
	for idx in range(active_members.size()):
		var cand: Dictionary = active_members[idx]
		var cand_id: int = cand["id"]
		# Only consider members still in the active roster.
		if not MemberGenerator.get_member(cand_id).is_empty():
			departure_member = cand
			departure_idx = idx
			break
	
	if departure_member.is_empty():
		failures.append("VAL-ROSTER-002: No available member for departure test")
	else:
		var target_id: int = departure_member["id"]
		# Force-set the selection directly to avoid toggle-off when member is
		# already selected from a prior test step.
		game.selected_roster_member_id = -1  # clear first
		game._on_roster_row_selected(target_id)
		await get_tree().process_frame

		if game.selected_roster_member_id != target_id:
			failures.append("VAL-ROSTER-002: Setup: could not select target member id=" + str(target_id))
		else:
			print("  PASS: Setup: target member selected (id=" + str(target_id) + ")")

			# Remove the selected member from the active roster.
			var removed: bool = MemberGenerator.remove_member(target_id)
			if not removed:
				failures.append("VAL-ROSTER-002: MemberGenerator.remove_member(" + str(target_id) + ") returned false")
			else:
				# member_left signal should fire, triggering _on_member_left → _invalidate_roster_selection.
				await get_tree().process_frame
				await get_tree().process_frame

				if game.selected_roster_member_id == target_id:
					failures.append(
						"VAL-ROSTER-002: selected_roster_member_id still points to removed member id="
						+ str(target_id) + " (should have been cleared to -1)"
					)
				elif game.selected_roster_member_id != -1:
					# Non -1 fallback is also acceptable if deterministic retargeting is in place,
					# but the selected member must be in the current active roster.
					var new_target_id: int = game.selected_roster_member_id
					var new_member: Dictionary = MemberGenerator.get_member(new_target_id)
					if new_member.is_empty():
						failures.append(
							"VAL-ROSTER-002: After removal, selection retargeted to id="
							+ str(new_target_id) + " which is not in active roster"
						)
					else:
						print("  PASS: Selection retargeted to valid member id=" + str(new_target_id))
				else:
					print("  PASS: Selection cleared to -1 after selected member removed")

				# Verify roster count decreased by 1.
				var new_count: int = MemberGenerator.get_member_count()
				if new_count != active_count - 1:
					failures.append(
						"VAL-ROSTER-002: Member count after removal is " + str(new_count)
						+ " (expected " + str(active_count - 1) + ")"
					)
				else:
					print("  PASS: Member count decremented to " + str(new_count))

				# Verify roster UI count label was updated.
				if roster_count_label != null:
					var count_text: String = roster_count_label.text.strip_edges()
					var expected: String = str(new_count) + "人"
					if count_text != expected:
						failures.append(
							"VAL-ROSTER-002: RosterCount label after removal = '"
							+ count_text + "', expected '" + expected + "'"
						)
					else:
						print("  PASS: RosterCount label updated after removal (" + count_text + ")")

	# ── VAL-ROSTER-002: Clicking already-selected member deselects ───────────
	print("\n-- VAL-ROSTER-002: Clicking same member deselects --")

	# Pick any remaining member.
	var remaining: Array[Dictionary] = MemberGenerator.get_members_data()
	if not remaining.is_empty():
		var rem_id: int = remaining[0]["id"]
		game._on_roster_row_selected(rem_id)
		await get_tree().process_frame

		if game.selected_roster_member_id != rem_id:
			failures.append("VAL-ROSTER-002: Setup for deselect test failed")
		else:
			# Click same member again – should toggle off.
			game._on_roster_row_selected(rem_id)
			await get_tree().process_frame

			if game.selected_roster_member_id != -1:
				failures.append(
					"VAL-ROSTER-002: Clicking already-selected member should deselect (id="
					+ str(rem_id) + "), but selected_roster_member_id = "
					+ str(game.selected_roster_member_id)
				)
			else:
				print("  PASS: Clicking same member again deselects (toggle off)")
	else:
		print("  SKIP: No members remaining for deselect test")

	_report(failures)


func _report(failures: Array[String]) -> void:
	print("\n=== Roster Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
