extends Control

@onready var volume_slider: HSlider = $SettingsContainer/VolumeSlider
@onready var music_slider: HSlider = $SettingsContainer/MusicSlider
@onready var sfx_slider: HSlider = $SettingsContainer/SfxSlider
@onready var fullscreen_check: CheckButton = $SettingsContainer/FullscreenCheck
@onready var speed_instant: Button = $SettingsContainer/DialogueSpeedRow/SpeedInstant
@onready var speed_fast: Button = $SettingsContainer/DialogueSpeedRow/SpeedFast
@onready var speed_slow: Button = $SettingsContainer/DialogueSpeedRow/SpeedSlow

func _ready() -> void:
	AudioManager.play_bgm("main")
	volume_slider.set_value_no_signal(AudioManager.get_bus_volume("Master"))
	music_slider.set_value_no_signal(AudioManager.get_bus_volume("Music"))
	sfx_slider.set_value_no_signal(AudioManager.get_bus_volume("SFX"))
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
	AudioManager.set_bus_volume("Master", value)

func _on_music_changed(value: float) -> void:
	AudioManager.set_bus_volume("Music", value)

func _on_sfx_changed(value: float) -> void:
	AudioManager.set_bus_volume("SFX", value)

func _on_sfx_drag_ended(value_changed: bool) -> void:
	if value_changed:
		AudioManager.play_sfx("click")

func _on_fullscreen_toggled(toggled: bool) -> void:
	AudioManager.play_sfx("click")
	if toggled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _on_speed_instant_pressed() -> void:
	AudioManager.play_sfx("click")
	GameState.set_dialogue_speed("instant")
	_sync_speed_buttons()

func _on_speed_fast_pressed() -> void:
	AudioManager.play_sfx("click")
	GameState.set_dialogue_speed("fast")
	_sync_speed_buttons()

func _on_speed_slow_pressed() -> void:
	AudioManager.play_sfx("click")
	GameState.set_dialogue_speed("slow")
	_sync_speed_buttons()

func _on_back_pressed() -> void:
	AudioManager.play_sfx("click")
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")
