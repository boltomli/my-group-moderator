extends Control

@onready var slot1_btn: Button = $SlotsContainer/Slot1
@onready var slot2_btn: Button = $SlotsContainer/Slot2
@onready var slot3_btn: Button = $SlotsContainer/Slot3

var selected_slot: int = 0
var confirm_dialog: Control = null

func _ready() -> void:
	_update_slot_buttons()

func _update_slot_buttons() -> void:
	for i in range(1, 4):
		var info: Dictionary = SaveManager.get_save_info(i)
		var btn: Button = get_node("SlotsContainer/Slot" + str(i))
		if info.is_empty():
			btn.text = "存档 " + str(i) + " (空)"
		else:
			btn.text = "存档 " + str(i) + " - 第" + str(info["day"]) + "天"

func _on_slot_1_pressed() -> void:
	_select_slot(1)

func _on_slot_2_pressed() -> void:
	_select_slot(2)

func _on_slot_3_pressed() -> void:
	_select_slot(3)

func _select_slot(slot: int) -> void:
	if SaveManager.has_save(slot):
		_show_confirm_dialog(slot)
	else:
		_start_new_game(slot)

func _show_confirm_dialog(slot: int) -> void:
	selected_slot = slot
	
	confirm_dialog = Control.new()
	confirm_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm_dialog.z_index = 100
	add_child(confirm_dialog)
	
	var panel: Panel = Panel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.size = Vector2(400, 200)
	confirm_dialog.add_child(panel)
	
	var label: Label = Label.new()
	label.text = "此存档已存在，将被覆盖\n确定继续吗？"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(400, 200)
	panel.add_child(label)
	
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.position = Vector2(100, 150)
	panel.add_child(hbox)
	
	var confirm_btn: Button = Button.new()
	confirm_btn.text = "确定"
	confirm_btn.pressed.connect(_on_confirm_overwrite)
	hbox.add_child(confirm_btn)
	
	var cancel_btn: Button = Button.new()
	cancel_btn.text = "取消"
	cancel_btn.pressed.connect(_on_cancel_overwrite)
	hbox.add_child(cancel_btn)

func _on_confirm_overwrite() -> void:
	if confirm_dialog:
		confirm_dialog.queue_free()
		confirm_dialog = null
	_start_new_game(selected_slot)

func _on_cancel_overwrite() -> void:
	if confirm_dialog:
		confirm_dialog.queue_free()
		confirm_dialog = null

func _start_new_game(slot: int) -> void:
	SaveManager.current_slot = slot
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(50)
	# Reset moderation state so bans, join requests, and registration windows
	# from a prior session never leak into this fresh game.
	ModerationManager.reset()
	get_tree().change_scene_to_file("res://scenes/Game.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
