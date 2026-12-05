extends GutTest

const ENEMY_SCRIPT = preload("res://scripts/enemies/enemy.gd")
const POOP_SCRIPT = preload("res://scripts/features/poop.gd")
const NAVIGATION_SCENE = preload("res://scenes/test_navigation_scene.tscn")

class ChaseTarget extends CharacterBody3D:
	pass


class ChasePlayer extends PlayerController:
	func _ready() -> void:
		pass


func test_patrol_includes_enemy_as_first_point_and_open_route_reverses() -> void:
	var path := Path3D.new()
	var curve := Curve3D.new()
	curve.add_point(Vector3.ZERO)
	curve.add_point(Vector3(2.0, 0.0, 0.0))
	curve.add_point(Vector3(4.0, 0.0, 0.0))
	path.curve = curve
	add_child_autofree(path)

	var enemy := ENEMY_SCRIPT.new() as Enemy
	enemy.position = Vector3.ZERO
	enemy.patrol_path = path
	enemy.patrol_path_open = true
	enemy.set_physics_process(false)
	add_child_autofree(enemy)

	assert_eq(enemy._patrol_points.size(), 3)
	assert_eq(enemy._patrol_points[0], Vector3.ZERO)
	assert_false(path.curve.closed)

	enemy._patrol_index = 2
	enemy._advance_patrol_index()
	assert_eq(enemy._patrol_index, 1)
	enemy._advance_patrol_index()
	assert_eq(enemy._patrol_index, 0)
	enemy._advance_patrol_index()
	assert_eq(enemy._patrol_index, 1)

	enemy.patrol_path_open = false
	assert_true(path.curve.closed)
	enemy._patrol_index = 2
	enemy._advance_patrol_index()
	assert_eq(enemy._patrol_index, 0)


func test_patrol_return_point_is_projected_and_clamped_to_current_segment() -> void:
	var path := Path3D.new()
	var curve := Curve3D.new()
	curve.add_point(Vector3.ZERO)
	curve.add_point(Vector3(4.0, 0.0, 0.0))
	curve.add_point(Vector3(8.0, 0.0, 0.0))
	path.curve = curve
	add_child_autofree(path)

	var enemy := ENEMY_SCRIPT.new() as Enemy
	enemy.patrol_path = path
	enemy.set_physics_process(false)
	add_child_autofree(enemy)
	enemy._patrol_index = 2
	enemy.global_position = Vector3(6.0, 2.0, 1.0)

	assert_eq(
		enemy._get_nearest_point_on_current_patrol_segment(),
		Vector3(6.0, 0.0, 0.0)
	)

	enemy.global_position = Vector3(10.0, 0.0, 0.0)
	assert_eq(
		enemy._get_nearest_point_on_current_patrol_segment(),
		Vector3(8.0, 0.0, 0.0)
	)

	enemy._patrol_index = 1
	enemy._patrol_direction = -1
	enemy.global_position = Vector3(6.0, 2.0, 0.0)
	assert_eq(
		enemy._get_nearest_point_on_current_patrol_segment(),
		Vector3(6.0, 0.0, 0.0)
	)

	enemy.patrol_path_open = false
	enemy._patrol_index = 0
	assert_eq(
		enemy._get_nearest_point_on_current_patrol_segment(),
		Vector3(6.0, 0.0, 0.0)
	)


func test_target_priority_is_non_player_then_player_then_poop() -> void:
	var enemy = _create_enemy()
	var non_player := ChaseTarget.new()
	non_player.add_to_group(&"enemy_target")
	var player := ChasePlayer.new()
	player.add_to_group(&"player")
	var poop := POOP_SCRIPT.new() as Poop
	poop.duration = 1000.0
	add_child_autofree(poop)
	add_child_autofree(non_player)
	add_child_autofree(player)

	enemy._on_spotting_area_entered(non_player)
	assert_eq(enemy.current_target, non_player)

	enemy.movement_state = Enemy.MovementState.ACTING
	enemy._on_spotting_area_entered(player)
	enemy.on_poop_detected(poop)
	enemy.change_target_or_return()
	assert_eq(enemy.current_target, player)
	assert_eq(enemy.queued_player, null)

	enemy.change_target_or_return()
	assert_eq(enemy.current_target, poop)


func test_leaving_detection_range_returns_enemy_to_guard_position() -> void:
	var enemy := _create_enemy()
	var target := ChaseTarget.new()
	target.add_to_group(&"enemy_target")
	add_child_autofree(target)

	enemy._on_spotting_area_entered(target)
	assert_eq(enemy.current_target, target)
	enemy.movement_state = Enemy.MovementState.CHASING
	enemy._on_spotting_area_exited(target)
	assert_null(enemy.current_target)
	assert_eq(enemy.movement_state, Enemy.MovementState.RETURNING)
	assert_true(enemy._return_to_guard)


func test_poop_exit_returns_enemy_to_guard_position() -> void:
	var enemy := _create_enemy()
	var poop := POOP_SCRIPT.new() as Poop
	poop.duration = 1000.0
	add_child_autofree(poop)

	enemy.chase_poop(poop)
	enemy.movement_state = Enemy.MovementState.CHASING
	enemy.on_poop_exited(poop)

	assert_null(enemy.current_target)
	assert_eq(enemy.movement_state, Enemy.MovementState.RETURNING)
	assert_true(enemy._return_to_guard)


