# G.E.J.M.R.™ Game Jam Template

> GODOT ESSENTIAL JAM MANAGERS & RESOURCES

A small, opinionated Godot template for game jams.

## Managers

The public APIs are documented directly in GDScript with Godot `##` doc
comments. Hover exported properties in the Inspector or open the scripts in the
Script Editor to read the documentation. Underscore-prefixed functions are
implementation details.

| Autoload | Source | Responsibility |
| --- | --- | --- |
| `EventBus` | `scripts/managers/event_bus.gd` | Typed global gameplay signals. No state and no logic. |
| `Constants` | `scripts/managers/constants.gd` | Shared scene/resource paths, config paths, settings defaults, and group names. |
| `AudioManager` | `scenes/audio_manager.tscn` → `scripts/managers/audio_manager.gd` | Tagged SFX playback, positional SFX, crossfading BGM and room tones with a zone stack, bus volumes, and settings persistence. Contains no UI. |
| `GameManager` | `scripts/managers/game_manager.gd` | Menu/play/pause state, global shortcuts, scene transitions, and the shared pause menu. |
| `Debug` | `scenes/debug_overlay.tscn` → `scripts/managers/debug.gd` | Debug-build-only overlay with extensible stat lines. Toggle with the `debug_toggle` input action. |

All five are registered in `project.godot` under `[autoload]` and are available
from any script without `preload()` or `instance()`. `EventBus` and `Constants`
come first so the other managers can use them during `_ready()`.

### GameManager API

| Member | Use |
| --- | --- |
| `State.MENU`, `State.PLAYING`, `State.PAUSED` | Values reported by `state` and `state_changed`. |
| `start_game(path)` | Unpauses, hides menus, sets `PLAYING`, and loads a scene. Defaults to `scenes/main.tscn`. |
| `back_to_menu()` | Returns to `scenes/main_menu.tscn` and sets `MENU`. |
| `restart_game()` | Reloads the current scene from its path. |
| `pause_game()` / `resume_game()` | Toggle the pause menu and the scene tree's paused state. |
| `open_audio_test()` | Loads `scenes/audio_test.tscn`. |
| `quit_game()` | Quits the application. |
| `get_state()` | Returns the current `State`. |
| `state_changed` | Emitted whenever the state changes. |

### AudioManager API

| Member | Use |
| --- | --- |
| `audio_library` | Library used for tag lookups. Falls back to `Constants.AUDIO_LIBRARY_PATH` (`res://resources/audio_library.tres`). |
| `master_bus` / `sfx_bus` / `bgm_bus` / `room_tone_bus` | Bus names used for master volume, SFX, BGM and room tones. Defaults to `Master`, `SFX`, `Music` and `RoomTone`. |
| `play_sfx(tag)` | Plays a non-positional SFX and returns its player. |
| `play_sfx_at_2d(tag, Node2D or Vector2)` | Plays a 2D positional SFX. |
| `play_sfx_at_3d(tag, Node3D or Vector3)` | Plays a 3D positional SFX. |
| `stop_sfx(player)` / `stop_all_sfx()` | Stops SFX players; looping sounds require `stop_all_sfx(true)`. |
| `play_bgm(tag, fade_duration)` | Starts or crossfades tagged music. An empty tag stops BGM. |
| `stop_bgm(fade_duration, hard_stop)` | Fades out, optionally playing the track's outro; `hard_stop` clears immediately. |
| `pause_bgm()` / `resume_bgm()` | Pauses or resumes music without stopping it. |
| `get_current_bgm_tag()` / `get_bgm_phase()` / `is_bgm_playing()` / `is_bgm_paused()` | Inspect BGM state. `BgmPhase` is `NONE`, `INTRO`, `LOOP`, or `END`. |
| `play_room_tone(tag, fade_duration)` | Starts or crossfades a tagged room tone on the `RoomTone` bus using an equal-power curve, so both beds stay audible during the transition. An empty tag stops it. |
| `stop_room_tone(fade_duration, hard_stop)` | Fades out the current room tone; `hard_stop` clears immediately. |
| `pause_room_tone()` / `resume_room_tone()` | Pauses or resumes room tone playback. |
| `push_room_tone(tag, fade_duration, source)` | Adds a zone request to the room tone stack and crossfades to its tag. Duplicates from the same `source` are ignored. |
| `pop_room_tone(source)` / `pop_room_tone_tag(tag)` | Removes zone requests and crossfades back to the previous tone, or fades to silence when the stack empties. |
| `clear_room_tone_stack(fade_duration)` / `get_room_tone_stack()` / `get_room_tone_stack_size()` | Reset or inspect active zone requests. |
| `get_current_room_tone_tag()` / `is_room_tone_playing()` / `is_room_tone_paused()` | Inspect room tone state. |
| `set_bus_volume_linear(bus, value)` / `get_bus_volume_linear(bus)` | Convert between 0.0–1.0 slider values and bus dB. |
| `save_audio_settings()` / `load_audio_settings()` | Write/read `Constants.AUDIO_SETTINGS_PATH` (`user://audio_settings.cfg`). Loading also happens automatically on ready. |
| `sfx_played`, `sfx_stopped`, `bgm_started`, `bgm_stopped`, `bgm_paused`, `bgm_resumed`, `bgm_phase_changed`, `room_tone_started`, `room_tone_stopped`, `room_tone_paused`, `room_tone_resumed`, `bus_volume_changed` | Signals for UI or gameplay reactions. |

