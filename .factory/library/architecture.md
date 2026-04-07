# Architecture

This document describes the target architecture for the redesign mission, not the current baseline implementation.

## Purpose

The game remains a single-player Godot 4 simulation whose main play surface is one gameplay scene. The redesign changes the presentation and pacing model, but not the core architectural boundary: autoload singletons own shared simulation state, while `scenes/Game.tscn` is the composition root that renders and orchestrates the main play session.

## Baseline vs Target

### Current baseline
- `Game.tscn` + `Game.gd` still implement a left inbox + main-detail layout rather than the redesign’s three-pane shell.
- Day advancement is currently manual and tied to wait/choice actions.
- `EventManager.gd` already owns pending events and delayed-consequence data, but delayed consequences are not yet wired into the day loop.
- `SaveManager.gd` persists only legacy state families: aggregate game state, members, achievements, and pending events.
- No first-class admin/private-chat runtime model exists yet.

### Target for this mission
- Replace the inbox/detail shell with the persistent three-pane gameplay shell.
- Introduce explicit progression controls and a single authoritative progression path.
- Add first-class roster/moderation/admin/DM state families where the redesign requires them.
- Expand persistence so the new state families survive save/load and legacy saves still hydrate safely.

## Core Runtime Layers

### 1. Gameplay Shell
- `scenes/Game.tscn` is the main gameplay shell.
- `scripts/Game.gd` coordinates visible UI, binds autoload signals, and translates player actions into state changes.
- After the redesign, the shell should be a persistent three-pane layout:
  - left: pinned/rules + scrolling group feed
  - top-right: participant roster + moderation controls
  - bottom-right: admin/private-chat context

The shell should remain the single scene for ordinary play. Pane interactions should update shared state, not swap to alternate gameplay scenes.

### 2. Shared Simulation State
- `scripts/GameState.gd` owns aggregate game state such as day, stats, level, and loss/win conditions.
- This singleton remains the source of truth for aggregate progression counters and high-level stat changes.
- Time progression changes should be centralized here or in a tightly coupled progression controller rather than being reimplemented independently in multiple UI handlers.
- Current baseline caveat: member-domain changes can drift from aggregate member counts unless workers explicitly keep `GameState` and the member domain synchronized.

### 3. Event / Feed Pipeline
- `scripts/EventManager.gd` owns event content loading, pending actionable items, recent-event filtering, and delayed consequences.
- The legacy inbox model should evolve into a feed-compatible pipeline:
  - content generation still originates from event definitions and runtime member context
  - actionable items can appear inside the scrolling feed rather than only inside a dedicated inbox list
  - the feed should now be a compact mixed message stream, combining short in-world chat lines with repost/forward-style cards instead of mostly narrated incident blocks
  - delayed consequences remain part of the same progression timeline and must be checked from the authoritative day/tick loop

Workers should treat event generation, feed rendering, and event resolution as separate responsibilities even if they live in nearby files.
Current baseline caveat: delayed consequences already exist structurally but are not yet invoked from an authoritative progression loop.

### 4. Member / Moderation Domain
- `scripts/MemberGenerator.gd` owns the member roster and stable member identities.
- The redesign adds first-class moderation state on top of the roster:
  - active members
  - pending join requests
  - observer/read-only newcomers admitted through open registration
  - timed moderation state such as temporary bans
  - invitation/open-registration effects
  - mutable group rules
  - promotion/publicity-driven application surges

The roster UI must be derived from canonical member-domain state, not from duplicated label-only data. Aggregate counts shown in `GameState` must remain synchronized with member-domain changes.

### 5. Admin / Private Chat Domain
- The right-bottom pane introduces lightweight admin/private-chat interactions.
- This pane should operate on explicit counterpart/thread state, not on ad-hoc text only.
- DM actions should feed back into visible gameplay results: thread changes, notifications, stat changes, or issue resolution markers.

Even if the UI stays lightweight, workers should model enough explicit state to support save/load and deterministic validation.

### 6. Notifications and Overlays
- `scripts/NotificationManager.gd` remains the transient feedback channel for notifications and urgent alerts.
- Weekly summaries and urgent alerts are overlay surfaces layered over the gameplay shell.
- Overlays should reflect current simulation state without destroying the underlying shell context.
- For save/load behavior, prefer deterministic normalization rules over implicit scene-only state when modal state is not intentionally persisted.

