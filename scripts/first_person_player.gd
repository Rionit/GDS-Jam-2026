extends CharacterBody3D
class_name PlayerController

## Plug-and-play first-person controller.
##
## Instance res://scenes/first_person_player.tscn in any 3D scene. The player
## joins the "player" group, follows GameManager's play/pause state for mouse
## capture, and works with any interactable that implements interact(),
## highlight() and unhighlight(). Game-specific systems are optional hooks.

const DOT = preload("uid://bghp8yqycy6qq")
const DOT_HOLE = preload("uid://bnk8g7td53uyy")

## Emitted when the raycast focus changes. [param target] is null when nothing is focused.
signal interaction_target_changed(target: Node)
## Emitted once per footstep while walking on the floor.
signal footstep()
## Emitted on landing. [param impact_speed] is the downward speed just before contact.
signal landed(impact_speed: float)

@export_category("Override")
## Master switch for physics movement and camera look.
@export var can_move: bool = true
## Set false to ignore all player input (cutscenes, minigames, menus).
@export var receives_input: bool = true
## For standalone demos launched directly from the editor: skip the GameManager play-state gate.
@export var ignore_game_manager_state: bool = false

@export_category("Movement")
## Base walking speed in units per second.
@export var speed: float = 5.0
## Allow horizontal movement.
@export var can_walk: bool = true
## Allow the run action to raise the top speed.
@export var can_run: bool = true
## Speed multiplier while the run action is held.
@export var run_multiplier: float = 1.5
## Acceleration applied when there is movement input, in units per second squared.
@export var ground_acceleration: float = 30.0
## Deceleration applied when movement input is released, in units per second squared.
@export var ground_deceleration: float = 40.0
## Multiplier applied to acceleration and deceleration while airborne.
@export var air_control: float = 0.35
## How quickly the current top speed ramps up or down when sprinting. Zero snaps instantly.
@export var sprint_ramp: float = 12.0

@export_category("Dash")
## Allow dashing. The dash is a short burst of speed in the current forward direction.
@export var can_dash: bool = true
## Horizontal speed used while dashing, in units per second.
@export var dash_speed: float = 15.0
## Duration of a dash in seconds.
@export var dash_duration: float = 0.75
var is_dashing: bool = false
var _dash_time_remaining: float = 0.0
var _dash_direction: Vector3 = Vector3.ZERO

@export_category("Jump")
## Allow jumping.
@export var can_jump: bool = true
## Jump impulse strength, fed into the same formula as the original controller.
@export var jump_force: float = 1.0
## Grace period after leaving the floor during which a jump still works.
@export var coyote_time: float = 0.1
## Window before landing during which a pressed jump is remembered.
@export var jump_buffer_time: float = 0.12

@export_category("Gravity")
## Ramp gravity up while falling for a snappier arc.
@export var use_fall_multiplier: bool = true
## Gravity multiplier at the start of a fall.
@export var fall_multiplier: float = 2.0
## Upper bound for the fall multiplier.
@export var max_fall_multiplier: float = 20.0

@export_category("Camera")
## Mouse sensitivity multiplier.
@export var camera_sensitivty: float = 0.01
## Node that carries yaw and pitch. Normally the scene's Camera node.
@export var camera_pivot: Node3D
## Eye height applied to the camera pivot on ready.
@export var eye_height: float = 1.7
## FOV used while the zoom action is held.
@export var camera_zoom_fov: float = 50.0
@export var can_zoom: bool = true
var camera_original_fov: float = 0.0
var is_zoomed_in: bool = false

@export_category("Camera Limits")
## Restrict camera rotation to a cone around camera_limit_direction.
@export var use_camera_limit: bool = false
## Maximum angle of the view cone in degrees.
@export var camera_limit_angle: float = 30.0
## Center direction of the view cone in local space.
@export var camera_limit_direction: Vector3 = Vector3(0, 0, -1)

@export_category("Head Bob")
## Toggle head bobbing. The Settings panel can override this at runtime.
@export var headbob_enabled: bool = true
## Bob cycles per second at full speed.
@export var headbob_frequency: float = 2.0
## Vertical camera offset in units.
@export var headbob_vertical: float = 0.035
## Side-to-side camera offset in units.
@export var headbob_lateral: float = 0.025
## Camera roll amplitude in degrees.
@export var headbob_roll: float = 0.3
## Seconds to fade bob in or out when speed or the toggle changes.
@export var headbob_blend_time: float = 0.15

