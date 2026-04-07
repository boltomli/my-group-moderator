extends Node

signal stats_changed
signal day_advanced(new_day: int)
signal game_over(reason: String)
signal golden_era_achieved
signal pacing_changed(mode: String)  # "pause" | "normal" | "fast"
signal dialogue_speed_changed(speed: String)  # "instant" | "fast" | "slow"

var member_count: int = 50
var morale: int = 60
var reputation: int = 50
var activity: int = 40
var current_day: int = 1
var group_level: int = 1
var member_days: int = 0

var max_stats: int = 100
var min_stats: int = 0

var is_game_active: bool = false

# ── Pacing / auto-progression state ──────────────────────────────────────────
# pacing_mode: "pause" | "normal" | "fast"
var pacing_mode: String = "normal"

# ── Dialogue speed setting ────────────────────────────────────────────────────
# dialogue_speed: "instant" | "fast" | "slow"
# instant: all turns appear simultaneously with < 0.05s total delay
# fast: 0.3-0.5s delay between turns
# slow: typing effect (char-by-char), ≥10-char messages take > 0.5s
var dialogue_speed: String = "fast"

# Seconds of real time per logical day at each mode.
const PACING_INTERVALS: Dictionary = {
	"pause":  0.0,   # halted
	"normal": 25.0,  # one day every 25 s
	"fast":   10.0   # one day every 10 s
}

# Accumulated real-time seconds since last day tick.
var _pacing_accumulator: float = 0.0

# Items surfaced this day so far (tracks multiple items per day without
# multiplying passive decay).
var _items_surfaced_today: int = 0

# Per-day passive-decay applied flag – ensures decay fires exactly once per
# logical day even when multiple items are resolved intra-day.
var _day_decay_applied: bool = false

func _ready() -> void:
	pass

func initialize_new_game() -> void:
	member_count = 50
	morale = 60
	reputation = 50
	activity = 40
	current_day = 1
	group_level = 1
	member_days = 0
	is_game_active = true
	pacing_mode = "normal"
	dialogue_speed = "fast"
	_pacing_accumulator = 0.0
	_items_surfaced_today = 0
	_day_decay_applied = false
	stats_changed.emit()

func get_stats() -> Dictionary:
	return {
		"member_count": member_count,
		"morale": morale,
		"reputation": reputation,
		"activity": activity,
		"current_day": current_day,
		"group_level": group_level
	}

# ── Pacing controls ───────────────────────────────────────────────────────────

func set_pacing_mode(mode: String) -> void:
	if mode not in PACING_INTERVALS:
		return
	pacing_mode = mode
	_pacing_accumulator = 0.0
	pacing_changed.emit(mode)

# ── Dialogue speed controls ───────────────────────────────────────────────────

const DIALOGUE_SPEED_VALUES: Array = ["instant", "fast", "slow"]

func set_dialogue_speed(speed: String) -> void:
	if speed not in DIALOGUE_SPEED_VALUES:
		return
	dialogue_speed = speed
	dialogue_speed_changed.emit(speed)

func get_pacing_interval() -> float:
	return PACING_INTERVALS.get(pacing_mode, 8.0)

# Called every frame by an autoloop (or manually) when the game is active.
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
	current_day += 1
	member_days += member_count
	# Per-day passive decay – fires exactly once per logical day advance.
	if not _day_decay_applied:
		activity = clampi(activity - 2, 0, max_stats)
		morale = clampi(morale - 1, 0, max_stats)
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

func _check_game_conditions() -> void:
	if morale <= 0:
		is_game_active = false
		game_over.emit("Group Disbanded")
		return
	
	if member_count <= 0:
		is_game_active = false
		game_over.emit("Group Empty")
		return
	
	if member_count >= 50 and morale >= 90 and reputation >= 90 and activity >= 90:
		golden_era_achieved.emit()

func _check_level_up() -> void:
	var thresholds: Array[int] = [100, 300, 600, 1000, 1500, 2100, 2800, 3600, 4500, 5500, 6600]
	var new_level: int = 1
	for i in range(thresholds.size()):
		if member_days >= thresholds[i]:
			new_level = i + 2
	if new_level > group_level:
		group_level = new_level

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
		"pacing_mode": pacing_mode,
		"dialogue_speed": dialogue_speed,
		"items_surfaced_today": _items_surfaced_today,
		"day_decay_applied": _day_decay_applied
	}

func load_save_data(data: Dictionary) -> void:
	member_count = data.get("member_count", 50)
	morale = data.get("morale", 60)
	reputation = data.get("reputation", 50)
	activity = data.get("activity", 40)
	current_day = data.get("current_day", 1)
	group_level = data.get("group_level", 1)
	member_days = data.get("member_days", 0)
	pacing_mode = data.get("pacing_mode", "normal")
	dialogue_speed = data.get("dialogue_speed", "fast")
	_items_surfaced_today = data.get("items_surfaced_today", 0)
	_day_decay_applied = data.get("day_decay_applied", false)
	_pacing_accumulator = 0.0  # reset real-time accumulator on load
	is_game_active = true
	stats_changed.emit()
