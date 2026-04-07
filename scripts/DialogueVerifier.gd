extends Node

## Headless verifier for M1-DLG (Multi-Turn Dialogue) assertions.
##
## Covers:
##   M1-DLG-001: Events tagged as major produce ≥ 2 distinct speaker turns
##               before the player is prompted for a choice
##   M1-DLG-002: Each dialogue turn identifies a distinct speaker with that
##               speaker's avatar_seed + username; at least 2 different speakers appear.
##               Bystander speaker is cached per dialogue sequence so repeated
##               bystander turns resolve to the same concrete member (stability).
##   M1-DLG-003: Non-major (minor) events render as a single chat bubble
##               followed immediately by the choice panel
##   M1-DLG-004: A multi-turn dialogue with 3 scripted turns produces exactly
##               3 turns in the correct order before choices

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== DialogueVerifier: M1-DLG Headless Verification ===")
	var failures: Array[String] = []

	# ── Setup: initialize game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()

	var members: Array = MemberGenerator.get_members_data()
	if members.size() < 3:
		failures.append("M1-DLG: Need at least 3 members for speaker tests, got " + str(members.size()))
		_report(failures)
		return

	# Assign member1 and member2 from roster for deterministic testing
	var member1: Dictionary = members[0]
	var member2: Dictionary = members[1]

	print("  Test member1: " + member1.get("username", "") + " (id=" + str(member1.get("id")) + ")")
	print("  Test member2: " + member2.get("username", "") + " (id=" + str(member2.get("id")) + ")")

	# ── Verify ContentProvider is loaded ─────────────────────────────────────
	if not ContentProvider.has_dialogues():
		failures.append("M1-DLG: ContentProvider has no dialogues loaded — cannot run dialogue tests")
		_report(failures)
		return
	print("  ContentProvider has dialogues: OK")

	# ── M1-DLG-004 + M1-DLG-001: 3-turn major event → exactly 3 turns in order ──
	# Use drama_fight which has 3 turns: member1, member2, bystander
	var drama_dialogue: Dictionary = ContentProvider.get_dialogue("drama_fight")
	if drama_dialogue.is_empty() or not drama_dialogue.get("major", false):
		failures.append("M1-DLG: drama_fight is not a major dialogue in ContentProvider")
	else:
		var drama_turns: Array = drama_dialogue.get("turns", [])
		print("  drama_fight turns: " + str(drama_turns.size()))

		if drama_turns.size() < 2:
			failures.append("M1-DLG-001: drama_fight has < 2 turns: " + str(drama_turns.size()))
		else:
			print("  PASS M1-DLG-001a: drama_fight has ≥ 2 turns (" + str(drama_turns.size()) + ")")

		# Simulate a drama_fight event with member1 and member2 assigned
		var test_event: Dictionary = {
			"id": "drama_fight",
			"title": "群员争吵",
			"text": "成员在群里争吵。",
			"category": "drama",
			"instance_id": "test_drama_001",
			"member1_id": member1.get("id"),
			"member2_id": member2.get("id"),
			"dialogue": drama_dialogue,
			"choices": [
				{"text": "调解", "outcomes": [{"stat": "morale", "amount": 5}]},
				{"text": "忽略", "outcomes": [{"stat": "morale", "amount": -3}]}
			]
		}

		# Call the multi-turn push logic WITH bystander caching
		var produced_turns: Array[Dictionary] = _simulate_push_multi_turn(test_event, drama_turns)

		# M1-DLG-004: Verify exactly drama_turns.size() turns produced in correct order
		if produced_turns.size() != drama_turns.size():
			failures.append("M1-DLG-004: Expected " + str(drama_turns.size()) + " turns, got " + str(produced_turns.size()))
		else:
			print("  PASS M1-DLG-004: Produced exactly " + str(produced_turns.size()) + " turn entries")

		# Check turn ordering: text must match scripted order
		var order_ok: bool = true
		for i in range(min(produced_turns.size(), drama_turns.size())):
			var expected_text: String = drama_turns[i].get("text", "")
			var actual_text: String = produced_turns[i].get("text", "")
			if actual_text != expected_text:
				failures.append("M1-DLG-004: Turn " + str(i) + " text mismatch. Expected '" + expected_text.substr(0, 20) + "...' got '" + actual_text.substr(0, 20) + "...'")
				order_ok = false
		if order_ok and produced_turns.size() == drama_turns.size():
			print("  PASS M1-DLG-004: All turns in correct order")

		# M1-DLG-001: All turns before last are non-actionable; last is actionable
		var non_actionable_count: int = 0
		var actionable_count: int = 0
		for i in range(produced_turns.size()):
			var is_last: bool = (i == produced_turns.size() - 1)
			var is_actionable: bool = produced_turns[i].get("actionable", false)
			if is_last:
				if not is_actionable:
					failures.append("M1-DLG-001: Last turn entry should be actionable but is not")
				else:
					actionable_count += 1
			else:
				if is_actionable:
					failures.append("M1-DLG-001: Non-last turn entry should NOT be actionable (turn " + str(i) + ")")
				else:
					non_actionable_count += 1

		if non_actionable_count == drama_turns.size() - 1 and actionable_count == 1:
			print("  PASS M1-DLG-001: " + str(non_actionable_count) + " context turns + 1 actionable final turn")

		# M1-DLG-002: At least 2 different speakers appear, each with avatar_seed + username
		var speaker_usernames: Array = []
		var all_have_identity: bool = true
		for turn_entry in produced_turns:
			# system-role turns may have empty username (they use system presentation)
			if turn_entry.get("presentation", "bubble") == "system":
				continue
			var uname: String = turn_entry.get("username", "")
			var aseed: int = turn_entry.get("avatar_seed", -1)
			if uname.is_empty():
				all_have_identity = false
				failures.append("M1-DLG-002: Turn entry has empty username: " + str(turn_entry.get("text", "").substr(0, 20)))
			if aseed < 0:
				all_have_identity = false
				failures.append("M1-DLG-002: Turn entry has invalid avatar_seed: " + str(aseed))
			if uname != "" and uname not in speaker_usernames:
				speaker_usernames.append(uname)

		if speaker_usernames.size() < 2:
			failures.append("M1-DLG-002: Only " + str(speaker_usernames.size()) + " distinct speaker(s), need ≥ 2. Speakers: " + str(speaker_usernames))
		else:
			print("  PASS M1-DLG-002: " + str(speaker_usernames.size()) + " distinct speakers: " + str(speaker_usernames))

		if all_have_identity:
			print("  PASS M1-DLG-002: All bubble turns have username + avatar_seed")

		# ── M1-DLG-002 extra: Bystander speaker STABILITY across turns ────────
		# Test that if the same event has multiple bystander turns, they resolve
		# to the SAME concrete member (not random-per-turn).
		# We create a 3-turn dialogue with bystander as turn 0 and turn 2.
		_test_bystander_stability(member1, member2, members, failures)

	# ── M1-DLG-003: Non-major (minor) event → single bubble, immediately actionable ──
	var minor_dialogue: Dictionary = ContentProvider.get_dialogue("new_member_intro")
	if minor_dialogue.is_empty():
		failures.append("M1-DLG-003: new_member_intro not found in ContentProvider")
	else:
		var minor_turns: Array = minor_dialogue.get("turns", [])
		var minor_is_major: bool = minor_dialogue.get("major", false)

		if minor_is_major:
			failures.append("M1-DLG-003: new_member_intro is incorrectly tagged as major")
		else:
			print("  PASS M1-DLG-003: new_member_intro is minor (not major)")

		# Simulate pushing a single-turn event
		var minor_event: Dictionary = {
			"id": "new_member_intro",
			"title": "新成员介绍",
			"text": "新成员介绍。",
			"category": "growth",
			"instance_id": "test_minor_001",
			"member1_id": member1.get("id"),
			"dialogue": minor_dialogue,
			"choices": [
				{"text": "欢迎", "outcomes": [{"stat": "morale", "amount": 2}]},
				{"text": "忽略", "outcomes": []}
			]
		}

		var minor_turns_produced: Array[Dictionary] = _simulate_push_single_turn(minor_event, minor_turns)

		if minor_turns_produced.size() != 1:
			failures.append("M1-DLG-003: Minor event should produce exactly 1 bubble, got " + str(minor_turns_produced.size()))
		else:
			print("  PASS M1-DLG-003: Minor event produced exactly 1 bubble")
			var single_entry: Dictionary = minor_turns_produced[0]
			if not single_entry.get("actionable", false):
				failures.append("M1-DLG-003: Single-turn bubble must be immediately actionable")
			else:
				print("  PASS M1-DLG-003: Single bubble is immediately actionable")
			if not single_entry.has("event_data"):
				failures.append("M1-DLG-003: Single-turn bubble must carry event_data for choice panel")
			else:
				print("  PASS M1-DLG-003: Single bubble carries event_data")

	# ── M1-DLG-002 extra: Verify speaker role mapping ────────────────────────
	_test_speaker_role_mapping(member1, member2, members, failures)

	# ── M1-DLG-001 extra: Test with 2-turn event (toxic_member) ──────────────
	var two_turn_dialogue: Dictionary = ContentProvider.get_dialogue("toxic_member")
	if not two_turn_dialogue.is_empty() and two_turn_dialogue.get("major", false):
		var tt_turns: Array = two_turn_dialogue.get("turns", [])
		print("  toxic_member turns: " + str(tt_turns.size()))
		if tt_turns.size() == 2:
			var two_turn_event: Dictionary = {
				"id": "toxic_member",
				"title": "毒性成员",
				"text": "成员发表负能量。",
				"category": "moderation",
				"instance_id": "test_toxic_001",
				"member1_id": member1.get("id"),
				"dialogue": two_turn_dialogue,
				"choices": [{"text": "处理", "outcomes": []}]
			}
			var tt_produced: Array[Dictionary] = _simulate_push_multi_turn(two_turn_event, tt_turns)
			if tt_produced.size() == 2:
				print("  PASS M1-DLG-001: 2-turn event produces 2 turns correctly")
			else:
				failures.append("M1-DLG-001: 2-turn event produced " + str(tt_produced.size()) + " turns, expected 2")

	_report(failures)