@export_category("Polish")
## Downward camera offset on landing, scaled by impact speed.
@export var landing_dip: float = 0.08
## Extra FOV added while running. Zero disables the kick.
@export var sprint_fov_kick: float = 4.0
## FOV damping rate. Higher values reach the target faster.
@export var fov_smoothing: float = 10.0

@export_category("Interaction")
## Show the crosshair and run the interaction raycast.
@export var can_interact: bool = true
## The currently focused interactable, or null.
@export var current_interaction = null

@export_category("Audio Hooks")
## SFX tag played on footsteps. Leave empty to emit the footstep signal only.
@export var footstep_tag: StringName = &""
## SFX tag played on landing. Leave empty to emit the landed signal only.
@export var land_tag: StringName = &""
## Distance walked between footstep events, in units.
@export var footstep_distance: float = 2.0

@onready var crosshair: TextureRect = get_node_or_null("Crosshair")
@onready var interact_ray_cast_3d: RayCast3D = get_node_or_null("%InteractRayCast3D")
@onready var object_holder: Marker3D = get_node_or_null("%ObjectHolder")


@export var poop_scene: PackedScene
@export var max_poop : int = 3
@export var poop_cooldown : float = 1.0
@export var poop_spawn_point : Marker3D

var can_poop : bool = true
var current_poops : Array[Poop] = []
var free_poops : int 

var _camera: Camera3D
var _headbob_node: Node3D
var _headbob_base_position: Vector3
var _headbob_base_rotation: Vector3
var _headbob_phase: float = 0.0
var _headbob_blend: float = 0.0

var _current_speed: float
var _target_speed: float
var _current_fall_multiplier: float
var _mouse_motion: Vector2
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _fall_speed: float = 0.0
var _was_on_floor: bool = true
var _landing_offset: float = 0.0
var _step_distance: float = 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_process_input(receives_input)

	add_to_group("player")

	_resolve_camera_nodes()
	_current_fall_multiplier = fall_multiplier
	_current_speed = speed
	_target_speed = speed
	_mouse_motion = Vector2.ZERO

	if camera_pivot:
		camera_pivot.position.y = eye_height
		camera_original_fov = _camera.fov if _camera else camera_zoom_fov

	_load_headbob_preference()
	EventBus.headbob_setting_changed.connect(_on_headbob_setting_changed)
	GameManager.state_changed.connect(_on_game_state_changed)

	if _is_active():
		show_mouse(false)

	free_poops = max_poop

func refill_poops():
	free_poops = max_poop

	for poop in current_poops:
		if is_instance_valid(poop):
			poop.queue_free()
	current_poops.clear()

func _exit_tree() -> void:
	if EventBus.headbob_setting_changed.is_connected(_on_headbob_setting_changed):
		EventBus.headbob_setting_changed.disconnect(_on_headbob_setting_changed)
	if GameManager.state_changed.is_connected(_on_game_state_changed):
		GameManager.state_changed.disconnect(_on_game_state_changed)


func _physics_process(delta: float) -> void:
	var playing := _is_active()
	if crosshair:
		crosshair.visible = can_interact

	if not can_move or not playing or (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not is_dashing):
		_mouse_motion = Vector2.ZERO
		return

	if is_dashing:
		_mouse_motion = Vector2.ZERO
	else:
		# Move camera first so the interaction raycast uses the new orientation.
		move_camera(delta)

		if interact_ray_cast_3d:
			interact_ray_cast_3d.force_raycast_update()
		if can_interact:
			check_interactions()

	_update_timers(delta)
	add_gravity(delta)

	if is_dashing:
		_do_dash_movement()
	else:
		_do_jump()
		var input_dir := _read_move_input()
		_update_target_speed(delta)
		_do_movement(input_dir, delta)

	move_and_slide()

	if is_dashing:
		_dash_time_remaining = maxf(_dash_time_remaining - delta, 0.0)
		if _dash_time_remaining == 0.0:
			is_dashing = false

	_update_landing(delta)
	_update_headbob(delta)
	_update_fov(delta)
	_update_footsteps(delta)