Quick examples:

```gdscript
# Play a one-shot or positional effect.
AudioManager.play_sfx("jump")
AudioManager.play_sfx_at_2d("impact", global_position)
AudioManager.play_sfx_at_3d("footstep", get_node("FootAnchor"))

# Crossfade music and react to phase changes.
AudioManager.bgm_phase_changed.connect(_on_bgm_phase_changed)
AudioManager.play_bgm("level_theme", 1.5)

# Crossfade room tones directly, or let a level area manage the stack.
AudioManager.play_room_tone("wind", 2.0)
AudioManager.push_room_tone("cave", 1.0, self)  # call pop_room_tone(self) on exit

# Drive the game shell from your own buttons.
GameManager.start_game("res://scenes/level_01.tscn")
GameManager.pause_game()
GameManager.resume_game()
GameManager.back_to_menu()
```

### Debug autoload

`Debug` is hidden in release builds. Add a temporary line from any script:

```gdscript
Debug.set_stat("Enemies", enemies.size())
Debug.clear_stat("Enemies")
```

Add a line that recalculates itself on every refresh:

```gdscript
Debug.add_provider("Score", func(): return score)
Debug.remove_provider("Score")
```

Built-in lines cover FPS, game state, current scene, BGM, RoomTone (with stack
depth), and active SFX count. To add another built-in line, add one
`add_provider()` call in `scripts/managers/debug.gd`.

## Event bus

`EventBus` is a signal-only autoload. It holds no state and implements no
logic, so a gameplay object can announce something without knowing which other
objects care:

```gdscript
# enemy.gd
func die() -> void:
	EventBus.player_died.emit(self)
	queue_free()

# hud.gd
func _ready() -> void:
	EventBus.score_changed.connect(_on_score_changed)

func _on_score_changed(score: int) -> void:
	score_label.text = str(score)
```

The template ships with five starter signals — `player_died`, `health_changed`,
`score_changed`, `item_collected`, and `level_completed` — that you should
replace or extend in `scripts/managers/event_bus.gd`.

Keep a signal on its owner when one exists: game-flow changes belong on
`GameManager.state_changed`, audio changes on `AudioManager.bus_volume_changed`,
and so on. Use `EventBus` for gameplay events that cross systems or have no
single owner. Signals emit synchronously; connect listeners in `_ready()` and
use `CONNECT_DEFERRED` if an emit can free a listening node mid-signal.

## Constants

`Constants` holds values the codebase agrees on: scene and resource paths,
config paths, settings defaults, and the overlay panel group name. Read them
from any script as `Constants.MAIN_GAME_SCENE`. Values meant to be tuned per
game stay as `@export` properties on their manager (for example, the
`AudioManager` bus names).

## Settings panel

`scenes/settings_panel.tscn` is shared by the main menu and the pause menu. It
covers master, SFX, Music and Room Tone volume, fullscreen, VSync, FPS cap, and a reset button. Audio values go
through `AudioManager`; video values are stored in `user://video_settings.cfg`.
The pause menu also has a Controls overlay in `scenes/help_panel.tscn` with
placeholder text to replace.

## Optional shader warmup

`scenes/shader_warmup.tscn` is an optional loading-style screen that runs **once**
before `Constants.MAIN_GAME_SCENE` when starting from `GameManager.start_game()`.
It scans project resources for shaders/materials, then renders them sequentially
in a tiny in-frustum viewport while showing a progress bar. This is mainly useful
for WebGL exports where first-use shader compilation can cause stutter.

### How it works

- `GameManager.start_game()` routes the first main-game start through
  `Constants.SHADER_WARMUP_SCENE`, then warmup hands off to the queued target.