func test_cuckoo_anger_scales_speed_and_escalates_to_player_chase() -> void:
	var enemy := _create_enemy()
	enemy.movement_speed = 4.0
	var player := ChasePlayer.new()
	add_child_autofree(player)
	player.global_position = Vector3(4.0, 0.0, 2.0)

	enemy.get_cucked(player)
	assert_eq(enemy.anger_level, 1)
	assert_eq(enemy.movement_state, Enemy.MovementState.INVESTIGATING)
	assert_eq(enemy.navigation_agent.target_position, player.global_position)
	assert_eq(enemy._get_effective_movement_speed(), 4.0)

	player.global_position = Vector3(6.0, 0.0, 3.0)
	enemy.get_cucked(player)
	assert_eq(enemy.anger_level, 2)
	assert_eq(enemy.navigation_agent.target_position, player.global_position)
	assert_eq(enemy._get_effective_movement_speed(), 6.0)

	enemy.get_cucked(player)
	assert_eq(enemy.anger_level, 3)
	assert_eq(enemy.movement_state, Enemy.MovementState.CHASING)
	assert_eq(enemy.current_target, player)
	assert_eq(enemy._get_effective_movement_speed(), 16.0)

	enemy.get_cucked(player)
	assert_eq(enemy.anger_level, 3)


func test_cuckoo_response_waits_then_returns_to_guard_and_resets_anger() -> void:
	var enemy := _create_enemy()
	var player := ChasePlayer.new()
	add_child_autofree(player)
	player.global_position = Vector3(2.0, 0.0, 0.0)

	enemy.get_cucked(player)
	enemy.global_position = player.global_position
	enemy._physics_process(0.0)
	assert_eq(enemy.movement_state, Enemy.MovementState.WAITING_FOR_CUCKOO)

	enemy._physics_process(enemy.cuckoo_wait_time)
	assert_eq(enemy.movement_state, Enemy.MovementState.RETURNING)

	enemy.global_position = enemy._guard_position
	enemy._physics_process(0.0)
	assert_eq(enemy.movement_state, Enemy.MovementState.GUARDING)
	assert_eq(enemy.anger_level, 0)


func test_cuckoo_response_returns_to_projected_patrol_point_and_resets_anger() -> void:
	var path := Path3D.new()
	var curve := Curve3D.new()
	curve.add_point(Vector3.ZERO)
	curve.add_point(Vector3(4.0, 0.0, 0.0))
	curve.add_point(Vector3(8.0, 0.0, 0.0))
	path.curve = curve
	add_child_autofree(path)

	var enemy := ENEMY_SCRIPT.new() as Enemy
	enemy.patrol_path = path
	enemy.set_physics_process(false)
	add_child_autofree(enemy)
	enemy.global_position = Vector3(2.0, 0.0, 0.0)

	var player := ChasePlayer.new()
	add_child_autofree(player)
	player.global_position = Vector3(6.0, 0.0, 0.0)

	enemy.get_cucked(player)
	enemy.global_position = player.global_position
	enemy._physics_process(0.0)
	enemy._physics_process(enemy.cuckoo_wait_time)
	assert_eq(enemy.movement_state, Enemy.MovementState.RETURNING)
	assert_false(enemy._return_to_guard)
	assert_eq(enemy.navigation_agent.target_position, Vector3(4.0, 0.0, 0.0))

	enemy.global_position = enemy._patrol_return_position
	enemy._physics_process(0.0)
	assert_eq(enemy.movement_state, Enemy.MovementState.PATROLLING)
	assert_eq(enemy.anger_level, 0)


func test_chase_exit_returns_to_projected_patrol_point_and_resumes_route() -> void:
	var path := Path3D.new()
	var curve := Curve3D.new()
	curve.add_point(Vector3.ZERO)
	curve.add_point(Vector3(4.0, 0.0, 0.0))
	curve.add_point(Vector3(8.0, 0.0, 0.0))
	path.curve = curve
	add_child_autofree(path)

	var enemy := ENEMY_SCRIPT.new() as Enemy
	enemy.patrol_path = path
	enemy.patrol_path_open = true
	enemy.target_groups = [&"enemy_target"]
	enemy.set_physics_process(false)
	add_child_autofree(enemy)

	var player := Node3D.new()
	player.add_to_group(&"enemy_target")
	add_child_autofree(player)
	enemy.global_position = Vector3(2.0, 0.0, 0.0)
	enemy._on_spotting_area_entered(player)
	assert_true(enemy._resume_patrol_after_chase)

	enemy.global_position = Vector3(7.0, 0.0, 0.0)
	enemy.movement_state = Enemy.MovementState.CHASING
	enemy._on_spotting_area_exited(player)

	assert_eq(enemy.movement_state, Enemy.MovementState.RETURNING)
	assert_false(enemy._return_to_guard)
	assert_eq(enemy.navigation_agent.target_position, Vector3(4.0, 0.0, 0.0))

	enemy.global_position = enemy._patrol_return_position
	enemy._physics_process(0.0)
	assert_eq(enemy.movement_state, Enemy.MovementState.PATROLLING)
	assert_eq(enemy._patrol_index, 1)
	assert_eq(enemy.navigation_agent.target_position, enemy._patrol_points[enemy._patrol_index])


func test_navigation_scene_enemy_moves_along_navmesh_patrol() -> void:
	var scene := NAVIGATION_SCENE.instantiate()
	add_child_autofree(scene)
	var enemy := scene.get_node("Enemy") as Enemy
	var start_position: Vector3 = enemy.global_position

	for _frame in range(90):
		await get_tree().physics_frame

	assert_eq(enemy.movement_state, Enemy.MovementState.PATROLLING)
	assert_gt(enemy.global_position.distance_to(start_position), 0.5)


func _create_enemy() -> Enemy:
	var enemy := ENEMY_SCRIPT.new() as Enemy
	enemy.target_groups = [&"player", &"enemy_target", &"poop"]
	enemy.set_physics_process(false)
	add_child_autofree(enemy)
	return enemy