func _input(event: InputEvent) -> void:
	# Always release zoom, even if the game was paused while the button was held.
	if can_zoom and InputMap.has_action("zoom") and event.is_action_released("zoom"):
		zoom_camera(false)

	if not receives_input or not _is_active():
		return

	if is_dashing:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_motion = -event.relative * camera_sensitivty

	# Standalone demos have no GameManager PLAYING state; give Escape back to the user.
	if ignore_game_manager_state and GameManager.get_state() == GameManager.State.MENU and event.is_action_pressed("ui_cancel"):
		show_mouse(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
		get_viewport().set_input_as_handled()

	if can_dash and InputMap.has_action("dash") and event.is_action_pressed("dash"):
		_start_dash()
		return

	if InputMap.has_action("poop") and event.is_action_pressed("poop") and can_poop:
		if free_poops > 0 and current_poops.size() < max_poop:
			var poop_instance = poop_scene.instantiate() as Poop
			poop_instance.global_transform.origin = poop_spawn_point.global_transform.origin
			get_tree().current_scene.add_child(poop_instance)
			current_poops.append(poop_instance)
			free_poops -= 1
			can_poop = false
			_cooldown_on_poop()
		else:
			print("No more poops available or max poops reached.")

	if ignore_game_manager_state and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		show_mouse(false)

	if InputMap.has_action("jump") and event.is_action_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time

	if can_interact and InputMap.has_action("interact") and event.is_action_pressed("interact") and current_interaction and is_instance_valid(current_interaction):
		current_interaction.interact(self)

	if can_zoom and InputMap.has_action("zoom") and event.is_action_pressed("zoom"):
		zoom_camera(true)


# --- Camera -----------------------------------------------------------------

func _resolve_camera_nodes() -> void:
	if camera_pivot == null:
		camera_pivot = get_node_or_null("Camera") as Node3D
	if camera_pivot == null:
		push_warning("PlayerController: no camera_pivot assigned. Camera features are disabled.")
		set_physics_process(false)
		return

	_camera = _find_camera(camera_pivot)
	if _camera == null:
		push_warning("PlayerController: no Camera3D found under camera_pivot. Zoom and FOV effects are disabled.")
	_headbob_node = camera_pivot.get_node_or_null("HeadBob") as Node3D

	if _headbob_node == null:
		_headbob_node = Node3D.new()
		_headbob_node.name = "HeadBob"
		camera_pivot.add_child(_headbob_node)
		if _camera and _camera.get_parent() != _headbob_node:
			_camera.reparent(_headbob_node)

	if _headbob_node:
		_headbob_base_position = _headbob_node.position
		_headbob_base_rotation = _headbob_node.rotation


func _cooldown_on_poop():
	await get_tree().create_timer(poop_cooldown).timeout

func poop_removed_callback(poop: Poop) -> void:
	if poop in current_poops:
		current_poops.erase(poop)



func _find_camera(node: Node) -> Camera3D:
	for child in node.get_children():
		if child is Camera3D:
			return child
		var nested := _find_camera(child)
		if nested:
			return nested
	return null


func move_camera(delta: float) -> void:
	if camera_pivot == null:
		_mouse_motion = Vector2.ZERO
		return

	if use_camera_limit:
		# Accumulate rotation locally on the camera pivot (yaw and pitch).
		camera_pivot.rotation.y += _mouse_motion.x
		camera_pivot.rotation.x += _mouse_motion.y

		var target_dir := camera_limit_direction.normalized()
		var target_yaw := atan2(-target_dir.x, -target_dir.z)
		var target_pitch := asin(clampf(target_dir.y, -1.0, 1.0))

		var yaw_offset := camera_pivot.rotation.y - target_yaw
		var pitch_offset := camera_pivot.rotation.x - target_pitch

		var max_rad := deg_to_rad(camera_limit_angle)
		var view_offset := Vector2(yaw_offset, pitch_offset)
		if view_offset.length() > max_rad:
			view_offset = view_offset.limit_length(max_rad)
			camera_pivot.rotation.y = target_yaw + view_offset.x
			camera_pivot.rotation.x = target_pitch + view_offset.y

		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, -deg_to_rad(90.0), deg_to_rad(90.0))
	elif camera_pivot.get_parent() == self:
		# Normal gameplay: rotate the body on Y and the camera pivot on X.
		rotate_y(_mouse_motion.x)
		camera_pivot.rotate_x(_mouse_motion.y)
	else:
		# Camera has been reparented (for example into a minigame viewport).
		camera_pivot.rotate_y(_mouse_motion.x)
		camera_pivot.rotate_object_local(Vector3.RIGHT, _mouse_motion.y)

		var rot := camera_pivot.rotation
		rot.z = 0.0
		camera_pivot.rotation = rot

	camera_pivot.rotation_degrees.x = clampf(camera_pivot.rotation_degrees.x, -90.0, 90.0)
	_mouse_motion = Vector2.ZERO


