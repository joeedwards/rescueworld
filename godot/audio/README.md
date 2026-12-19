# Audio

Godot client audio lives on `audio_manager.gd`. It does not run gameplay. The match scene already calls `play_music()`, `play_boss()`, `play_pickup()`, `play_adopt()`, and `play_port()`.

Tracks are the same bytes as the original client files:

- `client/public/music.mp3` — match loop, imported at `res://assets/music.mp3`
- `client/public/boss.mp3` — boss loop, imported at `res://assets/boss.mp3`

Desktop playback loads those `res://` streams. The web export copies `music.mp3` and `boss.mp3` next to `index.html` and plays them with HTML audio, because a host path such as `../client/public/` is not in the browser filesystem. `set_boss_mode(true)` pauses the match track and starts `boss.mp3` from the beginning. `set_boss_mode(false)` stops the boss track and resumes match music if `play_music()` was requested. `play_boss()` is `set_boss_mode(true)`.

## Buses

`audio_manager` creates these buses at runtime and sends both to Master. `project.godot` is left unchanged. If a bus with the same name already exists, it is kept.

| Bus | What plays on it |
| --- | --- |
| Music | `music.mp3`, `boss.mp3` |
| SFX | cue tones and the van engine |

Mute methods for the UI:

- `set_music_muted(muted: bool)`
- `set_sfx_muted(muted: bool)`
- `is_music_muted() -> bool`
- `is_sfx_muted() -> bool`

Muting SFX also stops the engine loop. Later volume controls can use `AudioServer.set_bus_volume_db` on these same bus names. This folder does not store the web client's localStorage settings.

## Cues

Names are the Godot form of the functions in `client/src/audio.ts`. One-shots use the same pitches, wave types, and delays. Sweeps (speed pickup, port, horse) are baked into short WAVs. They are not a sample-accurate Web Audio port.

| audio.ts | Godot |
| --- | --- |
| `playPickupGrowth` | `play_pickup_growth` (`play_pickup` calls this) |
| `playPickupSpeed` | `play_pickup_speed` |
| `playPickupBoost` | `play_pickup_boost` |
| `playAdoptionCat` | `play_adoption_cat` |
| `playAdoptionDog` | `play_adoption_dog` |
| `playAdoptionBird` | `play_adoption_bird` |
| `playAdoptionRabbit` | `play_adoption_rabbit` |
| `playAdoptionHorse` | `play_adoption_horse` |
| `playAdoptionSpecial` | `play_adoption_special` |
| `playAdoptionByType` | `play_adoption_by_type` (`play_adopt` uses cat, the same default) |
| `playAdoptionSounds` | `play_adoption_sounds` |
| `playDropOff` | `play_drop_off` |
| `playStrayCollected` | `play_stray_collected` |
| `playMatchEnd` | `play_match_end` |
| `playWelcome` | `play_welcome` |
| `playAttackWarning` | `play_attack_warning` |
| `playPort` | `play_port` |
| `startEngineLoop` / `stopEngineLoop` | `start_engine_loop` / `stop_engine_loop` |
| `startBoostEngineLoop` / `stopBoostEngineLoop` | `start_boost_engine_loop` / `stop_boost_engine_loop` |
| `updateEngineState` | `update_engine_state` |
| `updateEngineThrottle` | `update_engine_throttle` |
| `setVanSoundType` | `set_van_sound_type` (`off`, `camaro`, `beetle`, `ev`) |

Pet types for `play_adoption_by_type` are cat `0`, dog `1`, bird `2`, rabbit `3`, special `4`. Horse is its own cue. It is not one of those types.

`camaro`, `beetle`, and `ev` are `AudioStreamGenerator` loops. Beetle pitch follows `update_engine_throttle`. Boost replaces the van loop with the turbo-diesel layer from `audio.ts` until `stop_boost_engine_loop` or `update_engine_state` returns to the selected engine. `off` plays no engine.

## Not a cue

`build` is not in `client/src/audio.ts`. There is no build, place, or construct sound to play.
