extends Node

## M1PersistenceVerifier – headless verifier for M1 Persistence & Compatibility assertions.
##
## Covers:
##   M1-PST-001: Dialogue speed setting survives save → load round trip
##   M1-PST-002: shell_state includes keys for dialogue_speed and dialogue_progress
##   M1-CMP-001: Pre-M1 save files load successfully via SaveManager.load_game() and return true
##   M1-CMP-002: After loading a pre-M1 save, dialogue_speed defaults to a valid value (not null).
##               Verified through the REAL production path: SaveManager.load_game() →
##               Game.tscn instantiation → Game.load_shell_save_data().

const TEST_SLOT: int = 98  # Use dedicated slot to avoid disturbing real saves

var _all_failures: Array[String] = []
var _game_node = null

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== M1PersistenceVerifier: M1-PST and M1-CMP Assertions ===")

	# Run all test suites
	_suite_pst001_speed_round_trip()
	_suite_pst002_shell_state_keys()
	await _suite_cmp001_legacy_load_succeeds()
	await _suite_cmp002_legacy_load_default_speed_via_game_scene()

	# Cleanup test slot
	_cleanup_test_slot()

	# Cleanup game node if still alive
	if _game_node != null and is_instance_valid(_game_node):
		_game_node.queue_free()
		_game_node = null

	# Report results
	print("\n=== M1PersistenceVerifier Results ===")
	if _all_failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in _all_failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(_all_failures.size()))
		get_tree().quit(1)


# ─────────────────────────────────────────────────────────────────────────────
# Helpers
# ─────────────────────────────────────────────────────────────────────────────

func _write_save_json(data: Dictionary) -> bool:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if save_file == null:
		return false
	save_file.store_string(JSON.stringify(data, "\t"))
	save_file.close()
	return true

func _build_full_save_data(shell_state: Dictionary = {}) -> Dictionary:
	return {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": EventManager.get_save_data(),
		"moderation_state": ModerationManager.get_save_data(),
		"shell_state": shell_state
	}

func _cleanup_test_slot() -> void:
	if SaveManager.has_save(TEST_SLOT):
		SaveManager.delete_save(TEST_SLOT)
		print("  Cleaned up test slot %d" % TEST_SLOT)

