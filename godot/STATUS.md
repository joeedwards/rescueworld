# Adoptar.io Godot port — status

Updated after gluing the specialist client, server, menus, and audio into one match session.
Branch `godot-port`. Nothing has been committed or pushed. Legacy TypeScript was not modified.

## Godot version

**4.6.1.stable.official.14d19694e**

Binary: `/home/jje/.local/bin/godot`

`/usr/bin/godot-4` is a snap and fails with a cgroup permission error. Do not use it.

Renderer: GL Compatibility. Viewport 1280×720. Main scene: `res://scenes/client.tscn`.

## How to play

Start the server, then the client. The client connects to `127.0.0.1` UDP **7777**. On the menu, press Play, choose Solo, and press Play Solo. WASD moves the van. The server is the only sim.

Dedicated server:

```
/home/jje/.local/bin/godot --headless --path /srv/www/games/io/rescueworld/godot res://scenes/server.tscn -- --server
```

Desktop client:

```
/home/jje/.local/bin/godot --path /srv/www/games/io/rescueworld/godot res://scenes/client.tscn
```

## What is wired

`match_session.gd` is still the match. Both scenes use it, with root name `Match`.

- Client scene instances `res://ui/menus.tscn` as `PlayerMenus`. `start_solo`, `start_ffa`, and `start_teams` call the existing `_host` path, which opens ENet and sends `rpc_request_match`. Difficulty comes from the menu. The old code-built lobby is hidden.
- `build_requested` sends the existing `rpc_action`. The menu item `shelter` maps to the server action `build`. The old build panel is not opened on E.
- `WorldView` is the client specialist view. It creates `GameplayHud` and `InputDriver`. Snapshots go through `apply_snapshot`. The input driver sees `_send_input` on the session and does not send a second `rpc_input`.
- Audio is `audio_manager.gd`. Joining a match calls `play_music` and `start_engine_loop`. A boss snapshot calls `set_boss_mode(true)`. Music stays in `client/public/`.

Sim rules in `world.gd` were not edited. `const C` remains `preload("res://shared/constants.gd")`.

## Checks this session

| Check | Result |
| --- | --- |
| `res://tests/smoke_test.tscn` | Exit **0**. `MOVE_OK`, `PICKUP_OK`, `ADOPT_OK` size 1→2 RT 0→5 tick 46, `BOSS_TIMER_OK` 4500, season fall. |
| `res://ui/_check.gd` | Exit **0**. `UI_CHECK_OK`. Signals `start_solo start_ffa start_teams build_requested`. |
| Client scene, headless, `--quit-after 20` | Exit **0**. Printed `CLIENT_MENU_READY`. |
| Server on UDP 7777, then `res://scenes/solo_probe.gd` | Exit **0**. `SOLO_JOINED p728528413`. `SOLO_VAN x=1768.1 y=3371.0 size=1.0 rt=0`. Server log: `Player p728528413 joined solo` and `Match started mode=solo players=1`. |

No desktop window was opened. The van position above is from a headless snapshot, not from looking at the screen.

The server warned that a snapshot was 1848 bytes, above the ENet MTU of 1392. The probe still received the van. That warning can drop packets once the match is crowded.

## Slice checklist

1. Project skeleton — client and server scenes launch.
2. Shared constants and types — `GameConstants` loads. Smoke test uses them.
3. Authoritative solo tick — smoke test passed (move, pickup, adoption).
4. Client connect, WASD, camera, pets, zone, season, HUD — wired. Headless solo received a van snapshot. The window was not opened, so drawing was not looked at.
5. Shelters and four upgrades — menu emits `build_requested` into the existing actions. Not exercised in this pass.
6. Breeders, feeding minigame, mills — still in the session and the sim. Not exercised.
7. Boss and tycoon — sim smoke checked the 4500-tick medium limit. Boss play was not started.
8. FFA, Teams, bots, spectate, 40-minute end — menu signals call the existing host path. Not exercised. Spectate is only on the hidden old lobby.
9. Menus — `godot/ui/menus.tscn` is the client entry. Menu check passed.
10. Persistence — not started.

## Ownership

| Path | Owner |
| --- | --- |
| `project.godot`, `export_presets.cfg`, `STATUS.md`, `RUN.txt`, `scenes/` | Project manager |
| `shared/` | Project manager (constants and types) |
| `server/**` | Server specialist |
| `client/**` | Client specialist |
| `ui/**` | UI specialist |
| `audio/**` | Audio specialist |
| `match_session.gd` | Glue. Edited only to connect menus, the existing view, and audio. |
