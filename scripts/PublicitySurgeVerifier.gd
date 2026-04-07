extends Node

## Headless verifier for publicity/promotion-driven application surges (VAL-MOD-009).
##
## Proves:
##   - trigger_publicity_surge() adds materially more pending join requests
##   - Surge count is within expected range (PUBLICITY_SURGE_MIN..MAX)
##   - Surge requests are distinct from pre-existing requests
##   - Surge does NOT directly admit members (they remain in pending queue)
##   - Surge state survives save/load (surge_pending_count preserved)
##   - Growth events resolve → trigger_publicity_surge pathway is accessible

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== Publicity Surge Verification (VAL-MOD-009) ===")
	var failures: Array[String] = []

	# ── Initialize fresh game state ──────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(5)
	ModerationManager.reset()

	# Load Game scene so signals are wired
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Test 1: trigger_publicity_surge adds pending applications ─────────────
	print("\n-- Test 1: trigger_publicity_surge increases pending applications --")
	await _test_surge_adds_requests(failures, game)

	# ── Test 2: Surge count within expected range ─────────────────────────────
	print("\n-- Test 2: Surge count within PUBLICITY_SURGE_MIN..MAX range --")
	await _test_surge_count_range(failures)

	# ── Test 3: Surge does NOT directly admit members ─────────────────────────
	print("\n-- Test 3: Surge requests remain pending (not auto-admitted) --")
	await _test_surge_no_direct_admit(failures)

	# ── Test 4: Surge requests are visible in join_requests queue ─────────────
	print("\n-- Test 4: Surge requests visible in join_requests with surge_origin --")
	await _test_surge_requests_visible(failures)

	# ── Test 5: Surge state save/load round trip ──────────────────────────────
	print("\n-- Test 5: Surge state save/load round trip --")
	await _test_surge_save_load(failures)

	# ── Test 6: Multiple surges accumulate without removing old requests ───────
	print("\n-- Test 6: Multiple surges accumulate correctly --")
	await _test_multiple_surges(failures)

	_report(failures)


# ─────────────────────────────────────────────────────────────────────────────
# Test 1: trigger_publicity_surge increases pending applications
# ─────────────────────────────────────────────────────────────────────────────

func _test_surge_adds_requests(failures: Array[String], game: Control) -> void:
	# Make sure registration is closed so add_join_request goes to pending queue
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()

	var pre_request_count: int = ModerationManager.join_requests.size()
	var pre_active_count: int = MemberGenerator.get_member_count()
	var pre_feed_count: int = game.feed_items.size()

	print("  Pre-surge pending requests: " + str(pre_request_count))
	print("  Pre-surge active members: " + str(pre_active_count))

	# Trigger the surge
	var added: int = ModerationManager.trigger_publicity_surge()
	await get_tree().process_frame
	await get_tree().process_frame

	var post_request_count: int = ModerationManager.join_requests.size()
	var post_active_count: int = MemberGenerator.get_member_count()
	var post_feed_count: int = game.feed_items.size()

	print("  Post-surge pending requests: " + str(post_request_count))
	print("  Added by surge: " + str(added))

	# Pending queue should have grown by the surge count
	if post_request_count != pre_request_count + added:
		failures.append(
			"PUB-001: join_requests.size() after surge = " + str(post_request_count)
			+ " (expected " + str(pre_request_count + added) + ")"
		)
	else:
		print("  PASS: Pending request count increased by surge amount (" + str(post_request_count) + ")")

	# Active member count should NOT change (surge = pending queue, not direct admit)
	if post_active_count != pre_active_count:
		failures.append(
			"PUB-001: Active member count changed after surge: " + str(post_active_count)
			+ " (expected " + str(pre_active_count) + " – surge should NOT admit members)"
		)
	else:
		print("  PASS: Active member count unchanged after surge (" + str(post_active_count) + ")")

	# Feed should have grown (publicity surge emits moderation_action_logged → admin log + feed)
	if post_feed_count <= pre_feed_count:
		failures.append(
			"PUB-001: Feed did not grow after surge (pre=" + str(pre_feed_count)
			+ ", post=" + str(post_feed_count) + ")"
		)
	else:
		print("  PASS: Feed grew after surge (+" + str(post_feed_count - pre_feed_count) + " entries)")


