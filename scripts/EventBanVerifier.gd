extends Node

## EventBanVerifier – headless verifier for m2-event-ban-kick feature.
##
## Validates:
##   M2-BAN-001: Resolving a moderation event with "封禁该成员" choice calls
##               ModerationManager.apply_temp_ban() on the member referenced by
##               member1_id in the event; the member is removed from the active roster.
##   M2-BAN-002: Resolving a moderation event with "踢出群聊" choice calls
##               ModerationManager.kick_member() on the referenced member;
##               the member is permanently removed.
##   M2-BAN-003: After an event-triggered ban, is_banned(member_id)==true and
##               get_ban_remaining_days()>0.
##
## Also verifies:
##   - troll_link event has temp_ban action on "封禁" choice.
##   - spam_flood event has temp_ban action and kick action on respective choices.
##   - drama_fight event has kick action on "踢出" choice.
##   - After ban, member is not in active roster but is present in ban list.
##   - After kick, member is not in active roster and does not return on day advance.
##
## Strategy: instantiate Game.tscn (real production path), inject synthetic
## pending events matching actual events.json structures, simulate player choice
## via game._on_choice_selected(), verify ModerationManager state.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== EventBanVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Load Game.tscn so all signals are wired (real production path)
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Test 1: events.json moderation events have ban/kick action fields ──
	print("\n-- Test 1: events.json moderation events have ban/kick action fields --")
	_test_events_json_has_ban_kick_actions(failures)

	# ── Test 2: temp_ban action on troll_link event (duration=3) ──────────
	print("\n-- Test 2: troll_link 'temp_ban' choice removes member and sets ban --")
	await _test_temp_ban_from_troll_link(failures, game)

	# ── Test 3: kick action on spam_flood event ───────────────────────────
	print("\n-- Test 3: spam_flood 'kick' choice permanently removes member ────")
	await _test_kick_from_spam_flood(failures, game)

	# ── Test 4: temp_ban action on spam_flood event (duration=1) ──────────
	print("\n-- Test 4: spam_flood 'temp_ban' choice (duration=1) sets ban ─────")
	await _test_temp_ban_from_spam_flood(failures, game)

	# ── Test 5: kick action on drama_fight event (member1 target) ─────────
	print("\n-- Test 5: drama_fight 'kick' choice permanently removes member1 ──")
	await _test_kick_from_drama_fight(failures, game)

	# ── Test 6: kicked member does NOT return after day advance ───────────
	print("\n-- Test 6: kicked member does not return after day advance ─────────")
	await _test_kicked_member_no_return(failures, game)

	# ── Test 7: ban expiry restores member after ban period elapses ───────
	print("\n-- Test 7: banned member is restored after ban expiry ──────────────")
	_test_ban_expiry_restores_member(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: events.json moderation events have ban/kick action fields
# ─────────────────────────────────────────────────────────────────────────────

func _test_events_json_has_ban_kick_actions(failures: Array[String]) -> void:
	var file: FileAccess = FileAccess.open("res://data/events/events.json", FileAccess.READ)
	if file == null:
		failures.append("M2-BAN: Could not open events.json")
		return
	var json_text: String = file.get_as_text()
	file.close()

	var parse_result = JSON.parse_string(json_text)
	if parse_result == null:
		failures.append("M2-BAN: Could not parse events.json")
		return

	var all_events: Array = parse_result.get("events", [])

	# Check troll_link
	var troll_link: Dictionary = {}
	for ev in all_events:
		if ev.get("id", "") == "troll_link":
			troll_link = ev
			break

	if troll_link.is_empty():
		failures.append("M2-BAN: troll_link event not found in events.json")
	else:
		var found_ban: bool = false
		for ch in troll_link.get("choices", []):
			if ch.has("action") and ch["action"].get("type", "") == "temp_ban":
				if ch["action"].get("target", "") == "member1" and ch["action"].get("duration", 0) > 0:
					found_ban = true
					print("  PASS: troll_link has temp_ban action with target=member1, duration=" + str(ch["action"]["duration"]))
		if not found_ban:
			failures.append("M2-BAN: troll_link has no choice with action.type='temp_ban', target='member1', duration>0")

	# Check spam_flood – should have both temp_ban and kick
	var spam_flood: Dictionary = {}
	for ev in all_events:
		if ev.get("id", "") == "spam_flood":
			spam_flood = ev
			break

	if spam_flood.is_empty():
		failures.append("M2-BAN: spam_flood event not found in events.json")
	else:
		var found_ban: bool = false
		var found_kick: bool = false
		for ch in spam_flood.get("choices", []):
			if ch.has("action"):
				var at: String = ch["action"].get("type", "")
				if at == "temp_ban" and ch["action"].get("target", "") == "member1":
					found_ban = true
					print("  PASS: spam_flood has temp_ban action with target=member1")
				elif at == "kick" and ch["action"].get("target", "") == "member1":
					found_kick = true
					print("  PASS: spam_flood has kick action with target=member1")
		if not found_ban:
			failures.append("M2-BAN: spam_flood has no choice with action.type='temp_ban' and target='member1'")
		if not found_kick:
			failures.append("M2-BAN: spam_flood has no choice with action.type='kick' and target='member1'")

	# Check drama_fight – should have kick
	var drama_fight: Dictionary = {}
	for ev in all_events:
		if ev.get("id", "") == "drama_fight":
			drama_fight = ev
			break

	if drama_fight.is_empty():
		failures.append("M2-BAN: drama_fight event not found in events.json")
	else:
		var found_kick: bool = false
		for ch in drama_fight.get("choices", []):
			if ch.has("action") and ch["action"].get("type", "") == "kick":
				if ch["action"].get("target", "") == "member1":
					found_kick = true
					print("  PASS: drama_fight has kick action with target=member1")
		if not found_kick:
			failures.append("M2-BAN: drama_fight has no choice with action.type='kick' and target='member1'")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: troll_link temp_ban choice (duration=3) → is_banned, removed from roster
# Validates M2-BAN-001, M2-BAN-003
# ─────────────────────────────────────────────────────────────────────────────

func _test_temp_ban_from_troll_link(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-BAN-001 (troll_link): No members available for test")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Target: id=" + str(target_id) + ", username=" + target.get("username", "?"))

	# Synthetic troll_link event with temp_ban action on choice 0
	var synthetic_event: Dictionary = {
		"id": "troll_link",
		"instance_id": "evb_test_troll_ban_001",
		"title": "可疑链接",
		"text": target.get("username", "群友") + " 在群里发布了一条疑似钓鱼链接。",
		"category": "moderation",
		"member1_id": target_id,
		"choices": [
			{
				"text": "立即删除并封禁",
				"outcomes": [{"stat": "reputation", "amount": 12}, {"stat": "morale", "amount": -5}],
				"action": {"type": "temp_ban", "target": "member1", "duration": 3}
			},
			{
				"text": "删除并警告",
				"outcomes": [{"stat": "reputation", "amount": 6}, {"stat": "morale", "amount": 3}]
			}
		]
	}
	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evb_entry_troll_ban_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "可疑链接：点击有风险……",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "troll_link",
		"event_instance_id": "evb_test_troll_ban_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects "立即删除并封禁" (choice 0) – temp_ban action
	game._on_choice_selected(entry_id, "evb_test_troll_ban_001", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# M2-BAN-001: member removed from active roster
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count - 1:
		failures.append(
			"M2-BAN-001 (troll_link): After ban choice, roster count=" + str(post_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS M2-BAN-001: Member removed from active roster (count: "
			+ str(pre_count) + " → " + str(post_count) + ")")

	# M2-BAN-001: get_member() should not find the banned member
	var found_member: Dictionary = MemberGenerator.get_member(target_id)
	if not found_member.is_empty():
		failures.append(
			"M2-BAN-001 (troll_link): Banned member id=" + str(target_id)
			+ " is still in active roster after ban action"
		)
	else:
		print("  PASS M2-BAN-001: get_member(" + str(target_id) + ") returns empty (not in active roster)")

	# M2-BAN-003: is_banned(member_id) == true
	if not ModerationManager.is_banned(target_id):
		failures.append("M2-BAN-003 (troll_link): is_banned(" + str(target_id) + ") returned false after ban")
	else:
		print("  PASS M2-BAN-003: is_banned(" + str(target_id) + ") == true")

	# M2-BAN-003: get_ban_remaining_days() > 0
	var remaining: int = ModerationManager.get_ban_remaining_days(target_id)
	if remaining <= 0:
		failures.append(
			"M2-BAN-003 (troll_link): get_ban_remaining_days(" + str(target_id) + ") = "
			+ str(remaining) + " (expected > 0)"
		)
	else:
		print("  PASS M2-BAN-003: get_ban_remaining_days(" + str(target_id) + ") = " + str(remaining) + " (duration=3)")

	# Expected duration matches action.duration=3
	if remaining != 3:
		failures.append(
			"M2-BAN-003 (troll_link): get_ban_remaining_days=" + str(remaining)
			+ " (expected exactly 3 for duration=3 ban)"
		)
	else:
		print("  PASS M2-BAN-003: Ban duration is exactly 3 days as specified in action")

	# Restore for subsequent tests
	GameState.current_day += 5
	ModerationManager.check_ban_expirations()
	GameState.current_day = 1
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: spam_flood kick choice → permanent removal
# Validates M2-BAN-002
# ─────────────────────────────────────────────────────────────────────────────

func _test_kick_from_spam_flood(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-BAN-002 (spam_flood): No members available for test")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Target: id=" + str(target_id) + ", username=" + target.get("username", "?"))

	# Synthetic spam_flood event with kick action on choice 2
	var synthetic_event: Dictionary = {
		"id": "spam_flood",
		"instance_id": "evb_test_spam_kick_001",
		"title": "刷屏轰炸",
		"text": target.get("username", "群友") + " 疯狂发送无意义消息。",
		"category": "moderation",
		"member1_id": target_id,
		"choices": [
			{
				"text": "开启全员禁言",
				"outcomes": [{"stat": "activity", "amount": -15}],
				"action": {"type": "global_mute", "duration": 1}
			},
			{
				"text": "仅禁言该成员",
				"outcomes": [{"stat": "activity", "amount": -5}],
				"action": {"type": "temp_ban", "target": "member1", "duration": 1}
			},
			{
				"text": "踢出群聊",
				"outcomes": [{"stat": "reputation", "amount": 3}],
				"action": {"type": "kick", "target": "member1"}
			}
		]
	}
	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evb_entry_spam_kick_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "刷屏刷屏刷屏……",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "spam_flood",
		"event_instance_id": "evb_test_spam_kick_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects "踢出群聊" (choice 2) – kick action
	game._on_choice_selected(entry_id, "evb_test_spam_kick_001", 2)
	await get_tree().process_frame
	await get_tree().process_frame

	# M2-BAN-002: member permanently removed from active roster
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count - 1:
		failures.append(
			"M2-BAN-002 (spam_flood kick): After kick choice, roster count=" + str(post_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS M2-BAN-002: Member removed from active roster after kick (count: "
			+ str(pre_count) + " → " + str(post_count) + ")")

	# M2-BAN-002: member not found in roster
	var found_member: Dictionary = MemberGenerator.get_member(target_id)
	if not found_member.is_empty():
		failures.append(
			"M2-BAN-002 (spam_flood kick): Kicked member id=" + str(target_id)
			+ " still found in active roster after kick"
		)
	else:
		print("  PASS M2-BAN-002: get_member(" + str(target_id) + ") returns empty (not in active roster)")

	# M2-BAN-002: kicked member is NOT banned (different from ban) – no ban entry
	if ModerationManager.is_banned(target_id):
		failures.append(
			"M2-BAN-002 (spam_flood kick): Kicked member id=" + str(target_id)
			+ " erroneously shows as banned (kick != temp_ban)"
		)
	else:
		print("  PASS M2-BAN-002: Kicked member is not in ban list (kick != temp_ban)")


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: spam_flood temp_ban choice (duration=1) → is_banned, removed from roster
# Validates M2-BAN-001, M2-BAN-003
# ─────────────────────────────────────────────────────────────────────────────

func _test_temp_ban_from_spam_flood(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-BAN-001 (spam_flood ban): No members available")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Target: id=" + str(target_id) + ", username=" + target.get("username", "?"))

	# Synthetic spam_flood event with temp_ban on choice 1
	var synthetic_event: Dictionary = {
		"id": "spam_flood",
		"instance_id": "evb_test_spam_ban_001",
		"title": "刷屏轰炸",
		"text": target.get("username", "群友") + " 疯狂刷屏。",
		"category": "moderation",
		"member1_id": target_id,
		"choices": [
			{
				"text": "开启全员禁言",
				"outcomes": [{"stat": "activity", "amount": -15}],
				"action": {"type": "global_mute", "duration": 1}
			},
			{
				"text": "仅禁言该成员",
				"outcomes": [{"stat": "activity", "amount": -5}, {"stat": "reputation", "amount": 5}],
				"action": {"type": "temp_ban", "target": "member1", "duration": 1}
			},
			{
				"text": "踢出群聊",
				"outcomes": [{"stat": "reputation", "amount": 3}],
				"action": {"type": "kick", "target": "member1"}
			}
		]
	}
	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evb_entry_spam_ban_001"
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
		"event_instance_id": "evb_test_spam_ban_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects "仅禁言该成员" (choice 1) – temp_ban action duration=1
	game._on_choice_selected(entry_id, "evb_test_spam_ban_001", 1)
	await get_tree().process_frame
	await get_tree().process_frame

	# M2-BAN-001: member removed from active roster
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count - 1:
		failures.append(
			"M2-BAN-001 (spam_flood ban): After ban choice, roster count=" + str(post_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS M2-BAN-001: Member removed from active roster (count: "
			+ str(pre_count) + " → " + str(post_count) + ")")

	# M2-BAN-003: is_banned() == true
	if not ModerationManager.is_banned(target_id):
		failures.append("M2-BAN-003 (spam_flood ban): is_banned(" + str(target_id) + ") returned false")
	else:
		print("  PASS M2-BAN-003: is_banned(" + str(target_id) + ") == true")

	# M2-BAN-003: get_ban_remaining_days() > 0
	var remaining: int = ModerationManager.get_ban_remaining_days(target_id)
	if remaining <= 0:
		failures.append(
			"M2-BAN-003 (spam_flood ban): get_ban_remaining_days=" + str(remaining)
			+ " (expected > 0)"
		)
	else:
		print("  PASS M2-BAN-003: get_ban_remaining_days=" + str(remaining) + " (duration=1)")

	# Restore for subsequent tests
	GameState.current_day += 3
	ModerationManager.check_ban_expirations()
	GameState.current_day = 1
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: drama_fight kick choice → permanent removal of member1
# Validates M2-BAN-002
# ─────────────────────────────────────────────────────────────────────────────

func _test_kick_from_drama_fight(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 2:
		failures.append("M2-BAN-002 (drama_fight): Not enough members (need ≥ 2)")
		return

	var target: Dictionary = members[0]
	var other: Dictionary = members[1]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Target (member1): id=" + str(target_id) + ", username=" + target.get("username", "?"))

	# Synthetic drama_fight event with kick action on choice 3
	var synthetic_event: Dictionary = {
		"id": "drama_fight",
		"instance_id": "evb_test_drama_kick_001",
		"title": "群员激烈争吵",
		"text": target.get("username", "群友") + " 和 " + other.get("username", "群友") + " 大打出手。",
		"category": "drama",
		"member1_id": target_id,
		"member2_id": other.get("id", -1),
		"choices": [
			{
				"text": "私聊双方调解",
				"outcomes": [{"stat": "morale", "amount": 10}]
			},
			{
				"text": "全员禁言冷静十分钟",
				"outcomes": [{"stat": "activity", "amount": -10}],
				"action": {"type": "global_mute", "duration": 1}
			},
			{
				"text": "让他们吵完",
				"outcomes": [{"stat": "activity", "amount": 15}]
			},
			{
				"text": "把两人都踢出群",
				"outcomes": [{"stat": "reputation", "amount": -10}],
				"action": {"type": "kick", "target": "member1"}
			}
		]
	}
	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "evb_entry_drama_kick_001"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "激烈争吵中……",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "drama_fight",
		"event_instance_id": "evb_test_drama_kick_001",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player selects "把两人都踢出群" (choice 3) – kick action targets member1
	game._on_choice_selected(entry_id, "evb_test_drama_kick_001", 3)
	await get_tree().process_frame
	await get_tree().process_frame

	# M2-BAN-002: member1 permanently removed
	var post_count: int = MemberGenerator.get_member_count()
	if post_count != pre_count - 1:
		failures.append(
			"M2-BAN-002 (drama_fight kick): After kick choice, roster count=" + str(post_count)
			+ " (expected " + str(pre_count - 1) + ")"
		)
	else:
		print("  PASS M2-BAN-002: member1 removed from active roster (count: "
			+ str(pre_count) + " → " + str(post_count) + ")")

	# M2-BAN-002: kicked member not in active roster
	var found_member: Dictionary = MemberGenerator.get_member(target_id)
	if not found_member.is_empty():
		failures.append(
			"M2-BAN-002 (drama_fight kick): Kicked member1 id=" + str(target_id)
			+ " still in active roster"
		)
	else:
		print("  PASS M2-BAN-002: Kicked member1 not in active roster")


# ─────────────────────────────────────────────────────────────────────────────
# Test 6: kicked member does NOT return after multiple day advances
# Validates M2-BAN-002 (permanent removal)
# ─────────────────────────────────────────────────────────────────────────────

func _test_kicked_member_no_return(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-BAN-002 (permanent): No members available")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Kick target for permanence test: id=" + str(target_id))

	# Direct API call to kick (no event needed for this permanence check)
	var kick_ok: bool = ModerationManager.kick_member(target_id)
	if not kick_ok:
		failures.append("M2-BAN-002 (permanent): kick_member() returned false for id=" + str(target_id))
		return

	var post_kick_count: int = MemberGenerator.get_member_count()
	print("  After kick: count=" + str(post_kick_count))

	# Simulate 30 day advances – member must never return
	for i in range(30):
		GameState.current_day += 1
		ModerationManager.on_day_advanced()

	await get_tree().process_frame

	var after_days_count: int = MemberGenerator.get_member_count()
	if after_days_count != post_kick_count:
		failures.append(
			"M2-BAN-002 (permanent): Roster count changed after 30 day advances from "
			+ str(post_kick_count) + " to " + str(after_days_count)
			+ " – kicked member may have returned"
		)
	else:
		print("  PASS M2-BAN-002: Roster unchanged after 30 day advances (" + str(after_days_count) + ")")

	# Kicked member still must not be findable
	var found: Dictionary = MemberGenerator.get_member(target_id)
	if not found.is_empty():
		failures.append(
			"M2-BAN-002 (permanent): Kicked member id=" + str(target_id)
			+ " re-appeared in active roster after day advances"
		)
	else:
		print("  PASS M2-BAN-002: Kicked member id=" + str(target_id) + " still not in active roster after 30 days")

	# Reset day counter
	GameState.current_day = 1
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 7: banned member is restored after ban expiry (timed ban != permanent kick)
# Validates complementary to M2-BAN-003 (timed ban semantics)
# ─────────────────────────────────────────────────────────────────────────────

func _test_ban_expiry_restores_member(failures: Array[String]) -> void:
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-BAN-003 (expiry): No members available")
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)
	var pre_count: int = MemberGenerator.get_member_count()
	print("  Ban-expiry target: id=" + str(target_id))

	# Apply temp ban (duration=3)
	var ban_ok: bool = ModerationManager.apply_temp_ban(target_id, 3)
	if not ban_ok:
		failures.append("M2-BAN-003 (expiry): apply_temp_ban() returned false for id=" + str(target_id))
		return

	# Verify banned immediately
	if not ModerationManager.is_banned(target_id):
		failures.append("M2-BAN-003 (expiry): is_banned() false immediately after apply_temp_ban()")
		return

	var remaining_before: int = ModerationManager.get_ban_remaining_days(target_id)
	print("  Ban remaining before expiry: " + str(remaining_before) + " days")

	# Advance past expiry (duration+1 days)
	GameState.current_day += 4
	ModerationManager.check_ban_expirations()

	# After expiry: is_banned() must return false
	if ModerationManager.is_banned(target_id):
		failures.append(
			"M2-BAN-003 (expiry): is_banned(" + str(target_id) + ") still true after ban expired"
		)
	else:
		print("  PASS M2-BAN-003: is_banned() returns false after ban expiry")

	# get_ban_remaining_days() must return -1 (not banned)
	var remaining_after: int = ModerationManager.get_ban_remaining_days(target_id)
	if remaining_after != -1:
		failures.append(
			"M2-BAN-003 (expiry): get_ban_remaining_days=" + str(remaining_after)
			+ " after ban expired (expected -1)"
		)
	else:
		print("  PASS M2-BAN-003: get_ban_remaining_days() == -1 after ban expired")

	# Member should be back in active roster after expiry
	var post_expiry_count: int = MemberGenerator.get_member_count()
	if post_expiry_count != pre_count:
		failures.append(
			"M2-BAN-003 (expiry): Member count after expiry=" + str(post_expiry_count)
			+ " (expected " + str(pre_count) + " – member should be restored)"
		)
	else:
		print("  PASS M2-BAN-003: Member restored to active roster after ban expiry (count=" + str(post_expiry_count) + ")")

	# Reset day counter
	GameState.current_day = 1


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== EventBanVerifier Results ===")
	if failures.is_empty():
		print("ALL TESTS PASSED")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(1)
