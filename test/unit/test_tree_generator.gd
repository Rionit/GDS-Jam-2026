extends GutTest

const TREE_SCENE: PackedScene = preload("res://scenes/tree.tscn")


func test_generation_from_seed_is_deterministic() -> void:
	var tree := TREE_SCENE.instantiate() as TreeGenerator
	add_child_autofree(tree)

	var generated := tree.get_node("Rotator/Generated") as Node3D
	assert_gt(generated.get_child_count(), 0, "The tree should generate branches and leaves.")

	var first_result := _snapshot(generated)
	tree.generate_from_seed()
	var second_result := _snapshot(generated)

	assert_eq(first_result, second_result, "The same seed must produce the same tree.")
	assert_gt(first_result.size(), 0)


func test_zero_spawn_chance_skips_that_marker() -> void:
	var tree := TREE_SCENE.instantiate() as TreeGenerator
	add_child_autofree(tree)
	tree.max_branches = 0

	var branch_markers := tree.get_node("Rotator/Trunk/BranchPositions")
	var first_branch_marker := branch_markers.get_child(0) as BranchPosition
	first_branch_marker.spawn_chance = 0.0
	tree.generate_from_seed()

	assert_eq(_count_branch_instances(tree), branch_markers.get_child_count() - 1)


func test_trunk_leaf_markers_spawn_leaves() -> void:
	var tree := TREE_SCENE.instantiate() as TreeGenerator
	add_child_autofree(tree)
	tree.max_branches = 0

	for marker in tree.get_node("Rotator/Trunk/BranchPositions").get_children():
		marker.spawn_chance = 0.0

	var trunk_leaf_markers := tree.get_node("Rotator/Trunk/LeavesPositions")
	for marker in trunk_leaf_markers.get_children():
		marker.spawn_chance = 1.0

	tree.generate_from_seed()

	assert_eq(_count_leaf_instances(tree), trunk_leaf_markers.get_child_count())


func test_max_branches_limits_the_tree_instance() -> void:
	var tree := TREE_SCENE.instantiate() as TreeGenerator
	add_child_autofree(tree)

	tree.max_branches = 3
	tree.generate_from_seed()

	assert_eq(_count_branch_instances(tree), 3)


func test_branch_depth_is_side_based_and_increases_per_branch() -> void:
	var tree := TREE_SCENE.instantiate() as TreeGenerator
	add_child_autofree(tree)
	tree.max_branches = 0
	tree.branch_z_jitter = 0.0

	var marker_parent := tree.get_node("Rotator/Trunk/BranchPositions")
	var markers := marker_parent.get_children()
	for i in markers.size():
		var marker := markers[i] as BranchPosition
		marker.spawn_chance = 1.0
		marker.depth = TreeMarker.DepthLayer.FRONT
		marker.side = (
			BranchPosition.BranchSide.LEFT
			if i % 2 == 0
			else BranchPosition.BranchSide.RIGHT
		)

	tree.generate_from_seed()

	var generated := tree.get_node("Rotator/Generated") as Node3D
	var branches: Array[Node3D] = []
	for child in generated.get_children():
		if child.scene_file_path == "res://scenes/tree/branch.tscn":
			branches.append(child)

	assert_eq(branches.size(), markers.size())

	var first_marker := markers[0] as TreeMarker
	var first_axis := first_marker.global_transform.basis.z.normalized()
	var first_offset := _branch_depth_offset(branches[0], first_marker, first_axis)
	var first_is_left := branches[0].global_transform.basis.x.x < 0.0
	var positive_side_is_left := first_is_left == (first_offset > 0.0)

	for i in branches.size():
		var marker := markers[i] as TreeMarker
		var branch := branches[i]
		var depth_axis := marker.global_transform.basis.z.normalized()
		var offset := _branch_depth_offset(branch, marker, depth_axis)
		var is_left := branch.global_transform.basis.x.x < 0.0
		var expected_sign := 1.0 if is_left == positive_side_is_left else -1.0
		var expected_magnitude := tree.branch_side_z_offset + tree.branch_z_offset_step * i
		assert_almost_eq(offset, expected_sign * expected_magnitude, 0.001)


func _branch_depth_offset(branch: Node3D, marker: TreeMarker, depth_axis: Vector3) -> float:
	var delta := branch.global_position - marker.global_position
	return delta.dot(depth_axis) - TreeMarker.DEPTH_OFFSET


func _count_branch_instances(tree: TreeGenerator) -> int:
	var branch_count := 0
	var generated := tree.get_node("Rotator/Generated") as Node3D
	for child in generated.get_children():
		if child.scene_file_path == "res://scenes/tree/branch.tscn":
			branch_count += 1
	return branch_count


func _count_leaf_instances(tree: TreeGenerator) -> int:
	var leaf_count := 0
	var generated := tree.get_node("Rotator/Generated") as Node3D
	for child in generated.get_children():
		if child.scene_file_path == "res://scenes/tree/leaves.tscn":
			leaf_count += 1
	return leaf_count


func _snapshot(generated: Node3D) -> Array[String]:
	var result: Array[String] = []
	for child in generated.get_children():
		result.append("%s|%s" % [child.name, child.global_transform])
	return result