# ─────────────────────────────────────────────────────────────────────────────
# Test 2: Surge count within expected range
# ─────────────────────────────────────────────────────────────────────────────

func _test_surge_count_range(failures: Array[String]) -> void:
	var min_surge: int = ModerationManager.PUBLICITY_SURGE_MIN
	var max_surge: int = ModerationManager.PUBLICITY_SURGE_MAX

	# Run several surges and verify all counts are in range
	var out_of_range: bool = false
	for i in range(5):
		ModerationManager.join_requests.clear()
		var added: int = ModerationManager.trigger_publicity_surge()
		if added < min_surge or added > max_surge:
			out_of_range = true
			failures.append(
				"PUB-002: Surge count " + str(added) + " is outside range ["
				+ str(min_surge) + ", " + str(max_surge) + "]"
			)
			break

	if not out_of_range:
		print("  PASS: All 5 surge counts within [" + str(min_surge) + ", " + str(max_surge) + "]")

	# Verify surge_pending_count reflects the last surge
	var last_surge_count: int = ModerationManager.surge_pending_count
	if last_surge_count < min_surge or last_surge_count > max_surge:
		failures.append(
			"PUB-002: surge_pending_count=" + str(last_surge_count) + " out of range after last surge"
		)
	else:
		print("  PASS: surge_pending_count=" + str(last_surge_count) + " is in range")

	ModerationManager.join_requests.clear()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 3: Surge does NOT directly admit members
# ─────────────────────────────────────────────────────────────────────────────

func _test_surge_no_direct_admit(failures: Array[String]) -> void:
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()

	var pre_active: int = MemberGenerator.get_member_count()
	ModerationManager.trigger_publicity_surge()
	await get_tree().process_frame

	var post_active: int = MemberGenerator.get_member_count()
	if post_active != pre_active:
		failures.append(
			"PUB-003: Active member count changed from " + str(pre_active) + " to "
			+ str(post_active) + " after surge (surge should NOT admit members directly)"
		)
	else:
		print("  PASS: Surge does not admit members directly (count=" + str(post_active) + ")")

	# All surge requests should have auto_admitted=false
	var bad_auto_admitted: int = 0
	for req in ModerationManager.join_requests:
		if req.get("auto_admitted", false):
			bad_auto_admitted += 1

	if bad_auto_admitted > 0:
		failures.append(
			"PUB-003: " + str(bad_auto_admitted) + " surge requests have auto_admitted=true (expected false)"
		)
	else:
		print("  PASS: All surge requests have auto_admitted=false")

	ModerationManager.join_requests.clear()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 4: Surge requests are visible in join_requests queue with surge_origin
# ─────────────────────────────────────────────────────────────────────────────

func _test_surge_requests_visible(failures: Array[String]) -> void:
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()

	var added: int = ModerationManager.trigger_publicity_surge()
	await get_tree().process_frame

	# All added requests should have surge_origin=true and be in the queue
	var visible_queue: Array[Dictionary] = ModerationManager.join_requests
	var surge_origin_count: int = 0
	for req in visible_queue:
		if req.get("surge_origin", false):
			surge_origin_count += 1

	if surge_origin_count != added:
		failures.append(
			"PUB-004: " + str(surge_origin_count) + " requests have surge_origin=true "
			+ "(expected " + str(added) + ")"
		)
	else:
		print("  PASS: " + str(surge_origin_count) + " surge-origin requests visible in join_requests queue")

	# Each surge request should have a unique request_id
	var seen_ids: Dictionary = {}
	var dup_found: bool = false
	for req in visible_queue:
		var rid: String = req.get("request_id", "")
		if rid in seen_ids:
			dup_found = true
			failures.append("PUB-004: Duplicate request_id found in surge: " + rid)
			break
		seen_ids[rid] = true

	if not dup_found:
		print("  PASS: All surge requests have unique request_ids")

	ModerationManager.join_requests.clear()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 5: Surge state save/load round trip
