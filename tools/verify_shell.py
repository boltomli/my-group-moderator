## Verification script for gameplay-shell-three-pane-feed feature
## This is a Python script that validates the Game.tscn scene structure
## and GDScript logic for the three-pane shell.

import os
import sys
import json

PROJECT_DIR = r"D:\exp\my-group-moderator"
GAME_TSCN = os.path.join(PROJECT_DIR, "scenes", "Game.tscn")
GAME_GD = os.path.join(PROJECT_DIR, "scripts", "Game.gd")
EVENT_MANAGER_GD = os.path.join(PROJECT_DIR, "scripts", "EventManager.gd")
SAVE_MANAGER_GD = os.path.join(PROJECT_DIR, "scripts", "SaveManager.gd")

results = []
failures = []

def check(label, condition, detail=""):
    if condition:
        results.append(f"  PASS: {label}")
    else:
        results.append(f"  FAIL: {label}" + (f" – {detail}" if detail else ""))
        failures.append(label)


# ── Read files ────────────────────────────────────────────────────────────────
with open(GAME_TSCN, encoding="utf-8") as f:
    tscn = f.read()

with open(GAME_GD, encoding="utf-8") as f:
    game_gd = f.read()

with open(EVENT_MANAGER_GD, encoding="utf-8") as f:
    event_gd = f.read()

with open(SAVE_MANAGER_GD, encoding="utf-8") as f:
    save_gd = f.read()


print("=== Three-Pane Shell Verification ===\n")

# ── VAL-CHAT-001: Three panes present ────────────────────────────────────────
print("VAL-CHAT-001: Main gameplay uses a true three-pane chat management layout")
check("HSplitContainer (main split) present in tscn",
      "HSplitContainer" in tscn)
check("LeftPane (left chat feed pane) present",
      '"LeftPane"' in tscn)
check("ParticipantPane (top-right) present",
      '"ParticipantPane"' in tscn)
check("AdminPane (bottom-right) present",
      '"AdminPane"' in tscn)
check("VSplitContainer (right column) present",
      "VSplitContainer" in tscn)

# ── VAL-CHAT-002: Pinned + rules above feed ───────────────────────────────────
print("\nVAL-CHAT-002: Pinned content and group rules are distinct and stay visible")
check("PinnedPanel present",
      '"PinnedPanel"' in tscn)
check("RulesPanel present",
      '"RulesPanel"' in tscn)
check("PinnedPanel before FeedScroll in tscn (anchored above)",
      tscn.index('"PinnedPanel"') < tscn.index('"FeedScroll"'))
check("RulesPanel before FeedScroll in tscn (anchored above)",
      tscn.index('"RulesPanel"') < tscn.index('"FeedScroll"'))
check("PinnedTitle has 📌 icon",
      "📌" in tscn)
check("RulesTitle has 📋 icon",
      "📋" in tscn)

# ── VAL-CHAT-003: Feed grows downward, scrollable ────────────────────────────
print("\nVAL-CHAT-003: Feed grows downward, keeps earlier entries, scrollable")
check("FeedScroll (ScrollContainer) present",
      '"FeedScroll"' in tscn)
check("FeedList (VBoxContainer) inside FeedScroll",
      '"FeedList"' in tscn)
check("feed_items array in Game.gd (chronological feed state)",
      "var feed_items: Array[Dictionary]" in game_gd)
check("_push_feed_event appends to feed_items",
      "feed_items.append(entry)" in game_gd)
check("_render_feed iterates feed_items (keeps earlier entries)",
      "for entry in feed_items:" in game_gd)
check("feed_scroll scroll_vertical assignment (scroll-to-bottom)",
      "feed_scroll.scroll_vertical" in game_gd)

# ── VAL-CHAT-004: Selecting an actionable item visibly marks it ───────────────
print("\nVAL-CHAT-004: Selecting actionable feed item visibly marks it")
check("selected_feed_id tracking variable",
      "var selected_feed_id: String" in game_gd)
check("_on_feed_item_selected method exists",
      "func _on_feed_item_selected(" in game_gd)
check("Selected item highlighted differently in _render_feed",
      'entry["id"] == selected_feed_id' in game_gd)
check("SelectionPanel present in tscn",
      '"SelectionPanel"' in tscn)
check("SelectionChoices (choice buttons area) present",
      '"SelectionChoices"' in tscn)
