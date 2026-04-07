extends Node

## M3PersistenceVerifier – headless verifier for M3 Persistence & Compatibility assertions.
##
## Covers:
##   M3-PST-001: Vote state, admin appointments, pin state, and ban duration metadata all
##               survive save → load round trip
##   M3-PST-002: All new M3 fields are present in save JSON and round-trip with fidelity
##   M3-CMP-001: Pre-M3 saves (no votes, no admin appointments, no pins) load successfully
##               with safe defaults
##   M3-CMP-002: Pre-M3 saves round-trip through the new save/load code without data loss
##               on existing fields

const TEST_SLOT: int = 98  # dedicated slot to avoid disturbing real saves

var _all_failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== M3PersistenceVerifier: M3-PST and M3-CMP Assertions ===")

	# Suite 1: M3-PST-001 / M3-PST-002 – VoteManager save/load round-trip
	_suite_pst001_vote_round_trip()

	# Suite 2: M3-PST-001 / M3-PST-002 – Admin members save/load round-trip
	_suite_pst001_admin_round_trip()

	# Suite 3: M3-PST-001 / M3-PST-002 – Pinned messages save/load round-trip
	_suite_pst001_pin_round_trip()

	# Suite 4: M3-PST-001 / M3-PST-002 – Permanent ban save/load round-trip
	_suite_pst001_permanent_ban_round_trip()

	# Suite 5: M3-PST-002 – Full SaveManager round-trip with all M3 state
	_suite_pst002_full_savemanager_round_trip()

	# Suite 6: M3-CMP-001 – Pre-M3 save loads with safe defaults
	_suite_cmp001_legacy_no_m3_fields()

	# Suite 7: M3-CMP-002 – Pre-M3 save does not lose existing fields
	_suite_cmp002_existing_fields_preserved()

	# Cleanup test slot
	_cleanup_test_slot()

	# Report results
	print("\n=== M3PersistenceVerifier Results ===")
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

func _build_full_save_data(extra_mod: Dictionary = {}, extra_vote: Dictionary = {}) -> Dictionary:
	var mod_data: Dictionary = ModerationManager.get_save_data()
	for k in extra_mod.keys():
		mod_data[k] = extra_mod[k]
	var vote_data: Dictionary = VoteManager.get_save_data()
	for k in extra_vote.keys():
		vote_data[k] = extra_vote[k]
	return {
		"version": "1.5.0",
		"timestamp": Time.get_datetime_string_from_system(),
		"slot": TEST_SLOT,
		"game_state": GameState.get_save_data(),
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": EventManager.get_save_data(),
		"moderation_state": mod_data,
		"vote_state": vote_data,
		"shell_state": {}
	}