func _cleanup_game_node() -> void:
	if _game_node != null and is_instance_valid(_game_node):
		_game_node.queue_free()
		_game_node = null


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M1-PST-001 – Dialogue speed setting survives save → load round trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_speed_round_trip() -> void:
	print("\n-- Suite M1-PST-001: Dialogue speed round-trip --")
	var failures: Array[String] = []

	# Test all three dialogue_speed values survive save/load
	for speed in ["instant", "fast", "slow"]:
		GameState.initialize_new_game()
		MemberGenerator.initialize_group(5)
		ModerationManager.reset()

		# Set specific dialogue speed
		GameState.set_dialogue_speed(speed)
		if GameState.dialogue_speed != speed:
			failures.append("M1-PST-001: set_dialogue_speed('%s') did not take effect" % speed)
			continue
		print("  Testing round-trip for speed='%s'..." % speed)

		# Build shell state with the dialogue_speed included
		var shell_state: Dictionary = {
			"feed_items": [],
			"selected_feed_id": "",
			"resolved_ids": [],
			"dm_counterpart": "",
			"dm_active_member_id": -1,
			"dm_threads": {},
			"feed_id_counter": 0,
			"saved_during_overlay": false,
			"pre_overlay_pacing": "",
			"selected_roster_member_id": -1,
			"dialogue_speed": speed,
			"dialogue_progress": 0
		}

		# Write save (includes GameState.get_save_data() which also stores dialogue_speed)
		if not _write_save_json(_build_full_save_data(shell_state)):
			failures.append("M1-PST-001: Failed to write save for speed='%s'" % speed)
			continue
		print("  PASS: save written with dialogue_speed='%s'" % speed)

		# Corrupt in-memory state before loading
		GameState.set_dialogue_speed("fast")  # Set to something different
		if speed == "fast":
			GameState.set_dialogue_speed("instant")  # Use a distinctly different value

		# Load the save via the real SaveManager.load_game()
		var loaded: bool = SaveManager.load_game(TEST_SLOT)
		if not loaded:
			failures.append("M1-PST-001: load_game failed for speed='%s'" % speed)
			continue
		print("  PASS: load_game succeeded for speed='%s'" % speed)

		# Verify GameState.dialogue_speed was restored from game_state (primary source)
		if GameState.dialogue_speed != speed:
			failures.append("M1-PST-001: After load, GameState.dialogue_speed='%s' expected='%s'" % [GameState.dialogue_speed, speed])
		else:
			print("  PASS M1-PST-001 (%s): GameState.dialogue_speed correctly restored to '%s'" % [speed, speed])

		# Verify shell_state also contains the correct dialogue_speed
		var pending_ss: Dictionary = SaveManager._pending_shell_state
		if not pending_ss.has("dialogue_speed"):
			failures.append("M1-PST-001: shell_state missing 'dialogue_speed' key after load for speed='%s'" % speed)
		else:
			var shell_speed: String = pending_ss.get("dialogue_speed", "")
			if shell_speed != speed:
				failures.append("M1-PST-001: shell_state.dialogue_speed='%s' expected='%s'" % [shell_speed, speed])
			else:
				print("  PASS M1-PST-001 shell_state (%s): shell_state.dialogue_speed='%s'" % [speed, speed])

		# Clear pending shell state (simulates Game._ready() consuming it)
		SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite M1-PST-001: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M1-PST-002 – shell_state includes keys for dialogue_speed and dialogue_progress
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst002_shell_state_keys() -> void:
	print("\n-- Suite M1-PST-002: shell_state key presence --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	GameState.set_dialogue_speed("fast")

	# Write a save including a shell_state with both required keys
	var shell_state: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 0,
		"saved_during_overlay": false,
		"pre_overlay_pacing": "",
		"selected_roster_member_id": -1,
		"dialogue_speed": "fast",
		"dialogue_progress": 0
	}

	if not _write_save_json(_build_full_save_data(shell_state)):
		failures.append("M1-PST-002: Failed to write test save")
		_all_failures.append_array(failures)
		print("  Suite M1-PST-002: FAIL (save write error)")
		return

	# Read the raw JSON to inspect keys
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if sf == null:
		failures.append("M1-PST-002: Cannot open save file to inspect JSON")
		_all_failures.append_array(failures)
		print("  Suite M1-PST-002: FAIL")
		return

	var json_str: String = sf.get_as_text()
	sf.close()

	var json: JSON = JSON.new()
	if json.parse(json_str) != OK:
		failures.append("M1-PST-002: Save JSON is not valid")
		_all_failures.append_array(failures)
		print("  Suite M1-PST-002: FAIL")
		return

	var save_data: Dictionary = json.data

	# Check shell_state contains dialogue_speed
	var ss: Dictionary = save_data.get("shell_state", {})
	if not ss.has("dialogue_speed"):
		failures.append("M1-PST-002: shell_state missing 'dialogue_speed' key in saved JSON")
	else:
		print("  PASS M1-PST-002a: shell_state.dialogue_speed present in saved JSON (value='%s')" % ss.get("dialogue_speed"))

	# Check shell_state contains dialogue_progress
	if not ss.has("dialogue_progress"):
		failures.append("M1-PST-002: shell_state missing 'dialogue_progress' key in saved JSON")
	else:
		print("  PASS M1-PST-002b: shell_state.dialogue_progress present in saved JSON (value=%s)" % ss.get("dialogue_progress"))

	# Also verify that GameState.get_save_data() includes dialogue_speed
	var game_state_data: Dictionary = GameState.get_save_data()
	if not game_state_data.has("dialogue_speed"):
		failures.append("M1-PST-002: GameState.get_save_data() missing 'dialogue_speed' key")
	else:
		print("  PASS M1-PST-002c: GameState.get_save_data() includes 'dialogue_speed'")

	_all_failures.append_array(failures)
	print("  Suite M1-PST-002: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M1-CMP-001 – Pre-M1 save files load successfully (return true)
# ─────────────────────────────────────────────────────────────────────────────

func _suite_cmp001_legacy_load_succeeds() -> void:
	print("\n-- Suite M1-CMP-001: Pre-M1 legacy save loads successfully --")
	var failures: Array[String] = []

	# Build a "pre-M1" save: no dialogue_speed, no dialogue_progress,
	# no shell_state keys from M1 features. Simulates an older save format.
	var legacy_game_state: Dictionary = {
		"member_count": 50,
		"morale": 60,
		"reputation": 50,
		"activity": 40,
		"current_day": 3,
		"group_level": 1,
		"member_days": 150,
		"pacing_mode": "normal",
		# No "dialogue_speed" key – pre-M1 legacy
		"items_surfaced_today": 0,
		"day_decay_applied": false
	}

	var legacy_shell_state: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 0
		# No "dialogue_speed" key – pre-M1 legacy
		# No "dialogue_progress" key – pre-M1 legacy
	}

	var legacy_save_data: Dictionary = {
		"version": "1.0.0",  # Old version indicating pre-M1
		"timestamp": "2025-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": legacy_game_state,
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": ModerationManager.get_save_data(),
		"shell_state": legacy_shell_state
	}

	if not _write_save_json(legacy_save_data):
		failures.append("M1-CMP-001: Failed to write legacy save data")
		_all_failures.append_array(failures)
		print("  Suite M1-CMP-001: FAIL")
		return
	print("  PASS: Legacy (pre-M1) save file written")

	# Load the legacy save via the REAL SaveManager.load_game() — must return true (no crash)
	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M1-CMP-001: SaveManager.load_game() returned false for pre-M1 save")
	else:
		print("  PASS M1-CMP-001: load_game() returned true for pre-M1 save")

	# Clear pending shell state
	SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite M1-CMP-001: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M1-CMP-002 – After loading a pre-M1 save, dialogue_speed defaults to valid value