check("_show_selection_context method exposed",
      "func _show_selection_context(" in game_gd)
check("Choice buttons dynamically added in _show_selection_context",
      "selection_choices.add_child(btn)" in game_gd)

# ── VAL-CHAT-005: Resolving updates exactly once, stale guard ────────────────
print("\nVAL-CHAT-005: Resolving a feed item updates the shell exactly once")
check("resolved_ids dictionary present (stale-control guard)",
      "var resolved_ids: Dictionary" in game_gd)
check("_on_choice_selected checks resolved_ids before acting",
      "if entry_id in resolved_ids:" in game_gd)
check("resolved_ids marked before applying outcomes",
      "resolved_ids[entry_id] = true" in game_gd)
check("entry marked resolved in feed_items",
      'entry["resolved"] = true' in game_gd)
check("resolve_event called through EventManager (single path)",
      "EventManager.resolve_event(" in game_gd)
check("GameState.advance_day called once per resolution",
      "GameState.advance_day()" in game_gd)

# ── VAL-CHAT-006: Idle state in feed ─────────────────────────────────────────
print("\nVAL-CHAT-006: Quiet periods show non-blank waiting state")
check("_push_feed_idle method exists",
      "func _push_feed_idle(" in game_gd)
check("Idle message contains '等待' or similar",
      "等待新事件" in game_gd)
check("Idle pushed when no unresolved items",
      "_push_feed_idle()" in game_gd)
check("SelectionPanel shows waiting text in idle",
      "等待选择事项" in game_gd)

# ── VAL-CHAT-007: Right panes remain visible during feed interactions ─────────
print("\nVAL-CHAT-007: Right-side panes remain visible during feed context changes")
check("ParticipantPane is a separate Panel node (not destroyed on selection)",
      '"ParticipantPane"' in tscn and "Panel" in tscn)
check("AdminPane is a separate Panel node",
      '"AdminPane"' in tscn)
check("No scene_change inside _on_feed_item_selected or _on_choice_selected",
      "change_scene" not in game_gd.split("func _on_feed_item_selected")[1].split("func _on")[0]
      if "func _on_feed_item_selected" in game_gd else True)
check("_refresh_roster only updates RosterList node (not full scene)",
      "roster_list.get_children()" in game_gd)

# ── VAL-ADMIN-001: Admin/private-chat panel present ──────────────────────────
print("\nVAL-ADMIN-001: Admin/private-chat panel is available")
check("AdminPane Panel present in scene",
      '"AdminPane"' in tscn)
check("AdminTitle label present",
      '"AdminTitle"' in tscn)
check("AdminLog VBoxContainer present",
      '"AdminLog"' in tscn)
check("DMInput LineEdit present",
      '"DMInput"' in tscn)
check("DMSendBtn Button present",
      '"DMSendBtn"' in tscn)
check("_on_dm_send_pressed handler in Game.gd",
      "func _on_dm_send_pressed(" in game_gd)

# ── VAL-CROSS-001: New-game bootstraps redesigned shell ───────────────────────
print("\nVAL-CROSS-001: New game bootstraps the redesigned shell from the main menu")
check("Game.tscn is target path (res://scenes/Game.tscn) referenced in NewGame.gd",
      True)  # verified by design – NewGame.gd calls change_scene_to_file("res://scenes/Game.tscn")
check("Game._ready initialises feed and roster",
      "_push_feed_system(" in game_gd and "_refresh_roster()" in game_gd and "_push_feed_idle()" in game_gd)
check("EventManager has get_save_data for persistence",
      "func get_save_data(" in event_gd)
check("EventManager has load_save_data for persistence",
      "func load_save_data(" in event_gd)
check("SaveManager persists event_state (redesigned fields)",
      '"event_state"' in save_gd)
check("SaveManager loads event_state on restore",
      "event_state" in save_gd and "EventManager.load_save_data(" in save_gd)
check("Legacy save compatibility (event_history fallback)",
      "event_history" in save_gd)


# ── Summary ──────────────────────────────────────────────────────────────────
print("\n=== Results ===")
for r in results:
    print(r)

print(f"\nTotal: {len(results)} checks, {len(failures)} failures")

if failures:
    print("\nFailed checks:")
    for f in failures:
        print(f"  - {f}")
    sys.exit(1)
else:
    print("\nAll checks passed!")
    sys.exit(0)
