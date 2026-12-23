extends Node

signal stats_changed
signal day_advanced(new_day: int)
signal game_over(reason: String)
signal victory_reached(grade: String)
signal golden_era_achieved
signal pacing_changed(mode: String)  # "pause" | "normal" | "fast"
signal dialogue_speed_changed(speed: String)  # "instant" | "fast" | "slow"

const DAYS_TO_WIN: int = 30
const DEFAULT_GROUP_NAME: String = "星夜茶馆"

# Natural cool-down: stats above the baseline drift down a little each day so
# the group has to be actively managed to stay on top.
const DRIFT_BASELINE: int = 50
const DRIFT_RATE_MORALE: float = 0.25
const DRIFT_RATE_REPUTATION: float = 0.25
const DRIFT_RATE_ACTIVITY: float = 0.25

var member_count: int = 50
var morale: int = 60
var reputation: int = 50
var activity: int = 40
var current_day: int = 1
var group_level: int = 1
var group_name: String = DEFAULT_GROUP_NAME
var member_days: int = 0

var max_stats: int = 100
var min_stats: int = 0

var is_game_active: bool = false

# ── Pacing / auto-progression state ──────────────────────────────────────────
# pacing_mode: "pause" | "normal" | "fast"
# The game starts paused: days only pass on player request or after the player
# explicitly switches to an auto-advance speed.
var pacing_mode: String = "pause"

# ── Dialogue speed setting ────────────────────────────────────────────────────
# dialogue_speed: "instant" | "fast" | "slow"
var dialogue_speed: String = "fast"

# Seconds of real time per logical day at each mode.
const PACING_INTERVALS: Dictionary = {
	"pause":  0.0,   # halted
	"normal": 40.0,  # one day every 40 s
	"fast":   15.0   # one day every 15 s
}

# Accumulated real-time seconds since last day tick.
var _pacing_accumulator: float = 0.0

# Items surfaced this day so far.
var _items_surfaced_today: int = 0

# Per-day passive-decay applied flag.
var _day_decay_applied: bool = false

# Golden era only announced once per run.
var _golden_era_announced: bool = false

# ── Ending info (read by GameOver scene) ──────────────────────────────────────
var last_ending: String = ""
var last_grade: String = ""

func _ready() -> void:
	pass

func initialize_new_game(p_group_name: String = DEFAULT_GROUP_NAME) -> void:
	member_count = 50
	morale = 60
	reputation = 50
	activity = 40
	current_day = 1
	group_level = 1
	member_days = 0
	group_name = p_group_name.strip_edges()
	if group_name == "":
		group_name = DEFAULT_GROUP_NAME
	is_game_active = true
	pacing_mode = "pause"
	dialogue_speed = "fast"
	_pacing_accumulator = 0.0
	_items_surfaced_today = 0
	_day_decay_applied = false
	_golden_era_announced = false
	last_ending = ""
	last_grade = ""
	stats_changed.emit()
	pacing_changed.emit(pacing_mode)

func get_stats() -> Dictionary:
	return {
		"member_count": member_count,
		"morale": morale,
		"reputation": reputation,
		"activity": activity,
		"current_day": current_day,
		"group_level": group_level,
		"group_name": group_name
	}

# ── Pacing controls ───────────────────────────────────────────────────────────

func set_pacing_mode(mode: String) -> void:
	if mode not in PACING_INTERVALS:
		return
	pacing_mode = mode
	_pacing_accumulator = 0.0
	pacing_changed.emit(mode)

func reset_pacing_accumulator() -> void:
	_pacing_accumulator = 0.0

# ── Dialogue speed controls ───────────────────────────────────────────────────

const DIALOGUE_SPEED_VALUES: Array = ["instant", "fast", "slow"]

func set_dialogue_speed(speed: String) -> void:
	if speed not in DIALOGUE_SPEED_VALUES:
		return
	dialogue_speed = speed
	dialogue_speed_changed.emit(speed)

func get_pacing_interval() -> float:
	return PACING_INTERVALS.get(pacing_mode, 0.0)

## Normalized progress (0..1) toward the next automatic day advance.
func get_pacing_progress() -> float:
	var interval: float = get_pacing_interval()
	if interval <= 0.0 or not is_game_active:
		return 0.0
	return clampf(_pacing_accumulator / interval, 0.0, 1.0)

## Remaining seconds until the next automatic day advance (0 when paused).
func get_pacing_remaining() -> float:
	var interval: float = get_pacing_interval()
	if interval <= 0.0 or not is_game_active:
		return 0.0
	return max(0.0, interval - _pacing_accumulator)

# Called every frame by Game.gd while the game is active.
func tick_pacing(delta: float) -> void:
	if not is_game_active:
		return
	if pacing_mode == "pause":
		return
	var interval: float = get_pacing_interval()
	if interval <= 0.0:
		return
	_pacing_accumulator += delta
	if _pacing_accumulator >= interval:
		_pacing_accumulator -= interval
		advance_day()

# ── Intra-day item tracking ───────────────────────────────────────────────────

func on_item_surfaced() -> void:
	_items_surfaced_today += 1

func get_items_surfaced_today() -> int:
	return _items_surfaced_today

func reset_items_surfaced_today() -> void:
	_items_surfaced_today = 0

func modify_stat(stat_name: String, amount: int) -> void:
	match stat_name:
		"member_count":
			member_count = clampi(member_count + amount, 0, max_stats)
		"morale":
			morale = clampi(morale + amount, 0, max_stats)
		"reputation":
			reputation = clampi(reputation + amount, 0, max_stats)
		"activity":
			activity = clampi(activity + amount, 0, max_stats)
	_check_game_conditions()
	stats_changed.emit()

