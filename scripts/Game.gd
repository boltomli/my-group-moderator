extends Control

# ── Top bar refs ──────────────────────────────────────────────────────────────
@onready var day_label: Label = $TopBar/DayLabel
@onready var level_label: Label = $TopBar/LevelLabel
@onready var member_stat: Label = $TopBar/StatsBar/MemberStat
@onready var morale_stat: Label = $TopBar/StatsBar/MoraleStat
@onready var reputation_stat: Label = $TopBar/StatsBar/ReputationStat
@onready var activity_stat: Label = $TopBar/StatsBar/ActivityStat

# ── Pacing controls ───────────────────────────────────────────────────────────
@onready var btn_pause: Button = $TopBar/PacingBar/BtnPause
@onready var btn_normal: Button = $TopBar/PacingBar/BtnNormal
@onready var btn_fast: Button = $TopBar/PacingBar/BtnFast

# ── Left pane – pinned / rules ────────────────────────────────────────────────
@onready var pinned_list: VBoxContainer = $MainSplit/LeftPane/PinnedPanel/PinnedScroll/PinnedList
@onready var rules_list: VBoxContainer = $MainSplit/LeftPane/RulesPanel/RulesScroll/RulesList
@onready var rules_input: LineEdit = $MainSplit/LeftPane/RulesPanel/RulesAddRow/RulesInput

# ── Left pane – feed ──────────────────────────────────────────────────────────
@onready var feed_list: VBoxContainer = $MainSplit/LeftPane/FeedScroll/FeedList
@onready var feed_scroll: ScrollContainer = $MainSplit/LeftPane/FeedScroll

# ── Left pane – selection/action panel ───────────────────────────────────────
@onready var selection_panel: Panel = $MainSplit/LeftPane/SelectionPanel
@onready var selection_title: Label = $MainSplit/LeftPane/SelectionPanel/SelectionTitle
@onready var selection_text: RichTextLabel = $MainSplit/LeftPane/SelectionPanel/SelectionText
@onready var selection_choices: HBoxContainer = $MainSplit/LeftPane/SelectionPanel/SelectionChoices

# ── Right panes ───────────────────────────────────────────────────────────────
@onready var roster_list: VBoxContainer = $MainSplit/RightColumn/ParticipantPane/RosterScroll/RosterList
@onready var roster_count: Label = $MainSplit/RightColumn/ParticipantPane/RosterCount
@onready var roster_selected_label: Label = $MainSplit/RightColumn/ParticipantPane/RosterSelectedLabel
@onready var moderation_buttons: HBoxContainer = $MainSplit/RightColumn/ParticipantPane/ModerationButtons
@onready var btn_ban: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnBan
@onready var btn_kick: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnKick
@onready var btn_invite: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnInvite
@onready var btn_open_reg: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnOpenReg
@onready var btn_add_join_req: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnAddJoinReq
@onready var btn_open_dm: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnOpenDM
@onready var btn_create_vote: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnCreateVote
@onready var btn_appoint_admin: Button = $MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnAppointAdmin
@onready var registration_status: Label = $MainSplit/RightColumn/ParticipantPane/RegistrationStatus
@onready var join_requests_list: VBoxContainer = $MainSplit/RightColumn/ParticipantPane/JoinRequestsScroll/JoinRequestsList
@onready var admin_list_label: Label = $MainSplit/RightColumn/ParticipantPane/AdminListLabel
@onready var admin_list_scroll: ScrollContainer = $MainSplit/RightColumn/ParticipantPane/AdminListScroll
@onready var admin_list_container: VBoxContainer = $MainSplit/RightColumn/ParticipantPane/AdminListScroll/AdminList
@onready var ban_list_label: Label = $MainSplit/RightColumn/ParticipantPane/BanListLabel
@onready var ban_list_scroll: ScrollContainer = $MainSplit/RightColumn/ParticipantPane/BanListScroll
@onready var ban_list_container: VBoxContainer = $MainSplit/RightColumn/ParticipantPane/BanListScroll/BanList
@onready var observer_list_label: Label = $MainSplit/RightColumn/ParticipantPane/ObserverListLabel
@onready var observer_list_scroll: ScrollContainer = $MainSplit/RightColumn/ParticipantPane/ObserverListScroll
@onready var observer_list_container: VBoxContainer = $MainSplit/RightColumn/ParticipantPane/ObserverListScroll/ObserverList
@onready var admin_log: VBoxContainer = $MainSplit/RightColumn/AdminPane/AdminContent/AdminLogScroll/AdminLog
@onready var dm_counterpart_label: Label = $MainSplit/RightColumn/AdminPane/AdminContent/DMCounterpartLabel
@onready var dm_input: LineEdit = $MainSplit/RightColumn/AdminPane/AdminContent/DMInputRow/DMInput
@onready var btn_encourage: Button = $MainSplit/RightColumn/AdminPane/AdminContent/DMActionsRow/BtnEncourage
@onready var btn_dm_close: Button = $MainSplit/RightColumn/AdminPane/AdminContent/DMActionsRow/BtnDMClose

# ── Overlays ──────────────────────────────────────────────────────────────────
@onready var game_over_panel: Panel = $GameOverPanel
@onready var notification_panel: Panel = $NotificationPanel
@onready var notification_label: Label = $NotificationPanel/NotificationLabel

# ── Vote creation panel ───────────────────────────────────────────────────────
@onready var vote_create_panel: Panel = $VoteCreatePanel
@onready var vote_topic_input: LineEdit = $VoteCreatePanel/VoteTopicInput
@onready var vote_status_label: Label = $VoteCreatePanel/VoteStatusLabel

# ── Ban duration panel ────────────────────────────────────────────────────────
@onready var ban_duration_panel: Panel = $BanDurationPanel

# ── Feed state ────────────────────────────────────────────────────────────────
# feed_items: Array[Dictionary] – chronological chat entries shown in the feed.
# Each entry: { id, type, text, actionable, resolved, event_data? }
var feed_items: Array[Dictionary] = []

# selected_feed_id: the stable ID of the currently-selected actionable item.
var selected_feed_id: String = ""

# resolved_ids: Set (implemented as Dictionary) of feed IDs already resolved,
# so stale choice buttons cannot re-apply their action.
var resolved_ids: Dictionary = {}

# ── Roster selection state ────────────────────────────────────────────────────
# selected_roster_member_id: the stable member domain ID of the currently
# selected participant, or -1 if nothing is selected.
# Uses member ID (not row index) so selection survives roster refreshes.
var selected_roster_member_id: int = -1

# ── DM state ──────────────────────────────────────────────────────────────────
# dm_counterpart: display name of the active DM counterpart (legacy field kept
# for save-load compatibility – prefer dm_active_member_id for runtime logic).
var dm_counterpart: String = ""

# dm_active_member_id: stable member domain ID of the currently open DM thread.
# -1 means no DM thread is open.
var dm_active_member_id: int = -1

# dm_threads: per-counterpart message history.
# Key: member_id (int → stored as String key for Dictionary compatibility)
# Value: Array of { text, sender, day }
var dm_threads: Dictionary = {}

# ── Admin log buffer ──────────────────────────────────────────────────────────
# _admin_log_entries: chronological shared admin/moderation log that accumulates
# ALL admin-log events, even while a DM thread is open.
# When no DM is active, these entries are rendered in admin_log.
# When a DM is active, entries queue here and become visible after DM closes.
# Structure: Array of { text: String, day: int }
var _admin_log_entries: Array[Dictionary] = []

# Maximum number of admin log entries to keep (oldest get trimmed).
const ADMIN_LOG_MAX_ENTRIES: int = 100

# ── Feed item ID counter ──────────────────────────────────────────────────────
var _feed_id_counter: int = 0

# ── Dialogue speed queue system ───────────────────────────────────────────────
# Used for "fast" and "slow" dialogue modes. Turns are queued and revealed
# one at a time according to GameState.dialogue_speed.
#
# _dialogue_queue: Array of pending turn entries to reveal.
# Each element: { entry: Dictionary, slow_mode: bool }
var _dialogue_queue: Array[Dictionary] = []

# _dialogue_timer: the active timer node for the current dialogue queue.
var _dialogue_timer: Timer = null

# _slow_typing_active: set to true while a slow-mode typing effect is running.
var _slow_typing_active: bool = false

# _current_typing_entry: the feed entry dictionary currently being typed.
var _current_typing_entry: Dictionary = {}

# _current_typing_full_text: the full text for the current typing animation.
var _current_typing_full_text: String = ""

# _current_typing_index: current character index in typing animation.
var _current_typing_index: int = 0

# _typing_timer: timer node for character-by-character typing effect.
var _typing_timer: Timer = null

# Typing delay in seconds per character for "slow" mode.
# For a 10-char message: 10 * 0.06 = 0.6s > 0.5s requirement.
const SLOW_CHAR_DELAY: float = 0.06


# ── Overlay context preservation ─────────────────────────────────────────────
# These capture shell state before an overlay opens so we can verify no reset.
var _pre_overlay_unresolved_count: int = 0
var _pre_overlay_selected_id: String = ""
var _pre_overlay_pacing: String = ""

# ── Overlay-save normalization flag ──────────────────────────────────────────
# If true, the save was made while an overlay was open; on load, we should
# restore the pre-overlay pacing (not keep the paused overlay pacing).
# Persisted in shell_state so the load path knows to apply the correction.
var _saved_during_overlay: bool = false

# ── Pending admin log entry metadata ─────────────────────────────────────────
# When an admin NPC autonomous action fires, admin_action_taken_with_meta
# is emitted AFTER moderation_action_logged. To attach admin-origin metadata
# BEFORE rendering the log entry, we use a pending-metadata slot.
# When non-empty, the NEXT call to _push_admin_log will attach this metadata.
var _pending_admin_log_meta: Dictionary = {}

# ── Rule edit state ───────────────────────────────────────────────────────────
# When editing an existing rule, this holds the rule_id being edited so that
# the add-rule handler can call edit_rule() instead of add_rule().
# Empty string means "no active edit – next submit is a new add".
var _editing_rule_id: String = ""

func _ready() -> void:
	_connect_signals()
	_sync_pacing_buttons()
	_update_stats_bar()
	_refresh_roster()
	_refresh_join_requests()
	_update_registration_status()
	_refresh_rules_panel()
	_refresh_pinned_panel()
	# Initialize DM pane to closed state
	_refresh_dm_pane()
	_update_dm_actions_state()
	# Restore persisted shell state if a save slot is active and has shell data.
	var shell_data: Dictionary = SaveManager.get_shell_state()
	if not shell_data.is_empty():
		load_shell_save_data(shell_data)
		# Overlay dismissal normalization: if saved while an overlay was open,
		# the overlay is gone on reload but the underlying shell context is intact.
		if feed_items.is_empty():
			_push_feed_system("群主模拟器启动 – 欢迎管理你的群组！")
			_surface_new_day_events()
	else:
		_push_feed_system("群主模拟器启动 – 欢迎管理你的群组！")
		# Surface initial day events so the first day is not blank.
		_surface_new_day_events()

func _process(delta: float) -> void:
	# Route auto-progression through the single authoritative path in GameState.
	if GameState.is_game_active:
		GameState.tick_pacing(delta)

func _connect_signals() -> void:
	GameState.stats_changed.connect(_on_stats_changed)
	GameState.day_advanced.connect(_on_day_advanced)
	GameState.game_over.connect(_on_game_over)
	GameState.golden_era_achieved.connect(_on_golden_era)
	GameState.pacing_changed.connect(_on_pacing_changed)
	EventManager.inbox_updated.connect(_on_inbox_updated)
	EventManager.delayed_consequence_fired.connect(_on_delayed_consequence_fired)
	NotificationManager.urgent_alert.connect(_on_urgent_alert)
	MemberGenerator.member_joined.connect(_on_member_joined)
	MemberGenerator.member_left.connect(_on_member_left)
	# Moderation signals
	ModerationManager.member_banned.connect(_on_member_banned)
	ModerationManager.member_permanently_banned.connect(_on_member_permanently_banned)
	ModerationManager.member_ban_expired.connect(_on_member_ban_expired)
	ModerationManager.member_kicked.connect(_on_member_kicked)
	ModerationManager.newcomer_invited.connect(_on_newcomer_invited)
	ModerationManager.registration_opened.connect(_on_registration_opened)
	ModerationManager.registration_closed.connect(_on_registration_closed)
	ModerationManager.join_request_received.connect(_on_join_request_received)
	ModerationManager.join_request_approved.connect(_on_join_request_approved)
	ModerationManager.applicant_auto_admitted.connect(_on_applicant_auto_admitted)
	ModerationManager.moderation_action_logged.connect(_push_admin_log)
	ModerationManager.rules_changed.connect(_refresh_rules_panel)
	ModerationManager.observer_admitted.connect(_on_observer_admitted)
	ModerationManager.observer_promoted.connect(_on_observer_promoted)
	ModerationManager.publicity_surge.connect(_on_publicity_surge)
	ModerationManager.global_mute_started.connect(_on_global_mute_started)
	ModerationManager.global_mute_ended.connect(_on_global_mute_ended)
	# Admin system signals (M3-npc-admin)
	ModerationManager.admin_appointed.connect(_on_admin_appointed)
	ModerationManager.admin_revoked.connect(_on_admin_revoked)
	ModerationManager.admin_action_taken.connect(_on_admin_action_taken)
	# Override signals (M3-override)
	ModerationManager.admin_action_taken_with_meta.connect(_on_admin_action_taken_with_meta)
	ModerationManager.admin_action_overridden.connect(_on_admin_action_overridden)
	# Pin message signals (M3-pin-messages)
	ModerationManager.message_pinned.connect(_on_message_pinned)
	ModerationManager.message_unpinned.connect(_on_message_unpinned)
	# Vote signals (M3-vote-system)
	if VoteManager.has_signal("vote_closed"):
		VoteManager.vote_closed.connect(_on_vote_closed)

