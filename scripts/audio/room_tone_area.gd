extends Area3D
class_name RoomToneArea

## Pushes a tagged room tone onto [code]AudioManager[/code]'s zone stack while a
## player body (or player sensor area) is inside, then restores the previous
## tone on exit. Detection uses group membership, so no custom collision layer
## setup is needed: give the player node the group in [code]player_group[/code]
## and leave it on the default physics layer (1).

## Tag from the AudioLibrary's room tones to play while the player is inside.
@export var room_tone_tag: String
## Seconds used for both the fade in and the restore fade out.
@export_range(0.0, 10.0, 0.1) var fade_duration: float = 1.0
## Group that identifies the player (or a player-attached sensor Area3D).
@export var player_group: StringName = &"player"
## When false, entering still switches the tone but exiting never restores it.
@export var restore_on_exit: bool = true

var _entered_nodes: Dictionary = {}

func _ready() -> void:
	if room_tone_tag == "":
		printerr(self.name + " is missing a room tone tag!")
	
	# This area is a sensor only; the group check does the real filtering.
	collision_layer = 0
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _exit_tree() -> void:
	_entered_nodes.clear()
	if restore_on_exit:
		AudioManager.pop_room_tone(self)

func _on_body_entered(body: Node) -> void:
	_on_detected_entered(body)

func _on_body_exited(body: Node) -> void:
	_on_detected_exited(body)

func _on_detected_entered(node: Node) -> void:
	if room_tone_tag.is_empty() or not node.is_in_group(player_group):
		return

	AudioManager.push_room_tone(room_tone_tag, fade_duration, self)

func _on_detected_exited(node: Node) -> void:
	if room_tone_tag.is_empty() or not node.is_in_group(player_group):
		return
	if restore_on_exit:
		AudioManager.pop_room_tone(self)
