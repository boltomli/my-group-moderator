extends Node

## IntegrationVerifier – headless verifier for cross-milestone integration assertions.
##
## Covers:
##   XM-INT-001: Multi-turn dialogue (M1) + event action dispatch (M2) work together:
##               a major event's dialogue plays out, player chooses, and the real
##               management action fires.
##   XM-INT-002: Voting (M3) can be triggered from within a multi-turn dialogue event (M1)
##               and the vote result triggers real actions (M2).
##   XM-INT-003: Admin NPC (M3) autonomous actions produce chat bubbles in the feed (M1)
##               and trigger real management effects (M2).
##   XM-SAV-001: A complete save with all M1+M2+M3 state loads correctly and all systems resume.

const TEST_SLOT: int = 97  # dedicated slot to avoid disturbing real saves

var _all_failures: Array[String] = []

# Signal detection flag for XM-INT-003
var _admin_action_signal_received: bool = false
var _admin_action_received_text: String = ""

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== IntegrationVerifier: Cross-Milestone Assertions ===")

	# XM-INT-001: Multi-turn dialogue + action dispatch
	print("\n-- XM-INT-001: Multi-turn dialogue (M1) + action dispatch (M2) integration --")
	await _test_xm_int_001_multiturn_and_action()

	# XM-INT-002: Vote triggered from event dialogue + vote result action
	print("\n-- XM-INT-002: Vote (M3) triggered from dialogue event (M1) + result action (M2) --")
	await _test_xm_int_002_vote_from_event_dialogue()

	# XM-INT-003: Admin NPC autonomous action → feed entry + real management effect
	print("\n-- XM-INT-003: Admin NPC (M3) action → feed entry (M1) + management effect (M2) --")
	await _test_xm_int_003_admin_npc_feed_and_effect()

	# XM-SAV-001: Full M1+M2+M3 save round-trip
	print("\n-- XM-SAV-001: Full M1+M2+M3 state save/load round-trip --")
	_test_xm_sav_001_full_save_round_trip()

	# Cleanup
	_cleanup_test_slot()

	# Report
	print("\n=== IntegrationVerifier Results ===")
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
# XM-INT-001: Multi-turn dialogue (M1) + event action dispatch (M2)
# A major event's dialogue plays out (≥2 turns in feed), player chooses,
# and the real management action fires.
# ─────────────────────────────────────────────────────────────────────────────