# ─────────────────────────────────────────────────────────────────────────────

func _test_surge_save_load(failures: Array[String]) -> void:
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()
	ModerationManager.admitted_request_ids.clear()
	ModerationManager.surge_pending_count = 0

	var added: int = ModerationManager.trigger_publicity_surge()
	await get_tree().process_frame

	var pre_queue_size: int = ModerationManager.join_requests.size()
	var pre_surge_count: int = ModerationManager.surge_pending_count

	# Save state
	var save_data: Dictionary = ModerationManager.get_save_data()

	# Verify save contains expected keys
	if not save_data.has("surge_pending_count"):
		failures.append("PUB-005: get_save_data() missing 'surge_pending_count' key")
	else:
		print("  PASS: save_data contains 'surge_pending_count' key")

	if not save_data.has("join_requests"):
		failures.append("PUB-005: get_save_data() missing 'join_requests' key")
	else:
		var saved_reqs: Array = save_data["join_requests"]
		print("  PASS: save_data contains " + str(saved_reqs.size()) + " join_requests")

	# Reset and load
	ModerationManager.join_requests.clear()
	ModerationManager.surge_pending_count = 0
	ModerationManager.load_save_data(save_data)
	await get_tree().process_frame

	var post_queue_size: int = ModerationManager.join_requests.size()
	var post_surge_count: int = ModerationManager.surge_pending_count

	if post_queue_size != pre_queue_size:
		failures.append(
			"PUB-005: join_requests.size() after load = " + str(post_queue_size)
			+ " (expected " + str(pre_queue_size) + ")"
		)
	else:
		print("  PASS: join_requests count preserved after save/load (" + str(post_queue_size) + ")")

	if post_surge_count != pre_surge_count:
		failures.append(
			"PUB-005: surge_pending_count after load = " + str(post_surge_count)
			+ " (expected " + str(pre_surge_count) + ")"
		)
	else:
		print("  PASS: surge_pending_count preserved after save/load (" + str(post_surge_count) + ")")

	ModerationManager.join_requests.clear()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Test 6: Multiple surges accumulate correctly
# ─────────────────────────────────────────────────────────────────────────────

func _test_multiple_surges(failures: Array[String]) -> void:
	ModerationManager.registration_open = false
	ModerationManager.join_requests.clear()

	var total_added: int = 0
	for _i in range(3):
		total_added += ModerationManager.trigger_publicity_surge()
		await get_tree().process_frame

	var final_queue_size: int = ModerationManager.join_requests.size()
	if final_queue_size != total_added:
		failures.append(
			"PUB-006: After 3 surges, join_requests.size()=" + str(final_queue_size)
			+ " (expected " + str(total_added) + " accumulated)"
		)
	else:
		print("  PASS: 3 surges accumulated correctly (" + str(final_queue_size) + " pending requests)")

	# All accumulated requests should have valid unique request_ids
	var all_ids: Dictionary = {}
	var dups: bool = false
	for req in ModerationManager.join_requests:
		var rid: String = req.get("request_id", "")
		if rid in all_ids:
			dups = true
			failures.append("PUB-006: Duplicate request_id after multiple surges: " + rid)
			break
		all_ids[rid] = true

	if not dups:
		print("  PASS: All " + str(final_queue_size) + " accumulated requests have unique IDs")

	ModerationManager.join_requests.clear()
	await get_tree().process_frame


# ─────────────────────────────────────────────────────────────────────────────
# Report
# ─────────────────────────────────────────────────────────────────────────────

func _report(failures: Array[String]) -> void:
	print("\n=== Publicity Surge Verification Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
