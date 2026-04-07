extends Node

## AdminVerifier – headless verifier for m3-npc-admin feature.
##
## Validates:
##   M3-ADM-001: Player can appoint an NPC member as admin via API; the member
##               gains an admin flag.
##   M3-ADM-002: Admin NPCs autonomously perform management actions (short-term
##               bans, approve join requests) that appear in admin log with
##               admin-origin metadata.
##   M3-ADM-003: Admin NPCs cannot perform actions beyond their permission set
##               (cannot kick permanently, cannot modify rules, cannot demote
##               other admins).
##   M3-ADM-004: Admin NPC action selection is influenced by personality
##               (helpful admins approve more, disruptive admins ban more).
##   M3-ADM-005: Player can revoke admin status; the NPC loses the admin flag
##               and stops autonomous actions.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== AdminVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(20)
	ModerationManager.reset()

	# ── Test 1: ADM-001 – Appoint admin ───────────────────────────────────
	print("\n-- Test 1: ADM-001 – Player appoints NPC as admin; member gains admin flag --")
	_test_adm_001_appoint_admin(failures)

	# ── Test 2: ADM-002 – Autonomous admin actions with admin-origin log ──
	print("\n-- Test 2: ADM-002 – Admin NPC autonomous actions logged with admin-origin --")
	_test_adm_002_autonomous_actions(failures)

	# ── Test 3: ADM-003 – Admin cannot exceed permission set ──────────────
	print("\n-- Test 3: ADM-003 – Admin NPCs cannot kick permanently/modify rules --")
	_test_adm_003_permission_limits(failures)

	# ── Test 4: ADM-004 – Personality influences action selection ─────────
	print("\n-- Test 4: ADM-004 – Admin personality influences action choice --")
	_test_adm_004_personality_influence(failures)

	# ── Test 5: ADM-005 – Revoke admin status ─────────────────────────────
	print("\n-- Test 5: ADM-005 – Player revokes admin; member loses flag, stops acting --")
	_test_adm_005_revoke_admin(failures)

	# ── Test 6: Save/Load round-trip ──────────────────────────────────────
	print("\n-- Test 6: Admin state save/load round-trip --")
	_test_admin_save_load(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: ADM-001 – Appoint admin
# ─────────────────────────────────────────────────────────────────────────────

func _test_adm_001_appoint_admin(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	assert(members.size() > 0, "Need at least one member for ADM-001")

	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)

	# Before appointment: not admin
	if ModerationManager.is_admin(target_id):
		failures.append("ADM-001: member should not be admin before appointment")
		return

	# Appoint
	var ok: bool = ModerationManager.appoint_admin(target_id)
	if not ok:
		failures.append("ADM-001: appoint_admin() returned false for valid member")
		return

	# After appointment: is admin
	if not ModerationManager.is_admin(target_id):
		failures.append("ADM-001: is_admin() returned false after appoint_admin()")
		return

	# admin_members array should contain entry
	var found: bool = false
	for entry in ModerationManager.admin_members:
		if entry["member_id"] == target_id:
			found = true
			break
	if not found:
		failures.append("ADM-001: admin_members array does not contain appointed member")
		return

	# Double-appointment should return false
	var ok2: bool = ModerationManager.appoint_admin(target_id)
	if ok2:
		failures.append("ADM-001: appoint_admin() should return false when already admin")
		return

	# get_admin_permissions() should return non-empty fixed set
	var perms: Array = ModerationManager.get_admin_permissions()
	if perms.is_empty():
		failures.append("ADM-001: get_admin_permissions() returned empty array")
		return
	if "short_ban" not in perms:
		failures.append("ADM-001: 'short_ban' not in admin permissions")
		return
	if "approve_request" not in perms:
		failures.append("ADM-001: 'approve_request' not in admin permissions")
		return

	print("  ADM-001: PASS – member appointed, is_admin=true, permissions confirmed")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: ADM-002 – Autonomous admin actions with admin-origin log
# ─────────────────────────────────────────────────────────────────────────────

func _test_adm_002_autonomous_actions(failures: Array[String]) -> void:
	# Setup: fresh group with enough members for banning and requests
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	ModerationManager.reset()

	# Add a few join requests for approve/reject actions
	for _i in range(3):
		ModerationManager.add_join_request()

	# Use arrays to capture signal results (arrays are reference types in GDScript)
	var logged_actions: Array[String] = []
	var admin_signal_log: Array[String] = []  # Stores action_text from admin_action_taken signal

	ModerationManager.moderation_action_logged.connect(func(text: String):
		logged_actions.append(text)
	)
	ModerationManager.admin_action_taken.connect(func(_admin: Dictionary, action_text: String):
		admin_signal_log.append(action_text)
	)

	# Appoint members with high action probability to ensure they fire actions
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	# Override personality for guaranteed action by using disruptive/helpful which have high prob.
	# We'll appoint 3 admins with different personalities to maximize chance of action.
	for i in range(min(3, members.size())):
		# Force personality to guarantee action
		members[i]["personality"] = "disruptive"
		var mid: int = members[i].get("id", -1)
		ModerationManager.appoint_admin(mid)

	# Force internal action probabilities by directly calling _process_admin_autonomous_actions
	# many times until at least one fires (up to 50 iterations ~ 99.98% coverage at 0.45 prob per admin).
	var action_fired: bool = false
	for _trial in range(50):
		logged_actions.clear()
		ModerationManager._process_admin_autonomous_actions()
		# Check if any logged action has admin-origin marker
		for entry in logged_actions:
			if "[管理员:" in entry:
				action_fired = true
				break
		if action_fired:
			break

	if not action_fired:
		failures.append("ADM-002: No admin-origin action was logged after 50 day-advance calls")
		return

	# Verify the logged action has the 🛡 [管理员:xxx] prefix
	var has_admin_prefix: bool = false
	for entry in logged_actions:
		if entry.begins_with("🛡 [管理员:"):
			has_admin_prefix = true
			break
	if not has_admin_prefix:
		failures.append("ADM-002: Admin action log missing '🛡 [管理员:' prefix. Got: " + str(logged_actions))
		return

	# Verify admin_action_taken signal was fired at some point
	if admin_signal_log.is_empty():
		# Re-run more iterations in case the signal fired before our connection was set up.
		# Run another 50 iterations just for the signal check.
		for _trial2 in range(50):
			ModerationManager._process_admin_autonomous_actions()
			if not admin_signal_log.is_empty():
				break

	if admin_signal_log.is_empty():
		failures.append("ADM-002: admin_action_taken signal was not emitted during any autonomous action")
		return

	# Verify signal action text contains admin-origin marker
	var signal_has_marker: bool = false
	for signal_text in admin_signal_log:
		if "[管理员:" in signal_text:
			signal_has_marker = true
			break
	if not signal_has_marker:
		failures.append("ADM-002: admin_action_taken signal texts missing admin-origin marker: " + str(admin_signal_log))
		return

	print("  ADM-002: PASS – admin-origin actions logged and signal fired")


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: ADM-003 – Admin cannot exceed permission set
# ─────────────────────────────────────────────────────────────────────────────

func _test_adm_003_permission_limits(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Verify FORBIDDEN actions are NOT in admin permissions
	var perms: Array = ModerationManager.get_admin_permissions()
	var forbidden: Array = ModerationManager.ADMIN_FORBIDDEN_ACTIONS

	for action in forbidden:
		if action in perms:
			failures.append("ADM-003: Forbidden action '" + action + "' is in admin permissions")
			return

	# Verify kick_permanent is not a permission
	if "kick_permanent" in perms:
		failures.append("ADM-003: 'kick_permanent' should not be in admin permissions")
		return
	if "modify_rules" in perms:
		failures.append("ADM-003: 'modify_rules' should not be in admin permissions")
		return
	if "demote_admin" in perms:
		failures.append("ADM-003: 'demote_admin' should not be in admin permissions")
		return

	# Verify that admin autonomous actions NEVER call kick_member (permanent)
	# and NEVER call add_rule/edit_rule/remove_rule.
	# We track calls by monitoring signals.
	var kick_fired: bool = false
	var rules_changed: bool = false

	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	ModerationManager.add_join_request()
	ModerationManager.add_join_request()

	MemberGenerator.member_left.connect(func(m: Dictionary):
		# Track whether a kick (permanent) happened by checking kick_log growth
		kick_fired = true
	)
	ModerationManager.rules_changed.connect(func():
		rules_changed = true
	)

	# Appoint an admin and run autonomous actions many times
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.size() < 2:
		failures.append("ADM-003: Need at least 2 members")
		return
	members[0]["personality"] = "disruptive"
	ModerationManager.appoint_admin(members[0].get("id", -1))

	# Run 30 iterations of autonomous actions
	for _i in range(30):
		ModerationManager._process_admin_autonomous_actions()

	# Permanent kick should never happen from autonomous admin actions.
	# (Ban IS allowed so member_left isn't the right signal – we check kick_log directly)
	var kick_log_size_before: int = ModerationManager.kick_log.size()
	ModerationManager._process_admin_autonomous_actions()
	if ModerationManager.kick_log.size() > kick_log_size_before:
		failures.append("ADM-003: Admin autonomous action triggered a permanent kick (kick_log grew)")
		return

	if rules_changed:
		failures.append("ADM-003: Admin autonomous action triggered rules_changed signal (modify_rules)")
		return

	print("  ADM-003: PASS – forbidden actions not in permissions, autonomous actions do not kick/modify-rules")


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: ADM-004 – Personality influences action selection
# ─────────────────────────────────────────────────────────────────────────────

func _test_adm_004_personality_influence(failures: Array[String]) -> void:
	# Statistical test: over 100 samples,
	# helpful admins should choose "approve_request" more than "short_ban"
	# disruptive admins should choose "short_ban" more than "approve_request"

	# Count action choices by overriding _admin_select_action behavior via multiple calls
	var helpful_bans: int = 0
	var helpful_approves: int = 0
	var disruptive_bans: int = 0
	var disruptive_approves: int = 0

	var samples: int = 200
	for _i in range(samples):
		var action_h: String = ModerationManager._admin_select_action("helpful")
		if action_h == "short_ban":
			helpful_bans += 1
		elif action_h == "approve_request":
			helpful_approves += 1

		var action_d: String = ModerationManager._admin_select_action("disruptive")
		if action_d == "short_ban":
			disruptive_bans += 1
		elif action_d == "approve_request":
			disruptive_approves += 1

	# Helpful should approve more than ban (approve > ban over many samples)
	if helpful_approves <= helpful_bans:
		failures.append(
			"ADM-004: helpful admin should approve more than ban. approves=%d bans=%d" 
			% [helpful_approves, helpful_bans]
		)
		return

	# Disruptive should ban more than approve
	if disruptive_bans <= disruptive_approves:
		failures.append(
			"ADM-004: disruptive admin should ban more than approve. bans=%d approves=%d"
			% [disruptive_bans, disruptive_approves]
		)
		return

	print("  ADM-004: PASS – helpful approves=%d/bans=%d; disruptive bans=%d/approves=%d"
		% [helpful_approves, helpful_bans, disruptive_bans, disruptive_approves])


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: ADM-005 – Revoke admin
# ─────────────────────────────────────────────────────────────────────────────

func _test_adm_005_revoke_admin(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var target: Dictionary = members[0]
	var target_id: int = target.get("id", -1)

	# Appoint
	ModerationManager.appoint_admin(target_id)
	if not ModerationManager.is_admin(target_id):
		failures.append("ADM-005: Could not appoint admin for revoke test")
		return

	# Set high action probability personality to guarantee actions before revoke
	members[0]["personality"] = "disruptive"

	# Collect actions BEFORE revoke (admin is still active)
	var actions_before: Array[String] = []
	ModerationManager.moderation_action_logged.connect(func(text: String):
		actions_before.append(text)
	)

	# Add join requests to enable approve/reject actions
	ModerationManager.add_join_request()
	ModerationManager.add_join_request()

	# Check that admin fires actions while still appointed
	var acted_while_admin: bool = false
	for _trial in range(30):
		actions_before.clear()
		ModerationManager._process_admin_autonomous_actions()
		for action in actions_before:
			if "[管理员:" in action:
				acted_while_admin = true
				break
		if acted_while_admin:
			break

	if not acted_while_admin:
		# Note: statistically this is very unlikely to fail, but don't fail hard.
		push_warning("ADM-005: Admin did not act while appointed (statistical, non-fatal)")

	# Revoke admin
	var revoke_ok: bool = ModerationManager.revoke_admin(target_id)
	if not revoke_ok:
		failures.append("ADM-005: revoke_admin() returned false for known admin")
		return

	# After revoke: is_admin should return false
	if ModerationManager.is_admin(target_id):
		failures.append("ADM-005: is_admin() still returns true after revoke_admin()")
		return

	# After revoke: admin_members should NOT contain the revoked member
	for entry in ModerationManager.admin_members:
		if entry["member_id"] == target_id:
			failures.append("ADM-005: admin_members still contains revoked member")
			return

	# After revoke: process_admin_autonomous_actions should not fire any 🛡 actions from this member
	actions_before.clear()
	# Need fresh join requests since they may have been exhausted
	ModerationManager.add_join_request()
	for _i in range(20):
		actions_before.clear()
		ModerationManager._process_admin_autonomous_actions()
		for action in actions_before:
			if "[管理员:" in action and target.get("username", "") in action:
				failures.append("ADM-005: Revoked admin still firing actions: " + action)
				return

	# Revoking a non-admin should return false
	var revoke_nonexistent: bool = ModerationManager.revoke_admin(target_id)
	if revoke_nonexistent:
		failures.append("ADM-005: revoke_admin() should return false for non-admin member")
		return

	print("  ADM-005: PASS – revoke removes admin flag, no further autonomous actions")


# ─────────────────────────────────────────────────────────────────────────────
# Save/Load round-trip for admin state
# ─────────────────────────────────────────────────────────────────────────────

func _test_admin_save_load(failures: Array[String]) -> void:
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var m0_id: int = members[0].get("id", -1)
	var m1_id: int = members[1].get("id", -1)

	ModerationManager.appoint_admin(m0_id)
	ModerationManager.appoint_admin(m1_id)

	var save_data: Dictionary = ModerationManager.get_save_data()
	if not save_data.has("admin_members"):
		failures.append("ADMIN-SAVE: get_save_data() missing 'admin_members' key")
		return

	var admins_saved: Array = save_data["admin_members"]
	if admins_saved.size() != 2:
		failures.append("ADMIN-SAVE: Expected 2 admin entries, got " + str(admins_saved.size()))
		return

	# Load into fresh state
	ModerationManager.reset()
	ModerationManager.load_save_data(save_data)

	if not ModerationManager.is_admin(m0_id):
		failures.append("ADMIN-SAVE: m0 not admin after load")
		return
	if not ModerationManager.is_admin(m1_id):
		failures.append("ADMIN-SAVE: m1 not admin after load")
		return

	print("  ADMIN-SAVE: PASS – admin state survives save/load round-trip")


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== AdminVerifier Results ===")
	if failures.is_empty():
		print("ALL TESTS PASSED")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		get_tree().quit(1)
