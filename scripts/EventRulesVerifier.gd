extends Node

## EventRulesVerifier – headless verifier for m2-event-rules feature.

# Signal tracking variable for Test 6
var _rules_changed_fired: bool = false
##
## Validates:
##   M2-RUL-001: After selecting the "modify rules" option on a rules-related event,
##               ModerationManager.get_rules() contains the new rule.
##   M2-RUL-002: After selecting the "enforce existing" option on a rules-related event,
##               the rules list is unchanged.
##   M2-RUL-003: events.json rule-related events (rules_debate, social_contract) include
##               an action field on the "modify" choice.
##
## Also verifies:
##   - social_contract event exists in events.json with correct action fields.
##   - ActionDispatch routes add_rule correctly for both rules_debate and social_contract.
##   - ModerationManager.rules_changed signal fires when a rule is added.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== EventRulesVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Load Game.tscn so signals are wired
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Test 1: events.json action field presence ─────────────────────────
	print("\n-- Test 1: events.json rule events have action field --")
	_test_rule_events_have_action_field(failures)

	# ── Test 2: rules_debate "modify rules" choice adds a rule ────────────
	print("\n-- Test 2: rules_debate 'modify rules' choice adds rule --")
	await _test_rules_debate_modify_choice(failures, game)

	# ── Test 3: rules_debate "enforce existing" choice leaves rules unchanged
	print("\n-- Test 3: rules_debate 'enforce' choice does not change rules --")
	await _test_rules_debate_enforce_choice(failures, game)

	# ── Test 4: social_contract "adopt contract" choice adds a rule ───────
	print("\n-- Test 4: social_contract 'adopt contract' choice adds rule --")
	await _test_social_contract_modify_choice(failures, game)

	# ── Test 5: social_contract "enough rules" choice leaves rules unchanged
	print("\n-- Test 5: social_contract 'enough rules' choice does not change rules --")
	await _test_social_contract_no_change_choice(failures, game)

	# ── Test 6: rules_changed signal fires on add_rule dispatch ───────────
	print("\n-- Test 6: rules_changed signal fires when rule is added --")
	_test_rules_changed_signal_fires(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: events.json action field presence for rule-related events
# ─────────────────────────────────────────────────────────────────────────────

func _test_rule_events_have_action_field(failures: Array[String]) -> void:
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

	# Verify rules_debate event
	var rules_debate: Dictionary = {}
	for ev in all_events:
		if ev.get("id", "") == "rules_debate":
			rules_debate = ev
			break

	if rules_debate.is_empty():
		failures.append("M2-RUL-003: rules_debate event not found in events.json")
	else:
		var choices: Array = rules_debate.get("choices", [])
		if choices.is_empty():
			failures.append("M2-RUL-003: rules_debate has no choices")
		else:
			var ch0: Dictionary = choices[0]
			if not ch0.has("action"):
				failures.append("M2-RUL-003: rules_debate choice 0 ('开放投票修改规则') has no 'action' field")
			else:
				var at: String = ch0["action"].get("type", "")
				if at not in ["add_rule", "edit_rule", "remove_rule"]:
					failures.append("M2-RUL-003: rules_debate choice 0 action.type='" + at + "' (expected add_rule/edit_rule/remove_rule)")
				else:
					print("  PASS: rules_debate choice 0 has action.type=" + at)
			# Verify 'enforce' choice (choice 2) has no action
			if choices.size() > 2:
				var ch2: Dictionary = choices[2]
				if ch2.has("action"):
					failures.append("M2-RUL-003: rules_debate choice 2 ('强制执行') should NOT have an action field")
				else:
					print("  PASS: rules_debate '强制执行' choice has no action field")

	# Verify social_contract event
	var social_contract: Dictionary = {}
	for ev in all_events:
		if ev.get("id", "") == "social_contract":
			social_contract = ev
			break

	if social_contract.is_empty():
		failures.append("M2-RUL-003: social_contract event not found in events.json")
	else:
		var sc_choices: Array = social_contract.get("choices", [])
		if sc_choices.is_empty():
			failures.append("M2-RUL-003: social_contract has no choices")
		else:
			# First choice should have an action
			var sc_ch0: Dictionary = sc_choices[0]
			if not sc_ch0.has("action"):
				failures.append("M2-RUL-003: social_contract choice 0 ('采纳建议') has no 'action' field")
			else:
				var sc_at: String = sc_ch0["action"].get("type", "")
				if sc_at not in ["add_rule", "edit_rule", "remove_rule"]:
					failures.append("M2-RUL-003: social_contract choice 0 action.type='" + sc_at + "' (expected add_rule/edit_rule/remove_rule)")
				else:
					print("  PASS: social_contract choice 0 has action.type=" + sc_at)
			# Last choice should have no action
			var sc_last: Dictionary = sc_choices[sc_choices.size() - 1]
			if sc_last.has("action"):
				failures.append("M2-RUL-003: social_contract last choice ('认为现有规则已足够') should NOT have an action field")
			else:
				print("  PASS: social_contract '认为现有规则已足够' choice has no action field")
		print("  PASS: social_contract event found in events.json")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: rules_debate "修改规则" choice triggers add_rule
# ─────────────────────────────────────────────────────────────────────────────

func _test_rules_debate_modify_choice(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var rules_before: int = ModerationManager.get_rules().size()
	print("  Rules before: " + str(rules_before))

	var member: Dictionary = MemberGenerator.get_members_data()[0]
	var new_rule_text: String = "经群员投票：规则已更新（EventRulesVerifier测试）"

	var synthetic_event: Dictionary = {
		"id": "rules_debate",
		"instance_id": "evr_test_rd_modify_001",
		"title": "规则争议",
		"text": "群员质疑规则合理性...",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "开放投票修改规则",
				"outcomes": [{"stat": "morale", "amount": 12}, {"stat": "activity", "amount": 10}],
				"action": {"type": "add_rule", "text": new_rule_text}
			},
			{
				"text": "强制执行，不接受讨论",
				"outcomes": [{"stat": "reputation", "amount": -8}, {"stat": "morale", "amount": -5}]
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evr_entry_rd_modify_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "这条规定真的有问题！",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "rules_debate",
		"event_instance_id": "evr_test_rd_modify_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects choice 0 ("开放投票修改规则")
	game._on_choice_selected(entry_id, "evr_test_rd_modify_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var rules_count_after: int = rules_after.size()
	print("  Rules after: " + str(rules_count_after))

	# M2-RUL-001: rules list must have grown
	if rules_count_after <= rules_before:
		failures.append(
			"M2-RUL-001 (rules_debate): Rule count did not increase after 'modify rules' choice "
			+ "(before=" + str(rules_before) + ", after=" + str(rules_count_after) + ")"
		)
	else:
		print("  PASS M2-RUL-001: Rule count increased (" + str(rules_before) + " → " + str(rules_count_after) + ")")

	# New rule text must be present
	var found_new_rule: bool = false
	for r in rules_after:
		if new_rule_text in r.get("text", ""):
			found_new_rule = true
			break
	if not found_new_rule:
		failures.append("M2-RUL-001 (rules_debate): New rule text not found in get_rules() after dispatch")
	else:
		print("  PASS M2-RUL-001: New rule text present in get_rules()")


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: rules_debate "强制执行" choice leaves rules unchanged
# ─────────────────────────────────────────────────────────────────────────────

func _test_rules_debate_enforce_choice(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var rules_before: int = ModerationManager.get_rules().size()
	print("  Rules before: " + str(rules_before))

	var member: Dictionary = MemberGenerator.get_members_data()[0]

	var synthetic_event: Dictionary = {
		"id": "rules_debate",
		"instance_id": "evr_test_rd_enforce_001",
		"title": "规则争议",
		"text": "群员质疑规则...",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "开放投票修改规则",
				"outcomes": [{"stat": "morale", "amount": 12}],
				"action": {"type": "add_rule", "text": "不应被添加的规则"}
			},
			{
				"text": "解释规则存在的必要性",
				"outcomes": [{"stat": "reputation", "amount": 8}]
			},
			{
				"text": "强制执行，不接受讨论",
				"outcomes": [{"stat": "reputation", "amount": -8}, {"stat": "morale", "amount": -5}]
				# No action – should NOT mutate rules
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evr_entry_rd_enforce_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "必须强制执行规则！",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "rules_debate",
		"event_instance_id": "evr_test_rd_enforce_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects choice 2 ("强制执行")
	game._on_choice_selected(entry_id, "evr_test_rd_enforce_001", 2)
	await get_tree().process_frame
	await get_tree().process_frame

	var rules_count_after: int = ModerationManager.get_rules().size()
	print("  Rules after: " + str(rules_count_after))

	# M2-RUL-002: rules list must be unchanged
	if rules_count_after != rules_before:
		failures.append(
			"M2-RUL-002 (rules_debate enforce): Rule count changed after 'enforce' choice "
			+ "(before=" + str(rules_before) + ", after=" + str(rules_count_after) + ")"
		)
	else:
		print("  PASS M2-RUL-002: Rule count unchanged (" + str(rules_count_after) + ")")


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: social_contract "adopt contract" choice triggers add_rule
# ─────────────────────────────────────────────────────────────────────────────

func _test_social_contract_modify_choice(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var rules_before: int = ModerationManager.get_rules().size()
	print("  Rules before: " + str(rules_before))

	var member: Dictionary = MemberGenerator.get_members_data()[0]
	var new_rule_text: String = "群内社交公约：尊重他人、理性讨论、不人身攻击（测试）"

	var synthetic_event: Dictionary = {
		"id": "social_contract",
		"instance_id": "evr_test_sc_adopt_001",
		"title": "群内公约讨论",
		"text": "提议制定一份群内社交公约...",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "采纳建议，制定公约",
				"outcomes": [{"stat": "morale", "amount": 10}, {"stat": "reputation", "amount": 12}],
				"action": {"type": "add_rule", "text": new_rule_text}
			},
			{
				"text": "认为现有规则已足够",
				"outcomes": [{"stat": "morale", "amount": -3}, {"stat": "reputation", "amount": 3}]
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evr_entry_sc_adopt_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "我们应该制定一份社交公约！",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "social_contract",
		"event_instance_id": "evr_test_sc_adopt_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects choice 0 ("采纳建议，制定公约")
	game._on_choice_selected(entry_id, "evr_test_sc_adopt_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	var rules_after: Array[Dictionary] = ModerationManager.get_rules()
	var rules_count_after: int = rules_after.size()
	print("  Rules after: " + str(rules_count_after))

	# M2-RUL-001 (social_contract): rules list must have grown
	if rules_count_after <= rules_before:
		failures.append(
			"M2-RUL-001 (social_contract): Rule count did not increase after 'adopt' choice "
			+ "(before=" + str(rules_before) + ", after=" + str(rules_count_after) + ")"
		)
	else:
		print("  PASS M2-RUL-001 (social_contract): Rule count increased (" + str(rules_before) + " → " + str(rules_count_after) + ")")

	# New rule text must be present
	var found_new_rule: bool = false
	for r in rules_after:
		if "群内社交公约" in r.get("text", ""):
			found_new_rule = true
			break
	if not found_new_rule:
		failures.append("M2-RUL-001 (social_contract): New rule text not found in get_rules() after dispatch")
	else:
		print("  PASS M2-RUL-001 (social_contract): New rule text present in get_rules()")


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: social_contract "enough rules" choice leaves rules unchanged
# ─────────────────────────────────────────────────────────────────────────────

func _test_social_contract_no_change_choice(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var rules_before: int = ModerationManager.get_rules().size()
	print("  Rules before: " + str(rules_before))

	var member: Dictionary = MemberGenerator.get_members_data()[0]

	var synthetic_event: Dictionary = {
		"id": "social_contract",
		"instance_id": "evr_test_sc_noop_001",
		"title": "群内公约讨论",
		"text": "提议制定一份群内社交公约...",
		"category": "drama",
		"member1_id": member.get("id", -1),
		"choices": [
			{
				"text": "采纳建议，制定公约",
				"outcomes": [{"stat": "morale", "amount": 10}],
				"action": {"type": "add_rule", "text": "不应被添加的规则"}
			},
			{
				"text": "认为现有规则已足够",
				"outcomes": [{"stat": "morale", "amount": -3}, {"stat": "reputation", "amount": 3}]
				# No action – rules must remain unchanged
			}
		]
	}

	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evr_entry_sc_noop_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "现有规则已经够用了！",
		"username": member.get("username", "群友"),
		"avatar_seed": member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "social_contract",
		"event_instance_id": "evr_test_sc_noop_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects choice 1 ("认为现有规则已足够") – no action
	game._on_choice_selected(entry_id, "evr_test_sc_noop_001", 1)
	await get_tree().process_frame
	await get_tree().process_frame

	var rules_count_after: int = ModerationManager.get_rules().size()
	print("  Rules after: " + str(rules_count_after))

	# M2-RUL-002 (social_contract): rules list must be unchanged
	if rules_count_after != rules_before:
		failures.append(
			"M2-RUL-002 (social_contract): Rule count changed after 'enough rules' choice "
			+ "(before=" + str(rules_before) + ", after=" + str(rules_count_after) + ")"
		)
	else:
		print("  PASS M2-RUL-002 (social_contract): Rule count unchanged (" + str(rules_count_after) + ")")


# ─────────────────────────────────────────────────────────────────────────────
# Test 6: rules_changed signal fires when add_rule is dispatched
# ─────────────────────────────────────────────────────────────────────────────

func _on_rules_changed_for_test() -> void:
	_rules_changed_fired = true

func _test_rules_changed_signal_fires(failures: Array[String]) -> void:
	ModerationManager.reset()
	_rules_changed_fired = false

	# Connect a method-based handler to rules_changed (avoids Callable lambda issues)
	ModerationManager.rules_changed.connect(_on_rules_changed_for_test)

	# Directly call add_rule (the same codepath used by _dispatch_action)
	ModerationManager.add_rule("信号测试规则")

	ModerationManager.rules_changed.disconnect(_on_rules_changed_for_test)

	if not _rules_changed_fired:
		failures.append("Signal: rules_changed did not fire after ModerationManager.add_rule()")
	else:
		print("  PASS: rules_changed signal fired after add_rule()")

	# Verify the rule was actually added
	var rules: Array[Dictionary] = ModerationManager.get_rules()
	var found: bool = false
	for r in rules:
		if "信号测试规则" in r.get("text", ""):
			found = true
			break
	if not found:
		failures.append("Signal: Rule text not present in get_rules() after add_rule()")
	else:
		print("  PASS: Rule text present after add_rule()")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== EventRulesVerifier Results ===")
	if failures.is_empty():
		print("ALL TESTS PASSED")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(1)
