# FPS Standards and Template Audit

Checklist of FPS design and implementation standards used for this Godot 4.8 template, with the concrete changes made in this repository.

## Sources

| Topic | Source | Standard applied |
| --- | --- | --- |
| First-person movement | [Godot Docs: First-person movement](https://docs.godotengine.org/en/stable/tutorials/3d/first_person_movement.html) | CharacterBody3D, physics-based movement, mouse look, pitch clamp |
| Input handling | [Godot Docs: Input examples](https://docs.godotengine.org/en/stable/tutorials/inputs/input_examples.html) | Input actions instead of raw key checks |
| Mouse motion | [Godot Docs: InputEventMouseMotion](https://docs.godotengine.org/en/stable/classes/class_inputeventmousemotion.html) | Use `screen_relative` for camera look, not pointer-accelerated `relative` |
| Physics interpolation | [Godot Docs: Advanced physics interpolation](https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/advanced_physics_interpolation.html) | Enable for the player; opt out camera rigs and viewmodel with `physics_interpolation_mode = OFF` |
| Project settings | [Godot Docs: ProjectSettings](https://docs.godotengine.org/en/stable/classes/class_projectsettings.html) | `physics/common/physics_interpolation=true` |
| Spatial audio | [Godot Docs: AudioStreamPlayer3D](https://docs.godotengine.org/en/stable/classes/class_audiostreamplayer3d.html) | Distance limits, polyphony budget for rapid-fire SFX |
| Audio routing | [Godot Docs: Audio buses](https://docs.godotengine.org/en/stable/tutorials/audio/audio_buses.html) | Separate Master, Music, SFX, UI buses |
| Level metrics | [Level Design Book: Blockout metrics](https://book.leveldesignbook.com/process/blockout/metrics) | Consistent player scale and traversal metrics before detail |
| Ranged combat and hit feedback | [GDC 2024: A Second Shot (Derek Mattson, Naughty Dog)](https://media.gdcvault.com/gdc2024/Slides/GDC+slide+presentations/Mattson_Derek_ASecondShot_Notes.pdf) | Hitscan first: fix hit detection and reactions before adding extra FX; probe thickness matters for feel |
| Character movement reference | [Unreal Engine: Setting up character movement](https://dev.epicgames.com/documentation/en-us/unreal-engine/setting-up-character-movement-in-unreal-engine) | Acceleration on ground and in air; grounded state before jump |
| Weapon recoil model | [Rainbow Six Siege: Weapon Recoil Overhaul](https://www.ubisoft.com/en-us/game/rainbow-six/siege/news-updates/1k3EGuOGxKxe6mhOlFBhbj/weapon-recoil-overhaul) | Predictable recoil pattern, separate from bloom, with recovery |
| Accessibility | [Game Accessibility Guidelines: Full list](https://gameaccessibilityguidelines.com/full-list/) | Sensitivity, FOV, volume, and motion-intensity options; avoid severe flicker |

## Implemented Standards

### Movement and camera

- `player/player.gd` uses a physics `CharacterBody3D` with separate ground and air acceleration (`move_toward`), gravity, and no direct position writes.
- Sprint requires forward input, no aim, and no crouch. Aiming slows movement.
- Crouch resizes the capsule and camera height, and checks ceiling clearance with a shape/ray query before standing.
- Coyote time and jump buffering: `Player.should_jump()` is a pure helper with a 0.12 s window for both.
- Mouse look reads `event.screen_relative` and scales by `sensitivity * Global.mouse_sensitivity`; pitch is clamped to ±85 degrees.
- `project.godot` enables physics interpolation. `CameraPivot` and `WeaponsManager` disable it so local camera motion stays exact while the body position remains interpolated.
- `common/utils/active_camera.gd` applies FOV and shake on `MainCamera`, not on the player's input rig. FOV follows `Global.base_fov`, adds a sprint bonus, and clamps ADS FOV to `[30, base_fov]`.
- Shake is a time-decaying offset multiplied by `Global.camera_shake_scale`. It never writes `CameraHolder` pitch, so rapid fire cannot fight mouse input.
- `common/utils/weapon_sub_viewport.gd` copies both the camera transform and FOV, keeping viewmodel ADS framing aligned with the world camera.

### Weapon feel and combat

- Recoil uses a deterministic pattern via `Weapon.recoil_step()`: pitch rises with shot index and caps at `recoil_max_pitch`, yaw follows a fixed pattern, and ADS scales kick.
- Recoil is emitted after the shot raycast. The first round is not displaced by recoil before it lands; `Global.weapon_recoil` kicks the camera after the shot.
- `player/player.gd` recovers 65% of applied kick at 8 degrees/s, leaving the rest as permanent player compensation.
- Bloom is separate from recoil. Spread is computed before bloom increment, bloom grows per shot and is capped by `spread_max`, and decays with `spread_decay`.
- `common/hud/crosshair.gd` listens to `Global.weapon_bloom_changed` and expands within `[MIN_SPREAD, MAX_SPREAD]` with frame-rate-independent smoothing.
- Hit confirmation: damage hits emit `Global.hit_confirmed`; `common/hud/hud.gd` flashes the centered hitmarker and cancels overlapping tweens.
- Per-weapon values live on scene instances instead of hardcoded script branches:

| Weapon | Damage | Cooldown | Magazine | Recoil kick (yaw, pitch) | Max pitch | Spread increment / max |
| --- | --- | --- | --- | --- | --- | --- |
| Pistol | 100 | 0.25 s | 12 | (0.2, 0.6) | 3.0 | 0.45 / 2.5 |
| Assault rifle | 65 | 0.1 s | 40 | (0.35, 0.5) | 5.0 | 0.25 / 3.0 |
| Assault burst rifle | 100 | 0.1 s | 40 | (0.45, 0.55) | 6.0 | 0.3 / 3.5 |
| LMG | 60 | 0.1 s | 250 | (0.5, 0.5) | 7.0 | 0.22 / 4.5 |

- `common/weapon/weapon.gd` rejects firing while hidden, in a vehicle, or dead; reload rejects melee, full magazines, vehicles, and dead players.
- Muzzle flashes and decals are capped at 16 and 64 live nodes. Older group members are removed from the group and queued for deletion before spawning new ones.
- Reload times are 1.5 s for pistol/rifles and 4.0 s for LMG; firing loudness is pistol 0.0 dB, rifle -1.5 dB, burst -2.0 dB, LMG -3.5 dB, knife -0.5 dB.
- Weapon SFX use the `SFX` bus with 80 m firing and 20 m reload/empty distance; firing polyphony is 4.
- Firing SFX are built in `_ready()` as an `AudioStreamRandomizer` from each scene's `firing_streams` variants (no immediate repeats, ~4% pitch variation, ±1.5 dB volume variation).
- Reload cues are staged by progress: `mag_out` at start, `mag_in` at 30%, and `bolt` at 52% only when the magazine started empty; pitch stays in the 0.91–1.16 safe range.
- `WeaponsManager` plays the switch SFX at the equip callback after `activate()`, not at key press; re-switching stops the previous cue. Each weapon owns `current_mag`, so slot ammo persists across switches.
- `common/projectile/projectile.gd` passes travel direction (`-basis.z`) to damage instead of `Vector3.UP`.

### Enemies, vehicles, and audio

- `common/enemy/enemy.gd` ignores damage after death, clamps health at zero, avoids duplicate death events, and sends SFX through the SFX bus at 40 m.
- `resources/vehicle/vehicle.gd` uses `screen_relative * camera_sensitivity * Global.mouse_sensitivity`; engine audio uses SFX bus at 60 m.
- `common/managers/audio_manager.gd` fixes metal footsteps playing ground audio at the same time and routes footsteps through SFX at 15 m.
- `default_bus_layout.tres` defines `Master -> Music/SFX/UI`. Gameplay SFX only assign the SFX bus when it exists, so stripped scenes still run.
- `common/managers/weapons_manager.gd` uses exponential follow weights, blocks automatic fire during switching, death, and vehicles, and blocks switching while already switching or reloading.
- Weapon SFX credits and source provenance live in `docs/CREDITS.md`.

### UI, feedback, and accessibility

- `common/managers/input_manager.gd` sets `PROCESS_MODE_ALWAYS`, owns the pause flow, clears ADS on pause/death/vehicle, and saves settings on resume.
- `common/hud/pause_menu.gd` builds a full-screen pause panel with sliders for mouse sensitivity, FOV, master volume, and camera shake. Changes apply live; Esc toggles pause.
- `common/autoloads/global.gd` clamps and persists settings in `ConfigFile` at `user://settings.cfg`; master volume mutes below 0.001 and otherwise maps through `linear_to_db`.
- `common/hud/damage_display.gd` replaces overlapping async timers with killable tweens, resets overlay alpha on each hit, and fades the enemy claw mark independently.
- Damage overlay is a single fade per hit instead of repeated flashing steps.

## Baseline Gap Checklist

| Area | Baseline issue | Status | Files |
| --- | --- | --- | --- |
| Physics interpolation | Player motion not smoothed; no interpolation config | Fixed | `project.godot`, `player/player.tscn` |
| Mouse input | `event.relative` used; look ignores settings | Fixed | `player/player.gd`, `resources/vehicle/vehicle.gd` |
| Movement | No ground/air acceleration split; old axis bug in horizontal movement; no crouch, coyote time, jump buffer | Fixed | `player/player.gd` |
| Recoil | Random spread only; camera shake tween fought mouse pitch | Fixed | `common/weapon/weapon.gd`, `player/player.gd`, `common/utils/active_camera.gd` |
| Feedback | No hitmarker; decals/muzzle flashes unbounded; damaged overlay raced timers | Fixed | `common/hud/`, `resources/vfx/`, `common/weapon/weapon.gd` |
| Audio | No bus layout; duplicate metal footstep; no distance/polyphony budgets | Fixed | `default_bus_layout.tres`, managers/enemy/vehicle |
| Weapon audio variety | Single firing sample per weapon; one generic reload sound; no switch cue | Fixed | `weapon.gd`, `weapon_base.tscn`, weapon scenes, `weapons_manager.gd`, `player.tscn` |
| Settings/accessibility | No pause menu; no persisted sensitivity/FOV/volume/shake controls | Fixed | `common/autoloads/global.gd`, `common/hud/pause_menu.gd`, `common/managers/input_manager.gd` |
| Combat guards | Firing/reload/switching allowed while dead, switching, or in vehicle | Fixed | weapon/input/weapon manager scripts |
| Headshot hit confirmation | Hitmarker always non-headshot; no per-bone hit classification | Open (template scope) | `weapon.gd`, `hud.gd` |
| Input remapping and controller support | Bindings are project-level only; no remap UI or gamepad glyphs | Open (template scope) | `project.godot` |
| Level metrics | Test level was not re-authored against Level Design Book metrics | Open (content scope) | `world/` |
| Weapon-specific projectile feel | Projectile speed/damage remain constants | Open (projectile weapon scope) | `common/projectile/projectile.gd` |

## Verification

From the repository root with Godot 4.8 on `PATH` (or the absolute binary used in this workspace):

```bash
godot --headless --path . --import
godot --headless --path . --quit-after 120
godot --headless --path . res://tests/test_fps_standards.tscn
```

Automated assertions cover recoil math, bloom cap/decay, jump window logic, spawn-group pruning, settings clamps, audio bus existence, weapon firing randomizer/variant/loudness setup, staged reload cues (bolt skipped on tactical reloads), reload timer/animation sync, slot ammo persistence, and switch SFX equip timing.
