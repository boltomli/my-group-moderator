extends Node

## ModerationManager – canonical moderation state for the gameplay session.
##
## Owns:
##   - Timed bans  (VAL-MOD-001)
##   - Kicks       (VAL-MOD-002)
##   - Invite newcomer (VAL-MOD-003)
##   - Open registration window (VAL-MOD-004)
##   - Join-request queue + approval (VAL-MOD-005, VAL-MOD-006)
##   - Mutable group rules (VAL-MOD-007)
##
## Propagates state changes through:
##   - Signals → Game.gd wires these to feed/roster/stats/notifications
##   - MemberGenerator for roster identity
##   - GameState for aggregate stat sync

signal member_banned(member: Dictionary, duration_days: int)
signal member_ban_expired(member: Dictionary)
signal member_kicked(member: Dictionary)
signal newcomer_invited(member: Dictionary)
signal registration_opened(duration_days: int)
signal registration_closed
signal join_request_received(applicant: Dictionary)
signal join_request_approved(applicant: Dictionary)
signal applicant_auto_admitted(applicant: Dictionary)
signal moderation_action_logged(text: String)
signal rules_changed

# ── Timed bans ────────────────────────────────────────────────────────────────
# Each entry: { member_id, member_data, expire_day }
var active_bans: Array[Dictionary] = []

# ── Kicks (permanent removal log) ────────────────────────────────────────────
# Each entry: { member_id, username, day }
var kick_log: Array[Dictionary] = []

# ── Open registration ─────────────────────────────────────────────────────────
# registration_open: true while the window is active
# registration_expire_day: logical day on which registration closes
var registration_open: bool = false
var registration_expire_day: int = 0
const REGISTRATION_DURATION_DAYS: int = 3

# ── Join-request queue ────────────────────────────────────────────────────────
# Each entry: { request_id, applicant (Dictionary), request_day }
# request_id is a stable string so duplicate-prevention works across frames.
var join_requests: Array[Dictionary] = []
var _request_id_counter: int = 0
# admitted_request_ids: set of request_ids that have been approved, so stale
# approval paths cannot admit the same applicant twice.
var admitted_request_ids: Dictionary = {}

func _ready() -> void:
	# Initialize default rules if none exist yet (fresh session).
	if group_rules.is_empty():
		_init_default_rules()

# ─────────────────────────────────────────────────────────────────────────────
# Temp ban
# ─────────────────────────────────────────────────────────────────────────────

## Apply a temporary ban to a member.
## Immediately removes them from the active roster; schedules restoration.
## Returns true if the ban was applied, false if the member is not found.
func apply_temp_ban(member_id: int, duration_days: int) -> bool:
	# Guard: member must be active
	var member: Dictionary = MemberGenerator.get_member(member_id)
	if member.is_empty():
		return false

	# Guard: do not double-ban an already-banned member
	for ban in active_bans:
		if ban["member_id"] == member_id:
			return false

	var expire_day: int = GameState.current_day + duration_days
	active_bans.append({
		"member_id": member_id,
		"member_data": member.duplicate(true),
		"expire_day": expire_day
	})

	# Remove from active roster immediately
	MemberGenerator.remove_member(member_id)
	# Sync aggregate count
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()

	member_banned.emit(member, duration_days)
	moderation_action_logged.emit(
		"🔇 " + member.get("username", "成员") + " 被临时封禁 " + str(duration_days) + " 天"
	)
	return true

## Called on day advance to check if any temp bans have expired.
## Restores members whose ban window has passed.
func check_ban_expirations() -> void:
	var expired: Array[Dictionary] = []
	for ban in active_bans:
		if ban["expire_day"] <= GameState.current_day:
			expired.append(ban)

	for ban in expired:
		active_bans.erase(ban)
		var restored_member: Dictionary = ban["member_data"]
		# Re-add with the original identity preserved
		MemberGenerator.members.append(restored_member)
		if restored_member.get("id", -1) not in MemberGenerator._member_id_pool:
			MemberGenerator._member_id_pool.append(restored_member["id"])
		# Keep next_member_id consistent
		MemberGenerator.next_member_id = max(
			MemberGenerator.next_member_id,
			restored_member.get("id", 0) + 1
		)
		GameState.member_count = MemberGenerator.get_member_count()
		GameState.stats_changed.emit()
		member_ban_expired.emit(restored_member)
		moderation_action_logged.emit(
			"🔓 " + restored_member.get("username", "成员") + " 封禁已解除，已恢复"
		)

