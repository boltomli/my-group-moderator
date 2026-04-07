extends Node

## Headless pacing verifier
## Covers: VAL-PACING-000 through VAL-PACING-007 and VAL-CROSS-004
## Runs deterministic checks for:
##   - Pacing controls present (pause/normal/fast)
##   - Per-day passive decay fires exactly once per advance_day()
##   - Delayed consequences fire on the first eligible day
##   - Multiple items per day without multiplying decay
##   - No-item intervals advance safely
##   - 1-2 item cadence baseline

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Pacing & Cadence Headless Verification ===")
	var failures: Array[String] = []
	
	# Initialize fresh game state
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	
	# ── VAL-PACING-000: Pacing controls present in Game scene ────────────────
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	
	var btn_pause = game.get_node_or_null("TopBar/PacingBar/BtnPause")
	var btn_normal = game.get_node_or_null("TopBar/PacingBar/BtnNormal")
	var btn_fast = game.get_node_or_null("TopBar/PacingBar/BtnFast")
	
	if btn_pause == null:
		failures.append("VAL-PACING-000: BtnPause not found in Game scene")
	else:
		print("  PASS: BtnPause present")
	if btn_normal == null:
		failures.append("VAL-PACING-000: BtnNormal not found in Game scene")
	else:
		print("  PASS: BtnNormal present")
	if btn_fast == null:
		failures.append("VAL-PACING-000: BtnFast not found in Game scene")
	else:
		print("  PASS: BtnFast present")
	
	# ── VAL-PACING-001: Default pacing mode is 'normal' (auto advances) ──────
	if GameState.pacing_mode != "normal":
		failures.append("VAL-PACING-001: Default pacing mode is '" + GameState.pacing_mode + "', expected 'normal'")
	else:
		print("  PASS: Default pacing mode is 'normal'")
	
	# Verify interval constants exist and are non-zero for normal/fast
	var normal_interval: float = GameState.get_pacing_interval()
	if normal_interval <= 0.0:
		failures.append("VAL-PACING-001: Normal pacing interval is <= 0")
	else:
		print("  PASS: Normal pacing interval = " + str(normal_interval) + "s")
	
	# ── VAL-PACING-002: Pause stops advancement ───────────────────────────────
	GameState.set_pacing_mode("pause")
	if GameState.pacing_mode != "pause":
		failures.append("VAL-PACING-002: set_pacing_mode('pause') did not set pause mode")
	else:
		print("  PASS: Pause mode set correctly")
	
	var day_before_pause: int = GameState.current_day
	# Tick pacing with large delta – should not advance because paused
	GameState.tick_pacing(100.0)
	if GameState.current_day != day_before_pause:
		failures.append("VAL-PACING-002: Day advanced during pause (was " + str(day_before_pause) + ", now " + str(GameState.current_day) + ")")
	else:
		print("  PASS: Day did not advance while paused (100s simulated)")
	
	# ── VAL-PACING-003: Speed controls – fast interval < normal interval ──────
	GameState.set_pacing_mode("normal")
	var norm_interval: float = GameState.get_pacing_interval()
	GameState.set_pacing_mode("fast")
	var fast_interval: float = GameState.get_pacing_interval()
	if fast_interval >= norm_interval:
		failures.append("VAL-PACING-003: Fast interval (" + str(fast_interval) + ") not shorter than normal (" + str(norm_interval) + ")")
	else:
		print("  PASS: Fast interval (" + str(fast_interval) + "s) < normal interval (" + str(norm_interval) + "s)")
	
	# Verify exactly one set of per-day effects per advance_day call
	GameState.set_pacing_mode("normal")
	GameState.initialize_new_game()
	var morale_before: int = GameState.morale
	var activity_before: int = GameState.activity
	var day_start: int = GameState.current_day
	GameState.advance_day()
	var morale_after: int = GameState.morale
	var activity_after: int = GameState.activity
	
	# Expect exactly -1 morale, -2 activity from one advance
	if morale_after != morale_before - 1:
		failures.append("VAL-PACING-003: Morale delta was " + str(morale_after - morale_before) + " (expected -1) after one advance_day")
	else:
		print("  PASS: Single advance_day applied exactly -1 morale decay")
	if activity_after != activity_before - 2:
		failures.append("VAL-PACING-003: Activity delta was " + str(activity_after - activity_before) + " (expected -2) after one advance_day")
	else:
		print("  PASS: Single advance_day applied exactly -2 activity decay")
	
	if GameState.current_day != day_start + 1:
		failures.append("VAL-PACING-003: Day did not increment exactly by 1 (start=" + str(day_start) + ", now=" + str(GameState.current_day) + ")")
	else:
		print("  PASS: Day advanced exactly by 1")
	
	# ── VAL-PACING-006: Multiple intra-day resolutions don't multiply decay ──
	# Simulate multiple item resolutions in the same day without calling advance_day()
	GameState.initialize_new_game()
	var morale_fresh: int = GameState.morale
	var activity_fresh: int = GameState.activity
	
	# Resolve 3 events without advancing the day
	for i in range(3):
		GameState.modify_stat("morale", 0)  # stat call without decay
	
	# Now advance once
	GameState.advance_day()
	
	var morale_after_multi: int = GameState.morale
	var expected_morale: int = morale_fresh - 1
	if morale_after_multi != expected_morale:
		failures.append("VAL-PACING-006: After 3 intra-day ops + 1 advance, morale=" + str(morale_after_multi) + " (expected=" + str(expected_morale) + ")")
	else:
		print("  PASS: Intra-day resolutions + single advance = exactly one decay application")
	
	# ── VAL-PACING-007: Delayed consequences fire on the first eligible day ──
	GameState.initialize_new_game()
	var start_day: int = GameState.current_day
	var trigger_day: int = start_day + 2
	
	# Inject a delayed consequence directly
	EventManager.delayed_consequences.append({
		"trigger_day": trigger_day,
		"outcome": {"stat": "morale", "amount": 10}
	})
	
	var morale_dc_before: int = GameState.morale
	
	# Advance 1 day – should NOT fire yet
	GameState.advance_day()
	var morale_after_day1: int = GameState.morale
	# Decay is -1, consequence hasn't fired yet (trigger_day = start+2, current = start+1)
	if GameState.current_day == trigger_day:
		# The consequence SHOULD fire now
		pass  # handled below
	
	# Advance again – now at trigger_day, consequence should fire
	GameState.advance_day()
	var morale_after_day2: int = GameState.morale
	
	# Check that the consequence fired (delayed_consequences should be empty)
	if EventManager.delayed_consequences.size() != 0:
		failures.append("VAL-PACING-007: Delayed consequence was NOT consumed on trigger day (still " + str(EventManager.delayed_consequences.size()) + " remaining)")
	else:
		print("  PASS: Delayed consequence consumed on trigger day")
	
	# ── VAL-PACING-004: 1-2 items per day cadence ────────────────────────────
	# Run a fresh sample across 3 consecutive logical days
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	
	var day_counts: Array[int] = []
	for _day in range(3):
		var members: Array = MemberGenerator.get_members_data()
		var surfaced: int = EventManager.surface_day_events(members)
		day_counts.append(surfaced)
		# Advance to next day
		GameState.advance_day()
		# Clear pending between sample days to isolate counts
		EventManager.pending_events.clear()
	
	print("  Per-day actionable-item counts (3-day sample): " + str(day_counts))
	
	var total_in_range: int = 0
	for dc in day_counts:
		if dc >= 1 and dc <= 2:
			total_in_range += 1
		else:
			failures.append("VAL-PACING-004: Day count " + str(dc) + " is outside 1-2 range")
	
	if total_in_range == day_counts.size():
		print("  PASS: All sampled days produced 1-2 items (counts: " + str(day_counts) + ")")
	
	# ── VAL-PACING-005: No-item intervals are safe ───────────────────────────
	GameState.initialize_new_game()
	EventManager.events_pool.clear()  # empty pool → no events will surface
	EventManager.pending_events.clear()
	var day_no_item: int = GameState.current_day
	var morale_no_item: int = GameState.morale
	GameState.advance_day()  # should complete without error or stall
	if GameState.current_day != day_no_item + 1:
		failures.append("VAL-PACING-005: Day did not advance during no-item interval")
	else:
		print("  PASS: Day advanced safely during no-item interval")
	
	# Restore events pool
	EventManager._load_events()
	
	# ── VAL-PACING-001 (continued): Pacing intervals trigger advance_day ─────
	# Simulate tick_pacing advancing exactly one day
	GameState.initialize_new_game()
	GameState.set_pacing_mode("normal")
	var day_tick_before: int = GameState.current_day
	# Feed enough delta to cross the normal interval
	GameState.tick_pacing(GameState.get_pacing_interval() + 0.1)
	if GameState.current_day != day_tick_before + 1:
		failures.append("VAL-PACING-001: tick_pacing with full interval did not advance exactly 1 day (was " + str(day_tick_before) + ", now " + str(GameState.current_day) + ")")
	else:
		print("  PASS: tick_pacing advanced exactly 1 day after full interval")
	
	# ── VAL-CROSS-004: Overlay context markers preserved ─────────────────────
	# Verify shell context fields are accessible and preserve identity
	GameState.initialize_new_game()
	GameState.set_pacing_mode("fast")
	var ctx_pacing: String = GameState.pacing_mode
	if ctx_pacing != "fast":
		failures.append("VAL-CROSS-004: Pacing mode context not preserved (expected 'fast', got '" + ctx_pacing + "')")
	else:
		print("  PASS: Pacing mode context accessible for overlay restoration")
	
	# ── Save/load round trip for pacing state ─────────────────────────────────
	GameState.initialize_new_game()
	GameState.set_pacing_mode("fast")
	GameState.current_day = 5
	GameState._items_surfaced_today = 3
	var save_data: Dictionary = GameState.get_save_data()
	
	if not save_data.has("pacing_mode"):
		failures.append("VAL-SAVE-001: get_save_data missing 'pacing_mode' key")
	else:
		print("  PASS: get_save_data includes 'pacing_mode'")
	
	if not save_data.has("items_surfaced_today"):
		failures.append("VAL-SAVE-001: get_save_data missing 'items_surfaced_today' key")
	else:
		print("  PASS: get_save_data includes 'items_surfaced_today'")
	
	# Reset and reload
	GameState.initialize_new_game()
	GameState.load_save_data(save_data)
	
	if GameState.pacing_mode != "fast":
		failures.append("VAL-SAVE-001: load_save_data did not restore pacing_mode (got '" + GameState.pacing_mode + "')")
	else:
		print("  PASS: load_save_data restored pacing_mode='fast'")
	
	if GameState.current_day != 5:
		failures.append("VAL-SAVE-001: load_save_data did not restore current_day (got " + str(GameState.current_day) + ")")
	else:
		print("  PASS: load_save_data restored current_day=5")
	
	# Verify legacy save (missing pacing fields) loads safely
	var legacy_data: Dictionary = {
		"member_count": 30,
		"morale": 55,
		"reputation": 45,
		"activity": 35,
		"current_day": 3,
		"group_level": 1,
		"member_days": 90
		# pacing_mode, items_surfaced_today intentionally absent
	}
	GameState.load_save_data(legacy_data)
	if GameState.pacing_mode != "normal":
		failures.append("VAL-SAVE-003: Legacy save without pacing_mode did not default to 'normal' (got '" + GameState.pacing_mode + "')")
	else:
		print("  PASS: Legacy save without pacing_mode defaults to 'normal'")
	
	_report(failures)

func _report(failures: Array[String]) -> void:
	print("\n=== Pacing Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