# ─────────────────────────────────────────────────────────────────────────────
# Stats bar
# ─────────────────────────────────────────────────────────────────────────────

func _update_stats_bar() -> void:
	day_label.text = "第 " + str(GameState.current_day) + " 天"
	level_label.text = "群等级: Lv." + str(GameState.group_level)
	member_stat.text = "成员: " + str(GameState.member_count)
	morale_stat.text = "士气: " + str(GameState.morale)
	reputation_stat.text = "声望: " + str(GameState.reputation)
	activity_stat.text = "活跃: " + str(GameState.activity)

func _on_stats_changed() -> void:
	_update_stats_bar()

# ─────────────────────────────────────────────────────────────────────────────
# Pacing controls
# ─────────────────────────────────────────────────────────────────────────────

func _sync_pacing_buttons() -> void:
	var mode: String = GameState.pacing_mode
	btn_pause.button_pressed = (mode == "pause")
	btn_normal.button_pressed = (mode == "normal")
	btn_fast.button_pressed = (mode == "fast")

func _on_pacing_pause_pressed() -> void:
	GameState.set_pacing_mode("pause")

func _on_pacing_normal_pressed() -> void:
	GameState.set_pacing_mode("normal")

func _on_pacing_fast_pressed() -> void:
	GameState.set_pacing_mode("fast")

func _on_pacing_changed(_mode: String) -> void:
	_sync_pacing_buttons()

# ─────────────────────────────────────────────────────────────────────────────
# Day advancement
# ─────────────────────────────────────────────────────────────────────────────

func _on_day_advanced(new_day: int) -> void:
	# Process timed moderation state for the new day (bans, registration expiry).
	ModerationManager.on_day_advanced()
	# Process vote expirations for the new day (M3-vote-system).
	if VoteManager.has_method("on_day_advanced"):
		VoteManager.on_day_advanced()
	# Apply extra activity decay during global mute (M2-MUT-003).
	# This stacks on top of GameState's normal -2/day passive decay.
	if ModerationManager.is_global_mute_active():
		GameState.modify_stat("activity", -ModerationManager.GLOBAL_MUTE_ACTIVITY_DECAY)
	_update_stats_bar()
	_refresh_roster()
	_refresh_join_requests()
	_update_registration_status()
	_save_game()
	if new_day % 7 == 0:
		_show_weekly_summary()
	# Surface a fresh batch of actionable items for the new day.
	_surface_new_day_events()

func _show_weekly_summary() -> void:
	# Capture shell context before the overlay opens.
	_pre_overlay_unresolved_count = _count_unresolved()
	_pre_overlay_selected_id = selected_feed_id
	_pre_overlay_pacing = GameState.pacing_mode
	# Mark that an overlay is active so save/load normalization can correct pacing.
	_saved_during_overlay = true
	# Pause automatic progression while the weekly summary is open, matching
	# the same semantics as urgent-alert overlays.
	GameState.set_pacing_mode("pause")
	var summary_scene: PackedScene = load("res://scenes/WeeklySummary.tscn")
	var summary: Control = summary_scene.instantiate()
	add_child(summary)
	# When the summary is dismissed, restore pacing to what it was.
	if summary.has_signal("dismissed"):
		summary.dismissed.connect(_on_overlay_dismissed)

func _on_overlay_dismissed() -> void:
	# Overlay closed – clear the "saved during overlay" flag.
	_saved_during_overlay = false
	# Restore pacing mode that was active before the overlay.
	if _pre_overlay_pacing != "":
		GameState.set_pacing_mode(_pre_overlay_pacing)
	_pre_overlay_pacing = ""
	_sync_pacing_buttons()

# ─────────────────────────────────────────────────────────────────────────────
# Feed management
# ─────────────────────────────────────────────────────────────────────────────

func _count_unresolved() -> int:
	var count: int = 0
	for entry in feed_items:
		if entry.get("actionable", false) and not entry.get("resolved", false):
			count += 1
	return count

func _next_feed_id() -> String:
	_feed_id_counter += 1
	return "feed_" + str(_feed_id_counter)

func _push_feed_system(text: String) -> void:
	var entry: Dictionary = {
		"id": _next_feed_id(),
		"type": "system",
		"presentation": "system",
		"text": text,
		"actionable": false,
		"resolved": false
	}
	feed_items.append(entry)
	_render_feed()

# ── Chat bubble helpers ───────────────────────────────────────────────────────
# These produce unified chat bubble feed entries with avatar + nickname + message.

# Resolve the canonical speaker member data for an event.
# Prefers member1_id (primary actor), falls back to member2_id, then returns {}.
func _resolve_event_speaker_member(event_data: Dictionary) -> Dictionary:
	if event_data.has("member1_id"):
		var m1_id_val = event_data["member1_id"]
		if m1_id_val != null:
			var m1_id: int = int(m1_id_val)
			if m1_id > 0:
				var m1: Dictionary = MemberGenerator.get_member(m1_id)
				if not m1.is_empty():
					return m1
	if event_data.has("member2_id"):
		var m2_id_val = event_data["member2_id"]
		if m2_id_val != null:
			var m2_id: int = int(m2_id_val)
			if m2_id > 0:
				var m2: Dictionary = MemberGenerator.get_member(m2_id)
				if not m2.is_empty():
					return m2
	return {}

# Resolve the canonical speaker name from member domain data.
func _resolve_event_speaker(event_data: Dictionary) -> String:
	var member: Dictionary = _resolve_event_speaker_member(event_data)
	return member.get("username", "")

# Get avatar seed from an event's primary speaker member.
func _resolve_event_avatar_seed(event_data: Dictionary) -> int:
	var member: Dictionary = _resolve_event_speaker_member(event_data)
	return member.get("avatar_seed", 0)

# Replace {member1} and {member2} placeholders in dialogue text with actual member names.
func _replace_member_placeholders(text: String, event_data: Dictionary) -> String:
	var result: String = text
	if "{member1}" in result and event_data.has("member1_id"):
		var m1_id_val = event_data["member1_id"]
		if m1_id_val != null:
			var m1: Dictionary = MemberGenerator.get_member(int(m1_id_val))
			if not m1.is_empty():
				result = result.replace("{member1}", m1.get("username", "群友"))
	if "{member2}" in result and event_data.has("member2_id"):
		var m2_id_val = event_data["member2_id"]
		if m2_id_val != null:
			var m2: Dictionary = MemberGenerator.get_member(int(m2_id_val))
			if not m2.is_empty():
				result = result.replace("{member2}", m2.get("username", "群友"))
	return result

# Get dialogue text for an event from ContentProvider.
# Falls back to a compact in-world snippet if ContentProvider has no data.
func _get_bubble_text(event_data: Dictionary) -> String:
	var event_id: String = event_data.get("id", "")
	if event_id != "" and ContentProvider.has_dialogues():
		var dialogue: Dictionary = ContentProvider.get_dialogue(event_id)
		var turns: Array = dialogue.get("turns", [])
		if not turns.is_empty():
			# Use first turn text for single-bubble display
			return turns[0].get("text", "")

	# Fallback: generate compact in-world snippet from event metadata
	return _compact_bubble_text(event_data)

# Resolve a speaker member from a dialogue turn's speaker_role.
# speaker_role can be: "member1" | "member2" | "bystander" | "system"
# member1/member2 map to event_data's member1_id/member2_id respectively.
# bystander picks a random active non-observer member that differs from member1/member2.
# bystander_cache: optional Dictionary to cache bystander resolution per event instance so
# repeated bystander turns in the same dialogue always resolve to the same member.
func _resolve_turn_speaker_member(speaker_role: String, event_data: Dictionary, bystander_cache: Dictionary = {}) -> Dictionary:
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
			# Return cached bystander if already resolved for this event instance.
			if bystander_cache.has("bystander"):
				return bystander_cache["bystander"]
			# Pick a random active member that is not member1 or member2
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
				# Fall back to any active member
				var all_members: Array[Dictionary] = MemberGenerator.get_members_data()
				if all_members.size() > 0:
					resolved = all_members[randi() % all_members.size()]
			# Cache the resolved bystander for this event instance.
			if not resolved.is_empty():
				bystander_cache["bystander"] = resolved
			return resolved
		"system":
			pass  # system turns render without a speaker member
	return {}

# Generate a compact in-world chat message for an event (fallback for missing dialogue data).
func _compact_bubble_text(event_data: Dictionary) -> String:
	var category: String = event_data.get("category", "")
	var title: String = event_data.get("title", "事件")
	var full_text: String = event_data.get("text", "")

	# Strip member placeholders from text for a cleaner display
	var clean_text: String = full_text
	# Remove {member1}, {member2} placeholders
	clean_text = clean_text.replace("{member1}", "").replace("{member2}", "")
	clean_text = clean_text.strip_edges()

	match category:
		"moderation":
			return "（待处理：" + title + "）"
		"drama":
			return "（争执：" + title + "）"
		"growth":
			if clean_text != "" and clean_text.length() <= 50:
				return clean_text
			return "（活动：" + title + "）"
		_:
			if clean_text != "" and clean_text.length() <= 50:
				return clean_text
			return title

func _push_feed_event(event_data: Dictionary) -> String:
	# During global mute: suppress member chat bubbles (M2-MUT-002).
	# Only system-type messages are allowed through; all member-attributed
	# chat bubbles are silently dropped while the mute is active.
	if ModerationManager.is_global_mute_active():
		# Push a single system message acknowledging the muted event instead.
		_push_feed_system("🔇 [全员禁言中] " + event_data.get("title", "事件已被静默处理"))
		# Return empty string — no actionable feed entry is created.
		# Mark the event as implicitly resolved so it doesn't linger in pending.
		var instance_id: String = event_data.get("instance_id", "")
		if instance_id != "":
			resolved_ids[instance_id] = true
		return ""

	# Check if this event has multi-turn dialogue data.
	# Multi-turn: events tagged major=true with ≥2 turns from ContentProvider.
	# The dialogue is already embedded in event_data by _prepare_event().
	var dialogue: Dictionary = event_data.get("dialogue", {})
	if dialogue.is_empty():
		# Fallback: fetch directly from ContentProvider if not pre-embedded.
		var event_id: String = event_data.get("id", "")
		if event_id != "":
			dialogue = ContentProvider.get_dialogue(event_id)

	var turns: Array = dialogue.get("turns", [])
	var is_major: bool = dialogue.get("major", false) and turns.size() >= 2

	if is_major:
		return _push_multi_turn_event(event_data, turns)
	else:
		return _push_single_turn_event(event_data, turns)

# Push a multi-turn event: N-1 non-actionable context bubbles + 1 final actionable bubble.
# All turns share the same event_instance_id. Only the last entry is actionable.
# The actionable entry carries event_data so choices can be presented when clicked.
#
# Dialogue speed determines reveal behavior:
#   "instant": all turns pushed and rendered at once (< 0.05s total).
#   "fast":    first turn appears immediately; each subsequent turn waits 0.3–0.5s.
#   "slow":    first turn appears immediately with typing effect; subsequent turns queue.
func _push_multi_turn_event(event_data: Dictionary, turns: Array) -> String:
	var instance_id: String = event_data.get("instance_id", "")
	var event_template_id: String = event_data.get("id", "")
	var last_actionable_id: String = ""

	# Per-event bystander cache: ensures repeated bystander turns in the same
	# dialogue sequence always resolve to the same concrete member.
	var bystander_cache: Dictionary = {}

	# Pre-build all turn entries (IDs allocated now so they are stable).
	var built_entries: Array[Dictionary] = []
	for i in range(turns.size()):
		var turn: Dictionary = turns[i]
		var speaker_role: String = turn.get("speaker_role", "member1")
		var text: String = _replace_member_placeholders(turn.get("text", ""), event_data)
		var is_last_turn: bool = (i == turns.size() - 1)

		var speaker_member: Dictionary = _resolve_turn_speaker_member(speaker_role, event_data, bystander_cache)
		var username: String = speaker_member.get("username", "")
		var avatar_seed: int = speaker_member.get("avatar_seed", 0)

		if speaker_role == "system" or (username.is_empty() and speaker_member.is_empty()):
			var sys_entry: Dictionary = {
				"id": _next_feed_id(),
				"type": "event",
				"presentation": "system",
				"text": text,
				"actionable": false,
				"resolved": false,
				"event_instance_id": instance_id,
				"turn_index": i,
				"turn_count": turns.size()
			}
			built_entries.append(sys_entry)
			continue

		var entry_id: String = _next_feed_id()
		var entry: Dictionary = {
			"id": entry_id,
			"type": "event",
			"presentation": "bubble",
			"text": text,
			"username": username,
			"avatar_seed": avatar_seed,
			"speaker_member_id": speaker_member.get("id", -1),
			"actionable": is_last_turn,
			"resolved": false,
			"event_instance_id": instance_id,
			"event_id": event_template_id,
			"turn_index": i,
			"turn_count": turns.size(),
			"has_link": _text_contains_url(text)
		}
		if is_last_turn:
			entry["event_data"] = event_data
			last_actionable_id = entry_id

		built_entries.append(entry)

	# Dispatch according to current dialogue speed setting.
	var speed: String = GameState.dialogue_speed
	if speed == "instant" or built_entries.size() <= 1:
		# Instant: push all turns at once.
		for entry in built_entries:
			feed_items.append(entry)
		_render_feed()
	else:
		# Fast or slow: push first turn immediately, queue remaining.
		if built_entries.size() > 0:
			var first_entry: Dictionary = built_entries[0]
			if speed == "slow":
				_push_entry_with_typing(first_entry)
			else:
				feed_items.append(first_entry)
				_render_feed()

		# Queue remaining turns
		for i in range(1, built_entries.size()):
			_dialogue_queue.append({
				"entry": built_entries[i],
				"slow_mode": (speed == "slow")
			})

		# Start the inter-turn delay timer if not already running.
		if not _slow_typing_active and _dialogue_queue.size() > 0:
			_start_dialogue_queue_timer()

	return last_actionable_id

