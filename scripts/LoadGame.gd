extends Control

@onready var slot1_btn: Button = $SlotsContainer/Slot1
@onready var slot2_btn: Button = $SlotsContainer/Slot2
@onready var slot3_btn: Button = $SlotsContainer/Slot3

func _ready() -> void:
	AudioManager.play_bgm("main")
	_update_slot_buttons()

func _update_slot_buttons() -> void:
	for i in range(1, 4):
		var info: Dictionary = SaveManager.get_save_info(i)
		var btn: Button = get_node("SlotsContainer/Slot" + str(i))
		if info.is_empty():
			btn.disabled = true
			btn.text = "存档 " + str(i) + " (空)"
		else:
			btn.disabled = false
			btn.text = "存档 " + str(i) + " - 第" + str(info["day"]) + "天 - Lv." + str(info["group_level"])

func _on_slot_1_pressed() -> void:
	_load_slot(1)

func _on_slot_2_pressed() -> void:
	_load_slot(2)

func _on_slot_3_pressed() -> void:
	_load_slot(3)

func _load_slot(slot: int) -> bool:
	AudioManager.play_sfx("click")
	if SaveManager.load_game(slot):
		get_tree().change_scene_to_file("res://scenes/Game.tscn")
		return true
	else:
		_show_load_error()
		return false

func _show_load_error() -> void:
	AudioManager.play_sfx("error")
	var error_panel: Panel = Panel.new()
	error_panel.set_anchors_preset(Control.PRESET_CENTER)
	error_panel.size = Vector2(300, 100)
	add_child(error_panel)
	
	var label: Label = Label.new()
	label.text = "读取存档失败"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(300, 100)
	error_panel.add_child(label)
	
	await get_tree().create_timer(2.0).timeout
	error_panel.queue_free()

func _on_back_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
