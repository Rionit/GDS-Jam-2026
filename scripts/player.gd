extends CharacterBody3D
class_name PlayerController

## Cult of the Lamb-style 2.5D player controller.
##
## WASD moves the player on the XZ plane and Space jumps. The camera keeps a
## fixed pitch and follows the player with smooth damping. The visual is an
## upright [AnimatedSprite3D] that flips horizontally when moving left or right.
##
## Interactables and traps should use [Area3D] nodes. The player is on collision
## layer 2 and in the [code]player[/code] group, so an area should include layer
## 2 in its collision mask and can optionally filter by the player group.
##
## The SpriteFrames resource uses the animation names idle, walk, jump, fall and
## death by default. Replace their frames without changing this script; the
## exported names can be changed if the final animations differ.
##
## One beak Sprite3D is visible per animation state. The active beak's bottom
## center is exposed through [method get_hold_position] and
## [method get_hold_transform], and the scene's HoldPoint marker follows it so a
## held item can simply be parented under that marker.

## Beak sprite that should be visible for the current animation state.
enum BeakState { NONE, IDLE, WALK, JUMP, FALL }

@onready var _beak_locations: Node3D = %BeakLocations
@onready var _hold_point: Marker3D = %HoldPoint

@export_category("References")
## Node that carries the follow position. Keep it top-level so its world rotation
## stays fixed while it follows the player.
@export var camera_rig: Node3D
## Upright sprite used for all player animation states.
@export var sprite: AnimatedSprite3D
## Sprite used for warning player about nearby trap.
@export var exclamation_mark: Sprite3D
## Sprite used for indicating nearby berry bush interaction.
@export var question_mark: Sprite3D
## Cage sprite for capturing by poacher.
@onready var cage: Sprite3D = $Cage

@export_category("Movement")
## Freeze input and movement for cutscenes or respawns without freeing the player.
@export var can_move: bool = true
## Ground movement speed in units per second.
@export var speed: float = 5.0
## Acceleration in units per second squared while there is movement input.
@export var acceleration: float = 40.0
## Deceleration in units per second squared when movement input is released.
@export var deceleration: float = 55.0
## Multiplier applied to acceleration and deceleration while airborne.
@export_range(0.0, 1.0, 0.05) var air_control: float = 0.5

@export_category("Jump")
## Upward speed applied when jumping, in units per second.
@export var jump_velocity: float = 6.5
## Multiplier applied to the world's gravity to make jumps feel snappier.
@export var gravity_multiplier: float = 1.8
## Grace period after leaving the floor during which a jump still works.
@export var coyote_time: float = 0.1
## Window before landing during which a pressed jump is remembered.
@export var jump_buffer_time: float = 0.12

@export_category("Camera")
## Fixed downward tilt of the camera, in degrees.
@export_range(30.0, 45.0, 1.0) var camera_pitch_degrees: float = 40.0
## Distance from the camera focus point to the camera, in world units.
@export var camera_distance: float = 12.0
## Point the camera looks at, relative to the player's origin.
@export var camera_target_offset: Vector3 = Vector3(0.0, 0.8, 0.0)
## Follow damping speed. Higher values catch up faster; zero snaps instantly.
@export var camera_follow_speed: float = 10.0
## When false, the camera stays at the player's ground height during jumps.
@export var follow_vertical: bool = false

@export_category("Sound feature")
@export var cuckoo_vfx_spawn : Marker3D
@export var cuckoo_scene : PackedScene
@export_range(0.1, 30.0, 0.1) var cuckoo_radius : float = 2.0
@export var cuckoo_area : Area3D
@export var can_cuckoo : bool = true
@export_range(0.1, 10.0, 0.1) var cuckoo_cooldown : float = 2.0
@export var cuckoo_targets : Array[StringName]

@export_category("Animation")
## Animation played while standing still on the floor.
@export var idle_animation: StringName = &"idle"
## Animation played while moving on the floor.
@export var walk_animation: StringName = &"walk"
## Animation played while moving upward in the air.
@export var jump_animation: StringName = &"jump"
## Animation played while moving downward in the air.
@export var fall_animation: StringName = &"fall"
## Animation played once when the player dies.
@export var death_animation: StringName = &"death"
## Minimum horizontal speed required to show the walk animation.
@export var walk_speed_threshold: float = 0.15

