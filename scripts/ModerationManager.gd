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
##   - Observer/read-only admission state (VAL-MOD-008)
##   - Publicity/promotion-driven application surge (VAL-MOD-009)
##
## Propagates state changes through:
##   - Signals → Game.gd wires these to feed/roster/stats/notifications
##   - MemberGenerator for roster identity
##   - GameState for aggregate stat sync

signal member_banned(member: Dictionary, duration_days: int)
signal member_permanently_banned(member: Dictionary)
signal member_ban_expired(member: Dictionary)
signal member_kicked(member: Dictionary)
signal newcomer_invited(member: Dictionary)
signal registration_opened(duration_days: int)
signal registration_closed
signal join_request_received(applicant: Dictionary)
signal join_request_approved(applicant: Dictionary)
signal applicant_auto_admitted(applicant: Dictionary)
signal observer_admitted(member: Dictionary)
signal observer_promoted(member: Dictionary)
signal publicity_surge(new_request_count: int)
signal moderation_action_logged(text: String)
signal rules_changed
signal global_mute_started(duration_days: int)
signal global_mute_ended
signal admin_appointed(member: Dictionary)
signal admin_revoked(member: Dictionary)
signal admin_action_taken(admin_member: Dictionary, action_text: String)
signal message_pinned(pin_entry: Dictionary)
signal message_unpinned(pin_id: String)
## Emitted when an admin NPC action is taken, with full metadata for override support.
## action_type: "short_ban" | "approve_request" | "reject_request" | "pin_message"
## target_member_id: the member affected (-1 if not applicable)
## entry_id: unique string ID for this log entry (used to identify the entry to override)
signal admin_action_taken_with_meta(admin_member: Dictionary, action_text: String, action_type: String, target_member_id: int, entry_id: String)
## Emitted when the player (owner) overrides an admin NPC action.
signal admin_action_overridden(override_text: String)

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

# ── Observer/read-only members (VAL-MOD-008) ──────────────────────────────────
# Newcomers admitted via open-registration direct-admit path enter as observers:
# they are in the active roster but cannot create normal posting activity.
# Each entry: { member_id, username, admitted_day, promote_day }
# promote_day: the first logical day on which the observer becomes a full poster.
var observer_members: Array[Dictionary] = []
const OBSERVER_DURATION_DAYS: int = 2  # days of observation before full membership

# ── Publicity/promotion-driven application surge (VAL-MOD-009) ───────────────
# When a publicity or promotion event fires, it adds a surge of pending join
# requests rather than (or in addition to) direct admits.
# surge_pending_count: tracks how many requests arrived from the latest surge,
# for reporting/UI purposes. Resets on each new surge.
var surge_pending_count: int = 0
const PUBLICITY_SURGE_MIN: int = 3   # min new requests added by a surge
const PUBLICITY_SURGE_MAX: int = 7   # max new requests added by a surge

# ── Global mute (M2-MUT) ──────────────────────────────────────────────────────
# global_mute_active: true while a group-wide mute is in effect.
# global_mute_expire_day: the first logical day on which the mute is no longer active.
# During mute, feed suppresses member chat bubbles (only system messages shown),
# and activity decays at an accelerated rate (-5/day on top of normal -2/day).
var global_mute_active: bool = false
var global_mute_expire_day: int = 0
# Extra activity decay per day during global mute (stacked on top of GameState's normal -2/day).
const GLOBAL_MUTE_ACTIVITY_DECAY: int = 5

# ── NPC Admin system (M3-npc-admin) ──────────────────────────────────────────
# admin_members: list of members appointed as admins.
# Each entry: { member_id: int, appointed_day: int }
var admin_members: Array[Dictionary] = []

# Admin permissions: the fixed set of actions any admin NPC may perform.
const ADMIN_PERMISSIONS: Array = ["short_ban", "approve_request", "reject_request", "pin_message"]

# Actions admins are explicitly FORBIDDEN from (enforced in autonomous logic).
const ADMIN_FORBIDDEN_ACTIONS: Array = ["kick_permanent", "modify_rules", "demote_admin"]