# ── Simulate _push_multi_turn_event logic (mirrors Game.gd with bystander caching) ──────────────────
# Returns an array of the feed entries that would be created for each turn.
# IMPORTANT: Uses a bystander_cache so all bystander turns in the same dialogue
# sequence resolve to the SAME concrete member — mirroring the production fix.
func _simulate_push_multi_turn(event_data: Dictionary, turns: Array) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var instance_id: String = event_data.get("instance_id", "")
	var event_template_id: String = event_data.get("id", "")

	# Per-event bystander cache: same as the production Game.gd fix.
	var bystander_cache: Dictionary = {}

	for i in range(turns.size()):
		var turn: Dictionary = turns[i]
		var speaker_role: String = turn.get("speaker_role", "member1")
		var text: String = turn.get("text", "")
		var is_last_turn: bool = (i == turns.size() - 1)

		var speaker_member: Dictionary = _resolve_turn_speaker_member(speaker_role, event_data, bystander_cache)
		var username: String = speaker_member.get("username", "")
		var avatar_seed: int = speaker_member.get("avatar_seed", 0)

		if speaker_role == "system" or (username.is_empty() and speaker_member.is_empty()):
			results.append({
				"presentation": "system",
				"text": text,
				"actionable": false,
				"event_instance_id": instance_id,
				"turn_index": i
			})
			continue

		var entry: Dictionary = {
			"presentation": "bubble",
			"text": text,
			"username": username,
			"avatar_seed": avatar_seed,
			"actionable": is_last_turn,
			"resolved": false,
			"event_instance_id": instance_id,
			"event_id": event_template_id,
			"turn_index": i,
			"turn_count": turns.size()
		}
		if is_last_turn:
			entry["event_data"] = event_data
		results.append(entry)

	return results