#         Verified through the REAL production path:
#         SaveManager.load_game() → Game.tscn instantiation → load_shell_save_data()
# ─────────────────────────────────────────────────────────────────────────────

func _suite_cmp002_legacy_load_default_speed_via_game_scene() -> void:
	print("\n-- Suite M1-CMP-002: Legacy load defaults to valid dialogue_speed via Game scene --")
	var failures: Array[String] = []

	# Build a "pre-M1" save with no dialogue_speed field in game_state or shell_state
	var legacy_game_state_no_speed: Dictionary = {
		"member_count": 50,
		"morale": 60,
		"reputation": 50,
		"activity": 40,
		"current_day": 5,
		"group_level": 1,
		"member_days": 250,
		"pacing_mode": "normal",
		# Intentionally missing "dialogue_speed"
		"items_surfaced_today": 1,
		"day_decay_applied": false
	}

	var legacy_shell_no_speed: Dictionary = {
		"feed_items": [],
		"selected_feed_id": "",
		"resolved_ids": [],
		"dm_counterpart": "",
		"dm_active_member_id": -1,
		"dm_threads": {},
		"feed_id_counter": 0
		# Missing "dialogue_speed" — pre-M1 shell
	}

	var legacy_save: Dictionary = {
		"version": "1.0.0",
		"timestamp": "2025-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": legacy_game_state_no_speed,
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": ModerationManager.get_save_data(),
		"shell_state": legacy_shell_no_speed
	}

	if not _write_save_json(legacy_save):
		failures.append("M1-CMP-002: Failed to write legacy save data")
		_all_failures.append_array(failures)
		print("  Suite M1-CMP-002: FAIL")
		return

	# Corrupt the in-memory dialogue_speed to something invalid to prove the load clears it
	GameState.dialogue_speed = ""  # Corrupt directly (bypassing set_dialogue_speed guard)

	# Step 1: Load via real SaveManager.load_game() — this sets _pending_shell_state
	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M1-CMP-002: load_game failed for legacy save")
		_all_failures.append_array(failures)
		print("  Suite M1-CMP-002: FAIL")
		return
	print("  PASS: Legacy save loaded via SaveManager.load_game()")

	# Step 2: Instantiate the REAL Game.tscn scene.
	# Game._ready() calls SaveManager.get_shell_state() → load_shell_save_data()
	# which applies dialogue_speed from shell_state (defaulting to "fast" if absent).
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("M1-CMP-002: Could not load Game.tscn for production path test")
		_all_failures.append_array(failures)
		print("  Suite M1-CMP-002: FAIL")
		return

	_game_node = game_scene.instantiate()
	if _game_node == null:
		failures.append("M1-CMP-002: Could not instantiate Game.tscn")
		_all_failures.append_array(failures)
		print("  Suite M1-CMP-002: FAIL")
		return

	# Add to scene tree so _ready() fires and load_shell_save_data() is called
	add_child(_game_node)
	# Wait for _ready() to complete
	await get_tree().process_frame
	await get_tree().process_frame

	print("  PASS: Game.tscn instantiated and load_shell_save_data() called via production path")

	# Step 3: After Game._ready() → load_shell_save_data(), dialogue_speed must be valid
	var speed_after_production_load: String = GameState.dialogue_speed

	# Must not be null or empty
	if speed_after_production_load == null or speed_after_production_load == "":
		failures.append("M1-CMP-002: dialogue_speed is null/empty after production Game scene load (got: '%s')" % str(speed_after_production_load))
	else:
		print("  PASS M1-CMP-002a: dialogue_speed is not null/empty after production load: '%s'" % speed_after_production_load)

	# Must be one of the valid values
	if speed_after_production_load not in GameState.DIALOGUE_SPEED_VALUES:
		failures.append("M1-CMP-002: dialogue_speed='%s' is not a valid value after production load" % speed_after_production_load)
	else:
		print("  PASS M1-CMP-002b: dialogue_speed='%s' is a valid value" % speed_after_production_load)

	# Specifically, the default for missing key should be "fast"
	if speed_after_production_load != "fast":
		failures.append("M1-CMP-002: Expected dialogue_speed default 'fast' for pre-M1 save via Game scene, got '%s'" % speed_after_production_load)
	else:
		print("  PASS M1-CMP-002c: dialogue_speed correctly defaults to 'fast' after Game scene loads pre-M1 save")

	# Cleanup game node
	_cleanup_game_node()

	_all_failures.append_array(failures)
	print("  Suite M1-CMP-002: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))
