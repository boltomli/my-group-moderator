extends Node

signal content_unlocked(unlock_id: String)

var unlocked_features: Array[String] = []

const UNLOCKS: Array[Dictionary] = [
	{"id": "member_notes", "level": 3, "name": "成员备注", "desc": "可以为成员添加私密备注"},
	{"id": "pin_message", "level": 5, "name": "置顶消息", "desc": "可以置顶重要通知"},
	{"id": "event_filter", "level": 7, "name": "事件筛选", "desc": "可以过滤特定类型事件"},
	{"id": "temp_ban", "level": 9, "name": "临时封禁", "desc": "可以设定封禁时限"},
	{"id": "mass_notify", "level": 11, "name": "群发通知", "desc": "向所有成员发送通知"},
	{"id": "weekly_report", "level": 13, "name": "详细周报", "desc": "查看详细的统计报表"},
	{"id": "member_search", "level": 15, "name": "成员搜索", "desc": "快速搜索特定成员"},
	{"id": "event_veto", "level": 18, "name": "事件否决权", "desc": "可以跳过不想处理的事件"},
	{"id": "auto_mod", "level": 20, "name": "自动审核", "desc": "自动处理简单违规"}
]

func _ready() -> void:
	GameState.day_advanced.connect(_check_unlocks)

func _check_unlocks(_day: int) -> void:
	var level: int = GameState.group_level
	for unlock in UNLOCKS:
		if unlock["id"] not in unlocked_features and level >= unlock["level"]:
			_unlock_feature(unlock)

func _unlock_feature(unlock: Dictionary) -> void:
	unlocked_features.append(unlock["id"])
	content_unlocked.emit(unlock["id"])
	NotificationManager.add_notification("achievement", "新功能解锁: " + unlock["name"] + " - " + unlock["desc"], "unlock")

func is_unlocked(feature_id: String) -> bool:
	return feature_id in unlocked_features

func get_all_unlocks() -> Array[Dictionary]:
	return UNLOCKS

func get_unlocked_list() -> Array[String]:
	return unlocked_features

func save_data() -> Array:
	return unlocked_features

func load_data(data: Array) -> void:
	unlocked_features.clear()
	for item in data:
		unlocked_features.append(item)