- The warmup scene scans `res://` for `.gdshader`, `.material`, `.tres`, `.res`,
  `.tscn`, and `.scn` resources and inspects packed scenes for embedded
  materials/shaders without instantiating them.
- Each discovered item is shown for `warmup_frames_per_item` frames (default 2),
  so rendering actually happens in the camera frustum.
- To the player the screen stays quiet and visual-free: the tiny render viewport
  is fully transparent and all audio buses are muted while warmup runs, then the
  previous bus mute states are restored before gameplay starts. Audio players in
  `extra_scenes` are also stopped/cleared as they are instanced.

### Add / customize warmup items

- Auto-scan covers most project shaders/materials, including embedded scene
  materials.
- For runtime-only or special cases, add resources to the warmup scene Inspector:
  - `extra_resources`: `Shader`, `ShaderMaterial`, `Material`, etc.
  - `extra_scenes`: `PackedScene`s instantiated inside the warmup viewport.
- Adjust `warmup_frames_per_item` if a platform/browser needs more frames.

### Disable or remove

- **Disable quickly:** make `Constants.SHADER_WARMUP_SCENE` point to a missing
  path, or remove/rename `scenes/shader_warmup.tscn`; `GameManager` only uses it
  when the file exists.
- **Remove completely:** delete `scenes/shader_warmup.tscn` and
  `scripts/shader_warmup.gd`, remove `SHADER_WARMUP_SCENE` from
  `scripts/managers/constants.gd`, and remove the warmup hook/fields from
  `scripts/managers/game_manager.gd`.

This warmup is intentionally not used for other scene transitions.

## Optional first-person controller

The template ships with a reusable FPS controller copied in from the MSI Game
Jam 2026 project and decoupled from that game's systems.

| File | Purpose |
| --- | --- |
| `scenes/first_person_player.tscn` | Ready-to-instance `CharacterBody3D` with capsule, camera rig, interaction raycast and crosshair. |
| `scripts/first_person_player.gd` | `PlayerController` movement, look, jump, head bob and interaction logic. |
| `sprites/dot.png`, `sprites/dot_hole.png` | Focused / unfocused crosshair textures. |
| `scenes/fps_demo.tscn` | Small standalone demo with a floor, light and a test interactable. |
| `scripts/fps_demo_interactable.gd` | Duck-typed demo target used by the demo scene. |

Instance `scenes/first_person_player.tscn` in any 3D level. It joins the
`player` group automatically, so room tone areas and other systems find it
without extra setup. Mouse capture follows `GameManager`: the cursor is hidden
while playing and released on pause/menu; the controller does not handle Escape
itself. The demo scene sets `ignore_game_manager_state = true` so it also works
when launched directly from the editor with F6.

### Required input actions

Add these in **Project Settings → Input Map** (the source jam project used the
same names):

| Action | Suggested key |
| --- | --- |
| `move_left` | A |
| `move_right` | D |
| `move_forward` | W |
| `move_back` | S |
| `jump` | Space |
| `run` | Shift |
| `dash` | Q |
| `zoom` | Right Mouse Button (optional) |

`interact` (E / left mouse) is already defined. Do not add `escape` or
`exit_minigame`; those were game-specific and are no longer used. Missing
movement actions make the controller stand still rather than error, and a
missing `zoom` action simply disables FOV zoom.

### Tuning and API

Tune movement in the Inspector: `speed`, `run_multiplier`,
`ground_acceleration`, `ground_deceleration`, `air_control` and `sprint_ramp`.
Dash defaults to 15 units/second for 0.75 seconds, traveling in the direction
the player faces; tune `dash_speed` and `dash_duration` in the Inspector. Player
controls are locked during a dash, while the pause/menu shortcut, gravity and
collision handling remain active.
Jump feel has `jump_force`, `coyote_time` and `jump_buffer_time`. Camera polish
is under `Head Bob` and `Polish`: `headbob_enabled`, `headbob_frequency`,
`headbob_vertical`, `headbob_lateral`, `headbob_roll`, `headbob_blend_time`,
`landing_dip`, `sprint_fov_kick` and `fov_smoothing`.

The **Settings → Head Bob** checkbox overrides `headbob_enabled` at runtime and
is saved in `user://player_settings.cfg`. The controller also emits
`EventBus.headbob_setting_changed(enabled)`, so a fork can drive the toggle
from its own UI.

Public methods: `set_camera_fov()`, `zoom_camera()`, `enable_zoom()`,
`disable_zoom()`, `show_mouse()` and `check_interactions()`. Set
`receives_input = false` or `can_move = false` to freeze the player without
freeing it. For a camera takeover, reparent the exported `camera_pivot`; the
controller keeps yaw/pitch working from either parent.

