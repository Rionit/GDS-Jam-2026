@tool
extends Node3D
class_name TreeGenerator

enum GenerationMode { RUNTIME_SEED, BAKED_RESOURCE }

@export_category("Scenes")
## Scene instanced at every branch marker.
@export var branch_scene: PackedScene
## Scene instanced at every leaf marker.
@export var leaves_scene: PackedScene

@export_category("Generation")
## Fixed recipe for the tree. Press "Randomize Preview" to pick a new one.
@export var seed: int = 1
## Maximum number of branches spawned by this tree instance. 0 = unlimited.
@export_range(0, 256, 1) var max_branches: int = 0
## Generate from the seed at runtime, or load the optional baked resource instead.
@export var generation_mode: GenerationMode = GenerationMode.RUNTIME_SEED
## Rebuild the editor preview whenever the scene is opened.
@export var auto_preview_in_editor: bool = true

@export_category("Depth")
## Base Z offset for the branch side chosen as positive at generation start.
## The opposite side receives the negated offset.
@export_range(0.0, 0.5, 0.001) var branch_side_z_offset: float = 0.03
## Extra Z offset added for every spawned branch, so later branches sit further out.
@export_range(0.0, 0.5, 0.001) var branch_z_offset_step: float = 0.01
## Optional random extra depth added on the branch's chosen side.
## Keep at 0 for an exact side-based depth ordering.
@export_range(0.0, 0.5, 0.001) var branch_z_jitter: float = 0.0
## Additive random Z offset applied to every leaf/bush, on top of its marker depth.
@export_range(0.0, 0.5, 0.001) var leaves_z_jitter: float = 0.015

@export_category("Baking")
## Optional PackedScene output written by "Bake to Resource".
@export_file("*.tscn") var baked_scene_path: String = "res://resources/trees/tree_1_generated.tscn"

@export_category("Actions")
@export_tool_button("Randomize Preview") var _randomize_preview_button = randomize_preview
@export_tool_button("Generate (Same Seed)") var _generate_preview_button = generate_from_seed
@export_tool_button("Bake to Resource") var _bake_button = bake_to_resource
@export_tool_button("Clear Preview") var _clear_preview_button = clear_generated

const GENERATED_PATH := ^"Rotator/Generated"

var _is_generating := false


func _ready() -> void:
	if Engine.is_editor_hint():
		if auto_preview_in_editor:
			generate_from_seed()
		return

	if generation_mode == GenerationMode.BAKED_RESOURCE:
		if not _instantiate_baked_resource():
			generate_from_seed()
	else:
		generate_from_seed()


## Picks a new seed and rebuilds the editor preview.
func randomize_preview() -> void:
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.randomize()
	seed = seed_rng.randi()
	generate_from_seed()


## Rebuilds the generated content using the currently assigned seed.
func generate_from_seed() -> void:
	generate_tree(seed)


## Rebuilds the generated content using an explicit seed.
func generate_tree(tree_seed: int) -> void:
	if _is_generating:
		return

	_is_generating = true
	var generated_root := _get_generated_root()
	if generated_root == null:
		_is_generating = false
		return
	_clear_generated(generated_root)

	if branch_scene == null:
		push_warning("TreeGenerator: branch_scene is not assigned; nothing to generate.")
		_is_generating = false
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = tree_seed

	# Pick one side to sit in front of the tree. Every branch on that side gets
	# a positive depth offset; the other side gets the matching negative offset.
	var positive_side_is_left := rng.randi() % 2 == 0

	var trunk := get_node_or_null("Rotator/Trunk")
	if trunk == null:
		trunk = self

	var branch_markers: Array = []
	_collect_branch_markers(trunk, branch_markers)

	# When a limit is active, shuffle the candidate markers deterministically so
	# the same few trunk positions are not always the only ones selected.
	if max_branches > 0 and branch_markers.size() > max_branches:
		_shuffle_with_rng(branch_markers, rng)

	var branch_index := 0
	var leaf_index := 0
	for marker in branch_markers:
		if max_branches > 0 and branch_index >= max_branches:
			break
		if not _roll_chance(marker.spawn_chance, rng):
			continue

		var branch := branch_scene.instantiate()
		if branch == null:
			continue

		var depth_index := branch_index
		branch.name = "Branch_%d" % branch_index
		branch_index += 1
		generated_root.add_child(branch)

		var is_left := _branch_is_left(marker.side, rng)
		var side_sign := 1.0 if is_left == positive_side_is_left else -1.0
		var side_depth := branch_side_z_offset + branch_z_offset_step * depth_index
		side_depth += absf(_random_z_jitter(branch_z_jitter, rng))

		var branch_transform := _get_marker_transform(marker, rng, side_sign * side_depth)
		if is_left:
			var basis := branch_transform.basis
			basis.x = -basis.x
			branch_transform.basis = basis

		branch.global_transform = branch_transform

		if leaves_scene == null:
			continue

		var leaf_markers: Array = []
		_collect_leaf_markers(branch, leaf_markers)
		for leaf_marker in leaf_markers:
			leaf_index = _spawn_leaf(leaf_marker, generated_root, rng, leaf_index, "Leaf")

	# Leaves can also grow directly from the trunk. These markers live under
	# Rotator/Trunk/LeavesPositions, separate from the branch markers.
	if leaves_scene != null:
		var trunk_leaf_markers: Array = []
		_collect_leaf_markers(trunk, trunk_leaf_markers)
		var trunk_leaf_index := 0
		for leaf_marker in trunk_leaf_markers:
			trunk_leaf_index = _spawn_leaf(
				leaf_marker, generated_root, rng, trunk_leaf_index, "TrunkLeaf"
			)

	_is_generating = false