func enable_zoom() -> void:
	can_zoom = true


func disable_zoom() -> void:
	can_zoom = false
	is_zoomed_in = false


func zoom_camera(zoom_in: bool) -> void:
	is_zoomed_in = zoom_in


func set_camera_fov(fov: float) -> void:
	camera_original_fov = fov
	if _camera:
		_camera.fov = fov


func _update_fov(delta: float) -> void:
	if _camera == null:
		return

	var target := camera_zoom_fov if is_zoomed_in else camera_original_fov
	if not is_dashing and can_run and not is_zoomed_in and _action_pressed("run"):
		target += sprint_fov_kick * clampf(_current_speed / maxf(speed, 0.001), 0.0, 2.0)

	var t := 1.0 - exp(-maxf(fov_smoothing, 0.001) * delta)
	_camera.fov = lerpf(_camera.fov, target, t)


# --- Movement ---------------------------------------------------------------

func _update_timers(delta: float) -> void:
	_coyote_timer = coyote_time if is_on_floor() else maxf(_coyote_timer - delta, 0.0)
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)


func _update_target_speed(delta: float) -> void:
	var wants_run := can_walk and can_run and _action_pressed("run")
	_target_speed = speed * run_multiplier if wants_run else speed
	if sprint_ramp <= 0.0:
		_current_speed = _target_speed
	else:
		_current_speed = move_toward(_current_speed, _target_speed, sprint_ramp * delta)


func add_gravity(delta: float) -> void:
	if use_fall_multiplier:
		if not is_on_floor():
			_current_fall_multiplier += delta if velocity.y >= 0.0 else delta * 3.0
			_current_fall_multiplier = clampf(_current_fall_multiplier, fall_multiplier, max_fall_multiplier)
			velocity += get_gravity() * delta * _current_fall_multiplier
			_fall_speed = maxf(_fall_speed, -velocity.y)
		else:
			_current_fall_multiplier = fall_multiplier
	else:
		velocity += get_gravity() * delta
		if not is_on_floor():
			_fall_speed = maxf(_fall_speed, -velocity.y)


func _do_jump() -> void:
	if not can_jump or _jump_buffer_timer <= 0.0 or _coyote_timer <= 0.0:
		return

	velocity.y = sqrt(jump_force * 5.0 * absf(get_gravity().y))
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_fall_speed = 0.0


func _do_movement(input_dir: Vector2, delta: float) -> void:
	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var target_horizontal := Vector3.ZERO
	if can_walk and not direction.is_zero_approx():
		target_horizontal = direction * _current_speed

	var rate := ground_acceleration
	if target_horizontal.is_zero_approx():
		rate = ground_deceleration
	if not is_on_floor():
		rate *= clampf(air_control, 0.0, 1.0)

	velocity.x = move_toward(velocity.x, target_horizontal.x, maxf(rate, 0.0) * delta)
	velocity.z = move_toward(velocity.z, target_horizontal.z, maxf(rate, 0.0) * delta)


func _start_dash() -> void:
	if not can_move or dash_duration <= 0.0 or dash_speed <= 0.0:
		return

	is_dashing = true
	_dash_time_remaining = dash_duration
	_dash_direction = -global_transform.basis.z
	_dash_direction.y = 0.0
	_dash_direction = _dash_direction.normalized()
	_mouse_motion = Vector2.ZERO
	_jump_buffer_timer = 0.0
	zoom_camera(false)


func _do_dash_movement() -> void:
	velocity.x = _dash_direction.x * dash_speed
	velocity.z = _dash_direction.z * dash_speed


func _is_active() -> bool:
	if ignore_game_manager_state:
		return GameManager.get_state() != GameManager.State.PAUSED
	return GameManager.get_state() == GameManager.State.PLAYING


func _action_pressed(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action)