# Push a single-turn event: one actionable bubble followed immediately by choice panel.
func _push_single_turn_event(event_data: Dictionary, turns: Array) -> String:
	var entry_id: String = _next_feed_id()

	# Determine text: use first turn from ContentProvider data.
	# Events must get text from ContentProvider — no compact-text fallback.
	var bubble_text: String = ""
	var speaker_role: String = "member1"
	if turns.size() > 0:
		var first_turn: Dictionary = turns[0]
		bubble_text = _replace_member_placeholders(first_turn.get("text", ""), event_data)
		speaker_role = first_turn.get("speaker_role", "member1")
	# If ContentProvider returned no text (missing dialogue entry), leave empty —
	# the entry still renders as a bubble so the player can make a choice.

	# Resolve speaker for this single turn
	var speaker_member: Dictionary = _resolve_turn_speaker_member(speaker_role, event_data)
	if speaker_member.is_empty():
		# Fallback to event's primary member
		speaker_member = _resolve_event_speaker_member(event_data)
	var username: String = speaker_member.get("username", "")
	var avatar_seed: int = speaker_member.get("avatar_seed", 0)

	var entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"presentation": "bubble",
		"text": bubble_text,
		"username": username,
		"avatar_seed": avatar_seed,
		"speaker_member_id": speaker_member.get("id", -1),
		"actionable": true,
		"resolved": false,
		"event_data": event_data,
		"event_id": event_data.get("id", ""),
		# Store the per-instance identity so deduplication and resolution can use
		# stable instance IDs rather than shared template IDs.
		"event_instance_id": event_data.get("instance_id", ""),
		"turn_index": 0,
		"turn_count": 1,
		"has_link": _text_contains_url(bubble_text)
	}
	feed_items.append(entry)
	_render_feed()
	return entry_id

func _push_feed_idle() -> void:
	_push_feed_system("💤 暂无新事件 – 等待中...")

func _push_feed_result(text: String) -> void:
	_push_feed_system("✅ " + text)

# ─────────────────────────────────────────────────────────────────────────────
# Dialogue speed system
# ─────────────────────────────────────────────────────────────────────────────

## Start the inter-turn timer for the dialogue queue.
## Called after the first turn of a fast/slow multi-turn dialogue is displayed.
func _start_dialogue_queue_timer() -> void:
	if _dialogue_timer != null and is_instance_valid(_dialogue_timer):
		_dialogue_timer.stop()
		_dialogue_timer.queue_free()
	_dialogue_timer = Timer.new()
	_dialogue_timer.one_shot = true
	# Fast mode: 0.4s delay (within [0.3s, 0.5s] range).
	var wait_time: float = 0.4
	_dialogue_timer.wait_time = wait_time
	_dialogue_timer.timeout.connect(_on_dialogue_queue_timer_timeout)
	add_child(_dialogue_timer)
	_dialogue_timer.start()

## Called when the inter-turn timer fires. Pops the next queued turn and shows it.
func _on_dialogue_queue_timer_timeout() -> void:
	if _dialogue_queue.is_empty():
		return
	var item: Dictionary = _dialogue_queue.pop_front()
	var entry: Dictionary = item.get("entry", {})
	var slow_mode: bool = item.get("slow_mode", false)

	if entry.is_empty():
		# Nothing to show; continue with next if any.
		if not _dialogue_queue.is_empty() and not _slow_typing_active:
			_start_dialogue_queue_timer()
		return

	if slow_mode:
		_push_entry_with_typing(entry)
		# _start_dialogue_queue_timer() will be called from _on_typing_complete()
	else:
		feed_items.append(entry)
		_render_feed()
		# Continue with next turn after another delay.
		if not _dialogue_queue.is_empty():
			_start_dialogue_queue_timer()

## Push a feed entry and animate its text with a typing effect (slow mode).
## Adds the entry to feed_items with empty text first, then reveals chars one by one.
func _push_entry_with_typing(entry: Dictionary) -> void:
	var full_text: String = entry.get("text", "")
	# Add the entry with empty text placeholder.
	var typing_entry: Dictionary = entry.duplicate(true)
	typing_entry["text"] = ""
	typing_entry["_typing"] = true  # marker for verifier inspection
	feed_items.append(typing_entry)
	_render_feed()

	_slow_typing_active = true
	_current_typing_entry = typing_entry
	_current_typing_full_text = full_text
	_current_typing_index = 0
	_start_typing_timer()

## Start (or restart) the per-character typing timer.
func _start_typing_timer() -> void:
	if _typing_timer != null and is_instance_valid(_typing_timer):
		_typing_timer.stop()
		_typing_timer.queue_free()
	_typing_timer = Timer.new()
	_typing_timer.one_shot = true
	_typing_timer.wait_time = SLOW_CHAR_DELAY
	_typing_timer.timeout.connect(_on_typing_timer_timeout)
	add_child(_typing_timer)
	_typing_timer.start()

## Called on each typing timer tick. Reveals one more character.
func _on_typing_timer_timeout() -> void:
	if not _slow_typing_active:
		return
	_current_typing_index += 1
	# Update the entry text in feed_items
	var target_id: String = _current_typing_entry.get("id", "")
	var done: bool = _current_typing_index >= _current_typing_full_text.length()
	var visible_text: String = _current_typing_full_text.substr(0, _current_typing_index)

	for entry in feed_items:
		if entry.get("id", "") == target_id:
			entry["text"] = visible_text
			break

	_render_feed()

	if done:
		_on_typing_complete()
	else:
		_start_typing_timer()

## Called when typing animation for the current entry is complete.
func _on_typing_complete() -> void:
	_slow_typing_active = false
	# Ensure final text is set without the typing marker
	var target_id: String = _current_typing_entry.get("id", "")
	for entry in feed_items:
		if entry.get("id", "") == target_id:
			entry["text"] = _current_typing_full_text
			# Keep _typing marker for verifiers but mark animation done
			entry["_typing_done"] = true
			break

	_render_feed()

	# Continue with next queued turn (with inter-turn delay).
	if not _dialogue_queue.is_empty():
		_start_dialogue_queue_timer()


# Uses EventManager.surface_day_events for 2-4 baseline cadence.
# No-item interval: if no events are generated, still shows idle safely.
func _surface_new_day_events() -> void:
	var members: Array = MemberGenerator.get_members_data()
	var count: int = EventManager.surface_day_events(members)
	if count == 0:
		# Safe no-item interval: still advance normally, show idle state.
		if not _has_unresolved_events():
			_push_feed_idle()
	# Feed will be refreshed via inbox_updated → _on_inbox_updated.

func _has_unresolved_events() -> bool:
	for entry in feed_items:
		if entry.get("actionable", false) and not entry.get("resolved", false):
			return true
	return false

func _render_feed() -> void:
	for child in feed_list.get_children():
		child.queue_free()

	for entry in feed_items:
		var presentation: String = entry.get("presentation", "system")
		var is_selected: bool = entry["id"] == selected_feed_id
		var is_actionable: bool = entry.get("actionable", false)
		var is_resolved: bool = entry.get("resolved", false)

		# Unified bubble renderer for event entries (chat/repost/bubble all use _render_feed_bubble).
		# System entries use the system row renderer.
		if presentation == "system":
			_render_feed_system_row(entry, is_selected, is_actionable, is_resolved)
		else:
			# bubble, chat, repost all rendered as chat bubbles for M1-BUB
			_render_feed_bubble(entry, is_selected, is_actionable, is_resolved)

	# Scroll to bottom
	await get_tree().process_frame
	feed_scroll.scroll_vertical = feed_scroll.get_v_scroll_bar().max_value

# Render a unified chat bubble feed row (min 48px tall).
# Each row: avatar placeholder (colored circle + abbreviation) + username label + message text.
# System messages (presentation == "system") bypass this and use _render_feed_system_row.
func _render_feed_bubble(entry: Dictionary, is_selected: bool, is_actionable: bool, is_resolved: bool) -> void:
	var row: Panel = Panel.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size = Vector2(0, 48)
	# Store node name for verifier inspection
	row.name = "BubbleRow"
	feed_list.add_child(row)

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	if is_selected:
		style.bg_color = Color(0.20, 0.38, 0.60, 0.90)
		style.border_width_left = 3
		style.border_color = Color(0.4, 0.7, 1.0, 1.0)
	elif is_actionable and not is_resolved:
		style.bg_color = Color(0.20, 0.26, 0.34, 0.88)
	else:
		style.bg_color = Color(0.12, 0.14, 0.20, 0.60)
	row.add_theme_stylebox_override("panel", style)

	# Outer HBox: avatar + content column
	var outer_hbox: HBoxContainer = HBoxContainer.new()
	outer_hbox.layout_mode = 1
	outer_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_hbox.offset_left = 6.0
	outer_hbox.offset_top = 6.0
	outer_hbox.offset_right = -6.0
	outer_hbox.offset_bottom = -6.0
	outer_hbox.add_theme_constant_override("separation", 8)
	row.add_child(outer_hbox)

	# ── Avatar placeholder ────────────────────────────────────────────────────
	# Colored circle panel using avatar_seed for hue.
	var avatar_seed: int = entry.get("avatar_seed", 0)
	var username: String = entry.get("username", "")
	var speaker_member_id: int = entry.get("speaker_member_id", -1)
	# Check if the speaker is an observer (read-only newcomer)
	var is_observer_speaker: bool = speaker_member_id > 0 and ModerationManager.is_observer(speaker_member_id)

	var avatar_panel: Panel = Panel.new()
	avatar_panel.name = "AvatarNode"
	avatar_panel.custom_minimum_size = Vector2(36, 36)
	avatar_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Generate a deterministic hue from avatar_seed
	var hue: float = fmod(float(avatar_seed) / 65536.0, 1.0)
	var avatar_color: Color = Color.from_hsv(hue, 0.55, 0.75)

	var avatar_style: StyleBoxFlat = StyleBoxFlat.new()
	avatar_style.bg_color = avatar_color
	avatar_style.corner_radius_top_left = 18
	avatar_style.corner_radius_top_right = 18
	avatar_style.corner_radius_bottom_right = 18
	avatar_style.corner_radius_bottom_left = 18
	avatar_panel.add_theme_stylebox_override("panel", avatar_style)

	# Abbreviation label (first char of username or "?")
	var abbr_label: Label = Label.new()
	abbr_label.layout_mode = 1
	abbr_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	abbr_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	abbr_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	abbr_label.add_theme_font_size_override("font_size", 13)
	abbr_label.modulate = Color(1.0, 1.0, 1.0, 0.95)
	if username.length() > 0:
		abbr_label.text = username.substr(0, 1)
	else:
		abbr_label.text = "?"
	avatar_panel.add_child(abbr_label)

	outer_hbox.add_child(avatar_panel)

	# ── Content column: username + message ────────────────────────────────────
	var content_vbox: VBoxContainer = VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content_vbox.add_theme_constant_override("separation", 2)
	outer_hbox.add_child(content_vbox)

	# Username/nickname label
	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 4)
	content_vbox.add_child(name_row)

	var name_lbl: Label = Label.new()
	name_lbl.name = "UsernameLabel"
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.clip_text = true
	if username != "":
		name_lbl.text = username
		# Observer members get greyed-out nickname to visually distinguish them
		if is_observer_speaker:
			name_lbl.modulate = Color(0.55, 0.55, 0.60, 0.75)
		else:
			name_lbl.modulate = Color(0.60, 0.85, 1.0, 0.90)
	else:
		name_lbl.text = "群友"
		name_lbl.modulate = Color(0.55, 0.65, 0.75, 0.70)
	name_row.add_child(name_lbl)

	# Observer badge: show "观察中" tag next to nickname (M2-OBS-001)
	if is_observer_speaker:
		var obs_badge: Label = Label.new()
		obs_badge.name = "ObserverBadge"
		obs_badge.text = "观察中"
		obs_badge.add_theme_font_size_override("font_size", 9)
		obs_badge.modulate = Color(0.65, 0.65, 0.70, 0.85)
		name_row.add_child(obs_badge)

	# Actionable indicator (shown in name row to keep layout clean)
	if is_actionable and not is_resolved:
		var indicator: Label = Label.new()
		indicator.add_theme_font_size_override("font_size", 10)
		indicator.text = "❗"
		indicator.modulate = Color(1.0, 0.75, 0.2, 1.0)
		name_row.add_child(indicator)
	elif is_resolved:
		var check: Label = Label.new()
		check.add_theme_font_size_override("font_size", 10)
		check.text = "✓"
		check.modulate = Color(0.5, 0.8, 0.5, 0.7)
		name_row.add_child(check)

	# Pin button: shown for all bubble entries so player can pin any feed message.
	var pin_btn: Button = Button.new()
	pin_btn.name = "PinButton"
	pin_btn.text = "📌"
	pin_btn.add_theme_font_size_override("font_size", 9)
	pin_btn.tooltip_text = "置顶此消息"
	pin_btn.custom_minimum_size = Vector2(20, 0)
	pin_btn.flat = true
	pin_btn.modulate = Color(0.8, 0.85, 0.5, 0.70)
	var capture_entry_id: String = entry["id"]
	var capture_text: String = entry.get("text", "")
	pin_btn.pressed.connect(func():
		_on_pin_feed_entry(capture_entry_id, capture_text)
	)
	name_row.add_child(pin_btn)

	# Message text
	var msg_text: String = entry.get("text", "")
	var entry_has_link: bool = entry.get("has_link", false) or _text_contains_url(msg_text)

	# ── Link row: icon + message (for link-type entries) ─────────────────────
	# Link-type feed entries are visually distinct: blue text + 🔗 icon prefix.
	# Normal entries use the standard grey/white coloring.
	if entry_has_link:
		# Link row container: icon + message label side-by-side
		var link_row: HBoxContainer = HBoxContainer.new()
		link_row.add_theme_constant_override("separation", 3)
		link_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content_vbox.add_child(link_row)

		var link_icon: Label = Label.new()
		link_icon.name = "LinkIcon"
		link_icon.text = "🔗"
		link_icon.add_theme_font_size_override("font_size", 11)
		link_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_resolved:
			link_icon.modulate = Color(0.35, 0.45, 0.60, 0.70)
		else:
			link_icon.modulate = Color(0.30, 0.65, 1.0, 1.0)
		link_row.add_child(link_icon)

		var msg_lbl: Label = Label.new()
		msg_lbl.name = "LinkMessageLabel"
		msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msg_lbl.clip_text = true
		msg_lbl.add_theme_font_size_override("font_size", 12)
		msg_lbl.text = msg_text
		# Blue/cyan color for link messages to distinguish them from normal bubbles
		if is_resolved:
			msg_lbl.modulate = Color(0.35, 0.50, 0.70, 0.70)
		else:
			msg_lbl.modulate = Color(0.45, 0.75, 1.0, 1.0)
		link_row.add_child(msg_lbl)
	else:
		var msg_lbl: Label = Label.new()
		msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msg_lbl.clip_text = true
		msg_lbl.add_theme_font_size_override("font_size", 12)
		msg_lbl.text = msg_text
		if is_resolved:
			msg_lbl.modulate = Color(0.45, 0.50, 0.55, 0.70)
		elif is_actionable:
			msg_lbl.modulate = Color(0.88, 0.91, 0.96, 1.0)
		else:
			msg_lbl.modulate = Color(0.70, 0.74, 0.82, 0.85)
		content_vbox.add_child(msg_lbl)

	# Click handler for actionable items
	var eid: String = entry["id"]
	if is_actionable and not is_resolved:
		row.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_on_feed_item_selected(eid)
		)

