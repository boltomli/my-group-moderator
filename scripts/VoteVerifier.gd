extends Node

## VoteVerifier – headless verifier for m3-vote-system feature.
##
## Validates:
##   M3-VOT-001: Player can create a vote via UI action; a vote object is created
##               with a topic, options, and status=active.
##   M3-VOT-002: Certain event types auto-trigger a vote when resolved with a
##               vote-related choice (trigger_vote action dispatch).
##   M3-VOT-003: NPC members vote based on personality:
##               helpful → ≥70% agree rate,
##               controversial → ≥50% disagree rate,
##               lurker → ≥40% abstain rate (over 20+ samples).
##   M3-VOT-004: Vote tally correctly counts agree/disagree/abstain and determines
##               outcome based on majority.
##   M3-VOT-005: When a vote passes, the corresponding action executes
##               (e.g., rule added via ModerationManager.add_rule()).
##   M3-VOT-006: When a vote fails (majority disagree), no action is executed
##               and the vote status changes to "rejected".
##
## Strategy: direct API calls to VoteManager + event trigger through Game.gd
## _dispatch_action() for VOT-002. Uses statistical sampling for VOT-003.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== VoteVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(30)
	ModerationManager.reset()
	VoteManager.reset()

	# ── Test 1: VOT-001 – Create vote via VoteManager API ─────────────────
	print("\n-- Test 1: VOT-001 – Player creates vote; object has topic, options, status=active --")
	_test_vot_001_create_vote(failures)

	# ── Test 2: VOT-002 – Event auto-trigger via trigger_vote dispatch ─────
	print("\n-- Test 2: VOT-002 – Event choice with trigger_vote action creates a vote --")
	await _test_vot_002_event_trigger_vote(failures)

	# ── Test 3: VOT-003 – NPC personality-based voting probabilities ───────
	print("\n-- Test 3: VOT-003 – NPC voting follows personality probabilities --")
	_test_vot_003_personality_voting(failures)

	# ── Test 4: VOT-004 – Tally counts agree/disagree/abstain correctly ────
	print("\n-- Test 4: VOT-004 – Tally counts and determines outcome from majority --")
	_test_vot_004_tally(failures)

	# ── Test 5: VOT-005 – Passed vote dispatches result_action ────────────
	print("\n-- Test 5: VOT-005 – Passing vote executes result_action (add_rule) --")
	_test_vot_005_passed_vote_action(failures)

	# ── Test 6: VOT-006 – Failed vote → rejected, no action ───────────────
	print("\n-- Test 6: VOT-006 – Failed vote gets 'rejected' status, no action executed --")
	_test_vot_006_rejected_vote(failures)

	# ── Test 7: Vote expiration calls close_vote (tallies + determines outcome) ───
	print("\n-- Test 7: check_vote_expirations() tallies and determines outcome (not just marks expired) --")
	_test_vote_expiration_closes_and_tallies(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: VOT-001 – Create vote via API
# ─────────────────────────────────────────────────────────────────────────────

func _test_vot_001_create_vote(failures: Array[String]) -> void:
	VoteManager.reset()

	var topic: String = "是否修改第一条群规？"
	var options: Array = ["赞成", "反对", "弃权"]
	var vote: Dictionary = VoteManager.create_vote(topic, options, {})

	# Vote object must be created
	if vote.is_empty():
		failures.append("M3-VOT-001: create_vote() returned empty dictionary")
		return

	# Must have topic
	if vote.get("topic", "") != topic:
		failures.append("M3-VOT-001: vote.topic mismatch: got '" + str(vote.get("topic", "")) + "', expected '" + topic + "'")
	else:
		print("  PASS VOT-001: vote.topic = '" + topic + "'")

	# Must have options
	if vote.get("options", []) != options:
		failures.append("M3-VOT-001: vote.options mismatch: got " + str(vote.get("options", [])) + ", expected " + str(options))
	else:
		print("  PASS VOT-001: vote.options = " + str(options))

	# Must have status = "active"
	var status: String = vote.get("status", "")
	if status != "active":
		failures.append("M3-VOT-001: vote.status = '" + status + "', expected 'active'")
	else:
		print("  PASS VOT-001: vote.status = 'active'")

	# Must have a vote_id
	var vote_id: String = vote.get("vote_id", "")
	if vote_id.is_empty():
		failures.append("M3-VOT-001: vote.vote_id is empty")
	else:
		print("  PASS VOT-001: vote.vote_id = '" + vote_id + "'")

	# Must appear in active_votes
	var active: Array[Dictionary] = VoteManager.get_active_votes()
	var found: bool = false
	for av in active:
		if av.get("vote_id", "") == vote_id:
			found = true
			break
	if not found:
		failures.append("M3-VOT-001: Created vote not found in VoteManager.get_active_votes()")
	else:
		print("  PASS VOT-001: Vote found in active_votes list")

	# vote_created signal should have been emitted – verify via direct state
	print("  PASS VOT-001: Vote creation confirmed via active_votes presence")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: VOT-002 – Event resolves with trigger_vote action → vote created
# ─────────────────────────────────────────────────────────────────────────────

func _test_vot_002_event_trigger_vote(failures: Array[String]) -> void:
	VoteManager.reset()
	ModerationManager.reset()

	# Load Game.tscn so action dispatch is available via real production code path
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("M3-VOT-002: Could not load Game.tscn")
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	var votes_before: int = VoteManager.active_votes.size() + VoteManager.closed_votes.size()
	print("  Votes before trigger: " + str(votes_before))

	# Simulate resolving an event with a trigger_vote action
	var topic: String = "是否封禁违规成员？"
	var vote_options: Array = ["赞成", "反对", "弃权"]
	var result_action: Dictionary = {"type": "add_rule", "text": "投票通过新规则"}

	# Inject a synthetic event with trigger_vote action into the feed and dispatch
	var members: Array = MemberGenerator.members
	if members.is_empty():
		failures.append("M3-VOT-002: No members available")
		game.queue_free()
		return

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)

	var synthetic_event: Dictionary = {
		"id": "rules_debate",
		"instance_id": "vot_test_002_trigger",
		"title": "规则争议引发投票",
		"text": "群内出现争议，建议发起投票",
		"category": "social",
		"member1_id": target_id,
		"choices": [
			{
				"text": "发起群内投票",
				"outcomes": [{"stat": "morale", "amount": 5}],
				"action": {
					"type": "trigger_vote",
					"topic": topic,
					"options": vote_options,
					"result_action": result_action
				}
			}
		]
	}
	EventManager.pending_events.append(synthetic_event)

	var entry_id: String = "vot_entry_002"
	var feed_entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": "规则争议……",
		"username": target.get("username", "群友"),
		"avatar_seed": target.get("avatar_seed", 0),
		"actionable": true,
		"resolved": false,
		"event_data": synthetic_event,
		"event_id": "rules_debate",
		"event_instance_id": "vot_test_002_trigger",
		"turn_index": 0,
		"turn_count": 1
	}
	game.feed_items.append(feed_entry)
	await get_tree().process_frame

	# Player resolves event with vote-trigger choice (choice 0)
	game._on_choice_selected(entry_id, "vot_test_002_trigger", 0)
	await get_tree().process_frame
	await get_tree().process_frame

	var votes_after: int = VoteManager.active_votes.size() + VoteManager.closed_votes.size()
	print("  Votes after trigger: " + str(votes_after))

	# A new vote should have been created
	if votes_after <= votes_before:
		failures.append(
			"M3-VOT-002: No new vote was created after resolving event with trigger_vote action "
			+ "(before=" + str(votes_before) + ", after=" + str(votes_after) + ")"
		)
	else:
		print("  PASS M3-VOT-002: Vote created via trigger_vote action dispatch")

	# The created vote should have the correct topic
	var found_topic_match: bool = false
	for av in VoteManager.active_votes:
		if av.get("topic", "") == topic:
			found_topic_match = true
			print("  PASS M3-VOT-002: Vote topic matches: '" + topic + "'")
			break
	for cv in VoteManager.closed_votes:
		if cv.get("topic", "") == topic:
			found_topic_match = true
			print("  PASS M3-VOT-002: Vote topic matches (in closed_votes): '" + topic + "'")
			break
	if not found_topic_match:
		failures.append(
			"M3-VOT-002: Could not find vote with topic='" + topic + "' in VoteManager"
		)

	game.queue_free()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: VOT-003 – NPC personality-based voting probabilities (statistical)