func _read_move_input() -> Vector2:
	if not InputMap.has_action("move_left") or not InputMap.has_action("move_right") or not InputMap.has_action("move_forward") or not InputMap.has_action("move_back"):
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


func _horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


# --- Juice -----------------------------------------------------------------

func _update_headbob(delta: float) -> void:
	if _headbob_node == null:
		return

	var bob_offset := Vector3.ZERO
	var roll: float = 0.0

	if headbob_enabled:
		var speed_ratio := clampf(_horizontal_speed() / maxf(speed, 0.001), 0.0, 1.5)
		var target_blend := speed_ratio if is_on_floor() else 0.0
		var blend_rate := 1.0 / maxf(headbob_blend_time, 0.001)
		_headbob_blend = move_toward(_headbob_blend, target_blend, blend_rate * delta)

		_headbob_phase += delta * headbob_frequency * TAU * speed_ratio

		var bob := sin(_headbob_phase)
		var sway := cos(_headbob_phase * 0.5)
		bob_offset = Vector3(
			sway * headbob_lateral * _headbob_blend,
			bob * headbob_vertical * _headbob_blend,
			0.0
		)
		roll = deg_to_rad(bob * headbob_roll * _headbob_blend)
	else:
		_headbob_blend = 0.0

	# Landing dip is independent of the headbob toggle.
	var dip_offset := Vector3(0.0, -_landing_offset, 0.0)
	_headbob_node.position = _headbob_base_position + bob_offset + dip_offset
	_headbob_node.rotation = _headbob_base_rotation + Vector3(0.0, 0.0, roll)


func _update_landing(delta: float) -> void:
	if is_on_floor() and not _was_on_floor:
		var impact := _fall_speed
		landed.emit(impact)
		_play_sfx(land_tag)
		_landing_offset = clampf(impact * 0.01, 0.0, landing_dip)
		_fall_speed = 0.0

	_was_on_floor = is_on_floor()
	_landing_offset = move_toward(_landing_offset, 0.0, maxf(landing_dip, 0.001) * 6.0 * delta)


func _update_footsteps(delta: float) -> void:
	if is_on_floor() and _horizontal_speed() > 0.2:
		_step_distance += _horizontal_speed() * delta
		if _step_distance >= maxf(footstep_distance, 0.1):
			_step_distance = 0.0
			footstep.emit()
			_play_sfx(footstep_tag)
	else:
		_step_distance = minf(_step_distance, footstep_distance * 0.5)


func _play_sfx(tag: StringName) -> void:
	if tag != &"" and AudioManager.has_method("play_sfx"):
		AudioManager.play_sfx(String(tag))


# --- Interaction ------------------------------------------------------------

func check_interactions() -> void:
	if interact_ray_cast_3d == null:
		return

	var collider := interact_ray_cast_3d.get_collider()
	var valid := collider != null and collider.has_method("interact")

	if valid and current_interaction != collider:
		_set_interaction(collider)
	elif not valid and current_interaction != null:
		_set_interaction(null)


func _set_interaction(target) -> void:
	if current_interaction and is_instance_valid(current_interaction) and current_interaction != target and current_interaction.has_method("unhighlight"):
		current_interaction.unhighlight()

	current_interaction = target

	if current_interaction and current_interaction.has_method("highlight"):
		current_interaction.highlight()

	if crosshair:
		crosshair.texture = DOT if current_interaction else DOT_HOLE

	interaction_target_changed.emit(current_interaction)


# --- Settings / state -------------------------------------------------------

func _load_headbob_preference() -> void:
	var config := ConfigFile.new()
	if config.load(Constants.PLAYER_SETTINGS_PATH) == OK:
		headbob_enabled = bool(config.get_value("player", "headbob", headbob_enabled))


func _on_headbob_setting_changed(enabled: bool) -> void:
	headbob_enabled = enabled
	if not enabled and _headbob_node:
		_headbob_blend = 0.0
		_headbob_node.position = _headbob_base_position
		_headbob_node.rotation = _headbob_base_rotation


func _on_game_state_changed(_state: int) -> void:
	if _is_active() and receives_input:
		show_mouse(false)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_mouse_motion = Vector2.ZERO
		zoom_camera(false)


func show_mouse(mouse_visiblity: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if mouse_visiblity else Input.MOUSE_MODE_CAPTURED


func die() -> void:
	print("PlayerController: Player has died. Implement death behavior here.")
	pass