@export_category("Poop")
@export var can_poop : bool = true
@export var poop_scene: PackedScene
@export var max_poop : int = 3
@export var poop_cooldown : float = 1.0
@export var poop_spawn_point : Marker3D
## Set to 0 or higher to override starting poop count; -1 uses max_poop.
@export var override_start_poop : int = -1

var current_poops : Array[Poop] = []
var free_poops : int
var held_berry: BeakBerryItem = null

## True after [method die] is called. The controller stops accepting movement.
var is_dead: bool = false
var _trap_hold: bool = false
var _trap_falling: bool = false

var _camera: Camera3D
var _camera_anchor_y: float = 0.0
var _camera_base_position: Vector3 = Vector3.ZERO
var _camera_shake_tween: Tween
var _jump_buffer_timer: float = 0.0
var _coyote_timer: float = 0.0
var _facing_left: bool = false

var _beaks: Dictionary = {}
var _beak_origins: Dictionary = {}
var _active_beak: Sprite3D = null
var _beak_state: int = BeakState.NONE

var _trap_warning_sources: Dictionary = {}
var _trap_warning_tween: Tween
var _trap_warning_hide_tween: Tween

var _berry_prompt_tween: Tween
var _berry_prompt_hide_tween: Tween

func _ready() -> void:
	_cache_beaks()
	_update_beak_facing()
	clear_beak_item()

	add_to_group("player")
	_configure_camera()
	_update_camera(0.0, true)
	_update_animation()
	_set_trap_warning_visible(false)
	_update_trap_warning()
	if question_mark != null:
		question_mark.visible = false

	_apply_starting_poops()

	if cuckoo_area != null:
		var collision_shape := cuckoo_area.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if collision_shape != null and collision_shape.shape is SphereShape3D:
			var sphere := collision_shape.shape as SphereShape3D
			sphere.radius = maxf(cuckoo_radius, 0.1)
			print("Sphere radius: ", sphere.radius)
	if cuckoo_area != null:
		cuckoo_area.body_entered.connect(_on_cuckoo_area_body_entered)

	EventBus.max_poops_changed.emit(max_poop)
	EventBus.poop_changed.emit(free_poops)

	if cage != null:
		cage.visible = false

func _apply_starting_poops() -> void:
	var start_poops := max_poop
	if override_start_poop >= 0:
		start_poops = mini(override_start_poop, max_poop)
	free_poops = maxi(start_poops, 0)

func set_starting_poops(count: int) -> void:
	override_start_poop = count
	_apply_starting_poops()
	EventBus.poop_changed.emit(free_poops)

func refill_poops() -> void:
	free_poops = max_poop

	for poop in current_poops:
		if is_instance_valid(poop):
			poop.queue_free()
	current_poops.clear()
	EventBus.poop_changed.emit(free_poops)

func poop_removed_callback(poop: Poop) -> void:
	current_poops.erase(poop)


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector3.ZERO
		_update_animation()
		_update_camera(delta)
		return

	if _trap_hold:
		velocity = Vector3.ZERO
		_update_animation()
		_update_camera(delta)
		return

	if _trap_falling:
		velocity.x = 0.0
		velocity.z = 0.0
		_apply_gravity(delta)
		move_and_slide()
		_update_animation()
		_update_camera(delta)
		return

	if not can_move:
		velocity = Vector3.ZERO
		_update_animation()
		_update_camera(delta)
		return

	_try_spawn_poop()
	_try_cuckoo()

	var input := _read_move_input()
	_update_jump_timers(delta)
	_apply_gravity(delta)
	_try_jump()

	_move(input, delta)
	move_and_slide()

	_update_camera_anchor()
	_update_facing(input)
	_update_animation()
	_update_camera(delta)

func _try_cuckoo() -> void:
	if not InputMap.has_action(&"cuckoo") or not Input.is_action_just_pressed(&"cuckoo") or not can_cuckoo:
		return
	_play_cuckoo()
	can_cuckoo = false
	await _cuckoo_cooldown()