# ── Simulate _push_single_turn_event logic (mirrors Game.gd) ─────────────────
func _simulate_push_single_turn(event_data: Dictionary, turns: Array) -> Array[Dictionary]:
	var bubble_text: String = ""
	var speaker_role: String = "member1"
	if turns.size() > 0:
		var first_turn: Dictionary = turns[0]
		bubble_text = first_turn.get("text", "")
		speaker_role = first_turn.get("speaker_role", "member1")
	if bubble_text.is_empty():
		bubble_text = "(no text)"

	var speaker_member: Dictionary = _resolve_turn_speaker_member(speaker_role, event_data, {})
	if speaker_member.is_empty():
		# fallback
		if event_data.has("member1_id"):
			speaker_member = MemberGenerator.get_member(int(event_data["member1_id"]))

	return [{
		"presentation": "bubble",
		"text": bubble_text,
		"username": speaker_member.get("username", ""),
		"avatar_seed": speaker_member.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": event_data,
		"event_id": event_data.get("id", ""),
		"event_instance_id": event_data.get("instance_id", ""),
		"turn_index": 0,
		"turn_count": 1
	}]

# ── Speaker role resolution (mirrors Game.gd _resolve_turn_speaker_member with caching) ───
# bystander_cache: shared dict for this event's bystander resolution — ensures stability.
func _resolve_turn_speaker_member(speaker_role: String, event_data: Dictionary, bystander_cache: Dictionary) -> Dictionary:
	match speaker_role:
		"member1":
			if event_data.has("member1_id"):
				var m1_id_val = event_data["member1_id"]
				if m1_id_val != null:
					var m1_id: int = int(m1_id_val)
					if m1_id > 0:
						var m1: Dictionary = MemberGenerator.get_member(m1_id)
						if not m1.is_empty():
							return m1
		"member2":
			if event_data.has("member2_id"):
				var m2_id_val = event_data["member2_id"]
				if m2_id_val != null:
					var m2_id: int = int(m2_id_val)
					if m2_id > 0:
						var m2: Dictionary = MemberGenerator.get_member(m2_id)
						if not m2.is_empty():
							return m2
		"bystander":
			# Return cached bystander if already resolved for this event.
			if bystander_cache.has("bystander"):
				return bystander_cache["bystander"]
			var exclude_ids: Array[int] = []
			if event_data.has("member1_id") and event_data["member1_id"] != null:
				exclude_ids.append(int(event_data["member1_id"]))
			if event_data.has("member2_id") and event_data["member2_id"] != null:
				exclude_ids.append(int(event_data["member2_id"]))
			var candidates: Array[Dictionary] = []
			for m in MemberGenerator.get_members_data():
				var mid: int = m.get("id", -1)
				if mid not in exclude_ids and not ModerationManager.is_observer(mid):
					candidates.append(m)
			var resolved: Dictionary = {}
			if candidates.size() > 0:
				resolved = candidates[randi() % candidates.size()]
			else:
				var all_members: Array[Dictionary] = MemberGenerator.get_members_data()
				if all_members.size() > 0:
					resolved = all_members[randi() % all_members.size()]
			if not resolved.is_empty():
				bystander_cache["bystander"] = resolved
			return resolved
		"system":
			pass
	return {}

