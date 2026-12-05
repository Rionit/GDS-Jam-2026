extends Camera3D
class_name CameraOcclusionRay

## Fades every occluder intersected between this camera and [member target].
##
## The raycast uses a dedicated physics layer so it never hits the player,
## ground, traps, or gameplay collision bodies. Multiple hits are supported:
## the query is repeated past each hit until no more occluders are found.

@export_group("Ray")
## Point the ray is traced toward. Defaults to the camera's parent.
@export var target: Node3D
## Offset from the target origin.
@export var target_offset: Vector3 = Vector3(0.0, 0.8, 0.0)
## Physics mask containing occluders (layer 8, see Constants.OCCLUDER_MASK).
@export_flags_3d_physics var occluder_mask: int = 128
## Maximum number of occluder hits processed per frame.
@export_range(1, 64, 1) var max_hits: int = 32
## Small offset used to continue the ray past each hit.
@export_range(0.0, 0.01, 0.0001) var hit_epsilon: float = 0.001

var _occluded: Dictionary = {}


func _ready() -> void:
	if target == null:
		target = get_parent() as Node3D


func _process(_delta: float) -> void:
	_update_occlusion()


func _exit_tree() -> void:
	_restore_all_occluders()


func _update_occlusion() -> void:
	if target == null:
		return

	var world := get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	if space == null:
		return

	var from := global_position
	var to := target.global_position + target_offset
	var segment := to - from
	var distance := segment.length()
	if distance <= 0.0:
		return

	var direction := segment / distance
	var hit_occluders: Dictionary = {}
	var excluded: Array[RID] = []
	var ray_from := from

	for _i in range(maxi(max_hits, 1)):
		var query := PhysicsRayQueryParameters3D.create(
			ray_from, to, occluder_mask, excluded
		)
		query.collide_with_bodies = true
		query.collide_with_areas = false
		query.hit_from_inside = true

		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			break

		var collider: Variant = hit.get("collider")
		var occluder := _resolve_occluder(collider)
		if occluder != null:
			hit_occluders[occluder.get_instance_id()] = occluder

		if collider is CollisionObject3D:
			excluded.append((collider as CollisionObject3D).get_rid())

		var hit_position: Vector3 = ray_from
		if hit.has("position"):
			hit_position = hit["position"]
		ray_from = hit_position + direction * hit_epsilon

		if ray_from.distance_to(to) <= hit_epsilon:
			break

	_apply_hit_occluders(hit_occluders)


func _resolve_occluder(collider: Variant) -> Node:
	var node := collider as Node
	if node == null:
		return null

	# Prefer explicit controller metadata (supports bodies placed anywhere).
	if node.has_meta(&"occluder_fade_controller"):
		var controller := node.get_meta(&"occluder_fade_controller") as Node
		if controller != null and is_instance_valid(controller) and controller.has_method("set_occluded"):
			return controller

	var current: Node = node
	while current != null:
		if current.has_method("set_occluded"):
			return current
		current = current.get_parent()
	return null


func _apply_hit_occluders(hit_occluders: Dictionary) -> void:
	for id in _occluded.keys():
		if hit_occluders.has(id):
			continue
		var occluder: Node = _occluded[id]
		if is_instance_valid(occluder):
			occluder.call("set_occluded", false)

	for id in hit_occluders.keys():
		if _occluded.has(id):
			continue
		var occluder: Node = hit_occluders[id]
		if is_instance_valid(occluder):
			occluder.call("set_occluded", true)

	_occluded = hit_occluders


func _restore_all_occluders() -> void:
	for id in _occluded.keys():
		var occluder: Node = _occluded[id]
		if is_instance_valid(occluder):
			occluder.call("set_occluded", false)
	_occluded.clear()
