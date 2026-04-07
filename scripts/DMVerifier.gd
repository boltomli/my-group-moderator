extends Node

## DMVerifier – deterministic runtime check for admin/DM workflows.
##
## Validates VAL-DM-001 and VAL-DM-002:
##   VAL-DM-001: Opening a DM shows counterpart-specific context without
##               destroying surrounding shell state (unresolved counts, notifications).
##   VAL-DM-002: DM actions produce immediate visible outcomes (thread update,
##               notification, stat change, or resolution marker).

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== DMVerifier: Admin/DM Workflows ===")
	var failures: Array[String] = []

	# Initialize fresh game state
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	# Instantiate the Game scene to test DM node presence and state
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)

	# Wait one frame for _ready() to complete
	await get_tree().process_frame

	# ── VAL-ADMIN-001: Admin/DM pane nodes are present ───────────────────────
	var admin_pane = game.get_node_or_null("MainSplit/RightColumn/AdminPane")
	if admin_pane == null:
		failures.append("VAL-ADMIN-001: AdminPane not found in Game scene")
	else:
		print("  PASS: AdminPane present")

	var admin_title = game.get_node_or_null("MainSplit/RightColumn/AdminPane/AdminTitle")
	if admin_title == null:
		failures.append("VAL-ADMIN-001: AdminTitle not found")
	else:
		print("  PASS: AdminTitle present: '%s'" % admin_title.text)

	var dm_send_btn = game.get_node_or_null("MainSplit/RightColumn/AdminPane/AdminContent/DMInputRow/DMSendBtn")
	if dm_send_btn == null:
		failures.append("VAL-DM-001: DMSendBtn not found in AdminPane")
	else:
		print("  PASS: DMSendBtn present")

	var dm_input = game.get_node_or_null("MainSplit/RightColumn/AdminPane/AdminContent/DMInputRow/DMInput")
	if dm_input == null:
		failures.append("VAL-DM-001: DMInput not found in AdminPane")
	else:
		print("  PASS: DMInput present")

	var btn_open_dm = game.get_node_or_null("MainSplit/RightColumn/ParticipantPane/ModerationButtons/BtnOpenDM")
	if btn_open_dm == null:
		failures.append("VAL-DM-001: BtnOpenDM not found in ModerationButtons")
	else:
		print("  PASS: BtnOpenDM present (disabled=%s)" % btn_open_dm.disabled)

	var btn_encourage = game.get_node_or_null("MainSplit/RightColumn/AdminPane/AdminContent/DMActionsRow/BtnEncourage")
	if btn_encourage == null:
		failures.append("VAL-DM-002: BtnEncourage DM action not found")
	else:
		print("  PASS: BtnEncourage present")

	var btn_dm_close = game.get_node_or_null("MainSplit/RightColumn/AdminPane/AdminContent/DMActionsRow/BtnDMClose")
	if btn_dm_close == null:
		failures.append("VAL-DM-001: BtnDMClose not found")
	else:
		print("  PASS: BtnDMClose present")

	var dm_counterpart_label = game.get_node_or_null("MainSplit/RightColumn/AdminPane/AdminContent/DMCounterpartLabel")
	if dm_counterpart_label == null:
		failures.append("VAL-DM-001: DMCounterpartLabel not found")
	else:
		print("  PASS: DMCounterpartLabel present: '%s'" % dm_counterpart_label.text)

	# ── VAL-DM-001: Opening DM shows counterpart-specific context ────────────
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("VAL-DM-001: No members available to test DM context")
	else:
		var target_member: Dictionary = members[0]
		var target_id: int = target_member.get("id", -1)
		var target_name: String = target_member.get("username", "群友")

		# Record unresolved count BEFORE opening DM (shell state preservation check)
		var unresolved_before: int = game._count_unresolved()

		# Open DM context directly (simulating BtnOpenDM press after roster selection)
		game._open_dm_context(target_id)
		await get_tree().process_frame

		# Check that dm_active_member_id is set to the correct counterpart
		if game.dm_active_member_id != target_id:
			failures.append("VAL-DM-001: dm_active_member_id not set correctly. " +
				"expected=%d got=%d" % [target_id, game.dm_active_member_id])
		else:
			print("  PASS: dm_active_member_id set to target member (%d)" % target_id)

		# Check counterpart label shows the member's name
		if dm_counterpart_label != null:
			if not dm_counterpart_label.text.contains(target_name):
				failures.append("VAL-DM-001: DMCounterpartLabel does not show target name. " +
					"expected contains '%s', got '%s'" % [target_name, dm_counterpart_label.text])
			else:
				print("  PASS: DMCounterpartLabel shows counterpart '%s'" % target_name)

		# VAL-DM-001: Verify unresolved count unchanged (shell state preserved)
		var unresolved_after_open: int = game._count_unresolved()
		if unresolved_before != unresolved_after_open:
			failures.append("VAL-DM-001: unresolved count changed on DM open. " +
				"before=%d after=%d" % [unresolved_before, unresolved_after_open])
		else:
			print("  PASS: unresolved count unchanged after DM open (was %d, still %d)" % [unresolved_before, unresolved_after_open])

		# ── VAL-DM-002: DM actions produce immediate visible outcomes ─────────

		# Record state before DM actions
		var morale_before: int = GameState.morale
		var activity_before: int = GameState.activity
		var feed_count_before: int = game.feed_items.size()

		# Test 1: DM send creates thread entry (thread update outcome)
		game._append_dm_message("管理员", "测试私信内容")
		await get_tree().process_frame

		var thread_key: String = str(target_id)
		if not game.dm_threads.has(thread_key):
			failures.append("VAL-DM-002: dm_threads has no entry for counterpart after send")
		else:
			var thread: Array = game.dm_threads[thread_key]
			if thread.is_empty():
				failures.append("VAL-DM-002: thread is empty after sending a message")
			else:
				print("  PASS: thread entry created for counterpart (size=%d)" % thread.size())
				var first_msg: Dictionary = thread[0]
				if first_msg.get("sender", "") != "管理员":
					failures.append("VAL-DM-002: first thread message sender not '管理员', got '%s'" % first_msg.get("sender", ""))
				else:
					print("  PASS: first thread message is from admin")
				if first_msg.get("text", "") != "测试私信内容":
					failures.append("VAL-DM-002: thread message text mismatch, got '%s'" % first_msg.get("text", ""))
				else:
					print("  PASS: thread message text is correct")

		# Test 2: Encourage action produces visible stat changes + thread update
		game._on_dm_encourage_pressed()
		await get_tree().process_frame

		var morale_after: int = GameState.morale
		var activity_after: int = GameState.activity
		if morale_after <= morale_before:
			failures.append("VAL-DM-002: morale did not increase after encourage. " +
				"before=%d after=%d" % [morale_before, morale_after])
		else:
			print("  PASS: morale increased after encourage (%d → %d)" % [morale_before, morale_after])

		if activity_after <= activity_before:
			failures.append("VAL-DM-002: activity did not increase after encourage. " +
				"before=%d after=%d" % [activity_before, activity_after])
		else:
			print("  PASS: activity increased after encourage (%d → %d)" % [activity_before, activity_after])

		# Verify feed has new entries (visible feed outcome)
		var feed_count_after_actions: int = game.feed_items.size()
		if feed_count_after_actions <= feed_count_before:
			failures.append("VAL-DM-002: feed did not grow after DM encourage action. " +
				"before=%d after=%d" % [feed_count_before, feed_count_after_actions])
		else:
			print("  PASS: feed grew after DM actions (before=%d after=%d)" % [feed_count_before, feed_count_after_actions])

		# Thread should have more messages after encourage
		if game.dm_threads.has(thread_key):
			var thread_after: Array = game.dm_threads[thread_key]
			# After 1 _append_dm_message + 2 messages from encourage = 3 total
			if thread_after.size() < 3:
				failures.append("VAL-DM-002: thread size too small after encourage. " +
					"expected >=3, got %d" % thread_after.size())
			else:
				print("  PASS: thread has %d messages after send + encourage" % thread_after.size())

		# ── VAL-DM-001: Close DM and verify shell state still intact ─────────
		game._on_dm_close_pressed()
		await get_tree().process_frame

		if game.dm_active_member_id != -1:
			failures.append("VAL-DM-001: dm_active_member_id not cleared after close. " +
				"got %d" % game.dm_active_member_id)
		else:
			print("  PASS: dm_active_member_id cleared after DM close")

		# Unresolved count must still match what it was before DM was opened
		var unresolved_after_close: int = game._count_unresolved()
		if unresolved_before != unresolved_after_close:
			failures.append("VAL-DM-001: unresolved count changed by DM open+close cycle. " +
				"before=%d after_close=%d" % [unresolved_before, unresolved_after_close])
		else:
			print("  PASS: unresolved count stable through DM open+close (=%d)" % unresolved_before)

		# Thread history survives close (VAL-DM-003 territory but validates DM-001)
		if game.dm_threads.has(thread_key):
			print("  PASS: thread history preserved after DM close (size=%d)" % game.dm_threads[thread_key].size())
		else:
			failures.append("VAL-DM-001: thread history lost after DM close")

		# ── DM save data includes counterpart state ───────────────────────────
		var shell_save: Dictionary = game.get_shell_save_data()
		if not shell_save.has("dm_active_member_id"):
			failures.append("VAL-DM-001: dm_active_member_id not in shell_save_data")
		else:
			print("  PASS: dm_active_member_id present in shell_save_data (value=%d)" % shell_save["dm_active_member_id"])
		if not shell_save.has("dm_threads"):
			failures.append("VAL-DM-001: dm_threads not in shell_save_data")
		else:
			print("  PASS: dm_threads present in shell_save_data (keys=%s)" % str(shell_save["dm_threads"].keys()))

	# Clean up
	game.queue_free()
	await get_tree().process_frame

	# ── Final result ──────────────────────────────────────────────────────────
	print("=== DMVerifier DONE: %d failure(s) ===" % failures.size())
	for f in failures:
		push_error(f)
		print("  FAIL: " + f)

	if failures.is_empty():
		print("  ALL DM WORKFLOW CHECKS PASSED")
		get_tree().quit(0)
	else:
		get_tree().quit(1)
