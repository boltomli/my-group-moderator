extends Control

@onready var day_label: Label = $TopBar/DayLabel
@onready var level_label: Label = $TopBar/LevelLabel
@onready var member_count_value: Label = $LeftPanel/StatsContainer/MemberCount/Value
@onready var morale_value: Label = $LeftPanel/StatsContainer/Morale/Value
@onready var reputation_value: Label = $LeftPanel/StatsContainer/Reputation/Value
@onready var activity_value: Label = $LeftPanel/StatsContainer/Activity/Value
@onready var inbox_list: VBoxContainer = $LeftPanel/InboxContainer/InboxList
@onready var content_title: Label = $MainContent/ContentTitle
@onready var content_text: RichTextLabel = $MainContent/ContentText
@onready var choices_container: VBoxContainer = $MainContent/ChoicesContainer
@onready var game_over_panel: Panel = $GameOverPanel
@onready var notification_panel: Panel = $NotificationPanel
@onready var notification_label: Label = $NotificationPanel/NotificationLabel

var current_event: Dictionary = {}

func _ready() -> void:
	_connect_signals()
	_update_ui()
	_check_pending_events()

func _connect_signals() -> void:
	GameState.stats_changed.connect(_on_stats_changed)
	GameState.day_advanced.connect(_on_day_advanced)
	GameState.game_over.connect(_on_game_over)
	GameState.golden_era_achieved.connect(_on_golden_era)
	EventManager.inbox_updated.connect(_on_inbox_updated)
	NotificationManager.urgent_alert.connect(_on_urgent_alert)

func _update_ui() -> void:
	day_label.text = "第 " + str(GameState.current_day) + " 天"
	level_label.text = "群等级: Lv." + str(GameState.group_level)
	member_count_value.text = str(GameState.member_count)
	morale_value.text = str(GameState.morale)
	reputation_value.text = str(GameState.reputation)
	activity_value.text = str(GameState.activity)

func _on_stats_changed() -> void:
	_update_ui()

func _on_day_advanced(new_day: int) -> void:
	_update_ui()
	_save_game()
	
	if new_day % 7 == 0:
		_show_weekly_summary()
	
	_check_pending_events()

func _show_weekly_summary() -> void:
	var summary_scene: PackedScene = load("res://scenes/WeeklySummary.tscn")
	var summary: Control = summary_scene.instantiate()
	add_child(summary)

func _check_pending_events() -> void:
	for child in inbox_list.get_children():
		child.queue_free()
	
	var events: Array[Dictionary] = EventManager.get_pending_events()
	
	if events.is_empty():
		_add_new_event_button()
	else:
		for event in events:
			_add_event_button(event)
		
		if events.is_empty():
			_add_new_event_button()

func _add_new_event_button() -> void:
	var btn: Button = Button.new()
	btn.text = "+ 等待新事件..."
	btn.pressed.connect(_on_wait_for_event)
	inbox_list.add_child(btn)

func _add_event_button(event: Dictionary) -> void:
	var btn: Button = Button.new()
	btn.text = "【" + event.get("category", "普通") + "】" + event.get("title", "事件")
	btn.pressed.connect(func(): _select_event(event))
	inbox_list.add_child(btn)

func _select_event(event: Dictionary) -> void:
	current_event = event
	content_title.text = event.get("title", "事件")
	content_text.text = event.get("text", "")
	
	for child in choices_container.get_children():
		child.queue_free()
	
	var choices: Array = event.get("choices", [])
	for i in range(choices.size()):
		var choice: Dictionary = choices[i]
		var btn: Button = Button.new()
		btn.text = choice.get("text", "选项 " + str(i + 1))
		btn.pressed.connect(func(): _on_choice_selected(i))
		choices_container.add_child(btn)

func _on_wait_for_event() -> void:
	var members: Array = MemberGenerator.get_members_data()
	current_event = EventManager.trigger_random_event(members)
	
	if not current_event.is_empty():
		_select_event(current_event)
		_check_pending_events()
	else:
		_show_notification("今天没有新的事件")
		GameState.advance_day()

func _on_choice_selected(choice_index: int) -> void:
	if current_event.is_empty():
		return
	
	var result: Dictionary = EventManager.resolve_event(current_event.get("id", ""), choice_index)
	
	if result.has("outcomes"):
		for outcome in result["outcomes"]:
			if outcome.has("stat") and outcome.has("amount"):
				GameState.modify_stat(outcome["stat"], outcome["amount"])
	
	GameState.advance_day()
	_check_pending_events()
	_clear_event_display()

func _clear_event_display() -> void:
	current_event = {}
	content_title.text = "等待处理..."
	content_text.text = "从左侧选择一个事件开始处理。"
	for child in choices_container.get_children():
		child.queue_free()

func _on_inbox_updated() -> void:
	_check_pending_events()

func _show_notification(message: String) -> void:
	notification_label.text = message
	notification_panel.visible = true
	await get_tree().create_timer(3.0).timeout
	notification_panel.visible = false

func _on_game_over(reason: String) -> void:
	_save_game()
	await get_tree().create_timer(1.5).timeout
	get_tree().change_scene_to_file("res://scenes/GameOver.tscn")

func _on_golden_era() -> void:
	SteamManager.unlock_achievement("GOLDEN_ERA")
	_show_notification("黄金时代！你的群组达到了巅峰！")

func _save_game() -> void:
	SaveManager.auto_save()

func _on_menu_pressed() -> void:
	var menu_scene: PackedScene = load("res://scenes/GameMenu.tscn")
	var menu: Control = menu_scene.instantiate()
	add_child(menu)

func _on_restart_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

func _on_urgent_alert(alert_type: String, message: String) -> void:
	var titles: Dictionary = {
		"member_count": "⚠ 成员危机",
		"morale": "⚠ 士气崩溃"
	}
	var alert_scene: PackedScene = load("res://scenes/UrgentAlert.tscn")
	var alert: Control = alert_scene.instantiate()
	add_child(alert)
	alert.setup(titles.get(alert_type, "⚠ 紧急警报"), message)
