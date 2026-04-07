extends Node

## VoteManager – autoload singleton for the group voting system (M3-vote-system).
##
## Owns:
##   - Active and closed votes (Vote data model)
##   - NPC auto-voting behavior based on personality
##   - Vote result action dispatch
##
## Vote data model:
##   {
##     vote_id:       String,               # stable unique identifier
##     topic:         String,               # human-readable topic/question
##     options:       Array[String],        # voting options (typically ["赞成","反对","弃权"])
##     status:        String,               # "active" | "passed" | "rejected" | "expired"
##     votes:         Dictionary,           # member_id (int) → option_index (int)
##     result_action: Dictionary,           # optional action to dispatch on pass
##     created_day:   int,
##     expire_day:    int                   # day on which the vote auto-expires if not closed
##   }
##
## NPC vote tendencies (over 20+ samples):
##   helpful      → ≥70% agree (option index 0)
##   controversial → ≥50% disagree (option index 1)
##   lurker        → ≥40% abstain (option index 2)
##   supportive    → ≥60% agree (option index 0)
##   disruptive    → ≥60% disagree (option index 1)
##   influencer    → ~50% agree / ~50% disagree (roughly equal split)

signal vote_created(vote: Dictionary)
signal vote_closed(vote: Dictionary)

# ── Votes storage ─────────────────────────────────────────────────────────────
var active_votes: Array[Dictionary] = []
var closed_votes: Array[Dictionary] = []

var _vote_id_counter: int = 0

# Standard option indices
const OPTION_AGREE:    int = 0   # 赞成
const OPTION_DISAGREE: int = 1   # 反对
const OPTION_ABSTAIN:  int = 2   # 弃权

# Default vote expiry duration (days)
const DEFAULT_EXPIRE_DAYS: int = 3

# ─────────────────────────────────────────────────────────────────────────────
# Public API
# ─────────────────────────────────────────────────────────────────────────────

## Create a new vote and trigger NPC auto-voting.
## topic:         question / proposition text
## options:       array of option strings, e.g. ["赞成","反对","弃权"]
## result_action: optional Dictionary with action to execute when vote passes
## Returns the new Vote Dictionary.
func create_vote(topic: String, options: Array, result_action: Dictionary = {}) -> Dictionary:
	_vote_id_counter += 1
	var vote_id: String = "vote_" + str(_vote_id_counter)

	var vote: Dictionary = {
		"vote_id":       vote_id,
		"topic":         topic,
		"options":       options.duplicate(),
		"status":        "active",
		"votes":         {},
		"result_action": result_action.duplicate(true),
		"created_day":   GameState.current_day,
		"expire_day":    GameState.current_day + DEFAULT_EXPIRE_DAYS
	}

	active_votes.append(vote)
	vote_created.emit(vote)

	# Trigger NPC auto-voting immediately so tally can reflect community sentiment.
	_npc_auto_vote(vote)

	return vote

## Cast a single vote for a member on a given vote.
## vote_id:     the target vote's stable ID
## member_id:   the member casting the vote (int)
## option_index: which option index they chose
## Returns true if the vote was recorded, false if invalid or already voted.
func cast_vote(vote_id: String, member_id: int, option_index: int) -> bool:
	var vote: Dictionary = _get_active_vote(vote_id)
	if vote.is_empty():
		return false
	if vote["status"] != "active":
		return false
	if option_index < 0 or option_index >= vote["options"].size():
		return false
	# Allow overwriting: a member can change their vote while it's active.
	vote["votes"][member_id] = option_index
	return true

## Tally a vote and return counts.
## Returns: { agree: int, disagree: int, abstain: int, total: int }
func tally_vote(vote_id: String) -> Dictionary:
	var tally: Dictionary = { "agree": 0, "disagree": 0, "abstain": 0, "total": 0 }
	var vote: Dictionary = _find_vote_any(vote_id)
	if vote.is_empty():
		return tally

	for member_id in vote["votes"]:
		var idx: int = vote["votes"][member_id]
		tally["total"] += 1
		if idx == OPTION_AGREE:
			tally["agree"] += 1
		elif idx == OPTION_DISAGREE:
			tally["disagree"] += 1
		else:
			tally["abstain"] += 1

	return tally

