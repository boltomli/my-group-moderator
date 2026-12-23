extends Node

# AudioManager.gd
# 音效与背景音乐管理器（Autoload）
# - 音频总线：Master → Music / SFX（见 res://default_bus_layout.tres）
# - BGM 支持多曲目切换与交叉淡入淡出，SFX 多声道轮转播放
# - 缺失的音频文件会静默跳过，不会导致游戏崩溃
# - 音量设置保存在 user://audio_settings.cfg

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_streams: Dictionary = {}
var _bgm_players: Array[AudioStreamPlayer] = []
var _bgm_streams: Dictionary = {}
var _bgm_active_index: int = 0
var _current_bgm: String = ""
var _bgm_tween: Tween = null
var _warned_missing: Dictionary = {}

var _volumes: Dictionary = {"Master": 0.8, "Music": 0.7, "SFX": 0.8}
var _dirty: bool = false
var _save_countdown: float = 0.0

const SFX_PATHS: Dictionary = {
	"click":        "res://resources/audio/sfx_click.wav",
	"notification": "res://resources/audio/sfx_notification.wav",
	"achievement":  "res://resources/audio/sfx_achievement.wav",
	"error":        "res://resources/audio/sfx_error.wav",
	"positive":     "res://resources/audio/sfx_positive.wav",
	"negative":     "res://resources/audio/sfx_negative.wav"
}

const BGM_TRACKS: Dictionary = {
	"main": "res://resources/audio/bgm_main.ogg",
	"day":  "res://resources/audio/bgm_day.ogg",
	"win":  "res://resources/audio/bgm_ending_win.ogg",
	"lose": "res://resources/audio/bgm_ending_lose.ogg"
}

const DEFAULT_BGM: String = "main"
const CONFIG_PATH: String = "user://audio_settings.cfg"
const SFX_VOICE_COUNT: int = 8
const SILENCE_DB: float = -60.0
const BUS_MASTER: String = "Master"
const BUS_MUSIC: String = "Music"
const BUS_SFX: String = "SFX"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_SFX)
	_load_settings()

	# SFX 播放声道池
	for i in range(SFX_VOICE_COUNT):
		var player := AudioStreamPlayer.new()
		player.name = "SfxVoice" + str(i)
		player.bus = _resolve_bus(BUS_SFX)
		add_child(player)
		_sfx_players.append(player)

	# BGM 双声道，用于曲目间交叉淡入淡出
	for i in range(2):
		var bgm_player := AudioStreamPlayer.new()
		bgm_player.name = "BgmVoice" + str(i)
		bgm_player.bus = _resolve_bus(BUS_MUSIC)
		bgm_player.volume_db = SILENCE_DB
		add_child(bgm_player)
		_bgm_players.append(bgm_player)

	_apply_all_volumes()

func _process(delta: float) -> void:
	if not _dirty:
		return
	_save_countdown -= delta
	if _save_countdown <= 0.0:
		_save_settings()

func _exit_tree() -> void:
	if _dirty:
		_save_settings()

# ── 总线与音量 ────────────────────────────────────────────────────────────────

func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var idx: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, BUS_MASTER)

func _resolve_bus(bus_name: String) -> String:
	return bus_name if AudioServer.get_bus_index(bus_name) != -1 else BUS_MASTER

func _apply_bus_volume(bus_name: String) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var v: float = float(_volumes.get(bus_name, 1.0))
	AudioServer.set_bus_volume_db(idx, linear_to_db(v) if v > 0.0 else -80.0)

func _apply_all_volumes() -> void:
	for bus_name in _volumes:
		_apply_bus_volume(str(bus_name))

# 设置某条总线的音量（linear 0.0~1.0）；bus 取 "Master" / "Music" / "SFX"
func set_bus_volume(bus_name: String, volume: float) -> void:
	if not _volumes.has(bus_name):
		return
	_volumes[bus_name] = clampf(volume, 0.0, 1.0)
	_apply_bus_volume(bus_name)
	_queue_save()

func get_bus_volume(bus_name: String) -> float:
	return float(_volumes.get(bus_name, 1.0))

func set_master_volume(volume: float) -> void:
	set_bus_volume(BUS_MASTER, volume)

func get_master_volume() -> float:
	return get_bus_volume(BUS_MASTER)