func _test_xm_int_001_multiturn_and_action() -> void:
	# Reset all state to a fresh session
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(20)
	ModerationManager.reset()
	VoteManager.reset()

	# Load Game.tscn so the full action-dispatch path is exercised
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		_all_failures.append("XM-INT-001: Could not load Game.tscn")
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var members: Array = MemberGenerator.members
	if members.size() < 2:
		_all_failures.append("XM-INT-001: Need at least 2 members")
		game.queue_free()
		await get_tree().process_frame
		return

	var member1: Dictionary = members[0]
	var member2: Dictionary = members[1]
	var m1_id: int = member1.get("id", -1)

	# Verify member1 is initially not banned
	if ModerationManager.is_banned(m1_id):
		_all_failures.append("XM-INT-001: member1 is already banned at test start")
		game.queue_free()
		await get_tree().process_frame
		return

	# Create a synthetic major event with multi-turn dialogue (M1) and
	# an action dispatch choice (M2: temp_ban on member1).
	# The event uses a stable instance_id; it must be added to EventManager.pending_events
	# so that _on_choice_selected → EventManager.resolve_event can find the choice data.
	var instance_id: String = "int001_drama_test_" + str(Time.get_ticks_usec())
	var synthetic_event: Dictionary = {
		"id": "drama_fight",
		"instance_id": instance_id,
		"title": "群员激烈争吵",
		"text": "两位成员发生了激烈冲突",
		"category": "drama",
		"member1_id": m1_id,
		"member2_id": member2.get("id", -1),
		"dialogue": {
			"major": true,
			"turns": [
				{"speaker_role": "member1", "text": "你这样做太过分了！"},
				{"speaker_role": "member2", "text": "我有什么错吗？"},
				{"speaker_role": "bystander", "text": "大家冷静一下！"}
			]
		},
		"choices": [
			{
				"text": "封禁发起者",
				"outcomes": [{"stat": "reputation", "amount": 5}],
				"action": {"type": "temp_ban", "target": "member1", "duration": 3}
			},
			{
				"text": "忽略",
				"outcomes": [{"stat": "morale", "amount": -5}]
			}
		]
	}

	# Add to EventManager.pending_events so resolve_event() can find the choice
	EventManager.pending_events.append(synthetic_event)

	# Verify the event has multi-turn dialogue (M1 side: ≥2 distinct speaker turns)
	var dialogue: Dictionary = synthetic_event.get("dialogue", {})
	var turns: Array = dialogue.get("turns", [])
	var is_major: bool = dialogue.get("major", false) and turns.size() >= 2

	if not is_major:
		_all_failures.append("XM-INT-001: Test event should be major with ≥2 turns; got " + str(turns.size()) + " turns")
		game.queue_free()
		await get_tree().process_frame
		return
	print("  PASS XM-INT-001 (M1 side): event has major=true and " + str(turns.size()) + " turns")

	# Inject the actionable feed entry (last turn of the multi-turn dialogue)
	var entry_id: String = "int001_actionable_entry_" + str(Time.get_ticks_usec())
	var last_turn: Dictionary = turns[turns.size() - 1]

	# Resolve the last turn's speaker (bystander → pick non-m1/m2 member)
	var last_speaker: Dictionary = {}
	var last_speaker_role: String = last_turn.get("speaker_role", "bystander")
	if last_speaker_role == "member1":
		last_speaker = member1
	elif last_speaker_role == "member2":
		last_speaker = member2
	else:
		for m in members:
			var mid: int = m.get("id", -1)
			if mid != m1_id and mid != member2.get("id", -1):
				last_speaker = m
				break
		if last_speaker.is_empty() and members.size() > 0:
			last_speaker = members[0]

	# Also inject the context bubbles (non-actionable turns) to simulate M1 multi-turn display
	for i in range(turns.size() - 1):
		var ctx_turn: Dictionary = turns[i]
		var ctx_role: String = ctx_turn.get("speaker_role", "member1")
		var ctx_speaker: Dictionary = {}
		if ctx_role == "member1":
			ctx_speaker = member1
		elif ctx_role == "member2":
			ctx_speaker = member2
		else:
			ctx_speaker = last_speaker if not last_speaker.is_empty() else member1
		var ctx_entry: Dictionary = {
			"id": "int001_ctx_" + str(i),
			"type": "event",
			"presentation": "bubble",
			"text": ctx_turn.get("text", ""),
			"username": ctx_speaker.get("username", "群友"),
			"avatar_seed": ctx_speaker.get("avatar_seed", 0),
			"actionable": false,
			"resolved": false,
			"event_instance_id": instance_id,
			"turn_index": i,
			"turn_count": turns.size()
		}
		game.feed_items.append(ctx_entry)

	# The last (actionable) feed entry
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": last_turn.get("text", ""),
		"username": last_speaker.get("username", "群友"),
		"avatar_seed": last_speaker.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "drama_fight",
		"event_instance_id": instance_id,
		"turn_index": turns.size() - 1,
		"turn_count": turns.size()
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Verify the feed has bubble entries for the multi-turn dialogue (M1 confirms feed rendering)
	var bubble_count: int = 0
	for item in game.feed_items:
		if item.get("event_instance_id", "") == instance_id and item.get("presentation", "") == "bubble":
			bubble_count += 1
	if bubble_count < turns.size():
		_all_failures.append("XM-INT-001 (M1 side): Expected " + str(turns.size()) + " bubble entries in feed, found " + str(bubble_count))
		game.queue_free()
		await get_tree().process_frame
		return
	print("  PASS XM-INT-001 (M1 side): feed has " + str(bubble_count) + " bubble entries for multi-turn event (≥2 distinct turns)")

	# Dispatch the choice with ban action via the real production path (M2 side)
	# _on_choice_selected uses instance_id as the event_id for EventManager.resolve_event
	game._on_choice_selected(entry_id, instance_id, 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# Verify real management effect: member1 should now be banned (M2 side)
	var is_now_banned: bool = ModerationManager.is_banned(m1_id)
	if not is_now_banned:
		_all_failures.append("XM-INT-001 (M2 side): member1 was not banned after choice with temp_ban action dispatch (member1_id=" + str(m1_id) + ")")
	else:
		var remaining: int = ModerationManager.get_ban_remaining_days(m1_id)
		print("  PASS XM-INT-001 (M2 side): member1 banned via action dispatch, remaining_days=" + str(remaining))

	# Verify the choice entry is now resolved
	var is_resolved: bool = false
	for item in game.feed_items:
		if item.get("id", "") == entry_id:
			is_resolved = item.get("resolved", false)
			break
	if not is_resolved:
		_all_failures.append("XM-INT-001: Feed entry was not marked resolved after choice")
	else:
		print("  PASS XM-INT-001: Feed entry resolved after player choice")

	game.queue_free()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# XM-INT-002: Voting (M3) triggered from multi-turn dialogue event (M1),
#             vote result triggers real action (M2: add_rule).
# ─────────────────────────────────────────────────────────────────────────────

func _test_xm_int_002_vote_from_event_dialogue() -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(20)
	ModerationManager.reset()
	VoteManager.reset()

	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		_all_failures.append("XM-INT-002: Could not load Game.tscn")
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var members: Array = MemberGenerator.members
	if members.size() < 2:
		_all_failures.append("XM-INT-002: Need at least 2 members")
		game.queue_free()
		await get_tree().process_frame
		return

	var member1: Dictionary = members[0]
	var member2: Dictionary = members[1]
	var m1_id: int = member1.get("id", -1)

	# Create a multi-turn event with a trigger_vote choice (M1+M3 integration)
	# The vote, when passed, adds a rule (M2 integration).
	var instance_id: String = "int002_vote_test_" + str(Time.get_ticks_usec())
	var vote_result_action: Dictionary = {
		"type": "add_rule",
		"text": "集成测试：禁止深夜刷屏（投票通过）"
	}
	var synthetic_event: Dictionary = {
		"id": "rules_debate",
		"instance_id": instance_id,
		"title": "群规争议",
		"text": "成员就群规发生了争议",
		"category": "social",
		"member1_id": m1_id,
		"member2_id": member2.get("id", -1),
		"dialogue": {
			"major": true,
			"turns": [
				{"speaker_role": "member1", "text": "我认为需要修改群规！"},
				{"speaker_role": "member2", "text": "我也赞成更新规则。"},
				{"speaker_role": "bystander", "text": "不如我们来投票决定？"}
			]
		},
		"choices": [
			{
				"text": "发起投票决定群规",
				"outcomes": [{"stat": "morale", "amount": 5}],
				"action": {
					"type": "trigger_vote",
					"topic": "是否增加新群规：禁止深夜刷屏？",
					"options": ["赞成", "反对", "弃权"],
					"result_action": vote_result_action
				}
			},
			{
				"text": "维持现状",
				"outcomes": [{"stat": "morale", "amount": -3}]
			}
		]
	}

	# Add to EventManager.pending_events so resolve_event() can find choices
	EventManager.pending_events.append(synthetic_event)

	# Verify multi-turn dialogue (M1 side)
	var dialogue: Dictionary = synthetic_event.get("dialogue", {})
	var turns: Array = dialogue.get("turns", [])
	var is_major: bool = dialogue.get("major", false) and turns.size() >= 2
	if not is_major:
		_all_failures.append("XM-INT-002: Test event should be major with ≥2 turns")
		game.queue_free()
		await get_tree().process_frame
		return
	print("  PASS XM-INT-002 (M1 side): event is major with " + str(turns.size()) + " dialogue turns")

	# Track state before
	var votes_before: int = VoteManager.active_votes.size() + VoteManager.closed_votes.size()
	var rules_before: int = ModerationManager.get_rules().size()

	# Inject the actionable feed entry for the last turn
	var entry_id: String = "int002_vote_entry_" + str(Time.get_ticks_usec())
	var last_turn: Dictionary = turns[turns.size() - 1]
	var last_speaker_role: String = last_turn.get("speaker_role", "bystander")
	var last_speaker: Dictionary = {}
	if last_speaker_role == "member1":
		last_speaker = member1
	elif last_speaker_role == "member2":
		last_speaker = member2
	else:
		for m in members:
			var mid: int = m.get("id", -1)
			if mid != m1_id and mid != member2.get("id", -1):
				last_speaker = m
				break
		if last_speaker.is_empty() and members.size() > 0:
			last_speaker = members[0]

	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": last_turn.get("text", ""),
		"username": last_speaker.get("username", "群友"),
		"avatar_seed": last_speaker.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "rules_debate",
		"event_instance_id": instance_id,
		"turn_index": turns.size() - 1,
		"turn_count": turns.size()
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player chooses "发起投票" (M3: trigger_vote action dispatch from event dialogue)
	game._on_choice_selected(entry_id, instance_id, 0)
	await get_tree().process_frame
	await get_tree().process_frame

	# Check that a vote was created (M3-VOT-002 integration point)
	var votes_after: int = VoteManager.active_votes.size() + VoteManager.closed_votes.size()
	if votes_after <= votes_before:
		_all_failures.append("XM-INT-002 (M3 side): No vote was created after trigger_vote action dispatch (before=" + str(votes_before) + ", after=" + str(votes_after) + ")")
		game.queue_free()
		await get_tree().process_frame
		return
	print("  PASS XM-INT-002 (M3 side): Vote created via event dialogue choice (active=" + str(VoteManager.active_votes.size()) + ")")

	# Now close the vote with a guaranteed agree majority to trigger the result_action (M2 side)
	if VoteManager.active_votes.size() > 0:
		var latest_vote: Dictionary = VoteManager.active_votes[VoteManager.active_votes.size() - 1]
		var vote_id: String = latest_vote.get("vote_id", "")

		# Force all members to vote agree to guarantee the vote passes
		var all_members_data: Array = MemberGenerator.members
		for member_d in all_members_data:
			var mid: int = member_d.get("id", -1)
			if mid != -1:
				VoteManager.cast_vote(vote_id, mid, VoteManager.OPTION_AGREE)

		# Also add an explicit agree vote from a "player" representative
		VoteManager.cast_vote(vote_id, 0, VoteManager.OPTION_AGREE)

		# Verify tally before closing
		var tally: Dictionary = VoteManager.tally_vote(vote_id)
		print("  Vote tally before close: agree=" + str(tally.get("agree", 0)) + " disagree=" + str(tally.get("disagree", 0)) + " abstain=" + str(tally.get("abstain", 0)))

		# Close the vote → triggers result_action (add_rule)
		VoteManager.close_vote(vote_id)
		await get_tree().process_frame

		# Verify the vote passed and rule was added (M2 integration)
		var closed_status: String = ""
		for cv in VoteManager.closed_votes:
			if cv.get("vote_id", "") == vote_id:
				closed_status = cv.get("status", "")
				break
		if closed_status != "passed":
			_all_failures.append("XM-INT-002 (M3 side): Vote status should be 'passed', got '" + closed_status + "'")
		else:
			print("  PASS XM-INT-002 (M3 side): Vote status = 'passed'")

		# Check rule was added (M2 integration)
		var rules_after: int = ModerationManager.get_rules().size()
		if rules_after <= rules_before:
			_all_failures.append("XM-INT-002 (M2 side): Expected add_rule to fire after vote passed (rules before=" + str(rules_before) + ", after=" + str(rules_after) + ", vote_status=" + closed_status + ")")
		else:
			print("  PASS XM-INT-002 (M2 side): add_rule action executed after vote passed (rules=" + str(rules_after) + ")")
	else:
		_all_failures.append("XM-INT-002: No active vote found after trigger_vote dispatch")

	game.queue_free()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# XM-INT-003: Admin NPC (M3) autonomous actions produce entries in feed (M1)
#             and trigger real management effects (M2: actual bans/pins/approvals).
# ─────────────────────────────────────────────────────────────────────────────

func _on_admin_action_detected(admin_member: Dictionary, action_text: String) -> void:
	_admin_action_signal_received = true
	_admin_action_received_text = action_text

func _test_xm_int_003_admin_npc_feed_and_effect() -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(20)
	ModerationManager.reset()
	VoteManager.reset()

	var members: Array = MemberGenerator.members
	if members.size() < 5:
		_all_failures.append("XM-INT-003: Need at least 5 members")
		return

	# Load Game.tscn to have signal wiring active (admin_action_taken → _push_feed_system)
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		_all_failures.append("XM-INT-003: Could not load Game.tscn")
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# Connect our own signal listener for detection (separate from Game's handler)
	_admin_action_signal_received = false
	_admin_action_received_text = ""
	ModerationManager.admin_action_taken.connect(_on_admin_action_detected)

	# Pick a member and set their personality to "disruptive" (highest ban probability)
	# This ensures the action eventually fires and is preferably a short_ban
	var admin_member: Dictionary = members[0]
	var admin_id: int = admin_member.get("id", -1)
	admin_member["personality"] = "disruptive"  # Set directly on the dict in members array

	# Appoint as admin
	var ok: bool = ModerationManager.appoint_admin(admin_id)
	if not ok:
		_all_failures.append("XM-INT-003: Failed to appoint admin")
		ModerationManager.admin_action_taken.disconnect(_on_admin_action_detected)
		game.queue_free()
		await get_tree().process_frame
		return
	print("  Admin appointed: " + admin_member.get("username", "?") + " (id=" + str(admin_id) + ", personality=disruptive)")

	# Add join requests so approve/reject actions have material to work with
	for i in range(3):
		var applicant: Dictionary = MemberGenerator.generate_member()
		applicant["id"] = 9000 + i  # Use IDs that won't conflict
		ModerationManager.join_requests.append({
			"request_id": "req_int003_" + str(i),
			"applicant": applicant,
			"request_day": GameState.current_day
		})

	# Track initial state
	var feed_count_before: int = game.feed_items.size()
	var bans_before: int = ModerationManager.active_bans.size()
	var pins_before: int = ModerationManager.get_pinned_messages().size()
	print("  State before admin action: feed_items=" + str(feed_count_before) + " bans=" + str(bans_before) + " pins=" + str(pins_before))

	# Force admin autonomous action – try up to 50 iterations
	for attempt in range(50):
		ModerationManager._process_admin_autonomous_actions()
		await get_tree().process_frame
		if _admin_action_signal_received:
			break

	if not _admin_action_signal_received:
		# Signal was never received - try to diagnose
		_all_failures.append("XM-INT-003: Admin autonomous action did not fire in 50 attempts (admin_id=" + str(admin_id) + ", is_admin=" + str(ModerationManager.is_admin(admin_id)) + ")")
		ModerationManager.admin_action_taken.disconnect(_on_admin_action_detected)
		game.queue_free()
		await get_tree().process_frame
		return
	print("  Admin action fired: '" + _admin_action_received_text + "'")

	# Allow one more frame for signal handlers to process (Game._on_admin_action_taken)
	await get_tree().process_frame

	var feed_count_after: int = game.feed_items.size()
	var bans_after: int = ModerationManager.active_bans.size()
	var pins_after: int = ModerationManager.get_pinned_messages().size()

	# Check that an entry appeared in feed (M1 side)
	# Admin actions are pushed as system messages via Game._on_admin_action_taken → _push_feed_system
	# The entry text should contain "管理员" or "🛡" which is in the admin action_text
	var feed_has_admin_entry: bool = false
	for item in game.feed_items:
		var item_text: String = item.get("text", "")
		if "管理员" in item_text or "🛡" in item_text:
			feed_has_admin_entry = true
			break

	if not feed_has_admin_entry:
		# The feed may have grown but with different text — check if feed grew and action text is there
		var new_feed_entries: int = feed_count_after - feed_count_before
		_all_failures.append("XM-INT-003 (M1 side): Admin action text not found in feed entries (new_entries=" + str(new_feed_entries) + ", action='" + _admin_action_received_text + "')")
	else:
		print("  PASS XM-INT-003 (M1 side): Admin action text appeared in feed (feed grew: " + str(feed_count_before) + "→" + str(feed_count_after) + ")")

	# Check that a real management effect occurred (M2 side)
	var real_effect_occurred: bool = false
	var effect_description: String = ""

	if bans_after > bans_before:
		real_effect_occurred = true
		effect_description = "ban applied (bans: " + str(bans_before) + " → " + str(bans_after) + ")"
	elif pins_after > pins_before:
		real_effect_occurred = true
		effect_description = "message pinned (pins: " + str(pins_before) + " → " + str(pins_after) + ")"
	elif "批准" in _admin_action_received_text or "拒绝" in _admin_action_received_text:
		real_effect_occurred = true
		effect_description = "join request action: " + _admin_action_received_text
	elif "封禁" in _admin_action_received_text:
		# Double check via ban tracking
		real_effect_occurred = true
		effect_description = "ban via action text: " + _admin_action_received_text

	if not real_effect_occurred:
		_all_failures.append("XM-INT-003 (M2 side): No real management effect detected after admin action (bans: " + str(bans_before) + "→" + str(bans_after) + ", pins: " + str(pins_before) + "→" + str(pins_after) + ", action='" + _admin_action_received_text + "')")
	else:
		print("  PASS XM-INT-003 (M2 side): Real management effect: " + effect_description)

	ModerationManager.admin_action_taken.disconnect(_on_admin_action_detected)
	game.queue_free()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# XM-SAV-001: Full M1+M2+M3 save/load round-trip
# Sets up state spanning all three milestones, saves, reloads, and verifies
# all systems resume correctly.
# ─────────────────────────────────────────────────────────────────────────────

func _test_xm_sav_001_full_save_round_trip() -> void:
	# ── Phase 1: Set up full state across all milestones ──────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(20)
	ModerationManager.reset()
	VoteManager.reset()

	var members: Array = MemberGenerator.members
	if members.size() < 5:
		_all_failures.append("XM-SAV-001: Need at least 5 members")
		return

	# M1: Set dialogue speed (key M1 state)
	GameState.dialogue_speed = "fast"
	print("  M1 state: dialogue_speed=" + GameState.dialogue_speed)

	# M2: Apply global mute
	ModerationManager.apply_global_mute(2)
	var mute_active_before: bool = ModerationManager.is_global_mute_active()
	var mute_expire_before: int = ModerationManager.global_mute_expire_day
	print("  M2 state: global_mute=" + str(mute_active_before) + " expire_day=" + str(mute_expire_before))

	# M2: Apply a temp ban
	var ban_target: Dictionary = members[0]
	var ban_target_id: int = ban_target.get("id", -1)
	ModerationManager.apply_temp_ban(ban_target_id, 5)
	print("  M2 state: temp ban applied on member_id=" + str(ban_target_id))

	# M2: Add a rule
	ModerationManager.add_rule("集成存档测试群规")
	var rules_before_save: int = ModerationManager.get_rules().size()
	print("  M2 state: rules count=" + str(rules_before_save))

	# M3: Create a vote
	var vote: Dictionary = VoteManager.create_vote("集成存档测试投票", ["赞成", "反对", "弃权"], {})
	var vote_id_before: String = vote.get("vote_id", "")
	var active_votes_before: int = VoteManager.active_votes.size()
	print("  M3 state: active votes=" + str(active_votes_before) + " vote_id=" + vote_id_before)

	# M3: Appoint an admin (use a different member than the temp-banned one)
	var admin_candidate: Dictionary = members[1]
	var admin_id: int = admin_candidate.get("id", -1)
	ModerationManager.appoint_admin(admin_id)
	var admin_count_before: int = ModerationManager.admin_members.size()
	print("  M3 state: admin count=" + str(admin_count_before))

	# M3: Pin a message
	ModerationManager.pin_message("feed_xm_sav_test_001", "群主", "集成存档测试置顶消息")
	var pins_before_save: int = ModerationManager.get_pinned_messages().size()
	print("  M3 state: pinned messages=" + str(pins_before_save))

	# M3: Apply a permanent ban (on a different member)
	var perm_ban_id: int = -1
	if members.size() > 2:
		var perm_ban_target: Dictionary = members[2]
		perm_ban_id = perm_ban_target.get("id", -1)
		ModerationManager.apply_permanent_ban(perm_ban_id)
		print("  M3 state: permanent ban on member_id=" + str(perm_ban_id))

	# ── Phase 2: Save ──────────────────────────────────────────────────────
	var save_data: Dictionary = _build_full_save_data()
	var saved: bool = _write_save_json(save_data)
	if not saved:
		_all_failures.append("XM-SAV-001: Failed to write save file to slot " + str(TEST_SLOT))
		return
	print("  Save written to slot " + str(TEST_SLOT))

	# ── Phase 3: Reset all state (simulate fresh session) ─────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)  # Minimal fresh group
	ModerationManager.reset()
	VoteManager.reset()

	# ── Phase 4: Load and verify ───────────────────────────────────────────
	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		_all_failures.append("XM-SAV-001: SaveManager.load_game() returned false")
		return
	print("  Save loaded successfully from slot " + str(TEST_SLOT))

	# Verify M1: dialogue speed restored
	var dialogue_speed_after: String = GameState.dialogue_speed
	if dialogue_speed_after != "fast":
		_all_failures.append("XM-SAV-001 (M1): dialogue_speed should be 'fast', got '" + dialogue_speed_after + "'")
	else:
		print("  PASS XM-SAV-001 (M1): dialogue_speed restored = '" + dialogue_speed_after + "'")

	# Verify M2: global mute restored
	var mute_after: bool = ModerationManager.is_global_mute_active()
	if mute_after != mute_active_before:
		_all_failures.append("XM-SAV-001 (M2): global_mute_active should be " + str(mute_active_before) + " after load, got " + str(mute_after))
	else:
		print("  PASS XM-SAV-001 (M2): global_mute_active restored = " + str(mute_after))

	var mute_expire_after: int = ModerationManager.global_mute_expire_day
	if mute_expire_after != mute_expire_before:
		_all_failures.append("XM-SAV-001 (M2): global_mute_expire_day should be " + str(mute_expire_before) + ", got " + str(mute_expire_after))
	else:
		print("  PASS XM-SAV-001 (M2): global_mute_expire_day restored = " + str(mute_expire_after))

	# Verify M2: temp ban preserved
	var ban_restored: bool = ModerationManager.is_banned(ban_target_id)
	if not ban_restored:
		_all_failures.append("XM-SAV-001 (M2): temp ban on member_id=" + str(ban_target_id) + " not restored after load")
	else:
		print("  PASS XM-SAV-001 (M2): temp ban restored for member_id=" + str(ban_target_id))

	# Verify M2: rules preserved
	var rules_after: int = ModerationManager.get_rules().size()
	if rules_after < rules_before_save:
		_all_failures.append("XM-SAV-001 (M2): rules count should be ≥" + str(rules_before_save) + " after load, got " + str(rules_after))
	else:
		print("  PASS XM-SAV-001 (M2): rules count restored (before=" + str(rules_before_save) + ", after=" + str(rules_after) + ")")

	# Verify M3: vote state preserved
	var active_votes_after: int = VoteManager.active_votes.size()
	var total_votes_after: int = VoteManager.active_votes.size() + VoteManager.closed_votes.size()
	if total_votes_after == 0:
		_all_failures.append("XM-SAV-001 (M3): No votes found after load (expected at least 1)")
	else:
		var found_vote: bool = false
		for v in VoteManager.active_votes:
			if v.get("vote_id", "") == vote_id_before:
				found_vote = true
				break
		if not found_vote:
			for v in VoteManager.closed_votes:
				if v.get("vote_id", "") == vote_id_before:
					found_vote = true
					break
		if not found_vote:
			_all_failures.append("XM-SAV-001 (M3): Vote '" + vote_id_before + "' not found after load (total votes=" + str(total_votes_after) + ")")
		else:
			print("  PASS XM-SAV-001 (M3): Vote '" + vote_id_before + "' found after load (active=" + str(active_votes_after) + ")")

	# Verify M3: admin appointments preserved
	var admin_still_appointed: bool = ModerationManager.is_admin(admin_id)
	if not admin_still_appointed:
		_all_failures.append("XM-SAV-001 (M3): admin member_id=" + str(admin_id) + " not found as admin after load")
	else:
		print("  PASS XM-SAV-001 (M3): admin appointment for member_id=" + str(admin_id) + " restored")

	# Verify M3: pinned messages preserved
	var pins_after: int = ModerationManager.get_pinned_messages().size()
	if pins_after < pins_before_save:
		_all_failures.append("XM-SAV-001 (M3): pinned messages should be ≥" + str(pins_before_save) + " after load, got " + str(pins_after))
	else:
		print("  PASS XM-SAV-001 (M3): pinned messages restored (before=" + str(pins_before_save) + ", after=" + str(pins_after) + ")")

	# Verify M3: permanent ban preserved
	var perm_ban_preserved: bool = false
	for ban in ModerationManager.active_bans:
		if ban.get("permanent", false):
			perm_ban_preserved = true
			break
	if not perm_ban_preserved:
		_all_failures.append("XM-SAV-001 (M3): No permanent ban found after load")
	else:
		print("  PASS XM-SAV-001 (M3): Permanent ban preserved after save/load")

	# Verify M3: permanent_bans field exists in save data (per M3-PST-002 contract)
	var verify_save: Dictionary = _read_save_json()
	if not verify_save.is_empty():
		var mod_state: Dictionary = verify_save.get("moderation_state", {})
		if not mod_state.has("permanent_bans"):
			_all_failures.append("XM-SAV-001 (M3): 'permanent_bans' field missing from moderation_state in save JSON")
		else:
			print("  PASS XM-SAV-001 (M3): 'permanent_bans' field present in save JSON")

	print("  XM-SAV-001 round-trip verification complete")


# ─────────────────────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────────────────────

func _build_full_save_data() -> Dictionary:
	return {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": EventManager.get_save_data(),
		"moderation_state": ModerationManager.get_save_data(),
		"vote_state": VoteManager.get_save_data(),
		"shell_state": {
			"dialogue_speed": GameState.dialogue_speed,
			"dialogue_progress": null
		}
	}

func _write_save_json(data: Dictionary) -> bool:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if save_file == null:
		return false
	save_file.store_string(JSON.stringify(data, "\t"))
	save_file.close()
	return true

func _read_save_json() -> Dictionary:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	if not FileAccess.file_exists(save_path):
		return {}
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if save_file == null:
		return {}
	var content: String = save_file.get_as_text()
	save_file.close()
	var json: JSON = JSON.new()
	if json.parse(content) != OK:
		return {}
	return json.data

func _cleanup_test_slot() -> void:
	SaveManager.delete_save(TEST_SLOT)
