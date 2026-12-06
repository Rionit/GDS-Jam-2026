@tool
extends Enemy

class_name CameraCrew

@export_category("Player behavior")
@export_range(0.5, 10.0, 0.1) var orbit_radius: float = 2.0
@export_range(0.1, 5.0, 0.1) var orbit_pause_duration: float = 1.0

@export_category("Repulsion")
@export var repulsion_targets: Array[StringName] = []
@export var repulsion_area: Area3D

const ORBIT_POINT_ATTEMPTS: int = 16
const ORBIT_NAVMESH_TOLERANCE: float = 0.35
const ORBIT_RETRY_DELAY: float = 1.0

var _random := RandomNumberGenerator.new()
var _orbit_target: Vector3 = Vector3.ZERO
var _has_orbit_target: bool = false
var _orbit_pause_elapsed: float = 0.0
var _orbit_retry_remaining: float = 0.0


func _ready() -> void:
	super._ready()
	_random.randomize()
	if repulsion_area != null and not repulsion_area.body_entered.is_connected(_on_repulsion_area_body_entered):
		repulsion_area.body_entered.connect(_on_repulsion_area_body_entered)
	if not Engine.is_editor_hint():
		_update_enemy_facing()
		_update_enemy_animation()


func chase_character(target) -> void:
	if target is PlayerController:
		_has_orbit_target = false
		_orbit_pause_elapsed = 0.0
		_orbit_retry_remaining = 0.0
	super.chase_character(target)


func get_cucked(player: PlayerController) -> void:
	if is_instance_valid(player):
		if movement_state == MovementState.PATROLLING or movement_state == MovementState.GUARDING \
		or movement_state == MovementState.INVESTIGATING or movement_state == MovementState.WAITING_FOR_CUCKOO:
			if movement_state == MovementState.PATROLLING:
				super._remember_patrol_state()
			_cuckoo_destination = player.global_position
			movement_state = MovementState.INVESTIGATING


func _physics_process(delta: float) -> void:
	if not Engine.is_editor_hint() and movement_state == MovementState.CHASING and current_target is PlayerController:
		_update_orbit_target(current_target as PlayerController, delta)
	super._physics_process(delta)


func _chase_current_target() -> void:
	if current_target is not PlayerController:
		super._chase_current_target()
		return

	if not is_instance_valid(current_target) or current_target.is_queued_for_deletion():
		change_target_or_return()
		return

	var player := current_target as PlayerController
	if _has_orbit_target:
		_move_toward(_orbit_target, waypoint_stop_distance)
	else:
		velocity = Vector3.ZERO
		move_and_slide()
	_face_player(player)


func _update_orbit_target(player: PlayerController, delta: float) -> void:
	if _orbit_retry_remaining > 0.0:
		_orbit_retry_remaining = maxf(_orbit_retry_remaining - delta, 0.0)
		return

	if not _has_orbit_target:
		if not _choose_orbit_target(player):
			_orbit_retry_remaining = ORBIT_RETRY_DELAY
		return

	if _horizontal_distance(global_position, _orbit_target) > waypoint_stop_distance:
		_orbit_pause_elapsed = 0.0
		return

	_orbit_pause_elapsed += delta
	if _orbit_pause_elapsed >= orbit_pause_duration:
		_orbit_pause_elapsed = 0.0
		_has_orbit_target = false
		if not _choose_orbit_target(player):
			_orbit_retry_remaining = ORBIT_RETRY_DELAY


func _choose_orbit_target(player: PlayerController) -> bool:
	if navigation_agent == null:
		return false

	var navigation_map := navigation_agent.get_navigation_map()
	if not navigation_map.is_valid() or NavigationServer3D.map_get_iteration_id(navigation_map) == 0:
		return false

	for _attempt in range(ORBIT_POINT_ATTEMPTS):
		var angle := _random.randf_range(0.0, TAU)
		var candidate := _get_orbit_candidate_for_angle(player, angle)
		if not _is_orbit_candidate_valid(player, navigation_map, candidate):
			continue

		_orbit_target = NavigationServer3D.map_get_closest_point(navigation_map, candidate)
		_has_orbit_target = true
		return true

	return false


func _is_orbit_candidate_valid(
	player: PlayerController,
	navigation_map: RID,
	candidate: Vector3
) -> bool:
	var navmesh_point := NavigationServer3D.map_get_closest_point(navigation_map, candidate)
	if candidate.distance_to(navmesh_point) > ORBIT_NAVMESH_TOLERANCE:
		return false
	return _has_clear_line_to_orbit_point(player, navmesh_point)


func _has_clear_line_to_orbit_point(player: PlayerController, point: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return false

	var ray_start := player.global_position + Vector3.UP * 0.5
	var ray_end := point + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	query.exclude = [get_rid(), player.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return world.direct_space_state.intersect_ray(query).is_empty()


func _get_orbit_candidate_for_angle(player: PlayerController, angle: float) -> Vector3:
	var candidate := player.global_position + Vector3(
		cos(angle) * orbit_radius,
		0.0,
		sin(angle) * orbit_radius
	)
	candidate.y = global_position.y
	return candidate


func _face_player(player: Node3D) -> void:
	if enemy_sprite == null or not flips or not is_instance_valid(player):
		return

	var face_x := player.global_position.x - global_position.x
	if absf(face_x) <= 0.01:
		return

	var left := face_x < 0.0
	if not sprite_default_faces_right:
		left = not left

	_facing_left = left
	enemy_sprite.flip_h = _facing_left


func _on_repulsion_area_body_entered(body: Node3D) -> void:
	for group in repulsion_targets:
		if body.is_in_group(group):
			if body is Enemy:
				body.get_repulsed()
				return