func _cuckoo_cooldown() -> void:
	await get_tree().create_timer(cuckoo_cooldown).timeout
	can_cuckoo = true


func _try_spawn_poop() -> void:
	if not InputMap.has_action(&"poop") or not Input.is_action_just_pressed(&"poop") or not can_poop:
		return

	if free_poops <= 0 or current_poops.size() >= max_poop:
		print("No more poops available or max poops reached.")
		return

	if poop_scene == null or poop_spawn_point == null:
		push_error("PlayerController requires a poop scene and spawn point to use the poop action.")
		return

	var instance := poop_scene.instantiate()
	if instance is not Poop:
		push_error("PlayerController poop_scene must have a Poop root node.")
		instance.free()
		return

	var current_scene := get_tree().current_scene
	if current_scene == null:
		push_error("PlayerController cannot spawn Poop without a current scene.")
		instance.free()
		return

	var poop_instance := instance as Poop
	poop_instance.destroyed.connect(poop_removed_callback)
	current_scene.add_child(poop_instance)
	poop_instance.global_position = poop_spawn_point.global_position
	current_poops.append(poop_instance)
	free_poops -= 1
	can_poop = false
	_cooldown_on_poop()
	EventBus.poop_changed.emit(free_poops)

func _cooldown_on_poop() -> void:
	await get_tree().create_timer(poop_cooldown).timeout
	can_poop = true

func set_cage_visible():
	cage.visible = true

## Stops movement and plays the death animation. Safe to call more than once.
func die() -> void:
	if is_dead:
		return

	is_dead = true
	velocity = Vector3.ZERO
	_update_animation()
	_play_death_camera_shake()
	_set_trap_warning_visible(false)
	hide_question_mark()

	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus:
		event_bus.player_died.emit(self)


## Instantly moves the camera to the player. Useful after teleports or respawns.
func snap_camera() -> void:
	_camera_anchor_y = global_position.y + camera_target_offset.y
	_update_camera(0.0, true)


## World position of the active beak's bottom center. This is where an item
## should sit when the beak holds it. Falls back to the player origin when no
## beak is active.
func get_hold_position() -> Vector3:
	return get_hold_transform().origin

## Transform at the active beak's bottom center, including the beak's rotation.
## Parent an item under the scene's HoldPoint marker to follow it automatically.
## Falls back to the player's transform when no beak is active.
func get_hold_transform() -> Transform3D:
	if _active_beak == null:
		return global_transform

	var box := _active_beak.get_aabb()
	var bottom_local := Vector3(
		box.position.x + box.size.x * 0.5,
		box.position.y,
		box.position.z + box.size.z * 0.5
	)

	var beak_transform := _active_beak.global_transform
	return Transform3D(beak_transform.basis, beak_transform * bottom_local)


## Shows/hides trap warning indicator based on nearby known trap sources.
func set_trap_warning_source(source: Object, active: bool) -> void:
	if source == null:
		return
	var id := source.get_instance_id()
	if active:
		_trap_warning_sources[id] = true
	else:
		_trap_warning_sources.erase(id)
	_update_trap_warning()


func clear_trap_warning_source(source: Object) -> void:
	set_trap_warning_source(source, false)


func show_question_mark() -> void:
	if question_mark == null or is_dead or _trap_hold:
		return
	_show_berry_prompt()


func hide_question_mark() -> void:
	_hide_berry_prompt()


## Freezes the player over a trap/hole center. Physics drop is started separately.
func capture_for_hole(center_global: Vector3) -> void:
	if is_dead or _trap_hold or _trap_falling:
		return

	_trap_hold = true
	_trap_falling = false
	can_move = false
	velocity = Vector3.ZERO
	global_position.x = center_global.x
	global_position.z = center_global.z

	_trap_warning_sources.clear()
	_set_trap_warning_visible(false)
	hide_question_mark()
	_update_animation()


## Releases a captured player so normal gravity/physics makes them fall.
func release_hole_fall() -> void:
	if is_dead or not _trap_hold:
		return

	_trap_hold = false
	_trap_falling = true
	velocity.x = 0.0
	velocity.z = 0.0
	_update_animation()