func advance_day() -> void:
	if not is_game_active:
		return
	current_day += 1
	member_days += member_count
	# Per-day natural cool-down – fires exactly once per logical day advance.
	if not _day_decay_applied:
		_apply_natural_drift()
		_day_decay_applied = true
	# Reset intra-day counters for the new day.
	_items_surfaced_today = 0
	_day_decay_applied = false
	# Check delayed consequences through EventManager.
	EventManager.check_delayed_consequences()
	day_advanced.emit(current_day)
	_check_game_conditions()
	_check_level_up()
	stats_changed.emit()

func _apply_natural_drift() -> void:
	# Stats above the baseline lose a share of their excess every day.
	# Below the baseline there is no extra decay (trouble comes from choices).
	if morale > DRIFT_BASELINE:
		morale = clampi(morale - max(1, int(round(float(morale - DRIFT_BASELINE) * DRIFT_RATE_MORALE))), 0, max_stats)
	if reputation > DRIFT_BASELINE:
		reputation = clampi(reputation - max(1, int(round(float(reputation - DRIFT_BASELINE) * DRIFT_RATE_REPUTATION))), 0, max_stats)
	if activity > DRIFT_BASELINE:
		activity = clampi(activity - max(1, int(round(float(activity - DRIFT_BASELINE) * DRIFT_RATE_ACTIVITY))), 0, max_stats)

func _check_game_conditions() -> void:
	if not is_game_active:
		return
	if morale <= 0:
		last_ending = "Group Disbanded"
		is_game_active = false
		game_over.emit("Group Disbanded")
		return
	if member_count <= 0:
		last_ending = "Group Empty"
		is_game_active = false
		game_over.emit("Group Empty")
		return
	if not _golden_era_announced and member_count >= 50 and morale >= 90 and reputation >= 90 and activity >= 90:
		_golden_era_announced = true
		golden_era_achieved.emit()

func _check_level_up() -> void:
	var thresholds: Array[int] = [100, 300, 600, 1000, 1500, 2100, 2800, 3600, 4500, 5500, 6600]
	var new_level: int = 1
	for i in range(thresholds.size()):
		if member_days >= thresholds[i]:
			new_level = i + 2
	if new_level > group_level:
		group_level = new_level

## Total score used for the final rating.
func get_final_score() -> int:
	return morale + reputation + activity + min(member_count, 100)

## Final rating once the 30-day goal is reached.
func compute_grade() -> String:
	var score: int = get_final_score()
	if score >= 350:
		return "S"
	if score >= 300:
		return "A"
	if score >= 250:
		return "B"
	if score >= 190:
		return "C"
	return "D"

func get_grade_comment(grade: String) -> String:
	match grade:
		"S":
			return "传奇群主！这个群组已经成为整个论坛的传说。"
		"A":
			return "出色的经营：群组氛围活跃，口碑极佳。"
		"B":
			return "稳健的表现：群组运转良好，还有上升空间。"
		"C":
			return "勉强守住：群组还在，但需要更多用心经营。"
		_:
			return "惊险过关：群组摇摇欲坠，下次会更好。"

## Called when the player finishes day DAYS_TO_WIN.
func complete_game() -> void:
	if not is_game_active:
		return
	last_grade = compute_grade()
	last_ending = "Victory"
	is_game_active = false
	victory_reached.emit(last_grade)

func apply_event_outcome(outcomes: Array[Dictionary]) -> void:
	for outcome in outcomes:
		if outcome.has("stat") and outcome.has("amount"):
			modify_stat(outcome["stat"], outcome["amount"])
		if outcome.has("member_join"):
			member_count = clampi(member_count + 1, 0, max_stats)
		if outcome.has("member_leave"):
			member_count = clampi(member_count - 1, 0, max_stats)

func get_save_data() -> Dictionary:
	return {
		"member_count": member_count,
		"morale": morale,
		"reputation": reputation,
		"activity": activity,
		"current_day": current_day,
		"group_level": group_level,
		"member_days": member_days,
		"group_name": group_name,
		"pacing_mode": pacing_mode,
		"dialogue_speed": dialogue_speed,
		"items_surfaced_today": _items_surfaced_today,
		"day_decay_applied": _day_decay_applied,
		"last_ending": last_ending,
		"last_grade": last_grade
	}

func load_save_data(data: Dictionary) -> void:
	member_count = int(data.get("member_count", 50))
	morale = int(data.get("morale", 60))
	reputation = int(data.get("reputation", 50))
	activity = int(data.get("activity", 40))
	current_day = int(data.get("current_day", 1))
	group_level = int(data.get("group_level", 1))
	member_days = int(data.get("member_days", 0))
	group_name = str(data.get("group_name", DEFAULT_GROUP_NAME))
	if group_name == "":
		group_name = DEFAULT_GROUP_NAME
	var saved_pacing: String = str(data.get("pacing_mode", "pause"))
	# The redesigned flow starts paused; legacy saves that stored "normal"
	# are normalized to "pause" so loading never races the player.
	pacing_mode = saved_pacing if saved_pacing in ["pause", "fast"] else "pause"
	dialogue_speed = str(data.get("dialogue_speed", "fast"))
	if dialogue_speed not in DIALOGUE_SPEED_VALUES:
		dialogue_speed = "fast"
	_items_surfaced_today = int(data.get("items_surfaced_today", 0))
	_day_decay_applied = bool(data.get("day_decay_applied", false))
	last_ending = ""
	last_grade = ""
	_golden_era_announced = false
	_pacing_accumulator = 0.0  # reset real-time accumulator on load
	is_game_active = true
	stats_changed.emit()
	pacing_changed.emit(pacing_mode)
