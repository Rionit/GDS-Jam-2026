extends StaticBody3D

## Minimal duck-typed interactable used by scenes/fps_demo.tscn.
## Implements the three methods PlayerController looks for; no class_name needed.

@export var mesh: MeshInstance3D

var _activation_count: int = 0


func interact(_player: Node) -> void:
	_activation_count += 1
	print("FPS demo interactable activated %d time(s)." % _activation_count)


func highlight() -> void:
	if mesh:
		mesh.scale = Vector3.ONE * 1.08


func unhighlight() -> void:
	if mesh:
		mesh.scale = Vector3.ONE
