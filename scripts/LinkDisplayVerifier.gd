extends Node

## LinkDisplayVerifier – headless verifier for m2-member-links feature.
##
## Validates:
##   M2-LNK-001: Feed can display URL-style text posted by members;
##               link-content events reference these displayed links.
##   M2-LNK-002: Link-type feed entries are visually distinct from normal chat
##               bubbles (URL formatting, link icon).
##
## Strategy:
##   1. Verify that ContentProvider loads dialogue data containing URLs for
##      link-content events (troll_link, viral_post, knowledge_sharing).
##   2. Load Game.tscn (real production path) and inject synthetic link-type
##      feed entries with URL text. Verify:
##      a. The feed entry is created with has_link=true.
##      b. The rendered bubble contains a LinkIcon node (🔗 indicator).
##      c. Normal chat bubbles (no URL) do NOT have the LinkIcon node.
##   3. Verify that Game._text_contains_url() correctly detects URL patterns.

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== LinkDisplayVerifier ===")
	var failures: Array[String] = []

	# ── Initialize fresh state ─────────────────────────────────────────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	ModerationManager.reset()

	# Load Game.tscn (real production path)
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		failures.append("SETUP: Could not load Game.tscn")
		_report(failures)
		return

	var game: Control = game_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Test 1: ContentProvider has URL-containing dialogue data ──────────
	print("\n-- Test 1: ContentProvider loads URL-containing dialogue entries --")
	_test_content_provider_has_link_dialogues(failures)

	# ── Test 2: _text_contains_url detects URL patterns ───────────────────
	print("\n-- Test 2: _text_contains_url detects URLs correctly --")
	_test_url_detection(failures, game)

	# ── Test 3: Feed entries with URLs have has_link flag set ─────────────
	print("\n-- Test 3: Feed entries with URL text have has_link flag --")
	await _test_feed_entry_has_link_flag(failures, game)

	# ── Test 4: Link bubbles render with LinkIcon node ────────────────────
	print("\n-- Test 4: Rendered link bubbles contain LinkIcon node --")
	await _test_link_bubble_has_link_icon(failures, game)

	# ── Test 5: Normal bubbles (no URL) do NOT have LinkIcon ─────────────
	print("\n-- Test 5: Normal chat bubbles do not have LinkIcon --")
	await _test_normal_bubble_no_link_icon(failures, game)

	# ── Test 6: troll_link event dialogue text contains a URL ─────────────
	print("\n-- Test 6: troll_link dialogue text contains a URL --")
	_test_troll_link_has_url(failures)

	_report(failures)


# ── Test helpers ──────────────────────────────────────────────────────────────

func _test_content_provider_has_link_dialogues(failures: Array[String]) -> void:
	# Check that at least one link-type event has URL in its dialogue text.
	var link_events: Array[String] = ["troll_link", "viral_post", "knowledge_sharing"]
	var found_url_count: int = 0
	for event_id in link_events:
		var dialogue: Dictionary = ContentProvider.get_dialogue(event_id)
		var turns: Array = dialogue.get("turns", [])
		for turn in turns:
			var text: String = turn.get("text", "")
			if "http://" in text or "https://" in text:
				found_url_count += 1
				print("  PASS: event '", event_id, "' has URL in dialogue text: ", text.substr(0, 60))
				break

	if found_url_count == 0:
		failures.append("M2-LNK-001: No link-type events have URL text in ContentProvider dialogues")
	else:
		print("  PASS: ", found_url_count, " link event(s) have URL text in dialogue")


func _test_url_detection(failures: Array[String], game: Control) -> void:
	# Test _text_contains_url static helper
	if not game.has_method("_text_contains_url"):
		failures.append("M2-LNK-002: Game._text_contains_url() method does not exist")
		return

	var cases: Array[Dictionary] = [
		{"text": "大家快看 http://example.com/link", "expected": true},
		{"text": "访问 https://secure.example.com/ 了解详情", "expected": true},
		{"text": "[http://suspicious.xyz/free]", "expected": true},
		{"text": "普通消息，没有链接", "expected": false},
		{"text": "这是正常的聊天内容", "expected": false},
		{"text": "", "expected": false},
	]

	var all_pass: bool = true
	for c in cases:
		var result: bool = game._text_contains_url(c["text"])
		if result != c["expected"]:
			failures.append("M2-LNK-002: _text_contains_url('%s') returned %s, expected %s" % [c["text"], str(result), str(c["expected"])])
			all_pass = false

	if all_pass:
		print("  PASS: _text_contains_url correctly detects URL patterns in all test cases")


