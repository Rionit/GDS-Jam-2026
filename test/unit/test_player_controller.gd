extends GutTest

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const POOP_SCRIPT = preload("res://scripts/features/poop.gd")
const INPUT_ACTIONS: Array[StringName] = [
	&"move_left",
	&"move_right",
	&"move_forward",
	&"move_back",
	&"jump",
	&"poop",
]

var _added_poop_action: bool = false


func before_each() -> void:
	if not InputMap.has_action(&"poop"):
		InputMap.add_action(&"poop")
		_added_poop_action = true


func after_each() -> void:
	for action in INPUT_ACTIONS:
		Input.action_release(action)
	if _added_poop_action:
		InputMap.erase_action(&"poop")
		_added_poop_action = false


func test_player_uses_upright_animated_sprite_and_fixed_camera() -> void:
	var player := _add_player()
	await wait_physics_frames(3)

	assert_not_null(player.sprite)
	assert_true(player.sprite is AnimatedSprite3D)
	assert_eq(player.sprite.billboard, BaseMaterial3D.BILLBOARD_DISABLED)
	assert_true(player.camera_rig.top_level)

	var camera := player.camera_rig.get_node("Camera3D") as Camera3D
	assert_not_null(camera)
	assert_almost_eq(camera.rotation_degrees.x, -player.camera_pitch_degrees, 0.01)
	assert_almost_eq(
		camera.position.y,
		sin(deg_to_rad(player.camera_pitch_degrees)) * player.camera_distance,
		0.01
	)


func test_wasd_moves_on_plane_and_flips_sprite() -> void:
	var player := _add_player()
	await wait_physics_frames(3)
	var start := player.global_position

	Input.action_press(&"move_right")
	await wait_physics_frames(15)
	Input.action_release(&"move_right")

	assert_gt(player.global_position.x, start.x + 0.1)
	assert_almost_eq(player.global_position.z, start.z, 0.001)
	assert_false(player.sprite.flip_h)
	assert_eq(player.sprite.animation, player.walk_animation)

	Input.action_press(&"move_left")
	await wait_physics_frames(20)
	Input.action_release(&"move_left")

	assert_true(player.sprite.flip_h)


func test_space_jumps_over_small_obstacles() -> void:
	var player := _add_player()
	await wait_physics_frames(5)
	assert_true(player.is_on_floor())
	var start_y := player.global_position.y

	Input.action_press(&"jump")
	await wait_physics_frames(1)
	Input.action_release(&"jump")
	await wait_physics_frames(5)

	assert_gt(player.global_position.y, start_y + 0.1)
	assert_false(player.is_on_floor())
	assert_eq(player.sprite.animation, player.jump_animation)


func test_poop_input_spawns_in_physics_and_reenables_after_cooldown() -> void:
	var player := _add_player()
	player.poop_scene = _create_poop_scene()
	player.poop_cooldown = 0.1

	var spawn_point := Marker3D.new()
	spawn_point.position = Vector3(1.0, 0.5, -2.0)
	player.poop_spawn_point = spawn_point
	player.add_child(spawn_point)
	await wait_physics_frames(1)

	Input.action_press(&"poop")
	await wait_physics_frames(1)
	Input.action_release(&"poop")

	assert_eq(player.current_poops.size(), 1)
	assert_eq(player.free_poops, player.max_poop - 1)
	assert_false(player.can_poop)
	assert_eq(player.current_poops[0].global_position, spawn_point.global_position)

	await get_tree().create_timer(player.poop_cooldown + 0.05).timeout
	assert_true(player.can_poop)

	player.current_poops[0].queue_free()
	await get_tree().process_frame


func test_camera_follows_player_with_damping() -> void:
	var player := _add_player()
	await wait_physics_frames(3)
	var start_x := player.camera_rig.global_position.x

	player.global_position.x = 5.0
	await wait_physics_frames(30)

	assert_gt(player.camera_rig.global_position.x, start_x + 1.0)
	assert_lt(player.camera_rig.global_position.x, 5.0)


func test_die_plays_death_animation_and_emits_player_died() -> void:
	var player := _add_player()
	await wait_physics_frames(3)
	watch_signals(EventBus)

	player.die()
	assert_true(player.is_dead)
	assert_eq(player.sprite.animation, player.death_animation)
	assert_signal_emitted(EventBus, "player_died")

	player.die()
	assert_signal_emit_count(EventBus, "player_died", 1)


func test_idle_beak_is_visible_by_default() -> void:
	var player := _add_player()
	await wait_physics_frames(5)

	assert_true(_beak(player, "Idle").visible)
	assert_false(_beak(player, "Walk").visible)
	assert_false(_beak(player, "Jump").visible)
	assert_false(_beak(player, "Fall").visible)


