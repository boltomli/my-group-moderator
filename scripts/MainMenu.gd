extends Control

@onready var new_game_btn: Button = $MenuContainer/NewGameBtn
@onready var load_game_btn: Button = $MenuContainer/LoadGameBtn

func _ready() -> void:
	AudioManager.play_bgm("main")
	_check_save_files()

func _check_save_files() -> void:
	var has_save: bool = _has_any_save()
	load_game_btn.disabled = not has_save

func _has_any_save() -> bool:
	for i in range(1, 4):
		if FileAccess.file_exists("user://saves/save_" + str(i) + ".json"):
			return true
	return false

func _on_new_game_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/NewGame.tscn")

func _on_load_game_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/LoadGame.tscn")

func _on_settings_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/Settings.tscn")

func _on_quit_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().quit()