# Render a compact single-line chat-style feed row (legacy, replaced by _render_feed_bubble).
# Kept for reference / backward compatibility on legacy loaded entries that use "chat" presentation.
func _render_feed_chat(entry: Dictionary, is_selected: bool, is_actionable: bool, is_resolved: bool) -> void:
	_render_feed_bubble(entry, is_selected, is_actionable, is_resolved)

# Render a compact two-line repost/forward-style feed row (legacy, replaced by _render_feed_bubble).
# Kept for reference / backward compatibility on legacy loaded entries that use "repost" presentation.
func _render_feed_repost(entry: Dictionary, is_selected: bool, is_actionable: bool, is_resolved: bool) -> void:
	_render_feed_bubble(entry, is_selected, is_actionable, is_resolved)

# Render a compact single-line system/notification row (~26px tall).
func _render_feed_system_row(entry: Dictionary, _is_selected: bool, _is_actionable: bool, _is_resolved: bool) -> void:
	var row: Panel = Panel.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.custom_minimum_size = Vector2(0, 26)
	feed_list.add_child(row)

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.12, 0.16, 0.50)
	row.add_theme_stylebox_override("panel", style)

	var lbl: Label = Label.new()
	lbl.layout_mode = 1
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.offset_left = 8.0
	lbl.offset_top = 2.0
	lbl.offset_right = -8.0
	lbl.offset_bottom = -2.0
	lbl.clip_text = true
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.text = entry.get("text", "")
	lbl.modulate = Color(0.60, 0.65, 0.72, 0.80)
	row.add_child(lbl)

func _on_feed_item_selected(entry_id: String) -> void:
	if entry_id in resolved_ids:
		return
	if selected_feed_id == entry_id:
		return  # already selected

	selected_feed_id = entry_id
	_render_feed()

	# Find the event entry
	for entry in feed_items:
		if entry["id"] == entry_id:
			_show_selection_context(entry)
			return

func _show_selection_context(entry: Dictionary) -> void:
	selection_title.text = "💬 " + entry.get("event_data", {}).get("title", "事件")
	selection_text.text = entry.get("event_data", {}).get("text", entry["text"])

	# Clear old choice buttons
	for child in selection_choices.get_children():
		child.queue_free()

	var event_data: Dictionary = entry.get("event_data", {})
	var choices: Array = event_data.get("choices", [])
	var captured_entry_id: String = entry["id"]
	# Prefer per-instance identity for resolution so repeated instances of the
	# same template are resolved independently.  Fall back to template id for
	# legacy entries that predate per-instance IDs.
	var captured_resolve_id: String = entry.get("event_instance_id", "")
	if captured_resolve_id == "":
		captured_resolve_id = entry.get("event_id", "")

	for i in range(choices.size()):
		var choice: Dictionary = choices[i]
		var btn: Button = Button.new()
		btn.text = choice.get("text", "选项 " + str(i + 1))
		btn.add_theme_font_size_override("font_size", 12)
		var captured_i: int = i
		btn.pressed.connect(func():
			_on_choice_selected(captured_entry_id, captured_resolve_id, captured_i)
		)
		selection_choices.add_child(btn)

func _on_choice_selected(entry_id: String, event_id: String, choice_index: int) -> void:
	# Stale-control guard: prevent double-resolution
	if entry_id in resolved_ids:
		return

	# Mark resolved before doing anything else
	resolved_ids[entry_id] = true
	selected_feed_id = ""

	# Mark in feed_items
	for entry in feed_items:
		if entry["id"] == entry_id:
			entry["resolved"] = true
			break

	# Resolve through EventManager
	var result: Dictionary = EventManager.resolve_event(event_id, choice_index)
	if result.has("outcomes"):
		for outcome in result["outcomes"]:
			if outcome.has("stat") and outcome.has("amount"):
				GameState.modify_stat(outcome["stat"], outcome["amount"])

	# ── Action dispatch (M2) ──────────────────────────────────────────────────
	# If the chosen option has an 'action' field, dispatch the corresponding
	# real management action via ModerationManager. Options without an action
	# field retain existing stat-only behavior (backward compatible).
	if result.has("choice"):
		var chosen: Dictionary = result["choice"]
		if chosen.has("action"):
			# Retrieve the event_data from the feed entry so we can resolve
			# member references (member1, member2) to their actual IDs.
			var action_event_data: Dictionary = {}
			for ae_entry in feed_items:
				if ae_entry["id"] == entry_id:
					action_event_data = ae_entry.get("event_data", {})
					break
			_dispatch_action(chosen["action"], action_event_data)

	# Check if this event resolution triggers a publicity/promotion surge.
	# Publicity events (viral_post, influencer_shoutout, group_collab, etc.)
	# resolved positively should drive visible application inflow instead of
	# (or in addition to) direct member_count bumps.
	_check_publicity_surge_from_resolution(entry_id, choice_index)

	# Do NOT advance the day here – multiple items can be resolved within
	# one logical day without triggering duplicate day decay.
	# Day advancement is handled exclusively by the pacing timer in GameState.

	# Reset selection panel to idle
	_clear_selection_panel()

	# Update feed to reflect resolved state
	_render_feed()

	# Push resolution note to admin log
	_push_admin_log("Day " + str(GameState.current_day) + ": 处理完成事项")

	# If all unresolved items are gone, show idle state (no new surfacing here;
	# next day's auto-progression will surface a fresh batch).
	if not _has_unresolved_events():
		_push_feed_idle()

## Returns true if the given text contains a URL pattern.
## Detects http:// and https:// URLs as well as common bracket-wrapped formats
## like [http://...] used in dialogue templates.
static func _text_contains_url(text: String) -> bool:
	return "http://" in text or "https://" in text

## Dispatch a real management action from an event choice's 'action' field.
##
## Supported action types:
##   add_rule    – ModerationManager.add_rule(action.text)
##   edit_rule   – ModerationManager.edit_rule(action.rule_id, action.text)
##   remove_rule – ModerationManager.remove_rule(action.rule_id)
##   temp_ban    – ModerationManager.apply_temp_ban(resolved_member_id, action.duration)
##   kick        – ModerationManager.kick_member(resolved_member_id)
##   global_mute – ModerationManager.apply_global_mute(action.duration) [M2 global-mute feature]
##
## 'target' in ban/kick actions is a speaker_role ("member1" | "member2") resolved
## to the actual member_id from event_data at dispatch time.
##
## Choices without an 'action' field are left unchanged (backward compatible).
func _dispatch_action(action: Dictionary, event_data: Dictionary) -> void:
	var action_type: String = action.get("type", "")
	match action_type:
		"add_rule":
			var rule_text: String = action.get("text", "")
			if rule_text != "":
				ModerationManager.add_rule(rule_text)

		"edit_rule":
			var rule_id: String = action.get("rule_id", "")
			var new_text: String = action.get("text", "")
			if rule_id != "" and new_text != "":
				ModerationManager.edit_rule(rule_id, new_text)

		"remove_rule":
			var rule_id: String = action.get("rule_id", "")
			if rule_id != "":
				ModerationManager.remove_rule(rule_id)

		"temp_ban":
			var target_role: String = action.get("target", "member1")
			var duration: int = action.get("duration", 3)
			var target_member: Dictionary = _resolve_turn_speaker_member(target_role, event_data)
			if not target_member.is_empty():
				var target_id: int = target_member.get("id", -1)
				if target_id != -1:
					ModerationManager.apply_temp_ban(target_id, duration)

		"kick":
			var target_role: String = action.get("target", "member1")
			var target_member: Dictionary = _resolve_turn_speaker_member(target_role, event_data)
			if not target_member.is_empty():
				var target_id: int = target_member.get("id", -1)
				if target_id != -1:
					ModerationManager.kick_member(target_id)

		"global_mute":
			# global_mute action — handled by M2 global-mute feature (ModerationManager.apply_global_mute).
			# Guard against method not yet existing for forward-compatibility in this feature.
			var duration: int = action.get("duration", 1)
			if ModerationManager.has_method("apply_global_mute"):
				ModerationManager.apply_global_mute(duration)

		"trigger_vote":
			# trigger_vote action — dispatch to VoteManager to create a vote (M3-VOT-002).
			# action fields: topic (String), options (Array), result_action (Dictionary, optional)
			if VoteManager.has_method("create_vote"):
				var vote_topic: String = action.get("topic", "群内投票")
				var vote_options: Array = action.get("options", ["赞成", "反对", "弃权"])
				var vote_result_action: Dictionary = action.get("result_action", {})
				var new_vote: Dictionary = VoteManager.create_vote(vote_topic, vote_options, vote_result_action)
				_push_admin_log("🗳 发起投票：" + vote_topic + " (ID: " + new_vote.get("vote_id", "?") + ")")
				# Notify feed about the vote being created
				_push_feed_system("📊 新投票已创建：" + vote_topic)

		_:
			# Unknown action type: log and ignore (forward-compatible).
			_push_admin_log("⚠ 未知管理动作类型: " + action_type)

func _clear_selection_panel() -> void:
	selection_title.text = "💬 等待选择事项..."
	selection_text.text = "从上方群聊列表点击可处理的事项。"
	for child in selection_choices.get_children():
		child.queue_free()

## Check if the resolved event should trigger a publicity/promotion surge.
## Surge fires ONLY for explicitly authored publicity/promotion event IDs.
## Generic growth events (anniversary, lurker_awakening, knowledge_sharing,
## old_member_return, nostalgia_post, member_achievement, etc.) must NOT fire
## a surge regardless of which choice the player selects.
func _check_publicity_surge_from_resolution(entry_id: String, _choice_index: int) -> void:
	# Find the feed entry to inspect event data
	var event_data: Dictionary = {}
	for entry in feed_items:
		if entry["id"] == entry_id:
			event_data = entry.get("event_data", {})
			break

	if event_data.is_empty():
		return

	var event_id_template: String = event_data.get("id", "")

	# Publicity/promotion event IDs that drive application surges.
	# ONLY these specific events trigger a surge; no fallback to category+choice.
	# Removed: undercover_reporter (moderation), competitor_group (drama) –
	# these are not publicity/promotion behaviors.
	const PUBLICITY_EVENT_IDS: Array = [
		"viral_post",
		"influencer_shoutout",
		"group_collab",
		"qa_session",
		"expert_join",
		"offline_meetup"
	]

	# Surge fires only when an explicitly listed publicity event was resolved.
	# choice_index is not used as a gate to avoid spurious surges from
	# unrelated growth events (anniversary, lurker_awakening, etc.).
	if event_id_template in PUBLICITY_EVENT_IDS:
		ModerationManager.trigger_publicity_surge()

