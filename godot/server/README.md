# Adoptar server (Godot)

Authoritative 25 Hz simulation of the live TypeScript match (`server/src/game/World.ts`). `world.gd` is the tick. `server_api.gd` is the call surface for a later client. The ENet peer is already `res://match_session.gd` (`rpc_input`, `rpc_action`, `rpc_snapshot`); this folder does not replace it.

Headless check (van moves, adoption changes RT and size). `project.godot` is not involved:

```
/home/jje/.local/bin/godot --headless --path /srv/www/games/io/rescueworld/godot --script res://server/headless_sim.gd
```

## API

`ServerApi` methods:

- `start_solo_match(name, difficulty, player_id)` starts one van. Also `start_ffa_match` and `start_teams_match`.
- `submit_direction(player_id, dx, dy, seq)` takes an 8-direction step. `dx` and `dy` are each `-1`, `0`, or `1`. `submit_input` takes the bit flags (`left=1`, `right=2`, `up=4`, `down=8`).
- `tick(steps)` advances the match.
- `snapshot()` returns `vans`, `strays`, `zone`, `size`, and `rt`, plus the full world snapshot under `full`.

Shelter purchases on the world: `build_shelter` (250 RT, size at least 50), `buy_adoption_center` (250), `buy_gravity` (300, needs the center), `buy_advertising` (200), `buy_van_speed` (150, speed × 1.2). Center adoption pays 5 RT. Shelter adoption pays 10 RT. Delivering a stray into your shelter costs 2 RT.

## Rules the tick uses

Map is 4800×4800. Van speed is 280 units per second, then season, underdog, boost, and the van-speed upgrade. Outdoor strays spawn only for the first 5 minutes (3 every 25 ticks). Above 2000 outdoor strays, everyone loses. Clearing outdoor strays, camps, and mills with at least one player shelter starts Boss Mode once. Boss time is 180 seconds (4500 ticks) times difficulty (`easy` 1.4, `medium` 1.0, `hard` 0.8). Camps grow after 4500 ticks times the difficulty growth scale, and level 4 becomes a mill. The match cap is 40 minutes (60000 ticks). Most adoptions wins. A team-score tie goes to red.

`SESSION_DURATION_MS`, `ADOPTION_MILESTONE_WIN`, `GROUNDED_ZONE_RATIO`, and `SHELTER_SPEED_LARGE` are not rules.

## Ambiguous on purpose

- Boss comments say 5:00 and 7500 ticks. The constant the tick multiplies is 180 seconds.
- The boss comment says normal play is skipped. `tickWorld` does not return after the boss update, so movement, spawns, and breeders still run.
- `hasAdvertising` is stored and never read. Buying it spends 200 RT and changes nothing else.
- Clearing one boss mill does not end the match. The match ends at 5/5, on the boss timer, or at the 40-minute cap.
- Allied pet transfer returns 30/70 scores and does not add them to adoptions.
- Outdoor stray loss uses every stray. The snapshot includes every outdoor stray. The TypeScript snapshot sent over the network keeps the 800 nearest.