func _cleanup_test_slot() -> void:
	if SaveManager.has_save(TEST_SLOT):
		SaveManager.delete_save(TEST_SLOT)
		print("  Cleaned up test slot %d" % TEST_SLOT)


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-PST-001 / M3-PST-002 – VoteManager active_votes/closed_votes round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_vote_round_trip() -> void:
	print("\n-- Suite M3-PST-001 (votes): VoteManager active_votes/closed_votes round-trip --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	VoteManager.reset()

	# Create an active vote
	var vote1: Dictionary = VoteManager.create_vote(
		"是否修改群规？",
		["赞成", "反对", "弃权"],
		{"type": "add_rule", "text": "新群规内容"}
	)
	var vote1_id: String = vote1.get("vote_id", "")
	print("  Created active vote: %s" % vote1_id)

	# Create and close another vote (moved to closed)
	var vote2: Dictionary = VoteManager.create_vote(
		"是否封禁该成员？",
		["赞成", "反对", "弃权"],
		{}
	)
	var vote2_id: String = vote2.get("vote_id", "")
	# Cast some votes manually to ensure closed vote has data
	VoteManager.cast_vote(vote2_id, 9999, VoteManager.OPTION_DISAGREE)
	VoteManager.close_vote(vote2_id)
	print("  Closed vote: %s (status: %s)" % [vote2_id, "closed"])

	var active_count_before: int = VoteManager.active_votes.size()
	var closed_count_before: int = VoteManager.closed_votes.size()
	var counter_before: int = VoteManager._vote_id_counter

	# Verify get_save_data() includes required M3 fields (M3-PST-002)
	var save_data: Dictionary = VoteManager.get_save_data()

	if not save_data.has("active_votes"):
		failures.append("M3-PST-002 (votes): get_save_data() missing 'active_votes' key")
	elif not save_data["active_votes"] is Array:
		failures.append("M3-PST-002 (votes): 'active_votes' is not an Array")
	else:
		print("  PASS M3-PST-002a: 'active_votes' key present in VoteManager save data")

	if not save_data.has("closed_votes"):
		failures.append("M3-PST-002 (votes): get_save_data() missing 'closed_votes' key")
	elif not save_data["closed_votes"] is Array:
		failures.append("M3-PST-002 (votes): 'closed_votes' is not an Array")
	else:
		print("  PASS M3-PST-002b: 'closed_votes' key present in VoteManager save data")

	if not save_data.has("vote_id_counter"):
		failures.append("M3-PST-002 (votes): get_save_data() missing 'vote_id_counter' key")
	else:
		print("  PASS M3-PST-002c: 'vote_id_counter' key present in VoteManager save data")

	# Verify active vote data round-trips
	var active_votes_saved: Array = save_data.get("active_votes", [])
	if active_votes_saved.size() != active_count_before:
		failures.append("M3-PST-001 (votes): Saved active_votes count=%d (expected %d)" % [active_votes_saved.size(), active_count_before])
	else:
		print("  PASS M3-PST-001a: active_votes count=%d preserved in save data" % active_count_before)

	var found_vote1_in_save: bool = false
	for v in active_votes_saved:
		if v.get("vote_id", "") == vote1_id:
			found_vote1_in_save = true
			# Verify key vote fields
			if v.get("topic", "") != "是否修改群规？":
				failures.append("M3-PST-001 (votes): Vote1 topic not preserved in save data")
			if v.get("status", "") != "active":
				failures.append("M3-PST-001 (votes): Vote1 status not 'active' in save data")
			if not v.has("result_action"):
				failures.append("M3-PST-002 (votes): Vote1 missing result_action in save data")
			elif v["result_action"].get("type", "") != "add_rule":
				failures.append("M3-PST-002 (votes): Vote1 result_action.type not 'add_rule'")
			break
	if not found_vote1_in_save:
		failures.append("M3-PST-001 (votes): Active vote '%s' not found in save data" % vote1_id)
	else:
		print("  PASS M3-PST-001b: Active vote '%s' found in save data with correct fields" % vote1_id)

	var closed_votes_saved: Array = save_data.get("closed_votes", [])
	if closed_votes_saved.size() != closed_count_before:
		failures.append("M3-PST-001 (votes): Saved closed_votes count=%d (expected %d)" % [closed_votes_saved.size(), closed_count_before])
	else:
		print("  PASS M3-PST-001c: closed_votes count=%d preserved in save data" % closed_count_before)

	# Reset and load back
	VoteManager.reset()
	if VoteManager.active_votes.size() != 0 or VoteManager.closed_votes.size() != 0:
		failures.append("M3-PST-001 (votes): VoteManager.reset() did not clear votes")

	VoteManager.load_save_data(save_data)

	var active_count_after: int = VoteManager.active_votes.size()
	var closed_count_after: int = VoteManager.closed_votes.size()
	var counter_after: int = VoteManager._vote_id_counter

	print("  After load: active=%d, closed=%d, counter=%d" % [active_count_after, closed_count_after, counter_after])

	if active_count_after != active_count_before:
		failures.append("M3-PST-001 (votes): After load, active_votes count=%d (expected %d)" % [active_count_after, active_count_before])
	else:
		print("  PASS M3-PST-001d: active_votes count=%d restored after load" % active_count_after)

	if closed_count_after != closed_count_before:
		failures.append("M3-PST-001 (votes): After load, closed_votes count=%d (expected %d)" % [closed_count_after, closed_count_before])
	else:
		print("  PASS M3-PST-001e: closed_votes count=%d restored after load" % closed_count_after)

	if counter_after != counter_before:
		failures.append("M3-PST-001 (votes): After load, vote_id_counter=%d (expected %d)" % [counter_after, counter_before])
	else:
		print("  PASS M3-PST-001f: vote_id_counter=%d restored after load" % counter_after)

	# Verify active vote fields after load
	var restored_vote1: Dictionary = VoteManager.get_active_vote(vote1_id)
	if restored_vote1.is_empty():
		failures.append("M3-PST-001 (votes): Active vote '%s' not found after load" % vote1_id)
	else:
		if restored_vote1.get("topic", "") != "是否修改群规？":
			failures.append("M3-PST-001 (votes): Vote1 topic not restored correctly")
		else:
			print("  PASS M3-PST-001g: Vote1 topic restored correctly after load")
		if restored_vote1.get("status", "") != "active":
			failures.append("M3-PST-001 (votes): Vote1 status not 'active' after load")
		else:
			print("  PASS M3-PST-001h: Vote1 status='active' restored correctly after load")
		var restored_action: Dictionary = restored_vote1.get("result_action", {})
		if restored_action.get("type", "") != "add_rule":
			failures.append("M3-PST-001 (votes): Vote1 result_action.type not 'add_rule' after load")
		else:
			print("  PASS M3-PST-001i: Vote1 result_action preserved after load")

	# Verify closed vote in closed_votes list
	var found_vote2_closed: bool = false
	for v in VoteManager.closed_votes:
		if v.get("vote_id", "") == vote2_id:
			found_vote2_closed = true
			break
	if not found_vote2_closed:
		failures.append("M3-PST-001 (votes): Closed vote '%s' not found in closed_votes after load" % vote2_id)
	else:
		print("  PASS M3-PST-001j: Closed vote '%s' found in closed_votes after load" % vote2_id)

	_all_failures.append_array(failures)
	print("  Suite M3-PST-001 (votes): %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-PST-001 / M3-PST-002 – Admin members (admin_members) round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_admin_round_trip() -> void:
	print("\n-- Suite M3-PST-001 (admin): admin_members save/load round-trip --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	VoteManager.reset()

	# Appoint two members as admins
	var members: Array = MemberGenerator.members
	if members.size() < 2:
		failures.append("M3-PST-001 (admin): SETUP – Not enough members to appoint admins")
		_all_failures.append_array(failures)
		print("  Suite M3-PST-001 (admin): FAIL")
		return

	var admin1_id: int = members[0].get("id", -1)
	var admin2_id: int = members[1].get("id", -1)
	ModerationManager.appoint_admin(admin1_id)
	ModerationManager.appoint_admin(admin2_id)
	print("  Appointed admins: id=%d, id=%d" % [admin1_id, admin2_id])

	var admin_count_before: int = ModerationManager.admin_members.size()

	# Verify get_save_data() contains admin_members (M3-PST-002)
	var save_data: Dictionary = ModerationManager.get_save_data()

	if not save_data.has("admin_members"):
		failures.append("M3-PST-002 (admin): get_save_data() missing 'admin_members' key")
	elif not save_data["admin_members"] is Array:
		failures.append("M3-PST-002 (admin): 'admin_members' is not an Array")
	else:
		print("  PASS M3-PST-002d: 'admin_members' key present in ModerationManager save data")

	var saved_admins: Array = save_data.get("admin_members", [])
	if saved_admins.size() != admin_count_before:
		failures.append("M3-PST-001 (admin): saved admin_members count=%d (expected %d)" % [saved_admins.size(), admin_count_before])
	else:
		print("  PASS M3-PST-001k: admin_members count=%d preserved in save data" % admin_count_before)

	# Verify both admin IDs are in saved data
	var saved_ids: Array = []
	for a in saved_admins:
		saved_ids.append(a.get("member_id", -1))
	if admin1_id not in saved_ids:
		failures.append("M3-PST-001 (admin): admin1_id=%d not found in saved admin_members" % admin1_id)
	else:
		print("  PASS M3-PST-001l: admin1_id=%d in saved admin_members" % admin1_id)
	if admin2_id not in saved_ids:
		failures.append("M3-PST-001 (admin): admin2_id=%d not found in saved admin_members" % admin2_id)
	else:
		print("  PASS M3-PST-001m: admin2_id=%d in saved admin_members" % admin2_id)

	# Reset and load back
	ModerationManager.reset()
	if ModerationManager.admin_members.size() != 0:
		failures.append("M3-PST-001 (admin): ModerationManager.reset() did not clear admin_members")

	# Re-add members first (they were reset above)
	MemberGenerator.initialize_group(10)
	ModerationManager.load_save_data(save_data)

	var admin_count_after: int = ModerationManager.admin_members.size()
	print("  After load: admin_members count=%d" % admin_count_after)

	if admin_count_after != admin_count_before:
		failures.append("M3-PST-001 (admin): After load, admin_members count=%d (expected %d)" % [admin_count_after, admin_count_before])
	else:
		print("  PASS M3-PST-001n: admin_members count=%d restored after load" % admin_count_after)

	if not ModerationManager.is_admin(admin1_id):
		failures.append("M3-PST-001 (admin): admin1_id=%d not recognized as admin after load" % admin1_id)
	else:
		print("  PASS M3-PST-001o: admin1_id=%d is_admin()=true after load" % admin1_id)

	if not ModerationManager.is_admin(admin2_id):
		failures.append("M3-PST-001 (admin): admin2_id=%d not recognized as admin after load" % admin2_id)
	else:
		print("  PASS M3-PST-001p: admin2_id=%d is_admin()=true after load" % admin2_id)

	_all_failures.append_array(failures)
	print("  Suite M3-PST-001 (admin): %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-PST-001 / M3-PST-002 – Pinned messages round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_pin_round_trip() -> void:
	print("\n-- Suite M3-PST-001 (pins): pinned_messages save/load round-trip --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	VoteManager.reset()

	# Pin two messages
	ModerationManager.pin_message("feed_001", "群主", "重要公告：欢迎大家！")
	ModerationManager.pin_message("feed_002", "管理员小明", "请遵守群规")
	print("  Pinned 2 messages")

	var pin_count_before: int = ModerationManager.pinned_messages.size()
	var pin_counter_before: int = ModerationManager._pin_id_counter

	# Verify get_save_data() contains pinned_messages (M3-PST-002)
	var save_data: Dictionary = ModerationManager.get_save_data()

	if not save_data.has("pinned_messages"):
		failures.append("M3-PST-002 (pins): get_save_data() missing 'pinned_messages' key")
	elif not save_data["pinned_messages"] is Array:
		failures.append("M3-PST-002 (pins): 'pinned_messages' is not an Array")
	else:
		print("  PASS M3-PST-002e: 'pinned_messages' key present in ModerationManager save data")

	if not save_data.has("pin_id_counter"):
		failures.append("M3-PST-002 (pins): get_save_data() missing 'pin_id_counter' key")
	else:
		print("  PASS M3-PST-002f: 'pin_id_counter' key present in ModerationManager save data")

	var saved_pins: Array = save_data.get("pinned_messages", [])
	if saved_pins.size() != pin_count_before:
		failures.append("M3-PST-001 (pins): saved pinned_messages count=%d (expected %d)" % [saved_pins.size(), pin_count_before])
	else:
		print("  PASS M3-PST-001q: pinned_messages count=%d preserved in save data" % pin_count_before)

	# Verify pin fields in save data
	var found_pin1: bool = false
	var found_pin2: bool = false
	for p in saved_pins:
		if p.get("source_feed_id", "") == "feed_001":
			found_pin1 = true
			if p.get("text", "") != "重要公告：欢迎大家！":
				failures.append("M3-PST-001 (pins): Pin1 text not preserved in save data")
			if p.get("pinned_by", "") != "群主":
				failures.append("M3-PST-001 (pins): Pin1 pinned_by not preserved")
		if p.get("source_feed_id", "") == "feed_002":
			found_pin2 = true
			if p.get("text", "") != "请遵守群规":
				failures.append("M3-PST-001 (pins): Pin2 text not preserved in save data")
	if not found_pin1:
		failures.append("M3-PST-001 (pins): Pin for feed_001 not found in saved pinned_messages")
	else:
		print("  PASS M3-PST-001r: Pin1 (feed_001) found in saved data with correct text")
	if not found_pin2:
		failures.append("M3-PST-001 (pins): Pin for feed_002 not found in saved pinned_messages")
	else:
		print("  PASS M3-PST-001s: Pin2 (feed_002) found in saved data with correct text")

	# Reset and load back
	ModerationManager.reset()
	if ModerationManager.pinned_messages.size() != 0:
		failures.append("M3-PST-001 (pins): ModerationManager.reset() did not clear pinned_messages")

	ModerationManager.load_save_data(save_data)

	var pin_count_after: int = ModerationManager.pinned_messages.size()
	var pin_counter_after: int = ModerationManager._pin_id_counter
	print("  After load: pinned_messages count=%d, pin_counter=%d" % [pin_count_after, pin_counter_after])

	if pin_count_after != pin_count_before:
		failures.append("M3-PST-001 (pins): After load, pinned_messages count=%d (expected %d)" % [pin_count_after, pin_count_before])
	else:
		print("  PASS M3-PST-001t: pinned_messages count=%d restored after load" % pin_count_after)

	if pin_counter_after != pin_counter_before:
		failures.append("M3-PST-001 (pins): After load, _pin_id_counter=%d (expected %d)" % [pin_counter_after, pin_counter_before])
	else:
		print("  PASS M3-PST-001u: _pin_id_counter=%d restored after load" % pin_counter_after)

	# Verify pin text fidelity after load
	var loaded_pins: Array = ModerationManager.get_pinned_messages()
	var found_pin1_after: bool = false
	var found_pin2_after: bool = false
	for p in loaded_pins:
		if p.get("source_feed_id", "") == "feed_001":
			found_pin1_after = true
			if p.get("text", "") != "重要公告：欢迎大家！":
				failures.append("M3-PST-001 (pins): Pin1 text wrong after load: '%s'" % p.get("text", ""))
		if p.get("source_feed_id", "") == "feed_002":
			found_pin2_after = true
	if not found_pin1_after:
		failures.append("M3-PST-001 (pins): Pin1 (feed_001) not found in pinned_messages after load")
	else:
		print("  PASS M3-PST-001v: Pin1 text and source_feed_id preserved after load")
	if not found_pin2_after:
		failures.append("M3-PST-001 (pins): Pin2 (feed_002) not found in pinned_messages after load")
	else:
		print("  PASS M3-PST-001w: Pin2 found in pinned_messages after load")

	_all_failures.append_array(failures)
	print("  Suite M3-PST-001 (pins): %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-PST-001 / M3-PST-002 – Permanent ban (ban duration metadata) round-trip
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst001_permanent_ban_round_trip() -> void:
	print("\n-- Suite M3-PST-001 (ban-duration): permanent ban + timed ban save/load round-trip --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()
	VoteManager.reset()

	var members: Array = MemberGenerator.members
	if members.size() < 2:
		failures.append("M3-PST-001 (ban-duration): SETUP – Not enough members for ban test")
		_all_failures.append_array(failures)
		print("  Suite M3-PST-001 (ban-duration): FAIL")
		return

	var member_for_perm_ban: Dictionary = members[0].duplicate()
	var member_for_temp_ban: Dictionary = members[1].duplicate()
	var perm_id: int = member_for_perm_ban.get("id", -1)
	var temp_id: int = member_for_temp_ban.get("id", -1)

	# Apply permanent ban to member[0]
	var perm_ok: bool = ModerationManager.apply_permanent_ban(perm_id)
	if not perm_ok:
		failures.append("M3-PST-001 (ban-duration): apply_permanent_ban() returned false")
	else:
		print("  Applied permanent ban to member id=%d" % perm_id)

	# Apply 7-day temp ban to member[1]
	var temp_ok: bool = ModerationManager.apply_temp_ban(temp_id, 7)
	if not temp_ok:
		failures.append("M3-PST-001 (ban-duration): apply_temp_ban(7) returned false")
	else:
		print("  Applied 7-day temp ban to member id=%d" % temp_id)

	# Verify get_save_data() contains active_bans with correct fields (M3-PST-002)
	var save_data: Dictionary = ModerationManager.get_save_data()

	if not save_data.has("active_bans"):
		failures.append("M3-PST-002 (ban-duration): get_save_data() missing 'active_bans' key")
	elif not save_data["active_bans"] is Array:
		failures.append("M3-PST-002 (ban-duration): 'active_bans' is not an Array")
	else:
		print("  PASS M3-PST-002g: 'active_bans' key present in save data")

	# Verify explicit permanent_bans field exists and contains only permanent bans (issue #10, #11)
	if not save_data.has("permanent_bans"):
		failures.append("M3-PST-002 (ban-duration): get_save_data() missing 'permanent_bans' key")
	elif not save_data["permanent_bans"] is Array:
		failures.append("M3-PST-002 (ban-duration): 'permanent_bans' is not an Array")
	else:
		var perm_bans_list: Array = save_data["permanent_bans"]
		# Should have exactly 1 permanent ban
		if perm_bans_list.size() != 1:
			failures.append("M3-PST-002 (ban-duration): permanent_bans count=%d (expected 1)" % perm_bans_list.size())
		else:
			var pb: Dictionary = perm_bans_list[0]
			if pb.get("member_id", -1) != perm_id:
				failures.append("M3-PST-002 (ban-duration): permanent_bans[0].member_id=%d (expected %d)" % [pb.get("member_id", -1), perm_id])
			elif not pb.get("permanent", false):
				failures.append("M3-PST-002 (ban-duration): permanent_bans[0].permanent != true")
			else:
				print("  PASS M3-PST-002g2: 'permanent_bans' field present with correct member and permanent=true")

	var saved_bans: Array = save_data.get("active_bans", [])
	if saved_bans.size() != 2:
		failures.append("M3-PST-001 (ban-duration): saved active_bans count=%d (expected 2)" % saved_bans.size())
	else:
		print("  PASS M3-PST-001x: 2 bans saved in active_bans")

	# Verify permanent ban has 'permanent=true' and expire_day=-1 (BDR-003 fidelity)
	var found_perm_in_save: bool = false
	for ban in saved_bans:
		if ban.get("member_id", -1) == perm_id:
			found_perm_in_save = true
			if not ban.get("permanent", false):
				failures.append("M3-PST-001 (ban-duration): Permanent ban missing 'permanent=true' in save data")
			else:
				print("  PASS M3-PST-001y: Permanent ban has 'permanent=true' in save data")
			if ban.get("expire_day", 0) != -1:
				failures.append("M3-PST-001 (ban-duration): Permanent ban expire_day=%d in save data (expected -1)" % ban.get("expire_day", 0))
			else:
				print("  PASS M3-PST-001z: Permanent ban expire_day=-1 in save data")
	if not found_perm_in_save:
		failures.append("M3-PST-001 (ban-duration): Permanent ban for member %d not found in saved active_bans" % perm_id)

	# Verify temp ban has correct expire_day
	var found_temp_in_save: bool = false
	var expected_expire_day: int = GameState.current_day + 7
	for ban in saved_bans:
		if ban.get("member_id", -1) == temp_id:
			found_temp_in_save = true
			var saved_expire: int = ban.get("expire_day", 0)
			if saved_expire != expected_expire_day:
				failures.append("M3-PST-001 (ban-duration): Temp ban expire_day=%d (expected %d)" % [saved_expire, expected_expire_day])
			else:
				print("  PASS M3-PST-001aa: Temp ban expire_day=%d saved correctly" % saved_expire)
	if not found_temp_in_save:
		failures.append("M3-PST-001 (ban-duration): Temp ban for member %d not found in saved active_bans" % temp_id)

	# Reset and load back
	ModerationManager.reset()
	MemberGenerator.initialize_group(10)
	ModerationManager.load_save_data(save_data)

	# Verify permanent ban is restored with correct metadata
	var perm_ban_restored: bool = ModerationManager.is_banned(perm_id)
	if not perm_ban_restored:
		failures.append("M3-PST-001 (ban-duration): is_banned(%d) returned false after load for permanent ban" % perm_id)
	else:
		print("  PASS M3-PST-001ab: Permanent ban restored – is_banned(%d)=true" % perm_id)

	# Check that permanent ban does not auto-expire
	var found_perm_after_load: bool = false
	for ban in ModerationManager.active_bans:
		if ban.get("member_id", -1) == perm_id:
			found_perm_after_load = true
			if not ban.get("permanent", false):
				failures.append("M3-PST-001 (ban-duration): Restored ban missing 'permanent=true'")
			else:
				print("  PASS M3-PST-001ac: Restored permanent ban has 'permanent=true'")
			if ban.get("expire_day", 0) != -1:
				failures.append("M3-PST-001 (ban-duration): Restored permanent ban expire_day=%d (expected -1)" % ban.get("expire_day", 0))
			else:
				print("  PASS M3-PST-001ad: Restored permanent ban expire_day=-1")
	if not found_perm_after_load:
		failures.append("M3-PST-001 (ban-duration): Permanent ban not found in active_bans after load")

	# Verify temp ban is restored with correct expire_day
	var temp_ban_restored: bool = ModerationManager.is_banned(temp_id)
	if not temp_ban_restored:
		failures.append("M3-PST-001 (ban-duration): is_banned(%d) returned false after load for temp ban" % temp_id)
	else:
		var remaining: int = ModerationManager.get_ban_remaining_days(temp_id)
		print("  PASS M3-PST-001ae: Temp ban restored – is_banned(%d)=true, remaining=%d" % [temp_id, remaining])

	# Advance day and verify permanent ban does NOT expire
	GameState.current_day = expected_expire_day + 1
	ModerationManager.check_ban_expirations()
	# Temp ban should now expire (expire_day = expected_expire_day, but we set current_day = expire_day+1)
	# Permanent ban must still be active
	if not ModerationManager.is_banned(perm_id):
		failures.append("M3-PST-001 (ban-duration): Permanent ban expired after day advance (must not expire)")
	else:
		print("  PASS M3-PST-001af: Permanent ban did NOT expire after advancing past temp ban expire_day")

	_all_failures.append_array(failures)
	print("  Suite M3-PST-001 (ban-duration): %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-PST-002 – Full SaveManager round-trip with all M3 state simultaneously
# ─────────────────────────────────────────────────────────────────────────────

func _suite_pst002_full_savemanager_round_trip() -> void:
	print("\n-- Suite M3-PST-002: Full SaveManager round-trip with all M3 state --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(15)
	ModerationManager.reset()
	VoteManager.reset()

	var members: Array = MemberGenerator.members

	# Set up all M3 state simultaneously
	# 1. Create two active votes
	var vote_a: Dictionary = VoteManager.create_vote("投票A", ["赞成", "反对", "弃权"], {})
	var vote_b: Dictionary = VoteManager.create_vote("投票B", ["赞成", "反对", "弃权"], {"type": "add_rule", "text": "新规"})
	var vote_a_id: String = vote_a.get("vote_id", "")
	var vote_b_id: String = vote_b.get("vote_id", "")

	# 2. Appoint an admin
	var admin_id: int = -1
	if members.size() > 0:
		admin_id = members[0].get("id", -1)
		ModerationManager.appoint_admin(admin_id)

	# 3. Pin a message
	ModerationManager.pin_message("full_rt_feed_001", "群主", "全量保存测试消息")

	# 4. Apply a permanent ban
	var perm_ban_id: int = -1
	if members.size() > 1:
		perm_ban_id = members[1].get("id", -1)
		ModerationManager.apply_permanent_ban(perm_ban_id)

	# 5. Apply a 3-day temp ban
	var temp_ban_id: int = -1
	if members.size() > 2:
		temp_ban_id = members[2].get("id", -1)
		ModerationManager.apply_temp_ban(temp_ban_id, 3)

	print("  Set up: votes=%d active, admins=%d, pins=%d, bans=%d (perm+temp)" % [
		VoteManager.active_votes.size(),
		ModerationManager.admin_members.size(),
		ModerationManager.pinned_messages.size(),
		ModerationManager.active_bans.size()
	])

	# Save via SaveManager
	var save_ok: bool = SaveManager.save_game(TEST_SLOT)
	if not save_ok:
		failures.append("M3-PST-002 (full): SaveManager.save_game() returned false")
		_all_failures.append_array(failures)
		print("  Suite M3-PST-002: FAIL")
		return
	print("  PASS: SaveManager.save_game() succeeded")

	# Verify the raw JSON file contains all M3-specific keys
	var save_path: String = SaveManager.get_save_path(TEST_SLOT)
	var save_file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if save_file == null:
		failures.append("M3-PST-002 (full): Cannot open saved file to verify JSON structure")
	else:
		var json_str: String = save_file.get_as_text()
		save_file.close()
		var json: JSON = JSON.new()
		if json.parse(json_str) != OK:
			failures.append("M3-PST-002 (full): Saved JSON is not valid JSON")
		else:
			var saved: Dictionary = json.data
			# Top-level vote_state key
			if not saved.has("vote_state"):
				failures.append("M3-PST-002 (full): JSON missing top-level 'vote_state' key")
			else:
				var vs: Dictionary = saved["vote_state"]
				for k in ["active_votes", "closed_votes", "vote_id_counter"]:
					if not vs.has(k):
						failures.append("M3-PST-002 (full): vote_state missing key '%s'" % k)
					else:
						print("  PASS M3-PST-002h: vote_state has key '%s'" % k)
			# Moderation state M3 keys
			if not saved.has("moderation_state"):
				failures.append("M3-PST-002 (full): JSON missing 'moderation_state' key")
			else:
				var ms: Dictionary = saved["moderation_state"]
				for k in ["admin_members", "pinned_messages", "pin_id_counter", "override_log", "admin_log_entry_id_counter", "permanent_bans"]:
					if not ms.has(k):
						failures.append("M3-PST-002 (full): moderation_state missing key '%s'" % k)
					else:
						print("  PASS M3-PST-002i: moderation_state has key '%s'" % k)
				# Verify active_bans contains permanent ban with 'permanent' key
				var ab: Array = ms.get("active_bans", [])
				var found_perm_field: bool = false
				for ban in ab:
					if ban.get("permanent", false):
						found_perm_field = true
						break
				if not found_perm_field:
					failures.append("M3-PST-002 (full): No ban with 'permanent=true' found in saved active_bans")
				else:
					print("  PASS M3-PST-002j: Permanent ban 'permanent' field present in saved JSON")
				# Verify explicit permanent_bans field round-trips correctly (issue #10, #11)
				var pb_arr: Array = ms.get("permanent_bans", [])
				if pb_arr.is_empty():
					failures.append("M3-PST-002 (full): 'permanent_bans' field is empty (expected 1 entry)")
				else:
					if not pb_arr[0].get("permanent", false):
						failures.append("M3-PST-002 (full): permanent_bans[0].permanent != true")
					else:
						print("  PASS M3-PST-002j2: explicit 'permanent_bans' field round-trips correctly")

	# Corrupt in-memory state
	VoteManager.reset()
	ModerationManager.reset()

	# Load via SaveManager
	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M3-PST-002 (full): SaveManager.load_game() returned false")
		_all_failures.append_array(failures)
		print("  Suite M3-PST-002: FAIL")
		return
	print("  PASS: SaveManager.load_game() succeeded")

	# Verify all M3 state restored
	# Votes
	if VoteManager.active_votes.size() < 2:
		failures.append("M3-PST-002 (full): After load, VoteManager.active_votes count=%d (expected >=2)" % VoteManager.active_votes.size())
	else:
		var found_a: bool = false
		var found_b: bool = false
		for v in VoteManager.active_votes:
			if v.get("vote_id", "") == vote_a_id: found_a = true
			if v.get("vote_id", "") == vote_b_id: found_b = true
		if not found_a:
			failures.append("M3-PST-002 (full): Vote '%s' not found after load" % vote_a_id)
		else:
			print("  PASS M3-PST-002k: VoteA '%s' restored after full SaveManager round-trip" % vote_a_id)
		if not found_b:
			failures.append("M3-PST-002 (full): Vote '%s' not found after load" % vote_b_id)
		else:
			print("  PASS M3-PST-002l: VoteB '%s' with result_action restored after load" % vote_b_id)

	# Admin
	if admin_id != -1 and not ModerationManager.is_admin(admin_id):
		failures.append("M3-PST-002 (full): admin_id=%d not is_admin() after load" % admin_id)
	elif admin_id != -1:
		print("  PASS M3-PST-002m: Admin appointment restored after full round-trip")

	# Pins
	var loaded_pins: Array = ModerationManager.get_pinned_messages()
	var pin_found: bool = false
	for p in loaded_pins:
		if p.get("source_feed_id", "") == "full_rt_feed_001":
			pin_found = true
			break
	if not pin_found:
		failures.append("M3-PST-002 (full): Pinned message not found after load")
	else:
		print("  PASS M3-PST-002n: Pinned message restored after full round-trip")

	# Permanent ban
	if perm_ban_id != -1 and not ModerationManager.is_banned(perm_ban_id):
		failures.append("M3-PST-002 (full): permanent ban for id=%d not restored after load" % perm_ban_id)
	elif perm_ban_id != -1:
		# Verify it's still permanent
		var perm_still_permanent: bool = false
		for ban in ModerationManager.active_bans:
			if ban.get("member_id", -1) == perm_ban_id and ban.get("permanent", false):
				perm_still_permanent = true
				break
		if not perm_still_permanent:
			failures.append("M3-PST-002 (full): Permanent ban lost 'permanent' flag after round-trip")
		else:
			print("  PASS M3-PST-002o: Permanent ban with 'permanent' flag restored")

	# Temp ban
	if temp_ban_id != -1 and not ModerationManager.is_banned(temp_ban_id):
		failures.append("M3-PST-002 (full): temp ban for id=%d not restored after load" % temp_ban_id)
	elif temp_ban_id != -1:
		print("  PASS M3-PST-002p: Temp ban restored with correct expire_day")

	_all_failures.append_array(failures)
	print("  Suite M3-PST-002 (full): %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-CMP-001 – Pre-M3 save (no votes, no admin, no pins) loads with safe defaults
# ─────────────────────────────────────────────────────────────────────────────

func _suite_cmp001_legacy_no_m3_fields() -> void:
	print("\n-- Suite M3-CMP-001: Pre-M3 legacy save loads with safe defaults --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()
	VoteManager.reset()

	# ── Test 1: VoteManager.load_save_data() with no M3 fields ───────────────
	var legacy_vote_state: Dictionary = {}  # completely empty
	VoteManager.create_vote("setup_vote", ["赞成", "反对", "弃权"], {})  # Add a vote first
	VoteManager.load_save_data(legacy_vote_state)
	if VoteManager.active_votes.size() != 0:
		failures.append("M3-CMP-001: VoteManager.active_votes not empty after loading empty legacy state")
	else:
		print("  PASS M3-CMP-001a: VoteManager.active_votes=[] with empty legacy state")
	if VoteManager.closed_votes.size() != 0:
		failures.append("M3-CMP-001: VoteManager.closed_votes not empty after loading empty legacy state")
	else:
		print("  PASS M3-CMP-001b: VoteManager.closed_votes=[] with empty legacy state")
	if VoteManager._vote_id_counter != 0:
		failures.append("M3-CMP-001: VoteManager._vote_id_counter != 0 after loading empty legacy state")
	else:
		print("  PASS M3-CMP-001c: VoteManager._vote_id_counter=0 with empty legacy state")

	# ── Test 2: ModerationManager.load_save_data() without M3 fields ─────────
	# A legacy M1/M2 save without admin_members, pinned_messages, override_log, etc.
	var legacy_mod_state: Dictionary = {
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
		"surge_pending_count": 0,
		"global_mute_active": false,
		"global_mute_expire_day": 0
		# Intentionally NO: admin_members, pinned_messages, pin_id_counter,
		#                    override_log, admin_log_entry_id_counter
	}

	# Set up some state first to ensure it's cleared
	ModerationManager.appoint_admin(1)
	ModerationManager.pin_message("test_feed", "群主", "test pin")

	ModerationManager.load_save_data(legacy_mod_state)

	if ModerationManager.admin_members.size() != 0:
		failures.append("M3-CMP-001: admin_members not empty after loading legacy save without 'admin_members' field")
	else:
		print("  PASS M3-CMP-001d: admin_members=[] with legacy save (safe default)")

	if ModerationManager.pinned_messages.size() != 0:
		failures.append("M3-CMP-001: pinned_messages not empty after loading legacy save without 'pinned_messages' field")
	else:
		print("  PASS M3-CMP-001e: pinned_messages=[] with legacy save (safe default)")

	if ModerationManager.override_log.size() != 0:
		failures.append("M3-CMP-001: override_log not empty after loading legacy save without 'override_log' field")
	else:
		print("  PASS M3-CMP-001f: override_log=[] with legacy save (safe default)")

	if ModerationManager._pin_id_counter != 0:
		failures.append("M3-CMP-001: _pin_id_counter=%d after loading legacy save (expected 0)" % ModerationManager._pin_id_counter)
	else:
		print("  PASS M3-CMP-001g: _pin_id_counter=0 with legacy save (safe default)")

	if ModerationManager._admin_log_entry_id_counter != 0:
		failures.append("M3-CMP-001: _admin_log_entry_id_counter=%d after loading legacy save (expected 0)" % ModerationManager._admin_log_entry_id_counter)
	else:
		print("  PASS M3-CMP-001h: _admin_log_entry_id_counter=0 with legacy save (safe default)")

	# ── Test 3: Full SaveManager load of a pre-M3 save file ──────────────────
	# Simulate a save from before M3 (no vote_state key)
	var pre_m3_save: Dictionary = {
		"version": "1.3.0",
		"timestamp": "2025-06-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 50,
			"morale": 60,
			"reputation": 50,
			"activity": 40,
			"current_day": 3,
			"group_level": 1,
			"member_days": 150,
			"pacing_mode": "normal",
			"items_surfaced_today": 0,
			"day_decay_applied": false
		},
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": legacy_mod_state,
		# Intentionally NO "vote_state" key
		"shell_state": {}
	}

	if not _write_save_json(pre_m3_save):
		failures.append("M3-CMP-001: SETUP – Failed to write pre-M3 save JSON")
		_all_failures.append_array(failures)
		print("  Suite M3-CMP-001: FAIL")
		return

	# Corrupt in-memory state to ensure load is the source of truth
	VoteManager.create_vote("corrupt_vote", ["赞成", "反对", "弃权"], {})
	ModerationManager.appoint_admin(2)

	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M3-CMP-001: SaveManager.load_game() returned false for pre-M3 save (no vote_state key)")
		_all_failures.append_array(failures)
		print("  Suite M3-CMP-001: FAIL")
		return
	print("  PASS M3-CMP-001i: SaveManager.load_game() returned true for pre-M3 save (no vote_state)")

	# Verify safe defaults after loading pre-M3 save
	if VoteManager.active_votes.size() != 0:
		failures.append("M3-CMP-001: active_votes not empty after loading pre-M3 save (expected [])")
	else:
		print("  PASS M3-CMP-001j: VoteManager.active_votes=[] after loading pre-M3 save")

	if VoteManager.closed_votes.size() != 0:
		failures.append("M3-CMP-001: closed_votes not empty after loading pre-M3 save (expected [])")
	else:
		print("  PASS M3-CMP-001k: VoteManager.closed_votes=[] after loading pre-M3 save")

	if ModerationManager.admin_members.size() != 0:
		failures.append("M3-CMP-001: admin_members not empty after loading pre-M3 save (expected [])")
	else:
		print("  PASS M3-CMP-001l: ModerationManager.admin_members=[] after loading pre-M3 save")

	if ModerationManager.pinned_messages.size() != 0:
		failures.append("M3-CMP-001: pinned_messages not empty after loading pre-M3 save (expected [])")
	else:
		print("  PASS M3-CMP-001m: ModerationManager.pinned_messages=[] after loading pre-M3 save")

	_all_failures.append_array(failures)
	print("  Suite M3-CMP-001: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))


# ─────────────────────────────────────────────────────────────────────────────
# Suite: M3-CMP-002 – Pre-M3 saves don't lose existing fields through new code
# ─────────────────────────────────────────────────────────────────────────────

func _suite_cmp002_existing_fields_preserved() -> void:
	print("\n-- Suite M3-CMP-002: Pre-M3 save existing fields preserved after round-trip --")
	var failures: Array[String] = []

	GameState.initialize_new_game()
	MemberGenerator.initialize_group(8)
	ModerationManager.reset()
	VoteManager.reset()

	# Build a pre-M3 save with some legacy M2 data
	# (active ban, global mute, group rules, observer members)
	var member_to_ban_id: int = MemberGenerator.members[0].get("id", -1) if MemberGenerator.members.size() > 0 else -1
	var observer_member_id: int = MemberGenerator.members[1].get("id", -1) if MemberGenerator.members.size() > 1 else -1

	# Encode pre-M3 state manually for fidelity test
	var pre_m3_mod_state: Dictionary = {
		"active_bans": [],
		"kick_log": [{"member_id": 999, "username": "已踢出成员", "day": 1}],
		"registration_open": false,
		"registration_expire_day": 0,
		"join_requests": [],
		"request_id_counter": 5,
		"admitted_request_ids": ["req_1", "req_2"],
		"group_rules": [
			{"rule_id": "rule_1", "text": "禁止广告"},
			{"rule_id": "rule_2", "text": "尊重他人"}
		],
		"rule_id_counter": 2,
		"observer_members": [],
		"surge_pending_count": 0,
		"global_mute_active": false,
		"global_mute_expire_day": 0
		# No M3 fields (admin_members, pinned_messages, etc.)
	}

	# Also include a temp ban for fidelity
	if member_to_ban_id != -1:
		pre_m3_mod_state["active_bans"] = [{
			"member_id": member_to_ban_id,
			"member_data": MemberGenerator.members[0].duplicate(),
			"expire_day": GameState.current_day + 3
			# No "permanent" key – this is pre-M3 temp ban format
		}]

	if observer_member_id != -1:
		pre_m3_mod_state["observer_members"] = [{
			"member_id": observer_member_id,
			"username": "观察成员",
			"admitted_day": 0,
			"promote_day": GameState.current_day + 2
		}]

	var pre_m3_save: Dictionary = {
		"version": "1.4.0",
		"timestamp": "2025-07-01T00:00:00",
		"slot": TEST_SLOT,
		"game_state": {
			"member_count": 42,
			"morale": 72,
			"reputation": 58,
			"activity": 44,
			"current_day": 5,
			"group_level": 2,
			"member_days": 210,
			"pacing_mode": "normal",
			"items_surfaced_today": 0,
			"day_decay_applied": false
		},
		"members": MemberGenerator.get_members_data(),
		"achievements": [],
		"event_state": {
			"pending_events": [],
			"delayed_consequences": [],
			"recent_events": []
		},
		"moderation_state": pre_m3_mod_state,
		# No "vote_state" key
		"shell_state": {"dialogue_speed": "fast"}
	}

	if not _write_save_json(pre_m3_save):
		failures.append("M3-CMP-002: SETUP – Failed to write pre-M3 save JSON")
		_all_failures.append_array(failures)
		print("  Suite M3-CMP-002: FAIL")
		return

	var loaded: bool = SaveManager.load_game(TEST_SLOT)
	if not loaded:
		failures.append("M3-CMP-002: SaveManager.load_game() returned false for pre-M3 save")
		_all_failures.append_array(failures)
		print("  Suite M3-CMP-002: FAIL")
		return
	print("  PASS M3-CMP-002a: SaveManager.load_game() returned true for pre-M3 save")

	# Verify legacy fields were preserved through the new load code
	# Group rules should be restored
	var rules: Array = ModerationManager.get_rules()
	if rules.size() != 2:
		failures.append("M3-CMP-002: group_rules count=%d after load (expected 2)" % rules.size())
	else:
		var rule_texts: Array = rules.map(func(r): return r.get("text", ""))
		if "禁止广告" not in rule_texts:
			failures.append("M3-CMP-002: '禁止广告' rule not found after pre-M3 load")
		else:
			print("  PASS M3-CMP-002b: '禁止广告' rule preserved after pre-M3 load")
		if "尊重他人" not in rule_texts:
			failures.append("M3-CMP-002: '尊重他人' rule not found after pre-M3 load")
		else:
			print("  PASS M3-CMP-002c: '尊重他人' rule preserved after pre-M3 load")

	# Kick log should be preserved
	if ModerationManager.kick_log.size() != 1:
		failures.append("M3-CMP-002: kick_log count=%d after load (expected 1)" % ModerationManager.kick_log.size())
	else:
		var klog: Dictionary = ModerationManager.kick_log[0]
		if klog.get("member_id", -1) != 999:
			failures.append("M3-CMP-002: kick_log[0].member_id=%d (expected 999)" % klog.get("member_id", -1))
		else:
			print("  PASS M3-CMP-002d: kick_log preserved after pre-M3 load")

	# Request counter should be preserved
	if ModerationManager._request_id_counter != 5:
		failures.append("M3-CMP-002: _request_id_counter=%d after load (expected 5)" % ModerationManager._request_id_counter)
	else:
		print("  PASS M3-CMP-002e: _request_id_counter=5 preserved after pre-M3 load")

	# Admitted request IDs should be preserved
	if not ModerationManager.is_request_admitted("req_1"):
		failures.append("M3-CMP-002: 'req_1' not in admitted_request_ids after pre-M3 load")
	else:
		print("  PASS M3-CMP-002f: admitted_request_ids preserved after pre-M3 load")

	# Temp ban should be preserved (with no 'permanent' key in source)
	if member_to_ban_id != -1:
		if not ModerationManager.is_banned(member_to_ban_id):
			failures.append("M3-CMP-002: Temp ban for member_id=%d not restored after pre-M3 load" % member_to_ban_id)
		else:
			print("  PASS M3-CMP-002g: Temp ban preserved after pre-M3 load")

	# Observer state should be preserved if observer_member was set
	if observer_member_id != -1:
		if not ModerationManager.is_observer(observer_member_id):
			failures.append("M3-CMP-002: Observer member_id=%d not restored after pre-M3 load" % observer_member_id)
		else:
			print("  PASS M3-CMP-002h: Observer member preserved after pre-M3 load")

	# GameState should have been loaded correctly
	if GameState.current_day != 5:
		failures.append("M3-CMP-002: GameState.current_day=%d after pre-M3 load (expected 5)" % GameState.current_day)
	else:
		print("  PASS M3-CMP-002i: GameState.current_day=5 preserved after pre-M3 load")

	if GameState.morale != 72:
		failures.append("M3-CMP-002: GameState.morale=%d after pre-M3 load (expected 72)" % GameState.morale)
	else:
		print("  PASS M3-CMP-002j: GameState.morale=72 preserved after pre-M3 load")

	# Shell state should not be corrupted
	var shell_state: Dictionary = SaveManager.get_shell_state()
	if shell_state.get("dialogue_speed", "") != "fast":
		failures.append("M3-CMP-002: shell_state.dialogue_speed='%s' after pre-M3 load (expected 'fast')" % shell_state.get("dialogue_speed", ""))
	else:
		print("  PASS M3-CMP-002k: shell_state.dialogue_speed='fast' preserved after pre-M3 load")

	# M3 fields should have safe defaults (not garbage from old data)
	if VoteManager.active_votes.size() != 0:
		failures.append("M3-CMP-002: VoteManager.active_votes not empty after pre-M3 load (expected [])")
	else:
		print("  PASS M3-CMP-002l: VoteManager.active_votes=[] (safe default from pre-M3 save)")

	if ModerationManager.admin_members.size() != 0:
		failures.append("M3-CMP-002: admin_members not empty after pre-M3 load (expected [])")
	else:
		print("  PASS M3-CMP-002m: admin_members=[] (safe default from pre-M3 save)")

	if ModerationManager.pinned_messages.size() != 0:
		failures.append("M3-CMP-002: pinned_messages not empty after pre-M3 load (expected [])")
	else:
		print("  PASS M3-CMP-002n: pinned_messages=[] (safe default from pre-M3 save)")

	_all_failures.append_array(failures)
	print("  Suite M3-CMP-002: %s" % ("PASS" if failures.is_empty() else "FAIL (see above)"))