func _test_feed_entry_has_link_flag(failures: Array[String], game: Control) -> void:
	# Inject a link-type event entry via Game's feed directly to test has_link flag.
	# We inject troll_link event which has URL in dialogue.

	# Build a fake event_data for troll_link
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	if members.is_empty():
		failures.append("SETUP: No members available for link flag test")
		return

	var member1: Dictionary = members[0]

	var event_data: Dictionary = {
		"id": "troll_link",
		"title": "可疑链接",
		"text": "可疑链接事件",
		"category": "moderation",
		"member1_id": member1.get("id", 1),
		"instance_id": "test_link_flag_001",
		"choices": [
			{"text": "删除链接", "outcomes": [{"stat": "reputation", "amount": 2}]},
			{"text": "忽略", "outcomes": [{"stat": "activity", "amount": -1}]}
		]
	}

	# Get dialogue from ContentProvider
	var dialogue: Dictionary = ContentProvider.get_dialogue("troll_link")
	var turns: Array = dialogue.get("turns", [])

	# Clear feed state for clean test
	var initial_count: int = game.feed_items.size()

	# Push via feed internals
	# Use game._push_feed_event directly (real production path)
	game._push_feed_event(event_data)
	await get_tree().process_frame

	# Find the newly added entry
	var new_entries: Array[Dictionary] = []
	for i in range(initial_count, game.feed_items.size()):
		new_entries.append(game.feed_items[i])

	if new_entries.is_empty():
		failures.append("M2-LNK-001: No new feed entries created when pushing troll_link event")
		return

	# Find any entry with has_link=true among the new entries
	var found_link_entry: bool = false
	for entry in new_entries:
		if entry.get("has_link", false):
			found_link_entry = true
			print("  PASS: troll_link feed entry has has_link=true, text: ", entry.get("text", "").substr(0, 60))
			break

	if not found_link_entry:
		# Check if the URL is even in the text
		var url_in_text: bool = false
		for entry in new_entries:
			var text: String = entry.get("text", "")
			if "http://" in text or "https://" in text:
				url_in_text = true
				failures.append("M2-LNK-001: troll_link feed entry has URL in text but has_link flag is false. Text: " + text.substr(0, 60))
				break
		if not url_in_text:
			failures.append("M2-LNK-001: troll_link feed entry neither has URL text nor has_link flag. Check ContentProvider dialogue data.")


func _test_link_bubble_has_link_icon(failures: Array[String], game: Control) -> void:
	# Directly inject a feed entry with has_link=true and verify rendered bubble
	# contains a node named "LinkIcon".

	# Clear feed items and rendered nodes for clean test.
	# Must wait for all pending queue_free + active coroutines to complete
	# before adding new entries, to avoid node name conflicts with Godot's
	# auto-rename behavior when duplicate names exist.
	game.feed_items.clear()
	for child in game.feed_list.get_children():
		child.queue_free()
	# Wait several frames to ensure all pending coroutines and queue_free operations complete
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# Manually add a link-type feed entry
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var member1: Dictionary = members[0] if members.size() > 0 else {}

	var link_entry: Dictionary = {
		"id": "test_link_render_001",
		"type": "event",
		"presentation": "bubble",
		"text": "大家快看这个链接！https://example.com/viral-content",
		"username": member1.get("username", "测试用户"),
		"avatar_seed": member1.get("avatar_seed", 12345),
		"actionable": false,
		"resolved": false,
		"has_link": true
	}
	game.feed_items.append(link_entry)

	# Now render the feed (feed_list should be empty, so no name conflicts)
	game._render_feed()
	await get_tree().process_frame
	await get_tree().process_frame

	# Check rendered bubble nodes
	var bubble_rows: Array = []
	var total_children: int = game.feed_list.get_child_count()
	print("  DEBUG: feed_list has ", total_children, " child(ren) after render")
	for child in game.feed_list.get_children():
		if not child.is_queued_for_deletion():
			bubble_rows.append(child)

	if bubble_rows.is_empty():
		failures.append("M2-LNK-002: No bubble row nodes found in feed_list after rendering link entry")
		return

	# Find LinkIcon in the bubble tree
	var link_icon_found: bool = false
	for row in bubble_rows:
		var icon: Node = _find_node_by_name(row, "LinkIcon")
		if icon != null:
			link_icon_found = true
			print("  PASS: Link bubble contains LinkIcon node as expected (row: ", row.name, ")")
			break

	if not link_icon_found:
		failures.append("M2-LNK-002: Link-type bubble does NOT contain a 'LinkIcon' node — visual distinction missing")


