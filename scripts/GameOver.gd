extends Control

@onready var title_label: Label = $Title
@onready var reason_label: Label = $Reason
@onready var stats_label: Label = $StatsLabel
@onready var icon_label: Label = $Icon

func _ready() -> void:
	var reason: String = GameState.last_ending
	if reason == "":
		reason = "Group Disbanded"
	AudioManager.play_bgm("win" if reason == "Victory" else "lose", 0.6)
	_apply_ending(reason)
	_populate_stats()

func _apply_ending(reason: String) -> void:
	if reason == "Victory":
		var grade: String = GameState.last_grade
		icon_label.text = grade
		icon_label.add_theme_color_override("font_color", _grade_color(grade))
		title_label.text = "通关！评级 " + grade + " 级"
		reason_label.text = GameState.get_grade_comment(grade)
		return
	icon_label.text = "×"
	icon_label.add_theme_color_override("font_color", Color("#ff6b6b"))
	if reason == "Group Empty":
		title_label.text = "人去楼空"
		reason_label.text = "成员全部离开，群组名存实亡。"
	else:
		title_label.text = "群组解散"
		reason_label.text = "士气归零，群员们纷纷退群，群组就此解散……"

func _grade_color(grade: String) -> Color:
	match grade:
		"S": return Color("#ffd166")
		"A": return Color("#3ecf8e")
		"B": return Color("#4f8cff")
		"C": return Color("#b58cff")
	return Color("#ff9a6c")

func _populate_stats() -> void:
	var shown_day: int = min(GameState.current_day, GameState.DAYS_TO_WIN)
	var lines: Array[String] = []
	lines.append("坚持 " + str(shown_day) + " / " + str(GameState.DAYS_TO_WIN) + " 天    群等级 Lv." + str(GameState.group_level))
	lines.append("成员 " + str(GameState.member_count) + "    士气 " + str(GameState.morale) + "    声望 " + str(GameState.reputation) + "    活跃 " + str(GameState.activity))
	if GameState.last_ending == "Victory":
		lines.append("综合评分 " + str(GameState.get_final_score()) + " / 400")
	stats_label.text = "\n".join(lines)

func _on_restart_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/NewGame.tscn")

func _on_main_menu_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
