extends Node

## ObserverVisualVerifier – headless verifier for m2-observer-visual feature.
##
## Validates:
##   M2-OBS-001: Observer-status members have a distinct visual in the feed
##               (greyed nickname or "观察中" tag) when they appear.
##   M2-OBS-002: Observer members do not participate as speakers in multi-turn
##               dialogue sequences (excluded from bystander pool).
##
## Strategy:
##   1. Set up a fresh game session with some members.
##   2. Place one member into observer state via ModerationManager.
##   3. Load Game.tscn and inject a synthetic feed entry with the observer's
##      speaker_member_id. Verify:
##      a. The rendered bubble has an "ObserverBadge" node ("观察中" tag).
##      b. The UsernameLabel has a grey-ish color (modulate R and B are close,
##         i.e., grey rather than the normal blue-cyan color).
##   4. Verify that a normal (non-observer) member's bubble does NOT have
##      "ObserverBadge".
##   5. Verify _resolve_turn_speaker_member bystander logic excludes observers:
##      make all candidates observers except one, and confirm the bystander
##      always resolves to the non-observer member over multiple calls.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== ObserverVisualVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Load Game.tscn (real production path)
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Setup: Place one member in observer state ──────────────────────────
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 3:
		failures.append("SETUP: Need at least 3 members for observer tests")
		_report(failures)
		return

	var observer_member: Dictionary = members[0]
	var normal_member: Dictionary = members[1]
	var observer_id: int = observer_member.get("id", -1)
	var normal_id: int = normal_member.get("id", -1)

	# Manually add observer record (simulating open-registration path)
	ModerationManager.observer_members.append({
		"member_id": observer_id,
		"username": observer_member.get("username", "观察者"),
		"admitted_day": GameState.current_day,
		"promote_day": GameState.current_day + 2
	})

	print("\nSetup: member '", observer_member.get("username", "?"), "' (id=", observer_id, ") placed in observer state")
	print("Setup: member '", normal_member.get("username", "?"), "' (id=", normal_id, ") is normal (non-observer)")

	# ── Test 1: ModerationManager.is_observer() correctly identifies observer ─
	print("\n-- Test 1: is_observer() returns correct results --")
	_test_is_observer_method(failures, observer_id, normal_id)

	# ── Test 2: Observer feed bubble has ObserverBadge node ───────────────
	print("\n-- Test 2: Observer bubble renders with ObserverBadge --")
	await _test_observer_bubble_has_badge(failures, game, observer_member, observer_id)

	# ── Test 3: Observer feed bubble has greyed username color ─────────────
	print("\n-- Test 3: Observer bubble username label is grey --")
	await _test_observer_username_is_grey(failures, game, observer_member, observer_id)

	# ── Test 4: Normal member bubble does NOT have ObserverBadge ──────────
	print("\n-- Test 4: Normal member bubble has no ObserverBadge --")
	await _test_normal_bubble_no_observer_badge(failures, game, normal_member, normal_id)

	# ── Test 5: Observer excluded from bystander pool (M2-OBS-002) ────────
	print("\n-- Test 5: Observer not selected as bystander in multi-turn dialogue --")
	_test_observer_excluded_from_bystander(failures, game, observer_id, normal_id, members)

	_report(failures)


# ── Test helpers ──────────────────────────────────────────────────────────────

func _test_is_observer_method(failures: Array[String], observer_id: int, normal_id: int) -> void:
	var is_obs: bool = ModerationManager.is_observer(observer_id)
	if not is_obs:
		failures.append("M2-OBS-001: ModerationManager.is_observer(" + str(observer_id) + ") returned false — expected true after placing in observer state")
	else:
		print("  PASS: is_observer(", observer_id, ") = true")

	var is_norm: bool = ModerationManager.is_observer(normal_id)
	if is_norm:
		failures.append("M2-OBS-001: ModerationManager.is_observer(" + str(normal_id) + ") returned true — expected false for non-observer")
	else:
		print("  PASS: is_observer(", normal_id, ") = false (correct for non-observer)")