# ── Pinned messages (M3-pin-messages) ─────────────────────────────────────────
# pinned_messages: list of pinned feed messages.
# Each entry: { pin_id: String, text: String, source_feed_id: String,
#               pinned_by: String, pinned_day: int }
var pinned_messages: Array[Dictionary] = []
var _pin_id_counter: int = 0

# ── Override support (M3-override) ────────────────────────────────────────────
# Unique ID counter for admin log entries, used to identify which entry to override.
var _admin_log_entry_id_counter: int = 0
# override_log: list of player override records for dual audit trail.
# Each entry: { entry_id: String, admin_name: String, action_type: String,
#               target_member_id: int, override_day: int, override_text: String }
var override_log: Array[Dictionary] = []
# _admin_pin_registry: maps admin log entry_id → pin_id for "pin_message" admin actions.
# Allows override_admin_action("pin_message") to unpin the SPECIFIC pin tied to this entry.
var _admin_pin_registry: Dictionary = {}  # entry_id (String) → pin_id (String)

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
	# Remove observer record if this member was in observer state
	_remove_observer_record(member_id)
	# Sync aggregate count
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()

	member_banned.emit(member, duration_days)
	moderation_action_logged.emit(
		"🔇 " + member.get("username", "成员") + " 被临时封禁 " + str(duration_days) + " 天"
	)
	return true

## Apply a permanent ban to a member.
## Immediately removes them from the active roster; NEVER auto-restored.
## The ban entry is marked with permanent=true and has no expire_day.
## Returns true if the ban was applied, false if the member is not found.
func apply_permanent_ban(member_id: int) -> bool:
	# Guard: member must be active
	var member: Dictionary = MemberGenerator.get_member(member_id)
	if member.is_empty():
		return false

	# Guard: do not double-ban an already-banned member
	for ban in active_bans:
		if ban["member_id"] == member_id:
			return false

	active_bans.append({
		"member_id": member_id,
		"member_data": member.duplicate(true),
		"expire_day": -1,       # sentinel: no expiry
		"permanent": true
	})

	# Remove from active roster immediately
	MemberGenerator.remove_member(member_id)
	# Remove observer record if this member was in observer state
	_remove_observer_record(member_id)
	# Sync aggregate count
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()

	member_permanently_banned.emit(member)
	moderation_action_logged.emit(
		"⛔ " + member.get("username", "成员") + " 被永久封禁"
	)
	return true

## Called on day advance to check if any temp bans have expired.
## Restores members whose ban window has passed.
## Permanent bans (permanent=true) are never auto-restored.
func check_ban_expirations() -> void:
	var expired: Array[Dictionary] = []
	for ban in active_bans:
		# Skip permanent bans – they never auto-expire.
		if ban.get("permanent", false):
			continue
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
## For permanent bans, returns 9999 (a large sentinel distinct from -1 = "not banned").
func get_ban_remaining_days(member_id: int) -> int:
	for ban in active_bans:
		if ban["member_id"] == member_id:
			if ban.get("permanent", false):
				return 9999  # Permanent ban: large distinct value, not -1 (which means "not banned")
			return ban["expire_day"] - GameState.current_day
	return -1

