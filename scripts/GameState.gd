extends Node

signal stats_changed
signal day_advanced(new_day: int)
signal game_over(reason: String)
signal golden_era_achieved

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
	activity = clampi(activity - 2, 0, max_stats)
	morale = clampi(morale - 1, 0, max_stats)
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
		"member_days": member_days
	}

func load_save_data(data: Dictionary) -> void:
	member_count = data.get("member_count", 50)
	morale = data.get("morale", 60)
	reputation = data.get("reputation", 50)
	activity = data.get("activity", 40)
	current_day = data.get("current_day", 1)
	group_level = data.get("group_level", 1)
	member_days = data.get("member_days", 0)
	is_game_active = true
	stats_changed.emit()
