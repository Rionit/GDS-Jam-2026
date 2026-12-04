extends GutTest

const PLAYER_SCENE: PackedScene = preload("res://scenes/first_person_player.tscn")
const DASH_SPEED: float = 15.0
const DASH_DURATION: float = 0.75

class Interactable extends Node:
	var interaction_count: int = 0

	func interact(_player: Node) -> void:
		interaction_count += 1


func before_each() -> void:
	if get_tree().paused:
		GameManager.resume_game()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func after_each() -> void:
	if get_tree().paused:
		GameManager.resume_game()
	Input.action_release(&"move_back")
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func test_dash_blocks_player_inputs_for_its_duration_and_allows_menu_toggle() -> void:
	var player := _add_player()
	player._input(_action_event(&"dash"))
	assert_true(player.is_dashing)

	var interactable := Interactable.new()
	add_child_autofree(interactable)
	player.current_interaction = interactable

	player._input(_action_event(&"jump"))
	player._input(_action_event(&"interact"))
	player._input(_action_event(&"zoom"))
	var mouse_motion := InputEventMouseMotion.new()
	mouse_motion.relative = Vector2(30.0, 0.0)
	player._input(mouse_motion)

	assert_eq(player._jump_buffer_timer, 0.0)
	assert_eq(interactable.interaction_count, 0)
	assert_false(player.is_zoomed_in)
	assert_eq(player._mouse_motion, Vector2.ZERO)

	await get_tree().create_timer(DASH_DURATION * 0.7).timeout
	assert_true(player.is_dashing)
	player._input(_action_event(&"jump"))
	player._input(_action_event(&"interact"))
	assert_eq(player._jump_buffer_timer, 0.0)
	assert_eq(interactable.interaction_count, 0)

	var previous_state := GameManager.get_state()
	GameManager._set_state(GameManager.State.PLAYING)
	var cancel_event := _action_event(&"ui_cancel")
	player._input(cancel_event)
	GameManager._unhandled_input(cancel_event)
	assert_eq(GameManager.get_state(), GameManager.State.PAUSED)
	GameManager.resume_game()
	GameManager._set_state(previous_state)

	await get_tree().create_timer(DASH_DURATION * 0.4).timeout
	assert_false(player.is_dashing)
	player._input(_action_event(&"jump"))
	assert_gt(player._jump_buffer_timer, 0.0)


func test_dash_maintains_forward_speed_until_duration_expires() -> void:
	var player := _add_player()
	player._input(_action_event(&"dash"))
	Input.action_press(&"move_back")

	for _frame in range(40):
		await get_tree().physics_frame
		await get_tree().process_frame
		assert_true(player.is_dashing)
		assert_almost_eq(Vector2(player.velocity.x, player.velocity.z).length(), DASH_SPEED, 0.1)
		assert_lt(player.velocity.z, 0.0)

	await get_tree().create_timer(0.2).timeout
	assert_false(player.is_dashing)
	Input.action_release(&"move_back")


func test_dash_does_not_move_player_through_a_collidable_wall() -> void:
	var player := _add_player()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.position = Vector3(0.0, 1.0, -1.0)
	var wall_shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(4.0, 4.0, 0.2)
	wall_shape.shape = box_shape
	wall.add_child(wall_shape)
	add_child_autofree(wall)

	player._input(_action_event(&"dash"))
	await get_tree().create_timer(0.3).timeout

	assert_true(player.is_dashing)
	assert_lt(player.global_position.z, -0.2)
	assert_gt(player.global_position.z, -1.3)


func _add_player() -> PlayerController:
	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.ignore_game_manager_state = true
	player.headbob_enabled = false
	add_child_autofree(player)
	return player


func _action_event(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event
