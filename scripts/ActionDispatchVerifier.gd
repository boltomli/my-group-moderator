extends Node

## ActionDispatchVerifier – headless verifier for M2 action dispatch.
##
## Validates:
##   M2-RUL-001: Resolving a rules-debate event with "modify rules" choice calls
##               ModerationManager.add_rule/edit_rule; rules list updated.
##   M2-RUL-002: Resolving with "enforce existing" choice does NOT mutate rules.
##   M2-RUL-003: events.json rule-related events include an action field.
##   M2-BAN-001: Resolving moderation event with "封禁" calls apply_temp_ban;
##               member removed from active roster.
##   M2-BAN-002: Resolving moderation event with "踢出" calls kick_member;
##               member permanently removed.
##   M2-BAN-003: After event-triggered ban, is_banned()==true and
##               get_ban_remaining_days() > 0.
##   M2-CMP-002: Pre-M2 events (no action field) still resolve correctly.
##
## Approach:
##   1. Instantiate Game.tscn so all signals are wired.
##   2. Manually inject synthetic pending events into EventManager with and
##      without action fields, then simulate _on_choice_selected() via the
##      Game scene's public choice resolution path.
##   3. Verify side-effects in ModerationManager's canonical state.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== ActionDispatchVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Load Game.tscn so signals are live
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── M2-RUL-003: events.json rule-related events have action field ─────
	print("\n-- M2-RUL-003: events.json action field present for rule events --")
	_test_rule_events_have_action_field(failures)

	# ── M2-RUL-001: rules_debate "修改规则" choice triggers add_rule ──────
	print("\n-- M2-RUL-001: rules_debate modify-rules choice triggers add_rule --")
	await _test_rule_modify_choice(failures, game)

	# ── M2-RUL-002: rules_debate "强制执行" choice does NOT mutate rules ─
	print("\n-- M2-RUL-002: rules_debate enforce choice does not mutate rules --")
	await _test_rule_enforce_choice(failures, game)

	# ── M2-BAN-001: moderation event "封禁" choice triggers temp_ban ─────
	print("\n-- M2-BAN-001: ban choice calls apply_temp_ban --")
	await _test_ban_choice(failures, game)

	# ── M2-BAN-002: moderation event "踢出" choice triggers kick_member ──
	print("\n-- M2-BAN-002: kick choice calls kick_member --")
	await _test_kick_choice(failures, game)

	# ── M2-CMP-002: stat-only choices still work (backward compatibility) ─
	print("\n-- M2-CMP-002: stat-only choice (no action) still resolves correctly --")
	await _test_stat_only_choice(failures, game)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# M2-RUL-003: events.json rule events have action field
# ─────────────────────────────────────────────────────────────────────────────

func _test_rule_events_have_action_field(failures: Array[String]) -> void:
	# Load events.json directly to inspect action fields.
	var file: FileAccess = FileAccess.open("res://data/events/events.json", FileAccess.READ)
	if file == null:
		failures.append("M2-RUL-003: Could not open events.json")
		return
	var json_text: String = file.get_as_text()
	file.close()
	var parse_result = JSON.parse_string(json_text)
	if parse_result == null:
		failures.append("M2-RUL-003: Could not parse events.json")
		return
	var all_events: Array = parse_result.get("events", [])

	# Find rules_debate event
	var rules_debate_event: Dictionary = {}
	for ev in all_events:
		if ev.get("id", "") == "rules_debate":
			rules_debate_event = ev
			break

	if rules_debate_event.is_empty():
		failures.append("M2-RUL-003: rules_debate event not found in events.json")
		return
	print("  Found rules_debate event in events.json")

	var choices: Array = rules_debate_event.get("choices", [])
	if choices.is_empty():
		failures.append("M2-RUL-003: rules_debate has no choices")
		return

	# Choice 0 ("开放投票修改规则") should have an action field of type add_rule or edit_rule
	var choice_0: Dictionary = choices[0]
	if not choice_0.has("action"):
		failures.append("M2-RUL-003: rules_debate choice 0 has no 'action' field")
	else:
		var action: Dictionary = choice_0["action"]
		var action_type: String = action.get("type", "")
		if action_type not in ["add_rule", "edit_rule", "remove_rule"]:
			failures.append(
				"M2-RUL-003: rules_debate choice 0 action.type='" + action_type
				+ "' (expected add_rule/edit_rule/remove_rule)"
			)
		else:
			print("  PASS: rules_debate choice 0 has action.type=" + action_type)

	# Also check at least one moderation event with kick/ban action exists
	var found_ban_action: bool = false
	var found_kick_action: bool = false
	for ev in all_events:
		for ch in ev.get("choices", []):
			if ch.has("action"):
				var at: String = ch["action"].get("type", "")
				if at == "temp_ban":
					found_ban_action = true
				elif at == "kick":
					found_kick_action = true

	if not found_ban_action:
		failures.append("M2-RUL-003: No event choice with action.type='temp_ban' found in events.json")
	else:
		print("  PASS: Found at least one temp_ban action in events.json")

	if not found_kick_action:
		failures.append("M2-RUL-003: No event choice with action.type='kick' found in events.json")
	else:
		print("  PASS: Found at least one kick action in events.json")


