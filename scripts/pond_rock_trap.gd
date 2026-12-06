extends Trap
class_name PodRockTrap

func _on_triggered(victim: Node) -> void:
	if sprite:
		sprite.visible = false
		GameManager.kill_player(death_message, death_type, victim)

func _refresh_visual() -> void:
	super._refresh_visual()
	if sprite and is_defused and defused_texture != null:
		sprite.visible = true
