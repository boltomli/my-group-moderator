extends Node

## BanDurationVerifier – headless verifier for m3-ban-duration feature.
##
## Validates:
##   M3-BDR-001: Ban action UI presents duration options: 1 day, 3 days, 7 days, permanent.
##               (Verified via BanDurationPanel scene node existence and labels)
##   M3-BDR-002: Selected ban duration correctly sets expire_day (current_day + duration)
##               for timed bans.
##   M3-BDR-003: Permanent ban uses a distinct mechanism (not temp ban with infinite duration)
##               and does not auto-expire.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== BanDurationVerifier ===")
	var failures: Array[String] = []

	# ── Test 1: BDR-001 – Duration options exist in UI ────────────────────
	print("\n-- Test 1: BDR-001 – Ban duration UI options exist (1天/3天/7天/永久) --")
	_test_bdr_001_ui_options(failures)

	# ── Test 2: BDR-002 – Timed ban sets correct expire_day ──────────────
	print("\n-- Test 2: BDR-002 – Timed ban sets expire_day = current_day + duration --")
	_test_bdr_002_timed_ban_expire_day(failures)

	# ── Test 3: BDR-003 – Permanent ban distinct mechanism; no auto-expire --
	print("\n-- Test 3: BDR-003 – Permanent ban is distinct and does not auto-expire --")
	_test_bdr_003_permanent_ban(failures)

	# ── Test 4: Save/Load round-trip (permanent and timed bans) ──────────
	print("\n-- Test 4: Ban duration save/load round-trip --")
	_test_ban_duration_save_load(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: BDR-001 – Ban duration UI presents 4 options
# ─────────────────────────────────────────────────────────────────────────────

func _test_bdr_001_ui_options(failures: Array[String]) -> void:
	# Load the main Game scene headlessly and inspect the BanDurationPanel node tree.
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("BDR-001: Could not load Game.tscn")
		return

	var game_instance: Node = game_scene.instantiate()
	add_child(game_instance)

	# Check BanDurationPanel exists
	var ban_panel: Node = game_instance.get_node_or_null("BanDurationPanel")
	if ban_panel == null:
		failures.append("BDR-001: BanDurationPanel node not found in Game.tscn")
		game_instance.queue_free()
		return

	# Check the panel is initially hidden (not intrusive by default)
	if ban_panel.visible:
		failures.append("BDR-001: BanDurationPanel should be initially hidden")

	# Check that all 4 duration buttons exist with correct labels
	var buttons_container: Node = ban_panel.get_node_or_null("BanDurationButtons")
	if buttons_container == null:
		failures.append("BDR-001: BanDurationButtons container not found in BanDurationPanel")
		game_instance.queue_free()
		return

	var btn_1day: Node = buttons_container.get_node_or_null("BtnBan1Day")
	var btn_3days: Node = buttons_container.get_node_or_null("BtnBan3Days")
	var btn_7days: Node = buttons_container.get_node_or_null("BtnBan7Days")
	var btn_permanent: Node = buttons_container.get_node_or_null("BtnBanPermanent")

	if btn_1day == null:
		failures.append("BDR-001: BtnBan1Day not found")
	elif btn_1day.text.find("1") == -1 and btn_1day.text.find("天") == -1:
		failures.append("BDR-001: BtnBan1Day text does not indicate '1天': " + btn_1day.text)

	if btn_3days == null:
		failures.append("BDR-001: BtnBan3Days not found")
	elif btn_3days.text.find("3") == -1 and btn_3days.text.find("天") == -1:
		failures.append("BDR-001: BtnBan3Days text does not indicate '3天': " + btn_3days.text)

	if btn_7days == null:
		failures.append("BDR-001: BtnBan7Days not found")
	elif btn_7days.text.find("7") == -1 and btn_7days.text.find("天") == -1:
		failures.append("BDR-001: BtnBan7Days text does not indicate '7天': " + btn_7days.text)

	if btn_permanent == null:
		failures.append("BDR-001: BtnBanPermanent not found")
	elif btn_permanent.text.find("永久") == -1 and btn_permanent.text.find("Permanent") == -1:
		failures.append("BDR-001: BtnBanPermanent text does not indicate permanent: " + btn_permanent.text)

	# Check cancel button exists
	var btn_cancel: Node = ban_panel.get_node_or_null("BtnBanCancel")
	if btn_cancel == null:
		failures.append("BDR-001: BtnBanCancel not found in BanDurationPanel")

	game_instance.queue_free()

	if failures.is_empty():
		print("  BDR-001: PASS – BanDurationPanel has all 4 duration buttons (1天/3天/7天/永久) + cancel")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: BDR-002 – Timed ban expire_day = current_day + duration
# ─────────────────────────────────────────────────────────────────────────────

func _test_bdr_002_timed_ban_expire_day(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 3:
		failures.append("BDR-002: Need at least 3 members for test")
		return

	var current_day: int = GameState.current_day

	# Test 1-day ban
	var m1_id: int = members[0].get("id", -1)
	var ok1: bool = ModerationManager.apply_temp_ban(m1_id, 1)
	if not ok1:
		failures.append("BDR-002: apply_temp_ban(1 day) returned false")
		return
	var ban1: Dictionary = _find_ban(m1_id)
	if ban1.is_empty():
		failures.append("BDR-002: 1-day ban not found in active_bans")
		return
	if ban1.get("expire_day", -1) != current_day + 1:
		failures.append("BDR-002: 1-day ban expire_day wrong: expected " + str(current_day + 1) + " got " + str(ban1.get("expire_day")))

	# Test 3-day ban
	var m2_id: int = members[1].get("id", -1)
	var ok3: bool = ModerationManager.apply_temp_ban(m2_id, 3)
	if not ok3:
		failures.append("BDR-002: apply_temp_ban(3 days) returned false")
		return
	var ban3: Dictionary = _find_ban(m2_id)
	if ban3.is_empty():
		failures.append("BDR-002: 3-day ban not found in active_bans")
		return
	if ban3.get("expire_day", -1) != current_day + 3:
		failures.append("BDR-002: 3-day ban expire_day wrong: expected " + str(current_day + 3) + " got " + str(ban3.get("expire_day")))

	# Test 7-day ban
	var m3_id: int = members[2].get("id", -1)
	var ok7: bool = ModerationManager.apply_temp_ban(m3_id, 7)
	if not ok7:
		failures.append("BDR-002: apply_temp_ban(7 days) returned false")
		return
	var ban7: Dictionary = _find_ban(m3_id)
	if ban7.is_empty():
		failures.append("BDR-002: 7-day ban not found in active_bans")
		return
	if ban7.get("expire_day", -1) != current_day + 7:
		failures.append("BDR-002: 7-day ban expire_day wrong: expected " + str(current_day + 7) + " got " + str(ban7.get("expire_day")))

	# Verify is_banned returns true and get_ban_remaining_days is correct
	if not ModerationManager.is_banned(m1_id):
		failures.append("BDR-002: is_banned() returned false for 1-day banned member")
	if not ModerationManager.is_banned(m2_id):
		failures.append("BDR-002: is_banned() returned false for 3-day banned member")
	if not ModerationManager.is_banned(m3_id):
		failures.append("BDR-002: is_banned() returned false for 7-day banned member")

	var rem1: int = ModerationManager.get_ban_remaining_days(m1_id)
	if rem1 != 1:
		failures.append("BDR-002: get_ban_remaining_days wrong for 1-day ban: expected 1 got " + str(rem1))
	var rem3: int = ModerationManager.get_ban_remaining_days(m2_id)
	if rem3 != 3:
		failures.append("BDR-002: get_ban_remaining_days wrong for 3-day ban: expected 3 got " + str(rem3))
	var rem7: int = ModerationManager.get_ban_remaining_days(m3_id)
	if rem7 != 7:
		failures.append("BDR-002: get_ban_remaining_days wrong for 7-day ban: expected 7 got " + str(rem7))

	if failures.is_empty():
		print("  BDR-002: PASS – 1/3/7 day bans set correct expire_day and remaining days")


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: BDR-003 – Permanent ban: distinct mechanism, no auto-expire
# ─────────────────────────────────────────────────────────────────────────────

func _test_bdr_003_permanent_ban(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 1:
		failures.append("BDR-003: Need at least 1 member")
		return

	var m_id: int = members[0].get("id", -1)

	# Apply permanent ban
	var ok: bool = ModerationManager.apply_permanent_ban(m_id)
	if not ok:
		failures.append("BDR-003: apply_permanent_ban() returned false")
		return

	# Verify member is banned
	if not ModerationManager.is_banned(m_id):
		failures.append("BDR-003: is_banned() returned false for permanently banned member")
		return

	# Verify the ban entry has permanent=true
	var ban_entry: Dictionary = _find_ban(m_id)
	if ban_entry.is_empty():
		failures.append("BDR-003: Permanent ban not found in active_bans")
		return

	if not ban_entry.get("permanent", false):
		failures.append("BDR-003: Permanent ban entry missing 'permanent=true' flag")
		return

	# Verify permanent ban does not use a normal expire_day (must be -1 or sentinel)
	var expire_day: int = ban_entry.get("expire_day", 9999)
	if expire_day >= 0:
		failures.append("BDR-003: Permanent ban has a positive expire_day=" + str(expire_day) + "; expected -1 (no expiry)")
		return

	# Verify permanent ban does NOT auto-expire after advancing many days
	var initial_day: int = GameState.current_day
	# Simulate advancing 100 days
	for day_offset in range(1, 101):
		GameState.current_day = initial_day + day_offset
		ModerationManager.check_ban_expirations()

	# After 100 days, the permanent ban should still be active
	if not ModerationManager.is_banned(m_id):
		failures.append("BDR-003: Permanent ban was auto-expired after 100 day advances (should never expire)")
		return

	# Verify the banned member is NOT in the active roster (was removed)
	var active_member: Dictionary = MemberGenerator.get_member(m_id)
	if not active_member.is_empty():
		failures.append("BDR-003: Permanently banned member still in active roster")
		return

	# Test that apply_permanent_ban signal member_permanently_banned fires
	var signal_log: Array[Dictionary] = []
	ModerationManager.member_permanently_banned.connect(func(m: Dictionary):
		signal_log.append(m.duplicate())
	)

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	var members2: Array[Dictionary] = MemberGenerator.get_members_data()
	var m2_id: int = members2[0].get("id", -1)
	ModerationManager.apply_permanent_ban(m2_id)

	if signal_log.is_empty():
		failures.append("BDR-003: member_permanently_banned signal not emitted")
		return

	# Verify permanent ban is separate from temp ban path (apply_temp_ban with large N should NOT be used)
	# Check that apply_temp_ban still has normal expire behavior (not flagged as permanent)
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	var members3: Array[Dictionary] = MemberGenerator.get_members_data()
	var m3_id: int = members3[0].get("id", -1)
	ModerationManager.apply_temp_ban(m3_id, 7)
	var temp_ban_entry: Dictionary = _find_ban(m3_id)
	if temp_ban_entry.get("permanent", false):
		failures.append("BDR-003: apply_temp_ban() incorrectly marks ban as permanent")
		return

	if failures.is_empty():
		print("  BDR-003: PASS – permanent ban uses permanent=true flag, no auto-expire, distinct from temp ban")


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: Save/Load round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _test_ban_duration_save_load(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 2:
		failures.append("BDR-SAVE: Need at least 2 members")
		return

	var temp_id: int = members[0].get("id", -1)
	var perm_id: int = members[1].get("id", -1)

	# Apply a 7-day temp ban and a permanent ban
	ModerationManager.apply_temp_ban(temp_id, 7)
	ModerationManager.apply_permanent_ban(perm_id)

	# Save
	var save_data: Dictionary = ModerationManager.get_save_data()

	# Verify save data structure
	var bans: Array = save_data.get("active_bans", [])
	if bans.size() != 2:
		failures.append("BDR-SAVE: Expected 2 active bans in save, got " + str(bans.size()))
		return

	# Verify permanent ban has permanent=true in save
	var found_perm: bool = false
	var found_temp: bool = false
	for b in bans:
		if b.get("member_id", -1) == perm_id:
			if not b.get("permanent", false):
				failures.append("BDR-SAVE: Permanent ban missing permanent=true in save data")
			found_perm = true
		elif b.get("member_id", -1) == temp_id:
			if b.get("permanent", false):
				failures.append("BDR-SAVE: Temp ban incorrectly has permanent=true in save data")
			found_temp = true
	if not found_perm:
		failures.append("BDR-SAVE: Permanent ban entry not found in save data")
	if not found_temp:
		failures.append("BDR-SAVE: Temp ban entry not found in save data")

	# Load into fresh state
	ModerationManager.reset()
	ModerationManager.load_save_data(save_data)

	# Verify permanent ban is still permanent after load
	if not ModerationManager.is_banned(perm_id):
		failures.append("BDR-SAVE: Permanently banned member not banned after load")
		return

	var perm_ban_after_load: Dictionary = _find_ban(perm_id)
	if not perm_ban_after_load.get("permanent", false):
		failures.append("BDR-SAVE: Permanent ban lost permanent=true flag after load")

	# Verify permanent ban still doesn't auto-expire after load
	var orig_day: int = GameState.current_day
	GameState.current_day = orig_day + 1000
	ModerationManager.check_ban_expirations()
	if not ModerationManager.is_banned(perm_id):
		failures.append("BDR-SAVE: Permanent ban expired after load when advancing 1000 days")
	# Restore the original day before checking temp ban
	GameState.current_day = orig_day

	# Verify temp ban is also preserved after load (reload fresh to avoid the 1000-day issue)
	ModerationManager.reset()
	ModerationManager.load_save_data(save_data)
	if not ModerationManager.is_banned(temp_id):
		failures.append("BDR-SAVE: Temp ban not preserved after load")

	# Legacy save (no permanent field) loads gracefully (permanent defaults to false)
	var legacy_ban_data: Dictionary = {
		"active_bans": [
			{
				"member_id": 9999,
				"member_data": {"id": 9999, "username": "旧成员"},
				"expire_day": GameState.current_day + 3
				# No "permanent" field – legacy format
			}
		],
		"kick_log": [],
		"registration_open": false,
		"registration_expire_day": 0,
		"join_requests": [],
		"request_id_counter": 0,
		"admitted_request_ids": [],
		"group_rules": [],
		"rule_id_counter": 0,
		"observer_members": [],
		"surge_pending_count": 0,
		"global_mute_active": false,
		"global_mute_expire_day": 0,
		"admin_members": []
	}
	ModerationManager.reset()
	ModerationManager.load_save_data(legacy_ban_data)

	# Legacy ban without permanent field should be treated as temp ban (not permanent)
	var legacy_ban: Dictionary = _find_ban(9999)
	if not legacy_ban.is_empty() and legacy_ban.get("permanent", false):
		failures.append("BDR-SAVE: Legacy ban without 'permanent' key loaded as permanent")

	if failures.is_empty():
		print("  BDR-SAVE: PASS – temp and permanent bans survive save/load; legacy bans load safely")


# ─────────────────────────────────────────────────────────────────────────────
# Helper
# ─────────────────────────────────────────────────────────────────────────────

func _find_ban(member_id: int) -> Dictionary:
	for ban in ModerationManager.active_bans:
		if ban.get("member_id", -1) == member_id:
			return ban
	return {}


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== BanDurationVerifier Results ===")
	if failures.is_empty():
		print("ALL TESTS PASSED")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(1)
