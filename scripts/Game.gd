extends Control

# ── Top bar refs ──────────────────────────────────────────────────────────────
@onready var day_label: Label = $TopBar/DayLabel
@onready var level_label: Label = $TopBar/LevelLabel
@onready var member_stat: Label = $TopBar/StatsBar/MemberStat
@onready var morale_stat: Label = $TopBar/StatsBar/MoraleStat
@onready var reputation_stat: Label = $TopBar/StatsBar/ReputationStat
@onready var activity_stat: Label = $TopBar/StatsBar/ActivityStat

# ── Left pane – pinned / rules ────────────────────────────────────────────────
@onready var pinned_content: Label = $MainSplit/LeftPane/PinnedPanel/PinnedContent
@onready var rules_content: Label = $MainSplit/LeftPane/RulesPanel/RulesContent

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
@onready var admin_log: VBoxContainer = $MainSplit/RightColumn/AdminPane/AdminContent/AdminLogScroll/AdminLog
@onready var dm_input: LineEdit = $MainSplit/RightColumn/AdminPane/AdminContent/DMInputRow/DMInput

# ── Overlays ──────────────────────────────────────────────────────────────────
@onready var game_over_panel: Panel = $GameOverPanel
@onready var notification_panel: Panel = $NotificationPanel
@onready var notification_label: Label = $NotificationPanel/NotificationLabel

# ── Feed state ────────────────────────────────────────────────────────────────
# feed_items: Array[Dictionary] – chronological chat entries shown in the feed.
# Each entry: { id, type, text, actionable, resolved, event_data? }
var feed_items: Array[Dictionary] = []

# selected_feed_id: the stable ID of the currently-selected actionable item.
var selected_feed_id: String = ""

# resolved_ids: Set (implemented as Dictionary) of feed IDs already resolved,
# so stale choice buttons cannot re-apply their action.
var resolved_ids: Dictionary = {}

# ── DM state ──────────────────────────────────────────────────────────────────
var dm_counterpart: String = ""

# ── Feed item ID counter ──────────────────────────────────────────────────────
var _feed_id_counter: int = 0

func _ready() -> void:
	_connect_signals()
	_update_stats_bar()
	_refresh_roster()
	_push_feed_system("群主模拟器启动 – 欢迎管理你的群组！")
	_push_feed_idle()

func _connect_signals() -> void:
	GameState.stats_changed.connect(_on_stats_changed)
	GameState.day_advanced.connect(_on_day_advanced)
	GameState.game_over.connect(_on_game_over)
	GameState.golden_era_achieved.connect(_on_golden_era)
	EventManager.inbox_updated.connect(_on_inbox_updated)
	NotificationManager.urgent_alert.connect(_on_urgent_alert)
	MemberGenerator.member_joined.connect(_on_member_joined)
	MemberGenerator.member_left.connect(_on_member_left)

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
# Day advancement
# ─────────────────────────────────────────────────────────────────────────────

func _on_day_advanced(new_day: int) -> void:
	_update_stats_bar()
	_save_game()
	if new_day % 7 == 0:
		_show_weekly_summary()
	# Surface new pending events into the feed
	_refresh_feed_from_pending()

func _show_weekly_summary() -> void:
	var summary_scene: PackedScene = load("res://scenes/WeeklySummary.tscn")
	var summary: Control = summary_scene.instantiate()
	add_child(summary)

# ─────────────────────────────────────────────────────────────────────────────
# Feed management
# ─────────────────────────────────────────────────────────────────────────────

func _next_feed_id() -> String:
	_feed_id_counter += 1
	return "feed_" + str(_feed_id_counter)

func _push_feed_system(text: String) -> void:
	var entry: Dictionary = {
		"id": _next_feed_id(),
		"type": "system",
		"text": text,
		"actionable": false,
		"resolved": false
	}
	feed_items.append(entry)
	_render_feed()

func _push_feed_event(event_data: Dictionary) -> String:
	var entry_id: String = _next_feed_id()
	var entry: Dictionary = {
		"id": entry_id,
		"type": "event",
		"text": "【" + event_data.get("category", "普通") + "】" + event_data.get("title", "事件") + "\n" + event_data.get("text", ""),
		"actionable": true,
		"resolved": false,
		"event_data": event_data,
		"event_id": event_data.get("id", "")
	}
	feed_items.append(entry)
	_render_feed()
	return entry_id

func _push_feed_idle() -> void:
	_push_feed_system("💤 当前无待处理事项 – 等待新事件...")

func _push_feed_result(text: String) -> void:
	_push_feed_system("✅ " + text)

func _push_admin_log(text: String) -> void:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.modulate = Color(0.75, 0.9, 1.0, 1.0)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	admin_log.add_child(lbl)