Interactions are duck-typed: any collider with `interact(player)`,
`highlight()` and `unhighlight()` is highlighted by the raycast. The controller
emits `interaction_target_changed(target)` (null when focus is lost),
`footstep()` and `landed(impact_speed)`. Optional `footstep_tag` / `land_tag`
exports play tagged SFX through `AudioManager` only when a tag is set.

The VHS shader and minigame hooks from the source project are intentionally not
included. Add your own post-processing or camera-takeover logic in the fork.

To remove the controller, delete the files listed above and the corresponding
input actions; nothing else in the template depends on them.

## Audio library

Sounds are data resources, not hardcoded paths:

- `scripts/audio/sfx.gd` defines `SFX`: one or more streams, a unique `tag`, variation
  mode, pitch/volume, optional random start offset, and 2D/3D spatial settings.
- `scripts/audio/music.gd` defines `Music`: a `tag`, a normal or looped playback type,
  and optional intro/loop/outro streams with pitch and volume.
- `scripts/audio/room_tone.gd` defines `RoomTone`: a `tag`, one looping stream,
  pitch and volume for an ambient bed. No intro/loop/outro phases.
- `scripts/audio/audio_library.gd` defines `AudioLibrary`, stored at
  `resources/audio_library.tres`. `AudioManager` looks up tags here.

Use the **Audio Library** editor dock to drag in audio files to automatically create
a new SFX/Music/Room Tone entry, add/duplicate/delete entries manually, set tags and
keywords, search and preview through a selected bus with a level meter.
Changes are saved back to the resource. Non-looping room tone streams are flagged
in the list because they will be restarted seamlessly by the manager.

### Room tone trigger areas

Instance `scenes/room_tone_area.tscn` in a level, set its `room_tone_tag` and
`fade_duration`, and resize its `CollisionShape3D`. The area pushes its tag onto
`AudioManager`'s zone stack while a node in the `player` group (a `PhysicsBody3D`) overlaps it; 
on exit the previous tone is crossfaded back in. 
Overlapping areas restore correctly because the stack is ordered by entry time. 
Change `player_group` if your player uses a different group, 
or set `restore_on_exit = false` for a one-shot zone.

Bus names come from `default_bus_layout.tres`: `Master`, `SFX`, `Music` and
`RoomTone` by default. If you rename them, update `AudioManager.master_bus`,
`AudioManager.sfx_bus`, `AudioManager.bgm_bus` and `AudioManager.room_tone_bus`
on the autoload as well. The settings panel reads those exported names
automatically.

## After forking checklist

- [ ] Change the project name in **Project Settings → Application → Config → Name** and replace `icon.svg`.
- [ ] Replace the `GAME JAM TEMPLATE` title and button labels in `scenes/main_menu.tscn`.
- [ ] Build the game in `scenes/main.tscn`; change its root from `Node` to `Node2D` or `Node3D` if needed.
- [ ] Remove or repurpose the `Back to Menu` demo button in `scenes/main.tscn`.
- [ ] Replace the sample files in `sounds/` and rebuild `resources/audio_library.tres` with your own unique tags.
- [ ] Update or remove demo tags (`wow`, `fart`, `stone`, `amen`, `bm`, `demo_stone`, `demo_drums`) and the `F10` audio test scene if you do not need them.
- [ ] Verify `Master`, `SFX`, `Music` and `RoomTone` buses exist and match `AudioManager.master_bus` / `sfx_bus` / `bgm_bus` / `room_tone_bus`.
- [ ] Import your room tone files with looping enabled and put your player node in the `player` group (or set `player_group` on each trigger area).
- [ ] Confirm `EventBus`, `Constants`, `AudioManager`, `GameManager` and `Debug` are enabled in **Project Settings → Autoload**, with `EventBus` and `Constants` first.
- [ ] Replace or remove the starter signals in `scripts/managers/event_bus.gd` and point your UI/gameplay at the events you need.
- [ ] Update `Constants` paths and defaults if you rename scenes, resources, or settings files.
- [ ] Confirm `Audio Manager Editor` is enabled in **Project Settings → Plugins**.
- [ ] Wire your UI callbacks to `GameManager.start_game()`, `pause_game()`, `resume_game()`, `back_to_menu()`, `restart_game()`, and `quit_game()`.
- [ ] If using the FPS controller, add its input actions and check `scenes/fps_demo.tscn`; otherwise delete the controller files listed above.
- [ ] Test: menu → Play, `Esc` pause/resume, Settings sliders, `F10`, Back to Menu and volume persistence after restarting the project.
