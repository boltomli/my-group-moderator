# Environment

Environment variables, external dependencies, and setup notes for this mission.

**What belongs here:** required local tools, external dependencies, setup notes, platform assumptions.
**What does NOT belong here:** service ports/commands (use `.factory/services.yaml`).

---

## Runtime assumptions

- Platform: Windows 10/11
- Engine: Godot 4.x standard edition
- Confirmed local executable during planning: `godot.exe` on PATH (`4.6.2.stable`)
- Main project file: `project.godot`
- Main scene: `res://scenes/MainMenu.tscn`

## Required local assets

- Chinese font assets are expected under `resources/fonts/`
- Current checkout already contains the needed font for local runtime validation
- Audio placeholders are present under `resources/audio/`

## External integrations

- Steam / GodotSteam is intentionally non-blocking for this mission
- Workers must not make Steam integration a prerequisite for validation or implementation

## Mission-specific notes

- No database, API server, or external network service is required
- Validation for this mission is local Godot runtime validation only
- The user explicitly deferred automated test-framework setup for now
- `python3` in this environment is a Windows Store stub and is not reliable for worker verification scripts
- Prefer Godot/GDScript-based headless verifier scenes/scripts for feature validation in this mission