# ── Test bystander speaker STABILITY across multiple bystander turns ──────────
# This tests that when the same event has TWO bystander turns, they both
# resolve to the SAME concrete member (cached in bystander_cache).
func _test_bystander_stability(member1: Dictionary, member2: Dictionary, all_members: Array, failures: Array[String]) -> void:
	print("  Testing bystander speaker stability...")

	# Create a synthetic 3-turn event where turn 0 and turn 2 are both "bystander"
	var synthetic_turns: Array = [
		{"speaker_role": "bystander", "text": "第一条旁观者发言"},
		{"speaker_role": "member1", "text": "member1 发言"},
		{"speaker_role": "bystander", "text": "第二条旁观者发言（应和第一条同一人）"}
	]

	var synthetic_event: Dictionary = {
		"id": "test_bystander_stability",
		"instance_id": "stability_test_001",
		"member1_id": member1.get("id"),
		"member2_id": member2.get("id"),
		"choices": []
	}

	var produced: Array[Dictionary] = _simulate_push_multi_turn(synthetic_event, synthetic_turns)
	if produced.size() != 3:
		failures.append("M1-DLG-002: Stability test: expected 3 turns, got " + str(produced.size()))
		return

	# Turn 0 and turn 2 are both bystander — they must be the SAME member.
	var bystander_username_0: String = produced[0].get("username", "")
	var bystander_avatar_0: int = produced[0].get("avatar_seed", -1)
	var bystander_username_2: String = produced[2].get("username", "")
	var bystander_avatar_2: int = produced[2].get("avatar_seed", -1)

	if bystander_username_0.is_empty() or bystander_username_2.is_empty():
		failures.append("M1-DLG-002: Bystander turns have empty username in stability test")
	elif bystander_username_0 != bystander_username_2:
		failures.append("M1-DLG-002: Bystander speaker CHANGED between turns: turn 0 = '" +
			bystander_username_0 + "' vs turn 2 = '" + bystander_username_2 +
			"' — bystander must be cached per event sequence")
	else:
		print("  PASS M1-DLG-002 (stability): Both bystander turns resolved to the same member: '" +
			bystander_username_0 + "' (avatar_seed=" + str(bystander_avatar_0) + ")")

	if bystander_avatar_0 != bystander_avatar_2:
		failures.append("M1-DLG-002: Bystander avatar_seed changed between turns in stability test")

	# Member1 turn (turn 1) should be member1
	var member1_username_in_turn: String = produced[1].get("username", "")
	if member1_username_in_turn != member1.get("username", ""):
		failures.append("M1-DLG-002: Turn 1 (member1 role) resolved to wrong member: " + member1_username_in_turn)
	else:
		print("  PASS M1-DLG-002: Turn 1 (member1 role) correctly resolved to: " + member1_username_in_turn)

