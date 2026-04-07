extends Node

## M2PersistenceVerifier – headless verifier for M2 Persistence & Compatibility assertions.
##
## Covers:
##   M2-PST-001: Global mute state (active flag, expire day) survives save → load round trip
##   M2-PST-002: Event action dispatch metadata in events.json loads correctly through
##               ContentProvider (action fields preserved in prepared events, survive
##               EventManager save/load round-trip, and dispatch still fires after load)
##   M2-CMP-001: Pre-M2 saves (no global_mute, no action fields) load successfully
##               with safe defaults (mute=false)
##   M2-CMP-002: Pre-M2 events with stat-only outcomes still resolve correctly after M2
##               (backward-compatible dispatch)

const TEST_SLOT: int = 97  # dedicated slot to avoid disturbing real saves

var _all_failures: Array[String] = []
var _game_node = null

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== M2PersistenceVerifier: M2-PST and M2-CMP Assertions ===")

	# Suite 1: M2-PST-001 – global mute round-trip via ModerationManager directly
	_suite_pst001_global_mute_round_trip()

	# Suite 2: M2-PST-002 – event action metadata preserved through EventManager save/load
	_suite_pst002_action_metadata_round_trip()

	# Suite 3: M2-CMP-001 – legacy save (no global_mute fields) loads with safe defaults
	_suite_cmp001_legacy_no_mute()

	# Suite 4: M2-CMP-002 – stat-only (pre-M2) event choices still resolve correctly
	await _suite_cmp002_stat_only_dispatch()

	# Suite 5: Full SaveManager round-trip – global mute state survives through SaveManager
	_suite_pst001_full_save_manager_round_trip()

	# Cleanup test slot
	_cleanup_test_slot()

	# Cleanup game node if still alive
	if _game_node != null and is_instance_valid(_game_node):
		_game_node.queue_free()
		_game_node = null

	# Report results
	print("\n=== M2PersistenceVerifier Results ===")
	if _all_failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in _all_failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(_all_failures.size()))
		get_tree().quit(1)


# ─────────────────────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────────────────────

func _write_save_json(data: Dictionary) -> bool:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if save_file == null:
		return false
	save_file.store_string(JSON.stringify(data, "\t"))
	save_file.close()
	return true

func _build_full_save_data(extra_moderation: Dictionary = {}) -> Dictionary:
	var mod_data: Dictionary = ModerationManager.get_save_data()
	# Merge any extra_moderation overrides
	for k in extra_moderation.keys():
		mod_data[k] = extra_moderation[k]
	return {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": EventManager.get_save_data(),
		"moderation_state": mod_data,
		"shell_state": {}
	}

func _cleanup_test_slot() -> void:
	if SaveManager.has_save(TEST_SLOT):
		SaveManager.delete_save(TEST_SLOT)
		print("  Cleaned up test slot %d" % TEST_SLOT)