func _queue_save() -> void:
	_dirty = true
	_save_countdown = 0.25

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	for bus_name in _volumes:
		var key: String = str(bus_name).to_lower()
		if cfg.has_section_key("audio", key):
			_volumes[bus_name] = clampf(float(cfg.get_value("audio", key)), 0.0, 1.0)

func _save_settings() -> void:
	_dirty = false
	var cfg := ConfigFile.new()
	for bus_name in _volumes:
		cfg.set_value("audio", str(bus_name).to_lower(), float(_volumes[bus_name]))
	cfg.save(CONFIG_PATH)

# ── 音效 ──────────────────────────────────────────────────────────────────────

func _load_sfx(sfx_name: String) -> AudioStream:
	if _sfx_streams.has(sfx_name):
		return _sfx_streams[sfx_name]
	if not SFX_PATHS.has(sfx_name):
		return null
	var path: String = str(SFX_PATHS[sfx_name])
	if not ResourceLoader.exists(path):
		_warn_missing_once(path)
		return null
	var stream: AudioStream = ResourceLoader.load(path) as AudioStream
	if stream == null:
		return null
	_sfx_streams[sfx_name] = stream
	return stream

# 播放音效 —— 文件不存在时静默跳过
func play_sfx(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStream = _load_sfx(sfx_name)
	if stream == null:
		return
	var voice: AudioStreamPlayer = null
	for player in _sfx_players:
		if not player.playing:
			voice = player
			break
	if voice == null and not _sfx_players.is_empty():
		voice = _sfx_players[0]
	if voice == null:
		return
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = clampf(pitch, 0.5, 2.0)
	voice.play()

# ── 背景音乐 ──────────────────────────────────────────────────────────────────

func _load_bgm(track: String) -> AudioStream:
	if _bgm_streams.has(track):
		return _bgm_streams[track]
	if not BGM_TRACKS.has(track):
		return null
	var path: String = str(BGM_TRACKS[track])
	if not ResourceLoader.exists(path):
		_warn_missing_once(path)
		return null
	var stream: AudioStream = ResourceLoader.load(path) as AudioStream
	if stream == null:
		return null
	if "loop" in stream:
		stream.set("loop", true)
	_bgm_streams[track] = stream
	return stream

func _warn_missing_once(path: String) -> void:
	if _warned_missing.has(path):
		return
	_warned_missing[path] = true
	push_warning("AudioManager: 音频文件不存在: " + path)

# 播放背景音乐：track 取 "main" / "day" / "win" / "lose"，fade 为交叉淡入淡出秒数
func play_bgm(track: String = DEFAULT_BGM, fade: float = 0.8) -> void:
	if track == "":
		track = DEFAULT_BGM
	if _bgm_players.is_empty():
		return
	if track == _current_bgm and _bgm_players[_bgm_active_index].playing:
		return
	var stream: AudioStream = _load_bgm(track)
	if stream == null:
		if track != DEFAULT_BGM:
			play_bgm(DEFAULT_BGM, fade)
		return

	_kill_bgm_tween()
	var old_index: int = _bgm_active_index
	var new_index: int = 1 - old_index
	var old_player: AudioStreamPlayer = _bgm_players[old_index]
	var new_player: AudioStreamPlayer = _bgm_players[new_index]

	new_player.stream = stream
	new_player.play()
	_bgm_active_index = new_index
	_current_bgm = track

	if fade <= 0.0:
		new_player.volume_db = 0.0
		old_player.stop()
		return
	new_player.volume_db = SILENCE_DB
	_bgm_tween = create_tween().set_parallel(true)
	_bgm_tween.tween_property(new_player, "volume_db", 0.0, fade)
	if old_player.playing:
		_bgm_tween.tween_property(old_player, "volume_db", SILENCE_DB, fade)
		_bgm_tween.tween_callback(old_player.stop).set_delay(fade)

func stop_bgm(fade: float = 0.5) -> void:
	_kill_bgm_tween()
	_current_bgm = ""
	for player in _bgm_players:
		if not player.playing:
			continue
		if fade <= 0.0:
			player.stop()
			player.volume_db = SILENCE_DB
		else:
			var tween: Tween = create_tween()
			tween.tween_property(player, "volume_db", SILENCE_DB, fade)
			tween.tween_callback(player.stop)

func _kill_bgm_tween() -> void:
	if _bgm_tween != null and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = null

func is_bgm_playing() -> bool:
	return not _bgm_players.is_empty() and _bgm_players[_bgm_active_index].playing

func get_current_bgm() -> String:
	return _current_bgm