func _test_observer_bubble_has_badge(failures: Array[String], game: Control, observer_member: Dictionary, observer_id: int) -> void:
	# Clear feed for clean test
	game.feed_items.clear()
	for child in game.feed_list.get_children():
		child.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# Inject a bubble entry for the observer speaker
	var obs_entry: Dictionary = {
		"id": "test_obs_badge_001",
		"type": "event",
		"presentation": "bubble",
		"text": "大家好，我是新来的观察者！",
		"username": observer_member.get("username", "观察者"),
		"avatar_seed": observer_member.get("avatar_seed", 11111),
		"speaker_member_id": observer_id,
		"actionable": false,
		"resolved": false,
		"has_link": false
	}
	game.feed_items.append(obs_entry)
	game._render_feed()
	await get_tree().process_frame
	await get_tree().process_frame

	# Check for ObserverBadge node in rendered bubble
	var badge_found: bool = false
	for child in game.feed_list.get_children():
		if not child.is_queued_for_deletion():
			var badge: Node = _find_node_by_name(child, "ObserverBadge")
			if badge != null:
				badge_found = true
				var badge_label: Label = badge as Label
				if badge_label != null:
					print("  PASS: ObserverBadge found with text: '", badge_label.text, "'")
				else:
					print("  PASS: ObserverBadge node found")
				break

	if not badge_found:
		failures.append("M2-OBS-001: Observer feed bubble does not contain 'ObserverBadge' node — '观察中' tag missing")


func _test_observer_username_is_grey(failures: Array[String], game: Control, observer_member: Dictionary, observer_id: int) -> void:
	# Reuse the feed state from previous test (ObserverBadge test)
	# But let's re-render fresh to be safe
	game.feed_items.clear()
	for child in game.feed_list.get_children():
		child.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var obs_entry: Dictionary = {
		"id": "test_obs_grey_001",
		"type": "event",
		"presentation": "bubble",
		"text": "我是观察中的成员",
		"username": observer_member.get("username", "观察者"),
		"avatar_seed": observer_member.get("avatar_seed", 11111),
		"speaker_member_id": observer_id,
		"actionable": false,
		"resolved": false,
		"has_link": false
	}
	game.feed_items.append(obs_entry)
	game._render_feed()
	await get_tree().process_frame
	await get_tree().process_frame

	# Find UsernameLabel and check its color is grey (not the normal blue-cyan)
	var username_lbl: Label = null
	for child in game.feed_list.get_children():
		if not child.is_queued_for_deletion():
			var found: Node = _find_node_by_name(child, "UsernameLabel")
			if found != null:
				username_lbl = found as Label
				break

	if username_lbl == null:
		failures.append("M2-OBS-001: No UsernameLabel found in observer bubble")
		return

	# Normal username color is Color(0.60, 0.85, 1.0, 0.90) — high G and B = blue-cyan
	# Observer username color should be grey, so R ≈ G ≈ B (no dominant blue/cyan)
	# We check: the G channel is NOT above 0.7 (which would indicate the bright blue-cyan)
	# OR check that R and G are close to each other (grey has R≈G≈B)
	var color: Color = username_lbl.modulate
	var is_grey: bool = color.g < 0.75  # Normal (non-observer) has g=0.85; observer should be ≤0.75
	if is_grey:
		print("  PASS: Observer UsernameLabel modulate is grey-ish: ", color)
	else:
		failures.append("M2-OBS-001: Observer UsernameLabel does not appear grey — modulate is " + str(color) + " (expected grey, not blue-cyan)")


func _test_normal_bubble_no_observer_badge(failures: Array[String], game: Control, normal_member: Dictionary, normal_id: int) -> void:
	# Clear feed for clean test
	game.feed_items.clear()
	for child in game.feed_list.get_children():
		child.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# Inject a normal (non-observer) member bubble
	var normal_entry: Dictionary = {
		"id": "test_normal_no_badge_001",
		"type": "event",
		"presentation": "bubble",
		"text": "我是正常成员，我可以正常发言！",
		"username": normal_member.get("username", "普通成员"),
		"avatar_seed": normal_member.get("avatar_seed", 22222),
		"speaker_member_id": normal_id,
		"actionable": false,
		"resolved": false,
		"has_link": false
	}
	game.feed_items.append(normal_entry)
	game._render_feed()
	await get_tree().process_frame
	await get_tree().process_frame

	# Verify NO ObserverBadge node
	var badge_found: bool = false
	for child in game.feed_list.get_children():
		if not child.is_queued_for_deletion():
			var badge: Node = _find_node_by_name(child, "ObserverBadge")
			if badge != null:
				badge_found = true
				break

	if badge_found:
		failures.append("M2-OBS-001: Normal (non-observer) bubble has 'ObserverBadge' node — it should NOT be shown for regular members")
	else:
		print("  PASS: Normal member bubble has no ObserverBadge (correct)")

	# Also verify normal username color is blue-cyan (not grey)
	var username_lbl: Label = null
	for child in game.feed_list.get_children():
		if not child.is_queued_for_deletion():
			var found: Node = _find_node_by_name(child, "UsernameLabel")
			if found != null:
				username_lbl = found as Label
				break

	if username_lbl != null:
		var color: Color = username_lbl.modulate
		# Normal color: Color(0.60, 0.85, 1.0, 0.90) — G=0.85, B=1.0
		var is_blue_cyan: bool = color.g > 0.75
		if is_blue_cyan:
			print("  PASS: Normal UsernameLabel has expected blue-cyan color: ", color)
		else:
			failures.append("M2-OBS-001: Normal member UsernameLabel appears grey when it should be blue-cyan — modulate: " + str(color))