## Returns remaining ban days for a member, or -1 if not banned.
func get_ban_remaining_days(member_id: int) -> int:
	for ban in active_bans:
		if ban["member_id"] == member_id:
			return ban["expire_day"] - GameState.current_day
	return -1

## Returns true if the given member_id is currently banned.
func is_banned(member_id: int) -> bool:
	for ban in active_bans:
		if ban["member_id"] == member_id:
			return true
	return false

# ─────────────────────────────────────────────────────────────────────────────
# Kick (permanent removal)
# ─────────────────────────────────────────────────────────────────────────────

## Kick a member permanently.  No timed return.
## Returns true if kick was applied.
func kick_member(member_id: int) -> bool:
	var member: Dictionary = MemberGenerator.get_member(member_id)
	if member.is_empty():
		return false

	MemberGenerator.remove_member(member_id)
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()

	kick_log.append({
		"member_id": member_id,
		"username": member.get("username", "成员"),
		"day": GameState.current_day
	})
	member_kicked.emit(member)
	moderation_action_logged.emit(
		"🚫 " + member.get("username", "成员") + " 已被踢出群组（永久）"
	)
	return true

# ─────────────────────────────────────────────────────────────────────────────
# Invite newcomer
# ─────────────────────────────────────────────────────────────────────────────

## Invite a brand-new participant with a unique stable identity.
## Applies an immediate gameplay-stat effect (activity +3, morale +2) alongside
## roster and member-count updates, exactly once per invite action.
## Returns the new member Dictionary on success.
func invite_newcomer() -> Dictionary:
	var new_member: Dictionary = MemberGenerator.add_member()
	GameState.member_count = MemberGenerator.get_member_count()
	# Immediate stat effect: a new invitation boosts group activity and morale.
	# Clamped by GameState.modify_stat; fires exactly once per call.
	GameState.modify_stat("activity", 3)
	GameState.modify_stat("morale", 2)

	newcomer_invited.emit(new_member)
	moderation_action_logged.emit(
		"🎉 邀请新成员：" + new_member.get("username", "新人") + "（活跃+3，士气+2）"
	)
	return new_member

# ─────────────────────────────────────────────────────────────────────────────
# Open registration (limited-time)
# ─────────────────────────────────────────────────────────────────────────────

## Open registration for REGISTRATION_DURATION_DAYS logical days.
## Automatically admits join requests while open.
func open_registration() -> void:
	registration_open = true
	registration_expire_day = GameState.current_day + REGISTRATION_DURATION_DAYS
	registration_opened.emit(REGISTRATION_DURATION_DAYS)
	moderation_action_logged.emit(
		"📢 开放注册！持续 " + str(REGISTRATION_DURATION_DAYS) + " 天（截止第 "
		+ str(registration_expire_day) + " 天）"
	)

## Returns days remaining in the open-registration window (0 if not open).
func get_registration_remaining_days() -> int:
	if not registration_open:
		return 0
	return max(0, registration_expire_day - GameState.current_day)

## Check whether registration should close on this day advance.
func check_registration_expiry() -> void:
	if registration_open and registration_expire_day <= GameState.current_day:
		registration_open = false
		registration_closed.emit()
		moderation_action_logged.emit("🔒 开放注册已结束")

# ─────────────────────────────────────────────────────────────────────────────
# Join requests
# ─────────────────────────────────────────────────────────────────────────────

