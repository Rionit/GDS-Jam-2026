extends Node3D
class_name PoisonBerryBush

const BUSH_WITH_POISON_BERRIES = preload("uid://cctccxeg78acv")
const BUSH_EMPTY: Texture2D = preload("uid://bmxx6n076bkge")

@export var berry_item_scene: PackedScene
@export var respawn_time: float = 10.0

@onready var bush: Sprite3D = %Bush

var has_berry: bool = true
var _player_in_range: PlayerController = null


func _ready() -> void:
	_refresh_visual()


func _refresh_visual() -> void:
	if bush != null:
		bush.texture = BUSH_WITH_POISON_BERRIES if has_berry else BUSH_EMPTY


func _on_interact_area_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		_player_in_range = body
		_player_in_range.show_question_mark()


func _on_interact_area_body_exited(body: Node3D) -> void:
	if body == _player_in_range:
		if _player_in_range != null and is_instance_valid(_player_in_range):
			_player_in_range.hide_question_mark()
		_player_in_range = null


func _unhandled_input(event: InputEvent) -> void:
	if not has_berry or _player_in_range == null:
		return
	if event.is_action_pressed("interact") and not _player_in_range.has_beak_berry():
		if _player_in_range.give_beak_berry(berry_item_scene):
			has_berry = false
			_refresh_visual()
			_start_respawn_timer()


func _start_respawn_timer() -> void:
	if respawn_time <= 0.0:
		return
	await get_tree().create_timer(respawn_time).timeout
	has_berry = true
	_refresh_visual()