# ─────────────────────────────────────────────────────────────────────────────
# M2-RUL-001: rules_debate "开放投票修改规则" triggers add_rule
# ─────────────────────────────────────────────────────────────────────────────

func _test_rule_modify_choice(failures: Array[String], game: Control) -> void:
	# Reset rules to known state
	ModerationManager.reset()
	await get_tree().process_frame
	var rules_before: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_before: int = rules_before.size()
	print("  Rules before: " + str(rule_count_before))

	# Build a synthetic rules_debate event with action on choice 0
	var member: Dictionary = MemberGenerator.get_members_data()[0]
	var synthetic_event: Dictionary = {
		"id": "rules_debate",
		"instance_id": "test_rules_debate_001",
		"title": "规则争议",
		"text": "群员质疑规则...",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "开放投票修改规则",
				"outcomes": [{"stat": "morale", "amount": 5}],
				"action": {"type": "add_rule", "text": "经群员投票：新规则已生效（测试用）"}
			},
			{
				"text": "强制执行，不接受讨论",
				"outcomes": [{"stat": "reputation", "amount": -5}]
			}
		]
	}

	# Inject into EventManager pending
	EventManager.pending_events.append(synthetic_event)

	# Inject into Game feed as actionable bubble
	var entry_id: String = "test_entry_rules_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "这条规定真的不合理……",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "rules_debate",
		"event_instance_id": "test_rules_debate_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Simulate player selecting choice 0 ("修改规则")
	game._on_choice_selected(entry_id, "test_rules_debate_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# Verify rule was added
	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_after: int = rules_after.size()
	print("  Rules after: " + str(rule_count_after))

	if rule_count_after <= rule_count_before:
		failures.append(
			"M2-RUL-001: Rule count did not increase after 'modify rules' choice "
			+ "(before=" + str(rule_count_before) + ", after=" + str(rule_count_after) + ")"
		)
	else:
		print("  PASS: Rule was added (count: " + str(rule_count_before) + " → " + str(rule_count_after) + ")")

	# Verify the new rule text contains the expected content
	var found_new_rule: bool = false
	for r in rules_after:
		if "新规则已生效（测试用）" in r.get("text", ""):
			found_new_rule = true
			break
	if not found_new_rule:
		failures.append("M2-RUL-001: New rule text not found in ModerationManager.get_rules()")
	else:
		print("  PASS: New rule text found in rules list")

	# Verify feed entry is resolved
	var entry_resolved: bool = false
	for fe in game.feed_items:
		if fe["id"] == entry_id:
			entry_resolved = fe.get("resolved", false)
			break
	if not entry_resolved:
		failures.append("M2-RUL-001: Feed entry was not marked resolved after choice")
	else:
		print("  PASS: Feed entry resolved")


# ─────────────────────────────────────────────────────────────────────────────
# M2-RUL-002: rules_debate "强制执行" choice does NOT mutate rules
# ─────────────────────────────────────────────────────────────────────────────

func _test_rule_enforce_choice(failures: Array[String], game: Control) -> void:
	# Reset to known rule state
	ModerationManager.reset()
	await get_tree().process_frame
	var rules_before: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_before: int = rules_before.size()
	print("  Rules before: " + str(rule_count_before))

	var member: Dictionary = MemberGenerator.get_members_data()[0]
	var synthetic_event: Dictionary = {
		"id": "rules_debate",
		"instance_id": "test_rules_debate_002",
		"title": "规则争议",
		"text": "群员质疑规则...",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "开放投票修改规则",
				"outcomes": [{"stat": "morale", "amount": 5}],
				"action": {"type": "add_rule", "text": "新规则（不应出现）"}
			},
			{
				"text": "强制执行，不接受讨论",
				"outcomes": [{"stat": "reputation", "amount": -5}]
				# No action field – should not mutate rules
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "test_entry_rules_002"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "强制执行测试",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "rules_debate",
		"event_instance_id": "test_rules_debate_002",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Select choice 1 ("强制执行") which has no action field
	game._on_choice_selected(entry_id, "test_rules_debate_002", 1)
	await get_tree().process_frame
	await get_tree().process_frame

	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var rule_count_after: int = rules_after.size()

	if rule_count_after != rule_count_before:
		failures.append(
			"M2-RUL-002: Rule count changed after 'enforce' choice "
			+ "(before=" + str(rule_count_before) + ", after=" + str(rule_count_after) + ")"
		)
	else:
		print("  PASS: Rule count unchanged after 'enforce' choice (" + str(rule_count_after) + ")")


# ─────────────────────────────────────────────────────────────────────────────
# M2-BAN-001 + M2-BAN-003: ban choice triggers temp_ban; is_banned() == true
# ─────────────────────────────────────────────────────────────────────────────

func _test_ban_choice(failures: Array[String], game: Control) -> void:
	# Reset moderation state; ensure we have fresh members
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 2:
		failures.append("M2-BAN-001: Not enough members for ban test")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Targeting member id=" + str(target_id) + " (" + target.get("username", "?") + ")")

	var synthetic_event: Dictionary = {
		"id": "spam_flood",
		"instance_id": "test_spam_ban_001",
		"title": "刷屏轰炸",
		"text": "测试封禁",
		"category": "moderation",
		"member1_id": target_id,
		"choices": [
			{
				"text": "仅禁言该成员",
				"outcomes": [{"stat": "activity", "amount": -5}],
				"action": {"type": "temp_ban", "target": "member1", "duration": 3}
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "test_entry_ban_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "刷屏中……",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "spam_flood",
		"event_instance_id": "test_spam_ban_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Select the ban choice (index 0)
	game._on_choice_selected(entry_id, "test_spam_ban_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# M2-BAN-001: member removed from active roster
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count - 1:
		failures.append(
			"M2-BAN-001: After ban choice, member count = " + str(post_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS M2-BAN-001: Member removed from active roster after ban choice")

	# M2-BAN-003: is_banned() == true
	if not ModerationManager.is_banned(target_id):
		failures.append("M2-BAN-003: is_banned(" + str(target_id) + ") returned false after ban action dispatch")
	else:
		print("  PASS M2-BAN-003: is_banned() returns true")

	# M2-BAN-003: get_ban_remaining_days() > 0
	var remaining: int = ModerationManager.get_ban_remaining_days(target_id)
	if remaining <= 0:
		failures.append(
			"M2-BAN-003: get_ban_remaining_days(" + str(target_id) + ") = " + str(remaining)
			+ " (expected > 0)"
		)
	else:
		print("  PASS M2-BAN-003: get_ban_remaining_days() = " + str(remaining))

	# Restore banned member for subsequent tests
	GameState.current_day += 4
	ModerationManager.check_ban_expirations()
	GameState.current_day = 1
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# M2-BAN-002: kick choice calls kick_member; member permanently removed
# ─────────────────────────────────────────────────────────────────────────────

func _test_kick_choice(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-BAN-002: No members for kick test")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Targeting member id=" + str(target_id) + " for kick")

	var synthetic_event: Dictionary = {
		"id": "troll_link",
		"instance_id": "test_troll_kick_001",
		"title": "可疑链接",
		"text": "测试踢出",
		"category": "moderation",
		"member1_id": target_id,
		"choices": [
			{
				"text": "踢出群聊",
				"outcomes": [{"stat": "reputation", "amount": 3}],
				"action": {"type": "kick", "target": "member1"}
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "test_entry_kick_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "发布可疑链接……",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "troll_link",
		"event_instance_id": "test_troll_kick_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Select kick choice
	game._on_choice_selected(entry_id, "test_troll_kick_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# M2-BAN-002: member removed permanently
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count - 1:
		failures.append(
			"M2-BAN-002: After kick choice, member count = " + str(post_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS M2-BAN-002: Member removed after kick choice (count=" + str(post_count) + ")")

	# Member should NOT be in active roster
	var kicked_member: Dictionary = MemberGenerator.get_member(target_id)
	if not kicked_member.is_empty():
		failures.append("M2-BAN-002: Kicked member id=" + str(target_id) + " still found in active roster")
	else:
		print("  PASS M2-BAN-002: Kicked member not in active roster")

	# Simulate day advance – kicked member must NOT return
	GameState.current_day += 10
	ModerationManager.on_day_advanced()
	GameState.current_day = 1
	await get_tree().process_frame

	var after_advance_count: int = MemberGenerator.get_member_count()
	if after_advance_count != post_count:
		failures.append(
			"M2-BAN-002: Kicked member count changed after day advance "
			+ "(expected " + str(post_count) + ", got " + str(after_advance_count) + ")"
		)
	else:
		print("  PASS M2-BAN-002: Kicked member does not return after day advance")


# ─────────────────────────────────────────────────────────────────────────────
# M2-CMP-002: stat-only choice (no action) still resolves correctly
# ─────────────────────────────────────────────────────────────────────────────

func _test_stat_only_choice(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-CMP-002: No members for stat-only test")
		return

	var pre_rules: int = ModerationManager.get_rules().size()
	var pre_roster: int = MemberGenerator.get_member_count()
	var pre_morale: int = GameState.morale

	var member: Dictionary = members[0]

	# A purely stat-outcome event with no action field (like pre-M2 events)
	var synthetic_event: Dictionary = {
		"id": "drama_fight",
		"instance_id": "test_drama_statonly_001",
		"title": "群员激烈争吵",
		"text": "纯数值变化测试",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "私聊双方调解",
				"outcomes": [{"stat": "morale", "amount": 7}]
				# No action field
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "test_entry_statonly_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "争吵中……",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "drama_fight",
		"event_instance_id": "test_drama_statonly_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Select the stat-only choice
	game._on_choice_selected(entry_id, "test_drama_statonly_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# Morale should have increased by 7
	var post_morale: int = GameState.morale
	if post_morale != pre_morale + 7:
		failures.append(
			"M2-CMP-002: Morale after stat-only choice = " + str(post_morale)
			+ " (expected " + str(pre_morale + 7) + ")"
		)
	else:
		print("  PASS M2-CMP-002: Stat outcome applied correctly (morale: "
			+ str(pre_morale) + " → " + str(post_morale) + ")")

	# Rules must NOT have changed (no action field)
	var post_rules: int = ModerationManager.get_rules().size()
	if post_rules != pre_rules:
		failures.append(
			"M2-CMP-002: Rule count changed after stat-only choice "
			+ "(before=" + str(pre_rules) + ", after=" + str(post_rules) + ")"
		)
	else:
		print("  PASS M2-CMP-002: Rules unchanged after stat-only choice")

	# Roster must NOT have changed (no ban/kick action)
	var post_roster: int = MemberGenerator.get_member_count()
	if post_roster != pre_roster:
		failures.append(
			"M2-CMP-002: Roster count changed after stat-only choice "
			+ "(before=" + str(pre_roster) + ", after=" + str(post_roster) + ")"
		)
	else:
		print("  PASS M2-CMP-002: Roster unchanged after stat-only choice")

	# Feed entry should be resolved
	var entry_resolved: bool = false
	for fe in game.feed_items:
		if fe["id"] == entry_id:
			entry_resolved = fe.get("resolved", false)
			break
	if not entry_resolved:
		failures.append("M2-CMP-002: Feed entry not marked resolved after stat-only choice")
	else:
		print("  PASS M2-CMP-002: Feed entry resolved correctly")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== ActionDispatchVerifier Results ===")
	if failures.is_empty():
		print("All checks passed!")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(failures.size())
