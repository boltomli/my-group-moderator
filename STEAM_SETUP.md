# Steam Integration Setup

## Godot Steam Plugin

This project uses [GodotSteam](https://godotsteam.com/) for Steam integration.

### Setup Steps

1. Download GodotSteam from https://godotsteam.com/
2. Replace the standard Godot export templates with GodotSteam templates
3. Place `steam_appid.txt` (with your App ID) in the project root
4. Configure `SteamManager.gd` → set `APP_ID` constant

### Steam Cloud

Steam Cloud is configured in the Steamworks partner portal:
- Enable "Steam Cloud" under your app's properties
- Quota: 100MB per user
- File path: `remote/saves/*.json`

The `SteamManager.save_to_cloud()` and `load_from_cloud()` stubs are ready
in `scripts/SteamManager.gd` — wire them to the GodotSteam `Steam.fileWrite()`
and `Steam.fileRead()` calls after plugin integration.

### Steam Achievements

Defined in `SteamManager.gd` under `ACHIEVEMENTS` array.
Each achievement ID must match exactly what's registered in Steamworks.

After enabling GodotSteam, replace the `_set_steam_achievement()` stub with:
```gdscript
Steam.setAchievement(achievement_id)
Steam.storeStats()
```

### Trading Cards

Trading card assets go in `resources/trading_cards/`:
- `card_01.png` through `card_05.png` (200×200 px)
- `badge_common.png`, `badge_foil.png`

Upload via Steamworks partner portal → Community → Trading Cards.
