extends Node3D
class_name KillZone

@export_group("Identity")
## Message fragment appended to "Everything will be OK... If you ".
@export_multiline var death_message: String = "don't fall in the trap next time..."
@export var death_type: StringName = "water"

@export_group("References")
@export var kill_area: Area3D

func _ready() -> void:
	_connect_areas()

func _is_player(node: Node) -> bool:
	return node != null and node.is_in_group("player")

func _connect_areas() -> void:
	if kill_area and not kill_area.body_entered.is_connected(_on_kill_area_body_entered):
		kill_area.body_entered.connect(_on_kill_area_body_entered)

func _on_kill_area_body_entered(body: Node3D) -> void:
	if _is_player(body):
		GameManager.kill_player(death_message, death_type, body)
