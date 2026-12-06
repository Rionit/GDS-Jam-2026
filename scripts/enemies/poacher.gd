extends Enemy
class_name Poacher

@export_category("Capture")
## Animation played when the poacher captures the player with a cage.
@export var captured_animation: StringName = &"captured"

var _is_capturing_player: bool = false


func attack_target(_target: Node3D) -> void:
	## Plays capture animation on poacher, reveals cage on player, and triggers death.
	print("Poacher attacking target: ", _target)
	if _target is PlayerController:
		var player := _target as PlayerController
		player.set_cage_visible()
		_play_captured_animation()
		GameManager.kill_player("[color=red][wave amp=40 freq=2 connected =1]would avoid hunters[/wave][/color]")
	else:
		_target.queue_free() # Placeholder

	await get_tree().create_timer(5.0).timeout
	_is_capturing_player = false
	on_act_finished.emit(current_target)


func _play_captured_animation() -> void:
	_is_capturing_player = true
	if enemy_sprite == null or enemy_sprite.sprite_frames == null:
		return
	if captured_animation != &"" and enemy_sprite.sprite_frames.has_animation(captured_animation):
		enemy_sprite.play(captured_animation)
		AudioManager.play_sfx("cage_close")


func _update_enemy_animation() -> void:
	if _is_capturing_player:
		return
	super._update_enemy_animation()


func get_repulsed() -> void:
	_is_capturing_player = false
	super.get_repulsed()
	
