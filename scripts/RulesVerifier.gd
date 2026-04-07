extends Node

## RulesVerifier – deterministic runtime check for VAL-MOD-007.
##
## Verifies:
##   1. ModerationManager initializes with default rules on a fresh session.
##   2. add_rule() appends a new rule with a stable unique rule_id.
##   3. edit_rule() updates the text and emits rules_changed.
##   4. remove_rule() removes the rule and prevents stale text from lingering.
##   5. get_rules() reflects the canonical state after each mutation.
##   6. Removed rules do not reappear after get_rules() is called again (no stale cache).
##   7. rules_changed signal fires for add, edit, and remove operations.
##   8. Persistence: get_save_data() / load_save_data() round-trips mutable rules.
##   9. Legacy saves without group_rules get safe defaults on load.
##  10. reset() restores default rules.

# Use an instance variable Array so lambda captures can mutate it.
var _rules_changed_fires: Array[int] = [0]

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Rules Verifier (VAL-MOD-007) ===")
	var failures: Array[String] = []

	# Fresh session
	GameState.initialize_new_game()
	ModerationManager.reset()

	# Connect signal counter BEFORE operations
	ModerationManager.rules_changed.connect(func(): _rules_changed_fires[0] += 1)

	# ── 1. Default rules on fresh session ─────────────────────────────────────
	print("\n-- 1. Default rules on fresh session --")
	var initial_rules: Array[Dictionary] = ModerationManager.get_rules()
	var expected_defaults: Array = ModerationManager.DEFAULT_RULES
	if initial_rules.size() != expected_defaults.size():
		failures.append(
			"RULES-1: Expected " + str(expected_defaults.size())
			+ " default rules, got " + str(initial_rules.size())
		)
	else:
		print("  PASS: Got " + str(initial_rules.size()) + " default rules")
		for i in range(initial_rules.size()):
			if initial_rules[i]["text"] != expected_defaults[i]:
				failures.append(
					"RULES-1-TEXT-" + str(i) + ": Expected '"
					+ expected_defaults[i] + "', got '" + initial_rules[i]["text"] + "'"
				)
			else:
				print("  PASS: Rule[" + str(i) + "] = '" + initial_rules[i]["text"] + "'")

	# ── 2. add_rule() appends a new unique rule ────────────────────────────────
	print("\n-- 2. add_rule() appends new unique rule --")
	var before_count: int = ModerationManager.group_rules.size()
	var fires_before_add: int = _rules_changed_fires[0]

	var new_rule: Dictionary = ModerationManager.add_rule("禁止政治话题")
	var after_add: Array[Dictionary] = ModerationManager.get_rules()

	if _rules_changed_fires[0] <= fires_before_add:
		failures.append("RULES-2-SIGNAL: rules_changed not emitted on add_rule")
	else:
		print("  PASS: rules_changed fired on add")

	if after_add.size() != before_count + 1:
		failures.append(
			"RULES-2: Expected " + str(before_count + 1)
			+ " rules after add, got " + str(after_add.size())
		)
	else:
		print("  PASS: Rule count increased from " + str(before_count) + " to " + str(after_add.size()))

	if new_rule.get("text", "") != "禁止政治话题":
		failures.append("RULES-2-TEXT: add_rule returned wrong text: '" + str(new_rule.get("text")) + "'")
	else:
		print("  PASS: New rule text correct")

	var new_rule_id: String = new_rule.get("rule_id", "")
	if new_rule_id == "":
		failures.append("RULES-2-ID: add_rule returned empty rule_id")
	else:
		print("  PASS: New rule has stable id: " + new_rule_id)

	# Verify the new rule appears in get_rules()
	var found_new: bool = false
	for r in after_add:
		if r["rule_id"] == new_rule_id:
			found_new = true
			break
	if not found_new:
		failures.append("RULES-2-GET: New rule not visible in get_rules() after add")
	else:
		print("  PASS: New rule visible in get_rules()")

	# ── 3. edit_rule() updates text ────────────────────────────────────────────
	print("\n-- 3. edit_rule() updates text --")
	var fires_before_edit: int = _rules_changed_fires[0]
	var edited: bool = ModerationManager.edit_rule(new_rule_id, "禁止政治敏感话题")
	if not edited:
		failures.append("RULES-3: edit_rule() returned false for valid rule_id")
	else:
		print("  PASS: edit_rule() returned true")

	if _rules_changed_fires[0] <= fires_before_edit:
		failures.append("RULES-3-SIGNAL: rules_changed not emitted on edit")
	else:
		print("  PASS: rules_changed fired on edit")

	var after_edit: Array[Dictionary] = ModerationManager.get_rules()
	var edited_found: bool = false
	var old_text_found: bool = false
	for r in after_edit:
		if r["rule_id"] == new_rule_id:
			if r["text"] == "禁止政治敏感话题":
				edited_found = true
			elif r["text"] == "禁止政治话题":
				old_text_found = true
	if not edited_found:
		failures.append("RULES-3-TEXT: Edited rule text not updated in get_rules()")
	else:
		print("  PASS: Edited rule text updated correctly")

	if old_text_found:
		failures.append("RULES-3-STALE: Old text still present after edit")
	else:
		print("  PASS: Old text not present after edit")

	# ── 3b. rule_id identity preserved across edit (no remove-then-add) ────────
	# This specifically verifies that edit_rule() mutates in-place rather than
	# removing the rule and adding a new one (which would assign a new rule_id).
	print("\n-- 3b. rule_id identity preserved after edit (in-place mutation) --")
	var same_id_after_edit: bool = false
	for r in after_edit:
		if r["rule_id"] == new_rule_id and r["text"] == "禁止政治敏感话题":
			same_id_after_edit = true
			break
	if not same_id_after_edit:
		failures.append(
			"RULES-3b: rule_id '" + new_rule_id + "' not found with updated text "
			+ "after edit – edit_rule() may be doing remove-then-add instead of in-place mutation"
		)
	else:
		print("  PASS: rule_id '" + new_rule_id + "' still present with updated text after edit_rule()")

	# Verify the total rule count did NOT change after an edit (in-place mutation)
	var count_before_edit: int = before_count + 1  # added one rule above
	if after_edit.size() != count_before_edit:
		failures.append(
			"RULES-3b-COUNT: Rule count changed from " + str(count_before_edit)
			+ " to " + str(after_edit.size()) + " after edit_rule() – should stay the same"
		)
	else:
		print("  PASS: Rule count unchanged after edit (" + str(after_edit.size()) + " rules)")

	# ── 4. remove_rule() removes the rule ──────────────────────────────────────
	print("\n-- 4. remove_rule() removes rule --")
	var fires_before_remove: int = _rules_changed_fires[0]
	var before_remove_count: int = ModerationManager.group_rules.size()
	var removed: bool = ModerationManager.remove_rule(new_rule_id)
	if not removed:
		failures.append("RULES-4: remove_rule() returned false for valid rule_id")
	else:
		print("  PASS: remove_rule() returned true")

	if _rules_changed_fires[0] <= fires_before_remove:
		failures.append("RULES-4-SIGNAL: rules_changed not emitted on remove")
	else:
		print("  PASS: rules_changed fired on remove")

	var after_remove: Array[Dictionary] = ModerationManager.get_rules()
	if after_remove.size() != before_remove_count - 1:
		failures.append(
			"RULES-4-COUNT: Expected " + str(before_remove_count - 1)
			+ " rules after remove, got " + str(after_remove.size())
		)
	else:
		print("  PASS: Rule count decreased correctly to " + str(after_remove.size()))

	var removed_still_present: bool = false
	for r in after_remove:
		if r["rule_id"] == new_rule_id:
			removed_still_present = true
			break
	if removed_still_present:
		failures.append("RULES-4-STALE: Removed rule still appears in get_rules()")
	else:
		print("  PASS: Removed rule not present in get_rules()")

	# ── 5. Removed rule doesn't linger on subsequent get_rules() calls ─────────
	print("\n-- 5. Removed rule doesn't linger on re-call --")
	var recheck: Array[Dictionary] = ModerationManager.get_rules()
	var lingering: bool = false
	for r in recheck:
		if r.get("rule_id", "") == new_rule_id:
			lingering = true
			break
	if lingering:
		failures.append("RULES-5: Removed rule reappeared on second get_rules() call")
	else:
		print("  PASS: Removed rule absent from repeated get_rules() call")

	# ── 6. rules_changed signal count – aggregate check ────────────────────────
	print("\n-- 6. rules_changed signal total fires --")
	# add(1) + edit(1) + remove(1) = 3 minimum signals in this test run
	if _rules_changed_fires[0] < 3:
		failures.append(
			"RULES-6: Expected at least 3 rules_changed signals, got " + str(_rules_changed_fires[0])
		)
	else:
		print("  PASS: rules_changed fired " + str(_rules_changed_fires[0]) + " times (≥3)")

	# ── 7. Invalid rule_id operations are no-ops ────────────────────────────────
	print("\n-- 7. Invalid rule_id operations are no-ops --")
	var before_invalid: int = ModerationManager.group_rules.size()
	var bad_edit: bool = ModerationManager.edit_rule("nonexistent_id", "test")
	var bad_remove: bool = ModerationManager.remove_rule("nonexistent_id")
	var after_invalid: int = ModerationManager.group_rules.size()
	if bad_edit:
		failures.append("RULES-7: edit_rule() returned true for nonexistent rule_id")
	else:
		print("  PASS: edit_rule() with bad id returns false")
	if bad_remove:
		failures.append("RULES-7: remove_rule() returned true for nonexistent rule_id")
	else:
		print("  PASS: remove_rule() with bad id returns false")
	if after_invalid != before_invalid:
		failures.append("RULES-7-COUNT: Rule count changed during no-op operations")
	else:
		print("  PASS: Rule count unchanged after no-op operations")

	# ── 8. Persistence: save_data round-trip ────────────────────────────────────
	print("\n-- 8. Persistence round-trip --")
	# Set a known rule set
	ModerationManager.reset()
	ModerationManager.add_rule("测试规则A")
	ModerationManager.add_rule("测试规则B")
	ModerationManager.add_rule("测试规则C")
	var before_save: Array[Dictionary] = ModerationManager.get_rules()
	var save_data: Dictionary = ModerationManager.get_save_data()

	# Verify group_rules key exists
	if not save_data.has("group_rules"):
		failures.append("RULES-8: get_save_data() missing 'group_rules' key")
	else:
		print("  PASS: get_save_data() contains 'group_rules'")
		var saved_rules: Array = save_data["group_rules"]
		if saved_rules.size() != before_save.size():
			failures.append(
				"RULES-8-COUNT: Saved " + str(saved_rules.size())
				+ " rules but expected " + str(before_save.size())
			)
		else:
			print("  PASS: Correct number of rules saved: " + str(saved_rules.size()))

	# Load into a fresh state
	ModerationManager.reset()
	ModerationManager.load_save_data(save_data)
	var after_load: Array[Dictionary] = ModerationManager.get_rules()

	# before_save has 3 default + 3 custom = 6 rules (reset adds defaults)
	# load_save_data should restore exactly what was saved
	if after_load.size() != before_save.size():
		failures.append(
			"RULES-8-LOAD: Expected " + str(before_save.size())
			+ " rules after load, got " + str(after_load.size())
		)
	else:
		print("  PASS: Correct rule count after load: " + str(after_load.size()))

	for i in range(min(before_save.size(), after_load.size())):
		if before_save[i]["text"] != after_load[i]["text"]:
			failures.append(
				"RULES-8-TEXT-" + str(i) + ": Expected '"
				+ before_save[i]["text"] + "', got '" + after_load[i]["text"] + "'"
			)
		elif before_save[i]["rule_id"] != after_load[i]["rule_id"]:
			failures.append(
				"RULES-8-ID-" + str(i) + ": rule_id mismatch after load"
			)
		else:
			print("  PASS: Rule[" + str(i) + "] preserved across save/load")

	# ── 9. Legacy save (no group_rules key) falls back to defaults ─────────────
	print("\n-- 9. Legacy save falls back to defaults --")
	var legacy_data: Dictionary = {
		"active_bans": [],
		"kick_log": [],
		"registration_open": false,
		"registration_expire_day": 0,
		"join_requests": [],
		"request_id_counter": 0,
		"admitted_request_ids": []
		# No "group_rules" key – simulates a legacy save
	}
	ModerationManager.load_save_data(legacy_data)
	var legacy_loaded: Array[Dictionary] = ModerationManager.get_rules()
	if legacy_loaded.size() != ModerationManager.DEFAULT_RULES.size():
		failures.append(
			"RULES-9: Legacy load should have " + str(ModerationManager.DEFAULT_RULES.size())
			+ " default rules, got " + str(legacy_loaded.size())
		)
	else:
		print("  PASS: Legacy save loads default rules (" + str(legacy_loaded.size()) + " rules)")
	for i in range(min(legacy_loaded.size(), ModerationManager.DEFAULT_RULES.size())):
		if legacy_loaded[i]["text"] != ModerationManager.DEFAULT_RULES[i]:
			failures.append(
				"RULES-9-TEXT-" + str(i) + ": Default rule text mismatch"
			)
		else:
			print("  PASS: Legacy default rule[" + str(i) + "] = '" + legacy_loaded[i]["text"] + "'")

	# ── 10. reset() restores default rules ─────────────────────────────────────
	print("\n-- 10. reset() restores default rules --")
	ModerationManager.add_rule("临时规则X")
	ModerationManager.add_rule("临时规则Y")
	ModerationManager.reset()
	var after_reset: Array[Dictionary] = ModerationManager.get_rules()
	if after_reset.size() != ModerationManager.DEFAULT_RULES.size():
		failures.append(
			"RULES-10: After reset expected " + str(ModerationManager.DEFAULT_RULES.size())
			+ " default rules, got " + str(after_reset.size())
		)
	else:
		print("  PASS: reset() produced " + str(after_reset.size()) + " default rules")

	var custom_lingering: bool = false
	for r in after_reset:
		if r["text"] in ["临时规则X", "临时规则Y"]:
			custom_lingering = true
			break
	if custom_lingering:
		failures.append("RULES-10-STALE: Custom rules still present after reset()")
	else:
		print("  PASS: Custom rules cleared after reset()")

	# ── Summary ────────────────────────────────────────────────────────────────
	print("\n=== Rules Verification Summary ===")
	if failures.is_empty():
		print("ALL CHECKS PASSED")
	else:
		print("FAILURES (" + str(failures.size()) + "):")
		for f in failures:
			print("  FAIL: " + f)

	get_tree().quit(0 if failures.is_empty() else 1)

