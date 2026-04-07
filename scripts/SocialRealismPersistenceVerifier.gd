extends Node

## SocialRealismPersistenceVerifier – deterministic headless round-trip test for
## the social-realism follow-up state families added in the social-realism milestone.
##
## Validates:
##   VAL-SAVE-001: Round trip preserves mutable rules, observer state, and surge state
##   VAL-SAVE-004: Save JSON explicitly distinguishes new realism state families
##   VAL-CROSS-009: Rules / observer admissions / surge all survive save-load without
##                  regression (observers not upgraded, removed rules not resurrected,
##                  application count not lost)
##
## Also covers:
##   - Compact mixed-feed presentation field persists through SaveManager round-trip
##   - Legacy saves (missing new fields) load with safe defaults
##   - Rule changes, observer status, and surge count survive save-load without reset

const TEST_SLOT: int = 98  # Dedicated slot so we don't disturb real saves

var _all_failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== SocialRealismPersistenceVerifier: New Realism State Families Round-Trip ===")

	_run_suite_rules_save_load()
	_run_suite_observer_save_load()
	_run_suite_surge_save_load()
	_run_suite_compact_feed_save_load()
	_run_suite_combined_cross009()
	_run_suite_legacy_realism_defaults()
	_cleanup_test_slot()

	print("\n=== SocialRealismPersistenceVerifier DONE: %d failure(s) ===" % _all_failures.size())
	for f in _all_failures:
		push_error(f)
		print("  FAIL: " + f)

	if _all_failures.is_empty():
		print("  ALL SOCIAL-REALISM PERSISTENCE CHECKS PASSED")
		get_tree().quit(0)
	else:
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

func _init_fresh_state() -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	EventManager.pending_events.clear()
	EventManager.delayed_consequences.clear()
	EventManager.recent_events.clear()
	SaveManager._pending_shell_state.clear()