# ─────────────────────────────────────────────────────────────────────────────

func _test_vot_003_personality_voting(failures: Array[String]) -> void:
	# We test each personality type by creating a group of 30 members with the
	# same personality and running 2 votes to get 60 data points each.
	# Thresholds from the contract:
	#   helpful      → ≥70% agree
	#   controversial → ≥50% disagree
	#   lurker        → ≥40% abstain
	#   supportive    → ≥60% agree
	#   disruptive    → ≥60% disagree
	#   influencer    → no strong requirement (50/50); we just verify it votes

	var personalities: Array = ["helpful", "controversial", "lurker", "supportive", "disruptive", "influencer"]

	for personality in personalities:
		# Initialize 30 members all with the same personality
		MemberGenerator.members.clear()
		MemberGenerator._member_id_pool.clear()
		MemberGenerator.next_member_id = 1
		for i in range(30):
			var m: Dictionary = MemberGenerator.generate_member()
			m["personality"] = personality
			MemberGenerator.members.append(m)
			MemberGenerator._member_id_pool.append(m["id"])

		# Run 2 votes to get 60 data points
		VoteManager.reset()
		var options: Array = ["赞成", "反对", "弃权"]

		for vote_round in range(2):
			VoteManager.create_vote("测试投票 " + str(vote_round), options, {})

		# Tally all votes across all votes
		var total_agree: int = 0
		var total_disagree: int = 0
		var total_abstain: int = 0
		var total_all: int = 0

		for vote in VoteManager.active_votes:
			var t: Dictionary = VoteManager.tally_vote(vote["vote_id"])
			total_agree += t["agree"]
			total_disagree += t["disagree"]
			total_abstain += t["abstain"]
			total_all += t["total"]

		for vote in VoteManager.closed_votes:
			var t: Dictionary = VoteManager.tally_vote(vote["vote_id"])
			total_agree += t["agree"]
			total_disagree += t["disagree"]
			total_abstain += t["abstain"]
			total_all += t["total"]

		if total_all == 0:
			failures.append("M3-VOT-003 (" + personality + "): No votes were cast at all!")
			continue

		var agree_rate: float = float(total_agree) / float(total_all)
		var disagree_rate: float = float(total_disagree) / float(total_all)
		var abstain_rate: float = float(total_abstain) / float(total_all)

		print("  " + personality + ": agree=" + str(total_agree) + "/" + str(total_all)
			+ " (" + str(int(agree_rate * 100)) + "%)"
			+ " disagree=" + str(total_disagree) + " (" + str(int(disagree_rate * 100)) + "%)"
			+ " abstain=" + str(total_abstain) + " (" + str(int(abstain_rate * 100)) + "%)")

		match personality:
			"helpful":
				if agree_rate < 0.70:
					failures.append(
						"M3-VOT-003 (helpful): agree rate=" + str(agree_rate * 100)
						+ "% < 70% threshold (total=" + str(total_all) + ")"
					)
				else:
					print("  PASS M3-VOT-003 (helpful): agree rate ≥ 70%")

			"controversial":
				if disagree_rate < 0.50:
					failures.append(
						"M3-VOT-003 (controversial): disagree rate=" + str(disagree_rate * 100)
						+ "% < 50% threshold"
					)
				else:
					print("  PASS M3-VOT-003 (controversial): disagree rate ≥ 50%")

			"lurker":
				if abstain_rate < 0.40:
					failures.append(
						"M3-VOT-003 (lurker): abstain rate=" + str(abstain_rate * 100)
						+ "% < 40% threshold"
					)
				else:
					print("  PASS M3-VOT-003 (lurker): abstain rate ≥ 40%")

			"supportive":
				if agree_rate < 0.60:
					failures.append(
						"M3-VOT-003 (supportive): agree rate=" + str(agree_rate * 100)
						+ "% < 60% threshold"
					)
				else:
					print("  PASS M3-VOT-003 (supportive): agree rate ≥ 60%")

			"disruptive":
				if disagree_rate < 0.60:
					failures.append(
						"M3-VOT-003 (disruptive): disagree rate=" + str(disagree_rate * 100)
						+ "% < 60% threshold"
					)
				else:
					print("  PASS M3-VOT-003 (disruptive): disagree rate ≥ 60%")

			"influencer":
				# Influencer should vote (neither 0% agree nor 0% disagree)
				if total_agree == 0 and total_disagree == 0:
					failures.append(
						"M3-VOT-003 (influencer): No agree or disagree votes at all"
					)
				else:
					print("  PASS M3-VOT-003 (influencer): voted (agree=" + str(total_agree)
						+ " disagree=" + str(total_disagree) + ")")

	# Restore normal mixed group for subsequent tests
	MemberGenerator.initialize_group(30)


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: VOT-004 – Tally counts and majority determines outcome
# ─────────────────────────────────────────────────────────────────────────────