## Progression Model

The mission shifts from explicit one-click-one-day progression to automatic progression with visible controls.

Target progression model:
- the shell exposes pause/default/faster progression controls
- logical day/tick advancement is authoritative and consistent
- per-day effects happen once per logical day
- actionable feed items may appear multiple times within one in-game day
- no-item intervals still advance time safely
- delayed consequences are checked from the same authoritative progression loop

Workers should avoid scattering time advancement across unrelated button handlers. Prefer one progression path that all automatic and manual advancement semantics flow through.

## Persistence Model

`scripts/SaveManager.gd` remains the persistence boundary for local slot saves.

The redesign expands the saved state families beyond legacy stats + members:
- pending actionable feed items
- delayed consequences
- moderation state (timed bans, pending requests, registration window)
- mutable rules state
- observer/read-only admission state
- publicity-driven application state
- progression state (pause/speed and any in-day counters needed for continuity)
- underlying admin/private-chat state

The save format should distinguish these families explicitly rather than inferring them from aggregate counts alone. Legacy saves must continue loading with safe defaults.

## Data Ownership Invariants

Workers should preserve these invariants:

1. `GameState` is the authority for aggregate stats/day/level.
2. Member identity comes from the member domain, not from UI row index.
3. Feed items have stable identity while unresolved.
4. Delayed consequences are tied to logical time, not wall-clock time.
5. A moderation or DM action should have one authoritative state transition and one visible outcome path.
6. Save/load should restore the same logical session state without replaying resolved work.

## Content Provider Layer (NEW — M1+)

- `scripts/ContentProvider.gd` is a new autoload singleton that abstracts dialogue content.
- EventManager obtains dialogue data (turns, speakers, text) exclusively through ContentProvider.
- Default implementation loads JSON templates from `res://data/dialogues/`.
- Each event ID maps to a dialogue structure: `{ turns: [{ speaker_role, text }], major: bool }`.
- Major events have ≥ 2 turns (multi-speaker dialogue); minor events have 1 turn (single bubble).
- ContentProvider gracefully degrades (returns empty/default data) when JSON is missing/malformed.
- The abstraction is designed for future replacement with a network API backend.

## Vote Manager (NEW — M3)

- `scripts/VoteManager.gd` is a new autoload singleton that manages group votes.
- Owns: active votes, closed votes, NPC voting behavior.
- NPC vote tendencies are derived from personality types in MemberGenerator.
- Vote results can trigger real management actions via the action dispatch layer.

## NPC Admin System (NEW — M3)

- Admin appointments and autonomous actions are managed by ModerationManager.
- Admin NPCs have a limited permission set: short-term ban (≤3 days), approve/reject join requests, pin messages.
- Admin NPCs cannot: permanent kick, modify rules, demote other admins.
- Autonomous actions fire during on_day_advanced() and appear in admin log with admin-origin metadata.
- The player (group owner) can override any admin decision.

## Action Dispatch Layer (NEW — M2+)

- Event choices can include an optional `action` field alongside stat outcomes.
- Game.gd's event resolution dispatches actions to ModerationManager methods.
- Action types: add_rule, edit_rule, remove_rule, temp_ban, kick, global_mute, trigger_vote.
- Choices without an `action` field retain existing stat-only behavior (backward compatible).

## Global Mute (NEW — M2)

- ModerationManager owns global mute state (active flag, expire day).
- During mute: feed suppresses member messages, activity decays faster.
- Mute auto-expires via on_day_advanced().

## Recommended Change Boundaries

To keep implementation understandable, prefer these boundaries:
- shell layout/rendering changes in `Game.tscn` + `Game.gd`
- progression scheduling in `GameState.gd` and/or a dedicated progression helper
- event/feed state in `EventManager.gd`
- dialogue content abstraction in `ContentProvider.gd`
- roster/moderation state in `MemberGenerator.gd` and `ModerationManager.gd`
- voting state in `VoteManager.gd`
- save schema changes only through `SaveManager.gd`
- dialogue JSON templates in `data/dialogues/`

Avoid burying canonical gameplay state inside scene-only nodes when it must survive reload or be validated headlessly.
