extends Node

## Headless verifier for M1-CAD (Event Cadence) assertions.
##
## Covers:
##   M1-CAD-001: MIN_ITEMS_PER_DAY == 1 and MAX_ITEMS_PER_DAY == 2
##   M1-CAD-002: surface_day_events() across 10 consecutive days always returns count in [1, 2]
##   M1-CAD-003: A pre-M1 save loads without error (via SaveManager.load_game()) and
##               the next day uses the new 1-2 cadence through the production flow.

const TEST_SLOT: int = 97  # Dedicated slot to avoid disturbing real saves

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== CadenceVerifier: M1-CAD Headless Verification ===")
	var failures: Array[String] = []

	# ── M1-CAD-001: Constant values ──────────────────────────────────────────
	if EventManager.MIN_ITEMS_PER_DAY != 1:
		failures.append("M1-CAD-001: MIN_ITEMS_PER_DAY == " + str(EventManager.MIN_ITEMS_PER_DAY) + ", expected 1")
	else:
		print("  PASS: MIN_ITEMS_PER_DAY == 1")

	if EventManager.MAX_ITEMS_PER_DAY != 2:
		failures.append("M1-CAD-001: MAX_ITEMS_PER_DAY == " + str(EventManager.MAX_ITEMS_PER_DAY) + ", expected 2")
	else:
		print("  PASS: MAX_ITEMS_PER_DAY == 2")

	# ── M1-CAD-002: 10-day consecutive run returns [1, 2] each day ───────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()

	var day_counts: Array[int] = []
	for _day in range(10):
		var members: Array = MemberGenerator.get_members_data()
		var surfaced: int = EventManager.surface_day_events(members)
		day_counts.append(surfaced)
		# Advance the day and clear pending to isolate per-day counts
		GameState.advance_day()
		EventManager.pending_events.clear()

	print("  10-day surfaced counts: " + str(day_counts))

	var all_in_range: bool = true
	for i in range(day_counts.size()):
		var count: int = day_counts[i]
		if count < 1 or count > 2:
			failures.append("M1-CAD-002: Day " + str(i + 1) + " count = " + str(count) + ", expected [1, 2]")
			all_in_range = false

	if all_in_range:
		print("  PASS: All 10 days returned counts in [1, 2]")

	# ── M1-CAD-003: Pre-M1 save loads via SaveManager.load_game(); next day uses new cadence
	# Build a minimal legacy save that resembles a pre-M1 format
	# (missing shell_state, no event cadence fields)
	var legacy_save: Dictionary = {
		"version": "1.0.0",
		"timestamp": "2025-01-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 20,
			"morale": 60,
			"reputation": 50,
			"activity": 40,
			"current_day": 5,
			"group_level": 1,
			"member_days": 100
			# Intentionally no pacing_mode, dialogue_speed, items_surfaced_today
		},
		"members": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": {}
		# Intentionally no shell_state
	}

	# Write the legacy save to the dedicated test slot
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	# Ensure saves directory exists
	var dir: DirAccess = DirAccess.open("user://")
	if dir != null and not dir.dir_exists("saves"):
		dir.make_dir("saves")

	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		failures.append("M1-CAD-003: Could not create test save file at " + save_path)
	else:
		file.store_string(JSON.stringify(legacy_save, "\t"))
		file.close()
		print("  PASS: Legacy save written to slot " + str(TEST_SLOT))

		# Load the legacy save through the REAL SaveManager.load_game() path
		var loaded: bool = SaveManager.load_game(TEST_SLOT)
		if not loaded:
			failures.append("M1-CAD-003: SaveManager.load_game() returned false for pre-M1 save")
		else:
			print("  PASS: SaveManager.load_game() returned true for pre-M1 save")
			print("  Restored day: " + str(GameState.current_day))

			# Verify the game state was restored correctly (current_day = 5 from legacy save)
			if GameState.current_day != 5:
				failures.append("M1-CAD-003: Restored current_day = " + str(GameState.current_day) + ", expected 5")
			else:
				print("  PASS: current_day restored to 5 from legacy save")

			# Now simulate the NEXT day using the new cadence
			# Members were empty in the legacy save, so initialize for the next day
			MemberGenerator.initialize_group(10)
			EventManager.pending_events.clear()
			EventManager.recent_events.clear()

			var members_post_load: Array = MemberGenerator.get_members_data()
			var post_load_count: int = EventManager.surface_day_events(members_post_load)

			if post_load_count < 1 or post_load_count > 2:
				failures.append("M1-CAD-003: After loading legacy save via SaveManager, next day surfaced " +
					str(post_load_count) + " events, expected [1, 2]")
			else:
				print("  PASS: After loading legacy save via SaveManager.load_game(), next day surfaced " +
					str(post_load_count) + " events (in [1, 2])")

		# Cleanup test slot
		if SaveManager.has_save(TEST_SLOT):
			SaveManager.delete_save(TEST_SLOT)
			print("  Cleaned up test slot " + str(TEST_SLOT))

	_report(failures)

func _report(failures: Array[String]) -> void:
	print("\n=== CadenceVerifier Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
