extends Node

## Headless feed-instance and overlay-pause verifier.
## Covers:
##   - Per-instance feed identity: repeated event-template instances each get
##     a unique instance_id and both remain visible/resolvable in the feed.
##   - Feed deduplication keys by instance_id, not template id.
##   - Urgent overlays pause progression while open.
##   - Urgent overlays restore the same shell context after dismissal.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Feed Instance & Overlay Pause Verification ===")
	var failures: Array[String] = []

	# ── Initialise fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)

	# ── 1. EventManager assigns distinct instance_ids ────────────────────────
	print("\n-- 1. Per-instance identities in EventManager --")
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()

	var members: Array = MemberGenerator.get_members_data()

	# Trigger the same event template twice in a row.
	# To guarantee two firings of the same template, pin the pool to one entry.
	var single_template: Dictionary = {
		"id": "troll_post",
		"title": "可疑发言",
		"text": "用户 {member1} 发布了一条测试链接。",
		"category": "moderation",
		"choices": [
			{"text": "删除", "outcomes": [{"stat": "morale", "amount": 5}]}
		]
	}
	EventManager.events_pool = [single_template]
	EventManager.recent_events.clear()

	# Trigger the event twice
	var ev1: Dictionary = EventManager.trigger_random_event(members)
	# Must clear recent_events so the same template can fire again
	EventManager.recent_events.clear()
	var ev2: Dictionary = EventManager.trigger_random_event(members)

	if ev1.is_empty():
		failures.append("INSTANCE-1: First trigger_random_event returned empty")
	else:
		print("  PASS: First event triggered (template id = " + str(ev1.get("id", "?")) + ")")

	if ev2.is_empty():
		failures.append("INSTANCE-2: Second trigger_random_event returned empty")
	else:
		print("  PASS: Second event triggered (template id = " + str(ev2.get("id", "?")) + ")")

	# Both must have instance_ids
	var iid1: String = ev1.get("instance_id", "")
	var iid2: String = ev2.get("instance_id", "")

	if iid1 == "":
		failures.append("INSTANCE-IID1: First instance has no instance_id")
	else:
		print("  PASS: First instance has instance_id: " + iid1)

	if iid2 == "":
		failures.append("INSTANCE-IID2: Second instance has no instance_id")
	else:
		print("  PASS: Second instance has instance_id: " + iid2)

	if iid1 != "" and iid2 != "" and iid1 == iid2:
		failures.append("INSTANCE-UNIQUE: Both instances share the same instance_id (should be distinct): " + iid1)
	else:
		print("  PASS: Both instances have distinct instance_ids")

	# ── 2. Feed deduplication preserves both instances ───────────────────────
	print("\n-- 2. Feed deduplication by instance_id --")

	# Reset EventManager to have both events pending
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	EventManager.trigger_random_event(members)
	EventManager.recent_events.clear()
	EventManager.trigger_random_event(members)

	if EventManager.pending_events.size() < 2:
		failures.append("DEDUP-SETUP: Expected 2 pending events after two triggers, got " + str(EventManager.pending_events.size()))
	else:
		print("  PASS: EventManager has " + str(EventManager.pending_events.size()) + " pending events")

	# Instantiate Game scene and let it build the feed
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("DEDUP-LOAD: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# Manually inject the two pending events from the test setup into the feed.
	# The game may have surfaced its own events during _ready; we add ours on top.
	var pending_before: int = game.feed_items.size()

	# Inject both test instances into EventManager pending and refresh
	var test_iid1: String = "test_instance_aaa"
	var test_iid2: String = "test_instance_bbb"
	var test_ev1: Dictionary = {
		"id": "troll_post",
		"instance_id": test_iid1,
		"title": "可疑发言",
		"text": "测试实例A",
		"category": "moderation",
		"choices": [{"text": "删除A", "outcomes": [{"stat": "morale", "amount": 1}]}]
	}
	var test_ev2: Dictionary = {
		"id": "troll_post",
		"instance_id": test_iid2,
		"title": "可疑发言",
		"text": "测试实例B",
		"category": "moderation",
		"choices": [{"text": "删除B", "outcomes": [{"stat": "morale", "amount": 1}]}]
	}
	EventManager.pending_events.append(test_ev1)
	EventManager.pending_events.append(test_ev2)

	# Trigger a feed refresh as inbox_updated would
	game._on_inbox_updated()
	await get_tree().process_frame

	# Count how many actionable unresolved feed entries map to our test instances
	var found_iids: Dictionary = {}
	for entry in game.feed_items:
		if entry.get("actionable", false) and not entry.get("resolved", false):
			var eid_in_feed: String = entry.get("event_instance_id", "")
			if eid_in_feed in [test_iid1, test_iid2]:
				found_iids[eid_in_feed] = true

	if not found_iids.has(test_iid1):
		failures.append("DEDUP-IID1: Test instance '" + test_iid1 + "' not found in feed")
	else:
		print("  PASS: Test instance '" + test_iid1 + "' present in feed")

	if not found_iids.has(test_iid2):
		failures.append("DEDUP-IID2: Test instance '" + test_iid2 + "' not found in feed (deduplication collapsed same-template instances)")
	else:
		print("  PASS: Test instance '" + test_iid2 + "' present in feed (both instances visible)")

	# ── 3. Both instances are independently resolvable ───────────────────────
	print("\n-- 3. Independent resolution of repeated template instances --")

	# Find the feed entry IDs for our two test instances
	var feed_entry_id1: String = ""
	var feed_entry_id2: String = ""
	for entry in game.feed_items:
		if entry.get("event_instance_id", "") == test_iid1 and not entry.get("resolved", false):
			feed_entry_id1 = entry["id"]
		elif entry.get("event_instance_id", "") == test_iid2 and not entry.get("resolved", false):
			feed_entry_id2 = entry["id"]

	if feed_entry_id1 == "":
		failures.append("RESOLVE-FIND1: Could not find feed entry for test_iid1")
	if feed_entry_id2 == "":
		failures.append("RESOLVE-FIND2: Could not find feed entry for test_iid2")

	if feed_entry_id1 != "" and feed_entry_id2 != "":
		# Resolve the first instance
		game._on_choice_selected(feed_entry_id1, test_iid1, 0)
		await get_tree().process_frame

		# Check that the first is resolved
		var first_resolved: bool = false
		var second_still_unresolved: bool = false
		for entry in game.feed_items:
			if entry["id"] == feed_entry_id1 and entry.get("resolved", false):
				first_resolved = true
			if entry["id"] == feed_entry_id2 and not entry.get("resolved", false):
				second_still_unresolved = true

		if not first_resolved:
			failures.append("RESOLVE-FIRST: First instance not marked resolved after _on_choice_selected")
		else:
			print("  PASS: First instance resolved")

		if not second_still_unresolved:
			failures.append("RESOLVE-SECOND-UNAFFECTED: Second instance incorrectly resolved when first was resolved")
		else:
			print("  PASS: Second instance still unresolved after first resolved")

		# Now resolve the second instance
		game._on_choice_selected(feed_entry_id2, test_iid2, 0)
		await get_tree().process_frame

		var second_resolved: bool = false
		for entry in game.feed_items:
			if entry["id"] == feed_entry_id2 and entry.get("resolved", false):
				second_resolved = true

		if not second_resolved:
			failures.append("RESOLVE-SECOND: Second instance not resolved after _on_choice_selected")
		else:
			print("  PASS: Second instance also resolved independently")

	# ── 4. Urgent overlay pauses progression ─────────────────────────────────
	print("\n-- 4. Urgent overlay pauses progression --")

	GameState.initialize_new_game()
	GameState.set_pacing_mode("normal")

	# Simulate an urgent alert
	game._on_urgent_alert("member_count", "成员数量过低！群组濒临解散。")
	await get_tree().process_frame

	if GameState.pacing_mode != "pause":
		failures.append("OVERLAY-PAUSE: Pacing not paused after urgent alert (mode = '" + GameState.pacing_mode + "')")
	else:
		print("  PASS: Pacing paused during urgent alert ('pause' mode set)")

	# Verify progression truly halts: tick with large delta, day should not advance
	var day_before_tick: int = GameState.current_day
	GameState.tick_pacing(100.0)
	if GameState.current_day != day_before_tick:
		failures.append("OVERLAY-HALT: Day advanced during overlay pause (was " + str(day_before_tick) + ", now " + str(GameState.current_day) + ")")
	else:
		print("  PASS: Day did not advance during overlay pause (100s simulated)")

	# ── 5. Shell context restored after overlay dismissed ────────────────────
	print("\n-- 5. Shell context restored after overlay dismissed --")

	# Pre-overlay context is captured in game._pre_overlay_pacing
	var expected_pacing: String = game._pre_overlay_pacing
	print("  Pre-overlay pacing captured: '" + expected_pacing + "'")

	# Verify pre_overlay_unresolved_count was captured
	var pre_count: int = game._pre_overlay_unresolved_count
	print("  Pre-overlay unresolved count captured: " + str(pre_count))

	# Dismiss the overlay by calling _on_overlay_dismissed
	game._on_overlay_dismissed()
	await get_tree().process_frame

	if GameState.pacing_mode != expected_pacing:
		failures.append("OVERLAY-RESTORE: Pacing not restored after dismissal (expected '" + expected_pacing + "', got '" + GameState.pacing_mode + "')")
	else:
		print("  PASS: Pacing mode restored to '" + expected_pacing + "' after overlay dismissed")

	# ── 6. Weekly summary also pauses progression ────────────────────────────
	print("\n-- 6. Weekly summary pauses progression --")

	GameState.initialize_new_game()
	GameState.set_pacing_mode("fast")
	var ws_pacing_before: String = GameState.pacing_mode

	game._pre_overlay_pacing = ""  # reset sentinel
	game._show_weekly_summary()
	await get_tree().process_frame

	if GameState.pacing_mode != "pause":
		failures.append("WEEKLY-PAUSE: Pacing not paused after weekly summary shown (mode = '" + GameState.pacing_mode + "')")
	else:
		print("  PASS: Pacing paused during weekly summary ('pause' mode set)")

	if game._pre_overlay_pacing != "fast":
		failures.append("WEEKLY-CTX: Pre-overlay pacing not captured as 'fast' (got '" + game._pre_overlay_pacing + "')")
	else:
		print("  PASS: Pre-overlay pacing captured as 'fast' before weekly summary")

	# Dismiss weekly summary overlay and verify restoration
	game._on_overlay_dismissed()
	if GameState.pacing_mode != "fast":
		failures.append("WEEKLY-RESTORE: Pacing not restored to 'fast' after weekly summary dismissed (got '" + GameState.pacing_mode + "')")
	else:
		print("  PASS: Pacing restored to 'fast' after weekly summary dismissed")

	_report(failures)

func _report(failures: Array[String]) -> void:
	print("\n=== Feed Instance & Overlay Pause Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