func _refresh_feed_from_pending() -> void:
	var pending: Array[Dictionary] = EventManager.get_pending_events()

	# Deduplicate by per-instance identity (instance_id) so that repeated
	# occurrences of the same event template each get their own feed entry.
	# Fall back to template id for legacy pending items that predate this fix.
	var existing_instance_ids: Dictionary = {}
	for entry in feed_items:
		if entry.get("actionable", false) and not entry.get("resolved", false):
			var iid: String = entry.get("event_instance_id", "")
			if iid != "":
				existing_instance_ids[iid] = true
			else:
				# Legacy entry without instance_id – key by template id to avoid
				# double-adding it on the first refresh after upgrade.
				var eid: String = entry.get("event_id", "")
				if eid != "":
					existing_instance_ids["__legacy__" + eid] = true

	for pe in pending:
		var iid: String = pe.get("instance_id", "")
		if iid != "" and iid in existing_instance_ids:
			continue
		if iid == "":
			# Legacy pending item without instance_id: fall back to template id.
			var eid: String = pe.get("id", "")
			if ("__legacy__" + eid) in existing_instance_ids:
				continue
		_push_feed_event(pe)

func _on_inbox_updated() -> void:
	_refresh_feed_from_pending()

# Handle a delayed consequence becoming visible in the feed.
func _on_delayed_consequence_fired(outcome: Dictionary) -> void:
	var stat: String = outcome.get("stat", "")
	var amount: int = outcome.get("amount", 0)
	var sign_str: String = "+" if amount >= 0 else ""
	_push_feed_system("⏰ 延迟影响触发: " + stat + " " + sign_str + str(amount))

# ─────────────────────────────────────────────────────────────────────────────
# Roster pane
# ─────────────────────────────────────────────────────────────────────────────

func _refresh_roster() -> void:
	for child in roster_list.get_children():
		child.queue_free()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	roster_count.text = str(members.size()) + "人"

	# Validate that the selected member is still in the active roster.
	# If not, clear or deterministically retarget selection.
	if selected_roster_member_id != -1:
		var still_active: bool = false
		for m in members:
			if m["id"] == selected_roster_member_id:
				still_active = true
				break
		if not still_active:
			_invalidate_roster_selection()

	var display_count: int = min(members.size(), 30)
	for i in range(display_count):
		var member: Dictionary = members[i]
		var member_id: int = member.get("id", -1)

		var row: Panel = Panel.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var style: StyleBoxFlat = StyleBoxFlat.new()
		if member_id == selected_roster_member_id:
			style.bg_color = Color(0.25, 0.42, 0.62, 0.90)
		else:
			style.bg_color = Color(0.18, 0.21, 0.30, 0.80)
		style.corner_radius_top_left = 5
		style.corner_radius_top_right = 5
		style.corner_radius_bottom_right = 5
		style.corner_radius_bottom_left = 5
		row.add_theme_stylebox_override("panel", style)

		var lbl: Label = Label.new()
		lbl.layout_mode = 1
		lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lbl.offset_left = 8.0
		lbl.offset_top = 2.0
		lbl.offset_right = -8.0
		lbl.offset_bottom = -2.0
		lbl.add_theme_font_size_override("font_size", 12)
		var prefix: String = "● " if member_id == selected_roster_member_id else "  "
		# Show observer badge for read-only newcomers (VAL-MOD-008)
		var observer_suffix: String = ""
		if ModerationManager.is_observer(member_id):
			var days_left: int = ModerationManager.get_observer_remaining_days(member_id)
			observer_suffix = " 👁[" + str(days_left) + "d]"
		# Show admin badge for admin members
		var admin_prefix: String = "🛡" if ModerationManager.is_admin(member_id) else ""
		lbl.text = prefix + admin_prefix + member.get("username", "群友") + observer_suffix
		row.add_child(lbl)

		row.custom_minimum_size = Vector2(0, 28)

		# Wire click handler with stable member ID capture (not row index).
		var captured_id: int = member_id
		row.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_on_roster_row_selected(captured_id)
		)

		roster_list.add_child(row)

	if members.size() > 30:
		var more: Label = Label.new()
		more.text = "… 共 " + str(members.size()) + " 人"
		more.add_theme_font_size_override("font_size", 11)
		more.modulate = Color(0.7, 0.7, 0.7, 1.0)
		roster_list.add_child(more)

	# Update selected target label.
	_update_roster_selected_label()
	# Update moderation button visibility.
	_update_moderation_buttons()
	# Refresh the three supplementary lists.
	_refresh_admin_list()
	_refresh_ban_list()
	_refresh_observer_list()


## Refresh the admin list section in the right pane.
func _refresh_admin_list() -> void:
	if admin_list_container == null:
		return
	for child in admin_list_container.get_children():
		child.queue_free()

	var admins: Array[Dictionary] = ModerationManager.admin_members
	var has_admins: bool = not admins.is_empty()
	if admin_list_label != null:
		admin_list_label.visible = has_admins
	if admin_list_scroll != null:
		admin_list_scroll.visible = has_admins

	for entry in admins:
		var member_id: int = entry.get("member_id", -1)
		var member: Dictionary = MemberGenerator.get_member(member_id)
		var username: String = member.get("username", "管理员") if not member.is_empty() else "管理员"
		var lbl: Label = Label.new()
		lbl.text = "🛡 " + username
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = Color(0.7, 0.85, 1.0, 1.0)
		admin_list_container.add_child(lbl)

## Refresh the ban list section in the right pane.
func _refresh_ban_list() -> void:
	if ban_list_container == null:
		return
	for child in ban_list_container.get_children():
		child.queue_free()

	var bans: Array[Dictionary] = ModerationManager.active_bans
	var has_bans: bool = not bans.is_empty()
	if ban_list_label != null:
		ban_list_label.visible = has_bans
	if ban_list_scroll != null:
		ban_list_scroll.visible = has_bans

	for ban in bans:
		var member_id: int = ban.get("member_id", -1)
		var member_data: Dictionary = ban.get("member_data", {})
		var username: String = member_data.get("username", "成员")
		var is_permanent: bool = ban.get("permanent", false)
		var lbl: Label = Label.new()
		if is_permanent:
			lbl.text = "🔇 " + username + " (永久)"
		else:
			var remaining: int = ModerationManager.get_ban_remaining_days(member_id)
			lbl.text = "🔇 " + username + " (剩余 " + str(remaining) + " 天)"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = Color(0.9, 0.6, 0.6, 1.0)
		ban_list_container.add_child(lbl)

## Refresh the observer/newcomer list section in the right pane.
func _refresh_observer_list() -> void:
	if observer_list_container == null:
		return
	for child in observer_list_container.get_children():
		child.queue_free()

	var observers: Array[Dictionary] = ModerationManager.observer_members
	var has_observers: bool = not observers.is_empty()
	if observer_list_label != null:
		observer_list_label.visible = has_observers
	if observer_list_scroll != null:
		observer_list_scroll.visible = has_observers

	for obs in observers:
		var member_id: int = obs.get("member_id", -1)
		var username: String = obs.get("username", "新人")
		var remaining: int = ModerationManager.get_observer_remaining_days(member_id)
		var lbl: Label = Label.new()
		lbl.text = "👁 " + username + " (观察中, 剩余 " + str(remaining) + " 天)"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = Color(0.6, 0.75, 0.85, 1.0)
		observer_list_container.add_child(lbl)


func _on_roster_row_selected(member_id: int) -> void:
	# Single-target selection: clicking the same member deselects; clicking
	# another replaces the previous selection.
	if selected_roster_member_id == member_id:
		selected_roster_member_id = -1
	else:
		selected_roster_member_id = member_id
	_refresh_roster()
	_update_btn_appoint_admin_label()


func _update_roster_selected_label() -> void:
	if roster_selected_label == null:
		return
	if selected_roster_member_id == -1:
		roster_selected_label.text = "未选择成员"
		roster_selected_label.modulate = Color(0.6, 0.6, 0.6, 1.0)
	else:
		var member: Dictionary = MemberGenerator.get_member(selected_roster_member_id)
		if member.is_empty():
			roster_selected_label.text = "未选择成员"
			roster_selected_label.modulate = Color(0.6, 0.6, 0.6, 1.0)
		else:
			roster_selected_label.text = "▶ " + member.get("username", "群友") + "（已选中）"
			roster_selected_label.modulate = Color(0.6, 0.9, 1.0, 1.0)


func _update_moderation_buttons() -> void:
	if moderation_buttons == null:
		return
	# Ban and kick require an active selection.
	var has_selection: bool = selected_roster_member_id != -1
	if btn_ban != null:
		btn_ban.disabled = not has_selection
	if btn_kick != null:
		btn_kick.disabled = not has_selection
	# Open DM requires an active selection.
	if btn_open_dm != null:
		btn_open_dm.disabled = not has_selection
	# Open registration is toggled; disable if already open.
	if btn_open_reg != null:
		btn_open_reg.disabled = ModerationManager.registration_open
	# Appoint admin requires an active selection.
	if btn_appoint_admin != null:
		btn_appoint_admin.disabled = not has_selection


# Clear or deterministically retarget selection when the selected member leaves
# the active roster.  Current policy: clear to -1 (no selection).
# The next milestone worker can add retarget-to-next-member logic here.
func _invalidate_roster_selection() -> void:
	selected_roster_member_id = -1
	_update_roster_selected_label()

func _on_member_joined(member: Dictionary) -> void:
	# Synchronize aggregate member count from the canonical MemberGenerator roster.
	# This covers join paths not routed through ModerationManager (e.g. event
	# outcomes, morale-triggered joins, or future growth paths).
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()
	_refresh_roster()
	_push_feed_system("🟢 " + member.get("username", "新成员") + " 加入了群组")

func _on_member_left(member: Dictionary) -> void:
	# If the departing member is currently selected, invalidate selection first
	# before refreshing the roster so the UI never points to a stale target.
	var leaving_id: int = member.get("id", -1)
	if leaving_id != -1 and leaving_id == selected_roster_member_id:
		_invalidate_roster_selection()
	# If the departing member was the active DM counterpart, close the DM thread.
	if leaving_id != -1:
		_close_dm_if_counterpart_left(leaving_id)
	# Clean up observer state if this observer left via morale departure or
	# other path not routed through ModerationManager (which cleans up itself).
	if leaving_id != -1 and ModerationManager.is_observer(leaving_id):
		ModerationManager._remove_observer_record(leaving_id)
	# Synchronize aggregate member count from the canonical MemberGenerator roster.
	# This covers departure paths not routed through ModerationManager (e.g. event
	# outcomes, morale-triggered departures, or future removal paths).
	GameState.member_count = MemberGenerator.get_member_count()
	GameState.stats_changed.emit()
	_refresh_roster()
	_push_feed_system("🔴 " + member.get("username", "成员") + " 离开了群组")

# ─────────────────────────────────────────────────────────────────────────────
# Moderation action handlers
# ─────────────────────────────────────────────────────────────────────────────

func _on_btn_ban_pressed() -> void:
	if selected_roster_member_id == -1:
		return
	# Show the ban duration selection panel instead of applying a hardcoded 3-day ban.
	if ban_duration_panel != null:
		ban_duration_panel.visible = true

# ── Ban duration handlers ─────────────────────────────────────────────────────

func _apply_ban_with_duration(duration_days: int) -> void:
	if selected_roster_member_id == -1:
		return
	var ok: bool = ModerationManager.apply_temp_ban(selected_roster_member_id, duration_days)
	if ok:
		selected_roster_member_id = -1
		_refresh_roster()
	if ban_duration_panel != null:
		ban_duration_panel.visible = false

func _on_ban_duration_1day_pressed() -> void:
	_apply_ban_with_duration(1)

func _on_ban_duration_3days_pressed() -> void:
	_apply_ban_with_duration(3)

func _on_ban_duration_7days_pressed() -> void:
	_apply_ban_with_duration(7)

func _on_ban_duration_permanent_pressed() -> void:
	if selected_roster_member_id == -1:
		return
	var ok: bool = ModerationManager.apply_permanent_ban(selected_roster_member_id)
	if ok:
		selected_roster_member_id = -1
		_refresh_roster()
	if ban_duration_panel != null:
		ban_duration_panel.visible = false

func _on_ban_duration_cancel_pressed() -> void:
	if ban_duration_panel != null:
		ban_duration_panel.visible = false

func _on_btn_kick_pressed() -> void:
	if selected_roster_member_id == -1:
		return
	var ok: bool = ModerationManager.kick_member(selected_roster_member_id)
	if ok:
		selected_roster_member_id = -1
		_refresh_roster()

func _on_btn_invite_pressed() -> void:
	ModerationManager.invite_newcomer()

func _on_btn_open_reg_pressed() -> void:
	if not ModerationManager.registration_open:
		ModerationManager.open_registration()
		_update_registration_status()
		_update_moderation_buttons()

func _on_btn_add_join_req_pressed() -> void:
	ModerationManager.add_join_request()
	_refresh_join_requests()

# ─────────────────────────────────────────────────────────────────────────────
# Moderation signal handlers → feed/roster/stats/notification propagation
# (exactly once per action – signals fire once from ModerationManager)
# ─────────────────────────────────────────────────────────────────────────────

