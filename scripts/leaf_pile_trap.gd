extends Trap
class_name LeafPileTrap

## Leaf pile hides a hole. On trigger it reveals the hole, centers the player,
## briefly holds them, then lets physics drop them before killing.

@export_group("Leaf Pile")
## Seconds the player is held over the hole before falling.
@export var capture_delay: float = 0.1
## Seconds after the fall starts before the player is killed.
@export var kill_delay: float = 0.5


func _on_triggered(victim: Node) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	if not victim.has_method("capture_for_hole") or not victim.has_method("release_hole_fall"):
		super._on_triggered(victim)
		return

	# Reveal the hole under the leaves.
	if sprite:
		sprite.visible = false

	var center := sprite.global_position if sprite != null else global_position
	victim.capture_for_hole(center)
	AudioManager.play_sfx("leaves_trap")
	


	await get_tree().create_timer(capture_delay).timeout
	if not _can_continue_trap_sequence(victim):
		return

	victim.release_hole_fall()
	AudioManager.play_sfx("leaves_trap_fall")
	await get_tree().create_timer(kill_delay).timeout
	if not _can_continue_trap_sequence(victim):
		return

	GameManager.kill_player(death_message, death_type, victim)


func _can_continue_trap_sequence(victim: Node) -> bool:
	if not is_inside_tree() or is_defused:
		return false
	if victim == null or not is_instance_valid(victim):
		return false
	if not victim.is_inside_tree():
		return false
	if GameManager.state == GameManager.State.GAME_OVER:
		return false
	if victim.get("is_dead") == true:
		return false
	return true