func _test_vot_004_tally(failures: Array[String]) -> void:
	VoteManager.reset()

	# Create vote and manually cast deterministic votes
	var vote: Dictionary = VoteManager.create_vote("测试计票", ["赞成", "反对", "弃权"], {})
	var vote_id: String = vote["vote_id"]

	# Overwrite all NPC votes with deterministic values
	vote["votes"].clear()

	# Manually add: 5 agree, 3 disagree, 2 abstain
	for i in range(5):
		vote["votes"][100 + i] = VoteManager.OPTION_AGREE
	for i in range(3):
		vote["votes"][200 + i] = VoteManager.OPTION_DISAGREE
	for i in range(2):
		vote["votes"][300 + i] = VoteManager.OPTION_ABSTAIN

	var tally: Dictionary = VoteManager.tally_vote(vote_id)
	print("  Tally result: agree=" + str(tally["agree"])
		+ " disagree=" + str(tally["disagree"])
		+ " abstain=" + str(tally["abstain"])
		+ " total=" + str(tally["total"]))

	if tally["agree"] != 5:
		failures.append("M3-VOT-004: tally.agree=" + str(tally["agree"]) + ", expected 5")
	else:
		print("  PASS M3-VOT-004: tally.agree = 5")

	if tally["disagree"] != 3:
		failures.append("M3-VOT-004: tally.disagree=" + str(tally["disagree"]) + ", expected 3")
	else:
		print("  PASS M3-VOT-004: tally.disagree = 3")

	if tally["abstain"] != 2:
		failures.append("M3-VOT-004: tally.abstain=" + str(tally["abstain"]) + ", expected 2")
	else:
		print("  PASS M3-VOT-004: tally.abstain = 2")

	if tally["total"] != 10:
		failures.append("M3-VOT-004: tally.total=" + str(tally["total"]) + ", expected 10")
	else:
		print("  PASS M3-VOT-004: tally.total = 10")

	# Close and verify outcome: agree(5) > disagree(3) → should be "passed"
	VoteManager.close_vote(vote_id)
	var closed_vote: Dictionary = {}
	for cv in VoteManager.closed_votes:
		if cv["vote_id"] == vote_id:
			closed_vote = cv
			break

	if closed_vote.is_empty():
		failures.append("M3-VOT-004: Closed vote not found in closed_votes")
		return

	var outcome: String = closed_vote.get("status", "")
	if outcome != "passed":
		failures.append("M3-VOT-004: Vote status after close = '" + outcome + "', expected 'passed' (agree>disagree)")
	else:
		print("  PASS M3-VOT-004: Vote outcome = 'passed' when agree > disagree")

	# Test rejected outcome: 2 agree, 5 disagree
	VoteManager.reset()
	var vote2: Dictionary = VoteManager.create_vote("测试被否决", ["赞成", "反对", "弃权"], {})
	var vote_id2: String = vote2["vote_id"]
	vote2["votes"].clear()
	for i in range(2):
		vote2["votes"][100 + i] = VoteManager.OPTION_AGREE
	for i in range(5):
		vote2["votes"][200 + i] = VoteManager.OPTION_DISAGREE

	VoteManager.close_vote(vote_id2)
	var closed_vote2: Dictionary = {}
	for cv in VoteManager.closed_votes:
		if cv["vote_id"] == vote_id2:
			closed_vote2 = cv
			break

	var outcome2: String = closed_vote2.get("status", "")
	if outcome2 != "rejected":
		failures.append("M3-VOT-004: Vote status after close = '" + outcome2 + "', expected 'rejected' (disagree>agree)")
	else:
		print("  PASS M3-VOT-004: Vote outcome = 'rejected' when disagree > agree")


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: VOT-005 – Passed vote executes result_action (add_rule)
# ─────────────────────────────────────────────────────────────────────────────

