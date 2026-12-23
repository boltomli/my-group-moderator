extends Control

@onready var group_name_input: LineEdit = $GroupNameInput
@onready var slot1_btn: Button = $SlotsContainer/Slot1
@onready var slot2_btn: Button = $SlotsContainer/Slot2
@onready var slot3_btn: Button = $SlotsContainer/Slot3

var selected_slot: int = 0
var confirm_dialog: Control = null

func _ready() -> void:
	AudioManager.play_bgm("main")
	_update_slot_buttons()

func _update_slot_buttons() -> void:
	for i in range(1, 4):
		var info: Dictionary = SaveManager.get_save_info(i)
		var btn: Button = get_node("SlotsContainer/Slot" + str(i))
		if info.is_empty():
			btn.text = "存档 " + str(i) + "　　（空）开始新游戏"
		else:
			btn.text = "存档 " + str(i) + "　　" + str(info.get("group_name", "星夜茶馆")) + " · 第 " + str(info["day"]) + " 天 · Lv." + str(info["group_level"]) + "　　（点击覆盖）"

func _on_slot_1_pressed() -> void:
	_select_slot(1)

func _on_slot_2_pressed() -> void:
	_select_slot(2)

func _on_slot_3_pressed() -> void:
	_select_slot(3)

func _select_slot(slot: int) -> void:
	AudioManager.play_sfx("click")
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

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.72)
	confirm_dialog.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm_dialog.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#161b26")
	sb.set_corner_radius_all(12)
	sb.set_border_width_all(1)
	sb.border_color = Color("#2b3549")
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var label: Label = Label.new()
	label.text = "存档 " + str(slot) + " 已有进度，确定覆盖并开始新游戏吗？"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 16)
	vbox.add_child(label)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 14)
	vbox.add_child(hbox)

	var confirm_btn: Button = Button.new()
	confirm_btn.text = "确定覆盖"
	confirm_btn.custom_minimum_size = Vector2(120, 40)
	confirm_btn.pressed.connect(_on_confirm_overwrite)
	hbox.add_child(confirm_btn)

	var cancel_btn: Button = Button.new()
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(120, 40)
	cancel_btn.pressed.connect(_on_cancel_overwrite)
	hbox.add_child(cancel_btn)

func _on_confirm_overwrite() -> void:
	AudioManager.play_sfx("click")
	if confirm_dialog:
		confirm_dialog.queue_free()
		confirm_dialog = null
	_start_new_game(selected_slot)

func _on_cancel_overwrite() -> void:
	AudioManager.play_sfx("click")
	if confirm_dialog:
		confirm_dialog.queue_free()
		confirm_dialog = null

func _start_new_game(slot: int) -> void:
	var gname: String = GameState.DEFAULT_GROUP_NAME
	if group_name_input != null:
		var typed: String = group_name_input.text.strip_edges()
		if typed != "":
			gname = typed.substr(0, 16)
	SaveManager.current_slot = slot
	SaveManager.clear_pending_shell_state()
	GameState.initialize_new_game(gname)
	MemberGenerator.initialize_group(50)
	ModerationManager.reset()
	VoteManager.reset()
	EventManager.reset()
	get_tree().change_scene_to_file("res://scenes/Game.tscn")

func _on_back_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