## Simulate a new join request arriving (called by Game.gd or event triggers).
## Applicant is generated with a unique identity.
##
## Admission routing:
##   - If registration_open is true: applicant is auto-admitted immediately
##     (added to the active roster, member_joined fired, applicant_auto_admitted emitted).
##     Returns a Dictionary with the applicant and "auto_admitted": true.
##   - If registration_open is false: applicant enters the pending join-request
##     queue for manual approval (existing flow).
##
## In both cases duplicate-protection and visible feedback are preserved.
func add_join_request() -> Dictionary:
	# Generate an applicant with a unique identity.
	var applicant: Dictionary = MemberGenerator.generate_member()

	_request_id_counter += 1
	var request_id: String = "req_" + str(_request_id_counter)

	# ── Open-registration fast-path: auto-admit while window is active ────────
	if registration_open:
		# Mark as admitted immediately (duplicate-prevention parity).
		admitted_request_ids[request_id] = true

		# Add applicant to the active roster with their stable identity.
		MemberGenerator.members.append(applicant)
		if applicant.get("id", -1) not in MemberGenerator._member_id_pool:
			MemberGenerator._member_id_pool.append(applicant["id"])
		MemberGenerator.next_member_id = max(
			MemberGenerator.next_member_id,
			applicant.get("id", 0) + 1
		)
		# Emit the join signal so the UI roster/feed react.
		MemberGenerator.member_joined.emit(applicant)

		GameState.member_count = MemberGenerator.get_member_count()
		GameState.stats_changed.emit()

		applicant_auto_admitted.emit(applicant)
		moderation_action_logged.emit(
			"🚀 开放注册：" + applicant.get("username", "申请人") + " 已自动加入"
		)
		return {
			"request_id": request_id,
			"applicant": applicant,
			"request_day": GameState.current_day,
			"auto_admitted": true
		}

	# ── Closed-registration path: queue for manual approval ──────────────────
	var request: Dictionary = {
		"request_id": request_id,
		"applicant": applicant,
		"request_day": GameState.current_day,
		"auto_admitted": false
	}
	join_requests.append(request)

	join_request_received.emit(applicant)
	moderation_action_logged.emit(
		"📩 收到加入申请：" + applicant.get("username", "申请人")
	)
	return request

## Approve a pending join request by request_id.
## Admits the applicant exactly once; stale calls after approval are no-ops.
## Returns true if admitted, false if already admitted or not found.
func approve_join_request(request_id: String) -> bool:
	# Duplicate-prevention: already admitted?
	if request_id in admitted_request_ids:
		return false

	# Find the pending request
	var found_idx: int = -1
	var found_request: Dictionary = {}
	for i in range(join_requests.size()):
		if join_requests[i]["request_id"] == request_id:
			found_idx = i
			found_request = join_requests[i]
			break

	if found_idx == -1:
		return false

	# Remove from queue
	join_requests.remove_at(found_idx)

	# Mark as admitted (duplicate prevention)
	admitted_request_ids[request_id] = true

	# Add applicant to the active roster with their stable identity
	var applicant: Dictionary = found_request["applicant"]
	MemberGenerator.members.append(applicant)
	if applicant.get("id", -1) not in MemberGenerator._member_id_pool:
		MemberGenerator._member_id_pool.append(applicant["id"])
	MemberGenerator.next_member_id = max(
		MemberGenerator.next_member_id,
		applicant.get("id", 0) + 1
	)
	# Emit the join signal so UI reacts
	MemberGenerator.member_joined.emit(applicant)

	GameState.member_count = MemberGenerator.get_member_count()
	# Immediate stat effect: approving a join request signals healthy group
	# engagement – boost activity and morale, exactly once per approval.
	GameState.modify_stat("activity", 3)
	GameState.modify_stat("morale", 2)

	join_request_approved.emit(applicant)
	moderation_action_logged.emit(
		"✅ 已批准加入：" + applicant.get("username", "申请人") + "（活跃+3，士气+2）"
	)
	return true

## Returns true if the given request_id is already admitted (stale path guard).
func is_request_admitted(request_id: String) -> bool:
	return request_id in admitted_request_ids

# ─────────────────────────────────────────────────────────────────────────────
# Mutable group rules (VAL-MOD-007)
# ─────────────────────────────────────────────────────────────────────────────
# Each entry: { rule_id: String, text: String }
# rule_id is a stable identifier so edits and removals are unambiguous.

# Default rules shown at new-game start.
const DEFAULT_RULES: Array = [
	"禁止广告",
	"禁止攻击他人",
	"尊重所有成员"
]

var group_rules: Array[Dictionary] = []
var _rule_id_counter: int = 0

