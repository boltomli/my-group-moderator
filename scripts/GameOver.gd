extends Control

@onready var title_label: Label = $Title
@onready var reason_label: Label = $Reason
@onready var stats_label: Label = $StatsLabel
@onready var icon_label: Label = $Icon

const ENDINGS: Dictionary = {
	"Group Disbanded": {
		"icon": "💀",
		"title": "群组解散",
		"reason": "由于士气归零，群员纷纷离去……"
	},
	"Group Empty": {
		"icon": "🏚",
		"title": "人去楼空",
		"reason": "成员全部离开，群组名存实亡"
	}
}

func _ready() -> void:
	_apply_ending(GameState.get_save_data().get("last_ending", "Group Disbanded"))
	_populate_stats()

func setup(reason: String) -> void:
	_apply_ending(reason)
	_populate_stats()

func _apply_ending(reason: String) -> void:
	var ending: Dictionary = ENDINGS.get(reason, ENDINGS["Group Disbanded"])
	icon_label.text = ending["icon"]
	title_label.text = ending["title"]
	reason_label.text = ending["reason"]

func _populate_stats() -> void:
	stats_label.text = (
		"坚持了 " + str(GameState.current_day) + " 天 | "
		+ "Lv." + str(GameState.group_level) + " | "
		+ "成员数 " + str(GameState.member_count)
	)

func _on_restart_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/NewGame.tscn")

func _on_main_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
