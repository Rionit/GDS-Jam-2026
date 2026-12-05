extends Node3D

var is_interactable := false
var player: PlayerController = null

func _on_interact_area_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		is_interactable = true
		player = body

func _on_interact_area_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		is_interactable = false
		player = null

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and is_interactable:
		player.refill_poops()