## Close a vote, determine outcome, and dispatch result_action if passed.
## A vote passes when agree > disagree; otherwise it is rejected.
## If total votes == 0, it is rejected.
## Moves the vote from active_votes to closed_votes.
func close_vote(vote_id: String) -> void:
	var vote_idx: int = -1
	for i in range(active_votes.size()):
		if active_votes[i]["vote_id"] == vote_id:
			vote_idx = i
			break

	if vote_idx == -1:
		return  # already closed or not found

	var vote: Dictionary = active_votes[vote_idx]

	# Tally BEFORE removing from active_votes so _find_vote_any can locate it.
	var tally: Dictionary = tally_vote(vote_id)

	active_votes.remove_at(vote_idx)

	# Determine outcome
	if tally["agree"] > tally["disagree"]:
		vote["status"] = "passed"
		# Dispatch result_action if defined
		if not vote["result_action"].is_empty():
			_dispatch_vote_action(vote["result_action"])
	else:
		vote["status"] = "rejected"

	closed_votes.append(vote)
	vote_closed.emit(vote)

## Check for votes that have reached their expire_day and auto-close them.
## Delegates to close_vote() so tally and outcome determination are always performed.
## Called by Game.gd on day advance.
func check_vote_expirations() -> void:
	var expired_ids: Array[String] = []
	for vote in active_votes:
		if vote["expire_day"] <= GameState.current_day:
			expired_ids.append(vote["vote_id"])

	for vote_id in expired_ids:
		# Call close_vote() to perform tally and outcome determination (passed/rejected).
		# After close_vote(), mark the resulting closed entry as "expired" to distinguish
		# time-expired closures from player-initiated closures.
		close_vote(vote_id)
		# Find the entry we just closed and mark it expired.
		for i in range(closed_votes.size() - 1, -1, -1):
			if closed_votes[i]["vote_id"] == vote_id:
				closed_votes[i]["expired"] = true
				break

## Get a currently active vote by ID.  Returns empty dict if not found.
func get_active_vote(vote_id: String) -> Dictionary:
	return _get_active_vote(vote_id)

## Get all currently active votes.
func get_active_votes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for v in active_votes:
		result.append(v.duplicate(true))
	return result

# ─────────────────────────────────────────────────────────────────────────────
# NPC Auto-Voting
# ─────────────────────────────────────────────────────────────────────────────

## Trigger NPC auto-voting for a newly created vote.
## Each active member with a known personality casts a vote based on their type.
func _npc_auto_vote(vote: Dictionary) -> void:
	if not vote.get("options", []).is_empty() == false:
		# Needs at least 3 options for the standard agree/disagree/abstain mapping.
		pass

	var all_members: Array = MemberGenerator.members
	for member in all_members:
		var member_id: int = member.get("id", -1)
		if member_id == -1:
			continue
		var personality: String = member.get("personality", "helpful")
		var option_idx: int = _pick_option_for_personality(personality, vote)
		cast_vote(vote["vote_id"], member_id, option_idx)

## Choose an option index for a given personality type.
## Probabilities are designed so that over 20+ samples:
##   helpful      → ≥70% OPTION_AGREE
##   controversial → ≥50% OPTION_DISAGREE
##   lurker        → ≥40% OPTION_ABSTAIN
##   supportive    → ≥60% OPTION_AGREE
##   disruptive    → ≥60% OPTION_DISAGREE
##   influencer    → ~50% AGREE / ~50% DISAGREE (equal split)
func _pick_option_for_personality(personality: String, vote: Dictionary) -> int:
	var has_abstain: bool = vote["options"].size() >= 3
	var r: float = randf()

	match personality:
		"helpful":
			# 80% agree, 15% disagree, 5% abstain (ensures ≥70% threshold over samples)
			if r < 0.80:
				return OPTION_AGREE
			elif r < 0.95 or not has_abstain:
				return OPTION_DISAGREE
			else:
				return OPTION_ABSTAIN

		"controversial":
			# 15% agree, 70% disagree, 15% abstain
			if r < 0.15:
				return OPTION_AGREE
			elif r < 0.85 or not has_abstain:
				return OPTION_DISAGREE
			else:
				return OPTION_ABSTAIN

		"lurker":
			# 20% agree, 15% disagree, 65% abstain (65% abstain → well above 40%)
			if not has_abstain:
				# No abstain option: split agree/disagree
				return OPTION_AGREE if r < 0.5 else OPTION_DISAGREE
			if r < 0.20:
				return OPTION_AGREE
			elif r < 0.35:
				return OPTION_DISAGREE
			else:
				return OPTION_ABSTAIN

		"supportive":
			# 70% agree, 20% disagree, 10% abstain
			if r < 0.70:
				return OPTION_AGREE
			elif r < 0.90 or not has_abstain:
				return OPTION_DISAGREE
			else:
				return OPTION_ABSTAIN

		"disruptive":
			# 10% agree, 75% disagree, 15% abstain
			if r < 0.10:
				return OPTION_AGREE
			elif r < 0.85 or not has_abstain:
				return OPTION_DISAGREE
			else:
				return OPTION_ABSTAIN

		"influencer":
			# ~50/50 between agree and disagree, no abstain preference
			if r < 0.50:
				return OPTION_AGREE
			else:
				return OPTION_DISAGREE

		_:
			# Unknown personality: default to agree
			return OPTION_AGREE

