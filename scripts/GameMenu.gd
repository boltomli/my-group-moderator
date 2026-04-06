extends Control

func _on_resume_pressed() -> void:
	queue_free()

func _on_save_pressed() -> void:
	if SaveManager.auto_save():
		_show_message("保存成功")
	else:
		_show_message("保存失败")

func _on_achievements_pressed() -> void:
	var progress: Dictionary = SteamManager.get_achievement_progress()
	var unlocked: Array[Dictionary] = SteamManager.get_unlocked_achievements()
	var message: String = "成就进度: " + str(progress["unlocked"]) + "/" + str(progress["total"]) + "\n\n"
	for achievement in unlocked:
		message += "✓ " + achievement["name"] + ": " + achievement["desc"] + "\n"
	_show_message(message)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/Settings.tscn")

func _on_quit_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

func _show_message(msg: String) -> void:
	var label: Label = Label.new()
	label.text = msg
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0, -50)
	label.set_anchors_preset(Control.PRESET_CENTER)
	add_child(label)
	await get_tree().create_timer(2.0).timeout
	label.queue_free()