func _test_vot_005_passed_vote_action(failures: Array[String]) -> void:
	VoteManager.reset()
	ModerationManager.reset()

	var rule_text: String = "投票通过新规：尊重每一位群友"
	var rules_before: int = ModerationManager.get_rules().size()
	print("  Rules count before: " + str(rules_before))

	# Create a vote with result_action = add_rule
	var vote: Dictionary = VoteManager.create_vote(
		"是否新增群规？",
		["赞成", "反对", "弃权"],
		{ "type": "add_rule", "text": rule_text }
	)
	var vote_id: String = vote["vote_id"]

	# Overwrite votes to ensure majority agree
	vote["votes"].clear()
	for i in range(10):
		vote["votes"][100 + i] = VoteManager.OPTION_AGREE   # 10 agree
	for i in range(3):
		vote["votes"][200 + i] = VoteManager.OPTION_DISAGREE  # 3 disagree

	# Close the vote – should dispatch add_rule
	VoteManager.close_vote(vote_id)

	# Verify status is "passed"
	var closed_vote: Dictionary = {}
	for cv in VoteManager.closed_votes:
		if cv["vote_id"] == vote_id:
			closed_vote = cv
			break

	var status: String = closed_vote.get("status", "")
	if status != "passed":
		failures.append("M3-VOT-005: Vote status = '" + status + "', expected 'passed'")
	else:
		print("  PASS M3-VOT-005: Vote status = 'passed'")

	# Verify that add_rule was called → rules count should have increased
	var rules_after: int = ModerationManager.get_rules().size()
	print("  Rules count after: " + str(rules_after))

	if rules_after <= rules_before:
		failures.append(
			"M3-VOT-005: Rules count after passed vote = " + str(rules_after)
			+ " (expected > " + str(rules_before) + "); add_rule was not called"
		)
	else:
		print("  PASS M3-VOT-005: Rules count increased from "
			+ str(rules_before) + " to " + str(rules_after))

	# Verify the specific rule text was added
	var found_rule: bool = false
	for rule in ModerationManager.get_rules():
		if rule.get("text", "") == rule_text:
			found_rule = true
			break
	if not found_rule:
		failures.append("M3-VOT-005: New rule text '" + rule_text + "' not found after vote passed")
	else:
		print("  PASS M3-VOT-005: New rule '" + rule_text + "' was added by vote result_action")


