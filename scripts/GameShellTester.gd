extends "res://scripts/Game.gd"

## GameShellTester – headless test harness that exercises the REAL Game.gd code paths.
##
## Extends the actual Game.gd script so that load_shell_save_data() and all
## shell-state member variables are the REAL production code, not a copy.
##
## _ready() is overridden to skip all UI-dependent initialization (signal
## connections, @onready node access, _render_feed, etc.) so this node can be
## added to the scene tree in a headless verifier without crashing on missing
## UI nodes.
##
## The verifier adds a GameShellTester node to its tree, calls
## load_shell_save_data(data) directly on it, then reads back the member
## variables (feed_items, selected_feed_id, resolved_ids, dm_threads, etc.)
## which ARE the real Game instance variables.
##
## UI-only methods are overridden to no-ops so they do not crash when called
## from the real load_shell_save_data() in the headless context.

func _ready() -> void:
	# Skip all UI-dependent initialization.
	# The verifier calls load_shell_save_data() directly after adding this node.
	pass

## No-op overrides for UI rendering methods called by load_shell_save_data().
## These methods access @onready UI nodes that don't exist in the headless
## verifier context. Overriding them to no-ops prevents script errors while
## still exercising the real state-restoration logic in load_shell_save_data().

func _render_feed() -> void:
	pass  # UI-only: no-op in headless verifier context

func _refresh_dm_pane() -> void:
	pass  # UI-only: no-op in headless verifier context

func _update_dm_actions_state() -> void:
	pass  # UI-only: no-op in headless verifier context

func _clear_selection_panel() -> void:
	pass  # UI-only: no-op in headless verifier context

func _show_selection_context(_entry: Dictionary) -> void:
	pass  # UI-only: no-op in headless verifier context
