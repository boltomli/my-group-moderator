extends Node

signal achievement_unlocked(achievement_id: String)
signal cloud_save_completed
signal cloud_save_conflict(local_newer: bool)

var achievements_registry: Dictionary = {}
var is_steam_initialized: bool = false

const ACHIEVEMENTS: Array[Dictionary] = [
	{"id": "FIRST_DAY", "name": "第一天", "desc": "完成第一天的管理"},
	{"id": "WEEK_ONE", "name": "第一周", "desc": "管理群组一周"},
	{"id": "MONTH_ONE", "name": "一个月", "desc": "管理群组一个月"},
	{"id": "PEACEMAKER", "name": "和平使者", "desc": "连续7天没有 drama 事件"},
	{"id": "IRON_FIST", "name": "铁腕治群", "desc": "一天内处理5个违规"},
	{"id": "POPULAR", "name": "人气群主", "desc": "成员数达到100"},
	{"id": "RESPECTED", "name": "德高望重", "desc": "声望达到90"},
	{"id": "ACTIVE", "name": "活跃达人", "desc": "活跃度达到90"},
	{"id": "GOLDEN_ERA", "name": "黄金时代", "desc": "四项指标同时超过90"},
	{"id": "SURVIVOR", "name": "幸存者", "desc": "在群组危机中存活"},
	{"id": "BUILDER", "name": "建设者", "desc": "将群组升到10级"},
	{"id": "VETERAN", "name": "资深群主", "desc": "游戏天数达到100"},
	{"id": "MOD_TEAM", "name": "管理团队", "desc": "招募3名管理员"},
	{"id": "DRAMA_KING", "name": "Drama之王", "desc": "经历了10次 drama 事件"},
	{"id": "PERFECT_WEEK", "name": "完美一周", "desc": "一周内所有指标上升"}
]

func _ready() -> void:
	_initialize_achievements()
	_connect_signals()

func _connect_signals() -> void:
	GameState.day_advanced.connect(_on_day_advanced)
	GameState.golden_era_achieved.connect(_on_golden_era)
	GameState.game_over.connect(_on_game_over)

func _initialize_achievements() -> void:
	for achievement in ACHIEVEMENTS:
		achievements_registry[achievement["id"]] = {
			"unlocked": false,
			"name": achievement["name"],
			"desc": achievement["desc"]
		}

func unlock_achievement(achievement_id: String) -> bool:
	if not achievements_registry.has(achievement_id):
		return false
	
	if achievements_registry[achievement_id]["unlocked"]:
		return false
	
	achievements_registry[achievement_id]["unlocked"] = true
	achievement_unlocked.emit(achievement_id)
	NotificationManager.notify_achievement(achievements_registry[achievement_id]["name"])
	
	_set_steam_achievement(achievement_id)
	return true

func _set_steam_achievement(achievement_id: String) -> void:
	if is_steam_initialized:
		pass

func _on_day_advanced(day: int) -> void:
	if day == 1:
		unlock_achievement("FIRST_DAY")
	if day == 7:
		unlock_achievement("WEEK_ONE")
	if day == 30:
		unlock_achievement("MONTH_ONE")
	if day == 100:
		unlock_achievement("VETERAN")

func _on_golden_era() -> void:
	unlock_achievement("GOLDEN_ERA")

func _on_game_over(reason: String) -> void:
	if reason == "Group Disbanded":
		unlock_achievement("SURVIVOR")

func get_achievement_progress() -> Dictionary:
	var unlocked: int = 0
	for achievement in achievements_registry:
		if achievements_registry[achievement]["unlocked"]:
			unlocked += 1
	return {
		"unlocked": unlocked,
		"total": achievements_registry.size()
	}

func get_unlocked_achievements() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for achievement_id in achievements_registry:
		if achievements_registry[achievement_id]["unlocked"]:
			result.append({
				"id": achievement_id,
				"name": achievements_registry[achievement_id]["name"],
				"desc": achievements_registry[achievement_id]["desc"]
			})
	return result

func save_achievements_to_save() -> Array:
	var data: Array = []
	for achievement_id in achievements_registry:
		if achievements_registry[achievement_id]["unlocked"]:
			data.append(achievement_id)
	return data

func load_achievements_from_save(data: Array) -> void:
	for achievement_id in data:
		if achievements_registry.has(achievement_id):
			achievements_registry[achievement_id]["unlocked"] = true

func save_to_cloud(slot: int) -> void:
	if is_steam_initialized:
		pass
	cloud_save_completed.emit()

func load_from_cloud(slot: int) -> bool:
	if is_steam_initialized:
		pass
	return false

func check_cloud_conflict(slot: int) -> bool:
	return false

func initialize_steam() -> bool:
	is_steam_initialized = true
	return true
