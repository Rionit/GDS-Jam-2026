@tool
extends CharacterBody3D

class_name Enemy

signal target_changed(target: Node3D)
signal target_in_range(target: Node3D)
signal on_act(target: Node3D)
signal on_act_finished(target: Node3D)

signal reset_tween_stopped()

enum MovementState {
	GUARDING,
	PATROLLING,
	CHASING,
	ACTING,
	RETURNING,
	FLEEING,
	INVESTIGATING,
	WAITING_FOR_CUCKOO
}
enum TargetKind { POOP, PLAYER, NON_PLAYER }

const PLAYER_GROUP: StringName = &"player"
const POOP_GROUP: StringName = &"poop"
const POOP_DETECTION_AREA_NAME: StringName = &"PoopDetectionArea"
const MAX_ANGER_LEVEL: int = 3

@export_category("Killing Player Stuff")
@export var death_type: StringName = &""
## Message fragment appended to "Everything will be OK... If you ".
@export_multiline var death_message: String = "don't fall in the trap next time..."
@export var kill_anim_sprite : AnimatedSprite3D
@export var fight_duration : float

@export_category("Patrol")
## Optional Path3D containing the authored patrol waypoints.
@export var patrol_path: Path3D:
	set(value):
		patrol_path = value
		_sync_path_closed_state()
## Open routes reverse at each endpoint; closed routes loop back to the first point.
@export var patrol_path_open: bool = true:
	set(value):
		patrol_path_open = value
		_sync_path_closed_state()

@export_category("Detection")
## Groups of enemy targets.
@export var target_groups: Array[StringName] = [&"player"]
## Whether this enemy creates a separate sensor for Poop bait.
@export var detects_poop: bool = true
## Radius used to detect players and opted-in non-player targets.
@export_range(0.1, 100.0, 0.1) var character_spotting_distance: float = 6.0
## Radius used to detect Poop bait.
@export_range(0.1, 100.0, 0.1) var poop_spotting_distance: float = 10.0
@export_range(0.1, 10, 0.1) var poop_wait_time: float = 5.0

@export_category("Movement")
@export_range(0.1, 30.0, 0.1) var movement_speed: float = 3.5
@export_range(0.1, 50.0, 0.1) var fleeing_speed: float = 5.0
@export_range(0.0, 60.0, 0.1) var cuckoo_wait_time: float = 5.0
## Distance at which a chase target is considered reached and the range signal is emitted.
@export_range(0.1, 5.0, 0.1) var target_stop_distance: float = 1.2
@export_range(0.1, 5.0, 0.1) var poop_stop_distance: float = 0.6
@export_range(0.1, 5.0, 0.1) var waypoint_stop_distance: float = 0.25
@export_range(0.1, 5.0, 0.1) var acting_distance: float = 1.0:
	set(value):
		acting_distance = value
		if _attack_area != null:
			var collision_shape := _attack_area.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if collision_shape != null and collision_shape.shape is SphereShape3D:
				var sphere := collision_shape.shape as SphereShape3D
				sphere.radius = maxf(acting_distance, 0.1)
				collision_shape.shape = sphere

@export var navigation_agent: NavigationAgent3D

@export_category("Angriness levels")
@export var excl_marks : Array[Sprite3D] = []
@export var colors : Array[Color] = []

@export_category("Spotting areas")
@export var _spotting_area: Area3D
@export var _attack_area: Area3D

@export_category("Visual")
@export var flips : bool = true
## Upright sprite used for the idle and walk animations.
@export var enemy_sprite: AnimatedSprite3D
## Animation played while the enemy is standing still or acting.
@export var idle_animation: StringName = &"idle"
## Animation played while the enemy is moving.
@export var walk_animation: StringName = &"walk"
## Minimum horizontal speed required to show the walk animation.
@export var walk_speed_threshold: float = 0.15
## Set false if the source art faces left by default.
@export var sprite_default_faces_right: bool = true

@export_category("Repulsion")
@export var repulsion_sprites : Array[Sprite3D]

var movement_state: MovementState = MovementState.GUARDING
var current_target: Node3D