# --- Camera -----------------------------------------------------------------

func _configure_camera() -> void:
	if camera_rig == null:
		push_warning("PlayerController: no camera_rig assigned. Camera following is disabled.")
		return

	_camera_anchor_y = global_position.y + camera_target_offset.y
	_camera = camera_rig.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		push_warning("PlayerController: no Camera3D found under camera_rig.")
		return

	var pitch := deg_to_rad(camera_pitch_degrees)
	_camera.position = Vector3(0.0, sin(pitch) * camera_distance, cos(pitch) * camera_distance)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
	_camera_base_position = _camera.position


func _update_camera(delta: float, snap: bool = false) -> void:
	if camera_rig == null:
		return

	var target := _get_camera_target()
	if snap or camera_follow_speed <= 0.0:
		camera_rig.global_position = target
		return

	var weight := 1.0 - exp(-camera_follow_speed * delta)
	camera_rig.global_position = camera_rig.global_position.lerp(target, weight)


func _get_camera_target() -> Vector3:
	var target := global_position + camera_target_offset
	if not follow_vertical:
		target.y = _camera_anchor_y
	return target


func _update_camera_anchor() -> void:
	if follow_vertical or not is_on_floor():
		return
	_camera_anchor_y = global_position.y + camera_target_offset.y


# --- Movement ---------------------------------------------------------------

func _read_move_input() -> Vector2:
	if not InputMap.has_action("move_left") \
			or not InputMap.has_action("move_right") \
			or not InputMap.has_action("move_forward") \
			or not InputMap.has_action("move_back"):
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


func _update_jump_timers(delta: float) -> void:
	if InputMap.has_action("jump") and Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)

	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)


func _apply_gravity(delta: float) -> void:
	velocity += get_gravity() * gravity_multiplier * delta


func _try_jump() -> void:
	if _jump_buffer_timer <= 0.0 or _coyote_timer <= 0.0:
		return

	velocity.y = jump_velocity
	AudioManager.play_sfx("jump")
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0


func _move(input: Vector2, delta: float) -> void:
	var direction := Vector3(input.x, 0.0, input.y)
	var has_input := direction.length_squared() > 0.0
	var target_velocity := direction * speed if has_input else Vector3.ZERO

	var rate := acceleration if has_input else deceleration
	if not is_on_floor():
		rate *= air_control

	velocity.x = move_toward(velocity.x, target_velocity.x, rate * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, rate * delta)


# --- Presentation -----------------------------------------------------------

func _update_facing(input: Vector2) -> void:
	if absf(input.x) <= 0.01:
		return

	var left := input.x < 0.0
	if left == _facing_left:
		return

	_facing_left = left
	if sprite != null:
		sprite.flip_h = _facing_left
	_update_beak_facing()


func _update_animation() -> void:
	var state: int = BeakState.NONE

	if is_dead:
		_play_animation(death_animation)
	elif sprite != null and sprite.sprite_frames != null:
		var animation: StringName

		if _trap_falling:
			animation = fall_animation
			state = BeakState.FALL
		elif _trap_hold:
			animation = idle_animation
			state = BeakState.IDLE
		elif not is_on_floor():
			if velocity.y > 0.0:
				animation = jump_animation
				state = BeakState.JUMP
			else:
				animation = fall_animation
				state = BeakState.FALL
		elif Vector2(velocity.x, velocity.z).length() > walk_speed_threshold:
			animation = walk_animation
			state = BeakState.WALK
		else:
			animation = idle_animation
			state = BeakState.IDLE

		_play_animation(animation)

	_set_beak_state(state)
	_update_hold_point()


func _play_animation(animation: StringName) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if animation == &"" or not sprite.sprite_frames.has_animation(animation):
		return

	if sprite.animation != animation:
		sprite.play(animation)


# --- Beaks / held item -------------------------------------------------------

func has_beak_berry() -> bool:
	return is_instance_valid(held_berry)