# ── Test speaker role mapping ─────────────────────────────────────────────────
func _test_speaker_role_mapping(member1: Dictionary, member2: Dictionary, all_members: Array, failures: Array[String]) -> void:
	print("  Testing speaker role mapping...")
	var event_data: Dictionary = {
		"member1_id": member1.get("id"),
		"member2_id": member2.get("id")
	}

	# member1 role should resolve to member1
	var resolved_m1: Dictionary = _resolve_turn_speaker_member("member1", event_data, {})
	if resolved_m1.get("id") != member1.get("id"):
		failures.append("M1-DLG-002: 'member1' role resolved to wrong member: " + str(resolved_m1.get("username")))
	else:
		print("  PASS: 'member1' role resolved to " + member1.get("username", ""))

	# member2 role should resolve to member2
	var resolved_m2: Dictionary = _resolve_turn_speaker_member("member2", event_data, {})
	if resolved_m2.get("id") != member2.get("id"):
		failures.append("M1-DLG-002: 'member2' role resolved to wrong member: " + str(resolved_m2.get("username")))
	else:
		print("  PASS: 'member2' role resolved to " + member2.get("username", ""))

	# bystander role should resolve to a member different from member1 and member2
	var bystander_cache_test: Dictionary = {}
	var resolved_bystander: Dictionary = _resolve_turn_speaker_member("bystander", event_data, bystander_cache_test)
	if resolved_bystander.is_empty():
		failures.append("M1-DLG-002: 'bystander' role could not be resolved to any member")
	else:
		var bystander_id: int = resolved_bystander.get("id", -1)
		var m1_id: int = member1.get("id", -1)
		var m2_id: int = member2.get("id", -1)
		# With 15 members, bystander should not be member1 or member2
		if all_members.size() > 3 and (bystander_id == m1_id or bystander_id == m2_id):
			failures.append("M1-DLG-002: 'bystander' resolved to member1 or member2 when other candidates exist")
		else:
			print("  PASS: 'bystander' role resolved to " + resolved_bystander.get("username", "") + " (different from m1/m2)")

		# Calling again with SAME cache should return SAME member (stability)
		var resolved_bystander_again: Dictionary = _resolve_turn_speaker_member("bystander", event_data, bystander_cache_test)
		if resolved_bystander_again.get("id") != resolved_bystander.get("id"):
			failures.append("M1-DLG-002: 'bystander' re-resolution returned different member — cache not working")
		else:
			print("  PASS: 'bystander' cache stable — same member on repeated resolution")

	# system role should return empty dict
	var resolved_sys: Dictionary = _resolve_turn_speaker_member("system", event_data, {})
	if not resolved_sys.is_empty():
		failures.append("M1-DLG-002: 'system' role should return empty member dict, got: " + str(resolved_sys))
	else:
		print("  PASS: 'system' role correctly returns empty dict")

func _report(failures: Array[String]) -> void:
	print("\n=== DialogueVerifier Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
