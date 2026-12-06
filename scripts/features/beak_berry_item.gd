extends BeakItem
class_name BeakBerryItem

signal consumed

@export var sprite: Sprite3D


func _ready() -> void:
	add_to_group(&"ferret_defuse_item")
	if sprite != null and sprite.texture == null:
		sprite.texture = preload("res://icon.svg")

func is_trap_defuse_item() -> bool:
	return true


func consume() -> void:
	consumed.emit()
	queue_free()
