extends Control

@onready var volume_slider: HSlider = $SettingsContainer/VolumeSlider
@onready var fullscreen_check: CheckButton = $SettingsContainer/FullscreenCheck
@onready var speed_instant: Button = $SettingsContainer/DialogueSpeedRow/SpeedInstant
@onready var speed_fast: Button = $SettingsContainer/DialogueSpeedRow/SpeedFast
@onready var speed_slow: Button = $SettingsContainer/DialogueSpeedRow/SpeedSlow

func _ready() -> void:
	fullscreen_check.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_sync_speed_buttons()

func _sync_speed_buttons() -> void:
	var speed: String = GameState.dialogue_speed
	if speed_instant != null:
		speed_instant.button_pressed = (speed == "instant")
	if speed_fast != null:
		speed_fast.button_pressed = (speed == "fast")
	if speed_slow != null:
		speed_slow.button_pressed = (speed == "slow")

func _on_volume_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), linear_to_db(value))

func _on_fullscreen_toggled(toggled: bool) -> void:
	if toggled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _on_speed_instant_pressed() -> void:
	GameState.set_dialogue_speed("instant")
	_sync_speed_buttons()

func _on_speed_fast_pressed() -> void:
	GameState.set_dialogue_speed("fast")
	_sync_speed_buttons()

func _on_speed_slow_pressed() -> void:
	GameState.set_dialogue_speed("slow")
	_sync_speed_buttons()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