## Returns true if the given member_id is currently banned.
## Handles both timed bans (expire_day > 0) and permanent bans (permanent=true).
func is_banned(member_id: int) -> bool:
	for ban in active_bans:
		if ban["member_id"] == member_id:
			return true  # Both permanent and timed bans are "banned"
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
	# Remove observer record if this member was in observer state
	_remove_observer_record(member_id)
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

		# ── Observer admission: newcomer enters as observer/read-only ─────────
		# They are in the roster but cannot immediately create posting activity.
		# They will be promoted to full member after OBSERVER_DURATION_DAYS days.
		var promote_day: int = GameState.current_day + OBSERVER_DURATION_DAYS
		observer_members.append({
			"member_id": applicant.get("id", -1),
			"username": applicant.get("username", "新人"),
			"admitted_day": GameState.current_day,
			"promote_day": promote_day
		})

		applicant_auto_admitted.emit(applicant)
		observer_admitted.emit(applicant)
		moderation_action_logged.emit(
			"👁 开放注册：" + applicant.get("username", "申请人") + " 已加入（观察期 " + str(OBSERVER_DURATION_DAYS) + " 天，第 " + str(promote_day) + " 天后可发帖）"
		)
		return {
			"request_id": request_id,
			"applicant": applicant,
			"request_day": GameState.current_day,
			"auto_admitted": true,
			"observer": true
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

## Reject and remove a pending join request by request_id.
## Returns true when a pending request was found and removed.
func reject_join_request(request_id: String) -> bool:
	for i in range(join_requests.size()):
		if join_requests[i]["request_id"] == request_id:
			var applicant: Dictionary = join_requests[i].get("applicant", {})
			join_requests.remove_at(i)
			moderation_action_logged.emit("❌ 已拒绝加入申请：" + applicant.get("username", "申请人"))
			return true
	return false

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
# Observer/read-only admission (VAL-MOD-008)
# ─────────────────────────────────────────────────────────────────────────────

## Returns true if the given member_id is currently in observer/read-only state.
## Observers are in the active roster but cannot create normal posting activity.
func is_observer(member_id: int) -> bool:
	for obs in observer_members:
		if obs["member_id"] == member_id:
			return true
	return false

## Returns remaining observer days for a member, or -1 if not an observer.
func get_observer_remaining_days(member_id: int) -> int:
	for obs in observer_members:
		if obs["member_id"] == member_id:
			return max(0, obs["promote_day"] - GameState.current_day)
	return -1

## Called on day advance to promote observers whose observation period has ended.
func check_observer_promotions() -> void:
	var promoted: Array[Dictionary] = []
	for obs in observer_members:
		if obs["promote_day"] <= GameState.current_day:
			promoted.append(obs)

	for obs in promoted:
		observer_members.erase(obs)
		var member: Dictionary = MemberGenerator.get_member(obs["member_id"])
		observer_promoted.emit(member if not member.is_empty() else obs)
		moderation_action_logged.emit(
			"🎓 " + obs.get("username", "成员") + " 观察期结束，已升为正式成员"
		)

## Remove observer record if a member leaves (ban/kick/departure).
## Called internally to keep observer list consistent with roster.
func _remove_observer_record(member_id: int) -> void:
	for i in range(observer_members.size()):
		if observer_members[i]["member_id"] == member_id:
			observer_members.remove_at(i)
			return

# ─────────────────────────────────────────────────────────────────────────────
# Publicity/promotion-driven application surge (VAL-MOD-009)
# ─────────────────────────────────────────────────────────────────────────────

## Trigger a publicity surge: adds PUBLICITY_SURGE_MIN..PUBLICITY_SURGE_MAX
## new pending join requests, simulating visible inflow from a promotion event.
## The surge requests go into the regular join_requests queue for manual approval
## (the surge path keeps registration_open semantics separate from direct admits).
## Returns the count of new requests added.
func trigger_publicity_surge() -> int:
	var count: int = randi_range(PUBLICITY_SURGE_MIN, PUBLICITY_SURGE_MAX)
	surge_pending_count = count
	for _i in range(count):
		_request_id_counter += 1
		var request_id: String = "req_" + str(_request_id_counter)
		var applicant: Dictionary = MemberGenerator.generate_member()
		var request: Dictionary = {
			"request_id": request_id,
			"applicant": applicant,
			"request_day": GameState.current_day,
			"auto_admitted": false,
			"surge_origin": true   # marks this as publicity-surge origin
		}
		join_requests.append(request)
		join_request_received.emit(applicant)

	moderation_action_logged.emit(
		"📣 宣传推广效果显现：新增 " + str(count) + " 条入群申请！"
	)
	publicity_surge.emit(count)
	return count

# ─────────────────────────────────────────────────────────────────────────────
# Global mute (M2-MUT-001 … M2-MUT-004)
# ─────────────────────────────────────────────────────────────────────────────

## Apply a group-wide mute for duration_days logical days.
## During mute: feed suppresses member chat bubbles, activity decays faster.
## Calling this while a mute is already active resets/extends the expire day.
func apply_global_mute(duration_days: int) -> void:
	global_mute_active = true
	global_mute_expire_day = GameState.current_day + duration_days
	global_mute_started.emit(duration_days)
	moderation_action_logged.emit(
		"🔇 全员禁言 " + str(duration_days) + " 天（截止第 " + str(global_mute_expire_day) + " 天）"
	)

## Returns true while the global mute is active.
func is_global_mute_active() -> bool:
	return global_mute_active

## Check whether the global mute has expired on this day advance.
## Called from on_day_advanced(); emits global_mute_ended when mute lifts.
func check_global_mute_expiry() -> void:
	if global_mute_active and global_mute_expire_day <= GameState.current_day:
		global_mute_active = false
		global_mute_expire_day = 0
		global_mute_ended.emit()
		moderation_action_logged.emit("🔊 全员禁言已解除，群聊恢复正常")

# ─────────────────────────────────────────────────────────────────────────────
# NPC Admin system (M3-npc-admin)
# ─────────────────────────────────────────────────────────────────────────────

## Appoint an NPC member as admin.
## Returns true if appointed, false if member not found or already admin.
func appoint_admin(member_id: int) -> bool:
	var member: Dictionary = MemberGenerator.get_member(member_id)
	if member.is_empty():
		return false
	# Already an admin?
	if is_admin(member_id):
		return false
	admin_members.append({
		"member_id": member_id,
		"appointed_day": GameState.current_day
	})
	admin_appointed.emit(member)
	moderation_action_logged.emit(
		"🛡 " + member.get("username", "成员") + " 已被任命为管理员"
	)
	return true

## Revoke admin status from an NPC member.
## Returns true if revoked, false if not an admin.
func revoke_admin(member_id: int) -> bool:
	for i in range(admin_members.size()):
		if admin_members[i]["member_id"] == member_id:
			admin_members.remove_at(i)
			var member: Dictionary = MemberGenerator.get_member(member_id)
			admin_revoked.emit(member if not member.is_empty() else {"id": member_id})
			var username: String = member.get("username", "成员") if not member.is_empty() else "成员"
			moderation_action_logged.emit(
				"🚫 " + username + " 的管理员权限已被撤销"
			)
			return true
	return false

## Returns true if the given member is currently an admin.
func is_admin(member_id: int) -> bool:
	for entry in admin_members:
		if entry["member_id"] == member_id:
			return true
	return false

## Returns the fixed admin permissions array.
func get_admin_permissions() -> Array:
	return ADMIN_PERMISSIONS.duplicate()

## Autonomous admin NPC actions – called each day from on_day_advanced().
## Each admin NPC has a personality-based probability to execute one allowed action.
## Results are logged with 🛡 [管理员:name] prefix.
func _process_admin_autonomous_actions() -> void:
	# Snapshot current admin list to avoid mutation-during-iteration issues.
	var current_admins: Array[Dictionary] = []
	for entry in admin_members:
		current_admins.append(entry.duplicate())

	for entry in current_admins:
		var admin_id: int = entry["member_id"]
		var admin_member: Dictionary = MemberGenerator.get_member(admin_id)
		if admin_member.is_empty():
			continue  # Admin may have left

		var personality: String = admin_member.get("personality", "helpful")
		var admin_name: String = admin_member.get("username", "管理员")

		# Decide if this admin acts today (probability by personality).
		var act_prob: float = _admin_act_probability(personality)
		if randf() >= act_prob:
			continue  # This admin is idle today

		# Select an action based on personality preference.
		var action: String = _admin_select_action(personality)

		# Execute and log with admin-origin marker.
		var action_text: String = ""
		var affected_member_id: int = -1
		var metadata: Dictionary = {}  # Extra metadata for post-action registration (e.g., pin_id)
		match action:
			"short_ban":
				# Pick a random non-admin active member to ban for 1 day.
				var target: Dictionary = _pick_non_admin_member(admin_id)
				if not target.is_empty():
					affected_member_id = target.get("id", -1)
					var target_name: String = target.get("username", "成员")
					apply_temp_ban(affected_member_id, 1)
					action_text = "🛡 [管理员:" + admin_name + "] 封禁了" + target_name + "（1天）"
			"approve_request":
				# Approve the first pending join request if any exist.
				if not join_requests.is_empty():
					var req: Dictionary = join_requests[0]
					var req_id: String = req.get("request_id", "")
					var applicant: Dictionary = req.get("applicant", {})
					affected_member_id = applicant.get("id", -1)
					approve_join_request(req_id)
					action_text = "🛡 [管理员:" + admin_name + "] 批准了" + applicant.get("username", "申请人") + "的加入申请"
			"reject_request":
				# Reject (remove from queue) the first pending join request if any.
				if not join_requests.is_empty():
					var req: Dictionary = join_requests[0]
					var applicant: Dictionary = req.get("applicant", {})
					affected_member_id = applicant.get("id", -1)
					join_requests.remove_at(0)
					action_text = "🛡 [管理员:" + admin_name + "] 拒绝了" + applicant.get("username", "申请人") + "的加入申请"
					# Store rejected applicant data for override support (issue #8).
					# Will be stored in _admin_pin_registry under the entry_id (using "rejected_applicant" key).
					metadata["rejected_applicant"] = applicant.duplicate(true)
			"pin_message":
				# Pin a synthetic feed message representing an admin announcement.
				# Include _pin_id_counter (pre-incremented by pin_message()) and timestamp
				# to ensure unique source_feed_id values, avoiding collisions when the same
				# admin pins multiple times in the same day.
				var pin_text: String = "📢 管理员公告（来自" + admin_name + "）"
				# Use a temporary counter preview: _pin_id_counter+1 since pin_message increments it.
				var next_pin_seq: int = _pin_id_counter + 1
				var unique_feed_id: String = "admin_pin_day" + str(GameState.current_day) + "_adm" + str(admin_id) + "_pin" + str(next_pin_seq)
				pin_message(unique_feed_id, admin_name, pin_text)
				# Capture the pin_id that was just assigned (_pin_id_counter was incremented inside pin_message).
				var resulting_pin_id: String = "pin_" + str(_pin_id_counter)
				affected_member_id = -1
				action_text = "🛡 [管理员:" + admin_name + "] 置顶了一条消息"
				# Store temporarily; will be registered in _admin_pin_registry after entry_id is known.
				# Use a sentinel in metadata to pass pin_id forward.
				metadata["pin_id"] = resulting_pin_id

		if action_text != "":
			# Generate a unique entry ID for override support.
			_admin_log_entry_id_counter += 1
			var entry_id: String = "adm_entry_" + str(_admin_log_entry_id_counter)
			# If this was a pin_message action, register the pin_id for targeted override.
			if metadata.get("pin_id", "") != "":
				_admin_pin_registry[entry_id] = metadata["pin_id"]
			# If this was a reject_request action, store rejected applicant data for override.
			if not metadata.get("rejected_applicant", {}).is_empty():
				_admin_pin_registry[entry_id + "_rejected"] = metadata["rejected_applicant"].duplicate(true)
			# Emit admin_action_taken_with_meta BEFORE moderation_action_logged
			# so Game.gd can attach admin-origin metadata before the log entry is rendered.
			admin_action_taken_with_meta.emit(admin_member, action_text, action, affected_member_id, entry_id)
			admin_action_taken.emit(admin_member, action_text)
			moderation_action_logged.emit(action_text)

# ─────────────────────────────────────────────────────────────────────────────
# Pinned messages (M3-pin-messages)
# ─────────────────────────────────────────────────────────────────────────────

## Pin a feed message identified by feed_id.
## pinned_by: display name of who pinned (player = "群主", or admin username).
## text: the message text to display in the pinned area.
## Returns true if pinned successfully.
func pin_message(feed_id: String, pinned_by: String, text: String = "") -> bool:
	if feed_id.is_empty():
		return false
	_pin_id_counter += 1
	var pin_id: String = "pin_" + str(_pin_id_counter)
	var pin_entry: Dictionary = {
		"pin_id": pin_id,
		"text": text,
		"source_feed_id": feed_id,
		"pinned_by": pinned_by,
		"pinned_day": GameState.current_day
	}
	pinned_messages.append(pin_entry)
	message_pinned.emit(pin_entry)
	moderation_action_logged.emit(
		"📌 " + pinned_by + " 置顶了一条消息"
	)
	return true

## Unpin a message by its pin_id.
## Returns true if the pin was found and removed.
func unpin_message(pin_id: String) -> bool:
	for i in range(pinned_messages.size()):
		if pinned_messages[i]["pin_id"] == pin_id:
			pinned_messages.remove_at(i)
			message_unpinned.emit(pin_id)
			moderation_action_logged.emit("📌 取消置顶 (ID: " + pin_id + ")")
			return true
	return false

## Returns a copy of the current pinned messages list.
func get_pinned_messages() -> Array:
	var result: Array = []
	for p in pinned_messages:
		result.append(p.duplicate())
	return result

## Probability that an admin acts autonomously on a given day, by personality.
func _admin_act_probability(personality: String) -> float:
	match personality:
		"helpful":     return 0.40   # Actively manages
		"supportive":  return 0.35
		"disruptive":  return 0.45   # More eager to ban
		"controversial": return 0.30
		"influencer":  return 0.25
		"lurker":      return 0.10   # Rarely acts
		_:             return 0.25

## Choose an admin action based on personality preference.
func _admin_select_action(personality: String) -> String:
	var r: float = randf()
	match personality:
		"helpful", "supportive":
			# Prefer approving requests
			if r < 0.50:
				return "approve_request"
			elif r < 0.70:
				return "pin_message"
			elif r < 0.85:
				return "reject_request"
			else:
				return "short_ban"
		"disruptive":
			# Prefer banning
			if r < 0.50:
				return "short_ban"
			elif r < 0.70:
				return "reject_request"
			elif r < 0.85:
				return "approve_request"
			else:
				return "pin_message"
		"controversial":
			# Mixed behavior
			if r < 0.35:
				return "short_ban"
			elif r < 0.60:
				return "reject_request"
			elif r < 0.80:
				return "approve_request"
			else:
				return "pin_message"
		_:
			# Default: equal distribution
			if r < 0.25:
				return "short_ban"
			elif r < 0.50:
				return "approve_request"
			elif r < 0.75:
				return "reject_request"
			else:
				return "pin_message"

## Pick a random active member who is not the given admin_id and not an admin.
func _pick_non_admin_member(exclude_admin_id: int) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for m in MemberGenerator.members:
		var mid: int = m.get("id", -1)
		if mid != exclude_admin_id and not is_admin(mid):
			candidates.append(m)
	if candidates.is_empty():
		return {}
	return candidates[randi() % candidates.size()]

# ─────────────────────────────────────────────────────────────────────────────
# Player override of admin decisions (M3-override)
# ─────────────────────────────────────────────────────────────────────────────

## Override an NPC admin's decision and execute the reverse operation.
##
## action_type: the original admin action to reverse
##   "short_ban"       → unban the target member (lift ban immediately)
##   "approve_request" → kick/remove the approved member
##   "reject_request"  → re-admit by creating a new join request (auto-approved if registration open,
##                       otherwise just readmits the member directly)
##   "pin_message"     → unpin the most recent pin from this admin entry (if tracked)
##
## target_member_id: the member_id that was affected by the original action
## admin_name: display name of the NPC admin who took the action
## entry_id: the unique log entry ID, used to record which override corresponds to which action
##
## Returns true if the override was successfully applied; false if not applicable.
func override_admin_action(action_type: String, target_member_id: int, admin_name: String, entry_id: String) -> bool:
	var override_text: String = ""

	match action_type:
		"short_ban":
			# Reverse a ban: lift the ban immediately and re-admit the member.
			var found_ban: Dictionary = {}
			for ban in active_bans:
				if ban.get("member_id", -1) == target_member_id:
					found_ban = ban
					break
			if found_ban.is_empty():
				return false  # Member is not currently banned (may have already expired)

			# Remove from active bans
			active_bans.erase(found_ban)

			# Restore member to active roster
			var restored: Dictionary = found_ban.get("member_data", {})
			if not restored.is_empty():
				MemberGenerator.members.append(restored)
				if restored.get("id", -1) not in MemberGenerator._member_id_pool:
					MemberGenerator._member_id_pool.append(restored["id"])
				MemberGenerator.next_member_id = max(
					MemberGenerator.next_member_id,
					restored.get("id", 0) + 1
				)
				GameState.member_count = MemberGenerator.get_member_count()
				GameState.stats_changed.emit()
				var member_name: String = restored.get("username", "成员")
				override_text = "👑 [群主] 撤销了 " + admin_name + " 对 " + member_name + " 的封禁决定"
			else:
				return false

		"approve_request":
			# Reverse an approval: the admin let someone in; owner kicks them back out.
			var member: Dictionary = MemberGenerator.get_member(target_member_id)
			if member.is_empty():
				return false
			var member_name: String = member.get("username", "成员")
			MemberGenerator.remove_member(target_member_id)
			_remove_observer_record(target_member_id)
			GameState.member_count = MemberGenerator.get_member_count()
			GameState.stats_changed.emit()
			kick_log.append({
				"member_id": target_member_id,
				"username": member_name,
				"day": GameState.current_day
			})
			override_text = "👑 [群主] 撤销了 " + admin_name + " 批准 " + member_name + " 加入的决定"

		"reject_request":
			# Reverse a rejection: the admin refused someone; owner admits them directly.
			# Look up the original rejected applicant from _admin_pin_registry (stored during the rejection).
			var rejected_key: String = entry_id + "_rejected"
			var original_applicant: Dictionary = _admin_pin_registry.get(rejected_key, {})
			if not original_applicant.is_empty():
				# Re-admit the original rejected applicant directly.
				var applicant_name: String = original_applicant.get("username", "申请人")
				var applicant_id: int = original_applicant.get("id", -1)
				# Add to roster only if not already present.
				if MemberGenerator.get_member(applicant_id).is_empty():
					MemberGenerator.members.append(original_applicant)
					if applicant_id not in MemberGenerator._member_id_pool:
						MemberGenerator._member_id_pool.append(applicant_id)
					MemberGenerator.next_member_id = max(
						MemberGenerator.next_member_id,
						applicant_id + 1
					)
					MemberGenerator.member_joined.emit(original_applicant)
				GameState.member_count = MemberGenerator.get_member_count()
				GameState.stats_changed.emit()
				override_text = "👑 [群主] 撤销了 " + admin_name + " 的拒绝决定，已将 " + applicant_name + " 直接加入群组"
			else:
				# Fallback: no stored applicant data, generate a new member.
				var new_member: Dictionary = MemberGenerator.add_member()
				GameState.member_count = MemberGenerator.get_member_count()
				GameState.stats_changed.emit()
				override_text = "👑 [群主] 撤销了 " + admin_name + " 的拒绝决定，已直接入群（新成员: " + new_member.get("username", "新人") + "）"

		"pin_message":
			# Reverse a pin: unpin the SPECIFIC pin tied to this log entry.
			# Look up the pin_id that was stored when the admin performed the pin action.
			var specific_pin_id: String = _admin_pin_registry.get(entry_id, "")
			var found_pin_id: String = ""
			if specific_pin_id != "":
				# Verify the specific pin still exists before unpinning.
				for p in pinned_messages:
					if p.get("pin_id", "") == specific_pin_id:
						found_pin_id = specific_pin_id
						break
			if found_pin_id.is_empty():
				# Fallback: find the last pin by this admin (for backwards compatibility).
				for i in range(pinned_messages.size() - 1, -1, -1):
					var p: Dictionary = pinned_messages[i]
					if p.get("pinned_by", "") == admin_name:
						found_pin_id = p.get("pin_id", "")
						break
			if found_pin_id.is_empty():
				return false
			unpin_message(found_pin_id)
			override_text = "👑 [群主] 撤销了 " + admin_name + " 的置顶决定"

		_:
			return false

	if override_text.is_empty():
		return false

	# Record the override in the override_log for dual audit trail.
	override_log.append({
		"entry_id": entry_id,
		"admin_name": admin_name,
		"action_type": action_type,
		"target_member_id": target_member_id,
		"override_day": GameState.current_day,
		"override_text": override_text
	})

	# Emit both signals to produce the dual audit trail in admin log.
	# (The original action entry is already in the log; this adds the override entry.)
	admin_action_overridden.emit(override_text)
	moderation_action_logged.emit(override_text)
	return true

# ─────────────────────────────────────────────────────────────────────────────
# Day-advance hooks (called by Game.gd after GameState.day_advanced)
# ─────────────────────────────────────────────────────────────────────────────

## Called every logical day advance to process timed moderation state.
func on_day_advanced() -> void:
	check_ban_expirations()
	check_registration_expiry()
	check_observer_promotions()
	check_global_mute_expiry()
	_process_admin_autonomous_actions()

# ─────────────────────────────────────────────────────────────────────────────
# Persistence
# ─────────────────────────────────────────────────────────────────────────────

func get_save_data() -> Dictionary:
	var admitted_list: Array = admitted_request_ids.keys()
	# Serialize rules as plain Array for JSON round-trip safety.
	var rules_list: Array = []
	for r in group_rules:
		rules_list.append({ "rule_id": r["rule_id"], "text": r["text"] })
	# Serialize observer_members
	var observers_list: Array = []
	for obs in observer_members:
		observers_list.append(obs.duplicate())
	# Serialize admin_members
	var admins_list: Array = []
	for a in admin_members:
		admins_list.append(a.duplicate())
	# Serialize pinned_messages
	var pins_list: Array = []
	for p in pinned_messages:
		pins_list.append(p.duplicate())
	return {
		"active_bans": active_bans.duplicate(true),
		"kick_log": kick_log.duplicate(true),
		"registration_open": registration_open,
		"registration_expire_day": registration_expire_day,
		"join_requests": join_requests.duplicate(true),
		"request_id_counter": _request_id_counter,
		"admitted_request_ids": admitted_list,
		"group_rules": rules_list,
		"rule_id_counter": _rule_id_counter,
		"observer_members": observers_list,
		"surge_pending_count": surge_pending_count,
		"global_mute_active": global_mute_active,
		"global_mute_expire_day": global_mute_expire_day,
		"admin_members": admins_list,
		"pinned_messages": pins_list,
		"pin_id_counter": _pin_id_counter,
		"override_log": override_log.duplicate(true),
		"admin_log_entry_id_counter": _admin_log_entry_id_counter,
		# explicit permanent_bans field: subset of active_bans where permanent==true.
		# Kept as a separate key per contract requirement (M3-PST-002).
		"permanent_bans": active_bans.filter(func(b): return b.get("permanent", false)).duplicate(true)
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

	# Restore observer/read-only state (safe default: empty list for legacy saves).
	observer_members.clear()
	for obs in data.get("observer_members", []):
		observer_members.append({
			"member_id": obs.get("member_id", -1),
			"username": obs.get("username", ""),
			"admitted_day": obs.get("admitted_day", 0),
			"promote_day": obs.get("promote_day", 0)
		})

	# Restore publicity surge tracking (safe default: 0).
	surge_pending_count = data.get("surge_pending_count", 0)

	# Restore global mute state (safe defaults for legacy saves: inactive).
	global_mute_active = data.get("global_mute_active", false)
	global_mute_expire_day = data.get("global_mute_expire_day", 0)

	# Restore admin members (safe default: empty list for legacy saves).
	admin_members.clear()
	for a in data.get("admin_members", []):
		admin_members.append({
			"member_id": int(a.get("member_id", -1)),
			"appointed_day": int(a.get("appointed_day", 0))
		})

	# Restore pinned messages (safe default: empty list for legacy saves).
	pinned_messages.clear()
	for p in data.get("pinned_messages", []):
		pinned_messages.append({
			"pin_id": p.get("pin_id", "pin_legacy"),
			"text": p.get("text", ""),
			"source_feed_id": p.get("source_feed_id", ""),
			"pinned_by": p.get("pinned_by", ""),
			"pinned_day": int(p.get("pinned_day", 0))
		})
	_pin_id_counter = data.get("pin_id_counter", 0)

	# Restore override log (safe default: empty for legacy saves).
	override_log.clear()
	for o in data.get("override_log", []):
		override_log.append({
			"entry_id": o.get("entry_id", ""),
			"admin_name": o.get("admin_name", ""),
			"action_type": o.get("action_type", ""),
			"target_member_id": int(o.get("target_member_id", -1)),
			"override_day": int(o.get("override_day", 0)),
			"override_text": o.get("override_text", "")
		})
	_admin_log_entry_id_counter = data.get("admin_log_entry_id_counter", 0)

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
	# Reset observer state
	observer_members.clear()
	surge_pending_count = 0
	# Reset global mute state
	global_mute_active = false
	global_mute_expire_day = 0
	# Reset admin state
	admin_members.clear()
	# Reset pinned messages
	pinned_messages.clear()
	_pin_id_counter = 0
	# Reset override state
	override_log.clear()
	_admin_log_entry_id_counter = 0
	_admin_pin_registry.clear()