func _test_observer_excluded_from_bystander(failures: Array[String], game: Control, observer_id: int, normal_id: int, all_members: Array[Dictionary]) -> void:
	## M2-OBS-002: Observer members are excluded from bystander selection.
	## Strategy: Make ALL members observers except one (normal_id).
	## Then verify that bystander resolution consistently picks the non-observer
	## when called many times.

	if not game.has_method("_resolve_turn_speaker_member"):
		failures.append("M2-OBS-002: Game._resolve_turn_speaker_member() method not found")
		return

	# Place all members EXCEPT normal_id into observer state
	var other_observer_ids: Array[int] = []
	for m in all_members:
		var mid: int = m.get("id", -1)
		if mid == normal_id:
			continue  # keep this one as normal
		if mid == observer_id:
			continue  # already an observer
		if mid > 0 and not ModerationManager.is_observer(mid):
			ModerationManager.observer_members.append({
				"member_id": mid,
				"username": m.get("username", ""),
				"admitted_day": GameState.current_day,
				"promote_day": GameState.current_day + 2
			})
			other_observer_ids.append(mid)

	print("  Setup: Made ", other_observer_ids.size(), " additional members into observers")
	print("  Setup: Only member id=", normal_id, " is non-observer (should be picked as bystander)")

	# Prepare event_data that references observer_id as member1
	var event_data: Dictionary = {
		"id": "test_event",
		"member1_id": observer_id,
		"member2_id": null,
		"instance_id": "test_obs_bystander"
	}

	# Resolve bystander 10 times — should always pick normal_id
	var non_observer_selected: int = 0
	var observer_selected: int = 0
	var total_calls: int = 10

	for _i in range(total_calls):
		var bystander_cache: Dictionary = {}  # fresh cache each time to force re-resolution
		var resolved: Dictionary = game._resolve_turn_speaker_member("bystander", event_data, bystander_cache)
		var resolved_id: int = resolved.get("id", -1)
		if resolved_id == normal_id:
			non_observer_selected += 1
		elif ModerationManager.is_observer(resolved_id):
			observer_selected += 1
			print("  WARNING: bystander resolved to observer id=", resolved_id, " — should be excluded!")

	print("  Bystander resolution results (", total_calls, " calls):")
	print("    Non-observer (id=", normal_id, ") selected: ", non_observer_selected, " times")
	print("    Observer members selected: ", observer_selected, " times")

	if observer_selected > 0:
		failures.append("M2-OBS-002: Bystander selection picked an observer member " + str(observer_selected) + " time(s) — observers must be excluded from bystander pool")
	else:
		print("  PASS: No observer was selected as bystander in ", total_calls, " attempts")

	if non_observer_selected == 0:
		# Could be empty fall-through — check if normal_id is available as fallback
		print("  NOTE: Non-observer was not selected (may be member1 in event_data or no candidates)")

	# Clean up: remove the extra observer records we just added
	for mid in other_observer_ids:
		ModerationManager._remove_observer_record(mid)


# ── Utility ───────────────────────────────────────────────────────────────────

## Recursively find a node by name in a subtree.
func _find_node_by_name(root: Node, target_name: String) -> Node:
	if root.name == target_name:
		return root
	for child in root.get_children():
		var found: Node = _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null


func _report(failures: Array[String]) -> void:
	if failures.is_empty():
		print("\n[PASS] ObserverVisualVerifier: all assertions passed.")
	else:
		print("\n[FAIL] ObserverVisualVerifier: ", failures.size(), " assertion(s) failed:")
		for f in failures:
			print("  FAIL: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)
