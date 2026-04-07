# User Testing

Testing surface, validation tools, and execution constraints for this mission.

## Validation Surface

### Primary surface: Godot runtime
- Launch the project locally with Godot
- Validate through runtime/scene/state inspection rather than browser tooling
- Preferred command surface for smoke validation:
  - `godot --path D:\exp\my-group-moderator --headless --quit-after 1 --verbose`
- For autoload-dependent verifier logic, prefer launching a verifier scene through the project entry path rather than bare `godot --script`, because `--script` may not initialize project autoload singletons in this environment
- Preferred verifier pattern in this repo:
  - `godot --path D:\exp\my-group-moderator --headless --main-scene res://scenes/<Verifier>.tscn`

### Scope accepted by the user
- The user explicitly asked to **skip automated test-framework setup for now**
- The user also explicitly reduced validation scope to:
  - project runs
  - code-level/runtime-level functionality is wired correctly
  - full manual UX acceptance is not required in this phase

### Important consequence
- Validators should treat Godot runtime checks, save/load round trips, and deterministic state inspection as the authoritative validation path for this mission
- Do not block the mission on Steam integration or deep manual playthrough quality checks
- For the latest follow-up scope, validation must also inspect:
  - compact mixed feed presentation (short message + repost-style entries)
  - mutable rules state and visible add/edit/remove behavior
  - observer/read-only newcomer state from open registration
  - publicity-driven application surges

## Validation Readiness

Planning dry run confirmed:
- `godot.exe` is available locally
- the project can launch non-destructively
- this repo has no established automated test harness

## Validation Concurrency

### Godot runtime surface
- Max concurrent validators: **1**
- Rationale:
  - machine memory headroom was low during planning (about 1.47 GB free at observation time)
  - Godot graphical/runtime launches can incur shader/audio initialization overhead
  - the accepted validation strategy is lightweight runtime checking, so throughput is less important than stability

## Evidence expectations

For runtime validations, collect:
- Godot launch output
- scene/state snapshots or equivalent deterministic inspection
- before/after state deltas for progression, moderation, and persistence
- save JSON excerpts when validating persistence boundaries

## Updated scope for 玩法改进 mission

Validators should additionally inspect:
- Chat bubble feed presentation (avatar + nickname + message, ≥ 48px height)
- Multi-turn dialogue expansion for major events (≥ 2 speaker turns)
- Dialogue speed configuration (instant / fast / slow)
- ContentProvider JSON mock loading and graceful degradation
- Event → real management action dispatch (rule changes, bans, kicks, global mute)
- Global mute mechanism (feed suppression, activity decay, auto-expiry)
- Observer visual distinction in feed (grey nickname, "观察中" tag)
- Voting system (creation, NPC personality-based voting, result execution)
- NPC admin system (appointment, autonomous actions, permission boundaries)
- Message pinning (pin/unpin, PinnedPanel update)
- Granular ban duration selection (1d/3d/7d/permanent)
- Player override of admin decisions (dual audit trail)
- Cross-milestone integration (dialogue + action dispatch + voting)
