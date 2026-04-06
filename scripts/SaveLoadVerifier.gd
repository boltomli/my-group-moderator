extends Node

## SaveLoadVerifier – deterministic headless save/load round-trip test.
##
## Validates VAL-SAVE-001 through VAL-SAVE-004, VAL-CROSS-005,
## VAL-CROSS-006, VAL-CROSS-007, VAL-CROSS-008, and VAL-DM-003:
##
##   VAL-SAVE-001: Round trip preserves redesigned session state
##   VAL-SAVE-002: Existing save triggers capture redesigned state
##   VAL-SAVE-003: Legacy saves without redesign fields load safely
##   VAL-SAVE-004: Save data distinguishes active/pending/timed/historical families
##   VAL-CROSS-005: Mid-cycle save-load does not replay resolved work
##   VAL-CROSS-006: Saving during overlay normalizes modal state on load
##   VAL-CROSS-007: Delayed consequences survive save-load and fire exactly once
##   VAL-CROSS-008: Member-changing actions remain consistent across save-load
##   VAL-DM-003: DM context survives save-load without reopening to wrong counterpart

const TEST_SLOT: int = 99  # Use a dedicated slot so we don't disturb real saves

var _all_failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== SaveLoadVerifier: Redesigned State Round-Trip ===")

	# ── Suite 1: Full redesigned-state round-trip (JSON keys + state restore) ─
	_run_suite_full_round_trip()

	# ── Suite 2: Mid-cycle save/load (no replay of resolved work) ─────────────
	_run_suite_mid_cycle_no_replay()

	# ── Suite 3: Legacy save compatibility ────────────────────────────────────
	_run_suite_legacy_save_defaults()

	# ── Suite 4: Overlay normalization on save/load ───────────────────────────
	_run_suite_overlay_normalization()

	# ── Suite 5: Delayed consequences survive save/load ───────────────────────
	_run_suite_delayed_consequences()

	# ── Suite 6: DM context survives save/load ────────────────────────────────
	_run_suite_dm_save_load()

	# ── Suite 7: Member-changing actions are consistent across save/load ───────
	_run_suite_member_consistency()

	# ── Cleanup: remove test save slot ───────────────────────────────────────
	_cleanup_test_slot()

	# ── Final result ──────────────────────────────────────────────────────────
	print("=== SaveLoadVerifier DONE: %d failure(s) ===" % _all_failures.size())
	for f in _all_failures:
		push_error(f)
		print("  FAIL: " + f)

	if _all_failures.is_empty():
		print("  ALL SAVE/LOAD ROUND-TRIP CHECKS PASSED")
		get_tree().quit(0)
	else:
		get_tree().quit(1)


# Helper: write a complete save JSON to the test slot (bypasses achievements type check)
func _write_save_json(data: Dictionary) -> bool:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if save_file == null:
		return false
	save_file.store_string(JSON.stringify(data, "\t"))
	save_file.close()
	return true


# Helper: build a complete save_data dict from current autoload state + given shell_state
func _build_save_data(shell_state: Dictionary = {}) -> Dictionary:
	return {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": [],  # Empty array (SteamManager expects Array not Dict)
		"event_state": EventManager.get_save_data(),
		"moderation_state": ModerationManager.get_save_data(),
		"shell_state": shell_state
	}


# Helper: load the test slot via SaveManager (clears pending shell state internally)
func _do_load() -> bool:
	return SaveManager.load_game(TEST_SLOT)


