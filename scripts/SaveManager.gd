extends Node

const SAVE_DIR: String = "user://saves/"
const SAVE_SLOTS: int = 3

var current_slot: int = 0

# Shell state is populated by Game.gd before/after save operations.
# Stored here so load_game can expose it to the next Game._ready().
var _pending_shell_state: Dictionary = {}

func _ready() -> void:
	_ensure_save_directory()

func _ensure_save_directory() -> void:
	var dir: DirAccess = DirAccess.open("user://")
	if not dir.dir_exists("saves"):
		dir.make_dir("saves")

func get_save_path(slot: int) -> String:
	return SAVE_DIR + "save_" + str(slot) + ".json"

## Save the game.  If a Game node is provided its shell state is included.
func save_game(slot: int, game_node = null) -> bool:
	var shell_state: Dictionary = {}
	if game_node != null and game_node.has_method("get_shell_save_data"):
		shell_state = game_node.get_shell_save_data()

	var save_data: Dictionary = {
		"version": "2.0.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": slot,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": SteamManager.save_achievements_to_save(),
		"event_state": EventManager.get_save_data(),
		"moderation_state": ModerationManager.get_save_data(),
		"vote_state": VoteManager.get_save_data(),
		"shell_state": shell_state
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
		# Convert untyped JSON array to typed Array[Dictionary] for MemberGenerator.
		var raw_members: Array = save_data["members"]
		var typed_members: Array[Dictionary] = []
		for m in raw_members:
			typed_members.append(m)
		MemberGenerator.load_members_data(typed_members)
	
	if save_data.has("achievements"):
		# Normalize legacy saves where achievements was serialized as {} instead of [].
		# JSON parses {} as Dictionary; guard against that before handing to SteamManager.
		var raw_achievements = save_data["achievements"]
		var typed_achievements: Array = []
		if raw_achievements is Array:
			typed_achievements = raw_achievements
		# else: raw_achievements is a Dictionary (legacy empty object) or unexpected type;
		# treat as no achievements unlocked (safe default).
		SteamManager.load_achievements_from_save(typed_achievements)
	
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
	
	# Restore moderation state (safe-defaults for legacy saves that lack it).
	if save_data.has("moderation_state"):
		ModerationManager.load_save_data(save_data["moderation_state"])
	else:
		ModerationManager.reset()

	# Restore vote state (safe-defaults for legacy saves that lack it – M3-CMP-001).
	if save_data.has("vote_state"):
		VoteManager.load_save_data(save_data["vote_state"])
	else:
		VoteManager.reset()
	
	# Store shell state to be consumed by Game._ready() after scene load.
	# Legacy saves (format < 2 or missing) get an empty format-2 marker so the
	# Game scene rebuilds its feed from day state without replaying the intro modal.
	var raw_shell = save_data.get("shell_state", {})
	if raw_shell is Dictionary and int(raw_shell.get("format", 0)) >= 2:
		_pending_shell_state = raw_shell
	else:
		_pending_shell_state = {"format": 2, "feed_items": []}

	current_slot = slot
	return true

## Called from Game._ready() to pick up the shell state that was stored during load_game().
## Returns an empty dict for new games or legacy saves without shell state.
func get_shell_state() -> Dictionary:
	var state: Dictionary = _pending_shell_state.duplicate(true)
	# Clear after consumption so a subsequent scene entry starts fresh.
	_pending_shell_state.clear()
	return state

## Drop any pending shell state (called when starting a brand-new game).
func clear_pending_shell_state() -> void:
	_pending_shell_state.clear()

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
	var gs: Dictionary = save_data.get("game_state", {})
	return {
		"slot": int(save_data.get("slot", slot)),
		"timestamp": str(save_data.get("timestamp", "")),
		"day": int(gs.get("current_day", 0)),
		"member_count": int(gs.get("member_count", 0)),
		"group_level": int(gs.get("group_level", 1)),
		"group_name": str(gs.get("group_name", "星夜茶馆"))
	}

func get_all_save_info() -> Array[Dictionary]:
	var saves: Array[Dictionary] = []
	for i in range(1, SAVE_SLOTS + 1):
		saves.append(get_save_info(i))
	return saves

## Auto-save using the current slot.  Pass the active Game node to include shell state.
func auto_save(game_node = null) -> bool:
	if current_slot > 0:
		return save_game(current_slot, game_node)
	return false