# ─────────────────────────────────────────────────────────────────────────────
# Test 6: VOT-006 – Failed vote → rejected, no action executed
# ─────────────────────────────────────────────────────────────────────────────

func _test_vot_006_rejected_vote(failures: Array[String]) -> void:
	VoteManager.reset()
	ModerationManager.reset()

	var rule_text: String = "失败投票不应添加的规则"
	var rules_before: int = ModerationManager.get_rules().size()
	print("  Rules count before: " + str(rules_before))

	# Create vote with result_action that should NOT fire when rejected
	var vote: Dictionary = VoteManager.create_vote(
		"失败投票测试",
		["赞成", "反对", "弃权"],
		{ "type": "add_rule", "text": rule_text }
	)
	var vote_id: String = vote["vote_id"]

	# Overwrite votes to ensure majority DISAGREE (vote should fail)
	vote["votes"].clear()
	for i in range(3):
		vote["votes"][100 + i] = VoteManager.OPTION_AGREE    # 3 agree
	for i in range(10):
		vote["votes"][200 + i] = VoteManager.OPTION_DISAGREE  # 10 disagree

	# Close the vote – should NOT dispatch add_rule
	VoteManager.close_vote(vote_id)

	# Verify status is "rejected"
	var closed_vote: Dictionary = {}
	for cv in VoteManager.closed_votes:
		if cv["vote_id"] == vote_id:
			closed_vote = cv
			break

	var status: String = closed_vote.get("status", "")
	if status != "rejected":
		failures.append("M3-VOT-006: Vote status = '" + status + "', expected 'rejected'")
	else:
		print("  PASS M3-VOT-006: Vote status = 'rejected' when disagree > agree")

	# Verify that add_rule was NOT called → rules count unchanged
	var rules_after: int = ModerationManager.get_rules().size()
	print("  Rules count after: " + str(rules_after))

	if rules_after != rules_before:
		failures.append(
			"M3-VOT-006: Rules count changed after rejected vote: before="
			+ str(rules_before) + " after=" + str(rules_after)
			+ "; result_action should not have been dispatched"
		)
	else:
		print("  PASS M3-VOT-006: Rules count unchanged (" + str(rules_after) + ") – no action executed")

	# Verify the rule text was NOT added
	var found_rule: bool = false
	for rule in ModerationManager.get_rules():
		if rule.get("text", "") == rule_text:
			found_rule = true
			break
	if found_rule:
		failures.append("M3-VOT-006: Rule '" + rule_text + "' was added despite vote rejection")
	else:
		print("  PASS M3-VOT-006: Rule '" + rule_text + "' was NOT added (vote rejected)")


