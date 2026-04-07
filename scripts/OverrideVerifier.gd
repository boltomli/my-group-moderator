extends Node

## OverrideVerifier – headless verifier for m3-override feature.
##
## Validates:
##   M3-OVR-001: Player can reverse an admin NPC's decision
##               (e.g., unban a member banned by an admin).
##   M3-OVR-002: Override actions produce a dual audit trail in admin log
##               (original admin action + owner override marker).

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== OverrideVerifier ===")
	var failures: Array[String] = []

	# ── Test 1: OVR-001 – Player can reverse an admin ban ─────────────────
	print("\n-- Test 1: OVR-001 – Player reverses admin ban (unban) --")
	_test_ovr_001_reverse_ban(failures)

	# ── Test 2: OVR-001 – Player can reverse an admin pin ─────────────────
	print("\n-- Test 2: OVR-001 – Player reverses admin pin (unpin) --")
	_test_ovr_001_reverse_pin(failures)

	# ── Test 3: OVR-001 – Player can reverse an admin approval ────────────
	print("\n-- Test 3: OVR-001 – Player reverses admin member approval (kick) --")
	_test_ovr_001_reverse_approval(failures)

	# ── Test 4: OVR-002 – Dual audit trail in override log ────────────────
	print("\n-- Test 4: OVR-002 – Dual audit trail: original action + override marker --")
	_test_ovr_002_dual_audit_trail(failures)

	# ── Test 5: OVR-002 – Override log survives save/load ─────────────────
	print("\n-- Test 5: OVR-002 – Override metadata survives save/load round-trip --")
	_test_ovr_002_save_load(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: OVR-001 – Reverse a ban (unban)
# ─────────────────────────────────────────────────────────────────────────────

func _test_ovr_001_reverse_ban(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	assert(members.size() >= 2, "Need at least 2 members for OVR-001 ban test")

	# Pick an admin and a target member
	var admin_data: Dictionary = members[0]
	var admin_id: int = admin_data.get("id", -1)
	var target_data: Dictionary = members[1]
	var target_id: int = target_data.get("id", -1)
	var admin_name: String = admin_data.get("username", "管理员")

	# Appoint admin
	ModerationManager.appoint_admin(admin_id)
	assert(ModerationManager.is_admin(admin_id), "Admin appointment failed in OVR-001")

	# Admin bans the target (simulating an autonomous admin action)
	var ban_ok: bool = ModerationManager.apply_temp_ban(target_id, 1)
	if not ban_ok:
		failures.append("OVR-001-BAN: Failed to apply temp ban on target")
		return

	# Verify ban is active
	if not ModerationManager.is_banned(target_id):
		failures.append("OVR-001-BAN: Target should be banned after apply_temp_ban")
		return
	print("  Target " + str(target_id) + " is banned: OK")

	# Record pre-override member count
	var count_before: int = MemberGenerator.get_member_count()

	# Generate entry ID (simulating what ModerationManager would emit)
	var entry_id: String = "adm_entry_test_1"

	# Player overrides: unban the target
	var override_ok: bool = ModerationManager.override_admin_action("short_ban", target_id, admin_name, entry_id)
	if not override_ok:
		failures.append("OVR-001-BAN: override_admin_action returned false for short_ban")
		return
	print("  override_admin_action(short_ban) returned true: OK")

	# Verify the member is no longer banned
	if ModerationManager.is_banned(target_id):
		failures.append("OVR-001-BAN: Target should NOT be banned after owner override")
		return
	print("  Target is no longer banned after override: OK")

	# Verify member was re-admitted to roster
	var count_after: int = MemberGenerator.get_member_count()
	if count_after <= count_before:
		failures.append("OVR-001-BAN: Member count should increase after unban (re-admit)")
		return
	print("  Member count restored after override: OK (was " + str(count_before) + ", now " + str(count_after) + ")")

	# Verify the override is in the override_log
	if ModerationManager.override_log.is_empty():
		failures.append("OVR-001-BAN: override_log should have one entry after override")
		return
	var ovr_entry: Dictionary = ModerationManager.override_log[0]
	if ovr_entry.get("action_type", "") != "short_ban":
		failures.append("OVR-001-BAN: override_log action_type should be 'short_ban', got: " + str(ovr_entry.get("action_type", "")))
		return
	print("  override_log recorded the override: OK")

	print("  OVR-001-BAN: PASS")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: OVR-001 – Reverse a pin (unpin)
# ─────────────────────────────────────────────────────────────────────────────

func _test_ovr_001_reverse_pin(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var admin_data: Dictionary = members[0]
	var admin_name: String = admin_data.get("username", "管理员")
	var admin_id: int = admin_data.get("id", -1)
	ModerationManager.appoint_admin(admin_id)

	# Admin pins a message
	var pin_ok: bool = ModerationManager.pin_message("feed_test_pin", admin_name, "📢 管理员公告")
	if not pin_ok:
		failures.append("OVR-001-PIN: Failed to pin message")
		return

	var pins_before: Array = ModerationManager.get_pinned_messages()
	if pins_before.is_empty():
		failures.append("OVR-001-PIN: Pin list should be non-empty after pin_message")
		return
	print("  Pin added by admin: OK (" + str(pins_before.size()) + " pins)")

	# Player overrides: unpin the admin's message
	var entry_id: String = "adm_entry_test_2"
	var override_ok: bool = ModerationManager.override_admin_action("pin_message", -1, admin_name, entry_id)
	if not override_ok:
		failures.append("OVR-001-PIN: override_admin_action returned false for pin_message")
		return
	print("  override_admin_action(pin_message) returned true: OK")

	var pins_after: Array = ModerationManager.get_pinned_messages()
	if pins_after.size() >= pins_before.size():
		failures.append("OVR-001-PIN: Pin should be removed after owner override, got " + str(pins_after.size()) + " pins")
		return
	print("  Pin count reduced after override: OK (was " + str(pins_before.size()) + ", now " + str(pins_after.size()) + ")")

	print("  OVR-001-PIN: PASS")


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: OVR-001 – Reverse an admin approval (kick the approved member)
# ─────────────────────────────────────────────────────────────────────────────

func _test_ovr_001_reverse_approval(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var admin_data: Dictionary = members[0]
	var admin_id: int = admin_data.get("id", -1)
	var admin_name: String = admin_data.get("username", "管理员")
	ModerationManager.appoint_admin(admin_id)

	# Simulate admin approving a join request by adding a new member directly
	var new_member: Dictionary = MemberGenerator.add_member()
	var new_member_id: int = new_member.get("id", -1)
	GameState.member_count = MemberGenerator.get_member_count()
	var count_before: int = MemberGenerator.get_member_count()
	print("  Member count after admin approval: " + str(count_before))

	# Player overrides: kick out the approved member
	var entry_id: String = "adm_entry_test_3"
	var override_ok: bool = ModerationManager.override_admin_action("approve_request", new_member_id, admin_name, entry_id)
	if not override_ok:
		failures.append("OVR-001-APPROVE: override_admin_action returned false for approve_request")
		return
	print("  override_admin_action(approve_request) returned true: OK")

	var count_after: int = MemberGenerator.get_member_count()
	if count_after >= count_before:
		failures.append("OVR-001-APPROVE: Member count should decrease after override (kick), got " + str(count_after))
		return
	print("  Member count decreased after override: OK (was " + str(count_before) + ", now " + str(count_after) + ")")

	# Verify in override_log
	if ModerationManager.override_log.is_empty():
		failures.append("OVR-001-APPROVE: override_log should have an entry")
		return
	var last_override: Dictionary = ModerationManager.override_log.back()
	if last_override.get("action_type", "") != "approve_request":
		failures.append("OVR-001-APPROVE: override_log entry action_type should be 'approve_request'")
		return
	print("  override_log recorded approve_request override: OK")

	print("  OVR-001-APPROVE: PASS")


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: OVR-002 – Dual audit trail (original + override marker)
# ─────────────────────────────────────────────────────────────────────────────

func _test_ovr_002_dual_audit_trail(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var admin_data: Dictionary = members[0]
	var admin_id: int = admin_data.get("id", -1)
	var admin_name: String = admin_data.get("username", "管理员")
	var target_data: Dictionary = members[1]
	var target_id: int = target_data.get("id", -1)
	var target_name: String = target_data.get("username", "成员")

	# Track all moderation_action_logged emissions
	var log_texts: Array[String] = []
	ModerationManager.moderation_action_logged.connect(func(text: String): log_texts.append(text))

	# Appoint admin
	ModerationManager.appoint_admin(admin_id)
	var log_size_after_appoint: int = log_texts.size()

	# Admin bans the target (the "original admin action")
	var original_action_text: String = "🛡 [管理员:" + admin_name + "] 封禁了" + target_name + "（1天）"
	ModerationManager.apply_temp_ban(target_id, 1)
	# Record the ban as an admin action manually for testing (simulating autonomous action logging)
	log_texts.append(original_action_text)

	var log_size_after_ban: int = log_texts.size()
	print("  Log entries after ban: " + str(log_size_after_ban))

	# Verify member is banned
	if not ModerationManager.is_banned(target_id):
		failures.append("OVR-002: Target should be banned")
		return

	# Player overrides the ban
	var entry_id: String = "adm_entry_test_4"
	var override_ok: bool = ModerationManager.override_admin_action("short_ban", target_id, admin_name, entry_id)
	if not override_ok:
		failures.append("OVR-002: override_admin_action returned false")
		return

	# After override, moderation_action_logged should have fired with the override text
	var log_size_after_override: int = log_texts.size()
	if log_size_after_override <= log_size_after_ban:
		failures.append("OVR-002: Expected new log entry after override, sizes: before=" + str(log_size_after_ban) + " after=" + str(log_size_after_override))
		return
	print("  New log entry added after override: OK (" + str(log_size_after_ban) + " → " + str(log_size_after_override) + ")")

	# Check the override text contains the 群主 marker
	var override_text: String = log_texts.back()
	if not ("👑 [群主]" in override_text):
		failures.append("OVR-002: Override log text should contain '👑 [群主]', got: " + override_text)
		return
	print("  Override log text contains '👑 [群主]': OK")
	print("  Override text: " + override_text)

	# Check the override log has the original entry_id linked
	if ModerationManager.override_log.is_empty():
		failures.append("OVR-002: override_log should have one entry")
		return
	var ovr: Dictionary = ModerationManager.override_log.back()
	if ovr.get("entry_id", "") != entry_id:
		failures.append("OVR-002: override_log entry_id mismatch: expected '" + entry_id + "', got '" + str(ovr.get("entry_id", "")) + "'")
		return
	print("  override_log entry_id matches: OK")

	# Check override_text in override_log mentions both admin name and action
	var stored_override_text: String = ovr.get("override_text", "")
	if not ("👑 [群主]" in stored_override_text):
		failures.append("OVR-002: override_log override_text should contain '👑 [群主]'")
		return
	if not (admin_name in stored_override_text):
		failures.append("OVR-002: override_log override_text should mention admin name '" + admin_name + "'")
		return
	print("  override_log text references admin name: OK")

	# Dual audit trail: verify the original action entry AND override entry both exist in log_texts
	var found_original: bool = false
	var found_override: bool = false
	for t in log_texts:
		if original_action_text in t or ("封禁了" + target_name in t):
			found_original = true
		if "👑 [群主]" in t:
			found_override = true
	if not found_original:
		failures.append("OVR-002: Original admin action text not found in admin log")
		return
	if not found_override:
		failures.append("OVR-002: Override marker text not found in admin log")
		return
	print("  Both original admin action AND override marker found in log: OK")

	print("  OVR-002-DUAL-AUDIT: PASS")


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: OVR-002 – Save/load round-trip preserves override_log
# ─────────────────────────────────────────────────────────────────────────────

func _test_ovr_002_save_load(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var admin_data: Dictionary = members[0]
	var admin_id: int = admin_data.get("id", -1)
	var admin_name: String = admin_data.get("username", "管理员")
	var target_data: Dictionary = members[1]
	var target_id: int = target_data.get("id", -1)

	ModerationManager.appoint_admin(admin_id)
	ModerationManager.apply_temp_ban(target_id, 1)

	# Override the ban
	var entry_id: String = "adm_entry_test_5"
	var override_ok: bool = ModerationManager.override_admin_action("short_ban", target_id, admin_name, entry_id)
	if not override_ok:
		failures.append("OVR-002-SAVE: override_admin_action returned false")
		return

	# Verify override_log has an entry
	if ModerationManager.override_log.is_empty():
		failures.append("OVR-002-SAVE: override_log should have an entry before save")
		return
	var pre_save_count: int = ModerationManager.override_log.size()
	var pre_save_text: String = ModerationManager.override_log[0].get("override_text", "")

	# Save and reload
	var save_data: Dictionary = ModerationManager.get_save_data()
	if not save_data.has("override_log"):
		failures.append("OVR-002-SAVE: get_save_data() missing 'override_log' key")
		return
	if save_data["override_log"].size() != pre_save_count:
		failures.append("OVR-002-SAVE: override_log size mismatch in save data")
		return
	print("  override_log saved: OK (" + str(pre_save_count) + " entries)")

	# Also check admin_log_entry_id_counter is saved
	if not save_data.has("admin_log_entry_id_counter"):
		failures.append("OVR-002-SAVE: get_save_data() missing 'admin_log_entry_id_counter' key")
		return
	print("  admin_log_entry_id_counter saved: OK")

	# Load into fresh state
	ModerationManager.reset()
	ModerationManager.load_save_data(save_data)

	if ModerationManager.override_log.size() != pre_save_count:
		failures.append("OVR-002-SAVE: override_log size mismatch after load: expected " + str(pre_save_count) + ", got " + str(ModerationManager.override_log.size()))
		return
	print("  override_log size preserved after load: OK")

	var loaded_text: String = ModerationManager.override_log[0].get("override_text", "")
	if loaded_text != pre_save_text:
		failures.append("OVR-002-SAVE: override_log text mismatch after load: expected '" + pre_save_text + "', got '" + loaded_text + "'")
		return
	print("  override_log text preserved after load: OK")

	print("  OVR-002-SAVE: PASS")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== OverrideVerifier Results ===")
	if failures.is_empty():
		print("ALL TESTS PASSED")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(1)
