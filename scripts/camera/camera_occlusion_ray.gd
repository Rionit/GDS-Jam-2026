extends Camera3D
class_name CameraOcclusionRay

## Fades every tree occluder intersected between this camera and [member target].
##
## The raycast uses a dedicated physics layer so it never hits the player,
## ground, traps, or gameplay collision bodies. Multiple hits are supported:
## the query is repeated past each hit until no more occluders are found.

@export_group("Ray")
## Point the ray is traced toward. Defaults to the player root on the player scene.
@export var target: Node3D
## Offset from the target origin. The player camera focus is about 0.8 units up.
@export var target_offset: Vector3 = Vector3(0.0, 0.8, 0.0)
## Physics mask containing only tree occluders (layer 8, see Constants.OCCLUDER_MASK).
@export_flags_3d_physics var occluder_mask: int = 128
## Maximum number of occluder hits processed per frame.
@export_range(1, 64, 1) var max_hits: int = 32
## Small offset used to continue the ray past each hit.
@export_range(0.0, 0.01, 0.0001) var hit_epsilon: float = 0.001

var _occluded_trees: Dictionary = {}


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
	var hit_trees: Dictionary = {}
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
		var tree := _resolve_tree_occluder(collider)
		if tree != null:
			hit_trees[tree.get_instance_id()] = tree

		if collider is CollisionObject3D:
			excluded.append((collider as CollisionObject3D).get_rid())

		var hit_position: Vector3 = ray_from
		if hit.has("position"):
			hit_position = hit["position"]
		ray_from = hit_position + direction * hit_epsilon

		if ray_from.distance_to(to) <= hit_epsilon:
			break

	_apply_hit_trees(hit_trees)


func _resolve_tree_occluder(collider: Variant) -> Node:
	var node := collider as Node
	if node == null:
		return null

	var current: Node = node
	while current != null:
		if current.has_method("set_occluded"):
			return current
		current = current.get_parent()
	return null


func _apply_hit_trees(hit_trees: Dictionary) -> void:
	for id in _occluded_trees.keys():
		if hit_trees.has(id):
			continue
		var tree: Node = _occluded_trees[id]
		if is_instance_valid(tree):
			tree.call("set_occluded", false)

	for id in hit_trees.keys():
		if _occluded_trees.has(id):
			continue
		var tree: Node = hit_trees[id]
		if is_instance_valid(tree):
			tree.call("set_occluded", true)

	_occluded_trees = hit_trees


func _restore_all_occluders() -> void:
	for id in _occluded_trees.keys():
		var tree: Node = _occluded_trees[id]
		if is_instance_valid(tree):
			tree.call("set_occluded", false)
	_occluded_trees.clear()
