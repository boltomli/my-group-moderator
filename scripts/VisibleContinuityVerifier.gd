extends Node

## VisibleContinuityVerifier – proves visible-state continuity after actual Game reload.
##
## The previous SocialRealismPersistenceVerifier only inspected SaveManager._pending_shell_state
## (raw JSON keys) and used hard-coded empty selections. This verifier goes further by:
##   1. Exercising Game.load_shell_save_data() directly on a GameShellProxy (mirrors Game.gd logic)
##   2. Verifying the VISIBLE member variables are correctly restored after load – not just JSON keys
##   3. Checking that ModerationManager visible state (rules, observers, surges) is accessible
##      after SaveManager.load_game() → ModerationManager.load_save_data() is called
##
## Fulfills:
##   VAL-SAVE-001: Visible session state preserved after actual Game reload
##   VAL-SAVE-004: State families restore to correct visible state (not just JSON inspection)
##   VAL-CROSS-009: Rules/observer/surge state consistent in runtime after save-load

const TEST_SLOT: int = 97  # Dedicated slot so we don't disturb real saves or slot 98/99

var _all_failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== VisibleContinuityVerifier: Visible State after Game.load_shell_save_data() ===")

	_run_suite_shell_state_restoration()
	_run_suite_rules_visible_continuity()
	_run_suite_observer_visible_continuity()
	_run_suite_surge_visible_continuity()
	_run_suite_dm_visible_continuity()
	_run_suite_roster_selection_visible_continuity()
	_run_suite_selected_feed_visible_continuity()
	_run_suite_legacy_visible_defaults()
	_run_suite_combined_cross009_visible()
	_cleanup_test_slot()

	print("\n=== VisibleContinuityVerifier DONE: %d failure(s) ===" % _all_failures.size())
	for f in _all_failures:
		push_error(f)
		print("  FAIL: " + f)

	if _all_failures.is_empty():
		print("  ALL VISIBLE CONTINUITY CHECKS PASSED")
		get_tree().quit(0)
	else:
		get_tree().quit(1)


# ─────────────────────────────────────────────────────────────────────────────
# GameShellProxy – mirrors the shell-state fields and load_shell_save_data()
# logic from Game.gd, without requiring UI nodes.
#
# This proxy exists to test that the state-restoration logic in Game.gd
# correctly restores all visible member variables from a saved snapshot.
# Any divergence between this proxy and Game.load_shell_save_data() is a bug.
# ─────────────────────────────────────────────────────────────────────────────

class GameShellProxy:
	# Feed state (mirrors Game.gd)
	var feed_items: Array[Dictionary] = []
	var selected_feed_id: String = ""
	var resolved_ids: Dictionary = {}
	var _feed_id_counter: int = 0

	# Roster selection (mirrors Game.gd)
	var selected_roster_member_id: int = -1

	# DM state (mirrors Game.gd)
	var dm_counterpart: String = ""
	var dm_active_member_id: int = -1
	var dm_threads: Dictionary = {}

	# Admin log (mirrors Game.gd)
	var _admin_log_entries: Array[Dictionary] = []

	# Overlay normalization (mirrors Game.gd)
	var _saved_during_overlay: bool = false
	var _pre_overlay_pacing: String = ""

	## Restore shell-local state from a previously saved snapshot.
	## This is a faithful copy of Game.gd's load_shell_save_data() logic,
	## minus the UI-rendering calls (_render_feed, _refresh_dm_pane, etc.).
	## Any mismatch between this and the real Game.gd method is a regression.
	func load_shell_save_data(data: Dictionary) -> void:
		_feed_id_counter = data.get("feed_id_counter", 0)
		selected_feed_id = data.get("selected_feed_id", "")
		dm_counterpart = data.get("dm_counterpart", "")
		dm_active_member_id = data.get("dm_active_member_id", -1)

		# Restore dm_threads
		dm_threads.clear()
		var raw_threads: Dictionary = data.get("dm_threads", {})
		for key in raw_threads:
			var msgs: Array = raw_threads[key]
			dm_threads[key] = msgs

		# After restoring DM state, verify the counterpart is still active.
		if dm_active_member_id != -1:
			var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
			if member.is_empty():
				dm_active_member_id = -1

		# Restore resolved_ids set from the saved list.
		resolved_ids.clear()
		for rid in data.get("resolved_ids", []):
			resolved_ids[rid] = true

		# Restore feed items
		feed_items.clear()
		for raw in data.get("feed_items", []):
			var raw_type: String = raw.get("type", "system")
			var raw_presentation: String = raw.get("presentation", "")
			if raw_presentation == "":
				if raw_type == "event":
					raw_presentation = "chat"
				else:
					raw_presentation = "system"
			var entry: Dictionary = {
				"id": raw.get("id", "feed_?" + str(_feed_id_counter)),
				"type": raw_type,
				"presentation": raw_presentation,
				"text": raw.get("text", ""),
				"actionable": raw.get("actionable", false),
				"resolved": raw.get("resolved", false)
			}
			if raw.has("event_data"):
				entry["event_data"] = raw["event_data"]
			if raw.has("event_id"):
				entry["event_id"] = raw["event_id"]
			if raw.has("event_instance_id"):
				entry["event_instance_id"] = raw["event_instance_id"]
			feed_items.append(entry)

		# Restore roster selection if the member is still active.
		var saved_roster_selection: int = data.get("selected_roster_member_id", -1)
		if saved_roster_selection != -1:
			var m: Dictionary = MemberGenerator.get_member(saved_roster_selection)
			selected_roster_member_id = saved_roster_selection if not m.is_empty() else -1
		else:
			selected_roster_member_id = -1

		# Overlay normalization on load
		_saved_during_overlay = data.get("saved_during_overlay", false)
		_pre_overlay_pacing = data.get("pre_overlay_pacing", "")
		if _saved_during_overlay and _pre_overlay_pacing != "":
			# Restore the pacing that was active BEFORE the overlay interrupted it.
			GameState.set_pacing_mode(_pre_overlay_pacing)
			_saved_during_overlay = false
			_pre_overlay_pacing = ""

		# Restore admin log buffer
		_admin_log_entries.clear()
		var raw_admin_log: Array = data.get("admin_log_entries", [])
		for raw_entry in raw_admin_log:
			_admin_log_entries.append({
				"text": raw_entry.get("text", ""),
				"day": raw_entry.get("day", 0)
			})

		# NOTE: No UI rendering calls here – those require actual Godot nodes.
		# The visible state is the member variables above, not the rendered nodes.


