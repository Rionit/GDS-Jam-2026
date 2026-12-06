extends Node

## High-level game-flow states.
enum State {
	MENU, ## No gameplay scene is active.
	PLAYING, ## A gameplay scene is active and the scene tree is running.
	DIALOGUE_PAUSE, ## Gameplay is frozen for dialogue/monologue.
	PAUSED, ## Gameplay is paused and the shared pause menu is visible.
	GAME_OVER, ## The player died and the death screen is visible.
	LEVEL_COMPLETE, ## Gameplay is paused and the level-complete screen is visible.
}

## Emitted after [code]state[/code] changes.
signal state_changed(state: State)
## Emitted when the current run's death count changes.
signal death_count_changed(death_count: int)

## Current state. Read it with [code]get_state()[/code] from other scripts.
var state: State = State.MENU
## Deaths accumulated during the current run, including retries and level transitions.
var deaths_this_run: int = 0
## The shared pause menu instance. Do not instance [code]pause_menu.tscn[/code] in game scenes.
var pause_menu: CanvasLayer
## The shared death screen instance. Do not instance [code]death_screen.tscn[/code] in game scenes.
var death_screen: CanvasLayer
var _mouse_mode_before_pause: int = Input.MOUSE_MODE_VISIBLE
var _state_before_pause: State = State.PLAYING
var _dialogue_freeze_active: bool = false
var _shader_warmup_done: bool = false
var _pending_game_scene_path: String = ""
var _current_death_type: String = ""
## Stable IDs of trap instances the player has already triggered/died to.
## Stored per-instance (not per trap type) and persisted to disk.
var _revealed_trap_ids: Dictionary = {}
var level_load_counts: Dictionary = {}
var last_death_type: StringName = StringName("")

var escape_locations : Array[Vector3] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_revealed_traps()

	pause_menu = load(Constants.PAUSE_MENU_SCENE).instantiate() as CanvasLayer
	pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_menu)
	pause_menu.hide()

	death_screen = load(Constants.DEATH_SCREEN_SCENE).instantiate() as CanvasLayer
	death_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(death_screen)
	death_screen.hide()

func _unhandled_input(event: InputEvent) -> void:
	# TODO: REMOVE ME OR USE ME FOR TESTING PURPOSES
	if OS.is_debug_build():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
			open_audio_test()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("pause"):
		if state == State.GAME_OVER or state == State.LEVEL_COMPLETE:
			return
		if _hide_visible_overlay():
			get_viewport().set_input_as_handled()
			return
		if state == State.PLAYING or state == State.DIALOGUE_PAUSE:
			pause_game()
			get_viewport().set_input_as_handled()
		elif state == State.PAUSED:
			resume_game()
			get_viewport().set_input_as_handled()

## Enables or disables gameplay freeze for dialogue/monologue.
func set_dialogue_pause(enabled: bool) -> void:
	if enabled:
		if _dialogue_freeze_active:
			return
		if state != State.PLAYING and state != State.PAUSED:
			return
		_dialogue_freeze_active = true
		if not get_tree().paused:
			get_tree().paused = true
		if state == State.PLAYING:
			_set_state(State.DIALOGUE_PAUSE)
		elif state == State.PAUSED:
			_state_before_pause = State.DIALOGUE_PAUSE
		return

	if not _dialogue_freeze_active:
		return
	_dialogue_freeze_active = false

	if state == State.PAUSED and _state_before_pause == State.DIALOGUE_PAUSE:
		_state_before_pause = State.PLAYING
		return

	if state == State.DIALOGUE_PAUSE:
		get_tree().paused = false
		_set_state(State.PLAYING)

## Starts the game by loading [code]scene_path[/code].
func start_game(scene_path: String = "") -> void:
	var path := scene_path if not scene_path.is_empty() else Constants.MAIN_GAME_SCENE
	if _should_run_shader_warmup(path):
		_shader_warmup_done = true
		_pending_game_scene_path = path
		_prepare_scene_change()
		_set_state(State.MENU)
		get_tree().change_scene_to_file(Constants.SHADER_WARMUP_SCENE)
		return
	_pending_game_scene_path = ""
	_prepare_scene_change()
	_set_state(State.PLAYING)
	get_tree().change_scene_to_file(path)
	
## Returns to [code]Constants.MAIN_MENU_SCENE[/code] and sets the state to [code]State.MENU[/code].
func back_to_menu() -> void:
	if deaths_this_run > 0:
		deaths_this_run = 0
		death_count_changed.emit(deaths_this_run)
	_prepare_scene_change()
	_set_state(State.MENU)
	get_tree().change_scene_to_file(Constants.MAIN_MENU_SCENE)

## Reloads the current scene from its path to restart gameplay.
func restart_game() -> void:
	var current := get_tree().current_scene
	if not current or current.scene_file_path.is_empty():
		push_warning("Cannot restart: no current scene path.")
		return
	start_game(current.scene_file_path)

## Opens [code]Constants.AUDIO_TEST_SCENE[/code] through [code]start_game()[/code].
func open_audio_test() -> void:
	start_game(Constants.AUDIO_TEST_SCENE)

## Pauses the tree, reveals the mouse cursor, and shows the shared pause menu.
##
## Works from [code]State.PLAYING[/code] or [code]State.DIALOGUE_PAUSE[/code].
func pause_game() -> void:
	if state != State.PLAYING and state != State.DIALOGUE_PAUSE:
		return
	_state_before_pause = state
	get_tree().paused = true
	_mouse_mode_before_pause = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	pause_menu.show()
	_set_state(State.PAUSED)

