extends Node

const SAVE_DIR: String = "user://saves/"
const SAVE_SLOTS: int = 3

var current_slot: int = 0

func _ready() -> void:
	_ensure_save_directory()

func _ensure_save_directory() -> void:
	var dir: DirAccess = DirAccess.open("user://")
	if not dir.dir_exists("saves"):
		dir.make_dir("saves")

func get_save_path(slot: int) -> String:
	return SAVE_DIR + "save_" + str(slot) + ".json"

func save_game(slot: int) -> bool:
	var save_data: Dictionary = {
		"version": "1.2.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": slot,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": SteamManager.save_achievements_to_save(),
		"event_state": EventManager.get_save_data()
	}
	
	var save_file: FileAccess = FileAccess.open(get_save_path(slot), FileAccess.WRITE)
	if save_file == null:
		return false
	
	var json_string: String = JSON.stringify(save_data, "\t")
	save_file.store_string(json_string)
	save_file.close()
	
	SteamManager.save_to_cloud(slot)
	return true

func load_game(slot: int) -> bool:
	if not has_save(slot):
		return false
	
	if SteamManager.check_cloud_conflict(slot):
		return false
	
	var save_file: FileAccess = FileAccess.open(get_save_path(slot), FileAccess.READ)
	if save_file == null:
		return false
	
	var json_string: String = save_file.get_as_text()
	save_file.close()
	
	var json: JSON = JSON.new()
	if json.parse(json_string) != OK:
		push_error("Failed to parse save file")
		return false
	
	var save_data: Dictionary = json.data
	
	if save_data.has("game_state"):
		GameState.load_save_data(save_data["game_state"])
	
	if save_data.has("members"):
		MemberGenerator.load_members_data(save_data["members"])
	
	if save_data.has("achievements"):
		SteamManager.load_achievements_from_save(save_data["achievements"])
	
	if save_data.has("event_state"):
		EventManager.load_save_data(save_data["event_state"])
	elif save_data.has("event_history"):
		# Legacy save compatibility: restore pending events from old format
		var legacy_state: Dictionary = {
			"pending_events": save_data["event_history"],
			"delayed_consequences": [],
			"recent_events": []
		}
		EventManager.load_save_data(legacy_state)
	
	current_slot = slot
	return true

func has_save(slot: int) -> bool:
	return FileAccess.file_exists(get_save_path(slot))

func delete_save(slot: int) -> bool:
	if not has_save(slot):
		return false
	
	var save_path: String = get_save_path(slot)
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	if dir:
		dir.remove(save_path)
		return true
	return false

func get_save_info(slot: int) -> Dictionary:
	if not has_save(slot):
		return {}
	
	var save_file: FileAccess = FileAccess.open(get_save_path(slot), FileAccess.READ)
	if save_file == null:
		return {}
	
	var json_string: String = save_file.get_as_text()
	save_file.close()
	
	var json: JSON = JSON.new()
	if json.parse(json_string) != OK:
		return {}
	
	var save_data: Dictionary = json.data
	return {
		"slot": save_data.get("slot", slot),
		"timestamp": save_data.get("timestamp", ""),
		"day": save_data.get("game_state", {}).get("current_day", 0),
		"member_count": save_data.get("game_state", {}).get("member_count", 0),
		"group_level": save_data.get("game_state", {}).get("group_level", 1)
	}

func get_all_save_info() -> Array[Dictionary]:
	var saves: Array[Dictionary] = []
	for i in range(1, SAVE_SLOTS + 1):
		saves.append(get_save_info(i))
	return saves

func auto_save() -> bool:
	if current_slot > 0:
		return save_game(current_slot)
	return false