# ─────────────────────────────────────────────────────────────────────────────
# Test 7: Expiration calls close_vote (tallies + determines passed/rejected outcome)
# ─────────────────────────────────────────────────────────────────────────────

func _test_vote_expiration_closes_and_tallies(failures: Array[String]) -> void:
	## Verifies issue #1 and #2: when a vote expires via check_vote_expirations(),
	## close_vote() is called so tally and outcome are determined.
	## The vote ends up in closed_votes with status "passed" or "rejected"
	## (not simply "expired" without an outcome).

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	VoteManager.reset()

	var rule_text: String = "过期投票通过的新规则"
	var rules_before: int = ModerationManager.get_rules().size()

	# Create a vote where NPCs have all agree (10 members with helpful personality → ≥70% agree)
	# Force helpful personality for all members so most votes are AGREE.
	for m in MemberGenerator.members:
		m["personality"] = "helpful"

	var vote: Dictionary = VoteManager.create_vote(
		"过期投票测试",
		["赞成", "反对", "弃权"],
		{"type": "add_rule", "text": rule_text}
	)
	var vote_id: String = vote.get("vote_id", "")

	# Verify vote is still active at this point
	if vote.get("status", "") != "active":
		failures.append("VOT-EXPIRE: Vote should be 'active' immediately after creation, got: " + str(vote.get("status", "")))
		return
	print("  Vote is 'active' after creation: OK")

	if VoteManager.active_votes.is_empty():
		failures.append("VOT-EXPIRE: Vote should be in active_votes before expiry")
		return

	# Force expiration: advance current_day past expire_day
	var orig_day: int = GameState.current_day
	GameState.current_day = vote.get("expire_day", orig_day) + 1

	# Call check_vote_expirations() – should delegate to close_vote() for tally/outcome
	VoteManager.check_vote_expirations()

	# Vote should now be in closed_votes (not active_votes)
	if not VoteManager.active_votes.is_empty():
		var still_active: bool = false
		for v in VoteManager.active_votes:
			if v.get("vote_id", "") == vote_id:
				still_active = true
				break
		if still_active:
			failures.append("VOT-EXPIRE: Vote still in active_votes after check_vote_expirations()")
			return
	print("  Vote removed from active_votes after expiry: OK")

	# Verify it ended up in closed_votes
	var expired_vote: Dictionary = {}
	for cv in VoteManager.closed_votes:
		if cv.get("vote_id", "") == vote_id:
			expired_vote = cv
			break
	if expired_vote.is_empty():
		failures.append("VOT-EXPIRE: Expired vote not found in closed_votes")
		return
	print("  Expired vote found in closed_votes: OK")

	# Verify status is "passed" or "rejected" (NOT just "expired" without tally)
	var final_status: String = expired_vote.get("status", "")
	if final_status not in ["passed", "rejected"]:
		failures.append("VOT-EXPIRE: Expired vote status='" + final_status + "', expected 'passed' or 'rejected' (tally determines outcome)")
		return
	print("  Expired vote has tallied status='" + final_status + "': OK (not just 'expired')")

	# If passed, verify result_action was dispatched (add_rule should have fired)
	if final_status == "passed":
		var rules_after: int = ModerationManager.get_rules().size()
		if rules_after <= rules_before:
			failures.append("VOT-EXPIRE: Vote passed on expiry but add_rule was not called (rules: before=%d, after=%d)" % [rules_before, rules_after])
		else:
			print("  Expiration-passed vote dispatched result_action (add_rule): OK")

	# Restore original day
	GameState.current_day = orig_day

	print("  VOT-EXPIRE: PASS – expiration calls close_vote() with full tally/outcome determination")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== VoteVerifier Results ===")
	if failures.is_empty():
		print("ALL TESTS PASSED")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(1)
