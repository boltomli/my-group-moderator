---
name: godot-gameplay-worker
description: Implement Godot gameplay-shell, pacing, moderation, DM, and persistence features for this mission.
---

# Godot Gameplay Worker

NOTE: Startup and cleanup are handled by `worker-base`. This skill defines the work procedure for this repo.

## When to Use This Skill

Use this skill for mission features that change:
- `Game.tscn` / `Game.gd` gameplay-shell layout and interactions
- time progression, pacing, and day/tick logic
- roster and moderation behavior
- admin/private-chat behavior
- save/load compatibility for redesigned gameplay state
- chat bubble feed presentation and multi-turn dialogue rendering
- ContentProvider dialogue data abstraction and JSON mock templates
- event → real management action dispatch (rules, bans, kicks, mute)
- global mute mechanism
- voting system (VoteManager) and NPC voting behavior
- NPC admin appointment, autonomous actions, and permission enforcement
- message pinning
- granular ban duration selection
- player override of admin decisions

## Required Skills

None.

## New Autoloads in This Mission

If your feature creates a new autoload (ContentProvider, VoteManager), you MUST register it in `project.godot` under `[autoload]`. The format is:
```
ContentProvider="*res://scripts/ContentProvider.gd"
VoteManager="*res://scripts/VoteManager.gd"
```
Place new autoloads AFTER existing ones. Check `project.godot` before adding to avoid duplicates.

## Dialogue Data Format (ContentProvider)

The `data/dialogues/` directory contains JSON files with dialogue templates. Structure:
```json
{
  "dialogues": {
    "event_id": {
      "major": true,
      "turns": [
        { "speaker_role": "member1", "text": "聊天内容..." },
        { "speaker_role": "member2", "text": "回复内容..." },
        { "speaker_role": "bystander", "text": "旁观者评论..." }
      ]
    }
  }
}
```
- `speaker_role`: "member1" | "member2" | "bystander" | "system". member1/member2 map to event_data's member1_id/member2_id. bystander picks a random active non-observer member.
- `major: true` → multi-turn dialogue (≥ 2 turns). `major: false` → single bubble.
- Minor events have exactly 1 turn.

## Action Dispatch Format (M2+)

Event choices can include an `action` field:
```json
{
  "text": "封禁该成员",
  "outcomes": [{"stat": "reputation", "amount": 5}],
  "action": {"type": "temp_ban", "target": "member1", "duration": 3}
}
```
Action types: `add_rule`, `edit_rule`, `remove_rule`, `temp_ban`, `kick`, `global_mute`, `trigger_vote`.
`target` references speaker_role ("member1", "member2") resolved to actual member_id at dispatch time.

## Work Procedure

1. Read `mission.md`, `AGENTS.md`, `.factory/library/architecture.md`, `.factory/library/environment.md`, and `.factory/library/user-testing.md` before editing code.
2. Inspect the exact scene/script files that own the feature. Match the repo’s existing GDScript and scene structure style.
3. If the feature can be covered with a lightweight deterministic runtime harness or fixture without introducing a full new test framework, add that verification first. Prefer Godot/GDScript-based headless verifier scenes/scripts in this repo because `python3` is not reliable in the current Windows environment. When a verifier depends on project autoloads, launch it through a project scene entry path using `--main-scene res://scenes/<Verifier>.tscn` rather than bare `godot --script`. If a harness is not feasible, note why in the handoff and use runtime validation instead. The user explicitly deferred automated test-framework setup for this mission.
   **IMPORTANT: No verifier proxies.** When a feature requirement says to prove behavior through the real runtime path (e.g., "verify visible-state continuity after Game reload"), the verifier MUST exercise the actual production scene/script under test — NOT a copied/proxied reimplementation of the same logic. If headless instantiation of the real scene is technically infeasible, document why in the handoff rather than silently substituting a proxy.
4. Implement the feature by keeping canonical gameplay state in autoload/domain scripts, not only in scene-local labels or transient nodes.
5. For UI work:
   - keep the gameplay flow inside `Game.tscn` unless the feature explicitly requires an overlay
   - preserve the three-pane shell intent
   - ensure selection state and visible feedback stay synchronized with the underlying state
   - if a DM thread is open, preserve shared admin/moderation history instead of dropping background admin events
   - when rewriting `.tscn` files substantially, replace the full scene content and verify the final file does not contain duplicated leftover content from partial edits
6. For progression work:
   - route automatic and manual advancement semantics through one authoritative progression path
   - do not scatter day advancement across unrelated handlers
   - ensure delayed consequences and day-linked overlays remain compatible
7. For moderation / DM / persistence work:
   - use stable member identities, not row indices
   - make timed states explicit
   - extend save/load via `SaveManager.gd` so redesigned state round-trips safely
8. Run validation before finishing:
   - `godot --path D:\exp\my-group-moderator --headless --quit-after 1 --verbose`
   - any targeted deterministic runtime check you added for the feature
   - at least one save/load round trip if the feature touches persistence or state continuity
9. Do not edit shared guidance artifacts such as `.factory/skills/*`, `.factory/library/*`, or mission artifact docs as part of ordinary product feature work unless the orchestrator explicitly directed that change. If you discover useful process guidance, report it in the handoff instead.
10. Update handoff with exact files changed, exact commands run, what was and was not validated, and any discovered technical debt.

## Example Handoff

```json
{
  "salientSummary": "Reworked the gameplay shell into a three-pane layout and introduced feed selection state plus visible pacing controls. Headless Godot startup passed, and a targeted save/load round trip confirmed the new progression state fields load without parse errors.",
  "whatWasImplemented": "Updated Game.tscn and Game.gd to keep a persistent left chat feed, top-right roster pane, and bottom-right admin pane in the same scene. Added progression-control state in GameState/EventManager integration, including centralized tick advancement and feed refresh wiring. Extended SaveManager to serialize the new progression/feed state families needed by this feature.",
  "whatWasLeftUndone": "",
  "verification": {
    "commandsRun": [
      {
        "command": "godot --path D:\\exp\\my-group-moderator --headless --quit-after 1 --verbose",
        "exitCode": 0,
        "observation": "Project booted and parsed the updated gameplay scene/scripts without fatal errors."
      },
      {
        "command": "python3 tools/check_save_roundtrip.py",
        "exitCode": 0,
        "observation": "Feature-specific round trip preserved the new progression payload and restored default shell state."
      }
    ],
    "interactiveChecks": [
      {
        "action": "Started a new game and inspected the gameplay scene tree/runtime state after shell initialization.",
        "observed": "Three-pane shell nodes were present simultaneously and the left pane rendered the waiting/feed surface instead of the legacy inbox-only layout."
      }
    ]
  },
  "tests": {
    "added": [
      {
        "file": "tools/check_save_roundtrip.py",
        "cases": [
          {
            "name": "round-trips redesigned progression payload",
            "verifies": "The new progression/save fields serialize and deserialize without dropping required state."
          }
        ]
      }
    ]
  },
  "discoveredIssues": []
}
```

## When to Return to Orchestrator

- The requested behavior needs a product decision not fixed in `mission.md` or the validation contract
- A feature requires changing mission boundaries or introducing a new external dependency
- The current save schema or scene structure is too inconsistent to extend safely within one feature session
- Godot runtime validation fails for a pre-existing reason unrelated to the feature and blocks progress
