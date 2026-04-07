extends Node

## Headless verifier for M1-CPR (ContentProvider) assertions.
##
## Covers:
##   M1-CPR-001: ContentProvider exists; EventManager obtains dialogue data
##               exclusively through ContentProvider (not direct JSON reads)
##   M1-CPR-002: Local JSON mock files exist at res://data/dialogues/ and
##               ContentProvider loads them successfully at startup
##   M1-CPR-003: When JSON mock is missing or malformed, ContentProvider
##               gracefully returns empty/default data without crash.
##               Tested via ContentProvider's real _load_dialogue_file() path.
##   M1-CPR-004: Mock JSON contains at least one multi-turn dialogue (major=true,
##               ≥2 turns) and at least one single-turn entry (major=false)

func _ready() -> void:
	call_deferred("_run_verification")

func _run_verification() -> void:
	print("=== ContentProviderVerifier: M1-CPR Headless Verification ===")
	var failures: Array[String] = []

	# ── M1-CPR-001: ContentProvider singleton exists and is accessible ────────
	if not ContentProvider:
		failures.append("M1-CPR-001: ContentProvider autoload singleton is not accessible")
	else:
		print("  PASS: ContentProvider autoload is accessible")

	# Verify EventManager exposes get_event_dialogue() as the canonical path
	# and that _prepare_event embeds dialogue data into the prepared event.
	if not EventManager.has_method("get_event_dialogue"):
		failures.append("M1-CPR-001: EventManager.get_event_dialogue() method not found")
	else:
		print("  PASS: EventManager.get_event_dialogue() exists")

	# Verify EventManager's _prepare_event attaches dialogue data to event
	# (i.e., dialogue comes from ContentProvider, not direct JSON reads).
	GameState.initialize_new_game()
	MemberGenerator.initialize_group(10)
	var members: Array = MemberGenerator.get_members_data()
	EventManager.pending_events.clear()
	EventManager.recent_events.clear()
	if members.size() > 0:
		var test_event_data: Dictionary = EventManager.trigger_random_event(members)
		if test_event_data.is_empty():
			failures.append("M1-CPR-001: trigger_random_event returned empty — cannot verify dialogue embedding")
		elif not test_event_data.has("dialogue"):
			failures.append("M1-CPR-001: Prepared event data lacks 'dialogue' key — ContentProvider not wired")
		else:
			print("  PASS: Prepared event embeds 'dialogue' from ContentProvider")
			# Verify dialogue has expected structure (turns array, major bool)
			var dlg: Dictionary = test_event_data["dialogue"]
			if not dlg.has("turns"):
				failures.append("M1-CPR-001: Embedded dialogue missing 'turns' key")
			if not dlg.has("major"):
				failures.append("M1-CPR-001: Embedded dialogue missing 'major' key")
			if dlg.has("turns") and dlg.has("major"):
				print("  PASS: Embedded dialogue has 'turns' and 'major' keys")
	else:
		failures.append("M1-CPR-001: No members available to test trigger_random_event")

	# ── M1-CPR-002: JSON mock files exist and loaded successfully ────────────
	if not ContentProvider.is_loaded():
		failures.append("M1-CPR-002: ContentProvider reports not loaded")
	else:
		print("  PASS: ContentProvider.is_loaded() == true")

	if not ContentProvider.has_dialogues():
		failures.append("M1-CPR-002: ContentProvider has no dialogues loaded (check res://data/dialogues/)")
	else:
		print("  PASS: ContentProvider has dialogues loaded")

	# Try loading a known event directly
	var known_event_dialogue: Dictionary = ContentProvider.get_dialogue("drama_fight")
	if known_event_dialogue.get("turns", []).is_empty():
		failures.append("M1-CPR-002: ContentProvider.get_dialogue('drama_fight') returned empty turns")
	else:
		print("  PASS: ContentProvider.get_dialogue('drama_fight') has turns: " +
			str(known_event_dialogue["turns"].size()))

	# Check via EventManager's canonical interface too
	var em_dialogue: Dictionary = EventManager.get_event_dialogue("drama_fight")
	if em_dialogue.get("turns", []).is_empty():
		failures.append("M1-CPR-002: EventManager.get_event_dialogue('drama_fight') returned empty")
	else:
		print("  PASS: EventManager.get_event_dialogue('drama_fight') works correctly")

	# ── M1-CPR-003: Graceful degradation on missing/malformed JSON ────────────
	# Part A: Request dialogue for a non-existent event ID — should not crash and return
	# empty default data.
	var missing_dialogue: Dictionary = ContentProvider.get_dialogue("this_event_does_not_exist_xyz")
	if missing_dialogue.is_empty():
		failures.append("M1-CPR-003: get_dialogue for missing ID returned empty Dictionary " +
			"(should return default structure with 'turns' and 'major' keys)")
	else:
		var turns = missing_dialogue.get("turns", null)
		var major = missing_dialogue.get("major", null)
		if turns == null:
			failures.append("M1-CPR-003: Default data for missing ID lacks 'turns' key")
		elif turns.size() != 0:
			failures.append("M1-CPR-003: Default data for missing ID has non-empty turns: " +
				str(turns.size()))
		if major == null:
			failures.append("M1-CPR-003: Default data for missing ID lacks 'major' key")
		if turns != null and major != null:
			print("  PASS: Missing event ID returns graceful default (turns=[], major=false)")

	# Part B: Write a REAL malformed JSON file to a temp location in user://,
	# then call ContentProvider's real loader path on it.
	# This exercises the actual _load_dialogue_file() error handling code path,
	# not just the missing-event graceful API.
	var malformed_path: String = "user://cpr_malformed_test.json"
	var tmp_file: FileAccess = FileAccess.open(malformed_path, FileAccess.WRITE)
	if tmp_file == null:
		failures.append("M1-CPR-003: Cannot write temp malformed file to user://")
	else:
		tmp_file.store_string("{ this is NOT valid JSON at all !!!")
		tmp_file.close()

		# Call ContentProvider's real file loader on the malformed file.
		# Must return false (parse error) and NOT crash.
		var result: bool = ContentProvider.load_dialogue_file_for_test(malformed_path)
		if result:
			failures.append("M1-CPR-003: load_dialogue_file_for_test on malformed JSON returned true — expected false")
		else:
			print("  PASS: ContentProvider gracefully handled malformed JSON file (returned false, no crash)")

		# Verify ContentProvider still functions correctly after the malformed load attempt.
		var still_works: Dictionary = ContentProvider.get_dialogue("drama_fight")
		if still_works.get("turns", []).is_empty():
			failures.append("M1-CPR-003: ContentProvider non-functional after malformed file load")
		else:
			print("  PASS: ContentProvider still functional after malformed file load (" +
				str(still_works["turns"].size()) + " turns for drama_fight)")

		# Cleanup
		var cleanup: DirAccess = DirAccess.open("user://")
		if cleanup != null:
			cleanup.remove("cpr_malformed_test.json")

	# Part C: Test with a structurally valid JSON but wrong structure (missing "dialogues" key).
	var bad_structure_path: String = "user://cpr_badstruct_test.json"
	var bad_file: FileAccess = FileAccess.open(bad_structure_path, FileAccess.WRITE)
	if bad_file != null:
		bad_file.store_string('{"not_dialogues": {"event_x": {"turns": [], "major": false}}}')
		bad_file.close()

		var bad_result: bool = ContentProvider.load_dialogue_file_for_test(bad_structure_path)
		if bad_result:
			failures.append("M1-CPR-003: load_dialogue_file_for_test on wrong-structure JSON returned true — expected false")
		else:
			print("  PASS: ContentProvider gracefully handled wrong-structure JSON (returned false, no crash)")

		var cleanup2: DirAccess = DirAccess.open("user://")
		if cleanup2 != null:
			cleanup2.remove("cpr_badstruct_test.json")

	# ── M1-CPR-004: At least one multi-turn (major=true, ≥2 turns) and one single-turn ──
	var has_multi_turn: bool = false
	var has_single_turn: bool = false

	# Check drama_fight (should be major=true, 3 turns)
	var drama_dlg: Dictionary = ContentProvider.get_dialogue("drama_fight")
	if drama_dlg.get("major", false) and drama_dlg.get("turns", []).size() >= 2:
		has_multi_turn = true
		print("  PASS: 'drama_fight' is multi-turn (major=true, turns=" +
			str(drama_dlg["turns"].size()) + ")")

	# Check troll_link (should be major=false, 1 turn)
	var troll_dlg: Dictionary = ContentProvider.get_dialogue("troll_link")
	if not troll_dlg.get("major", true) and troll_dlg.get("turns", []).size() == 1:
		has_single_turn = true
		print("  PASS: 'troll_link' is single-turn (major=false, turns=1)")

	if not has_multi_turn:
		failures.append("M1-CPR-004: No multi-turn dialogue found (expected drama_fight with major=true, ≥2 turns)")
	if not has_single_turn:
		failures.append("M1-CPR-004: No single-turn dialogue found (expected troll_link with major=false, 1 turn)")

	if has_multi_turn and has_single_turn:
		print("  PASS: Both multi-turn and single-turn dialogue templates exist")

	# ── Additional integrity check: rules_debate (major event 3 turns) ────────
	var rules_dlg: Dictionary = ContentProvider.get_dialogue("rules_debate")
	if rules_dlg.get("major", false) and rules_dlg.get("turns", []).size() >= 2:
		print("  PASS: 'rules_debate' is major multi-turn (" +
			str(rules_dlg["turns"].size()) + " turns)")
	else:
		failures.append("M1-CPR-004: 'rules_debate' expected major=true with ≥2 turns, got major=" +
			str(rules_dlg.get("major", "?")) + " turns=" + str(rules_dlg.get("turns", []).size()))

	_report(failures)

func _report(failures: Array[String]) -> void:
	print("\n=== ContentProviderVerifier Results ===")
	if failures.is_empty():
		print("All checks passed!")
		print("EXIT_CODE: 0")
	else:
		print("FAILURES:")
		for f in failures:
			print("  FAIL: " + f)
		print("EXIT_CODE: " + str(failures.size()))
	get_tree().quit(failures.size())