# ─────────────────────────────────────────────────────────────────────────────
# Vote result action dispatch
# ─────────────────────────────────────────────────────────────────────────────

## Execute the result_action of a passed vote.
## Mirrors the action dispatch layer in Game.gd/_dispatch_action() for the
## subset of actions relevant to vote results.
func _dispatch_vote_action(action: Dictionary) -> void:
	var action_type: String = action.get("type", "")
	match action_type:
		"add_rule":
			var rule_text: String = action.get("text", "")
			if rule_text != "" and ModerationManager.has_method("add_rule"):
				ModerationManager.add_rule(rule_text)

		"edit_rule":
			var rule_id: String = action.get("rule_id", "")
			var new_text: String = action.get("text", "")
			if rule_id != "" and new_text != "" and ModerationManager.has_method("edit_rule"):
				ModerationManager.edit_rule(rule_id, new_text)

		"remove_rule":
			var rule_id: String = action.get("rule_id", "")
			if rule_id != "" and ModerationManager.has_method("remove_rule"):
				ModerationManager.remove_rule(rule_id)

		"temp_ban":
			var member_id: int = action.get("member_id", -1)
			var duration: int = action.get("duration", 3)
			if member_id != -1 and ModerationManager.has_method("apply_temp_ban"):
				ModerationManager.apply_temp_ban(member_id, duration)

		"kick":
			var member_id: int = action.get("member_id", -1)
			if member_id != -1 and ModerationManager.has_method("kick_member"):
				ModerationManager.kick_member(member_id)

		_:
			# Unknown type: logged but not fatal
			if ModerationManager.has_method("moderation_action_logged"):
				pass  # No direct log access; silently ignore unknown types

# ─────────────────────────────────────────────────────────────────────────────
# Internal helpers
# ─────────────────────────────────────────────────────────────────────────────

func _get_active_vote(vote_id: String) -> Dictionary:
	for v in active_votes:
		if v["vote_id"] == vote_id:
			return v
	return {}

func _find_vote_any(vote_id: String) -> Dictionary:
	for v in active_votes:
		if v["vote_id"] == vote_id:
			return v
	for v in closed_votes:
		if v["vote_id"] == vote_id:
			return v
	return {}

# ─────────────────────────────────────────────────────────────────────────────
# Day-advance hook
# ─────────────────────────────────────────────────────────────────────────────

## Called by Game.gd on every logical day advance.
func on_day_advanced() -> void:
	check_vote_expirations()

# ─────────────────────────────────────────────────────────────────────────────
# Persistence
# ─────────────────────────────────────────────────────────────────────────────

func get_save_data() -> Dictionary:
	var av: Array = []
	for v in active_votes:
		av.append(v.duplicate(true))
	var cv: Array = []
	for v in closed_votes:
		cv.append(v.duplicate(true))
	return {
		"active_votes":    av,
		"closed_votes":    cv,
		"vote_id_counter": _vote_id_counter
	}

func load_save_data(data: Dictionary) -> void:
	active_votes.clear()
	for v in data.get("active_votes", []):
		# Ensure votes sub-dictionary is typed correctly (JSON loads ints as ints)
		var vd: Dictionary = v.duplicate(true)
		if not vd.has("votes"):
			vd["votes"] = {}
		active_votes.append(vd)

	closed_votes.clear()
	for v in data.get("closed_votes", []):
		var vd: Dictionary = v.duplicate(true)
		if not vd.has("votes"):
			vd["votes"] = {}
		closed_votes.append(vd)

	_vote_id_counter = data.get("vote_id_counter", 0)

func reset() -> void:
	active_votes.clear()
	closed_votes.clear()
	_vote_id_counter = 0