## Hides overlay panels and the pause menu, then restores the previous active state.
##
## Only works from [code]State.PAUSED[/code]. Keeps the game paused if returning to
## [code]State.DIALOGUE_PAUSE[/code].
func resume_game() -> void:
	if state != State.PAUSED:
		return
	_hide_all_overlays()
	pause_menu.hide()
	Input.set_mouse_mode(_mouse_mode_before_pause)

	if _state_before_pause == State.DIALOGUE_PAUSE and _dialogue_freeze_active:
		get_tree().paused = true
		_state_before_pause = State.PLAYING
		_set_state(State.DIALOGUE_PAUSE)
	else:
		get_tree().paused = false
		_state_before_pause = State.PLAYING
		_set_state(State.PLAYING)

## Kills the player and shows the game-over screen.
func kill_player(death_message: String, death_type: StringName, source: Node = null) -> void:
	if state == State.GAME_OVER or state == State.LEVEL_COMPLETE:
		return

	_dialogue_freeze_active = false
	_state_before_pause = State.PLAYING
	deaths_this_run += 1
	death_count_changed.emit(deaths_this_run)
	_current_death_type = death_type
	_set_state(State.GAME_OVER)

	var player := _resolve_player(source)
	if player and player.has_method("die"):
		player.die()
	else:
		EventBus.player_died.emit(player)

	EventBus.player_killed.emit(death_message, source)
	record_death(death_type)

	await get_tree().create_timer(1.0).timeout
	if state != State.GAME_OVER:
		return

	get_tree().paused = true
	_mouse_mode_before_pause = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if pause_menu:
		pause_menu.hide()
	_hide_all_overlays()
	if death_screen and death_screen.has_method("show_death"):
		death_screen.show_death(death_message)
		AudioManager.play_sfx("game_over")

## Pauses gameplay and transitions into the level-complete state.
func complete_level() -> bool:
	_dialogue_freeze_active = false
	_state_before_pause = State.PLAYING
	_hide_all_overlays()
	if pause_menu:
		pause_menu.hide()
	if death_screen:
		death_screen.hide()
	_mouse_mode_before_pause = Input.get_mouse_mode()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	_set_state(State.LEVEL_COMPLETE)
	AudioManager.play_sfx("level_complete")
	return true

## Returns true if this trap instance was revealed in a previous death.
func is_trap_revealed(trap_id: StringName) -> bool:
	return _revealed_trap_ids.has(String(trap_id))

## Marks a trap instance as revealed and persists it to disk.
func mark_trap_revealed(trap_id: StringName) -> void:
	var key := String(trap_id)
	if key.is_empty() or _revealed_trap_ids.has(key):
		return
	_revealed_trap_ids[key] = true
	_save_revealed_traps()

## Clears persisted trap knowledge. Useful for a fresh playthrough.
func clear_revealed_traps() -> void:
	_revealed_trap_ids.clear()
	_save_revealed_traps()

## Quits the game.
func quit_game() -> void:
	get_tree().quit()

## Returns the target scene queued behind the optional shader warmup scene.
func get_pending_game_scene_path() -> String:
	return _pending_game_scene_path

## Clears and returns the queued post-warmup scene path.
func consume_pending_game_scene_path() -> String:
	var path := _pending_game_scene_path
	_pending_game_scene_path = ""
	return path

func record_death(death_type: StringName) -> void:
	last_death_type = death_type

func record_level_load(level_key: StringName) -> int:
	var count: int = int(level_load_counts.get(level_key, 0)) + 1
	level_load_counts[level_key] = count
	return count

func get_level_load_count(level_key: StringName) -> int:
	return int(level_load_counts.get(level_key, 0))

func _should_run_shader_warmup(target_path: String) -> bool:
	return not _shader_warmup_done \
		and target_path == Constants.MAIN_GAME_SCENE \
		and ResourceLoader.exists(Constants.SHADER_WARMUP_SCENE)

## Returns the current [code]State[/code].
func get_state() -> State:
	return state

func _prepare_scene_change() -> void:
	_dialogue_freeze_active = false
	_state_before_pause = State.PLAYING
	get_tree().paused = false
	if state == State.PAUSED or state == State.DIALOGUE_PAUSE or state == State.GAME_OVER or state == State.LEVEL_COMPLETE:
		Input.set_mouse_mode(_mouse_mode_before_pause)
	_current_death_type = ""
	if pause_menu:
		pause_menu.hide()
	if death_screen:
		death_screen.hide()
	_hide_all_overlays()

func _hide_visible_overlay() -> bool:
	for panel in get_tree().get_nodes_in_group(Constants.OVERLAY_PANEL_GROUP):
		if panel is Control and panel.visible:
			panel.hide()
			return true
	return false

func _hide_all_overlays() -> void:
	for panel in get_tree().get_nodes_in_group(Constants.OVERLAY_PANEL_GROUP):
		if panel is Control:
			panel.hide()

func _resolve_player(source: Node) -> Node:
	if source and source.is_in_group("player"):
		return source
	return get_tree().get_first_node_in_group("player")

func _load_revealed_traps() -> void:
	_revealed_trap_ids.clear()
	var config := ConfigFile.new()
	if config.load(Constants.TRAP_KNOWLEDGE_PATH) != OK:
		return
	var ids: Array = config.get_value("traps", "revealed_ids", [])
	for id in ids:
		var key := String(id)
		if not key.is_empty():
			_revealed_trap_ids[key] = true

func _save_revealed_traps() -> void:
	var config := ConfigFile.new()
	config.set_value("traps", "revealed_ids", _revealed_trap_ids.keys())
	var err := config.save(Constants.TRAP_KNOWLEDGE_PATH)
	if err != OK:
		push_warning("GameManager: failed to save trap knowledge (%s)." % err)

func _set_state(next: State) -> void:
	state = next
	state_changed.emit(state)
