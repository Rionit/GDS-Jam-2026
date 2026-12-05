@tool
extends Node3D
class_name Rotator

@export var rotate_in_editor: bool = true:
	set(value):
		rotate_in_editor = value
		if Engine.is_editor_hint() and is_node_ready():
			_apply_rotation()

func _ready() -> void:
	_apply_rotation()

func _apply_rotation() -> void:
	if Engine.is_editor_hint() and not rotate_in_editor:
		rotation = Vector3.ZERO
		return
	rotation = Vector3.ZERO
	rotate_x(deg_to_rad(-30.0))
