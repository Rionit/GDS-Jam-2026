extends Node3D

@export var level_start_monologue: Array[MonologueLine]

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	await get_tree().create_timer(0.05).timeout
	DialogueManager.play_monologue(level_start_monologue, true)