## Removes the current preview/baked content from the generated container.
func clear_generated() -> void:
	var generated_root := get_node_or_null(GENERATED_PATH) as Node3D
	if generated_root != null:
		_clear_generated(generated_root)


## Saves the current preview as an optional PackedScene resource.
func bake_to_resource() -> void:
	if not Engine.is_editor_hint():
		push_warning("TreeGenerator: baking is only available in the editor.")
		return

	if baked_scene_path.is_empty():
		push_warning("TreeGenerator: baked_scene_path is empty.")
		return

	var generated_root := _get_generated_root()
	if generated_root == null:
		return
	if generated_root.get_child_count() == 0:
		generate_from_seed()

	if generated_root.get_child_count() == 0:
		push_warning("TreeGenerator: nothing to bake.")
		return

	if not _ensure_parent_directory(baked_scene_path):
		push_error("TreeGenerator: could not create the bake output directory.")
		return

	# PackedScene only serializes nodes owned by its root. Temporarily assign
	# preview nodes to Generated so the bake keeps its branch/leaf instances.
	var previous_owners := {}
	for child in generated_root.get_children():
		previous_owners[child] = child.owner
		child.owner = generated_root

	var packed := PackedScene.new()
	var pack_error := packed.pack(generated_root)

	for child in generated_root.get_children():
		child.owner = previous_owners.get(child, null)

	if pack_error != OK:
		push_error("TreeGenerator: failed to pack the generated tree (error %d)." % pack_error)
		return

	var save_error := ResourceSaver.save(packed, baked_scene_path)
	if save_error != OK:
		push_error("TreeGenerator: failed to save '%s' (error %d)." % [baked_scene_path, save_error])
		return

	print("TreeGenerator: baked tree to ", baked_scene_path)


func _get_generated_root() -> Node3D:
	var generated_root := get_node_or_null(GENERATED_PATH) as Node3D
	if generated_root != null:
		return generated_root

	var rotator := get_node_or_null("Rotator")
	if rotator == null:
		push_error("TreeGenerator: Rotator node is missing.")
		return null

	generated_root = Node3D.new()
	generated_root.name = "Generated"
	rotator.add_child(generated_root)
	return generated_root


func _clear_generated(generated_root: Node3D) -> void:
	for child in generated_root.get_children():
		generated_root.remove_child(child)
		child.free()


func _collect_branch_markers(node: Node, result: Array) -> void:
	for child in node.get_children():
		if child is BranchPosition:
			result.append(child)
		_collect_branch_markers(child, result)


func _collect_leaf_markers(node: Node, result: Array) -> void:
	for child in node.get_children():
		if child is LeafPosition:
			result.append(child)
		_collect_leaf_markers(child, result)


func _spawn_leaf(
	leaf_marker: TreeMarker,
	generated_root: Node3D,
	rng: RandomNumberGenerator,
	index: int,
	name_prefix: String
) -> int:
	if not _roll_chance(leaf_marker.spawn_chance, rng):
		return index

	var leaf := leaves_scene.instantiate()
	if leaf == null:
		return index

	leaf.name = "%s_%d" % [name_prefix, index]
	generated_root.add_child(leaf)

	var leaf_jitter := _random_z_jitter(leaves_z_jitter, rng)
	leaf.global_transform = _get_marker_transform(leaf_marker, rng, leaf_jitter)
	return index + 1


func _get_marker_transform(
	marker: TreeMarker, rng: RandomNumberGenerator, extra_z_offset: float = 0.0
) -> Transform3D:
	var result := marker.global_transform
	var depth_axis := result.basis.z
	if depth_axis.length_squared() > 0.0:
		var z_offset := marker.get_depth_offset(rng) + extra_z_offset
		result.origin += depth_axis.normalized() * z_offset
	return result


func _random_z_jitter(amount: float, rng: RandomNumberGenerator) -> float:
	if amount <= 0.0:
		return 0.0
	return rng.randf_range(-amount, amount)


func _shuffle_with_rng(values: Array, rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value = values[i]
		values[i] = values[j]
		values[j] = value


func _branch_is_left(side: int, rng: RandomNumberGenerator) -> bool:
	match side:
		BranchPosition.BranchSide.LEFT:
			return true
		BranchPosition.BranchSide.RIGHT:
			return false
		_:
			return rng.randi() % 2 == 0


func _roll_chance(chance: float, rng: RandomNumberGenerator) -> bool:
	if chance <= 0.0:
		return false
	if chance >= 1.0:
		return true
	return rng.randf() < chance


func _instantiate_baked_resource() -> bool:
	if baked_scene_path.is_empty() or not ResourceLoader.exists(baked_scene_path):
		push_warning("TreeGenerator: baked resource '%s' was not found; generating from seed." % baked_scene_path)
		return false

	var packed := ResourceLoader.load(baked_scene_path) as PackedScene
	if packed == null:
		push_warning("TreeGenerator: '%s' is not a PackedScene; generating from seed." % baked_scene_path)
		return false

	var instance := packed.instantiate()
	if instance == null:
		push_warning("TreeGenerator: could not instantiate the baked tree; generating from seed.")
		return false

	instance.name = "BakedTree"
	var rotator := get_node_or_null("Rotator")
	if rotator == null:
		add_child(instance)
	else:
		rotator.add_child(instance)
	return true


func _ensure_parent_directory(path: String) -> bool:
	var parent_dir := path.get_base_dir()
	if parent_dir.is_empty():
		return true

	var absolute_dir := ProjectSettings.globalize_path(parent_dir)
	if DirAccess.dir_exists_absolute(absolute_dir):
		return true
	return DirAccess.make_dir_recursive_absolute(absolute_dir) == OK
