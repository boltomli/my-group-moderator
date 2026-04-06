extends Node

## LegacyAchievementSaveVerifier
##
## Verifies that SaveManager correctly normalizes the `achievements` field when
## loading legacy saves that stored it as `{}` (a JSON object / GDScript Dictionary)
## instead of `[]` (a JSON array / GDScript Array).
##
## Also verifies that a save with the expected array shape still loads correctly
## (control / regression test).

const TEST_SLOT: int = 98  # Dedicated slot — does not disturb real saves

var _all_failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== LegacyAchievementSaveVerifier ===")

	_run_legacy_dict_achievements()
	_run_array_achievements_control()

	_cleanup_test_slot()

	print("=== LegacyAchievementSaveVerifier DONE: %d failure(s) ===" % _all_failures.size())
	for f in _all_failures:
		push_error(f)
		print("  FAIL: " + f)

	if _all_failures.is_empty():
		print("  ALL LEGACY-ACHIEVEMENT-SAVE CHECKS PASSED")
		get_tree().quit(0)
	else:
		get_tree().quit(1)


# ── Helper: write raw JSON to test slot ───────────────────────────────────────

func _write_save_json(data: Dictionary) -> bool:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var sf: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if sf == null:
		return false
	sf.store_string(JSON.stringify(data, "\t"))
	sf.close()
	return true

func _do_load() -> bool:
	return SaveManager.load_game(TEST_SLOT)

func _minimal_game_state() -> Dictionary:
	return {
		"member_count": 5,
		"morale": 50,
		"reputation": 40,
		"activity": 35,
		"current_day": 1,
		"group_level": 1,
		"member_days": 5,
		"pacing_mode": "normal",
		"items_surfaced_today": 0,
		"day_decay_applied": false,
		"is_game_active": true
	}

func _minimal_members() -> Array:
	return [
		{
			"id": 1, "username": "TestUser", "avatar_seed": 42,
			"personality": "helpful", "activity_level": 50, "tenure": 10,
			"morale": 70, "friends": [], "enemies": []
		}
	]


# ─────────────────────────────────────────────────────────────────────────────
# Suite 1: Legacy save with achievements: {} (Dictionary) loads safely
# ─────────────────────────────────────────────────────────────────────────────

func _run_legacy_dict_achievements() -> void:
	print("\n-- Suite 1: Legacy save with achievements:{} (Dictionary) --")
	var failures: Array[String] = []

	# Build a legacy-style save where achievements was serialized as {} not []
	var legacy_save: Dictionary = {
		"version": "1.0.0",
		"timestamp": "2024-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": _minimal_game_state(),
		"members": _minimal_members(),
		"achievements": {}  # Legacy format: JSON object instead of array
		# No event_state / moderation_state / shell_state (also tests safe defaults)
	}

	# Reset SteamManager achievements to known state before load
	SteamManager._initialize_achievements()
	var achievements_before: Dictionary = SteamManager.achievements_registry.duplicate(true)

	if not _write_save_json(legacy_save):
		failures.append("LEGACY-ACH-001: Cannot write legacy save fixture")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL (write failed)")
		return

	# This should succeed without a runtime error even though achievements is a Dictionary
	if not _do_load():
		failures.append("LEGACY-ACH-001: load_game returned false for legacy save with achievements:{}")
		_all_failures.append_array(failures)
		print("  Suite 1: FAIL")
		return
	print("  PASS: load_game succeeded with achievements:{}")

	# achievements_registry should remain in initial (all-false) state since {} has no entries
	var all_locked: bool = true
	for achievement_id in SteamManager.achievements_registry:
		if SteamManager.achievements_registry[achievement_id]["unlocked"]:
			all_locked = false
			break
	if not all_locked:
		failures.append("LEGACY-ACH-001: An achievement was incorrectly unlocked when loading empty {} achievements")
	else:
		print("  PASS: No achievements incorrectly unlocked from empty {} payload")

	# Game should be usable after load
	if not GameState.is_game_active:
		failures.append("LEGACY-ACH-001: is_game_active=false after loading legacy save")
	else:
		print("  PASS: is_game_active=true — game usable after legacy load")

	# Consume any pending shell state
	SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite 1: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite 2: Control – save with achievements: [] (Array) still loads correctly
# ─────────────────────────────────────────────────────────────────────────────

func _run_array_achievements_control() -> void:
	print("\n-- Suite 2: Control – save with achievements:[] (Array) --")
	var failures: Array[String] = []

	# First unlock a few achievements in memory
	SteamManager._initialize_achievements()
	SteamManager.achievements_registry["FIRST_DAY"]["unlocked"] = true
	SteamManager.achievements_registry["WEEK_ONE"]["unlocked"] = true

	# Save as array (this is the current/expected format)
	var save_with_array: Dictionary = {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": _minimal_game_state(),
		"members": _minimal_members(),
		"achievements": ["FIRST_DAY", "WEEK_ONE"],  # Current array format
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": ModerationManager.get_save_data(),
		"shell_state": {}
	}

	if not _write_save_json(save_with_array):
		failures.append("LEGACY-ACH-002: Cannot write control save fixture")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL (write failed)")
		return

	# Reset achievements registry to all-locked state
	SteamManager._initialize_achievements()

	# Load
	if not _do_load():
		failures.append("LEGACY-ACH-002: load_game returned false for array-format achievements save")
		_all_failures.append_array(failures)
		print("  Suite 2: FAIL")
		return
	print("  PASS: load_game succeeded with achievements:[]")

	# Verify FIRST_DAY and WEEK_ONE are now unlocked
	if not SteamManager.achievements_registry.get("FIRST_DAY", {}).get("unlocked", false):
		failures.append("LEGACY-ACH-002: FIRST_DAY not unlocked after loading array-format achievements")
	else:
		print("  PASS: FIRST_DAY correctly restored as unlocked")

	if not SteamManager.achievements_registry.get("WEEK_ONE", {}).get("unlocked", false):
		failures.append("LEGACY-ACH-002: WEEK_ONE not unlocked after loading array-format achievements")
	else:
		print("  PASS: WEEK_ONE correctly restored as unlocked")

	# Verify other achievements are still locked
	var unexpected_unlocks: Array[String] = []
	for achievement_id in SteamManager.achievements_registry:
		if achievement_id in ["FIRST_DAY", "WEEK_ONE"]:
			continue
		if SteamManager.achievements_registry[achievement_id]["unlocked"]:
			unexpected_unlocks.append(achievement_id)
	if not unexpected_unlocks.is_empty():
		failures.append("LEGACY-ACH-002: Unexpected achievements unlocked: %s" % str(unexpected_unlocks))
	else:
		print("  PASS: No unexpected achievements unlocked")

	# Game should be usable after load
	if not GameState.is_game_active:
		failures.append("LEGACY-ACH-002: is_game_active=false after loading control save")
	else:
		print("  PASS: is_game_active=true — game usable after control save load")

	# Consume any pending shell state
	SaveManager._pending_shell_state.clear()

	_all_failures.append_array(failures)
	print("  Suite 2: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Cleanup
# ─────────────────────────────────────────────────────────────────────────────

func _cleanup_test_slot() -> void:
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	if FileAccess.file_exists(save_path):
		var dir: DirAccess = DirAccess.open("user://saves/")
		if dir:
			dir.remove(save_path)
			print("  Cleaned up test save slot %d" % TEST_SLOT)