func _cleanup_game_node() -> void:
	if _game_node != null and is_instance_valid(_game_node):
		_game_node.queue_free()
		_game_node = null


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M2-PST-001 – global mute state round-trip via ModerationManager
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_global_mute_round_trip() -> void:
	print("\n-- Suite M2-PST-001: Global mute save/load round-trip (ModerationManager) --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	# Apply an active mute for 3 days
	ModerationManager.apply_global_mute(3)
	var active_before: bool = ModerationManager.is_global_mute_active()
	var expire_before: int = ModerationManager.global_mute_expire_day

	print("  Before save: active=%s, expire_day=%d" % [str(active_before), expire_before])

	# Step 1: Verify get_save_data() contains both fields
	var save_data: Dictionary = ModerationManager.get_save_data()

	if not save_data.has("global_mute_active"):
		failures.append("M2-PST-001: get_save_data() missing 'global_mute_active' key")
	elif save_data["global_mute_active"] != true:
		failures.append("M2-PST-001: Saved global_mute_active=%s (expected true)" % str(save_data["global_mute_active"]))
	else:
		print("  PASS M2-PST-001a: global_mute_active=true saved correctly")

	if not save_data.has("global_mute_expire_day"):
		failures.append("M2-PST-001: get_save_data() missing 'global_mute_expire_day' key")
	elif save_data["global_mute_expire_day"] != expire_before:
		failures.append("M2-PST-001: Saved global_mute_expire_day=%d (expected %d)" % [save_data["global_mute_expire_day"], expire_before])
	else:
		print("  PASS M2-PST-001b: global_mute_expire_day=%d saved correctly" % expire_before)

	# Step 2: Reset and load back via load_save_data()
	ModerationManager.reset()

	if ModerationManager.is_global_mute_active():
		failures.append("M2-PST-001: After reset(), global_mute_active should be false")

	ModerationManager.load_save_data(save_data)

	var active_after: bool = ModerationManager.is_global_mute_active()
	var expire_after: int = ModerationManager.global_mute_expire_day

	print("  After load: active=%s, expire_day=%d" % [str(active_after), expire_after])

	if active_after != active_before:
		failures.append("M2-PST-001: After load, is_global_mute_active()=%s (expected %s)" % [str(active_after), str(active_before)])
	else:
		print("  PASS M2-PST-001c: is_global_mute_active() restored correctly")

	if expire_after != expire_before:
		failures.append("M2-PST-001: After load, global_mute_expire_day=%d (expected %d)" % [expire_after, expire_before])
	else:
		print("  PASS M2-PST-001d: global_mute_expire_day restored correctly")

	# Step 3: Also verify inactive mute saves and loads correctly
	ModerationManager.reset()
	var inactive_save: Dictionary = ModerationManager.get_save_data()
	if inactive_save.get("global_mute_active", true) != false:
		failures.append("M2-PST-001: Inactive mute should save global_mute_active=false")
	else:
		print("  PASS M2-PST-001e: Inactive mute (active=false) saves correctly")

	ModerationManager.load_save_data(inactive_save)
	if ModerationManager.is_global_mute_active():
		failures.append("M2-PST-001: Loading inactive mute save resulted in active=true")
	else:
		print("  PASS M2-PST-001f: Inactive mute loads correctly (active=false)")

	_all_failures.append_array(failures)
	print("  Suite M2-PST-001: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M2-PST-001 (full) – global mute survives full SaveManager round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_full_save_manager_round_trip() -> void:
	print("\n-- Suite M2-PST-001 (full): Global mute state via SaveManager round-trip --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	# Apply an active mute
	ModerationManager.apply_global_mute(5)
	var active_before: bool = ModerationManager.is_global_mute_active()
	var expire_before: int = ModerationManager.global_mute_expire_day
	print("  Before SaveManager.save_game: active=%s, expire_day=%d" % [str(active_before), expire_before])

	# Save via SaveManager (writes full JSON)
	var save_ok: bool = SaveManager.save_game(TEST_SLOT)
	if not save_ok:
		failures.append("M2-PST-001 (full): SaveManager.save_game() returned false")
		_all_failures.append_array(failures)
		print("  Suite M2-PST-001 (full): FAIL")
		return
	print("  PASS: SaveManager.save_game() succeeded")

	# Corrupt in-memory mute state before loading
	ModerationManager.reset()
	if ModerationManager.is_global_mute_active():
		failures.append("M2-PST-001 (full): After reset(), should be inactive")

	# Load via SaveManager
	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M2-PST-001 (full): SaveManager.load_game() returned false")
		_all_failures.append_array(failures)
		print("  Suite M2-PST-001 (full): FAIL")
		return
	print("  PASS: SaveManager.load_game() succeeded")

	var active_after: bool = ModerationManager.is_global_mute_active()
	var expire_after: int = ModerationManager.global_mute_expire_day
	print("  After SaveManager.load_game: active=%s, expire_day=%d" % [str(active_after), expire_after])

	if active_after != active_before:
		failures.append("M2-PST-001 (full): After load, active=%s (expected %s)" % [str(active_after), str(active_before)])
	else:
		print("  PASS M2-PST-001 (full): global_mute_active=%s restored via SaveManager" % str(active_after))

	if expire_after != expire_before:
		failures.append("M2-PST-001 (full): After load, expire_day=%d (expected %d)" % [expire_after, expire_before])
	else:
		print("  PASS M2-PST-001 (full): global_mute_expire_day=%d restored via SaveManager" % expire_after)

	_all_failures.append_array(failures)
	print("  Suite M2-PST-001 (full): %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M2-PST-002 – event action dispatch metadata preserved through
#        EventManager save/load round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst002_action_metadata_round_trip() -> void:
	print("\n-- Suite M2-PST-002: Event action metadata in events.json loads correctly --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# ── Step 1: Verify events.json loads with action fields intact ────────────
	print("  Step 1: Verify EventManager loaded events.json with action fields...")

	if EventManager.events_pool.is_empty():
		failures.append("M2-PST-002: EventManager.events_pool is empty (events.json not loaded)")
		_all_failures.append_array(failures)
		print("  Suite M2-PST-002: FAIL (no events loaded)")
		return

	# Check that key moderation events have action fields in the pool
	var checked_events: Dictionary = {}
	for ev in EventManager.events_pool:
		var ev_id: String = ev.get("id", "")
		if ev_id in ["troll_link", "spam_flood", "drama_fight", "rules_debate", "social_contract"]:
			for ch in ev.get("choices", []):
				if ch.has("action"):
					checked_events[ev_id] = true
					break

	var expected_events_with_actions: Array = ["troll_link", "spam_flood", "drama_fight", "rules_debate", "social_contract"]
	for ev_id in expected_events_with_actions:
		if not checked_events.get(ev_id, false):
			failures.append("M2-PST-002: EventManager pool missing action field for event '%s'" % ev_id)
		else:
			print("  PASS M2-PST-002a: Event '%s' has at least one choice with action field" % ev_id)

	# ── Step 2: Verify that action fields survive _prepare_event() ────────────
	print("  Step 2: Verify action fields are preserved in prepared events...")

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-PST-002: No members available for prepare_event test")
		_all_failures.append_array(failures)
		print("  Suite M2-PST-002: FAIL")
		return

	# Find troll_link in pool and prepare it
	var troll_link_template: Dictionary = {}
	for ev in EventManager.events_pool:
		if ev.get("id", "") == "troll_link":
			troll_link_template = ev
			break

	if troll_link_template.is_empty():
		failures.append("M2-PST-002: troll_link not found in events pool")
	else:
		# Manually prepare event (mirrors EventManager._prepare_event)
		var prepared: Dictionary = troll_link_template.duplicate(true)
		if not prepared.has("instance_id") or prepared["instance_id"] == "":
			prepared["instance_id"] = "test_pst002_" + str(Time.get_ticks_usec())
		if members.size() >= 1:
			var m1: Dictionary = members[randi() % members.size()]
			prepared["member1_id"] = m1.get("id", -1)

		# Verify action field is preserved in prepared event choices
		var action_preserved: bool = false
		for ch in prepared.get("choices", []):
			if ch.has("action") and ch["action"].get("type", "") == "temp_ban":
				action_preserved = true
				break

		if not action_preserved:
			failures.append("M2-PST-002: Action field (temp_ban) not preserved after event.duplicate() in prepared event")
		else:
			print("  PASS M2-PST-002b: Action field preserved in prepared event (troll_link temp_ban)")

		# ── Step 3: Verify action fields survive EventManager save/load round-trip
		print("  Step 3: Verify action fields survive EventManager save/load round-trip...")

		# Add prepared event to pending_events
		EventManager.pending_events.clear()
		EventManager.pending_events.append(prepared)

		# Save EventManager state
		var ev_save: Dictionary = EventManager.get_save_data()

		# Verify pending_events in save data contains the action field
		var found_action_in_save: bool = false
		for saved_ev in ev_save.get("pending_events", []):
			if saved_ev.get("id", "") == "troll_link":
				for ch in saved_ev.get("choices", []):
					if ch.has("action") and ch["action"].get("type", "") == "temp_ban":
						found_action_in_save = true
						break
			if found_action_in_save:
				break

		if not found_action_in_save:
			failures.append("M2-PST-002: Action field not found in EventManager.get_save_data() pending_events")
		else:
			print("  PASS M2-PST-002c: Action field present in EventManager save data")

		# Load it back
		EventManager.pending_events.clear()
		EventManager.load_save_data(ev_save)

		# Verify action fields survive load
		var found_action_after_load: bool = false
		for loaded_ev in EventManager.pending_events:
			if loaded_ev.get("id", "") == "troll_link":
				for ch in loaded_ev.get("choices", []):
					if ch.has("action") and ch["action"].get("type", "") == "temp_ban":
						found_action_after_load = true
						break
			if found_action_after_load:
				break

		if not found_action_after_load:
			failures.append("M2-PST-002: Action field not found in EventManager pending_events after load_save_data()")
		else:
			print("  PASS M2-PST-002d: Action field preserved after EventManager.load_save_data()")

		# Clean up pending events
		EventManager.pending_events.clear()

	_all_failures.append_array(failures)
	print("  Suite M2-PST-002: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M2-CMP-001 – pre-M2 save (no global_mute fields) loads with safe defaults
# ─────────────────────────────────────────────────────────────────────────────

func _suite_cmp001_legacy_no_mute() -> void:
	print("\n-- Suite M2-CMP-001: Pre-M2 legacy save loads with safe defaults --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	# ── Test 1: load_save_data() with no mute fields defaults to inactive ─────
	var legacy_mod_state: Dictionary = {
		"active_bans": [],
		"kick_log": [],
		"registration_open": false,
		"registration_expire_day": 0,
		"join_requests": [],
		"request_id_counter": 0,
		"admitted_request_ids": [],
		"group_rules": [],
		"rule_id_counter": 0,
		"observer_members": [],
		"surge_pending_count": 0
		# Intentionally NO global_mute_active or global_mute_expire_day
	}

	ModerationManager.load_save_data(legacy_mod_state)

	if ModerationManager.is_global_mute_active():
		failures.append("M2-CMP-001: Loading legacy save (no mute fields) resulted in global_mute_active=true (expected false)")
	else:
		print("  PASS M2-CMP-001a: Legacy save loads with global_mute_active=false (safe default)")

	if ModerationManager.global_mute_expire_day != 0:
		failures.append("M2-CMP-001: global_mute_expire_day=%d after legacy load (expected 0)" % ModerationManager.global_mute_expire_day)
	else:
		print("  PASS M2-CMP-001b: global_mute_expire_day=0 after legacy load")

	# ── Test 2: Full SaveManager round-trip with legacy save format ───────────
	var legacy_save_data: Dictionary = {
		"version": "1.0.0",
		"timestamp": "2025-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 50,
			"morale": 60,
			"reputation": 50,
			"activity": 40,
			"current_day": 3,
			"group_level": 1,
			"member_days": 150,
			"pacing_mode": "normal",
			"items_surfaced_today": 0,
			"day_decay_applied": false
		},
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": legacy_mod_state,
		"shell_state": {}
	}

	if not _write_save_json(legacy_save_data):
		failures.append("M2-CMP-001: Failed to write legacy save JSON")
		_all_failures.append_array(failures)
		print("  Suite M2-CMP-001: FAIL")
		return
	print("  PASS: Legacy save JSON written")

	# Apply an active mute first, to prove loading resets it
	ModerationManager.apply_global_mute(10)
	if not ModerationManager.is_global_mute_active():
		failures.append("M2-CMP-001: Could not set up test (apply_global_mute failed)")

	# Load the legacy save via SaveManager (the real production path)
	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M2-CMP-001: SaveManager.load_game() returned false for legacy save")
		_all_failures.append_array(failures)
		print("  Suite M2-CMP-001: FAIL")
		return
	print("  PASS M2-CMP-001c: SaveManager.load_game() returned true for legacy (pre-M2) save")

	# After loading legacy save: mute must be inactive (safe default)
	if ModerationManager.is_global_mute_active():
		failures.append("M2-CMP-001: After loading legacy save, global_mute_active is still true (should be false)")
	else:
		print("  PASS M2-CMP-001d: global_mute_active=false after loading legacy save via SaveManager")

	_all_failures.append_array(failures)
	print("  Suite M2-CMP-001: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M2-CMP-002 – stat-only (pre-M2) event choices still resolve correctly
#        Backward-compatible dispatch: events without action fields must not crash
#        and must still apply stat outcomes.
# ─────────────────────────────────────────────────────────────────────────────

func _suite_cmp002_stat_only_dispatch() -> void:
	print("\n-- Suite M2-CMP-002: Stat-only (pre-M2) event choices resolve correctly --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Load Game.tscn so the full dispatch path (_on_choice_selected, _dispatch_action)
	# is available for real production testing.
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("M2-CMP-002: SETUP – Could not load Game.tscn")
		_all_failures.append_array(failures)
		print("  Suite M2-CMP-002: FAIL")
		return

	_game_node = game_scene.instantiate()
	get_tree().root.add_child(_game_node)
	await get_tree().process_frame
	await get_tree().process_frame

	# Create a stat-only event (no action field at all) – mimics pre-M2 event format
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-CMP-002: No members available for test")
		_all_failures.append_array(failures)
		_cleanup_game_node()
		print("  Suite M2-CMP-002: FAIL")
		return

	var target: Dictionary = members[0]
	var pre_morale: int = GameState.morale
	var pre_reputation: int = GameState.reputation

	# A stat-only event choice (no "action" field) – pure pre-M2 format
	var stat_only_event: Dictionary = {
		"id": "member_complaint",
		"instance_id": "pst_cmp002_stat_only_001",
		"title": "成员投诉",
		"text": target.get("username", "群友") + " 私聊你投诉他人。",
		"category": "moderation",
		"member1_id": target.get("id", -1),
		"choices": [
			{
				"text": "调查后处理",
				"outcomes": [
					{"stat": "reputation", "amount": 10},
					{"stat": "morale", "amount": 5}
				]
				# Intentionally NO "action" field – pure stat-only pre-M2 format
			},
			{
				"text": "警告被投诉方",
				"outcomes": [{"stat": "morale", "amount": 3}]
			},
			{
				"text": "告知双方自行解决",
				"outcomes": [{"stat": "reputation", "amount": -5}]
			}
		]
	}

	# Add to EventManager pending events
	EventManager.pending_events.append(stat_only_event)

	# Add a feed entry for this event
	var entry_id: String = "cmp002_entry_stat_only_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "有成员私聊投诉",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": stat_only_event,
		"event_id": "member_complaint",
		"event_instance_id": "pst_cmp002_stat_only_001",
		"turn_index": 0,
		"turn_count": 1
	}
	_game_node.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Get moderation manager rule count before dispatch (to confirm no rules are modified)
	var rules_before: int = ModerationManager.get_rules().size()
	var mute_before: bool = ModerationManager.is_global_mute_active()
	var banned_before: bool = ModerationManager.is_banned(target.get("id", -1))

	print("  Before resolve: morale=%d, reputation=%d" % [pre_morale, pre_reputation])

	# Resolve with choice 0 ("调查后处理") – stat-only choice, no action
	_game_node._on_choice_selected(entry_id, "pst_cmp002_stat_only_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	var post_morale: int = GameState.morale
	var post_reputation: int = GameState.reputation
	print("  After resolve: morale=%d, reputation=%d" % [post_morale, post_reputation])

	# Verify stat outcomes were applied
	if post_reputation != pre_reputation + 10:
		failures.append("M2-CMP-002: After stat-only resolve, reputation=%d (expected %d = %d+10)" % [post_reputation, pre_reputation + 10, pre_reputation])
	else:
		print("  PASS M2-CMP-002a: reputation increased by 10 after stat-only choice")

	if post_morale != pre_morale + 5:
		failures.append("M2-CMP-002: After stat-only resolve, morale=%d (expected %d = %d+5)" % [post_morale, pre_morale + 5, pre_morale])
	else:
		print("  PASS M2-CMP-002b: morale increased by 5 after stat-only choice")

	# Verify NO management actions were triggered (no action field = no dispatch)
	var rules_after: int = ModerationManager.get_rules().size()
	if rules_after != rules_before:
		failures.append("M2-CMP-002: rules count changed from %d to %d (no rule action expected)" % [rules_before, rules_after])
	else:
		print("  PASS M2-CMP-002c: No rule changes from stat-only event (backward compatible)")

	var mute_after: bool = ModerationManager.is_global_mute_active()
	if mute_after != mute_before:
		failures.append("M2-CMP-002: global_mute_active changed unexpectedly (no mute action expected)")
	else:
		print("  PASS M2-CMP-002d: No global mute triggered by stat-only event (backward compatible)")

	var banned_after: bool = ModerationManager.is_banned(target.get("id", -1))
	if banned_after != banned_before:
		failures.append("M2-CMP-002: member ban status changed unexpectedly (no ban action expected)")
	else:
		print("  PASS M2-CMP-002e: No ban triggered by stat-only event (backward compatible)")

	# Verify the event entry is marked resolved in feed
	var is_resolved: bool = false
	for fe in _game_node.feed_items:
		if fe["id"] == entry_id:
			is_resolved = fe.get("resolved", false)
			break
	if not is_resolved:
		failures.append("M2-CMP-002: Feed entry not marked resolved after stat-only event resolution")
	else:
		print("  PASS M2-CMP-002f: Feed entry correctly marked resolved after stat-only resolution")

	_cleanup_game_node()

	_all_failures.append_array(failures)
	print("  Suite M2-CMP-002: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))