## Initialize default rules.  Called from reset() and on first ready.
func _init_default_rules() -> void:
	group_rules.clear()
	for text in DEFAULT_RULES:
		_rule_id_counter += 1
		group_rules.append({
			"rule_id": "rule_" + str(_rule_id_counter),
			"text": text
		})

## Add a new rule. Returns the new rule Dictionary.
func add_rule(text: String) -> Dictionary:
	_rule_id_counter += 1
	var rule: Dictionary = {
		"rule_id": "rule_" + str(_rule_id_counter),
		"text": text.strip_edges()
	}
	group_rules.append(rule)
	rules_changed.emit()
	moderation_action_logged.emit("📋 新增群规：" + rule["text"])
	return rule

## Edit an existing rule by rule_id. Returns true if found and updated.
func edit_rule(rule_id: String, new_text: String) -> bool:
	for i in range(group_rules.size()):
		if group_rules[i]["rule_id"] == rule_id:
			var old_text: String = group_rules[i]["text"]
			group_rules[i]["text"] = new_text.strip_edges()
			rules_changed.emit()
			moderation_action_logged.emit(
				"✏ 修改群规：" + old_text + " → " + new_text.strip_edges()
			)
			return true
	return false

## Remove a rule by rule_id. Returns true if found and removed.
func remove_rule(rule_id: String) -> bool:
	for i in range(group_rules.size()):
		if group_rules[i]["rule_id"] == rule_id:
			var removed_text: String = group_rules[i]["text"]
			group_rules.remove_at(i)
			rules_changed.emit()
			moderation_action_logged.emit("🗑 删除群规：" + removed_text)
			return true
	return false

## Returns a copy of the current rules list (safe for iteration and display).
func get_rules() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for r in group_rules:
		result.append(r.duplicate())
	return result

# ─────────────────────────────────────────────────────────────────────────────
# Day-advance hooks (called by Game.gd after GameState.day_advanced)
# ─────────────────────────────────────────────────────────────────────────────

## Called every logical day advance to process timed moderation state.
func on_day_advanced() -> void:
	check_ban_expirations()
	check_registration_expiry()

# ─────────────────────────────────────────────────────────────────────────────
# Persistence
# ─────────────────────────────────────────────────────────────────────────────

func get_save_data() -> Dictionary:
	var admitted_list: Array = admitted_request_ids.keys()
	# Serialize rules as plain Array for JSON round-trip safety.
	var rules_list: Array = []
	for r in group_rules:
		rules_list.append({ "rule_id": r["rule_id"], "text": r["text"] })
	return {
		"active_bans": active_bans.duplicate(true),
		"kick_log": kick_log.duplicate(true),
		"registration_open": registration_open,
		"registration_expire_day": registration_expire_day,
		"join_requests": join_requests.duplicate(true),
		"request_id_counter": _request_id_counter,
		"admitted_request_ids": admitted_list,
		"group_rules": rules_list,
		"rule_id_counter": _rule_id_counter
	}

func load_save_data(data: Dictionary) -> void:
	active_bans.clear()
	for b in data.get("active_bans", []):
		active_bans.append(b)

	kick_log.clear()
	for k in data.get("kick_log", []):
		kick_log.append(k)

	registration_open = data.get("registration_open", false)
	registration_expire_day = data.get("registration_expire_day", 0)

	join_requests.clear()
	for jr in data.get("join_requests", []):
		join_requests.append(jr)

	_request_id_counter = data.get("request_id_counter", 0)

	admitted_request_ids.clear()
	for rid in data.get("admitted_request_ids", []):
		admitted_request_ids[rid] = true

	# Restore rules; fall back to defaults for legacy saves that lack the field.
	var raw_rules: Array = data.get("group_rules", [])
	group_rules.clear()
	if raw_rules.is_empty():
		_init_default_rules()
	else:
		_rule_id_counter = data.get("rule_id_counter", 0)
		for r in raw_rules:
			group_rules.append({
				"rule_id": r.get("rule_id", "rule_legacy"),
				"text": r.get("text", "")
			})

func reset() -> void:
	active_bans.clear()
	kick_log.clear()
	registration_open = false
	registration_expire_day = 0
	join_requests.clear()
	_request_id_counter = 0
	admitted_request_ids.clear()
	# Reset rules to defaults on fresh session start.
	_rule_id_counter = 0
	_init_default_rules()