func test_walk_beak_is_visible_while_moving() -> void:
	var player := _add_player()
	await wait_physics_frames(5)

	Input.action_press(&"move_right")
	await wait_physics_frames(10)
	Input.action_release(&"move_right")

	assert_true(_beak(player, "Walk").visible)
	assert_false(_beak(player, "Idle").visible)


func test_jump_and_fall_beaks_follow_vertical_velocity() -> void:
	var player := _add_player()
	await wait_physics_frames(5)

	Input.action_press(&"jump")
	await wait_physics_frames(1)
	Input.action_release(&"jump")
	await wait_physics_frames(3)

	assert_true(_beak(player, "Jump").visible)
	assert_false(_beak(player, "Fall").visible)

	for i in 30:
		if player.velocity.y < -0.1 and not player.is_on_floor():
			break
		await wait_physics_frames(1)

	assert_true(_beak(player, "Fall").visible)
	assert_false(_beak(player, "Jump").visible)


func test_death_hides_all_beaks_and_hold_point() -> void:
	var player := _add_player()
	await wait_physics_frames(5)
	var hold_point := player.get_node("Rotator/HoldPoint") as Marker3D

	player.die()
	await wait_physics_frames(1)

	for beak_name in ["Idle", "Walk", "Jump", "Fall"]:
		assert_false(_beak(player, beak_name).visible)
	assert_false(hold_point.visible)


func test_beaks_mirror_when_facing_left() -> void:
	var player := _add_player()
	await wait_physics_frames(5)
	var walk_beak := _beak(player, "Walk")

	assert_false(walk_beak.flip_h)
	var right_facing_x := walk_beak.position.x
	var right_facing_z := walk_beak.rotation.z
	assert_gt(right_facing_x, 0.0)
	assert_gt(absf(right_facing_z), 0.01)

	Input.action_press(&"move_left")
	await wait_physics_frames(10)
	Input.action_release(&"move_left")

	assert_true(walk_beak.flip_h)
	assert_lt(walk_beak.position.x, 0.0)
	assert_almost_eq(walk_beak.rotation.z, -right_facing_z, 0.0001)

	Input.action_press(&"move_right")
	await wait_physics_frames(10)
	Input.action_release(&"move_right")

	assert_false(walk_beak.flip_h)
	assert_almost_eq(walk_beak.position.x, right_facing_x, 0.0001)
	assert_almost_eq(walk_beak.rotation.z, right_facing_z, 0.0001)


func test_hold_position_is_beak_bottom_center() -> void:
	var player := _add_player()
	await wait_physics_frames(5)

	_assert_hold_point_matches_active_beak(player, "Idle")


func test_walk_hold_position_accounts_for_beak_rotation() -> void:
	var player := _add_player()
	await wait_physics_frames(5)

	Input.action_press(&"move_right")
	await wait_physics_frames(10)
	Input.action_release(&"move_right")

	_assert_hold_point_matches_active_beak(player, "Walk")

	var beak := _beak(player, "Walk")
	var bottom_local := _beak_bottom_center_local(beak)
	var naive := beak.global_position + Vector3(0.0, bottom_local.y, 0.0)
	assert_gt(absf(player.get_hold_position().x - naive.x), 0.01)


func _beak(player: PlayerController, beak_name: String) -> Sprite3D:
	return player.get_node("Rotator/BeakLocations/" + beak_name) as Sprite3D


func _beak_bottom_center_local(beak: Sprite3D) -> Vector3:
	var box := beak.get_aabb()
	return Vector3(
		box.position.x + box.size.x * 0.5,
		box.position.y,
		box.position.z + box.size.z * 0.5
	)


func _assert_hold_point_matches_active_beak(player: PlayerController, beak_name: String) -> void:
	var beak := _beak(player, beak_name)
	var expected := beak.global_transform * _beak_bottom_center_local(beak)
	var actual := player.get_hold_position()

	assert_almost_eq(actual.x, expected.x, 0.001)
	assert_almost_eq(actual.y, expected.y, 0.001)
	assert_almost_eq(actual.z, expected.z, 0.001)

	var hold_point := player.get_node("Rotator/HoldPoint") as Marker3D
	assert_almost_eq(hold_point.global_position.x, expected.x, 0.001)
	assert_almost_eq(hold_point.global_position.y, expected.y, 0.001)
	assert_almost_eq(hold_point.global_position.z, expected.z, 0.001)


func _add_player() -> PlayerController:
	_add_ground()
	var player := PLAYER_SCENE.instantiate() as PlayerController
	add_child_autofree(player)
	return player


func _create_poop_scene() -> PackedScene:
	var poop := POOP_SCRIPT.new() as Poop
	var scene := PackedScene.new()
	assert_eq(scene.pack(poop), OK)
	poop.free()
	return scene


func _add_ground() -> void:
	var ground := StaticBody3D.new()
	ground.position = Vector3(0.0, -0.1, 0.0)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 0.2, 40.0)
	shape.shape = box
	ground.add_child(shape)

	add_child_autofree(ground)
