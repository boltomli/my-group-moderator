extends Node

## GlobalMuteVerifier – headless verifier for M2 global mute mechanism.
##
## Validates all 4 MUT assertions:
##   M2-MUT-001: apply_global_mute(duration_days) sets mute state;
##               is_global_mute_active() returns true while active.
##   M2-MUT-002: During global mute, feed only shows system messages;
##               no member-attributed chat bubbles appear.
##   M2-MUT-003: During global mute, activity stat decays at an accelerated rate each day.
##   M2-MUT-004: Global mute auto-expires after specified duration;
##               is_global_mute_active() returns false after expiry.
##
## Also validates M2-PST-001 and M2-CMP-001 (save/load round-trip).

# Signal tracking counters (incremented by connected handlers)
var _mute_started_count: int = 0
var _mute_ended_count: int = 0

func _on_mute_started(_d: int) -> void:
	_mute_started_count += 1

func _on_mute_ended() -> void:
	_mute_ended_count += 1

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== GlobalMuteVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Connect signal trackers
	ModerationManager.global_mute_started.connect(_on_mute_started)
	ModerationManager.global_mute_ended.connect(_on_mute_ended)

	# Load Game.tscn so signals are wired (required for feed suppression test)
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── M2-MUT-001: apply_global_mute sets state, is_global_mute_active() ─
	print("\n-- M2-MUT-001: apply_global_mute / is_global_mute_active --")
	await _test_mut_001(failures)

	# ── M2-MUT-002: feed suppression during global mute ───────────────────
	print("\n-- M2-MUT-002: feed suppression during global mute --")
	await _test_mut_002(failures, game)

	# ── M2-MUT-003: accelerated activity decay during global mute ─────────
	print("\n-- M2-MUT-003: accelerated activity decay during global mute --")
	await _test_mut_003(failures, game)

	# ── M2-MUT-004: auto-expiry after specified duration ──────────────────
	print("\n-- M2-MUT-004: global mute auto-expires --")
	await _test_mut_004(failures)

	# ── M2-PST-001: save/load round-trip for global mute state ────────────
	print("\n-- M2-PST-001: save/load round-trip for global mute --")
	_test_pst_001(failures)

	# ── M2-CMP-001: legacy save loads with safe defaults ──────────────────
	print("\n-- M2-CMP-001: legacy save loads with mute=false default --")
	_test_cmp_001(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# M2-MUT-001: apply_global_mute / is_global_mute_active
# ─────────────────────────────────────────────────────────────────────────────

func _test_mut_001(failures: Array[String]) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	# Before mute: should be inactive
	if ModerationManager.is_global_mute_active():
		failures.append("M2-MUT-001: is_global_mute_active() returns true before any mute is applied")
	else:
		print("  PASS: is_global_mute_active() returns false before mute")

	# Apply mute for 2 days; track via counter
	var started_before: int = _mute_started_count
	ModerationManager.apply_global_mute(2)
	await get_tree().process_frame

	# Signal should have fired
	if _mute_started_count <= started_before:
		failures.append("M2-MUT-001: global_mute_started signal was not emitted after apply_global_mute()")
	else:
		print("  PASS: global_mute_started signal emitted")

	# is_global_mute_active() should return true
	if not ModerationManager.is_global_mute_active():
		failures.append("M2-MUT-001: is_global_mute_active() returns false immediately after apply_global_mute(2)")
	else:
		print("  PASS: is_global_mute_active() returns true after apply_global_mute(2)")

	# global_mute_expire_day should be set correctly
	var expected_expire: int = GameState.current_day + 2
	if ModerationManager.global_mute_expire_day != expected_expire:
		failures.append(
			"M2-MUT-001: global_mute_expire_day = " + str(ModerationManager.global_mute_expire_day)
			+ " (expected " + str(expected_expire) + ")"
		)
	else:
		print("  PASS: global_mute_expire_day = " + str(ModerationManager.global_mute_expire_day))


# ─────────────────────────────────────────────────────────────────────────────
# M2-MUT-002: feed suppression during global mute
# ─────────────────────────────────────────────────────────────────────────────

func _test_mut_002(failures: Array[String], game: Control) -> void:
	ModerationManager.reset()
	await get_tree().process_frame

	# Get the initial feed item count
	var feed_count_before: int = game.feed_items.size()

	# Apply global mute
	ModerationManager.apply_global_mute(1)
	await get_tree().process_frame

	# Confirm mute is active
	if not ModerationManager.is_global_mute_active():
		failures.append("M2-MUT-002: Mute not active during feed suppression test setup")
		return

	# Inject a synthetic event that would normally produce a member chat bubble
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("M2-MUT-002: No members for feed suppression test")
		return

	var member: Dictionary = members[0]
	var synthetic_event: Dictionary = {
		"id": "spam_flood",
		"instance_id": "test_mute_feed_001",
		"title": "刷屏轰炸",
		"text": "测试禁言期间的消息抑制",
		"category": "moderation",
		"member1_id": member.get("id", -1),
		"choices": [
			{"text": "忽略", "outcomes": []}
		]
	}

	# Call _push_feed_event directly (the production method)
	var returned_id: String = game._push_feed_event(synthetic_event)
	await get_tree().process_frame

	# No actionable entry should have been created (returned_id should be empty)
	if returned_id != "":
		failures.append(
			"M2-MUT-002: _push_feed_event returned non-empty id '" + returned_id
			+ "' during global mute (expected empty)"
		)
	else:
		print("  PASS: _push_feed_event returned empty id during global mute")

	# The feed should not contain a bubble entry for the suppressed event
	var has_bubble_entry: bool = false
	var mute_system_count: int = 0
	for entry in game.feed_items:
		var eid: String = entry.get("event_instance_id", "")
		var presentation: String = entry.get("presentation", "system")
		# Check if a bubble entry for our test event was created
		if eid == "test_mute_feed_001" and presentation == "bubble":
			has_bubble_entry = true
		# Count system entries mentioning "禁言"
		if presentation == "system" and "禁言" in entry.get("text", ""):
			mute_system_count += 1

	if has_bubble_entry:
		failures.append("M2-MUT-002: A member-attributed bubble entry was created during global mute")
	else:
		print("  PASS: No member-attributed bubble in feed during global mute")

	if mute_system_count == 0:
		failures.append("M2-MUT-002: No system mute message found in feed after suppressed event")
	else:
		print("  PASS: System mute message present in feed (" + str(mute_system_count) + " system mute entries)")

	# Verify that the event was NOT made actionable
	var has_actionable: bool = false
	for entry in game.feed_items:
		if entry.get("event_instance_id", "") == "test_mute_feed_001":
			if entry.get("actionable", false):
				has_actionable = true
	if has_actionable:
		failures.append("M2-MUT-002: Suppressed event still appears as actionable in feed during mute")
	else:
		print("  PASS: No actionable entry for suppressed event during mute")


# ─────────────────────────────────────────────────────────────────────────────
# M2-MUT-003: accelerated activity decay during global mute
# ─────────────────────────────────────────────────────────────────────────────

func _test_mut_003(failures: Array[String], game: Control) -> void:
	# Reset and configure a known activity level
	ModerationManager.reset()
	GameState.initialize_new_game()
	await get_tree().process_frame

	# Set activity to a known value so we can precisely measure decay
	GameState.activity = 80
	GameState.stats_changed.emit()

	# Apply global mute for 3 days
	ModerationManager.apply_global_mute(3)
	await get_tree().process_frame

	if not ModerationManager.is_global_mute_active():
		failures.append("M2-MUT-003: Mute not active during decay test setup")
		return

	var activity_before: int = GameState.activity
	print("  Activity before day advance: " + str(activity_before))

	# Simulate a day advance via GameState (this triggers day_advanced signal
	# which Game.gd's _on_day_advanced() handles including extra mute decay).
	GameState.advance_day()
	await get_tree().process_frame
	await get_tree().process_frame

	var activity_after: int = GameState.activity
	print("  Activity after day advance (with mute): " + str(activity_after))

	# Normal decay: -2/day (from GameState.advance_day)
	# Extra mute decay: -5/day (from Game.gd._on_day_advanced via GLOBAL_MUTE_ACTIVITY_DECAY)
	# Total expected decay: -7
	var expected_activity: int = activity_before - 2 - ModerationManager.GLOBAL_MUTE_ACTIVITY_DECAY
	if activity_after != expected_activity:
		failures.append(
			"M2-MUT-003: Activity after muted day = " + str(activity_after)
			+ " (expected " + str(expected_activity) + " = " + str(activity_before)
			+ " - 2 normal - " + str(ModerationManager.GLOBAL_MUTE_ACTIVITY_DECAY) + " mute)"
		)
	else:
		print("  PASS: Activity decayed by " + str(activity_before - activity_after)
			+ " during muted day (normal -2 + mute -" + str(ModerationManager.GLOBAL_MUTE_ACTIVITY_DECAY) + ")")


# ─────────────────────────────────────────────────────────────────────────────
# M2-MUT-004: global mute auto-expires after duration
# ─────────────────────────────────────────────────────────────────────────────

func _test_mut_004(failures: Array[String]) -> void:
	ModerationManager.reset()
	GameState.initialize_new_game()
	await get_tree().process_frame

	# Apply mute for 1 day (expires at current_day + 1)
	ModerationManager.apply_global_mute(1)
	await get_tree().process_frame

	if not ModerationManager.is_global_mute_active():
		failures.append("M2-MUT-004: Mute not active immediately after apply_global_mute(1)")
		return
	print("  Mute active after apply_global_mute(1)")

	# Track global_mute_ended signal via counter
	var ended_before: int = _mute_ended_count

	# Advance day past the expire day
	# current_day is 1, expire_day is 2. Advancing to day 2 should trigger expiry.
	GameState.current_day += 1  # now day 2; expire_day=2; check: expire_day<=current_day → true
	ModerationManager.check_global_mute_expiry()
	await get_tree().process_frame

	if ModerationManager.is_global_mute_active():
		failures.append(
			"M2-MUT-004: is_global_mute_active() still returns true after expiry day reached "
			+ "(current_day=" + str(GameState.current_day)
			+ ", expire_day=" + str(ModerationManager.global_mute_expire_day) + ")"
		)
	else:
		print("  PASS: is_global_mute_active() returns false after expiry")

	if _mute_ended_count <= ended_before:
		failures.append("M2-MUT-004: global_mute_ended signal was not emitted after expiry")
	else:
		print("  PASS: global_mute_ended signal emitted after expiry")

	# Verify expire_day was reset
	if ModerationManager.global_mute_expire_day != 0:
		failures.append(
			"M2-MUT-004: global_mute_expire_day = " + str(ModerationManager.global_mute_expire_day)
			+ " (expected 0 after expiry reset)"
		)
	else:
		print("  PASS: global_mute_expire_day reset to 0 after expiry")


# ─────────────────────────────────────────────────────────────────────────────
# M2-PST-001: global mute state survives save/load round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _test_pst_001(failures: Array[String]) -> void:
	ModerationManager.reset()
	GameState.initialize_new_game()

	# Apply an active mute
	ModerationManager.apply_global_mute(3)
	var expire_before: int = ModerationManager.global_mute_expire_day
	var active_before: bool = ModerationManager.is_global_mute_active()
	print("  Before save: active=" + str(active_before) + ", expire_day=" + str(expire_before))

	# Save
	var save_data: Dictionary = ModerationManager.get_save_data()

	# Verify the save data contains global mute fields
	if not save_data.has("global_mute_active"):
		failures.append("M2-PST-001: get_save_data() missing 'global_mute_active' key")
	if not save_data.has("global_mute_expire_day"):
		failures.append("M2-PST-001: get_save_data() missing 'global_mute_expire_day' key")

	if save_data.get("global_mute_active", false) != true:
		failures.append("M2-PST-001: Saved global_mute_active is not true")
	else:
		print("  PASS: global_mute_active=true saved correctly")

	if save_data.get("global_mute_expire_day", -1) != expire_before:
		failures.append(
			"M2-PST-001: Saved global_mute_expire_day = " + str(save_data.get("global_mute_expire_day"))
			+ " (expected " + str(expire_before) + ")"
		)
	else:
		print("  PASS: global_mute_expire_day=" + str(expire_before) + " saved correctly")

	# Reset and load back
	ModerationManager.reset()
	ModerationManager.load_save_data(save_data)

	var active_after: bool = ModerationManager.is_global_mute_active()
	var expire_after: int = ModerationManager.global_mute_expire_day
	print("  After load: active=" + str(active_after) + ", expire_day=" + str(expire_after))

	if active_after != active_before:
		failures.append(
			"M2-PST-001: After load, is_global_mute_active()=" + str(active_after)
			+ " (expected " + str(active_before) + ")"
		)
	else:
		print("  PASS: is_global_mute_active() restored correctly after load")

	if expire_after != expire_before:
		failures.append(
			"M2-PST-001: After load, global_mute_expire_day=" + str(expire_after)
			+ " (expected " + str(expire_before) + ")"
		)
	else:
		print("  PASS: global_mute_expire_day restored correctly after load")


# ─────────────────────────────────────────────────────────────────────────────
# M2-CMP-001: legacy save (no global_mute fields) loads with safe defaults
# ─────────────────────────────────────────────────────────────────────────────

func _test_cmp_001(failures: Array[String]) -> void:
	ModerationManager.reset()

	# Simulate a legacy save without global_mute fields
	var legacy_save: Dictionary = {
		"active_bans": [],
		"kick_log": [],
		"registration_open": false,
		"registration_expire_day": 0,
		"join_requests": [],
		"request_id_counter": 0,
		"admitted_request_ids": [],
		"group_rules": [],
		"rule_id_counter": 0,
		"observer_members": [],
		"surge_pending_count": 0
		# Intentionally no global_mute_active or global_mute_expire_day
	}

	ModerationManager.load_save_data(legacy_save)

	if ModerationManager.is_global_mute_active():
		failures.append("M2-CMP-001: Loading legacy save (no mute fields) resulted in global_mute_active=true (expected false)")
	else:
		print("  PASS: Legacy save loads with global_mute_active=false")

	if ModerationManager.global_mute_expire_day != 0:
		failures.append(
			"M2-CMP-001: global_mute_expire_day = " + str(ModerationManager.global_mute_expire_day)
			+ " after legacy save load (expected 0)"
		)
	else:
		print("  PASS: global_mute_expire_day=0 after legacy save load")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== GlobalMuteVerifier Results ===")
	if failures.is_empty():
		print("All checks passed!")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(failures.size())