func _on_member_banned(member: Dictionary, duration_days: int) -> void:
	var banned_id: int = member.get("id", -1)
	# If the banned member was the active DM counterpart, close the DM thread.
	if banned_id != -1:
		_close_dm_if_counterpart_left(banned_id)
	_push_feed_system(
		"🔇 " + member.get("username", "成员") + " 临时封禁 " + str(duration_days) + " 天"
	)
	_show_notification(member.get("username", "成员") + " 已被临时封禁")
	_refresh_roster()
	_update_registration_status()

func _on_member_permanently_banned(member: Dictionary) -> void:
	var banned_id: int = member.get("id", -1)
	if banned_id != -1:
		_close_dm_if_counterpart_left(banned_id)
	_push_feed_system(
		"⛔ " + member.get("username", "成员") + " 永久封禁"
	)
	_show_notification(member.get("username", "成员") + " 已被永久封禁")
	_refresh_roster()
	_update_registration_status()

func _on_member_ban_expired(member: Dictionary) -> void:
	_push_feed_system("🔓 " + member.get("username", "成员") + " 封禁已解除，已恢复")
	_show_notification(member.get("username", "成员") + " 封禁已解除")
	_refresh_roster()

func _on_member_kicked(member: Dictionary) -> void:
	var kicked_id: int = member.get("id", -1)
	# If the kicked member was the active DM counterpart, close the DM thread.
	if kicked_id != -1:
		_close_dm_if_counterpart_left(kicked_id)
	_push_feed_system("🚫 " + member.get("username", "成员") + " 已被踢出群组")
	_show_notification(member.get("username", "成员") + " 已被踢出")
	_refresh_roster()

func _on_newcomer_invited(member: Dictionary) -> void:
	# member_joined signal from MemberGenerator already handles feed + roster.
	# We add a distinct notification here.
	_show_notification("已邀请新成员：" + member.get("username", "新人"))
	_update_stats_bar()

func _on_registration_opened(duration_days: int) -> void:
	_push_feed_system("📢 开放注册！持续 " + str(duration_days) + " 天")
	_show_notification("开放注册已启动")
	_update_registration_status()
	_update_moderation_buttons()

func _on_registration_closed() -> void:
	_push_feed_system("🔒 开放注册已结束")
	_show_notification("开放注册已结束")
	_update_registration_status()
	_update_moderation_buttons()

func _on_join_request_received(_applicant: Dictionary) -> void:
	_refresh_join_requests()

func _on_join_request_approved(applicant: Dictionary) -> void:
	# member_joined signal from MemberGenerator already handles feed + roster.
	_show_notification("已批准加入：" + applicant.get("username", "申请人"))
	_refresh_join_requests()
	_update_stats_bar()

func _on_applicant_auto_admitted(applicant: Dictionary) -> void:
	# Auto-admission during open registration: member_joined already handles
	# feed + roster refresh via MemberGenerator signal.  Add a distinct
	# notification so the player sees the open-registration path fired.
	_show_notification("🚀 开放注册：" + applicant.get("username", "申请人") + " 已自动加入")
	_refresh_join_requests()
	_update_stats_bar()

func _on_observer_admitted(member: Dictionary) -> void:
	# Observer-admitted during open registration: show observer status notification.
	# The member_joined signal already added a feed entry; we add a status note.
	_push_feed_system(
		"👁 " + member.get("username", "新成员") + " 以观察者身份加入（" + str(ModerationManager.OBSERVER_DURATION_DAYS) + " 天后可发帖）"
	)
	_refresh_roster()

func _on_observer_promoted(member: Dictionary) -> void:
	# Observer period ended – member is now a full participant.
	var username: String = member.get("username", "成员")
	_push_feed_system("🎓 " + username + " 观察期结束，已升为正式成员，可以正常发帖！")
	_show_notification(username + " 观察期结束，升为正式成员")
	_refresh_roster()

func _on_publicity_surge(new_request_count: int) -> void:
	# Publicity/promotion drove a visible increase in join applications.
	_push_feed_system("📣 宣传效果！新增 " + str(new_request_count) + " 条入群申请")
	_show_notification("宣传推广：" + str(new_request_count) + " 人申请加入！")
	_refresh_join_requests()

func _on_global_mute_started(duration_days: int) -> void:
	_push_feed_system("🔇 全员禁言已开始，持续 " + str(duration_days) + " 天")
	_show_notification("全员禁言中！群聊消息被屏蔽")

func _on_global_mute_ended() -> void:
	_push_feed_system("🔊 全员禁言已解除，群聊恢复正常")
	_show_notification("禁言结束，群聊恢复")

# ─────────────────────────────────────────────────────────────────────────────
# Rules pane – mutable group rules (VAL-MOD-007)
# ─────────────────────────────────────────────────────────────────────────────

## Rebuild the visible rules list from canonical ModerationManager.group_rules.
## Called on ready, on rules_changed signal, and after any rule mutation.
## Removed rules never linger after this refresh.
func _refresh_rules_panel() -> void:
	if rules_list == null:
		return
	for child in rules_list.get_children():
		child.queue_free()

	var rules: Array[Dictionary] = ModerationManager.get_rules()
	if rules.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "（暂无群规）"
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.modulate = Color(0.6, 0.6, 0.6, 1.0)
		rules_list.add_child(empty_lbl)
		return

	for i in range(rules.size()):
		var rule: Dictionary = rules[i]
		var rule_id: String = rule.get("rule_id", "")
		var rule_text: String = rule.get("text", "")

		# Each rule row: index label + text + edit btn + remove btn
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 3)

		var idx_lbl: Label = Label.new()
		idx_lbl.text = str(i + 1) + "."
		idx_lbl.add_theme_font_size_override("font_size", 11)
		idx_lbl.modulate = Color(0.7, 0.8, 1.0, 1.0)
		idx_lbl.custom_minimum_size = Vector2(18, 0)
		row.add_child(idx_lbl)

		var text_lbl: Label = Label.new()
		text_lbl.text = rule_text
		text_lbl.add_theme_font_size_override("font_size", 11)
		text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_lbl.clip_text = true
		row.add_child(text_lbl)

		# Edit button
		var edit_btn: Button = Button.new()
		edit_btn.text = "✏"
		edit_btn.add_theme_font_size_override("font_size", 10)
		edit_btn.custom_minimum_size = Vector2(24, 0)
		edit_btn.tooltip_text = "编辑此规则"
		var captured_rule_id: String = rule_id
		var captured_rule_text: String = rule_text
		edit_btn.pressed.connect(func():
			_on_edit_rule_pressed(captured_rule_id, captured_rule_text)
		)
		row.add_child(edit_btn)

		# Remove button
		var remove_btn: Button = Button.new()
		remove_btn.text = "✕"
		remove_btn.add_theme_font_size_override("font_size", 10)
		remove_btn.custom_minimum_size = Vector2(24, 0)
		remove_btn.tooltip_text = "删除此规则"
		var captured_rid: String = rule_id
		remove_btn.pressed.connect(func():
			_on_remove_rule_pressed(captured_rid)
		)
		row.add_child(remove_btn)

		rules_list.add_child(row)

## Handler: add a new rule from the RulesInput field.
## If _editing_rule_id is set, performs an in-place edit (preserving rule_id)
## via ModerationManager.edit_rule() instead of a destructive remove-then-add.
func _on_btn_add_rule_pressed() -> void:
	if rules_input == null:
		return
	var text: String = rules_input.text.strip_edges()
	if text.is_empty():
		return
	if _editing_rule_id != "":
		# Edit path: mutate the existing rule in place, preserving its rule_id.
		ModerationManager.edit_rule(_editing_rule_id, text)
		_editing_rule_id = ""
	else:
		# Add path: create a new rule with a new rule_id.
		ModerationManager.add_rule(text)
	rules_input.text = ""
	# rules_changed signal triggers _refresh_rules_panel automatically.

## Handler: edit an existing rule inline.
## Loads existing text into the input field and stores the rule_id so the
## next submit calls edit_rule() (in-place mutation) instead of add_rule().
## The rule remains in the list (with its stable rule_id) until confirmed.
func _on_edit_rule_pressed(rule_id: String, current_text: String) -> void:
	if rules_input == null:
		return
	# Store the rule_id being edited – the add handler will call edit_rule().
	_editing_rule_id = rule_id
	# Load the current text into the input field for the player to revise.
	rules_input.text = current_text
	# Do NOT remove the rule here; edit_rule() will mutate it in place.
	# This preserves the rule_id identity (no remove-then-add).

## Handler: remove a rule.
func _on_remove_rule_pressed(rule_id: String) -> void:
	ModerationManager.remove_rule(rule_id)
	# rules_changed signal triggers refresh.

# ─────────────────────────────────────────────────────────────────────────────
# Registration status display
# ─────────────────────────────────────────────────────────────────────────────

func _update_registration_status() -> void:
	if registration_status == null:
		return
	if ModerationManager.registration_open:
		var remaining: int = ModerationManager.get_registration_remaining_days()
		registration_status.text = "📢 开放注册中（剩余 " + str(remaining) + " 天）"
		registration_status.modulate = Color(0.4, 1.0, 0.6, 1.0)
		registration_status.visible = true
	else:
		registration_status.text = "注册：已关闭"
		registration_status.modulate = Color(0.6, 0.6, 0.6, 1.0)
		registration_status.visible = true

# ─────────────────────────────────────────────────────────────────────────────
# Join request queue display
# ─────────────────────────────────────────────────────────────────────────────

func _refresh_join_requests() -> void:
	if join_requests_list == null:
		return
	for child in join_requests_list.get_children():
		child.queue_free()

	var requests: Array[Dictionary] = ModerationManager.join_requests
	if requests.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "（无待审请求）"
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.modulate = Color(0.6, 0.6, 0.6, 1.0)
		join_requests_list.add_child(empty_lbl)
		return

	for req in requests:
		var applicant: Dictionary = req.get("applicant", {})
		var req_id: String = req.get("request_id", "")
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var lbl: Label = Label.new()
		lbl.text = applicant.get("username", "申请人")
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		# Only show the approve button if not already admitted (stale-path guard).
		if not ModerationManager.is_request_admitted(req_id):
			var approve_btn: Button = Button.new()
			approve_btn.text = "批准"
			approve_btn.add_theme_font_size_override("font_size", 11)
			var captured_req_id: String = req_id
			approve_btn.pressed.connect(func():
				var admitted: bool = ModerationManager.approve_join_request(captured_req_id)
				if admitted:
					_refresh_join_requests()
			)
			row.add_child(approve_btn)

		join_requests_list.add_child(row)

# ─────────────────────────────────────────────────────────────────────────────
# Admin / DM pane
# ─────────────────────────────────────────────────────────────────────────────

## Open a DM thread for the selected roster member.
## Preserves all surrounding shell state (unresolved counts, feed selection,
## notification context) – only the DM pane content changes.
func _on_btn_open_dm_pressed() -> void:
	if selected_roster_member_id == -1:
		return
	_open_dm_context(selected_roster_member_id)

# ─────────────────────────────────────────────────────────────────────────────
# Vote creation panel (M3-vote-system)
# ─────────────────────────────────────────────────────────────────────────────

## Open the vote creation panel so the player can initiate a group vote.
func _on_btn_create_vote_pressed() -> void:
	vote_topic_input.text = ""
	vote_status_label.text = ""
	vote_create_panel.visible = true

## Confirm vote creation: create a vote via VoteManager with default options.
## The vote stays active; NPC members have already voted in create_vote().
## The vote will auto-close after expire_day via check_vote_expirations() on day advance.
func _on_btn_confirm_vote_pressed() -> void:
	var topic: String = vote_topic_input.text.strip_edges()
	if topic.is_empty():
		vote_status_label.text = "⚠ 请输入投票主题"
		return

	var options: Array = ["赞成", "反对", "弃权"]
	var new_vote: Dictionary = VoteManager.create_vote(topic, options, {})

	vote_status_label.text = "✅ 投��已发起！共 " + str(new_vote["votes"].size()) + " 位成员参与"

	_push_feed_system("📊 新投票：" + topic)
	_push_admin_log("🗳 玩家发起投票：" + topic + "（ID: " + new_vote.get("vote_id", "?") + "）（将在 " + str(VoteManager.DEFAULT_EXPIRE_DAYS) + " 天后自动结算）")

	# Vote stays active; do NOT close immediately.
	# NPC votes were collected in create_vote(). The vote will expire via
	# VoteManager.check_vote_expirations() called each day in on_day_advanced().
	await get_tree().process_frame
	vote_create_panel.visible = false

## Cancel vote creation panel.
func _on_btn_cancel_vote_pressed() -> void:
	vote_create_panel.visible = false

# ─────────────────────────────────────────────────────────────────────────────
# NPC Admin system handlers (M3-npc-admin)
# ─────────────────────────────────────────────────────────────────────────────

## Handler: appoint/revoke admin for the selected roster member.
## If the member is already admin, this revokes the admin.
## If not admin, this appoints them.
func _on_btn_appoint_admin_pressed() -> void:
	if selected_roster_member_id == -1:
		return
	if ModerationManager.is_admin(selected_roster_member_id):
		# Already admin – revoke
		ModerationManager.revoke_admin(selected_roster_member_id)
	else:
		# Not admin – appoint
		ModerationManager.appoint_admin(selected_roster_member_id)
	_refresh_roster()
	_update_btn_appoint_admin_label()