var _guard_position: Vector3
var _patrol_return_position: Vector3
var _patrol_points: Array[Vector3] = []
var _patrol_index: int = 0
var _patrol_direction: int = 1
var _return_to_guard: bool = true
var _resume_patrol_after_chase: bool = false
var _target_queue: Array[Node3D] = []
var _poop_queue: Array[Poop] = []

var _chased_poops: Array[Poop] = []

var _facing_left: bool = false

var queued_player: PlayerController

var anger_level : int = 0
var _cuckoo_destination: Vector3 = Vector3.ZERO
var _cuckoo_wait_remaining: float = 0.0

var reset_tween : Tween

var _checks_visibility: bool:
	get:
		return movement_state != MovementState.CHASING and movement_state != MovementState.ACTING

@export var visibility_check_interval: float = 0.3
var current_visiblity_time: float

func stop_reset_tween():
	reset_tween_stopped.emit()

func _add_anger_level():
	anger_level = min(anger_level + 1, MAX_ANGER_LEVEL)
	print("Adding anger level - new anger: " , anger_level)
	var index = min(anger_level - 1, excl_marks.size() - 1)
	var new_visible_excl_mark = excl_marks[index]

	var tween = create_tween().set_parallel(true)

	tween.tween_property(new_visible_excl_mark, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC)

	new_visible_excl_mark.visible = true
	new_visible_excl_mark.scale = Vector3.ZERO
	for i in range(0,index+1, 1):
		tween.tween_property(excl_marks[i], "modulate", colors[index], 0.5).set_trans(Tween.TRANS_CUBIC)

