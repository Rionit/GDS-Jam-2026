extends Node

## Shared, immutable values used throughout the template. Registered as the
## `Constants` autoload, so any script can read them as `Constants.NAME`.
##
## Values a game should be able to tweak per-project belong in @export
## properties on the owning manager instead (for example AudioManager's bus
## names). This file is for paths, defaults, and names that code agrees on.

# --- Scenes ---

## Main menu loaded by [code]GameManager.back_to_menu()[/code].
const MAIN_MENU_SCENE: String = "res://scenes/main_menu.tscn"
## Default gameplay scene loaded by [code]GameManager.start_game()[/code].
const MAIN_GAME_SCENE: String = "res://scenes/levels/level_1.tscn"
## Audio demo scene opened with F10 in debug builds.
const AUDIO_TEST_SCENE: String = "res://scenes/demo_scenes/audio_test.tscn"
## Shared pause menu instanced once by [code]GameManager[/code].
const PAUSE_MENU_SCENE: String = "res://scenes/pause_menu.tscn"
## Shared death/game-over screen instanced once by [code]GameManager[/code].
const DEATH_SCREEN_SCENE: String = "res://scenes/death_screen.tscn"
## Optional shader warmup/loading scene shown once before [code]MAIN_GAME_SCENE[/code].
const SHADER_WARMUP_SCENE: String = "res://scenes/shader_warmup.tscn"

# --- Physics layers ---

## 3D physics layer reserved for camera occlusion bodies (e.g. tree trunk/crown).
const OCCLUDER_LAYER: int = 8
## Physics mask matching [constant OCCLUDER_LAYER].
const OCCLUDER_MASK: int = 1 << (OCCLUDER_LAYER - 1)

# --- Resources ---

## Audio library loaded by AudioManager when no library is assigned in the Inspector.
const AUDIO_LIBRARY_PATH: String = "res://resources/audio_library.tres"

# --- Saved settings ---

## File where AudioManager stores bus volumes.
const AUDIO_SETTINGS_PATH: String = "user://audio_settings.cfg"
## File where the settings panel stores video options.
const VIDEO_SETTINGS_PATH: String = "user://video_settings.cfg"
## File where known/revealed trap instances are stored (persists across crashes/restarts).
const TRAP_KNOWLEDGE_PATH: String = "user://trap_knowledge.cfg"

# --- Settings defaults ---

## Linear volume used for every bus when settings are reset.
const DEFAULT_VOLUME: float = 1.0
## Fullscreen default on a fresh install.
const DEFAULT_FULLSCREEN: bool = false
## VSync default on a fresh install.
const DEFAULT_VSYNC: bool = true
## FPS cap default; zero means uncapped.
const DEFAULT_MAX_FPS: int = 0
## FPS values offered by the settings panel.
const FPS_OPTIONS: Array[int] = [0, 30, 60, 120, 144]

# --- Debug ---

## Seconds between debug overlay refreshes.
const REFRESH_INTERVAL: float = 0.25

# --- Scene tree groups ---

## Group for overlay panels that GameManager hides before gameplay resumes.
const OVERLAY_PANEL_GROUP: String = "overlay_panel"