## Update the appoint-admin button label to reflect whether the selected member
## is currently an admin (toggles between 任命 and 撤销管理员).
func _update_btn_appoint_admin_label() -> void:
	if btn_appoint_admin == null:
		return
	if selected_roster_member_id == -1:
		btn_appoint_admin.text = "🛡任命管理员"
	elif ModerationManager.is_admin(selected_roster_member_id):
		btn_appoint_admin.text = "🚫撤销管理员"
	else:
		btn_appoint_admin.text = "🛡任命管理员"

## Signal handler: admin was appointed.
func _on_admin_appointed(member: Dictionary) -> void:
	_push_feed_system("🛡 " + member.get("username", "成员") + " 已被任命为管理员")
	_show_notification(member.get("username", "成员") + " 已成为管理员")
	_refresh_roster()
	_update_btn_appoint_admin_label()

## Signal handler: admin was revoked.
func _on_admin_revoked(member: Dictionary) -> void:
	var name: String = member.get("username", "成员")
	_push_feed_system("🚫 " + name + " 的管理员权限已被撤销")
	_show_notification(name + " 管理员权限已撤销")
	_refresh_roster()
	_update_btn_appoint_admin_label()

## Signal handler: admin NPC performed an autonomous action.
func _on_admin_action_taken(_admin_member: Dictionary, action_text: String) -> void:
	_push_feed_system(action_text)
	_refresh_roster()
	_refresh_join_requests()
	_refresh_pinned_panel()

# ─────────────────────────────────────────────────────────────────────────────
# Pinned messages (M3-pin-messages)
# ─────────────────────────────────────────────────────────────────────────────

## Handler: player clicks the pin button on a feed bubble.
func _on_pin_feed_entry(feed_id: String, text: String) -> void:
	ModerationManager.pin_message(feed_id, "群主", text)

## Signal handler: a message was pinned.
func _on_message_pinned(_pin_entry: Dictionary) -> void:
	_refresh_pinned_panel()

## Signal handler: a message was unpinned.
func _on_message_unpinned(_pin_id: String) -> void:
	_refresh_pinned_panel()

## Rebuild the PinnedPanel dynamic list from ModerationManager.pinned_messages.
## Replaces the old static PinnedContent label with one row per pinned message.
## Each row shows the pinned text and an unpin (✕) button.
func _refresh_pinned_panel() -> void:
	if pinned_list == null:
		return
	for child in pinned_list.get_children():
		child.queue_free()

	var pins: Array = ModerationManager.get_pinned_messages()
	if pins.is_empty():
		var placeholder: Label = Label.new()
		placeholder.name = "PinnedPlaceholder"
		placeholder.text = "欢迎加入本群！请遵守群规，文明交流。"
		placeholder.add_theme_font_size_override("font_size", 11)
		placeholder.modulate = Color(0.70, 0.80, 0.65, 0.85)
		placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pinned_list.add_child(placeholder)
		return

	for pin in pins:
		var pin_id: String = pin.get("pin_id", "")
		var pin_text: String = pin.get("text", "")
		var pinned_by: String = pin.get("pinned_by", "")

		var row: HBoxContainer = HBoxContainer.new()
		row.name = "PinRow"
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)

		var icon_lbl: Label = Label.new()
		icon_lbl.text = "📌"
		icon_lbl.add_theme_font_size_override("font_size", 11)
		icon_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon_lbl)

		var text_lbl: Label = Label.new()
		text_lbl.name = "PinText"
		text_lbl.text = pin_text
		text_lbl.add_theme_font_size_override("font_size", 11)
		text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_lbl.clip_text = true
		text_lbl.modulate = Color(0.85, 0.95, 0.80, 0.95)
		row.add_child(text_lbl)

		# Show pinner attribution
		if pinned_by != "":
			var by_lbl: Label = Label.new()
			by_lbl.name = "PinBy"
			by_lbl.text = pinned_by
			by_lbl.add_theme_font_size_override("font_size", 9)
			by_lbl.modulate = Color(0.55, 0.65, 0.55, 0.70)
			by_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(by_lbl)

		var unpin_btn: Button = Button.new()
		unpin_btn.name = "UnpinButton"
		unpin_btn.text = "✕"
		unpin_btn.add_theme_font_size_override("font_size", 10)
		unpin_btn.custom_minimum_size = Vector2(20, 0)
		unpin_btn.flat = true
		unpin_btn.tooltip_text = "取消置顶"
		unpin_btn.modulate = Color(0.85, 0.55, 0.55, 0.80)
		var captured_pin_id: String = pin_id
		unpin_btn.pressed.connect(func():
			ModerationManager.unpin_message(captured_pin_id)
		)
		row.add_child(unpin_btn)

		pinned_list.add_child(row)

## Activate a per-counterpart DM thread without touching any other shell state.
func _open_dm_context(member_id: int) -> void:
	var member: Dictionary = MemberGenerator.get_member(member_id)
	if member.is_empty():
		return

	dm_active_member_id = member_id
	var username: String = member.get("username", "群友")
	dm_counterpart = username  # keep legacy field in sync

	_refresh_dm_pane()
	_update_dm_actions_state()

## Refresh the AdminLog area to show either the active DM thread or the
## background admin/moderation history.
## Does NOT touch feed_items, resolved_ids, selected_feed_id, or notifications.
func _refresh_dm_pane() -> void:
	# Update counterpart label
	if dm_counterpart_label != null:
		if dm_active_member_id == -1:
			dm_counterpart_label.text = "（管理日志）"
			dm_counterpart_label.modulate = Color(0.6, 0.7, 0.9, 1.0)
		else:
			var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
			var name: String = member.get("username", "群友") if not member.is_empty() else dm_counterpart
			dm_counterpart_label.text = "💬 与 " + name + " 的私聊"
			dm_counterpart_label.modulate = Color(0.5, 1.0, 0.8, 1.0)

	# Re-render the admin log area
	if admin_log == null:
		return
	for child in admin_log.get_children():
		child.queue_free()

	if dm_active_member_id == -1:
		# No DM thread open: show the shared admin/moderation history log.
		# This includes any entries that accumulated while a DM was open.
		if _admin_log_entries.is_empty():
			var placeholder: Label = Label.new()
			placeholder.text = "（选择成员后点击 💬私聊 开启对话）"
			placeholder.add_theme_font_size_override("font_size", 11)
			placeholder.modulate = Color(0.5, 0.5, 0.6, 1.0)
			placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			admin_log.add_child(placeholder)
		else:
			# Render buffered admin log entries (most recent ADMIN_LOG_MAX_ENTRIES).
			# Admin-origin entries get a "撤销" button for player override (M3-override).
			for entry in _admin_log_entries:
				_render_admin_log_entry(entry)
		return

	# Show thread messages for the active counterpart
	var thread_key: String = str(dm_active_member_id)
	var messages: Array = dm_threads.get(thread_key, [])
	if messages.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "（暂无消息记录 – 发送首条私信吧）"
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.modulate = Color(0.5, 0.5, 0.6, 1.0)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		admin_log.add_child(empty_lbl)
	else:
		for msg in messages:
			var lbl: Label = Label.new()
			var sender: String = msg.get("sender", "?")
			var text: String = msg.get("text", "")
			var day: int = msg.get("day", 0)
			lbl.text = "[Day " + str(day) + "] " + sender + ": " + text
			lbl.add_theme_font_size_override("font_size", 11)
			if sender == "管理员":
				lbl.modulate = Color(0.6, 0.9, 1.0, 1.0)
			else:
				lbl.modulate = Color(0.85, 0.85, 0.85, 1.0)
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			admin_log.add_child(lbl)

## Enable/disable DM action buttons based on DM state.
func _update_dm_actions_state() -> void:
	var has_dm: bool = dm_active_member_id != -1
	if btn_encourage != null:
		btn_encourage.disabled = not has_dm
	if btn_dm_close != null:
		btn_dm_close.disabled = not has_dm
	if dm_input != null:
		dm_input.editable = has_dm
		if not has_dm:
			dm_input.placeholder_text = "请先选择成员并开启私聊..."
		else:
			dm_input.placeholder_text = "私信成员..."

## Append a message to the thread for the active counterpart.
func _append_dm_message(sender: String, text: String) -> void:
	if dm_active_member_id == -1:
		return
	var thread_key: String = str(dm_active_member_id)
	if not dm_threads.has(thread_key):
		dm_threads[thread_key] = []
	dm_threads[thread_key].append({
		"sender": sender,
		"text": text,
		"day": GameState.current_day
	})
	_refresh_dm_pane()

## Send a text message to the active DM counterpart.
## Produces immediate visible outcomes: thread update + feed notification.
func _on_dm_send_pressed() -> void:
	# Legacy path: if no DM is open but there's text, use old generic send
	if dm_active_member_id == -1:
		var msg: String = dm_input.text.strip_edges()
		if msg.is_empty():
			return
		dm_counterpart = "群员"
		_push_admin_log("[私信→" + dm_counterpart + "] " + msg)
		dm_input.text = ""
		_push_feed_system("📩 已发送私信给 " + dm_counterpart)
		return

	var msg: String = dm_input.text.strip_edges()
	if msg.is_empty():
		return

	var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
	var username: String = member.get("username", "群友") if not member.is_empty() else dm_counterpart

	# Record message in per-counterpart thread (immediate thread update)
	_append_dm_message("管理员", msg)
	dm_input.text = ""

	# Simulate a brief reply from the member (visible thread outcome)
	_append_dm_message(username, "收到，谢谢管理员！")

	# Visible outcome: notification + feed system entry
	_show_notification("📩 已向 " + username + " 发送私信")
	_push_feed_system("📩 [私聊] 管理员 → " + username + ": " + msg)

## Encourage action: send an encouraging DM, produces morale stat change.
func _on_dm_encourage_pressed() -> void:
	if dm_active_member_id == -1:
		return
	var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
	if member.is_empty():
		return
	var username: String = member.get("username", "群友")

	# Thread update: visible DM action with counterpart-specific context
	_append_dm_message("管理员", "你做得很好！感谢你对群组的贡献，继续加油！")
	_append_dm_message(username, "谢谢管理员的鼓励！我会继续努力的！")

	# Immediate stat change outcome
	GameState.modify_stat("morale", 1)
	GameState.modify_stat("activity", 1)

	# Visible outcome: notification + feed entry
	_show_notification("💪 鼓励了 " + username + " (士气+1, 活跃+1)")
	_push_feed_system("💪 [私聊] 管理员鼓励了 " + username + "，群组士气小幅提升！")

## Close the current DM thread context (preserves thread history and shell state).
func _on_dm_close_pressed() -> void:
	dm_active_member_id = -1
	# dm_counterpart kept for legacy compatibility; clear display name
	_refresh_dm_pane()
	_update_dm_actions_state()

## Called when a member leaves the roster (ban/kick/departure).
## If that member was the active DM counterpart, close the DM thread gracefully.
func _close_dm_if_counterpart_left(member_id: int) -> void:
	if dm_active_member_id == member_id:
		dm_active_member_id = -1
		_refresh_dm_pane()
		_update_dm_actions_state()

## Adds a log entry to the shared admin/moderation history buffer.
## Entries are ALWAYS recorded regardless of whether a DM thread is open.
## When no DM thread is open, the entry is immediately rendered in admin_log.
## When a DM thread is open, the entry queues in _admin_log_entries and
## becomes visible in admin_log once the DM is closed (background preservation).
## Optional admin_meta: if provided, entry is tagged as admin-origin before rendering.
func _push_admin_log(text: String, admin_meta: Dictionary = {}) -> void:
	# Always append to the shared admin history buffer (never drop).
	var entry: Dictionary = {
		"text": text,
		"day": GameState.current_day
	}
	# If admin_meta provided explicitly, attach before rendering.
	var meta: Dictionary = admin_meta
	# If no explicit meta, check the pending slot (set by _on_admin_action_taken_with_meta).
	if meta.is_empty() and not _pending_admin_log_meta.is_empty():
		# Only consume pending meta if the text matches the expected admin action text.
		if _pending_admin_log_meta.get("action_text", "") == text:
			meta = _pending_admin_log_meta.duplicate()
			_pending_admin_log_meta.clear()
	# Attach admin-origin metadata BEFORE rendering.
	if not meta.is_empty():
		entry["admin_origin"] = true
		entry["ovr_action_type"] = meta.get("action_type", "")
		entry["ovr_target_member_id"] = meta.get("target_member_id", -1)
		entry["ovr_admin_name"] = meta.get("admin_name", "")
		entry["ovr_entry_id"] = meta.get("entry_id", "")
	_admin_log_entries.append(entry)
	# Trim oldest entries if the buffer exceeds the cap.
	while _admin_log_entries.size() > ADMIN_LOG_MAX_ENTRIES:
		_admin_log_entries.pop_front()

	# If no DM is open, render immediately in admin_log.
	# If DM is open, skip rendering here – _refresh_dm_pane handles the DM view.
	# The queued entries will be shown after the DM is closed.
	if dm_active_member_id == -1 and admin_log != null:
		_render_admin_log_entry(entry)

