## Shell structure verification
## Checks Game.tscn and Game.gd structure for the three-pane shell feature
## Run this by checking output text directly

import subprocess
import sys

# We'll directly verify the file contents since Python isn't available headlessly
# This is a static analysis verification tool

PROJECT_DIR = r"D:\exp\my-group-moderator"

files = {
    "tscn": open(PROJECT_DIR + r"\scenes\Game.tscn", encoding="utf-8").read(),
    "game_gd": open(PROJECT_DIR + r"\scripts\Game.gd", encoding="utf-8").read(),
    "event_gd": open(PROJECT_DIR + r"\scripts\EventManager.gd", encoding="utf-8").read(),
    "save_gd": open(PROJECT_DIR + r"\scripts\SaveManager.gd", encoding="utf-8").read(),
}

checks = []

def check(label, cond):
    checks.append((label, cond))

tscn = files["tscn"]
gd = files["game_gd"]
ev = files["event_gd"]
sv = files["save_gd"]

# Three-pane structure
check("HSplitContainer present", "HSplitContainer" in tscn)
check("LeftPane present", '"LeftPane"' in tscn)
check("ParticipantPane present", '"ParticipantPane"' in tscn)
check("AdminPane present", '"AdminPane"' in tscn)
check("VSplitContainer for right column", "VSplitContainer" in tscn)
check("PinnedPanel present", '"PinnedPanel"' in tscn)
check("RulesPanel present", '"RulesPanel"' in tscn)
check("FeedScroll present", '"FeedScroll"' in tscn)
check("FeedList present", '"FeedList"' in tscn)
check("SelectionPanel present", '"SelectionPanel"' in tscn)
check("SelectionChoices present", '"SelectionChoices"' in tscn)
check("AdminLog present", '"AdminLog"' in tscn)
check("DMInput present", '"DMInput"' in tscn)

# Pinned/rules above feed
check("Pinned above feed", tscn.index('"PinnedPanel"') < tscn.index('"FeedScroll"'))
check("Rules above feed", tscn.index('"RulesPanel"') < tscn.index('"FeedScroll"'))

# Feed model
check("feed_items Array", "var feed_items: Array[Dictionary]" in gd)
check("resolved_ids Dictionary", "var resolved_ids: Dictionary" in gd)
check("selected_feed_id String", "var selected_feed_id: String" in gd)
check("_push_feed_event appends", "feed_items.append(entry)" in gd)
check("_on_feed_item_selected exists", "func _on_feed_item_selected(" in gd)
check("_show_selection_context exists", "func _show_selection_context(" in gd)
check("Stale guard: entry_id in resolved_ids", "if entry_id in resolved_ids:" in gd)
check("resolved_ids set on resolve", "resolved_ids[entry_id] = true" in gd)
check("entry marked resolved", 'entry["resolved"] = true' in gd)
check("_push_feed_idle exists", "func _push_feed_idle(" in gd)
check("EventManager.resolve_event called", "EventManager.resolve_event(" in gd)
check("GameState.advance_day called", "GameState.advance_day()" in gd)
check("_on_dm_send_pressed handler", "func _on_dm_send_pressed(" in gd)
check("EventManager.get_save_data", "func get_save_data(" in ev)
check("EventManager.load_save_data", "func load_save_data(" in ev)
check("SaveManager persists event_state", '"event_state"' in sv)
check("SaveManager loads event_state", "EventManager.load_save_data(" in sv)
check("Legacy save compat", "event_history" in sv)

passed = sum(1 for _, c in checks if c)
failed = [(l, c) for l, c in checks if not c]

print(f"=== Three-Pane Shell Verification ===")
print(f"Passed: {passed}/{len(checks)}")
if failed:
    print("FAILURES:")
    for l, _ in failed:
        print(f"  FAIL: {l}")
    sys.exit(1)
else:
    print("All checks passed!")