func give_beak_berry(berry_scene: PackedScene) -> bool:
	if has_beak_berry() or _hold_point == null:
		return false

	var berry: BeakBerryItem
	if berry_scene != null:
		var inst := berry_scene.instantiate()
		berry = inst as BeakBerryItem
		if berry == null:
			inst.free()
			return false
	else:
		berry = BeakBerryItem.new()
		var s := Sprite3D.new()
		s.name = "Sprite3D"
		s.texture = preload("res://icon.svg")
		s.pixel_size = 0.002
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		berry.add_child(s)
		berry.sprite = s

	_hold_point.add_child(berry)
	berry.position = Vector3.ZERO
	berry.consumed.connect(_on_held_berry_consumed, CONNECT_ONE_SHOT)
	held_berry = berry
	_update_hold_point()
	return true


func consume_beak_berry() -> void:
	if has_beak_berry():
		held_berry.consume()

func clear_beak_item() -> void:
	if has_beak_berry():
		held_berry.queue_free()
	held_berry = null
	if _hold_point != null:
		for child in _hold_point.get_children():
			child.queue_free()

func _on_held_berry_consumed() -> void:
	held_berry = null

func _cache_beaks() -> void:
	_beaks.clear()
	_beak_origins.clear()
	_active_beak = null

	if _beak_locations != null:
		_beaks[BeakState.IDLE] = _beak_locations.get_node_or_null("Idle") as Sprite3D
		_beaks[BeakState.WALK] = _beak_locations.get_node_or_null("Walk") as Sprite3D
		_beaks[BeakState.JUMP] = _beak_locations.get_node_or_null("Jump") as Sprite3D
		_beaks[BeakState.FALL] = _beak_locations.get_node_or_null("Fall") as Sprite3D

	for key in _beaks:
		var beak: Sprite3D = _beaks[key]
		if beak == null:
			continue
		_beak_origins[beak] = beak.transform
		beak.visible = false

	if _hold_point != null:
		_hold_point.visible = false


func _set_beak_state(state: int) -> void:
	if state == _beak_state:
		return

	_beak_state = state
	_active_beak = null

	for key in _beaks:
		var beak: Sprite3D = _beaks[key]
		if beak == null:
			continue

		var active: bool = key == state
		beak.visible = active
		if active:
			_active_beak = beak

	if _hold_point != null:
		_hold_point.visible = _active_beak != null


func _update_hold_point() -> void:
	if _hold_point == null or _active_beak == null:
		return

	_hold_point.global_transform = get_hold_transform()


func _update_trap_warning() -> void:
	_set_trap_warning_visible(not _trap_warning_sources.is_empty())


func _set_trap_warning_visible(visible_value: bool) -> void:
	if exclamation_mark == null:
		return

	if not visible_value:
		_hide_trap_warning()
		return

	if exclamation_mark.visible and _trap_warning_tween and _trap_warning_tween.is_running():
		return
	if exclamation_mark.visible and _trap_warning_hide_tween == null:
		if _trap_warning_tween == null:
			_start_trap_warning_loop()
		return

	_show_trap_warning()