## Render a single admin log entry in the admin_log VBoxContainer.
## For admin-origin entries (with admin_origin=true), adds a "撤销" button.
func _render_admin_log_entry(entry: Dictionary) -> void:
	if admin_log == null:
		return
	if entry.get("admin_origin", false):
		# Admin-origin: show text + 撤销 button in a row.
		var row: HBoxContainer = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 4)

		var lbl: Label = Label.new()
		lbl.text = entry.get("text", "")
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = Color(0.75, 0.9, 1.0, 1.0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var btn: Button = Button.new()
		btn.text = "撤销"
		btn.add_theme_font_size_override("font_size", 10)
		btn.custom_minimum_size = Vector2(40, 0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Capture the entry metadata for the button press callback.
		var captured_entry: Dictionary = entry.duplicate()
		btn.pressed.connect(func(): _on_override_btn_pressed(captured_entry))
		row.add_child(btn)

		admin_log.add_child(row)
	else:
		var lbl: Label = Label.new()
		lbl.text = entry.get("text", "")
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.modulate = Color(0.75, 0.9, 1.0, 1.0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		admin_log.add_child(lbl)

## Handler for "撤销" button click on an admin-origin log entry.
func _on_override_btn_pressed(entry: Dictionary) -> void:
	var action_type: String = entry.get("ovr_action_type", "")
	var target_member_id: int = entry.get("ovr_target_member_id", -1)
	var admin_name: String = entry.get("ovr_admin_name", "")
	var log_entry_id: String = entry.get("ovr_entry_id", "")
	if action_type.is_empty():
		return
	var ok: bool = ModerationManager.override_admin_action(action_type, target_member_id, admin_name, log_entry_id)
	if ok:
		_show_notification("已撤销管理员操作")
		_refresh_roster()
		_refresh_join_requests()
		_refresh_pinned_panel()
	else:
		_show_notification("无法撤销：操作已不适用")

## Signal handler: admin NPC action with full metadata (M3-override).
## Sets pending admin log metadata so that when moderation_action_logged fires
## immediately after, _push_admin_log attaches admin-origin metadata BEFORE rendering.
func _on_admin_action_taken_with_meta(admin_member: Dictionary, action_text: String, action_type: String, target_member_id: int, entry_id: String) -> void:
	var admin_name: String = admin_member.get("username", "管理员")
	# Set pending metadata – will be consumed by the next _push_admin_log call.
	_pending_admin_log_meta = {
		"action_type": action_type,
		"target_member_id": target_member_id,
		"admin_name": admin_name,
		"entry_id": entry_id,
		"action_text": action_text
	}

## Signal handler: player override applied (M3-override).
## The override text is already logged via moderation_action_logged.
func _on_admin_action_overridden(override_text: String) -> void:
	# Refresh roster and pinned panel since override may have changed them.
	_refresh_roster()
	_refresh_pinned_panel()

## Signal handler: a vote was closed (M3-vote-system).
## Shows tally and outcome in the admin log and feed.
func _on_vote_closed(vote: Dictionary) -> void:
	var topic: String = vote.get("topic", "?")
	var vote_id: String = vote.get("vote_id", "?")
	var status: String = vote.get("status", "?")
	# Count votes
	var agree_count: int = 0
	var disagree_count: int = 0
	var abstain_count: int = 0
	var votes_dict: Dictionary = vote.get("votes", {})
	for k in votes_dict:
		var idx: int = votes_dict[k]
		if idx == VoteManager.OPTION_AGREE:
			agree_count += 1
		elif idx == VoteManager.OPTION_DISAGREE:
			disagree_count += 1
		else:
			abstain_count += 1
	var tally_text: String = (
		"投票结果 [" + topic + "]: 赞成=" + str(agree_count)
		+ " 反对=" + str(disagree_count)
		+ " 弃权=" + str(abstain_count)
	)
	_push_admin_log(tally_text)
	var result_text: String
	if status == "passed":
		result_text = "✅ 投票通过"
	else:
		result_text = "❌ 投票未通过"
	_push_feed_system(result_text + "：" + topic)
	_push_admin_log(result_text + "（" + topic + "）")

## Rebuild the entire admin log display from _admin_log_entries.
## Called when an entry needs updating (e.g., admin-origin tag added).
func _rebuild_admin_log_display() -> void:
	if admin_log == null or dm_active_member_id != -1:
		return
	for child in admin_log.get_children():
		child.queue_free()
	if _admin_log_entries.is_empty():
		var placeholder: Label = Label.new()
		placeholder.text = "（选择成员后点击 💬私聊 开启对话）"
		placeholder.add_theme_font_size_override("font_size", 11)
		placeholder.modulate = Color(0.5, 0.5, 0.6, 1.0)
		placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		admin_log.add_child(placeholder)
		return
	for entry in _admin_log_entries:
		_render_admin_log_entry(entry)

# ─────────────────────────────────────────────────────────────────────────────
# Notifications / overlays
# ─────────────────────────────────────────────────────────────────────────────

func _show_notification(message: String) -> void:
	notification_label.text = message
	notification_panel.visible = true
	await get_tree().create_timer(3.0).timeout
	notification_panel.visible = false

func _on_urgent_alert(alert_type: String, message: String) -> void:
	var titles: Dictionary = {
		"member_count": "⚠ 成员危机",
		"morale": "⚠ 士气崩溃"
	}
	# Capture shell context before overlay opens.
	_pre_overlay_unresolved_count = _count_unresolved()
	_pre_overlay_selected_id = selected_feed_id
	_pre_overlay_pacing = GameState.pacing_mode
	# Mark that an overlay is active so save/load normalization can correct pacing.
	_saved_during_overlay = true
	# Pause progression while the urgent alert is visible.
	GameState.set_pacing_mode("pause")
	var alert_scene: PackedScene = load("res://scenes/UrgentAlert.tscn")
	var alert: Control = alert_scene.instantiate()
	add_child(alert)
	alert.setup(titles.get(alert_type, "⚠ 紧急警报"), message)
	if alert.has_signal("dismissed"):
		alert.dismissed.connect(_on_overlay_dismissed)

func _on_game_over(reason: String) -> void:
	_save_game()
	await get_tree().create_timer(1.5).timeout
	get_tree().change_scene_to_file("res://scenes/GameOver.tscn")

func _on_golden_era() -> void:
	SteamManager.unlock_achievement("GOLDEN_ERA")
	_show_notification("黄金时代！你的群组达到了巅峰！")

# ─────────────────────────────────────────────────────────────────────────────
# Shell state persistence
# ─────────────────────────────────────────────────────────────────────────────

## Return a serializable snapshot of all shell-local state.
func get_shell_save_data() -> Dictionary:
	# Convert resolved_ids Dictionary keys to an Array for JSON round-trip safety.
	var resolved_list: Array = resolved_ids.keys()
	# Serialize dm_threads: keys are already strings, values are arrays of dicts.
	return {
		"feed_items": feed_items.duplicate(true),
		"selected_feed_id": selected_feed_id,
		"resolved_ids": resolved_list,
		"dm_counterpart": dm_counterpart,
		"dm_active_member_id": dm_active_member_id,
		"dm_threads": dm_threads.duplicate(true),
		"feed_id_counter": _feed_id_counter,
		# Overlay normalization: persist whether an overlay was active at save time
		# and what the pre-overlay pacing was, so load can restore correctly.
		"saved_during_overlay": _saved_during_overlay,
		"pre_overlay_pacing": _pre_overlay_pacing,
		# Persist roster selection so it can be restored after reload.
		"selected_roster_member_id": selected_roster_member_id,
		# Persist the shared admin/moderation log buffer so history is not lost
		# across save/load, even entries that arrived while DM was open.
		"admin_log_entries": _admin_log_entries.duplicate(true),
		# Dialogue speed setting (M1-PST-002).
		"dialogue_speed": GameState.dialogue_speed,
		# Dialogue progress: number of turns queued but not yet displayed.
		# On load, queued turns are dropped (they will re-appear from the event).
		"dialogue_progress": _dialogue_queue.size()
	}

## Restore shell-local state from a previously saved snapshot.
## Safe to call with an empty or legacy dictionary (all fields default gracefully).
func load_shell_save_data(data: Dictionary) -> void:
	_feed_id_counter = data.get("feed_id_counter", 0)
	selected_feed_id = data.get("selected_feed_id", "")
	dm_counterpart = data.get("dm_counterpart", "")
	dm_active_member_id = data.get("dm_active_member_id", -1)

	# Restore dm_threads: ensure values are Array (JSON round-trip may produce
	# untyped arrays, which is fine for our usage).
	dm_threads.clear()
	var raw_threads: Dictionary = data.get("dm_threads", {})
	for key in raw_threads:
		var msgs: Array = raw_threads[key]
		dm_threads[key] = msgs

	# After restoring DM state, verify the counterpart is still active.
	# If the saved counterpart no longer exists in the roster, close the thread.
	if dm_active_member_id != -1:
		var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
		if member.is_empty():
			dm_active_member_id = -1

	# Restore resolved_ids set from the saved list.
	resolved_ids.clear()
	for rid in data.get("resolved_ids", []):
		resolved_ids[rid] = true

	# Restore feed items, ensuring each entry has all expected keys.
	feed_items.clear()
	for raw in data.get("feed_items", []):
		var raw_type: String = raw.get("type", "system")
		# Infer presentation for legacy saves that lack the "presentation" field.
		# Legacy event entries did not have a presentation type; default to "chat"
		# so they still render compactly rather than as large narration blocks.
		var raw_presentation: String = raw.get("presentation", "")
		if raw_presentation == "":
			if raw_type == "event":
				raw_presentation = "chat"
			else:
				raw_presentation = "system"
		var entry: Dictionary = {
			"id": raw.get("id", _next_feed_id()),
			"type": raw_type,
			"presentation": raw_presentation,
			"text": raw.get("text", ""),
			"actionable": raw.get("actionable", false),
			"resolved": raw.get("resolved", false),
			# Restore bubble-specific fields (username, avatar_seed) with safe defaults.
			"username": raw.get("username", ""),
			"avatar_seed": raw.get("avatar_seed", 0)
		}
		if raw.has("event_data"):
			entry["event_data"] = raw["event_data"]
		if raw.has("event_id"):
			entry["event_id"] = raw["event_id"]
		# Restore per-instance identity if present (new field after this fix).
		if raw.has("event_instance_id"):
			entry["event_instance_id"] = raw["event_instance_id"]
		feed_items.append(entry)

	# Restore roster selection if the member is still active.
	var saved_roster_selection: int = data.get("selected_roster_member_id", -1)
	if saved_roster_selection != -1:
		var m: Dictionary = MemberGenerator.get_member(saved_roster_selection)
		selected_roster_member_id = saved_roster_selection if not m.is_empty() else -1
	else:
		selected_roster_member_id = -1

	# ── Overlay normalization on load ─────────────────────────────────────────
	# If the save was made while an overlay was open, the overlay is gone after
	# load but the pre-overlay pacing should be restored instead of keeping the
	# overlay-induced "pause" that was written into GameState.pacing_mode.
	_saved_during_overlay = data.get("saved_during_overlay", false)
	_pre_overlay_pacing = data.get("pre_overlay_pacing", "")
	if _saved_during_overlay and _pre_overlay_pacing != "":
		# Restore the pacing that was active BEFORE the overlay interrupted it.
		GameState.set_pacing_mode(_pre_overlay_pacing)
		_saved_during_overlay = false
		_pre_overlay_pacing = ""

	# ── Restore admin log buffer ──────────────────────────────────────────────
	# Legacy saves without "admin_log_entries" get an empty buffer (safe default).
	_admin_log_entries.clear()
	var raw_admin_log: Array = data.get("admin_log_entries", [])
	for raw_entry in raw_admin_log:
		var restored_entry: Dictionary = {
			"text": raw_entry.get("text", ""),
			"day": raw_entry.get("day", 0)
		}
		# Restore admin-origin metadata if present (M3-override).
		if raw_entry.get("admin_origin", false):
			restored_entry["admin_origin"] = true
			restored_entry["ovr_action_type"] = raw_entry.get("ovr_action_type", "")
			restored_entry["ovr_target_member_id"] = int(raw_entry.get("ovr_target_member_id", -1))
			restored_entry["ovr_admin_name"] = raw_entry.get("ovr_admin_name", "")
			restored_entry["ovr_entry_id"] = raw_entry.get("ovr_entry_id", "")
		_admin_log_entries.append(restored_entry)

	# ── Restore dialogue speed (M1-PST-001, M1-CMP-002) ──────────────────────
	# Legacy saves without "dialogue_speed" default to "fast".
	var saved_speed: String = data.get("dialogue_speed", "fast")
	if saved_speed in GameState.DIALOGUE_SPEED_VALUES:
		GameState.set_dialogue_speed(saved_speed)
	else:
		GameState.set_dialogue_speed("fast")
	# Clear any in-progress dialogue queue on load (queued turns are lost; the
	# event itself is already in feed_items so no state is dropped from the player's view).
	_dialogue_queue.clear()
	_slow_typing_active = false

	_render_feed()
	_refresh_dm_pane()
	_update_dm_actions_state()

	# Restore selection panel if a selected item still exists in the feed.
	if selected_feed_id != "":
		for entry in feed_items:
			if entry["id"] == selected_feed_id and entry.get("actionable", false) and not entry.get("resolved", false):
				_show_selection_context(entry)
				return
		# Selected item no longer actionable/present – clear panel.
		selected_feed_id = ""
		_clear_selection_panel()

# ─────────────────────────────────────────────────────────────────────────────
# Persistence
# ─────────────────────────────────────────────────────────────────────────────

func _save_game() -> void:
	SaveManager.auto_save(self)

func _on_menu_pressed() -> void:
	var menu_scene: PackedScene = load("res://scenes/GameMenu.tscn")
	var menu: Control = menu_scene.instantiate()
	add_child(menu)

func _on_restart_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
