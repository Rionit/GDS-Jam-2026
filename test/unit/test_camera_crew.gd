extends GutTest

const CAMERA_CREW_SCENE: PackedScene = preload("res://scenes/cameraCrew.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const NAVIGATION_FIXTURE_SCENE: PackedScene = preload("res://scenes/test_camera_crew_scene.tscn")


class RepulsionEnemy extends Enemy:
	var repulsed_count: int = 0

	func get_repulsed():
		repulsed_count += 1


func test_camera_crew_scene_inherits_enemy_behaviors_and_has_repulsion_area() -> void:
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	add_child_autofree(crew)

	assert_true(crew is Enemy)
	assert_not_null(crew._spotting_area)
	assert_not_null(crew.repulsion_area)
	assert_true(crew.repulsion_area.body_entered.is_connected(crew._on_repulsion_area_body_entered))
	assert_true(crew._checks_visibility)
	assert_eq(crew.sprite.texture.resource_path, "res://sprites/camera_crew/camera_crew.png")
	assert_true(crew.repulsion_targets.is_empty())


func test_player_chase_orbits_without_attacking_and_faces_player() -> void:
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	add_child_autofree(crew)
	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.set_physics_process(false)
	add_child_autofree(player)

	crew.global_position = Vector3(crew.orbit_radius * 0.5, 0.0, 0.0)
	crew.waypoint_stop_distance = crew.orbit_radius
	crew._orbit_target = Vector3(crew.orbit_radius, 0.0, 0.0)
	crew._has_orbit_target = true
	crew.chase_character(player)
	watch_signals(crew)
	crew._physics_process(0.0)

	assert_eq(crew.movement_state, Enemy.MovementState.CHASING)
	assert_true(crew.sprite.flip_h)
	assert_signal_emit_count(crew, "on_act", 0)

	crew.global_position.x = -crew.orbit_radius
	crew._face_player(player)
	assert_false(crew.sprite.flip_h)


func test_cuckoo_response_uses_sound_position_without_increasing_anger() -> void:
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	crew.set_physics_process(false)
	add_child_autofree(crew)
	var player := _add_player()
	player.global_position = Vector3(5.0, 0.0, 2.0)

	crew.get_cucked(player)

	assert_eq(crew.anger_level, 0)
	assert_eq(crew.movement_state, Enemy.MovementState.INVESTIGATING)
	assert_eq(crew._cuckoo_destination, player.global_position)
	assert_eq(crew.navigation_agent.target_position, player.global_position)


func test_poop_chase_uses_enemy_navigation_movement() -> void:
	_add_navigation_region()
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	crew.set_physics_process(false)
	add_child_autofree(crew)
	crew.global_position = Vector3(-1.0, 0.0, 0.0)

	var poop := Poop.new()
	poop.duration = 1000.0
	add_child_autofree(poop)
	poop.global_position = Vector3(2.0, 0.0, 0.0)

	await wait_physics_frames(3)
	NavigationServer3D.map_force_update(crew.navigation_agent.get_navigation_map())
	crew.chase_poop(poop)
	crew._chase_current_target()

	assert_eq(crew.movement_state, Enemy.MovementState.CHASING)
	assert_eq(crew.navigation_agent.target_position, poop.global_position)
	assert_gt(Vector2(crew.velocity.x, crew.velocity.z).length(), 0.0)


func test_chosen_orbit_point_is_valid_and_reselected_after_pause() -> void:
	_add_navigation_region()
	var player := _add_player()
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	add_child_autofree(crew)
	crew.global_position = player.global_position
	crew._random.seed = 1234
	await wait_physics_frames(3)
	var navigation_map := crew.navigation_agent.get_navigation_map()
	NavigationServer3D.map_force_update(navigation_map)

	crew.chase_character(player)
	crew._update_orbit_target(player, 0.0)

	assert_true(crew._has_orbit_target)
	var first_target := crew._orbit_target
	assert_true(crew._is_orbit_candidate_valid(player, navigation_map, first_target))
	assert_almost_eq(
		Vector2(first_target.x - player.global_position.x, first_target.z - player.global_position.z).length(),
		crew.orbit_radius,
		0.35
	)

	crew.global_position = first_target
	crew._update_orbit_target(player, crew.orbit_pause_duration - 0.01)
	assert_eq(crew._orbit_target, first_target)
	crew._update_orbit_target(player, 0.01)
	assert_ne(crew._orbit_target, first_target)


func test_orbit_candidates_reject_off_navmesh_points_and_walls() -> void:
	_add_navigation_region()
	var player := _add_player()
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	add_child_autofree(crew)
	crew.global_position = player.global_position
	await wait_physics_frames(3)

	var navigation_map := crew.navigation_agent.get_navigation_map()
	NavigationServer3D.map_force_update(navigation_map)
	var off_navmesh := Vector3(100.0, crew.global_position.y, 100.0)
	assert_false(crew._is_orbit_candidate_valid(player, navigation_map, off_navmesh))

	var candidate := crew._get_orbit_candidate_for_angle(player, 0.0)
	assert_true(crew._is_orbit_candidate_valid(player, navigation_map, candidate))

	var wall := StaticBody3D.new()
	wall.position = (player.global_position + candidate) * 0.5 + Vector3.UP * 0.5
	var collision_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 2.0, 1.0)
	collision_shape.shape = box
	wall.add_child(collision_shape)
	add_child_autofree(wall)
	await get_tree().physics_frame

	assert_false(crew._has_clear_line_to_orbit_point(player, candidate))
	assert_false(crew._is_orbit_candidate_valid(player, navigation_map, candidate))


func _add_player() -> PlayerController:
	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.set_physics_process(false)
	add_child_autofree(player)
	return player


func _add_navigation_region() -> NavigationRegion3D:
	var fixture := NAVIGATION_FIXTURE_SCENE.instantiate()
	var fixture_region := fixture.get_node("NavigationRegion3D") as NavigationRegion3D

	var navigation_region := NavigationRegion3D.new()
	navigation_region.navigation_mesh = fixture_region.navigation_mesh
	add_child_autofree(navigation_region)
	fixture.free()
	return navigation_region


func test_repulsion_area_only_repulses_matching_groups() -> void:
	var crew := CAMERA_CREW_SCENE.instantiate() as CameraCrew
	crew.repulsion_targets = [&"camera_repulsion_test"]
	add_child_autofree(crew)

	var matching_target := RepulsionEnemy.new()
	matching_target.add_to_group(&"camera_repulsion_test")
	add_child_autofree(matching_target)

	var other_target := RepulsionEnemy.new()
	other_target.add_to_group(&"other_group")
	add_child_autofree(other_target)

	crew._on_repulsion_area_body_entered(other_target)
	crew._on_repulsion_area_body_entered(matching_target)

	assert_eq(matching_target.repulsed_count, 1)
	assert_eq(other_target.repulsed_count, 0)
