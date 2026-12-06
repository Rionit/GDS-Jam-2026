extends Area3D

class_name FinishLine

@export_file("*.tscn") var next_level_scene_path: String = ""

var _activated: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	print("Entered finish line")
	if _activated or not body.is_in_group(&"player"):
		print("Player not eligible")
		return

	var level_over_ui := body.get_node_or_null("CanvasLayer/LevelOverUI") as LevelOverUI
	if level_over_ui == null:
		push_error("FinishLine: Player is missing its LevelOverUI.")
		return

	var current_scene := get_tree().current_scene
	if current_scene == null or current_scene.scene_file_path.is_empty():
		push_error("FinishLine: Cannot complete a level without a current scene path.")
		return
	if not GameManager.complete_level():
		print("AAAAAAAAAA")
		return

	_activated = true
	EventBus.level_completed.emit(current_scene.scene_file_path)
	DialogueManager.stop_dialogue()
	level_over_ui.show_level_complete(next_level_scene_path)