func _test_normal_bubble_no_link_icon(failures: Array[String], game: Control) -> void:
	# Clear feed items and rendered nodes for clean test
	game.feed_items.clear()
	for child in game.feed_list.get_children():
		child.queue_free()
	# Wait for queue_free to complete and pending coroutines to finish
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# Manually add a normal (non-link) feed entry
	var members: Array[Dictionary] = MemberGenerator.get_members_data()
	var member1: Dictionary = members[0] if members.size() > 0 else {}

	var normal_entry: Dictionary = {
		"id": "test_normal_render_001",
		"type": "event",
		"presentation": "bubble",
		"text": "大家好！我是新来的，很高兴认识大家！",
		"username": member1.get("username", "测试用户"),
		"avatar_seed": member1.get("avatar_seed", 12345),
		"actionable": false,
		"resolved": false,
		"has_link": false
	}
	game.feed_items.append(normal_entry)

	# Render the feed
	game._render_feed()
	await get_tree().process_frame
	await get_tree().process_frame

	# Check rendered bubble nodes (exclude nodes queued for deletion)
	var bubble_rows: Array = []
	var total_n: int = game.feed_list.get_child_count()
	print("  DEBUG: feed_list has ", total_n, " child(ren) after normal render")
	for child in game.feed_list.get_children():
		if not child.is_queued_for_deletion():
			bubble_rows.append(child)

	if bubble_rows.is_empty():
		failures.append("SETUP: No bubble row nodes found for normal bubble test")
		return

	# Verify NO LinkIcon in the bubble tree
	var link_icon_found: bool = false
	for row in bubble_rows:
		var icon: Node = _find_node_by_name(row, "LinkIcon")
		if icon != null:
			link_icon_found = true
			break

	if link_icon_found:
		failures.append("M2-LNK-002: Normal chat bubble (no URL) has LinkIcon node — should be absent for non-link messages")
	else:
		print("  PASS: Normal chat bubble has no LinkIcon node (correct)")


func _test_troll_link_has_url(failures: Array[String]) -> void:
	# Verify the troll_link dialogue from ContentProvider contains a URL
	var dialogue: Dictionary = ContentProvider.get_dialogue("troll_link")
	var turns: Array = dialogue.get("turns", [])
	if turns.is_empty():
		failures.append("M2-LNK-001: troll_link has no dialogue turns in ContentProvider")
		return

	var has_url: bool = false
	for turn in turns:
		var text: String = turn.get("text", "")
		if "http://" in text or "https://" in text:
			has_url = true
			print("  PASS: troll_link dialogue contains URL: ", text.substr(0, 80))
			break

	if not has_url:
		failures.append("M2-LNK-001: troll_link dialogue does not contain a URL in any turn text")


# ── Utility ───────────────────────────────────────────────────────────────────

## Recursively find a node by name in a subtree.
func _find_node_by_name(root: Node, target_name: String) -> Node:
	if root.name == target_name:
		return root
	for child in root.get_children():
		var found: Node = _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null


func _report(failures: Array[String]) -> void:
	if failures.is_empty():
		print("\n[PASS] LinkDisplayVerifier: all assertions passed.")
	else:
		print("\n[FAIL] LinkDisplayVerifier: ", failures.size(), " assertion(s) failed:")
		for f in failures:
			print("  FAIL: ", f)
	get_tree().quit(0 if failures.is_empty() else 1)