func _reset_anger_level():
	if reset_tween and reset_tween.is_valid():
		reset_tween.kill()

		for excl_mark in excl_marks:
			excl_mark.visible = true
			excl_mark.scale = Vector3.ONE
			excl_mark.modulate = Color(1,1,1,1)
			AudioManager.play_sfx("question")

	reset_tween = create_tween().set_parallel(true)
	anger_level = 0

	for excl_mark in excl_marks:
		excl_mark.modulate = Color(1,1,1,1)
		reset_tween.tween_property(excl_mark, "scale", Vector3.ZERO, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	reset_tween.finished.connect(stop_reset_tween)
	await reset_tween_stopped

	for excl_mark in excl_marks:
		excl_mark.visible = false

func _ready() -> void:
	_guard_position = global_position
	_build_patrol_points()
	_setup_navigation_agent()
	on_act_finished.connect(change_if_acting)

	if _spotting_area:
		_spotting_area.body_entered.connect(_on_spotting_area_entered)
		_spotting_area.body_exited.connect(_on_spotting_area_exited)

	if _patrol_points.size() > 1:
		movement_state = MovementState.PATROLLING
		_patrol_index = 1
		_set_navigation_target(_patrol_points[_patrol_index])

	for path_pt in _patrol_points:
		print("Enemy: Patrol point at ", path_pt)
	current_visiblity_time = visibility_check_interval

	if not Engine.is_editor_hint():
		_update_enemy_animation()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if _checks_visibility:
		current_visiblity_time -= delta
		if current_visiblity_time <= 0.0:
			current_visiblity_time = visibility_check_interval
			check_visibility()

func check_visibility() -> void:
	for target in _target_queue:
		if is_instance_valid(target) and can_see(target):
			print("Enemy: Target ", target, " is visible")
			_target_queue.erase(target)
			chase_character(target)
			return

	if queued_player != null and is_instance_valid(queued_player):
		print("Enemy: Can see player? ", can_see(queued_player))

	if queued_player != null and is_instance_valid(queued_player) and can_see(queued_player):
		print("Enemy: Queued player ", queued_player, " is visible")
		chase_character(queued_player)
		queued_player = null
		return
	for poop in _poop_queue:
		if is_instance_valid(poop) and can_see(poop):
			print("Enemy: Poop ", poop, " is visible")
			_poop_queue.erase(poop)
			chase_poop(poop)
			return

func _valid_target(target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target is PlayerController or target.is_in_group(PLAYER_GROUP):
		return true
	for group in target_groups:
		print("Enemy: Checking if target ", target, " is in group ", group, " ... result: ", target.is_in_group(group))
		if target.is_in_group(group):
			return true
	return false

func _clear_act_callbacks() -> void:
	for callback in on_act.get_connections():
		on_act.disconnect(callback.callable)

func _clear_act_finished_callbacks() -> void:
	for callback in on_act_finished.get_connections():
		on_act_finished.disconnect(callback.callable)

func _on_spotting_area_entered(target):
	print("Entered spotting area: ", target)
	if not _valid_target(target):
		print("Enemy: Target ", target, " is not in valid target groups")
		return
	print("Enemy: Target ", target, " entered spotting area")
	# Chasing non-player enemy has priority
	if not can_see(target) or (movement_state == MovementState.CHASING and current_target is not PlayerController and current_target is not Poop) or movement_state == MovementState.ACTING:
		if target is PlayerController:
			print("Adding queued player: ", target)
			queued_player = target
		else:
			print("Adding target to queue: ", target)
			_target_queue.append(target)
		return
	elif movement_state == MovementState.CHASING and current_target is Poop:
		stop_chasing(true)
	elif movement_state == MovementState.INVESTIGATING or movement_state == MovementState.WAITING_FOR_CUCKOO:
		# Stop investigating cuckoo
		_cuckoo_destination = Vector3.ZERO

	chase_character(target)

func _on_spotting_area_exited(target):
	if target == current_target and movement_state != MovementState.ACTING:
		stop_chasing(false)
		if movement_state == MovementState.CHASING:
			change_target_or_return()
	elif target is PlayerController and queued_player == target:
		queued_player = null
	elif target is Enemy and _target_queue.has(target):
		_target_queue.erase(target)
	elif target is Poop and _poop_queue.has(target):
		_poop_queue.erase(target)

func on_poop_detected(target):
	if not detects_poop:
		print("Enemy: Invalid target detected in poop area")
		return

	if (movement_state != MovementState.CHASING or current_target is Poop) and movement_state != MovementState.ACTING and movement_state != MovementState.INVESTIGATING and movement_state != MovementState.WAITING_FOR_CUCKOO:
		if not current_target.is_instance_valid() or current_target is Poop:
				stop_chasing(false)
			chase_poop(target)
	else:
		_poop_queue.append(target)

func on_poop_exited(target):
	if target == current_target and movement_state == MovementState.CHASING:
		stop_chasing(false)
		change_target_or_return()
	elif _poop_queue.has(target):
		_poop_queue.erase(target)

func stop_chasing(queueTarget: bool) -> void:
	if is_instance_valid(current_target):
		if queueTarget and current_target != null:
			if current_target is PlayerController:
				print("Adding queued player: ", current_target)
				queued_player = current_target
			elif current_target is Poop:
				_poop_queue.append(current_target)
			else:
				print("Adding target to queue: ", current_target)
				_target_queue.append(current_target)
	current_target = null
	_clear_act_callbacks()

func chase_character(target) -> void:
	_clear_act_callbacks()
	_remember_patrol_state()
	current_target = target
	acting_distance = target_stop_distance

	print("Chasing target: ", target, " at distance: ", acting_distance)

	movement_state = MovementState.CHASING
	on_act.connect(attack_target)

func chase_poop(target) -> void:
	_clear_act_callbacks()
	_remember_patrol_state()
	_chased_poops.append(target)

	if(target as Poop).destroyed.is_connected(_chased_poops.erase):
		(target as Poop).destroyed.disconnect(_chased_poops.erase)
	(target as Poop).destroyed.connect(_chased_poops.erase)
	current_target = target
	acting_distance = poop_stop_distance
	movement_state = MovementState.CHASING

	on_act.connect(wait_near_poop)

	print("Chasing poop: ", target)

func wait_near_poop(_target: Node3D) -> void:
	print("Waiting near poop: ", current_target)
	await get_tree().create_timer(poop_wait_time).timeout
	print("Enemy: Poop wait time finished")

	var target = current_target if is_instance_valid(current_target) else null
	on_act_finished.emit(target)

func attack_target(_target: Node3D) -> void:
	## Plays attack animation and waits for it to finish
	print("Attacking target: ", _target)
	if _target is PlayerController:
		GameManager.kill_player(death_message, death_type, self)
	else:
		AudioManager.play_sfx("fight")
		await animate_fight(_target)

	await get_tree().create_timer(1.0).timeout
	kill_anim_sprite.visible = false
	var target = current_target if is_instance_valid(current_target) else null
	on_act_finished.emit(target)

func animate_fight(target : Node3D)-> void:
	target.process_mode = ProcessMode.PROCESS_MODE_DISABLED
	
	kill_anim_sprite.visible = true
	kill_anim_sprite.scale = Vector3.ZERO

	var animation_tween = create_tween()
	kill_anim_sprite.play("fight")
	animation_tween.parallel().tween_property(enemy_sprite, "scale", Vector3.ZERO, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	animation_tween.tween_property(target, "scale", Vector3.ZERO, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	animation_tween.parallel().tween_property(kill_anim_sprite, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await animation_tween.finished
	target.queue_free()
	animation_tween.kill()
	animation_tween = create_tween()

	animation_tween.set_loops()
	# After previous animating ends, animate rotation (in a wave-like manner) for the attack duration -1.2s
	animation_tween.tween_property(kill_anim_sprite, "rotation_degrees", Vector3(0, 0, 30), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation_tween.parallel().tween_property(kill_anim_sprite, "scale", Vector3(1.1,1.1,1.1), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	animation_tween.tween_property(kill_anim_sprite, "rotation_degrees", Vector3(0, 0, -30), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	animation_tween.parallel().tween_property(kill_anim_sprite, "scale", Vector3(0.9,0.9,0.9), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	await get_tree().create_timer(fight_duration - 1.2).timeout

	animation_tween.kill()
	animation_tween = create_tween()
	animation_tween.tween_property(kill_anim_sprite, "scale", Vector3.ZERO, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	animation_tween.parallel().tween_property(enemy_sprite, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	await animation_tween.finished


func change_if_acting(current_target: Node3D = null) -> void:
	if movement_state != MovementState.ACTING:
		return
	else:
		change_target_or_return(current_target)

func change_target_or_return(current_target: Node3D = null) -> void:
	print("Enemy: Changing target or returning to guard position")
	_clear_act_callbacks()
	if _target_queue.size() > 0:
		var next_target := _target_queue[0]
		if is_instance_valid(next_target):
			if can_see(next_target):
				print("Enemy: Chasing next target in queue: ", next_target)
				chase_character(next_target)
				return
		else:
			_target_queue.remove_at(0)
			change_target_or_return()
			return
	elif queued_player != null and is_instance_valid(queued_player):
		if can_see(queued_player):
			print("Enemy: Chasing queued player: ", queued_player)
			chase_character(queued_player)
			queued_player = null
			return
	elif _poop_queue.size() > 0:
		var next_poop := _poop_queue[0]
		if is_instance_valid(next_poop):
			if can_see(next_poop):
				print("Enemy: Chasing next poop in queue: ", next_poop)
				chase_poop(next_poop)
				return
		else:
			_poop_queue.remove_at(0)
			change_target_or_return()
			return

	_begin_return()

func can_see(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false

	var space_state := get_world_3d().direct_space_state
	var from_position := global_position
	var to_position := target.global_position

	var query := PhysicsRayQueryParameters3D.create(from_position, to_position, 1)
	query.exclude = [self]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result := space_state.intersect_ray(query)
	if result.is_empty():
		return true

	var collider: Object = result.get("collider")
	if collider == target:
		return true
	if collider is Node and target.is_ancestor_of(collider):
		return true

	print("Cannot see, query result: ", result)
	return false

func _remember_patrol_state() -> void:
	if movement_state == MovementState.PATROLLING and _patrol_points.size() > 1:
		_resume_patrol_after_chase = true

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or navigation_agent == null:
		return

	match movement_state:
		MovementState.PATROLLING:
			if _move_toward(_patrol_points[_patrol_index], waypoint_stop_distance):
				_advance_patrol_index()
				_set_navigation_target(_patrol_points[_patrol_index])
		MovementState.CHASING:
			_chase_current_target()
		MovementState.RETURNING:
			var return_position := _guard_position
			if not _return_to_guard:
				return_position = _patrol_return_position
			if _move_toward(return_position, waypoint_stop_distance):
				if _return_to_guard:
					movement_state = MovementState.GUARDING
				else:
					print("Enemy: Returning to patrol at ", _patrol_return_position)
					movement_state = MovementState.PATROLLING
					_resume_patrol_after_chase = false
					_set_navigation_target(_patrol_points[_patrol_index])
				_reset_anger_level()
		MovementState.INVESTIGATING:
			if _move_toward(_cuckoo_destination, waypoint_stop_distance):
				_cuckoo_wait_remaining = cuckoo_wait_time
				movement_state = MovementState.WAITING_FOR_CUCKOO
		MovementState.WAITING_FOR_CUCKOO:
			velocity = Vector3.ZERO
			move_and_slide()
			_cuckoo_wait_remaining = maxf(_cuckoo_wait_remaining - _delta, 0.0)
			if _cuckoo_wait_remaining <= 0.0:
				_begin_return()
		MovementState.FLEEING:
			if _move_toward(navigation_agent.target_position, waypoint_stop_distance):
				print("Enemy: Reached escape point at ", navigation_agent.target_position)
				queue_free()
		_:
			velocity = Vector3.ZERO
			move_and_slide()

	_update_enemy_facing()
	_update_enemy_animation()

func _sync_path_closed_state() -> void:
	if is_instance_valid(patrol_path) and patrol_path.curve != null:
		patrol_path.curve.closed = not patrol_path_open

func _build_patrol_points() -> void:
	_patrol_points.clear()
	_patrol_points.append(_guard_position)
	if not is_instance_valid(patrol_path) or patrol_path.curve == null:
		return

	for point_index in range(patrol_path.curve.point_count):
		var point := patrol_path.to_global(patrol_path.curve.get_point_position(point_index))
		if point.distance_to(_guard_position) > 0.01:
			_patrol_points.append(point)

func _setup_navigation_agent() -> void:
	if navigation_agent == null:
		navigation_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if navigation_agent == null:
		navigation_agent = NavigationAgent3D.new()
		navigation_agent.name = "NavigationAgent3D"
		add_child(navigation_agent)

	navigation_agent.path_desired_distance = waypoint_stop_distance
	navigation_agent.target_desired_distance = waypoint_stop_distance

func _begin_return() -> void:
	if _resume_patrol_after_chase and _patrol_points.size() > 1:
		_return_to_guard = false
		_patrol_return_position = _get_nearest_point_on_current_patrol_segment()
		_set_navigation_target(_patrol_return_position)
	else:
		_return_to_guard = true
		_set_navigation_target(_guard_position)
		print("Enemy: Returning to guard position at ", _guard_position)
	movement_state = MovementState.RETURNING

func _get_nearest_point_on_current_patrol_segment() -> Vector3:
	var point_count := _patrol_points.size()
	if point_count < 2:
		return _guard_position

	var current_index := clampi(_patrol_index, 0, point_count - 1)
	var previous_index: int
	if patrol_path_open:
		previous_index = clampi(current_index - _patrol_direction, 0, point_count - 1)
	else:
		previous_index = (current_index - 1 + point_count) % point_count

	var segment_start := _patrol_points[previous_index]
	var segment := _patrol_points[current_index] - segment_start
	var segment_length_squared := segment.length_squared()
	if segment_length_squared <= 0.0001:
		return segment_start

	var projection_factor := clampf(
		(global_position - segment_start).dot(segment) / segment_length_squared,
		0.0,
		1.0
	)
	return segment_start + segment * projection_factor

func _advance_patrol_index() -> void:
	if patrol_path_open:
		if _patrol_index >= _patrol_points.size() - 1:
			_patrol_direction = -1
		elif _patrol_index <= 0:
			_patrol_direction = 1
		_patrol_index += _patrol_direction
	else:
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()

func _chase_current_target() -> void:
	if not is_instance_valid(current_target) or current_target.is_queued_for_deletion():
		change_target_or_return()
		return

	var target_position := current_target.global_position
	if _horizontal_distance(global_position, target_position) <= acting_distance:
		velocity = Vector3.ZERO
		move_and_slide()
		movement_state = MovementState.ACTING
		print("Enemy changed state to ACTING ? ", movement_state == MovementState.ACTING)
		on_act.emit(current_target)

		return

	_set_navigation_target(target_position)
	_move_toward(target_position, acting_distance)

func _move_toward(destination: Vector3, stop_distance: float) -> bool:
	if _horizontal_distance(global_position, destination) <= stop_distance:
		velocity = Vector3.ZERO
		move_and_slide()
		return true

	_set_navigation_target(destination)
	var next_position := navigation_agent.get_next_path_position()
	var direction := next_position - global_position
	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		direction = direction.normalized()
		var current_speed := _get_effective_movement_speed()
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	velocity.y = 0.0
	move_and_slide()
	return _horizontal_distance(global_position, destination) <= stop_distance

func _set_navigation_target(destination: Vector3) -> void:
	if navigation_agent != null and navigation_agent.target_position.distance_to(destination) > 0.1:
		navigation_agent.target_position = destination

func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()

func _get_effective_movement_speed() -> float:
	match anger_level:
		2:
			return movement_speed * 1.25
		MAX_ANGER_LEVEL:
			return movement_speed * 4.0
		_:
			return movement_speed
			
# --- Presentation -----------------------------------------------------------

func _update_enemy_facing() -> void:
	if enemy_sprite == null or not flips:
		return

	var face_x := 0.0
	if absf(velocity.x) > walk_speed_threshold:
		face_x = velocity.x
	elif movement_state == MovementState.ACTING and is_instance_valid(current_target):
		face_x = current_target.global_position.x - global_position.x

	if absf(face_x) <= 0.01:
		return

	var left := face_x < 0.0
	if not sprite_default_faces_right:
		left = not left

	if left == _facing_left:
		return

	_facing_left = left
	enemy_sprite.flip_h = _facing_left

func _update_enemy_animation() -> void:
	if enemy_sprite == null or enemy_sprite.sprite_frames == null:
		return

	var moving := Vector2(velocity.x, velocity.z).length() > walk_speed_threshold
	var animation := walk_animation if moving else idle_animation

	if animation == &"" or not enemy_sprite.sprite_frames.has_animation(animation):
		return
	if enemy_sprite.animation != animation:
		enemy_sprite.play(animation)

func get_repulsed():
	if movement_state == MovementState.CHASING:
		_reset_anger_level()
		stop_chasing(true)

	for excl_mark in excl_marks:
		excl_mark.visible = false

	AudioManager.play_sfx("question")
	_target_queue.clear()
	queued_player = null
	_poop_queue.clear()

	# TODO: Play repulsion animation and sound, wait for animation finish

	detects_poop = false
	_spotting_area.monitoring = false
	var closest_point = _find_closest_escape_point()
	movement_speed = fleeing_speed
	_set_navigation_target(closest_point)
	movement_state = MovementState.FLEEING

	var repulsionTween = create_tween().set_parallel(true)
	for repulsion_sprite in repulsion_sprites:
		repulsion_sprite.visible = true
		repulsion_sprite.scale = Vector3.ZERO
		repulsionTween.tween_property(repulsion_sprite, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _find_closest_escape_point() -> Vector3:
	var closest_point := Vector3.ZERO
	var closest_distance := INF
	for escape_point in GameManager.escape_locations:
		var distance := global_position.distance_to(escape_point)
		if distance < closest_distance:
			closest_distance = distance
			closest_point = escape_point
	return closest_point

func _is_chasing_poop() -> bool:
	return (movement_state == MovementState.CHASING or movement_state == MovementState.ACTING) and current_target is Poop

func get_cucked(player: PlayerController) -> void:
	if not is_instance_valid(player) or movement_state == MovementState.FLEEING:
		return
	_add_anger_level()

	print("Checking conditions ... what is current state? " , str(movement_state) , " ... so should we cuck?", movement_state == MovementState.PATROLLING or movement_state == MovementState.GUARDING \
	or movement_state == MovementState.INVESTIGATING or movement_state == MovementState.WAITING_FOR_CUCKOO \
	or _is_chasing_poop())
	if movement_state == MovementState.PATROLLING or movement_state == MovementState.GUARDING \
	or movement_state == MovementState.INVESTIGATING or movement_state == MovementState.WAITING_FOR_CUCKOO \
	or _is_chasing_poop(): 

		print("Enemy: Everything valid - cuck :)")
		if _is_chasing_poop():
			stop_chasing(true)

		if movement_state == MovementState.PATROLLING or movement_state == MovementState.GUARDING:
			_remember_patrol_state()
		_cuckoo_destination = player.global_position
		_set_navigation_target(_cuckoo_destination)
		movement_state = MovementState.INVESTIGATING
		