func _render_feed() -> void:
	for child in feed_list.get_children():
		child.queue_free()

	for entry in feed_items:
		var row: Panel = Panel.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		feed_list.add_child(row)

		var style: StyleBoxFlat = StyleBoxFlat.new()
		if entry["id"] == selected_feed_id:
			style.bg_color = Color(0.25, 0.42, 0.62, 0.85)
		elif entry["actionable"] and not entry["resolved"]:
			style.bg_color = Color(0.22, 0.28, 0.36, 0.9)
		else:
			style.bg_color = Color(0.14, 0.16, 0.22, 0.7)
		style.corner_radius_top_left = 5
		style.corner_radius_top_right = 5
		style.corner_radius_bottom_right = 5
		style.corner_radius_bottom_left = 5
		row.add_theme_stylebox_override("panel", style)

		var lbl: Label = Label.new()
		lbl.layout_mode = 1
		lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lbl.offset_left = 8.0
		lbl.offset_top = 4.0
		lbl.offset_right = -8.0
		lbl.offset_bottom = -4.0
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 13)

		var prefix: String = ""
		if entry["actionable"] and not entry["resolved"]:
			prefix = "❗ "
		elif entry["resolved"]:
			prefix = "☑ "

		lbl.text = prefix + entry["text"]
		row.add_child(lbl)

		# Make the row tall enough for content
		row.custom_minimum_size = Vector2(0, max(40, lbl.get_line_count() * 18 + 16))

		# Capture the entry id for the closure
		var eid: String = entry["id"]
		if entry["actionable"] and not entry["resolved"]:
			row.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					_on_feed_item_selected(eid)
			)

	# Scroll to bottom
	await get_tree().process_frame
	feed_scroll.scroll_vertical = feed_scroll.get_v_scroll_bar().max_value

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
	var captured_event_id: String = entry.get("event_id", "")

	for i in range(choices.size()):
		var choice: Dictionary = choices[i]
		var btn: Button = Button.new()
		btn.text = choice.get("text", "选项 " + str(i + 1))
		btn.add_theme_font_size_override("font_size", 12)
		var captured_i: int = i
		btn.pressed.connect(func():
			_on_choice_selected(captured_entry_id, captured_event_id, captured_i)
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

	# Advance day
	GameState.advance_day()

	# Reset selection panel to idle
	_clear_selection_panel()

	# Update feed to reflect resolved state
	_render_feed()

	# Push resolution note to admin log
	_push_admin_log("Day " + str(GameState.current_day - 1) + ": 处理完成事项")

	# Refresh
	_refresh_feed_from_pending()

func _clear_selection_panel() -> void:
	selection_title.text = "💬 等待选择事项..."
	selection_text.text = "从上方群聊列表点击可处理的事项。"
	for child in selection_choices.get_children():
		child.queue_free()

func _refresh_feed_from_pending() -> void:
	var pending: Array[Dictionary] = EventManager.get_pending_events()

	# Determine which event IDs are already in the feed (actionable, unresolved)
	var existing_event_ids: Dictionary = {}
	for entry in feed_items:
		if entry.get("actionable", false) and not entry.get("resolved", false):
			var eid: String = entry.get("event_id", "")
			if eid != "":
				existing_event_ids[eid] = true

	var added: int = 0
	for pe in pending:
		var eid: String = pe.get("id", "")
		if eid not in existing_event_ids:
			_push_feed_event(pe)
			added += 1

	# If nothing actionable unresolved remains, show idle
	var has_unresolved: bool = false
	for entry in feed_items:
		if entry.get("actionable", false) and not entry.get("resolved", false):
			has_unresolved = true
			break

	if not has_unresolved:
		# Trigger a new event via the old mechanism
		var members: Array = MemberGenerator.get_members_data()
		var new_event: Dictionary = EventManager.trigger_random_event(members)
		if new_event.is_empty():
			_push_feed_idle()
		# If not empty, inbox_updated signal will call _on_inbox_updated which calls _refresh_feed_from_pending again

func _on_inbox_updated() -> void:
	_refresh_feed_from_pending()

# ─────────────────────────────────────────────────────────────────────────────
# Roster pane
# ─────────────────────────────────────────────────────────────────────────────

func _refresh_roster() -> void:
	for child in roster_list.get_children():
		child.queue_free()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	roster_count.text = str(members.size()) + "人"

	var display_count: int = min(members.size(), 30)
	for i in range(display_count):
		var member: Dictionary = members[i]
		var lbl: Label = Label.new()
		lbl.text = member.get("username", "群友")
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roster_list.add_child(lbl)

	if members.size() > 30:
		var more: Label = Label.new()
		more.text = "… 共 " + str(members.size()) + " 人"
		more.add_theme_font_size_override("font_size", 11)
		more.modulate = Color(0.7, 0.7, 0.7, 1.0)
		roster_list.add_child(more)

func _on_member_joined(member: Dictionary) -> void:
	_refresh_roster()
	_push_feed_system("🟢 " + member.get("username", "新成员") + " 加入了群组")

func _on_member_left(member: Dictionary) -> void:
	_refresh_roster()
	_push_feed_system("🔴 " + member.get("username", "成员") + " 离开了群组")

# ─────────────────────────────────────────────────────────────────────────────
# Admin / DM pane
# ─────────────────────────────────────────────────────────────────────────────

func _on_dm_send_pressed() -> void:
	var msg: String = dm_input.text.strip_edges()
	if msg.is_empty():
		return
	dm_counterpart = "群员"
	_push_admin_log("[私信→" + dm_counterpart + "] " + msg)
	dm_input.text = ""
	_push_feed_system("📩 已发送私信给 " + dm_counterpart)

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
	var alert_scene: PackedScene = load("res://scenes/UrgentAlert.tscn")
	var alert: Control = alert_scene.instantiate()
	add_child(alert)
	alert.setup(titles.get(alert_type, "⚠ 紧急警报"), message)

func _on_game_over(reason: String) -> void:
	_save_game()
	await get_tree().create_timer(1.5).timeout
	get_tree().change_scene_to_file("res://scenes/GameOver.tscn")

func _on_golden_era() -> void:
	SteamManager.unlock_achievement("GOLDEN_ERA")
	_show_notification("黄金时代！你的群组达到了巅峰！")

# ─────────────────────────────────────────────────────────────────────────────
# Persistence
# ─────────────────────────────────────────────────────────────────────────────

func _save_game() -> void:
	SaveManager.auto_save()

func _on_menu_pressed() -> void:
	var menu_scene: PackedScene = load("res://scenes/GameMenu.tscn")
	var menu: Control = menu_scene.instantiate()
	add_child(menu)

func _on_restart_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