func _show_trap_warning() -> void:
	if exclamation_mark == null:
		return
	_stop_trap_warning_hide_tween()
	_stop_trap_warning_tween()

	exclamation_mark.visible = true
	exclamation_mark.rotation.z = 0.0
	exclamation_mark.scale = Vector3.ZERO
	AudioManager.play_sfx("question")
	_trap_warning_tween = create_tween()
	_trap_warning_tween.tween_property(exclamation_mark, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_trap_warning_tween.tween_callback(_start_trap_warning_loop)


func _start_trap_warning_loop() -> void:
	if exclamation_mark == null or not exclamation_mark.visible:
		return
	_stop_trap_warning_tween()

	_trap_warning_tween = create_tween()
	_trap_warning_tween.set_loops()

	# "ding ding" pulse 1
	_trap_warning_tween.tween_property(exclamation_mark, "scale", Vector3.ONE * 1.15, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_trap_warning_tween.parallel().tween_property(exclamation_mark, "rotation:z", deg_to_rad(-10.0), 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_trap_warning_tween.tween_property(exclamation_mark, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_trap_warning_tween.parallel().tween_property(exclamation_mark, "rotation:z", deg_to_rad(8.0), 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# "ding ding" pulse 2
	_trap_warning_tween.tween_property(exclamation_mark, "scale", Vector3.ONE * 1.12, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_trap_warning_tween.parallel().tween_property(exclamation_mark, "rotation:z", deg_to_rad(-6.0), 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_trap_warning_tween.tween_property(exclamation_mark, "scale", Vector3.ONE, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_trap_warning_tween.parallel().tween_property(exclamation_mark, "rotation:z", 0.0, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# pause
	_trap_warning_tween.tween_interval(0.45)


func _hide_trap_warning() -> void:
	if exclamation_mark == null or not exclamation_mark.visible:
		return
	if _trap_warning_hide_tween and _trap_warning_hide_tween.is_running():
		return

	_stop_trap_warning_tween()
	_stop_trap_warning_hide_tween()

	_trap_warning_hide_tween = create_tween()
	_trap_warning_hide_tween.tween_property(exclamation_mark, "scale", Vector3.ZERO, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_trap_warning_hide_tween.parallel().tween_property(exclamation_mark, "rotation:z", 0.0, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_trap_warning_hide_tween.tween_callback(func() -> void:
		if exclamation_mark == null:
			return
		exclamation_mark.visible = false
		exclamation_mark.scale = Vector3.ONE
		exclamation_mark.rotation.z = 0.0
		_trap_warning_hide_tween = null
	)


func _stop_trap_warning_tween() -> void:
	if _trap_warning_tween and _trap_warning_tween.is_valid():
		_trap_warning_tween.kill()
	_trap_warning_tween = null


func _stop_trap_warning_hide_tween() -> void:
	if _trap_warning_hide_tween and _trap_warning_hide_tween.is_valid():
		_trap_warning_hide_tween.kill()
	_trap_warning_hide_tween = null


func _show_berry_prompt() -> void:
	if question_mark == null:
		return
	_stop_berry_prompt_hide_tween()
	_stop_berry_prompt_tween()

	question_mark.visible = true
	question_mark.rotation.z = 0.0
	question_mark.scale = Vector3.ZERO
	AudioManager.play_sfx("question")

	_berry_prompt_tween = create_tween()
	_berry_prompt_tween.tween_property(question_mark, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_berry_prompt_tween.tween_callback(_start_berry_prompt_loop)


func _start_berry_prompt_loop() -> void:
	if question_mark == null or not question_mark.visible:
		return
	_stop_berry_prompt_tween()

	_berry_prompt_tween = create_tween()
	_berry_prompt_tween.set_loops()

	# "ding ding" pulse 1
	_berry_prompt_tween.tween_property(question_mark, "scale", Vector3.ONE * 1.15, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_berry_prompt_tween.parallel().tween_property(question_mark, "rotation:z", deg_to_rad(-10.0), 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_berry_prompt_tween.tween_property(question_mark, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_berry_prompt_tween.parallel().tween_property(question_mark, "rotation:z", deg_to_rad(8.0), 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# "ding ding" pulse 2
	_berry_prompt_tween.tween_property(question_mark, "scale", Vector3.ONE * 1.12, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_berry_prompt_tween.parallel().tween_property(question_mark, "rotation:z", deg_to_rad(-6.0), 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_berry_prompt_tween.tween_property(question_mark, "scale", Vector3.ONE, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_berry_prompt_tween.parallel().tween_property(question_mark, "rotation:z", 0.0, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# pause
	_berry_prompt_tween.tween_interval(0.45)


func _hide_berry_prompt() -> void:
	if question_mark == null or not question_mark.visible:
		return
	if _berry_prompt_hide_tween and _berry_prompt_hide_tween.is_running():
		return

	_stop_berry_prompt_tween()
	_stop_berry_prompt_hide_tween()

	_berry_prompt_hide_tween = create_tween()
	_berry_prompt_hide_tween.tween_property(question_mark, "scale", Vector3.ZERO, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_berry_prompt_hide_tween.parallel().tween_property(question_mark, "rotation:z", 0.0, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_berry_prompt_hide_tween.tween_callback(func() -> void:
		if question_mark == null:
			return
		question_mark.visible = false
		question_mark.scale = Vector3.ONE
		question_mark.rotation.z = 0.0
		_berry_prompt_hide_tween = null
	)


func _stop_berry_prompt_tween() -> void:
	if _berry_prompt_tween and _berry_prompt_tween.is_valid():
		_berry_prompt_tween.kill()
	_berry_prompt_tween = null


func _stop_berry_prompt_hide_tween() -> void:
	if _berry_prompt_hide_tween and _berry_prompt_hide_tween.is_valid():
		_berry_prompt_hide_tween.kill()
	_berry_prompt_hide_tween = null


func _play_death_camera_shake(duration: float = 0.25, strength: float = 0.18) -> void:
	if _camera == null:
		return
	if _camera_base_position == Vector3.ZERO:
		_camera_base_position = _camera.position

	if _camera_shake_tween and _camera_shake_tween.is_valid():
		_camera_shake_tween.kill()

	var origin := _camera_base_position
	_camera.position = origin
	_camera_shake_tween = create_tween()
	_camera_shake_tween.tween_property(_camera, "position", origin + Vector3(-strength, strength * 0.35, 0.0), duration * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_camera_shake_tween.tween_property(_camera, "position", origin + Vector3(strength * 0.8, -strength * 0.25, 0.0), duration * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_shake_tween.tween_property(_camera, "position", origin + Vector3(-strength * 0.4, strength * 0.15, 0.0), duration * 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_shake_tween.tween_property(_camera, "position", origin, duration * 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	AudioManager.play_sfx("leaves_trap_fall")

func _update_beak_facing() -> void:
	for beak in _beak_origins:
		_apply_beak_facing(beak, _facing_left)


func _apply_beak_facing(beak: Sprite3D, facing_left: bool) -> void:
	var origin: Transform3D = _beak_origins[beak]
	beak.flip_h = facing_left

	if not facing_left:
		beak.transform = origin
		return

	var mirror := Basis(
		Vector3(-1.0, 0.0, 0.0),
		Vector3(0.0, 1.0, 0.0),
		Vector3(0.0, 0.0, 1.0)
	)
	beak.transform = Transform3D(
		mirror * origin.basis * mirror,
		Vector3(-origin.origin.x, origin.origin.y, origin.origin.z)
	)

func _play_cuckoo() -> void:
	print("Cuckooing")
	cuckoo_area.monitoring = true
	_cuckoo_animation()
	await get_tree().create_timer(.1).timeout
	cuckoo_area.monitoring = false

func _cuckoo_animation() -> void:
	var cuckoo_vfx = cuckoo_scene.instantiate() as MeshInstance3D
	# TODO: Change to cuckoo sound, add fart to poop if you so desire
	AudioManager.play_sfx("cuckoo")
	get_tree().current_scene.add_child(cuckoo_vfx)
	cuckoo_vfx.global_transform.origin = cuckoo_vfx_spawn.global_transform.origin

	var cuckoo_mesh = cuckoo_vfx.mesh as TorusMesh

	cuckoo_mesh.inner_radius = 0.2
	cuckoo_mesh.outer_radius = 0.3
	#reset the material's alpha:
	cuckoo_mesh.material.set("albedo_color", Color(1, 1, 1, 1))

	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(cuckoo_mesh, "inner_radius", cuckoo_radius, 1.25).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(cuckoo_mesh, "outer_radius", cuckoo_radius + 0.1, 1.25).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(cuckoo_mesh.material, "albedo_color:a", 0.0, 1.25).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	await tween.finished
	print("Cuckooing finished")
	cuckoo_vfx.visible = false
	cuckoo_vfx.queue_free()

func is_cuckoo_target(enemy: Enemy) -> bool:
	if enemy == null or cuckoo_targets.is_empty():
		return false
	for target in cuckoo_targets:
		if enemy.is_in_group(target):
			return true
	return false

func _on_cuckoo_area_body_entered(body: Node3D) -> void:
	print("Player: Cuckoo found body ", body.name, "... is enemy? " , body is Enemy)
	if body is Enemy:
		print("Player: Cuckoo found enemy ", body.name, "... is cuckoo target? " , is_cuckoo_target(body))
	if body is Enemy and is_cuckoo_target(body):
		print("Player: Cucking enemy", body.name)
		(body as Enemy).get_cucked(self)
