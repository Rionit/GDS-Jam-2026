extends GutTest

const IN_GAME_UI_SCENE: PackedScene = preload("res://scenes/ingame_ui.tscn")
const LEVEL_OVER_UI_SCENE: PackedScene = preload("res://scenes/level_over_ui.tscn")

var _previous_death_count: int
var _previous_state: int
var _tree_was_paused: bool
var _previous_current_scene: Node
var _temporary_current_scene: Node


func before_each() -> void:
	_previous_death_count = GameManager.deaths_this_run
	_previous_state = GameManager.state
	_tree_was_paused = get_tree().paused
	_previous_current_scene = get_tree().current_scene
	get_tree().paused = false
	GameManager.death_screen.hide()


func after_each() -> void:
	GameManager._prepare_scene_change()
	GameManager._set_state(_previous_state)
	GameManager.deaths_this_run = _previous_death_count
	GameManager.death_count_changed.emit(_previous_death_count)
	get_tree().paused = _tree_was_paused
	get_tree().current_scene = _previous_current_scene
	if is_instance_valid(_temporary_current_scene):
		_temporary_current_scene.queue_free()
		_temporary_current_scene = null


func test_ingame_hud_shows_and_updates_run_deaths() -> void:
	GameManager.deaths_this_run = 4
	var ui := IN_GAME_UI_SCENE.instantiate() as InGameUI
	add_child_autofree(ui)
	await wait_process_frames(1)

	assert_eq(ui.times_died_label.text, "Times extinct: 4")
	GameManager.deaths_this_run = 5
	GameManager.death_count_changed.emit(5)
	assert_eq(ui.times_died_label.text, "Times extinct: 5")


func test_level_over_ui_shows_deaths_and_respects_next_level_toggle() -> void:
	GameManager.deaths_this_run = 7
	var ui := LEVEL_OVER_UI_SCENE.instantiate() as LevelOverUI
	add_child_autofree(ui)
	await wait_process_frames(1)

	ui.show_level_complete("res://scenes/levels/level_1.tscn")
	assert_true(ui.visible)
	assert_eq(ui.times_died_label.text, "7")
	assert_eq(ui.times_died_header.text, "Times extinct:")
	assert_true(ui.next_level_button.visible)
	assert_true(ui.level_complete_panel.visible)
	assert_false(ui.endgame_screen.visible)
	assert_false(ui.endgame_image.visible)
	assert_true(ui.next_level_button.disabled)
	assert_eq(ui.times_died_label.modulate.a, 0.0)
	assert_eq(ui.next_level_button.modulate.a, 0.0)

	await get_tree().create_timer(0.4, true).timeout
	assert_almost_eq(ui.times_died_label.modulate.a, 1.0, 0.01)
	assert_gt(ui.next_level_button.modulate.a, 0.0)
	assert_eq(ui.main_menu_button.modulate.a, 0.0)
	assert_true(ui.next_level_button.disabled)

	await get_tree().create_timer(0.9, true).timeout
	assert_false(ui.next_level_button.disabled)
	assert_almost_eq(ui.exit_game_button.modulate.a, 1.0, 0.01)

	ui.has_next_level = false
	ui.show_level_complete("res://scenes/levels/level_1.tscn")
	assert_false(ui.next_level_button.visible)
	assert_true(ui.endgame_image.visible)

	ui.has_next_level = true
	ui.show_level_complete("")
	assert_false(ui.next_level_button.visible)
	assert_true(ui.endgame_image.visible)


func test_level_over_ui_shows_endgame_image_when_next_level_path_is_empty() -> void:
	var ui := LEVEL_OVER_UI_SCENE.instantiate() as LevelOverUI
	add_child_autofree(ui)
	await wait_process_frames(1)

	ui.show_level_complete("")

	assert_true(ui.visible)
	assert_true(ui.endgame_image.visible)
	assert_true(ui.endgame_screen.visible)
	assert_false(ui.level_complete_panel.visible)
	assert_false(ui.dim_background.visible)
	assert_false(ui.next_level_button.visible)
	assert_eq(ui.endgame_screen.modulate, Color.BLACK)
	var thanks_label := ui.endgame_screen.get_node("ThanksForPlaying") as Label
	assert_eq(thanks_label.text, "THANKS FOR PLAYING")
	assert_eq(thanks_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER)
	assert_gt(
		ui.endgame_main_menu_button.custom_minimum_size.y,
		ui.main_menu_button.custom_minimum_size.y
	)

	await get_tree().create_timer(0.5, true).timeout
	assert_almost_eq(ui.endgame_screen.modulate.r, 0.5, 0.15)
	await get_tree().create_timer(0.6, true).timeout
	assert_eq(ui.endgame_screen.modulate, Color.WHITE)


func test_kill_player_increments_death_count_only_once() -> void:
	GameManager.deaths_this_run = 2
	GameManager._set_state(GameManager.State.PLAYING)

	GameManager.kill_player("unit test", "test")
	assert_eq(GameManager.deaths_this_run, 3)
	GameManager.kill_player("duplicate call", "dup")
	assert_eq(GameManager.deaths_this_run, 3)

	await get_tree().create_timer(1.1, true).timeout


func test_completing_a_level_pauses_gameplay() -> void:
	GameManager._set_state(GameManager.State.PLAYING)

	assert_true(GameManager.complete_level())
	assert_true(get_tree().paused)
	assert_eq(GameManager.state, GameManager.State.LEVEL_COMPLETE)


func test_finish_line_shows_player_level_over_ui() -> void:
	_temporary_current_scene = LEVEL_OVER_UI_SCENE.instantiate()
	get_tree().root.add_child(_temporary_current_scene)
	get_tree().current_scene = _temporary_current_scene

	var player := CharacterBody3D.new()
	player.add_to_group(&"player")
	var canvas := CanvasLayer.new()
	canvas.name = "CanvasLayer"
	var level_over_ui := LEVEL_OVER_UI_SCENE.instantiate() as LevelOverUI
	level_over_ui.name = "LevelOverUI"
	canvas.add_child(level_over_ui)
	player.add_child(canvas)
	add_child_autofree(player)

	var finish_line := FinishLine.new()
	finish_line.next_level_scene_path = "res://scenes/levels/level_3.tscn"
	add_child_autofree(finish_line)
	GameManager._set_state(GameManager.State.PLAYING)

	finish_line._on_body_entered(player)

	assert_eq(GameManager.state, GameManager.State.LEVEL_COMPLETE)
	assert_true(get_tree().paused)
	assert_true(level_over_ui.visible)
	assert_true(level_over_ui.next_level_button.visible)
