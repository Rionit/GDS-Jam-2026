extends Node
# Template game scene. Swap this root node to Node2D or Node3D after forking.

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _on_back_to_menu_pressed() -> void:
	GameManager.back_to_menu()
