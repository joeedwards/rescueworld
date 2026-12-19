# Gameplay view

Godot 4 drawing and input for the rescue match. Constants come from `res://shared/game_constants.gd` (ported from `shared/src/constants.ts`). This folder does not copy them.

The map is 4800×4800. Season is the UTC month (`GameConstants.get_current_season`), the same calendar the server uses. Spring thickets use `GameConstants.is_in_vegetation_patch`, the deterministic hash from `shared/src/constants.ts` `isInVegetationPatch`. Winter, summer, and fall patches use the same lattice hashes as `paintGroundDecor` in `client/src/main.ts`.

## What you see

- Seasonal ground: base color, patches, spring vegetation squares and flowers, and the 36px dot grid from `drawMapBackground`.
- Snow, falling leaves, and fall wind streaks over the view.
- A green dashed square at the center (the adoption zone). It is a square, matching `drawAdoptionZone`.
- Strays as the canvas animals. Up close they are the 40px emoji sprites (cat, dog, bird, rabbit, special). Past 500px they are the 3×3 far-LOD dots: cat `#d4a574`, dog `#a0785a`, bird `#7ec8e3`, rabbit `#d4b896`, special `#ffd700`.
- Rescue vans: body, cabin, window, wheels, rear doors, facing, bob, lure ring, and a boost flame. Local van is `#7bed9f` unless a color is set.
- Shelters as a top-down floorplan (rooms, yards, tier badge) scaled like `drawShelter`.
- Breeder mills and adoption events. Images are loaded from `client/public/` and are not copied:
  - `client/public/breeder-mill.png`
  - `client/public/adoption-event-transparent.png`
- In-match HUD: size, match clock, season, adoption/shelter line, rescue tokens, pets, and adoption count. A 120px minimap sits at the top right. Options mutes music and effects and can exit to the lobby.

Right mouse or middle mouse drags the camera. Double-click clears the drag. The camera eases toward the local van by 0.22 per frame (`GameConstants.CAMERA_SMOOTH`) and stays inside the map.

## Input

WASD and the arrow keys are one 8-direction bitmask. Adjacent keys combine (up+right is diagonal). Left+right or up+down cancel. There is no click-to-move and no tap-to-destination.

| Bit | Value | Keys |
| --- | --- | --- |
| `INPUT_LEFT` | 1 | A, Left |
| `INPUT_RIGHT` | 2 | D, Right |
| `INPUT_UP` | 4 | W, Up |
| `INPUT_DOWN` | 8 | S, Down |

`ClientInputDriver` (`InputDriver` under `WorldView`) reads those keys with physical positions, matching `KeyboardEvent.code` in `client/src/main.ts`.

It calls the server like this:

- `bind_world(world, player_id)` calls `GameWorld.set_input(id, flags, seq)` in `godot/server/world.gd`. Pass `tick=true` only when nothing else calls `tick_world`.
- The desktop match already sends the same flags. `match_session.gd` `_send_input` calls `rpc_input`, and the server stores them with `set_input`. The driver sees `_send_input` on that node and does not send a second packet.
- If there is no session and no bound world, and a client peer is connected, the driver calls `rpc_input` itself.
- `drive_snapshot(dict)` moves one van locally when you have no server. It does not rescue, adopt, or run breeders. Speed follows `predictPlayerByDt` in `client/src/main.ts` (season, spring thicket, fall wind, van speed, boost). Underdog bonus is omitted, same as that prediction.

The left-half touch stick is still drawn by `joystick_draw.gd` and read by `match_session.gd`. It is optional. Keyboard works without it. While a line edit is focused, the driver reports no keys. The match session sender does not do that check.

## Snapshot keys

`WorldView.apply_snapshot(snap, player_id)` accepts the dictionary from `GameWorld.get_snapshot()`. `present_snapshot` is the same draw path and does not cancel a local preview.

Server keys used for drawing:

| Key | Meaning |
| --- | --- |
| `tick` | Sim tick. Boost expiry and fall wind read it. |
| `season` | `winter`, `spring`, `summer`, or `fall`. Empty uses the UTC month. |
| `players` | Vans. |
| `players[].id` | Match id. The camera follows `player_id`. |
| `players[].x`, `y` | World position. |
| `players[].vx`, `vy` | Per-tick displacement. Facing flips when `vx` is past 0.5. |
| `players[].size` | Shown as Size. Also the pet-capacity number on the van, capped at `VAN_MAX_CAPACITY` (50). |
| `players[].money` | Rescue Tokens. |
| `players[].pets_inside_count` | Pets in the van. |
| `players[].display_name` | Name over other vans. |
| `players[].color` | `#rrggbb`. `gradient:a:b` uses the first color. |
| `players[].team` | `red` or `blue`. Bots (`cpu-`) take the team body color. Everyone else only tints the window. |
| `players[].speed_boost_until` | Tick the large flame lasts until. |
| `players[].van_speed` | Small flame when true. |
| `players[].van_lure` | Gold ring when true. |
| `players[].eliminated` | Gray van, doors hidden. |
| `pets` | Outdoor strays. |
| `pets[].x`, `y`, `pet_type` | `pet_type` 0 cat, 1 dog, 2 bird, 3 rabbit, 4 special. |
| `adoption_zones[].x`, `y`, `radius` | Green square. Empty list draws the center zone (`ADOPTION_ZONE_RADIUS` 140). |
| `shelters[]` | `x`, `y`, `size`, `tier`, `owner_id`, `pets_inside_count`, `total_adoptions`, `has_adoption_center`, `has_gravity`, `has_advertising`. |
| `pickups[]` | `x`, `y`, `type`, optional `level`. |
| `breeder_shelters[]` | `x`, `y`, `size`, `level`, `mill_count`. |
| `adoption_events[]` | `x`, `y`, `radius`, `type`, `total_rescued`, `total_needed`. |
| `total_outdoor_strays` | When this is 1–40, strays get a green ring. |
| `boss` via `apply_boss` | `active`, `mills[]` (`x`, `y`, `pet_type`, `completed`), `tycoon_x`, `tycoon_y`. |

Thin dictionary, for `drive_snapshot` or any caller that does not have a server snapshot. These are translated into the keys above. Do not send this shape to `GameWorld`.

| Key | Meaning |
| --- | --- |
| `vans` | Same fields as `players`, plus `rt` (Rescue Tokens) if `money` is absent. |
| `strays` | Same as `pets`. `petType` is accepted. |
| `zone` | One `{x, y, radius}` or a list. |
| `size` | Copied onto a van that has no `size`. |
| `rt` | Copied onto a van that has no `rt`, and shown as Rescue Tokens. |
| `tick`, `season` | Optional. |

CamelCase aliases accepted on the way in: `petType`, `displayName`, `shelterColor`, `vanSpeedUpgrade`, `vanLure`, `speedBoostUntil`, `petsInside`, `ownerId`, `hasAdoptionCenter`, `hasGravity`, `hasAdvertising`, `totalAdoptions`.

```gdscript
var world := GameWorld.new()
world.add_player("local", "You")
world.start_match()
$WorldView/InputDriver.bind_world(world, "local", true)

# Or, with no world:
$WorldView/InputDriver.drive_snapshot({
    "vans": [{"id": "local", "x": 2400, "y": 2400, "size": 1, "rt": 0, "display_name": "You"}],
    "strays": [
        {"id": "cat", "x": 2600, "y": 2400, "pet_type": 0},
        {"id": "dog", "x": 2200, "y": 2500, "pet_type": 1},
    ],
    "zone": {"x": 2400, "y": 2400, "radius": 140},
}, "local")
```

## Mismatches with the canvas client

- Strays are always circles of radius 16. The canvas draws emoji within 500px of the camera and 3×3 dots past that.
- No client prediction or interpolation. Vans and strays sit on the latest snapshot. The canvas glides the local van and interpolates the rest.
- Shelter floorplans skip walking workers and kennel emoji. The snapshot only has a pet count, so a filled cell is a brown dot. Yard paths are straight. Tier 5's badge is the number on a gold circle.
- Van art skips the port fade, ally handshake, friend/foe dot, and blurred shadow. "OUT" replaces the ghost emoji. The lure ring is solid, not a spinning dash. Gradient colors use the first stop.
- Adoption-event countdown uses `start_tick` and `duration_ticks` from `get_snapshot` (`drawAdoptionEvent`). The minimap draws the canvas cyan pulse and star. The event picture is the public PNG. Drop-off uses `pets_carried_ids` / `pets_carried_types` and `triggerAdoptionAnimation` (2500ms).
- Breeder mills use `breeder-mill.png` instead of the cage grid.
- Pickups stay colored circles. The canvas draws them as squares.
- Camera drag is the right or middle mouse button on the map, plus double-click to recenter. The canvas pans from the minimap, and drags the world itself only after elimination. Smoothing is 0.22 per frame in both.
- Snow and leaves start from a fixed seed. The canvas uses `Math.random`. Wrap positions therefore differ. The vegetation hash does not.
- The cosmetic season hotkey (Ctrl+Shift+Alt+8) is not implemented. Season is the UTC month.
- This HUD is Size and Rescue Tokens at the top center. `match_session.gd` also draws a top-left line with size, RT, pets, strays, and season.
- Keyboard focus is ignored by this driver only. While the match session is the sender, a focused line edit can still move the van.
