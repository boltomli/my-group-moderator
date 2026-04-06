extends Node

# AudioManager.gd
# 音效与背景音乐管理器
# 音频文件缺失时会静默跳过，不会导致游戏崩溃

var _sfx_players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer = null
var _master_volume: float = 0.8

const SFX_PATHS: Dictionary = {
	"click":        "res://resources/audio/sfx_click.wav",
	"notification": "res://resources/audio/sfx_notification.wav",
	"achievement":  "res://resources/audio/sfx_achievement.wav",
	"error":        "res://resources/audio/sfx_error.wav",
	"positive":     "res://resources/audio/sfx_positive.wav",
	"negative":     "res://resources/audio/sfx_negative.wav"
}

const BGM_PATH: String = "res://resources/audio/bgm_main.ogg"

func _ready() -> void:
	# 预加载 4 个 SFX 播放槽
	for i in range(4):
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_sfx_players.append(player)

	# BGM 播放器（单独）
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Master"
	add_child(_bgm_player)

	set_master_volume(_master_volume)

# 播放音效 —— 文件不存在时静默跳过
func play_sfx(sfx_name: String, volume_db: float = 0.0) -> void:
	if not SFX_PATHS.has(sfx_name):
		return
	var path: String = SFX_PATHS[sfx_name]
	if not ResourceLoader.exists(path):
		return
	var stream = ResourceLoader.load(path)
	if stream == null:
		return
	for player in _sfx_players:
		if not player.playing:
			player.stream = stream
			player.volume_db = volume_db
			player.play()
			return

# 播放背景音乐 —— 文件不存在时静默跳过
func play_bgm() -> void:
	if _bgm_player.playing:
		return
	if not ResourceLoader.exists(BGM_PATH):
		push_warning("AudioManager: BGM 文件不存在: " + BGM_PATH + "，请将 bgm_main.ogg 放到 resources/audio/")
		return
	var stream = ResourceLoader.load(BGM_PATH)
	if stream == null:
		return
	if stream.has_method("set_loop"):
		stream.set_loop(true)
	_bgm_player.stream = stream
	_bgm_player.play()

func stop_bgm() -> void:
	if _bgm_player:
		_bgm_player.stop()

func set_master_volume(volume: float) -> void:
	_master_volume = clampf(volume, 0.0, 1.0)
	var db: float = linear_to_db(_master_volume) if _master_volume > 0.0 else -80.0
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Master"), db)

func get_master_volume() -> float:
	return _master_volume
