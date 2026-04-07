extends Node

## ContentProvider — M1 Content Abstraction Layer
##
## Acts as the single interface between EventManager and dialogue content.
## Default implementation loads JSON templates from res://data/dialogues/.
##
## Dialogue data structure per event:
##   {
##     "turns": [
##       { "speaker_role": "member1|member2|bystander|system", "text": "..." },
##       ...
##     ],
##     "major": bool   # true = multi-turn (≥2 turns), false = single bubble
##   }
##
## Gracefully degrades to empty data when JSON is missing or malformed.

signal dialogues_loaded

# Holds all loaded dialogue data keyed by event_id.
# { event_id: { "turns": [...], "major": bool } }
var _dialogue_cache: Dictionary = {}

var _load_error: String = ""
var _is_loaded: bool = false

func _ready() -> void:
	_load_all_dialogues()

# ── Public API ────────────────────────────────────────────────────────────────

## Returns dialogue data for the given event_id.
## Returns a Dictionary with keys:
##   "turns"  — Array of { "speaker_role", "text" } dicts
##   "major"  — bool
## Returns empty default data (turns=[], major=false) on missing/malformed JSON.
func get_dialogue(event_id: String) -> Dictionary:
	if _dialogue_cache.has(event_id):
		return _dialogue_cache[event_id].duplicate(true)
	# Graceful degradation: return empty default
	return _empty_dialogue()

## Returns true when at least one dialogue entry is loaded.
func has_dialogues() -> bool:
	return not _dialogue_cache.is_empty()

## Returns the last load error string (empty if no error).
func get_load_error() -> String:
	return _load_error

## Returns true if loading completed (success or failure).
func is_loaded() -> bool:
	return _is_loaded

# ── Internal loading ──────────────────────────────────────────────────────────

func _load_all_dialogues() -> void:
	_dialogue_cache.clear()
	_load_error = ""
	
	var dir_path: String = "res://data/dialogues"
	
	if not DirAccess.dir_exists_absolute(dir_path):
		# Treat missing directory as graceful empty-data case
		_load_error = "Dialogues directory not found: " + dir_path
		_is_loaded = true
		push_warning("ContentProvider: " + _load_error)
		dialogues_loaded.emit()
		return
	
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		_load_error = "Cannot open dialogues directory: " + dir_path
		_is_loaded = true
		push_warning("ContentProvider: " + _load_error)
		dialogues_loaded.emit()
		return
	
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	var files_loaded: int = 0
	var files_failed: int = 0
	
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var full_path: String = dir_path + "/" + file_name
			var result: bool = _load_dialogue_file(full_path)
			if result:
				files_loaded += 1
			else:
				files_failed += 1
		file_name = dir.get_next()
	
	dir.list_dir_end()
	
	_is_loaded = true
	
	if files_loaded == 0 and files_failed == 0:
		_load_error = "No .json files found in " + dir_path
		push_warning("ContentProvider: " + _load_error)
	elif files_failed > 0:
		_load_error = str(files_failed) + " file(s) failed to load"
		push_warning("ContentProvider: " + _load_error)
	
	dialogues_loaded.emit()

func _load_dialogue_file(file_path: String) -> bool:
	if not FileAccess.file_exists(file_path):
		push_warning("ContentProvider: File not found: " + file_path)
		return false
	
	var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_warning("ContentProvider: Cannot open file: " + file_path)
		return false
	
	var json_string: String = file.get_as_text()
	file.close()
	
	var json: JSON = JSON.new()
	var parse_result: int = json.parse(json_string)
	if parse_result != OK:
		push_warning("ContentProvider: JSON parse error in " + file_path + ": " + json.get_error_message())
		return false
	
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("ContentProvider: Root of " + file_path + " is not a Dictionary")
		return false
	
	var dialogues = data.get("dialogues", null)
	if dialogues == null or typeof(dialogues) != TYPE_DICTIONARY:
		push_warning("ContentProvider: Missing 'dialogues' key in " + file_path)
		return false
	
	var count: int = 0
	for event_id in dialogues.keys():
		var entry = dialogues[event_id]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		
		var normalized: Dictionary = _normalize_entry(entry)
		if normalized.is_empty():
			continue
		
		_dialogue_cache[event_id] = normalized
		count += 1
	
	return count > 0

## Normalize and validate a raw entry from JSON.
## Returns empty dict if invalid, otherwise returns cleaned { turns, major }.
func _normalize_entry(entry: Dictionary) -> Dictionary:
	var raw_turns = entry.get("turns", null)
	if raw_turns == null or typeof(raw_turns) != TYPE_ARRAY:
		return {}
	
	var turns: Array[Dictionary] = []
	for t in raw_turns:
		if typeof(t) != TYPE_DICTIONARY:
			continue
		var speaker_role: String = t.get("speaker_role", "system")
		var text: String = t.get("text", "")
		if text.is_empty():
			continue
		turns.append({"speaker_role": speaker_role, "text": text})
	
	if turns.is_empty():
		return {}
	
	var major: bool = entry.get("major", turns.size() >= 2)
	
	return {
		"turns": turns,
		"major": major
	}

## Returns the canonical empty/default dialogue.
func _empty_dialogue() -> Dictionary:
	return {
		"turns": [],
		"major": false
	}

## Load a single dialogue file from an arbitrary path and merge into cache.
## Used by tests to verify graceful degradation on malformed JSON files.
## Returns true if at least one dialogue was loaded from the file, false otherwise.
## On malformed/invalid JSON, logs a warning and returns false (no crash).
func load_dialogue_file_for_test(file_path: String) -> bool:
	return _load_dialogue_file(file_path)