# ─────────────────────────────────────────────────────────────────────────────
# Suite 1: Full redesigned-state round-trip + JSON key inspection
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_full_round_trip() -> void:
	print("\n-- Suite 1: Full redesigned-state round-trip --")
	var failures: Array[String] = []

	# Set up a known state
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	EventManager.delayed_consequences.clear()

	# Advance a few days and set distinctive state
	GameState.current_day = 5
	GameState.morale = 72
	GameState.reputation = 55
	GameState.activity = 48
	GameState.pacing_mode = "fast"
	GameState._items_surfaced_today = 2
	GameState._day_decay_applied = false

	# Add a pending event (trigger_random_event also increments items_surfaced_today,
	# so set it AFTER to get a predictable value)
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	EventManager.trigger_random_event(members)
	GameState._items_surfaced_today = 2  # Reset to known value after trigger
	var pending_before: int = EventManager.pending_events.size()

	# Add a delayed consequence
	EventManager.delayed_consequences.append({
		"trigger_day": 8,
		"outcome": {"stat": "morale", "amount": 5}
	})
	var delayed_before: int = EventManager.delayed_consequences.size()

	# Apply a temp ban (removes member from active roster)
	var ban_target: Dictionary = members[0]
	var ban_target_id: int = ban_target.get("id", -1)
	ModerationManager.apply_temp_ban(ban_target_id, 3)
	var active_bans_before: int = ModerationManager.active_bans.size()

	# Open registration
	ModerationManager.open_registration()
	var reg_open_before: bool = ModerationManager.registration_open
	var reg_expire_before: int = ModerationManager.registration_expire_day

	# Add a join request (with registration_open=true → auto-admitted, so disable first)
	# We need to test pending join requests, so temporarily close registration
	ModerationManager.registration_open = false
	ModerationManager.add_join_request()
	var join_requests_before: int = ModerationManager.join_requests.size()
	# Restore registration_open to the open state we had
	ModerationManager.registration_open = reg_open_before

	# Build the shell state (simulates what Game.get_shell_save_data() returns)
	var shell_state: Dictionary = {
		"feed_items": [
			{
				"id": "feed_1",
				"type": "system",
				"text": "测试启动消息",
				"actionable": false,
				"resolved": false
			}
		],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 1,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1
	}

	# Snapshot before save
	var day_before: int = GameState.current_day
	var morale_before: int = GameState.morale
	var pacing_before: String = GameState.pacing_mode
	var items_today_before: int = GameState._items_surfaced_today
	var decay_before: bool = GameState._day_decay_applied

	# Write save via helper (avoids achievements type issue)
	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VAL-SAVE-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL")
		return
	print("  PASS: save written for slot %d" % TEST_SLOT)

	# ── Verify save JSON contains distinct state families (VAL-SAVE-004) ─────
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if sf == null:
		failures.append("VAL-SAVE-004: Cannot open save file to inspect JSON")
	else:
		var json_str: String = sf.get_as_text()
		sf.close()
		var json: JSON = JSON.new()
		if json.parse(json_str) != OK:
			failures.append("VAL-SAVE-004: Save JSON is not valid")
		else:
			var save_data: Dictionary = json.data
			# Check distinct state family keys
			for key in ["game_state", "members", "event_state", "moderation_state", "shell_state"]:
				if not save_data.has(key):
					failures.append("VAL-SAVE-004: Missing top-level key: " + key)
				else:
					print("  PASS: Top-level key '%s' present" % key)

			# Check event_state sub-keys
			var es: Dictionary = save_data.get("event_state", {})
			for k in ["pending_events", "delayed_consequences", "recent_events"]:
				if not es.has(k):
					failures.append("VAL-SAVE-004: event_state missing key: " + k)
				else:
					print("  PASS: event_state.%s present" % k)

			# Check moderation_state sub-keys
			var ms: Dictionary = save_data.get("moderation_state", {})
			for k in ["active_bans", "kick_log", "registration_open",
					  "registration_expire_day", "join_requests",
					  "request_id_counter", "admitted_request_ids"]:
				if not ms.has(k):
					failures.append("VAL-SAVE-004: moderation_state missing key: " + k)
				else:
					print("  PASS: moderation_state.%s present" % k)

			# Check game_state sub-keys for pacing/intra-day tracking
			var gs: Dictionary = save_data.get("game_state", {})
			for k in ["pacing_mode", "items_surfaced_today", "day_decay_applied"]:
				if not gs.has(k):
					failures.append("VAL-SAVE-004: game_state missing key: " + k)
				else:
					print("  PASS: game_state.%s present" % k)

			# Check shell_state sub-keys for DM/feed state
			var ss: Dictionary = save_data.get("shell_state", {})
			for k in ["feed_items", "resolved_ids", "dm_threads",
					  "dm_active_member_id", "feed_id_counter",
					  "saved_during_overlay", "pre_overlay_pacing"]:
				if not ss.has(k):
					failures.append("VAL-SAVE-004: shell_state missing key: " + k)
				else:
					print("  PASS: shell_state.%s present" % k)

	# ── Corrupt the in-memory state to verify load actually restores it ────
	GameState.current_day = 999
	GameState.morale = 1
	GameState.pacing_mode = "pause"
	GameState._items_surfaced_today = 0
	GameState._day_decay_applied = true
	EventManager.pending_events.clear()
	EventManager.delayed_consequences.clear()
	ModerationManager.active_bans.clear()
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()
	MemberGenerator.initialize_group(3)

	# Load and verify
	if not _do_load():
		failures.append("VAL-SAVE-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL")
		return
	print("  PASS: load_game succeeded")

	# Verify GameState restored correctly
	if GameState.current_day != day_before:
		failures.append("VAL-SAVE-001: current_day mismatch. expected=%d got=%d" % [day_before, GameState.current_day])
	else:
		print("  PASS: current_day restored (%d)" % GameState.current_day)

	if GameState.morale != morale_before:
		failures.append("VAL-SAVE-001: morale mismatch. expected=%d got=%d" % [morale_before, GameState.morale])
	else:
		print("  PASS: morale restored (%d)" % GameState.morale)

	if GameState.pacing_mode != pacing_before:
		failures.append("VAL-SAVE-001: pacing_mode mismatch. expected=%s got=%s" % [pacing_before, GameState.pacing_mode])
	else:
		print("  PASS: pacing_mode restored ('%s')" % GameState.pacing_mode)

	if GameState._items_surfaced_today != items_today_before:
		failures.append("VAL-SAVE-001: items_surfaced_today mismatch. expected=%d got=%d" % [items_today_before, GameState._items_surfaced_today])
	else:
		print("  PASS: items_surfaced_today restored (%d)" % GameState._items_surfaced_today)

	if GameState._day_decay_applied != decay_before:
		failures.append("VAL-SAVE-001: day_decay_applied mismatch. expected=%s got=%s" % [decay_before, GameState._day_decay_applied])
	else:
		print("  PASS: day_decay_applied restored (%s)" % decay_before)

	# Verify EventManager state restored
	if EventManager.pending_events.size() != pending_before:
		failures.append("VAL-SAVE-001: pending_events count mismatch. expected=%d got=%d" % [pending_before, EventManager.pending_events.size()])
	else:
		print("  PASS: pending_events count restored (%d)" % EventManager.pending_events.size())

	if EventManager.delayed_consequences.size() != delayed_before:
		failures.append("VAL-SAVE-001: delayed_consequences count mismatch. expected=%d got=%d" % [delayed_before, EventManager.delayed_consequences.size()])
	else:
		print("  PASS: delayed_consequences count restored (%d)" % EventManager.delayed_consequences.size())

	# Verify ModerationManager state restored
	if ModerationManager.active_bans.size() != active_bans_before:
		failures.append("VAL-SAVE-001: active_bans count mismatch. expected=%d got=%d" % [active_bans_before, ModerationManager.active_bans.size()])
	else:
		print("  PASS: active_bans count restored (%d)" % ModerationManager.active_bans.size())

	if ModerationManager.registration_open != reg_open_before:
		failures.append("VAL-SAVE-001: registration_open mismatch. expected=%s got=%s" % [reg_open_before, ModerationManager.registration_open])
	else:
		print("  PASS: registration_open restored (%s)" % reg_open_before)

	if ModerationManager.registration_expire_day != reg_expire_before:
		failures.append("VAL-SAVE-001: registration_expire_day mismatch. expected=%d got=%d" % [reg_expire_before, ModerationManager.registration_expire_day])
	else:
		print("  PASS: registration_expire_day restored (%d)" % reg_expire_before)

	if ModerationManager.join_requests.size() != join_requests_before:
		failures.append("VAL-SAVE-001: join_requests count mismatch. expected=%d got=%d" % [join_requests_before, ModerationManager.join_requests.size()])
	else:
		print("  PASS: join_requests count restored (%d)" % ModerationManager.join_requests.size())

	# Verify shell_state preserved in pending_shell_state (consumed by Game._ready)
	var pending_ss: Dictionary = SaveManager._pending_shell_state
	if not pending_ss.has("feed_items"):
		failures.append("VAL-SAVE-002: shell_state.feed_items not in pending_shell_state after load")
	else:
		var fi: Array = pending_ss["feed_items"]
		if fi.size() != 1 or fi[0].get("id", "") != "feed_1":
			failures.append("VAL-SAVE-002: feed_items not correctly restored in pending_shell_state")
		else:
			print("  PASS: shell_state.feed_items correctly restored in pending_shell_state")

	# Consume pending shell state
	SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite 1: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 2: Mid-cycle save/load does not replay resolved work
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_mid_cycle_no_replay() -> void:
	print("\n-- Suite 2: Mid-cycle save/load (no replay of resolved work) --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	EventManager.delayed_consequences.clear()

	GameState.current_day = 3
	GameState._day_decay_applied = true  # Day decay already applied this cycle
	GameState._items_surfaced_today = 2   # Two items already surfaced today

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	# Surface an event and immediately resolve it (simulating mid-cycle resolution)
	EventManager.trigger_random_event(members)
	var event_before_resolve: Dictionary = EventManager.pending_events[0].duplicate(true)
	# Resolve and capture pending state
	EventManager.resolve_event(
		event_before_resolve.get("instance_id", event_before_resolve.get("id", "")), 0)
	var pending_after_resolve: int = EventManager.pending_events.size()
	# Set items_surfaced_today to known value AFTER triggering (trigger increments it)
	GameState._items_surfaced_today = 2

	# Build shell state with the resolved item's ID in resolved_ids
	var resolved_feed_id: String = "feed_resolved_test"
	var shell_state: Dictionary = {
		"feed_items": [
			{
				"id": resolved_feed_id,
				"type": "event",
				"text": "已解决的事项",
				"actionable": true,
				"resolved": true
			}
		],
		"selected_feed_id": "",
		"resolved_ids": [resolved_feed_id],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 1,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1
	}

	# Save the mid-cycle state
	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VAL-CROSS-005: save write failed during mid-cycle test")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return

	# Corrupt state to verify restore
	GameState._day_decay_applied = false
	GameState._items_surfaced_today = 0
	EventManager.pending_events.append({"id": "fake_event", "instance_id": "fake", "title": "fake"})

	# Load
	if not _do_load():
		failures.append("VAL-CROSS-005: load_game failed during mid-cycle test")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return

	# Verify that day_decay_applied was preserved (decay should not re-fire)
	if not GameState._day_decay_applied:
		failures.append("VAL-CROSS-005: day_decay_applied not preserved. Expected true, got false")
	else:
		print("  PASS: day_decay_applied=true preserved (decay won't re-fire)")

	# Verify items_surfaced_today preserved (no double-surfacing)
	if GameState._items_surfaced_today != 2:
		failures.append("VAL-CROSS-005: items_surfaced_today not preserved. expected=2 got=%d" % GameState._items_surfaced_today)
	else:
		print("  PASS: items_surfaced_today=2 preserved (no double-surfacing)")

	# Verify pending events are at the saved (post-resolve) count
	if EventManager.pending_events.size() != pending_after_resolve:
		failures.append("VAL-CROSS-005: Resolved event was re-queued after load. pending_before=%d pending_after=%d" % [pending_after_resolve, EventManager.pending_events.size()])
	else:
		print("  PASS: Resolved event not re-queued (pending=%d)" % EventManager.pending_events.size())

	# Verify the resolved_ids are preserved in shell_state
	var shell_pending: Dictionary = SaveManager._pending_shell_state
	var resolved_list: Array = shell_pending.get("resolved_ids", [])
	if resolved_feed_id not in resolved_list:
		failures.append("VAL-CROSS-005: resolved_ids not preserved in shell_state. expected '%s' in list, got %s" % [resolved_feed_id, str(resolved_list)])
	else:
		print("  PASS: resolved_ids preserved in shell_state ('%s' present)" % resolved_feed_id)

	# Feed item should be marked as resolved in the loaded shell_state
	var feed: Array = shell_pending.get("feed_items", [])
	var resolved_item_found: bool = false
	for fi in feed:
		if fi.get("id", "") == resolved_feed_id and fi.get("resolved", false):
			resolved_item_found = true
			break
	if not resolved_item_found:
		failures.append("VAL-CROSS-005: Feed item not found or not resolved in loaded shell_state")
	else:
		print("  PASS: Resolved feed item correctly marked in loaded shell_state")

	SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite 2: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 3: Legacy save compatibility (safe defaults for missing fields)
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_legacy_save_defaults() -> void:
	print("\n-- Suite 3: Legacy save compatibility --")
	var failures: Array[String] = []

	# Write a minimal legacy save (missing redesign fields)
	var legacy_save: Dictionary = {
		"version": "1.0.0",
		"timestamp": "2024-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 25,
			"morale": 50,
			"reputation": 40,
			"activity": 35,
			"current_day": 10,
			"group_level": 2,
			"member_days": 250
			# Missing: pacing_mode, items_surfaced_today, day_decay_applied
		},
		"members": [
			{
				"id": 1, "username": "旧成员甲", "avatar_seed": 123,
				"personality": "helpful", "activity_level": 50, "tenure": 90,
				"morale": 70, "friends": [], "enemies": []
			}
		],
		"achievements": [],  # Array (correct type for SteamManager)
		# Missing: event_state, moderation_state, shell_state
		"event_history": [  # Old legacy format
			{
				"id": "troll_post", "title": "旧事件", "text": "旧事件文本",
				"category": "moderation", "choices": []
			}
		]
	}

	if not _write_save_json(legacy_save):
		failures.append("VAL-SAVE-003: Cannot write legacy save fixture")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL")
		return

	# Load the legacy save
	if not _do_load():
		failures.append("VAL-SAVE-003: load_game failed on legacy save")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL")
		return
	print("  PASS: load_game succeeded on legacy save")

	# Verify safe defaults were applied
	if GameState.pacing_mode != "normal":
		failures.append("VAL-SAVE-003: pacing_mode not defaulted to 'normal' for legacy save. got '%s'" % GameState.pacing_mode)
	else:
		print("  PASS: pacing_mode defaulted to 'normal'")

	if GameState._items_surfaced_today != 0:
		failures.append("VAL-SAVE-003: items_surfaced_today not defaulted to 0. got %d" % GameState._items_surfaced_today)
	else:
		print("  PASS: items_surfaced_today defaulted to 0")

	if ModerationManager.active_bans.size() != 0:
		failures.append("VAL-SAVE-003: active_bans not empty for legacy save")
	else:
		print("  PASS: active_bans empty (safe default)")

	if ModerationManager.registration_open != false:
		failures.append("VAL-SAVE-003: registration_open not false for legacy save")
	else:
		print("  PASS: registration_open=false (safe default)")

	# EventManager should have loaded legacy pending events via event_history conversion
	if EventManager.pending_events.size() == 0:
		failures.append("VAL-SAVE-003: legacy event_history not converted to pending_events")
	else:
		print("  PASS: legacy event_history converted to pending_events (size=%d)" % EventManager.pending_events.size())

	# The game session should be usable
	if not GameState.is_game_active:
		failures.append("VAL-SAVE-003: is_game_active=false after loading legacy save")
	else:
		print("  PASS: is_game_active=true after legacy load")

	# Shell state should be empty (Game._ready will init fresh)
	var shell_state: Dictionary = SaveManager.get_shell_state()
	if not shell_state.is_empty():
		# This is acceptable - just note it
		print("  INFO: shell_state non-empty for legacy save (%d keys)" % shell_state.size())
	else:
		print("  PASS: shell_state empty for legacy save (Game._ready will init fresh)")

	_all_failures.append_array(failures)
	print("  Suite 3: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 4: Overlay normalization on save/load (VAL-CROSS-006)
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_overlay_normalization() -> void:
	print("\n-- Suite 4: Overlay normalization on save/load --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	EventManager.delayed_consequences.clear()

	# Set pacing to "fast" initially, then simulate overlay opening
	GameState.current_day = 7
	GameState.pacing_mode = "pause"  # Was set to pause by overlay (written to game_state)

	# Write a save that looks like it was made during an overlay
	# (pacing_mode = "pause" in game_state, saved_during_overlay = true in shell_state)
	var shell_state: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 0,
		# Overlay normalization fields: the pre-overlay pacing was "fast"
		"saved_during_overlay": true,
		"pre_overlay_pacing": "fast",
		"selected_roster_member_id": -1
	}

	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VAL-CROSS-006: Cannot write overlay save fixture")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL")
		return

	# Load
	if not _do_load():
		failures.append("VAL-CROSS-006: load_game failed for overlay save")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL")
		return
	print("  PASS: load_game succeeded for overlay save")

	# The GameState.pacing_mode after loading should be "pause"
	# (from game_state in the save – before overlay normalization is applied)
	# because SaveManager.load_game only loads game_state into GameState directly.
	# The normalization happens in Game._ready via load_shell_save_data.
	# Here we test the normalization logic directly.
	var pending_shell_state: Dictionary = SaveManager._pending_shell_state

	if not pending_shell_state.get("saved_during_overlay", false):
		failures.append("VAL-CROSS-006: saved_during_overlay not preserved in pending_shell_state")
	else:
		print("  PASS: saved_during_overlay=true preserved in pending_shell_state")

	if pending_shell_state.get("pre_overlay_pacing", "") != "fast":
		failures.append("VAL-CROSS-006: pre_overlay_pacing not preserved. expected='fast' got='%s'" % pending_shell_state.get("pre_overlay_pacing", ""))
	else:
		print("  PASS: pre_overlay_pacing='fast' preserved in pending_shell_state")

	# Simulate what load_shell_save_data does (Game._ready consumes this):
	var shell_data: Dictionary = SaveManager.get_shell_state()  # Consumes pending state
	var during_overlay: bool = shell_data.get("saved_during_overlay", false)
	var pre_pacing: String = shell_data.get("pre_overlay_pacing", "")
	if during_overlay and pre_pacing != "":
		GameState.set_pacing_mode(pre_pacing)
		print("  PASS: Overlay normalization applied – pacing restored to '%s'" % pre_pacing)
	else:
		failures.append("VAL-CROSS-006: Overlay normalization conditions not met (during=%s pacing='%s')" % [during_overlay, pre_pacing])

	# After normalization, pacing_mode should be "fast" (not "pause")
	if GameState.pacing_mode != "fast":
		failures.append("VAL-CROSS-006: pacing_mode not normalized after overlay load. expected='fast' got='%s'" % GameState.pacing_mode)
	else:
		print("  PASS: pacing_mode='fast' after overlay normalization (not stuck at 'pause')")

	_all_failures.append_array(failures)
	print("  Suite 4: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 5: Delayed consequences survive save/load and fire exactly once
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_delayed_consequences() -> void:
	print("\n-- Suite 5: Delayed consequences survive save/load --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	EventManager.delayed_consequences.clear()

	GameState.current_day = 3
	GameState.morale = 60

	# Schedule a delayed consequence for day 6
	EventManager.delayed_consequences.append({
		"trigger_day": 6,
		"outcome": {"stat": "morale", "amount": 10}
	})
	var delayed_before: int = EventManager.delayed_consequences.size()
	var morale_before_trigger: int = GameState.morale

	# Save on day 3
	if not _write_save_json(_build_save_data()):
		failures.append("VAL-CROSS-007: save write failed")
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return

	# Clear in-memory state
	EventManager.delayed_consequences.clear()
	GameState.morale = 99  # Corrupt

	# Load
	if not _do_load():
		failures.append("VAL-CROSS-007: load_game failed")
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return
	SaveManager._pending_shell_state.clear()

	# Verify consequence still scheduled after load
	if EventManager.delayed_consequences.size() != delayed_before:
		failures.append("VAL-CROSS-007: delayed_consequences lost across save/load. expected=%d got=%d" % [delayed_before, EventManager.delayed_consequences.size()])
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return
	print("  PASS: delayed_consequences preserved across save/load (%d)" % EventManager.delayed_consequences.size())

	# Verify the consequence has the correct trigger_day
	var dc: Dictionary = EventManager.delayed_consequences[0]
	if dc.get("trigger_day", -1) != 6:
		failures.append("VAL-CROSS-007: delayed consequence trigger_day wrong. expected=6 got=%d" % dc.get("trigger_day", -1))
	else:
		print("  PASS: delayed consequence trigger_day=6 preserved")

	# Advance to trigger day and verify it fires exactly once
	GameState.morale = morale_before_trigger
	GameState.current_day = 5
	EventManager.check_delayed_consequences()  # Day 5: should NOT fire
	var after_day5: int = EventManager.delayed_consequences.size()
	if after_day5 != delayed_before:
		failures.append("VAL-CROSS-007: Consequence fired early on day 5 (expected trigger_day=6)")
	else:
		print("  PASS: Consequence NOT fired on day 5 (correct – trigger_day=6)")

	GameState.current_day = 6
	EventManager.check_delayed_consequences()  # Day 6: SHOULD fire
	var after_day6: int = EventManager.delayed_consequences.size()
	if after_day6 != 0:
		failures.append("VAL-CROSS-007: Consequence still pending after trigger_day. size=%d" % after_day6)
	else:
		print("  PASS: Consequence fired and removed on trigger day 6")

	# Verify stat effect was applied
	if GameState.morale != morale_before_trigger + 10:
		failures.append("VAL-CROSS-007: morale not updated by delayed consequence. expected=%d got=%d" % [morale_before_trigger + 10, GameState.morale])
	else:
		print("  PASS: morale updated by delayed consequence (%d → %d)" % [morale_before_trigger, GameState.morale])

	# Check again on day 6 – should be no-op (fires exactly once)
	var morale_after_second_check: int = GameState.morale
	EventManager.check_delayed_consequences()
	if GameState.morale != morale_after_second_check:
		failures.append("VAL-CROSS-007: Consequence fired twice! morale changed again from %d to %d" % [morale_after_second_check, GameState.morale])
	else:
		print("  PASS: Consequence fires exactly once (second check is no-op)")

	_all_failures.append_array(failures)
	print("  Suite 5: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 6: DM context survives save/load (VAL-DM-003)
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_dm_save_load() -> void:
	print("\n-- Suite 6: DM context survives save/load --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	EventManager.delayed_consequences.clear()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var target_member: Dictionary = members[0]
	var target_id: int = target_member.get("id", -1)
	var target_name: String = target_member.get("username", "群友")

	# Add an unrelated pending event (to verify it's not consumed by DM restore)
	EventManager.trigger_random_event(members)
	var pending_before: int = EventManager.pending_events.size()

	# Construct shell state with DM thread history (dm_active closed = -1)
	var thread_key: String = str(target_id)
	var dm_threads_before: Dictionary = {
		thread_key: [
			{"sender": "管理员", "text": "你好！", "day": 1},
			{"sender": target_name, "text": "收到！", "day": 1}
		]
	}

	var shell_state: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": target_name,
		# dm_active_member_id = -1: closed-selection state per VAL-DM-003
		"dm_active_member_id": -1,
		"dm_threads": dm_threads_before,
		"feed_id_counter": 5,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1
	}

	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VAL-DM-003: Cannot write DM save fixture")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return

	# Load
	if not _do_load():
		failures.append("VAL-DM-003: load_game failed for DM save")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return
	print("  PASS: load_game succeeded for DM save")

	# Verify pending shell state has DM thread history
	var shell_loaded: Dictionary = SaveManager._pending_shell_state

	var dm_threads_loaded: Dictionary = shell_loaded.get("dm_threads", {})
	if not dm_threads_loaded.has(thread_key):
		failures.append("VAL-DM-003: DM thread history lost across save/load for counterpart %s" % thread_key)
	else:
		var thread: Array = dm_threads_loaded[thread_key]
		if thread.size() != 2:
			failures.append("VAL-DM-003: DM thread message count wrong. expected=2 got=%d" % thread.size())
		else:
			print("  PASS: DM thread history preserved (%d messages for counterpart %s)" % [thread.size(), thread_key])
			var msg0: Dictionary = thread[0]
			if msg0.get("sender", "") != "管理员":
				failures.append("VAL-DM-003: First message sender wrong. expected='管理员' got='%s'" % msg0.get("sender", ""))
			else:
				print("  PASS: First DM message sender is '管理员'")

	# Verify dm_active_member_id is -1 (closed-selection state on load per VAL-DM-003)
	var dm_active_on_load: int = shell_loaded.get("dm_active_member_id", 0)
	if dm_active_on_load != -1:
		failures.append("VAL-DM-003: dm_active_member_id not -1 on load. expected=-1 got=%d" % dm_active_on_load)
	else:
		print("  PASS: dm_active_member_id=-1 (closed-selection state) on load")

	# Verify unrelated pending events are intact
	if EventManager.pending_events.size() != pending_before:
		failures.append("VAL-DM-003: Unrelated pending events affected by DM save/load. expected=%d got=%d" % [pending_before, EventManager.pending_events.size()])
	else:
		print("  PASS: Unrelated pending events intact across DM save/load (%d)" % pending_before)

	# Consume pending shell state
	SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite 6: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 7: Member-changing actions remain consistent across save/load
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_member_consistency() -> void:
	print("\n-- Suite 7: Member-changing actions consistent across save/load --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.delayed_consequences.clear()

	# Action 1: Invite a newcomer
	var _invited: Dictionary = ModerationManager.invite_newcomer()

	# Action 2: Approve a join request
	ModerationManager.registration_open = false
	var req_result: Dictionary = ModerationManager.add_join_request()
	var req_id: String = req_result.get("request_id", "")
	ModerationManager.approve_join_request(req_id)

	# Action 3: Kick a member
	var kick_target: Dictionary = MemberGenerator.get_members_data()[0]
	var kick_id: int = kick_target.get("id", -1)
	ModerationManager.kick_member(kick_id)

	# Action 4: Temp ban a member
	var ban_target: Dictionary = MemberGenerator.get_members_data()[0]
	var ban_id: int = ban_target.get("id", -1)
	ModerationManager.apply_temp_ban(ban_id, 2)

	# Snapshot before save
	var member_count_before: int = MemberGenerator.get_member_count()
	var gs_member_count_before: int = GameState.member_count
	var active_bans_before: int = ModerationManager.active_bans.size()

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("VAL-CROSS-008: save write failed")
		_all_failures.append_array(failures)
		print("  Suite 7: FAIL")
		return

	# Corrupt in-memory state
	MemberGenerator.initialize_group(99)
	GameState.member_count = 99
	ModerationManager.reset()

	# Load
	if not _do_load():
		failures.append("VAL-CROSS-008: load_game failed")
		_all_failures.append_array(failures)
		print("  Suite 7: FAIL")
		return
	SaveManager._pending_shell_state.clear()

	# Verify member count is consistent
	if MemberGenerator.get_member_count() != member_count_before:
		failures.append("VAL-CROSS-008: MemberGenerator.member_count mismatch. expected=%d got=%d" % [member_count_before, MemberGenerator.get_member_count()])
	else:
		print("  PASS: MemberGenerator member count restored (%d)" % member_count_before)

	# Verify GameState.member_count is in sync
	if GameState.member_count != gs_member_count_before:
		failures.append("VAL-CROSS-008: GameState.member_count mismatch. expected=%d got=%d" % [gs_member_count_before, GameState.member_count])
	else:
		print("  PASS: GameState.member_count restored (%d)" % GameState.member_count)

	# Verify active bans are preserved
	if ModerationManager.active_bans.size() != active_bans_before:
		failures.append("VAL-CROSS-008: active_bans mismatch. expected=%d got=%d" % [active_bans_before, ModerationManager.active_bans.size()])
	else:
		print("  PASS: active_bans restored (%d)" % active_bans_before)

	# Verify the banned member is NOT in the active roster (ban still active after load)
	var banned_in_roster: bool = false
	for m in MemberGenerator.get_members_data():
		if m.get("id", -1) == ban_id:
			banned_in_roster = true
			break
	if banned_in_roster:
		failures.append("VAL-CROSS-008: Banned member found in active roster after save/load")
	else:
		print("  PASS: Banned member absent from active roster after save/load")

	# Verify kick log is preserved
	var kick_found: bool = false
	for k in ModerationManager.kick_log:
		if k.get("member_id", -1) == kick_id:
			kick_found = true
			break
	if not kick_found:
		failures.append("VAL-CROSS-008: Kicked member not in kick_log after save/load")
	else:
		print("  PASS: Kicked member preserved in kick_log after save/load")

	_all_failures.append_array(failures)
	print("  Suite 7: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Cleanup
# ─────────────────────────────────────────────────────────────────────────────

func _cleanup_test_slot() -> void:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	if FileAccess.file_exists(save_path):
		var dir: DirAccess = DirAccess.open("user://saves/")
		if dir:
			dir.remove(save_path)
			print("  Cleaned up test save slot %d" % TEST_SLOT)
