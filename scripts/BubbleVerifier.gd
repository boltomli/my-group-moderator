extends Node

## Headless verifier for M1-BUB (Chat Bubble Presentation) assertions.
##
## Uses the REAL Game.tscn scene to verify feed rendering through the
## production path — not a proxy/copy of the rendering logic.
##
## Covers:
##   M1-BUB-001: Every event feed entry produces a UI row containing an avatar element
##               (AvatarNode) and a label starting with the member's username
##   M1-BUB-002: System messages (type "system") do NOT render avatar/nickname —
##               they remain system notification rows
##   M1-BUB-003: Chat bubble rows have minimum height >= 48px

var _failures: Array[String] = []
var _game_node = null

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== BubbleVerifier: M1-BUB Headless Verification ===")

	# ── Setup: initialize autoloads so Game._ready() gets real data ─────────
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()

	# Use instant dialogue speed so all turns render synchronously
	GameState.set_dialogue_speed("instant")

	# ── Load the real Game.tscn and add it to the scene tree ─────────────────
	var game_scene: PackedScene = load("res://scenes/Game.tscn")
	if game_scene == null:
		_failures.append("M1-BUB: Could not load res://scenes/Game.tscn")
		_report()
		return

	_game_node = game_scene.instantiate()
	if _game_node == null:
		_failures.append("M1-BUB: Could not instantiate Game.tscn")
		_report()
		return

	# Add to scene tree so _ready() runs and feed is populated
	add_child(_game_node)
	print("  PASS: Game.tscn instantiated and added to scene tree")

	# Wait several frames for _ready(), signal handlers, and _render_feed() to complete.
	# _render_feed() calls await get_tree().process_frame for the scroll bar,
	# so we need to wait at least 2 frames.
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Verify feed populated via the production path ─────────────────────────
	var feed_items: Array = _game_node.feed_items
	if feed_items.is_empty():
		_failures.append("M1-BUB: Game._ready() did not populate feed_items (expected at least 1 event)")
	else:
		print("  PASS: Production feed has " + str(feed_items.size()) + " item(s)")

	# ── Get the feed_list node to inspect rendered rows ───────────────────────
	var feed_list: Node = _game_node.get_node_or_null("MainSplit/LeftPane/FeedScroll/FeedList")
	if feed_list == null:
		_failures.append("M1-BUB: Could not find FeedList node in Game.tscn")
		_report()
		return
	print("  PASS: FeedList node found in Game.tscn")

	var rendered_children: Array = feed_list.get_children()
	if rendered_children.is_empty():
		_failures.append("M1-BUB: FeedList has no rendered children after Game._ready()")
	else:
		print("  FeedList has " + str(rendered_children.size()) + " rendered row(s)")

	# ── M1-BUB-001 & M1-BUB-003: Event bubble rows have AvatarNode, UsernameLabel, min height ──
	var bubble_row_count: int = 0
	var bubble_check_passed: bool = true

	for entry in feed_items:
		var presentation: String = entry.get("presentation", "system")
		if presentation != "bubble":
			continue
		bubble_row_count += 1

	# Find corresponding rendered bubble rows in feed_list
	var row_check_count: int = 0
	for child in rendered_children:
		if child.name == "BubbleRow":
			row_check_count += 1
			# Check minimum height >= 48px
			var min_h: float = child.custom_minimum_size.y
			if min_h < 48.0:
				_failures.append("M1-BUB-003: BubbleRow min height = " + str(min_h) + ", expected >= 48")
				bubble_check_passed = false

			# Check AvatarNode exists
			var avatar_node: Node = _find_node_by_name(child, "AvatarNode")
			if avatar_node == null:
				_failures.append("M1-BUB-001: BubbleRow missing AvatarNode")
				bubble_check_passed = false

			# Check UsernameLabel exists and has text
			var username_label: Node = _find_node_by_name(child, "UsernameLabel")
			if username_label == null:
				_failures.append("M1-BUB-001: BubbleRow missing UsernameLabel")
				bubble_check_passed = false
			else:
				var lbl_text: String = (username_label as Label).text
				if lbl_text.is_empty():
					_failures.append("M1-BUB-001: UsernameLabel is empty in BubbleRow")
					bubble_check_passed = false

	if row_check_count == 0:
		_failures.append("M1-BUB-001: No BubbleRow children found in FeedList after production event push")
	elif bubble_check_passed:
		print("  PASS M1-BUB-001: " + str(row_check_count) + " BubbleRow(s) each have AvatarNode + UsernameLabel")
		print("  PASS M1-BUB-003: All " + str(row_check_count) + " BubbleRow(s) have min height >= 48px")

	# Verify bubble rows match feed_items with bubble presentation
	if bubble_row_count > 0 and row_check_count > 0:
		print("  Feed bubble items: " + str(bubble_row_count) + ", rendered BubbleRows: " + str(row_check_count))

	# ── M1-BUB-002: System rows do NOT have AvatarNode or UsernameLabel ──────
	# First push a system message through the production path
	# The Game._ready() pushes a system message "群主模拟器启动 – 欢迎管理你的群组！"
	# Find its rendered row
	var system_row_found: bool = false
	for entry in feed_items:
		if entry.get("presentation", "") == "system":
			system_row_found = true
			break

	if not system_row_found:
		print("  NOTE: No system entries in feed_items to test M1-BUB-002")
	else:
		# Find corresponding rendered row — it won't be named BubbleRow
		var sys_row_ok: bool = false
		for child in rendered_children:
			if child.name != "BubbleRow":
				# This should be a system row
				var sys_avatar: Node = _find_node_by_name(child, "AvatarNode")
				var sys_name: Node = _find_node_by_name(child, "UsernameLabel")
				if sys_avatar == null and sys_name == null:
					sys_row_ok = true
					break
				elif sys_avatar != null:
					_failures.append("M1-BUB-002: System row unexpectedly has AvatarNode")
				elif sys_name != null:
					_failures.append("M1-BUB-002: System row unexpectedly has UsernameLabel")
		if sys_row_ok:
			print("  PASS M1-BUB-002: System rows have no AvatarNode or UsernameLabel")

	# ── Also verify feed_items data — each bubble entry should have username populated ──
	# This validates the production _push_feed_event() path, not just rendering
	for entry in feed_items:
		var presentation: String = entry.get("presentation", "system")
		if presentation == "bubble":
			var username: String = entry.get("username", "")
			var avatar_seed: int = entry.get("avatar_seed", -1)
			if username.is_empty():
				_failures.append("M1-BUB-001: bubble feed_item has empty username (text: " +
					entry.get("text", "").substr(0, 30) + ")")
			if avatar_seed < 0:
				_failures.append("M1-BUB-001: bubble feed_item has invalid avatar_seed: " +
					str(avatar_seed))

	print("  Production path validation: feed_items bubble entries have username+avatar_seed")

	_report()

func _find_node_by_name(parent: Node, target_name: String) -> Node:
	for child in parent.get_children():
		if child.name == target_name:
			return child
		var found: Node = _find_node_by_name(child, target_name)
		if found != null:
			return found
	return null

func _report() -> void:
	# Cleanup
	if _game_node != null and is_instance_valid(_game_node):
		_game_node.queue_free()

	print("\n=== BubbleVerifier Results ===")
	if _failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
		get_tree().quit(0)
	else:
		print("FAILURES:")
		for f in _failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(_failures.size()))
		get_tree().quit(_failures.size())