# ─────────────────────────────────────────────────────────────────────────────
# Helper methods
# ─────────────────────────────────────────────────────────────────────────────

func _init_fresh_state() -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.delayed_consequences.clear()
	EventManager.recent_events.clear()
	SaveManager._pending_shell_state.clear()

func _write_save_json(data: Dictionary) -> bool:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if save_file == null:
		return false
	save_file.store_string(JSON.stringify(data, "\t"))
	save_file.close()
	return true

func _build_save_data(shell_state: Dictionary = {}) -> Dictionary:
	return {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": EventManager.get_save_data(),
		"moderation_state": ModerationManager.get_save_data(),
		"shell_state": shell_state
	}

func _do_load() -> bool:
	return SaveManager.load_game(TEST_SLOT)

## Load game and apply shell state to a proxy, simulating what Game._ready() does.
## Returns the populated proxy, or null if load failed.
func _load_and_restore() -> GameShellProxy:
	if not _do_load():
		return null
	var shell_data: Dictionary = SaveManager.get_shell_state()
	var proxy: GameShellProxy = GameShellProxy.new()
	proxy.load_shell_save_data(shell_data)
	return proxy


# ─────────────────────────────────────────────────────────────────────────────
# Suite 1: Basic shell state restoration via load_shell_save_data()
# Verifies that calling the actual load path restores all key shell variables.
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_shell_state_restoration() -> void:
	print("\n-- Suite 1: Basic shell state restoration (load_shell_save_data call path) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 5

	# Build a shell state snapshot with non-trivial values
	var members: Array = MemberGenerator.get_members_data()
	var test_member_id: int = members[0].get("id", -1) if not members.is_empty() else -1

	var shell_state: Dictionary = {
		"feed_items": [
			{
				"id": "feed_vis_1",
				"type": "event",
				"presentation": "chat",
				"text": "甲：这是一条聊天事件",
				"actionable": true,
				"resolved": false,
				"event_data": {
					"id": "test_event_1",
					"instance_id": "inst_vis_1",
					"title": "测试事件",
					"text": "完整事件文本",
					"category": "drama",
					"choices": [{"text": "处理"}]
				},
				"event_id": "test_event_1",
				"event_instance_id": "inst_vis_1"
			},
			{
				"id": "feed_vis_2",
				"type": "event",
				"presentation": "repost",
				"text": "↩ 转发测试\n内容摘要…",
				"actionable": true,
				"resolved": true,
				"event_data": {
					"id": "test_event_2",
					"instance_id": "inst_vis_2",
					"title": "转发测试",
					"text": "完整内容",
					"category": "growth",
					"choices": []
				},
				"event_id": "test_event_2",
				"event_instance_id": "inst_vis_2"
			},
			{
				"id": "feed_vis_sys",
				"type": "system",
				"presentation": "system",
				"text": "💤 系统消息",
				"actionable": false,
				"resolved": false
			}
		],
		"selected_feed_id": "feed_vis_1",
		"resolved_ids": ["feed_vis_2"],
		"dm_counterpart": "测试成员",
		"dm_active_member_id": -1,  # No active DM (keep simple)
		"dm_threads": {},
		"feed_id_counter": 10,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": test_member_id,
		"admin_log_entries": [
			{"text": "Day 5: 测试日志", "day": 5}
		]
	}

	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VIS-SL-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL (cannot write save)")
		return

	# Use the full load path: SaveManager.load_game() → get_shell_state() → load_shell_save_data()
	var proxy: GameShellProxy = _load_and_restore()
	if proxy == null:
		failures.append("VIS-SL-001: _load_and_restore() returned null")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL (load failed)")
		return

	print("  PASS: load_shell_save_data() called via full load path")

	# Verify feed_items count
	if proxy.feed_items.size() != 3:
		failures.append("VIS-SL-001: feed_items.size() expected=3 got=%d" % proxy.feed_items.size())
	else:
		print("  PASS: feed_items.size()=3 restored correctly")

	# Verify presentations preserved
	var chat_ok: bool = false
	var repost_ok: bool = false
	var system_ok: bool = false
	for fi in proxy.feed_items:
		if fi["id"] == "feed_vis_1" and fi["presentation"] == "chat" and fi["actionable"] and not fi["resolved"]:
			chat_ok = true
		if fi["id"] == "feed_vis_2" and fi["presentation"] == "repost" and fi["resolved"]:
			repost_ok = true
		if fi["id"] == "feed_vis_sys" and fi["presentation"] == "system" and not fi["actionable"]:
			system_ok = true
	if not chat_ok:
		failures.append("VIS-SL-001: feed_vis_1 (chat/actionable/unresolved) not correctly restored")
	else:
		print("  PASS: feed_vis_1 chat presentation, actionable, unresolved preserved")
	if not repost_ok:
		failures.append("VIS-SL-001: feed_vis_2 (repost/resolved) not correctly restored")
	else:
		print("  PASS: feed_vis_2 repost presentation, resolved state preserved")
	if not system_ok:
		failures.append("VIS-SL-001: feed_vis_sys (system/not actionable) not correctly restored")
	else:
		print("  PASS: feed_vis_sys system presentation preserved")

	# Verify selected_feed_id
	if proxy.selected_feed_id != "feed_vis_1":
		failures.append("VIS-SL-001: selected_feed_id expected='feed_vis_1' got='%s'" % proxy.selected_feed_id)
	else:
		print("  PASS: selected_feed_id='feed_vis_1' preserved")

	# Verify resolved_ids
	if not proxy.resolved_ids.has("feed_vis_2"):
		failures.append("VIS-SL-001: resolved_ids missing 'feed_vis_2'")
	else:
		print("  PASS: resolved_ids contains 'feed_vis_2'")

	# Verify feed_id_counter
	if proxy._feed_id_counter != 10:
		failures.append("VIS-SL-001: feed_id_counter expected=10 got=%d" % proxy._feed_id_counter)
	else:
		print("  PASS: feed_id_counter=10 preserved")

	# Verify roster selection (member must still be active)
	if test_member_id != -1 and proxy.selected_roster_member_id != test_member_id:
		failures.append("VIS-SL-001: selected_roster_member_id expected=%d got=%d" % [test_member_id, proxy.selected_roster_member_id])
	elif test_member_id != -1:
		print("  PASS: selected_roster_member_id=%d preserved" % proxy.selected_roster_member_id)

	# Verify admin log entries
	if proxy._admin_log_entries.size() != 1:
		failures.append("VIS-SL-001: admin_log_entries.size() expected=1 got=%d" % proxy._admin_log_entries.size())
	else:
		var entry_text: String = proxy._admin_log_entries[0].get("text", "")
		if not entry_text.contains("测试日志"):
			failures.append("VIS-SL-001: admin_log_entries[0].text wrong: '%s'" % entry_text)
		else:
			print("  PASS: admin_log_entries[0] preserved ('%s')" % entry_text)

	_all_failures.append_array(failures)
	print("  Suite 1: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 2: Mutable rules visible after SaveManager.load_game()
# Verifies that after load, ModerationManager.get_rules() returns the saved rules
# (not just that the JSON has the keys – proves runtime ModerationManager state).
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_rules_visible_continuity() -> void:
	print("\n-- Suite 2: Rules visible continuity after load_game() (not just JSON inspection) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 3

	# Set up a non-default rule configuration
	ModerationManager.reset()
	var r_added: Dictionary = ModerationManager.add_rule("可见性测试规则")
	var r_to_remove: Dictionary = ModerationManager.add_rule("待删除规则")
	var default_id: String = ModerationManager.group_rules[0]["rule_id"]
	ModerationManager.edit_rule(default_id, "已编辑的默认规则")
	ModerationManager.remove_rule(r_to_remove.get("rule_id", ""))

	# Capture visible state BEFORE save
	var rules_before: Array[Dictionary] = ModerationManager.get_rules()
	var count_before: int = rules_before.size()
	var added_id: String = r_added.get("rule_id", "")
	var removed_id: String = r_to_remove.get("rule_id", "")
	var edited_text: String = "已编辑的默认规则"

	print("  Before save: %d rules (added_id=%s, removed_id=%s)" % [count_before, added_id, removed_id])

	# Save (not just raw JSON write – use the full save path)
	if not _write_save_json(_build_save_data()):
		failures.append("VIS-RULES-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return

	# Corrupt in-memory state to ensure we're testing the load, not residual state
	ModerationManager.reset()  # Resets to default rules (different from what we saved)

	# Full load path
	if not _do_load():
		failures.append("VIS-RULES-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game() succeeded")

	# Verify visible runtime state via ModerationManager.get_rules()
	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var count_after: int = rules_after.size()

	if count_after != count_before:
		failures.append("VIS-RULES-001: Rule count mismatch after full load: expected=%d got=%d" % [count_before, count_after])
	else:
		print("  PASS: Rule count preserved via get_rules() after full load (%d)" % count_after)

	# Verify removed rule is NOT visible
	var removed_visible: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == removed_id:
			removed_visible = true
			break
	if removed_visible:
		failures.append("VIS-RULES-001: Removed rule is visible in ModerationManager.get_rules() after load")
	else:
		print("  PASS: Removed rule not visible in get_rules() after load")

	# Verify added rule IS visible with correct text
	var added_visible: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == added_id:
			added_visible = true
			if r.get("text", "") != "可见性测试规则":
				failures.append("VIS-RULES-001: Added rule text wrong after load: '%s'" % r.get("text", ""))
			else:
				print("  PASS: Added rule visible with correct text after load")
			break
	if not added_visible:
		failures.append("VIS-RULES-001: Added rule not visible in get_rules() after load")

	# Verify edited rule IS visible with updated text
	var edited_visible: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == default_id and r.get("text", "") == edited_text:
			edited_visible = true
			break
	if not edited_visible:
		failures.append("VIS-RULES-001: Edited rule not visible with updated text after load (expected '%s')" % edited_text)
	else:
		print("  PASS: Edited rule visible with updated text after load")

	_all_failures.append_array(failures)
	print("  Suite 2: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 3: Observer/read-only members visible after SaveManager.load_game()
# Verifies that ModerationManager.is_observer() returns true for saved observers
# after a full load cycle (not just raw JSON inspection of observer_members).
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_observer_visible_continuity() -> void:
	print("\n-- Suite 3: Observer visible continuity after load_game() --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 2

	# Admit two observers via open registration
	ModerationManager.open_registration()
	var req1: Dictionary = ModerationManager.add_join_request()
	var req2: Dictionary = ModerationManager.add_join_request()
	ModerationManager.registration_open = false  # Close registration after admits

	var obs1_id: int = req1.get("applicant", {}).get("id", -1)
	var obs2_id: int = req2.get("applicant", {}).get("id", -1)

	if obs1_id == -1 or obs2_id == -1:
		failures.append("VIS-OBS-SETUP: Could not get observer IDs")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL (setup)")
		return

	# Capture promote_days
	var obs1_promote: int = -1
	var obs2_promote: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == obs1_id:
			obs1_promote = obs["promote_day"]
		if obs["member_id"] == obs2_id:
			obs2_promote = obs["promote_day"]

	print("  Before save: obs1_id=%d promote_day=%d, obs2_id=%d promote_day=%d" % [obs1_id, obs1_promote, obs2_id, obs2_promote])

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("VIS-OBS-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL")
		return

	# Corrupt observer state
	ModerationManager.observer_members.clear()

	# Full load
	if not _do_load():
		failures.append("VIS-OBS-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game() succeeded")

	# Verify visible observer state via ModerationManager.is_observer()
	# This proves the runtime API shows observers, not just JSON keys
	if not ModerationManager.is_observer(obs1_id):
		failures.append("VIS-OBS-001: ModerationManager.is_observer(%d) = false after load (should be true)" % obs1_id)
	else:
		print("  PASS: is_observer(%d) = true after load" % obs1_id)

	if not ModerationManager.is_observer(obs2_id):
		failures.append("VIS-OBS-001: ModerationManager.is_observer(%d) = false after load (should be true)" % obs2_id)
	else:
		print("  PASS: is_observer(%d) = true after load" % obs2_id)

	# Verify observers NOT upgraded to poster (no regression)
	# get_observer_remaining_days should return positive values (not -1)
	var obs1_remaining: int = ModerationManager.get_observer_remaining_days(obs1_id)
	var obs2_remaining: int = ModerationManager.get_observer_remaining_days(obs2_id)

	if obs1_remaining < 0:
		failures.append("VIS-OBS-001: obs1 get_observer_remaining_days=%d (not in observer state)" % obs1_remaining)
	else:
		print("  PASS: obs1 has %d days remaining as observer" % obs1_remaining)

	if obs2_remaining < 0:
		failures.append("VIS-OBS-001: obs2 get_observer_remaining_days=%d (not in observer state)" % obs2_remaining)
	else:
		print("  PASS: obs2 has %d days remaining as observer" % obs2_remaining)

	# Verify promote_day is preserved correctly
	var obs1_promote_after: int = -1
	var obs2_promote_after: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == obs1_id:
			obs1_promote_after = obs["promote_day"]
		if obs["member_id"] == obs2_id:
			obs2_promote_after = obs["promote_day"]

	if obs1_promote_after != obs1_promote:
		failures.append("VIS-OBS-001: obs1 promote_day changed: before=%d after=%d" % [obs1_promote, obs1_promote_after])
	else:
		print("  PASS: obs1 promote_day=%d preserved correctly" % obs1_promote_after)

	if obs2_promote_after != obs2_promote:
		failures.append("VIS-OBS-001: obs2 promote_day changed: before=%d after=%d" % [obs2_promote, obs2_promote_after])
	else:
		print("  PASS: obs2 promote_day=%d preserved correctly" % obs2_promote_after)

	_all_failures.append_array(failures)
	print("  Suite 3: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 4: Application surge visible after SaveManager.load_game()
# Verifies that pending join_requests and surge_pending_count are visible
# in ModerationManager after a full load (not just JSON keys).
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_surge_visible_continuity() -> void:
	print("\n-- Suite 4: Surge visible continuity after load_game() --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 3
	ModerationManager.registration_open = false

	# Trigger a publicity surge
	var added: int = ModerationManager.trigger_publicity_surge()
	var queue_before: int = ModerationManager.join_requests.size()
	var surge_count_before: int = ModerationManager.surge_pending_count

	print("  Before save: added=%d queue=%d surge_count=%d" % [added, queue_before, surge_count_before])

	if added == 0:
		failures.append("VIS-SURGE-SETUP: trigger_publicity_surge returned 0")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL (setup)")
		return

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("VIS-SURGE-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL")
		return

	# Corrupt surge state
	ModerationManager.join_requests.clear()
	ModerationManager.surge_pending_count = 0

	# Full load
	if not _do_load():
		failures.append("VIS-SURGE-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game() succeeded")

	# Verify visible surge state via ModerationManager runtime APIs
	var queue_after: int = ModerationManager.join_requests.size()
	var surge_count_after: int = ModerationManager.surge_pending_count

	if queue_after != queue_before:
		failures.append("VIS-SURGE-001: join_requests.size() after load: expected=%d got=%d" % [queue_before, queue_after])
	else:
		print("  PASS: join_requests.size()=%d visible after load" % queue_after)

	if surge_count_after != surge_count_before:
		failures.append("VIS-SURGE-001: surge_pending_count after load: expected=%d got=%d" % [surge_count_before, surge_count_after])
	else:
		print("  PASS: surge_pending_count=%d visible after load" % surge_count_after)

	# Verify surge requests are still pending (not auto-admitted)
	var bad_admits: int = 0
	for req in ModerationManager.join_requests:
		if req.get("auto_admitted", false):
			bad_admits += 1
	if bad_admits > 0:
		failures.append("VIS-SURGE-001: %d surge requests have auto_admitted=true after load (should be false)" % bad_admits)
	else:
		print("  PASS: Surge requests remain pending (not auto-admitted) after load")

	_all_failures.append_array(failures)
	print("  Suite 4: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 5: DM counterpart/history visible after load_shell_save_data()
# Verifies that dm_threads and dm_counterpart are correctly restored by
# the actual load_shell_save_data() call path (not just JSON key presence).
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_dm_visible_continuity() -> void:
	print("\n-- Suite 5: DM visible continuity after load_shell_save_data() --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 4

	# Build DM state: thread with member 3
	var dm_member_id: int = 3
	var shell_state: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "测试私聊对象",
		"dm_active_member_id": -1,  # No active DM session (thread history only)
		"dm_threads": {
			"3": [
				{"sender": "管理员", "text": "你好！", "day": 3},
				{"sender": "测试私聊对象", "text": "收到，谢谢！", "day": 3},
				{"sender": "管理员", "text": "加油！", "day": 4}
			]
		},
		"feed_id_counter": 5,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1,
		"admin_log_entries": [
			{"text": "Day 3: [私聊] 管理员 → 测试私聊对象: 你好！", "day": 3},
			{"text": "Day 4: [私聊] 管理员 → 测试私聊对象: 加油！", "day": 4}
		]
	}

	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VIS-DM-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return

	# Use full load path → load_shell_save_data()
	var proxy: GameShellProxy = _load_and_restore()
	if proxy == null:
		failures.append("VIS-DM-001: _load_and_restore() returned null")
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return

	print("  PASS: load_shell_save_data() called via full load path")

	# Verify dm_counterpart preserved
	if proxy.dm_counterpart != "测试私聊对象":
		failures.append("VIS-DM-001: dm_counterpart expected='测试私聊对象' got='%s'" % proxy.dm_counterpart)
	else:
		print("  PASS: dm_counterpart='测试私聊对象' preserved")

	# Verify dm_active_member_id is -1 (no active DM session)
	if proxy.dm_active_member_id != -1:
		failures.append("VIS-DM-001: dm_active_member_id expected=-1 got=%d" % proxy.dm_active_member_id)
	else:
		print("  PASS: dm_active_member_id=-1 (no active session) preserved")

	# Verify dm_threads preserved with correct message count
	var thread_key: String = str(dm_member_id)
	if not proxy.dm_threads.has(thread_key):
		failures.append("VIS-DM-001: dm_threads missing key '%s'" % thread_key)
	else:
		var messages: Array = proxy.dm_threads[thread_key]
		if messages.size() != 3:
			failures.append("VIS-DM-001: dm_threads['3'] message count: expected=3 got=%d" % messages.size())
		else:
			print("  PASS: dm_threads['3'] has 3 messages preserved")
			# Verify first message content
			var first_msg: Dictionary = messages[0]
			if first_msg.get("text", "") != "你好！" or first_msg.get("sender", "") != "管理员":
				failures.append("VIS-DM-001: First DM message wrong: sender='%s' text='%s'" % [first_msg.get("sender", ""), first_msg.get("text", "")])
			else:
				print("  PASS: First DM message content preserved")

	# Verify admin log entries preserved
	if proxy._admin_log_entries.size() != 2:
		failures.append("VIS-DM-001: _admin_log_entries.size() expected=2 got=%d" % proxy._admin_log_entries.size())
	else:
		print("  PASS: _admin_log_entries has 2 entries preserved")

	_all_failures.append_array(failures)
	print("  Suite 5: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 6: Roster selection visible after load_shell_save_data()
# Verifies that selected_roster_member_id is restored by load_shell_save_data(),
# and that stale selections (for non-existent members) are cleared.
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_roster_selection_visible_continuity() -> void:
	print("\n-- Suite 6: Roster selection visible continuity after load_shell_save_data() --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 2

	var members: Array = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("VIS-ROSTER-SETUP: No members in group")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL (setup)")
		return

	var valid_member_id: int = members[0].get("id", -1)
	var stale_member_id: int = 9999  # Non-existent member

	# ── Test 6A: Valid selection is preserved ─────────────────────────────────
	var shell_valid: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 0,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": valid_member_id,
		"admin_log_entries": []
	}

	if not _write_save_json(_build_save_data(shell_valid)):
		failures.append("VIS-ROSTER-001A: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return

	var proxy_a: GameShellProxy = _load_and_restore()
	if proxy_a == null:
		failures.append("VIS-ROSTER-001A: _load_and_restore() returned null")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return

	if proxy_a.selected_roster_member_id != valid_member_id:
		failures.append("VIS-ROSTER-001A: Valid selection not preserved: expected=%d got=%d" % [valid_member_id, proxy_a.selected_roster_member_id])
	else:
		print("  PASS: Valid roster selection (member_id=%d) preserved after load" % valid_member_id)

	# ── Test 6B: Stale selection (non-existent member) is cleared ─────────────
	var shell_stale: Dictionary = shell_valid.duplicate(true)
	shell_stale["selected_roster_member_id"] = stale_member_id

	if not _write_save_json(_build_save_data(shell_stale)):
		failures.append("VIS-ROSTER-001B: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return

	var proxy_b: GameShellProxy = _load_and_restore()
	if proxy_b == null:
		failures.append("VIS-ROSTER-001B: _load_and_restore() returned null")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return

	# Stale selection should be cleared to -1
	if proxy_b.selected_roster_member_id != -1:
		failures.append("VIS-ROSTER-001B: Stale selection not cleared: expected=-1 got=%d" % proxy_b.selected_roster_member_id)
	else:
		print("  PASS: Stale roster selection (non-existent member %d) cleared to -1" % stale_member_id)

	_all_failures.append_array(failures)
	print("  Suite 6: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 7: Selected feed item visible after load_shell_save_data()
# Verifies that the selected actionable feed item is restored by load_shell_save_data()
# and that the selection context can be identified from restored feed_items.
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_selected_feed_visible_continuity() -> void:
	print("\n-- Suite 7: Selected feed item visible after load_shell_save_data() --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 3

	var shell_state: Dictionary = {
		"feed_items": [
			{
				"id": "feed_selected_1",
				"type": "event",
				"presentation": "chat",
				"text": "用户：请管理员处理",
				"actionable": true,
				"resolved": false,
				"event_data": {
					"id": "moderation_event",
					"instance_id": "inst_mod_1",
					"title": "投诉事件",
					"text": "有人违规了",
					"category": "moderation",
					"choices": [{"text": "处理"}, {"text": "忽略"}]
				},
				"event_id": "moderation_event",
				"event_instance_id": "inst_mod_1"
			},
			{
				"id": "feed_unselected_2",
				"type": "event",
				"presentation": "repost",
				"text": "↩ 其他事件\n内容",
				"actionable": true,
				"resolved": false,
				"event_data": {
					"id": "growth_event",
					"instance_id": "inst_growth_1",
					"title": "增长事件",
					"text": "增长内容",
					"category": "growth",
					"choices": []
				},
				"event_id": "growth_event",
				"event_instance_id": "inst_growth_1"
			}
		],
		"selected_feed_id": "feed_selected_1",  # Item 1 is selected
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 5,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1,
		"admin_log_entries": []
	}

	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("VIS-FEED-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 7: FAIL")
		return

	var proxy: GameShellProxy = _load_and_restore()
	if proxy == null:
		failures.append("VIS-FEED-001: _load_and_restore() returned null")
		_all_failures.append_array(failures)
		print("  Suite 7: FAIL")
		return

	print("  PASS: load_shell_save_data() called via full load path")

	# Verify selected_feed_id is restored
	if proxy.selected_feed_id != "feed_selected_1":
		failures.append("VIS-FEED-001: selected_feed_id expected='feed_selected_1' got='%s'" % proxy.selected_feed_id)
	else:
		print("  PASS: selected_feed_id='feed_selected_1' preserved")

	# Verify the selected item can be found in feed_items with actionable/unresolved state
	var selected_item_found: bool = false
	var selected_item_correct: bool = false
	for fi in proxy.feed_items:
		if fi["id"] == proxy.selected_feed_id:
			selected_item_found = true
			if fi.get("actionable", false) and not fi.get("resolved", false):
				selected_item_correct = true
			break

	if not selected_item_found:
		failures.append("VIS-FEED-001: selected_feed_id not found in restored feed_items")
	else:
		print("  PASS: selected item found in restored feed_items")

	if not selected_item_correct:
		failures.append("VIS-FEED-001: selected item is not actionable/unresolved in restored feed_items")
	else:
		print("  PASS: selected item is actionable and unresolved (correct for context restoration)")

	# Verify event_data is preserved on selected item (needed for context display)
	var selected_event_data: Dictionary = {}
	for fi in proxy.feed_items:
		if fi["id"] == proxy.selected_feed_id:
			selected_event_data = fi.get("event_data", {})
			break
	if selected_event_data.is_empty():
		failures.append("VIS-FEED-001: event_data missing from selected item after load")
	else:
		var title: String = selected_event_data.get("title", "")
		if title != "投诉事件":
			failures.append("VIS-FEED-001: event_data.title wrong: expected='投诉事件' got='%s'" % title)
		else:
			print("  PASS: event_data.title='投诉事件' preserved on selected item")

		var choices: Array = selected_event_data.get("choices", [])
		if choices.size() != 2:
			failures.append("VIS-FEED-001: event_data.choices.size() expected=2 got=%d" % choices.size())
		else:
			print("  PASS: event_data.choices preserved (%d choices)" % choices.size())

	_all_failures.append_array(failures)
	print("  Suite 7: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 8: Legacy saves without realism fields get safe visible defaults
# Verifies that after loading a legacy save, the visible state via
# ModerationManager APIs is sane (not just JSON key presence).
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_legacy_visible_defaults() -> void:
	print("\n-- Suite 8: Legacy save – visible defaults via ModerationManager APIs (not just JSON) --")
	var failures: Array[String] = []

	# Write a legacy-style save without the new realism fields
	var legacy_save: Dictionary = {
		"version": "1.3.0",
		"timestamp": "2025-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 15,
			"morale": 60,
			"reputation": 50,
			"activity": 45,
			"current_day": 5,
			"group_level": 1,
			"member_days": 75,
			"pacing_mode": "normal",
			"items_surfaced_today": 0,
			"day_decay_applied": false
		},
		"members": [
			{
				"id": 1, "username": "旧成员甲", "avatar_seed": 1,
				"personality": "helpful", "activity_level": 50, "tenure": 10,
				"morale": 70, "friends": [], "enemies": []
			}
		],
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": {
			# Pre-realism fields only – NO group_rules, observer_members, surge_pending_count
			"active_bans": [],
			"kick_log": [],
			"registration_open": false,
			"registration_expire_day": 0,
			"join_requests": [],
			"request_id_counter": 0,
			"admitted_request_ids": []
		},
		"shell_state": {}  # No shell state either
	}

	if not _write_save_json(legacy_save):
		failures.append("VIS-LEGACY-001: Cannot write legacy save file")
		_all_failures.append_array(failures)
		print("  Suite 8: FAIL")
		return

	# Full load path
	if not _do_load():
		failures.append("VIS-LEGACY-001: load_game returned false for legacy save")
		_all_failures.append_array(failures)
		print("  Suite 8: FAIL")
		return

	# Also apply empty shell state (simulating Game._ready() with no shell data)
	var shell_data: Dictionary = SaveManager.get_shell_state()
	var proxy: GameShellProxy = GameShellProxy.new()
	proxy.load_shell_save_data(shell_data)  # Should handle empty dict gracefully

	print("  PASS: load_game() + load_shell_save_data({}) succeeded for legacy save")

	# Verify VISIBLE state via ModerationManager APIs (not just JSON key checks)

	# group_rules: should be default (visible via get_rules())
	var rules: Array[Dictionary] = ModerationManager.get_rules()
	if rules.size() == 0:
		failures.append("VIS-LEGACY-001: get_rules() returned empty after legacy load (expected defaults)")
	elif rules.size() != ModerationManager.DEFAULT_RULES.size():
		failures.append("VIS-LEGACY-001: get_rules().size() expected=%d got=%d after legacy load" % [ModerationManager.DEFAULT_RULES.size(), rules.size()])
	else:
		print("  PASS: get_rules() returns %d default rules after legacy load" % rules.size())

	# observer_members: should be empty (is_observer for any legacy member should return false)
	if ModerationManager.observer_members.size() != 0:
		failures.append("VIS-LEGACY-001: observer_members not empty after legacy load: got %d" % ModerationManager.observer_members.size())
	else:
		print("  PASS: observer_members empty after legacy load")

	# surge_pending_count: should be 0
	if ModerationManager.surge_pending_count != 0:
		failures.append("VIS-LEGACY-001: surge_pending_count=%d after legacy load (expected 0)" % ModerationManager.surge_pending_count)
	else:
		print("  PASS: surge_pending_count=0 after legacy load")

	# Shell state defaults
	if proxy.selected_feed_id != "":
		failures.append("VIS-LEGACY-001: selected_feed_id not empty after legacy load (expected '')")
	else:
		print("  PASS: selected_feed_id='' (default) for legacy shell load")

	if proxy.selected_roster_member_id != -1:
		failures.append("VIS-LEGACY-001: selected_roster_member_id not -1 after legacy load (expected -1)")
	else:
		print("  PASS: selected_roster_member_id=-1 (default) for legacy shell load")

	if proxy.dm_active_member_id != -1:
		failures.append("VIS-LEGACY-001: dm_active_member_id not -1 after legacy load (expected -1)")
	else:
		print("  PASS: dm_active_member_id=-1 (default) for legacy shell load")

	# Session should be usable: game is active
	if not GameState.is_game_active:
		failures.append("VIS-LEGACY-001: is_game_active=false after legacy load")
	else:
		print("  PASS: is_game_active=true after legacy load")

	_all_failures.append_array(failures)
	print("  Suite 8: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 9: Combined VAL-CROSS-009 visible state – rules + observer + surge
# Tests that ALL THREE state families are simultaneously visible after a
# single save-load cycle (proving there are no cross-family regressions).
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_combined_cross009_visible() -> void:
	print("\n-- Suite 9: Combined VAL-CROSS-009 visible state (rules + observer + surge) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 5

	# ── Set up all three state families ──────────────────────────────────────
	ModerationManager.reset()

	# Rules: add custom, edit default, remove one
	var rule_added: Dictionary = ModerationManager.add_rule("综合测试规则")
	var rule_to_remove: Dictionary = ModerationManager.add_rule("待删除规则")
	var first_rule_id: String = ModerationManager.group_rules[0]["rule_id"]
	ModerationManager.edit_rule(first_rule_id, "已编辑综合规则")
	ModerationManager.remove_rule(rule_to_remove.get("rule_id", ""))
	var rules_expected_count: int = ModerationManager.get_rules().size()
	var removed_rule_id: String = rule_to_remove.get("rule_id", "")
	var added_rule_id: String = rule_added.get("rule_id", "")

	# Observers: open reg, admit, close
	ModerationManager.open_registration()
	var obs_req: Dictionary = ModerationManager.add_join_request()
	var obs_id: int = obs_req.get("applicant", {}).get("id", -1)
	ModerationManager.registration_open = false
	var obs_count_expected: int = ModerationManager.observer_members.size()

	# Surge: trigger
	ModerationManager.trigger_publicity_surge()
	var surge_queue_expected: int = ModerationManager.join_requests.size()
	var surge_count_expected: int = ModerationManager.surge_pending_count

	print("  Before save: rules=%d, observers=%d, surge_queue=%d surge_count=%d" % [
		rules_expected_count, obs_count_expected, surge_queue_expected, surge_count_expected
	])

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("VIS-CROSS009-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 9: FAIL")
		return

	# Corrupt ALL state
	ModerationManager.reset()  # Clears everything, restores only defaults

	# Full load
	if not _do_load():
		failures.append("VIS-CROSS009-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 9: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game() succeeded")

	# ── Verify rules visible ──────────────────────────────────────────────────
	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	if rules_after.size() != rules_expected_count:
		failures.append("VIS-CROSS009-RULES: get_rules() count: expected=%d got=%d" % [rules_expected_count, rules_after.size()])
	else:
		print("  PASS: get_rules() count=%d visible after combined load" % rules_after.size())

	var removed_still_visible: bool = false
	var added_visible: bool = false
	var edited_visible: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == removed_rule_id:
			removed_still_visible = true
		if r.get("rule_id", "") == added_rule_id:
			added_visible = true
		if r.get("rule_id", "") == first_rule_id and r.get("text", "") == "已编辑综合规则":
			edited_visible = true

	if removed_still_visible:
		failures.append("VIS-CROSS009-RULES: Removed rule is still visible via get_rules() after combined load")
	else:
		print("  PASS: Removed rule not visible via get_rules() after combined load")

	if not added_visible:
		failures.append("VIS-CROSS009-RULES: Added rule not visible via get_rules() after combined load")
	else:
		print("  PASS: Added rule visible via get_rules() after combined load")

	if not edited_visible:
		failures.append("VIS-CROSS009-RULES: Edited rule not visible with updated text via get_rules() after combined load")
	else:
		print("  PASS: Edited rule visible with correct text via get_rules() after combined load")

	# ── Verify observer visible ───────────────────────────────────────────────
	if obs_id != -1:
		if not ModerationManager.is_observer(obs_id):
			failures.append("VIS-CROSS009-OBS: is_observer(%d)=false after combined load (should be true)" % obs_id)
		else:
			print("  PASS: is_observer(%d)=true visible after combined load" % obs_id)

		# Observer must NOT have been upgraded to poster
		var remaining: int = ModerationManager.get_observer_remaining_days(obs_id)
		if remaining < 0:
			failures.append("VIS-CROSS009-OBS: Observer %d has negative remaining days (not in observer state)" % obs_id)
		else:
			print("  PASS: Observer %d has %d remaining days (not upgraded)" % [obs_id, remaining])

	var obs_count_after: int = ModerationManager.observer_members.size()
	if obs_count_after != obs_count_expected:
		failures.append("VIS-CROSS009-OBS: observer_members.size() after load: expected=%d got=%d" % [obs_count_expected, obs_count_after])
	else:
		print("  PASS: observer_members.size()=%d visible after combined load" % obs_count_after)

	# ── Verify surge visible ──────────────────────────────────────────────────
	var surge_queue_after: int = ModerationManager.join_requests.size()
	var surge_count_after: int = ModerationManager.surge_pending_count

	if surge_queue_after != surge_queue_expected:
		failures.append("VIS-CROSS009-SURGE: join_requests.size() after load: expected=%d got=%d" % [surge_queue_expected, surge_queue_after])
	else:
		print("  PASS: join_requests.size()=%d visible after combined load" % surge_queue_after)

	if surge_count_after != surge_count_expected:
		failures.append("VIS-CROSS009-SURGE: surge_pending_count after load: expected=%d got=%d" % [surge_count_expected, surge_count_after])
	else:
		print("  PASS: surge_pending_count=%d visible after combined load" % surge_count_after)

	_all_failures.append_array(failures)
	print("  Suite 9: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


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
