extends Node

class_name LevelData

@export var exit_points : Array[Marker3D]


func _ready():
	GameManager.escape_locations.clear()
	for exit_point in exit_points:
		GameManager.escape_locations.append(exit_point.global_position)