# ─────────────────────────────────────────────────────────────────────────────
# Suite 1: Mutable rules persist and round-trip through SaveManager
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_rules_save_load() -> void:
	print("\n-- Suite 1: Mutable rules round-trip (VAL-SAVE-001 / VAL-SAVE-004) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 3

	# Build a custom rule set: add/edit/remove rules from the defaults
	ModerationManager.reset()  # Sets defaults
	var r1: Dictionary = ModerationManager.add_rule("禁止分享外链")
	var r2: Dictionary = ModerationManager.add_rule("发言须文明礼貌")
	# Edit the first default rule
	var default_rule_id: String = ModerationManager.group_rules[0]["rule_id"]
	ModerationManager.edit_rule(default_rule_id, "严禁广告（已更新）")
	# Remove the second default rule
	var second_rule_id: String = ModerationManager.group_rules[1]["rule_id"]
	ModerationManager.remove_rule(second_rule_id)

	var rules_before: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_before: int = rules_before.size()
	var r1_id: String = r1.get("rule_id", "")
	var r2_id: String = r2.get("rule_id", "")
	var edited_text_before: String = ModerationManager.group_rules[0]["text"]

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("RULES-SL-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL")
		return

	# ── Verify JSON explicitly has group_rules and rule_id_counter (VAL-SAVE-004) ──
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if sf == null:
		failures.append("RULES-SL-004: Cannot open save JSON for inspection")
	else:
		var json_str: String = sf.get_as_text()
		sf.close()
		var json: JSON = JSON.new()
		if json.parse(json_str) != OK:
			failures.append("RULES-SL-004: Save JSON is not valid")
		else:
			var ms: Dictionary = json.data.get("moderation_state", {})
			if not ms.has("group_rules"):
				failures.append("RULES-SL-004: moderation_state missing 'group_rules' key")
			else:
				var saved_rules: Array = ms["group_rules"]
				print("  PASS: moderation_state.group_rules present (%d rules)" % saved_rules.size())
				if saved_rules.size() != rule_count_before:
					failures.append("RULES-SL-004: Saved rule count mismatch: expected=%d got=%d" % [rule_count_before, saved_rules.size()])
				else:
					print("  PASS: Correct rule count in saved JSON (%d)" % saved_rules.size())

			if not ms.has("rule_id_counter"):
				failures.append("RULES-SL-004: moderation_state missing 'rule_id_counter' key")
			else:
				print("  PASS: moderation_state.rule_id_counter present (%d)" % ms["rule_id_counter"])

	# Corrupt in-memory state
	ModerationManager.reset()
	GameState.current_day = 999

	# Load
	if not _do_load():
		failures.append("RULES-SL-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game succeeded")

	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_after: int = rules_after.size()

	# Verify rule count
	if rule_count_after != rule_count_before:
		failures.append("RULES-SL-001: Rule count mismatch after load: expected=%d got=%d" % [rule_count_before, rule_count_after])
	else:
		print("  PASS: Rule count preserved after load (%d)" % rule_count_after)

	# Verify edited rule text is preserved (removed rule is NOT resurrected)
	var edited_found: bool = false
	var removed_found: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == default_rule_id and r.get("text", "") == edited_text_before:
			edited_found = true
		if r.get("rule_id", "") == second_rule_id:
			removed_found = true

	if not edited_found:
		failures.append("RULES-SL-001: Edited rule text not preserved after load (expected '%s')" % edited_text_before)
	else:
		print("  PASS: Edited rule text preserved after load ('%s')" % edited_text_before)

	if removed_found:
		failures.append("RULES-SL-001: Removed rule resurrected after load (rule_id=%s)" % second_rule_id)
	else:
		print("  PASS: Removed rule not resurrected after load")

	# Verify added rules are present by rule_id
	var r1_found: bool = false
	var r2_found: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == r1_id:
			r1_found = true
		if r.get("rule_id", "") == r2_id:
			r2_found = true

	if not r1_found:
		failures.append("RULES-SL-001: Added rule '%s' not found after load (rule_id=%s)" % [r1.get("text", ""), r1_id])
	else:
		print("  PASS: Added rule '%s' preserved after load" % r1.get("text", ""))

	if not r2_found:
		failures.append("RULES-SL-001: Added rule '%s' not found after load (rule_id=%s)" % [r2.get("text", ""), r2_id])
	else:
		print("  PASS: Added rule '%s' preserved after load" % r2.get("text", ""))

	# Verify rule_id_counter ensures new IDs remain unique after load
	# (new rules after load should get IDs higher than any existing rule_id)
	var new_rule_after_load: Dictionary = ModerationManager.add_rule("加载后新增规则测试")
	var new_id_after_load: String = new_rule_after_load.get("rule_id", "")
	var id_collision: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == new_id_after_load:
			id_collision = true
			break
	ModerationManager.remove_rule(new_id_after_load)  # Clean up

	if id_collision:
		failures.append("RULES-SL-001: New rule after load has ID collision with existing rule ('%s')" % new_id_after_load)
	else:
		print("  PASS: New rule after load gets unique ID ('%s')" % new_id_after_load)

	_all_failures.append_array(failures)
	print("  Suite 1: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 2: Observer/read-only state persists and round-trips through SaveManager
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_observer_save_load() -> void:
	print("\n-- Suite 2: Observer/read-only state round-trip (VAL-SAVE-001 / VAL-SAVE-004) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 1

	# Open registration and admit two observers
	ModerationManager.open_registration()
	var req1: Dictionary = ModerationManager.add_join_request()
	var req2: Dictionary = ModerationManager.add_join_request()

	var obs1_id: int = req1.get("applicant", {}).get("id", -1)
	var obs2_id: int = req2.get("applicant", {}).get("id", -1)

	if obs1_id == -1 or obs2_id == -1:
		failures.append("OBS-SL-SETUP: Could not obtain observer IDs for test")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL (setup failed)")
		return

	if not ModerationManager.is_observer(obs1_id):
		failures.append("OBS-SL-SETUP: obs1 not in observer state before save")
	if not ModerationManager.is_observer(obs2_id):
		failures.append("OBS-SL-SETUP: obs2 not in observer state before save")

	var obs1_promote_day: int = -1
	var obs2_promote_day: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == obs1_id:
			obs1_promote_day = obs["promote_day"]
		if obs["member_id"] == obs2_id:
			obs2_promote_day = obs["promote_day"]

	var observer_count_before: int = ModerationManager.observer_members.size()

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("OBS-SL-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return

	# ── Verify JSON explicitly has observer_members (VAL-SAVE-004) ──────────
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if sf == null:
		failures.append("OBS-SL-004: Cannot open save JSON for inspection")
	else:
		var json_str: String = sf.get_as_text()
		sf.close()
		var json: JSON = JSON.new()
		if json.parse(json_str) != OK:
			failures.append("OBS-SL-004: Save JSON is not valid")
		else:
			var ms: Dictionary = json.data.get("moderation_state", {})
			if not ms.has("observer_members"):
				failures.append("OBS-SL-004: moderation_state missing 'observer_members' key")
			else:
				var saved_obs: Array = ms["observer_members"]
				print("  PASS: moderation_state.observer_members present (%d entries)" % saved_obs.size())
				if saved_obs.size() != observer_count_before:
					failures.append("OBS-SL-004: Saved observer count mismatch: expected=%d got=%d" % [observer_count_before, saved_obs.size()])
				else:
					print("  PASS: Correct observer count in saved JSON (%d)" % saved_obs.size())
				# Verify each entry has required fields
				for entry in saved_obs:
					if not entry.has("member_id"):
						failures.append("OBS-SL-004: observer entry missing 'member_id'")
					if not entry.has("promote_day"):
						failures.append("OBS-SL-004: observer entry missing 'promote_day'")

	# Corrupt in-memory state
	ModerationManager.observer_members.clear()
	GameState.current_day = 999

	# Load
	if not _do_load():
		failures.append("OBS-SL-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game succeeded")

	# Verify both observers are still in observer state (NOT upgraded to poster)
	if not ModerationManager.is_observer(obs1_id):
		failures.append("OBS-SL-001: obs1 lost observer status after load (upgraded to poster)")
	else:
		print("  PASS: obs1 is still an observer after load")

	if not ModerationManager.is_observer(obs2_id):
		failures.append("OBS-SL-001: obs2 lost observer status after load (upgraded to poster)")
	else:
		print("  PASS: obs2 is still an observer after load")

	# Verify promote_day is preserved
	var obs1_promote_after: int = -1
	var obs2_promote_after: int = -1
	for obs in ModerationManager.observer_members:
		if obs["member_id"] == obs1_id:
			obs1_promote_after = obs["promote_day"]
		if obs["member_id"] == obs2_id:
			obs2_promote_after = obs["promote_day"]

	if obs1_promote_after != obs1_promote_day:
		failures.append("OBS-SL-001: obs1 promote_day changed: before=%d after=%d" % [obs1_promote_day, obs1_promote_after])
	else:
		print("  PASS: obs1 promote_day preserved (%d)" % obs1_promote_after)

	if obs2_promote_after != obs2_promote_day:
		failures.append("OBS-SL-001: obs2 promote_day changed: before=%d after=%d" % [obs2_promote_day, obs2_promote_after])
	else:
		print("  PASS: obs2 promote_day preserved (%d)" % obs2_promote_after)

	# Verify observer count
	var observer_count_after: int = ModerationManager.observer_members.size()
	if observer_count_after != observer_count_before:
		failures.append("OBS-SL-001: Observer count changed: expected=%d got=%d" % [observer_count_before, observer_count_after])
	else:
		print("  PASS: Observer count preserved (%d)" % observer_count_after)

	_all_failures.append_array(failures)
	print("  Suite 2: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 3: Publicity/promotion surge state round-trips through SaveManager
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_surge_save_load() -> void:
	print("\n-- Suite 3: Publicity surge state round-trip (VAL-SAVE-001 / VAL-SAVE-004) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 2
	ModerationManager.registration_open = false

	# Trigger a publicity surge to populate pending requests
	var added: int = ModerationManager.trigger_publicity_surge()
	var pre_queue_size: int = ModerationManager.join_requests.size()
	var pre_surge_count: int = ModerationManager.surge_pending_count

	if added == 0:
		failures.append("SURGE-SL-SETUP: trigger_publicity_surge returned 0")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL (setup failed)")
		return

	print("  Setup: triggered surge of %d requests (total queue=%d)" % [added, pre_queue_size])

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("SURGE-SL-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL")
		return

	# ── Verify JSON explicitly has surge_pending_count (VAL-SAVE-004) ────────
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if sf == null:
		failures.append("SURGE-SL-004: Cannot open save JSON for inspection")
	else:
		var json_str: String = sf.get_as_text()
		sf.close()
		var json: JSON = JSON.new()
		if json.parse(json_str) != OK:
			failures.append("SURGE-SL-004: Save JSON is not valid")
		else:
			var ms: Dictionary = json.data.get("moderation_state", {})
			if not ms.has("surge_pending_count"):
				failures.append("SURGE-SL-004: moderation_state missing 'surge_pending_count' key")
			else:
				print("  PASS: moderation_state.surge_pending_count present (%d)" % ms["surge_pending_count"])

			# Verify join_requests are stored distinctly (not inferred from aggregate)
			if not ms.has("join_requests"):
				failures.append("SURGE-SL-004: moderation_state missing 'join_requests' key")
			else:
				var saved_reqs: Array = ms["join_requests"]
				if saved_reqs.size() != pre_queue_size:
					failures.append("SURGE-SL-004: Saved join_requests size mismatch: expected=%d got=%d" % [pre_queue_size, saved_reqs.size()])
				else:
					print("  PASS: join_requests explicitly stored (%d entries)" % saved_reqs.size())
				# Verify surge_origin flag is preserved in saved requests
				var surge_origin_count: int = 0
				for req in saved_reqs:
					if req.get("surge_origin", false):
						surge_origin_count += 1
				if surge_origin_count != pre_queue_size:
					failures.append("SURGE-SL-004: surge_origin not preserved for all surge requests in save: expected=%d got=%d" % [pre_queue_size, surge_origin_count])
				else:
					print("  PASS: All surge requests have surge_origin=true in saved JSON")

	# Corrupt in-memory state
	ModerationManager.join_requests.clear()
	ModerationManager.surge_pending_count = 0
	GameState.current_day = 999

	# Load
	if not _do_load():
		failures.append("SURGE-SL-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 3: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game succeeded")

	# Verify pending requests are preserved
	var post_queue_size: int = ModerationManager.join_requests.size()
	if post_queue_size != pre_queue_size:
		failures.append("SURGE-SL-001: join_requests.size() after load: expected=%d got=%d" % [pre_queue_size, post_queue_size])
	else:
		print("  PASS: join_requests count preserved after load (%d)" % post_queue_size)

	# Verify surge_pending_count is preserved
	var post_surge_count: int = ModerationManager.surge_pending_count
	if post_surge_count != pre_surge_count:
		failures.append("SURGE-SL-001: surge_pending_count after load: expected=%d got=%d" % [pre_surge_count, post_surge_count])
	else:
		print("  PASS: surge_pending_count preserved after load (%d)" % post_surge_count)

	# Verify surge requests are NOT auto-admitted after load (still pending)
	# The setup started with 5 members, no members should have been auto-admitted
	# (surge with registration closed = pending queue, not admits)
	var bad_auto_admits: int = 0
	for req in ModerationManager.join_requests:
		if req.get("auto_admitted", false):
			bad_auto_admits += 1
	if bad_auto_admits > 0:
		failures.append("SURGE-SL-001: %d surge requests have auto_admitted=true after load (should be false)" % bad_auto_admits)
	else:
		print("  PASS: No surge requests auto-admitted after load")

	_all_failures.append_array(failures)
	print("  Suite 3: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 4: Compact mixed-feed presentation field persists (VAL-SAVE-001)
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_compact_feed_save_load() -> void:
	print("\n-- Suite 4: Compact mixed-feed presentation field round-trip (VAL-SAVE-001) --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 2

	# Build a shell state that includes both "chat" and "repost" presentation entries
	var shell_state: Dictionary = {
		"feed_items": [
			{
				"id": "feed_chat_1",
				"type": "event",
				"presentation": "chat",
				"text": "用户甲：测试聊天消息",
				"actionable": true,
				"resolved": false,
				"event_data": {
					"id": "test_event_chat",
					"instance_id": "inst_chat_1",
					"title": "聊天测试",
					"text": "完整事件文本",
					"category": "drama",
					"choices": []
				},
				"event_id": "test_event_chat",
				"event_instance_id": "inst_chat_1"
			},
			{
				"id": "feed_repost_1",
				"type": "event",
				"presentation": "repost",
				"text": "↩ 转发测试\n这是转发内容摘要…",
				"actionable": true,
				"resolved": false,
				"event_data": {
					"id": "test_event_repost",
					"instance_id": "inst_repost_1",
					"title": "转发测试",
					"text": "完整转发内容",
					"category": "growth",
					"choices": []
				},
				"event_id": "test_event_repost",
				"event_instance_id": "inst_repost_1"
			},
			{
				"id": "feed_system_1",
				"type": "system",
				"presentation": "system",
				"text": "系统消息测试",
				"actionable": false,
				"resolved": false
			}
		],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 3,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1
	}

	# Save
	if not _write_save_json(_build_save_data(shell_state)):
		failures.append("FEED-SL-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL")
		return

	# ── Verify JSON shell_state has presentation field in feed_items ──────────
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if sf == null:
		failures.append("FEED-SL-004: Cannot open save JSON for inspection")
	else:
		var json_str: String = sf.get_as_text()
		sf.close()
		var json: JSON = JSON.new()
		if json.parse(json_str) != OK:
			failures.append("FEED-SL-004: Save JSON is not valid")
		else:
			var ss: Dictionary = json.data.get("shell_state", {})
			var feed: Array = ss.get("feed_items", [])
			var chat_found: bool = false
			var repost_found: bool = false
			for fi in feed:
				var p: String = fi.get("presentation", "")
				if p == "chat":
					chat_found = true
				elif p == "repost":
					repost_found = true
			if not chat_found:
				failures.append("FEED-SL-004: No 'chat' presentation entry found in saved feed_items")
			else:
				print("  PASS: 'chat' presentation entry found in saved feed_items")
			if not repost_found:
				failures.append("FEED-SL-004: No 'repost' presentation entry found in saved feed_items")
			else:
				print("  PASS: 'repost' presentation entry found in saved feed_items")

	# Load
	if not _do_load():
		failures.append("FEED-SL-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 4: FAIL")
		return

	# Inspect pending shell state
	var loaded_shell: Dictionary = SaveManager._pending_shell_state
	var feed_items_loaded: Array = loaded_shell.get("feed_items", [])
	SaveManager._pending_shell_state.clear()

	if feed_items_loaded.size() != 3:
		failures.append("FEED-SL-001: feed_items count after load: expected=3 got=%d" % feed_items_loaded.size())
	else:
		print("  PASS: feed_items count preserved after load (%d)" % feed_items_loaded.size())

	# Verify presentation fields are preserved
	var chat_pres_found: bool = false
	var repost_pres_found: bool = false
	var system_pres_found: bool = false
	for fi in feed_items_loaded:
		var p: String = fi.get("presentation", "")
		var fid: String = fi.get("id", "")
		if fid == "feed_chat_1" and p == "chat":
			chat_pres_found = true
		elif fid == "feed_repost_1" and p == "repost":
			repost_pres_found = true
		elif fid == "feed_system_1" and p == "system":
			system_pres_found = true

	if not chat_pres_found:
		failures.append("FEED-SL-001: 'chat' presentation not preserved for feed_chat_1 after load")
	else:
		print("  PASS: 'chat' presentation preserved for feed_chat_1")

	if not repost_pres_found:
		failures.append("FEED-SL-001: 'repost' presentation not preserved for feed_repost_1 after load")
	else:
		print("  PASS: 'repost' presentation preserved for feed_repost_1")

	if not system_pres_found:
		failures.append("FEED-SL-001: 'system' presentation not preserved for feed_system_1 after load")
	else:
		print("  PASS: 'system' presentation preserved for feed_system_1")

	# Verify event_instance_id is preserved
	var inst_id_preserved: bool = false
	for fi in feed_items_loaded:
		if fi.get("id", "") == "feed_chat_1" and fi.get("event_instance_id", "") == "inst_chat_1":
			inst_id_preserved = true
			break
	if not inst_id_preserved:
		failures.append("FEED-SL-001: event_instance_id not preserved for feed_chat_1 after load")
	else:
		print("  PASS: event_instance_id preserved for feed_chat_1 after load")

	_all_failures.append_array(failures)
	print("  Suite 4: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 5: Combined VAL-CROSS-009 – rules + observer + surge all survive save-load
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_combined_cross009() -> void:
	print("\n-- Suite 5: Combined VAL-CROSS-009 – rules + observers + surge --")
	var failures: Array[String] = []

	_init_fresh_state()
	GameState.current_day = 4

	# ── Set up rules state ────────────────────────────────────────────────────
	ModerationManager.reset()
	ModerationManager.add_rule("自定义规则A")
	var rule_to_remove: Dictionary = ModerationManager.add_rule("待删除规则B")
	ModerationManager.add_rule("自定义规则C")
	ModerationManager.remove_rule(rule_to_remove.get("rule_id", ""))
	var rules_before: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_before: int = rules_before.size()
	var removed_rule_id: String = rule_to_remove.get("rule_id", "")

	# ── Set up observer state ─────────────────────────────────────────────────
	ModerationManager.open_registration()
	var obs_req: Dictionary = ModerationManager.add_join_request()
	var obs_id: int = obs_req.get("applicant", {}).get("id", -1)
	# Close registration to prevent further auto-admits
	ModerationManager.registration_open = false
	var obs_count_before: int = ModerationManager.observer_members.size()

	# ── Set up publicity surge state ──────────────────────────────────────────
	var surge_added: int = ModerationManager.trigger_publicity_surge()
	var surge_queue_before: int = ModerationManager.join_requests.size()
	var surge_count_before: int = ModerationManager.surge_pending_count

	print("  Setup: rules=%d, observers=%d, surge_queue=%d" % [rule_count_before, obs_count_before, surge_queue_before])

	# Save
	if not _write_save_json(_build_save_data()):
		failures.append("CROSS009-001: Cannot write save file")
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return

	# Corrupt all in-memory state
	ModerationManager.reset()  # Resets rules to defaults, clears observers/surge
	GameState.current_day = 999

	# Load
	if not _do_load():
		failures.append("CROSS009-001: load_game returned false")
		_all_failures.append_array(failures)
		print("  Suite 5: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game succeeded")

	# ── Verify rules ──────────────────────────────────────────────────────────
	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_after: int = rules_after.size()

	if rule_count_after != rule_count_before:
		failures.append("CROSS009-RULES: Rule count mismatch: expected=%d got=%d" % [rule_count_before, rule_count_after])
	else:
		print("  PASS: Rule count preserved (%d)" % rule_count_after)

	var removed_found: bool = false
	for r in rules_after:
		if r.get("rule_id", "") == removed_rule_id:
			removed_found = true
			break
	if removed_found:
		failures.append("CROSS009-RULES: Removed rule resurrected after combined save-load")
	else:
		print("  PASS: Removed rule not resurrected after combined save-load")

	# ── Verify observer state ─────────────────────────────────────────────────
	var obs_count_after: int = ModerationManager.observer_members.size()
	if obs_count_after != obs_count_before:
		failures.append("CROSS009-OBS: Observer count mismatch: expected=%d got=%d" % [obs_count_before, obs_count_after])
	else:
		print("  PASS: Observer count preserved (%d)" % obs_count_after)

	if obs_id != -1 and not ModerationManager.is_observer(obs_id):
		failures.append("CROSS009-OBS: Observer id=%d lost observer status after combined save-load" % obs_id)
	elif obs_id != -1:
		print("  PASS: Observer id=%d preserved as observer after combined save-load" % obs_id)

	# Observer must NOT be upgraded to poster by save-load
	if obs_id != -1 and not ModerationManager.is_observer(obs_id):
		failures.append("CROSS009-OBS: Observer upgraded to poster by combined save-load (regression)")

	# ── Verify surge/application state ───────────────────────────────────────
	var surge_queue_after: int = ModerationManager.join_requests.size()
	var surge_count_after: int = ModerationManager.surge_pending_count

	if surge_queue_after != surge_queue_before:
		failures.append("CROSS009-SURGE: join_requests count mismatch: expected=%d got=%d" % [surge_queue_before, surge_queue_after])
	else:
		print("  PASS: join_requests count preserved after combined save-load (%d)" % surge_queue_after)

	if surge_count_after != surge_count_before:
		failures.append("CROSS009-SURGE: surge_pending_count mismatch: expected=%d got=%d" % [surge_count_before, surge_count_after])
	else:
		print("  PASS: surge_pending_count preserved (%d)" % surge_count_after)

	_all_failures.append_array(failures)
	print("  Suite 5: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 6: Legacy saves without new realism fields load with safe defaults
# ─────────────────────────────────────────────────────────────────────────────

func _run_suite_legacy_realism_defaults() -> void:
	print("\n-- Suite 6: Legacy save – new realism fields get safe defaults (VAL-SAVE-003) --")
	var failures: Array[String] = []

	# Write a legacy-style moderation_state that lacks group_rules, observer_members,
	# and surge_pending_count (simulates a save from before this milestone)
	var legacy_save: Dictionary = {
		"version": "1.3.0",
		"timestamp": "2025-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 20,
			"morale": 55,
			"reputation": 45,
			"activity": 40,
			"current_day": 7,
			"group_level": 1,
			"member_days": 140,
			"pacing_mode": "normal",
			"items_surfaced_today": 0,
			"day_decay_applied": false
		},
		"members": [
			{
				"id": 1, "username": "旧成员甲", "avatar_seed": 1,
				"personality": "helpful", "activity_level": 50, "tenure": 10,
				"morale": 70, "friends": [], "enemies": []
			},
			{
				"id": 2, "username": "旧成员乙", "avatar_seed": 2,
				"personality": "lurker", "activity_level": 30, "tenure": 5,
				"morale": 60, "friends": [], "enemies": []
			}
		],
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": {
			# Contains only the pre-realism fields – NO group_rules, observer_members, surge_pending_count
			"active_bans": [],
			"kick_log": [],
			"registration_open": false,
			"registration_expire_day": 0,
			"join_requests": [],
			"request_id_counter": 0,
			"admitted_request_ids": []
		},
		"shell_state": {}
	}

	if not _write_save_json(legacy_save):
		failures.append("LEGACY-001: Cannot write legacy save fixture")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return

	# Load
	if not _do_load():
		failures.append("LEGACY-001: load_game returned false for legacy save")
		_all_failures.append_array(failures)
		print("  Suite 6: FAIL")
		return
	SaveManager._pending_shell_state.clear()
	print("  PASS: load_game succeeded for legacy save")

	# Verify safe defaults for new realism fields

	# group_rules: should get default rules (not empty, not crash)
	var rules_loaded: Array[Dictionary] = ModerationManager.get_rules()
	if rules_loaded.size() == 0:
		failures.append("LEGACY-001: group_rules empty after legacy load (expected default rules)")
	elif rules_loaded.size() != ModerationManager.DEFAULT_RULES.size():
		failures.append("LEGACY-001: group_rules count after legacy load: expected=%d got=%d" % [ModerationManager.DEFAULT_RULES.size(), rules_loaded.size()])
	else:
		print("  PASS: group_rules defaulted to %d rules for legacy save" % rules_loaded.size())

	# observer_members: should be empty (no observers in legacy save)
	var obs_count: int = ModerationManager.observer_members.size()
	if obs_count != 0:
		failures.append("LEGACY-001: observer_members not empty after legacy load: got %d" % obs_count)
	else:
		print("  PASS: observer_members empty (safe default) for legacy save")

	# surge_pending_count: should be 0
	var surge_count: int = ModerationManager.surge_pending_count
	if surge_count != 0:
		failures.append("LEGACY-001: surge_pending_count not 0 after legacy load: got %d" % surge_count)
	else:
		print("  PASS: surge_pending_count=0 (safe default) for legacy save")

	# Game should be usable
	if not GameState.is_game_active:
		failures.append("LEGACY-001: is_game_active=false after legacy load")
	else:
		print("  PASS: is_game_active=true after legacy load")

	# Verify the session remains functional: can add a rule, add a join request
	var new_rule: Dictionary = ModerationManager.add_rule("加载后新规则")
	if new_rule.is_empty():
		failures.append("LEGACY-001: add_rule() failed after legacy load")
	else:
		print("  PASS: Can add new rule after legacy load (id=%s)" % new_rule.get("rule_id", ""))
		ModerationManager.remove_rule(new_rule.get("rule_id", ""))

	_all_failures.append_array(failures)
	print("  Suite 6: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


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
