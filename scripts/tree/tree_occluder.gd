extends StaticBody3D
class_name TreeOccluder

## Simple occlusion body for one tree.
##
## The body is hit by the camera's occluder raycast. When hit, every Sprite3D
## under [member sprite_root] is faded to [member occluded_modulate]. The tree's
## own script does not need to know whether it is generated or baked; sprites
## are discovered deferred after [TreeGenerator] has populated the tree.

const GROUP: String = "tree_occluder"

@export_group("References")
## Node containing the sprites that should fade. Default is the tree Rotator.
@export var sprite_root: NodePath = ^".."

@export_group("Occlusion")
## Modulate applied while the tree is between the camera and the player.
@export var occluded_modulate: Color = Color(1.0, 1.0, 1.0, 0.25)
## Seconds taken to fade in/out.
@export_range(0.0, 1.0, 0.01) var fade_duration: float = 0.12

var _sprites: Array[Sprite3D] = []
var _original_modulates: Dictionary = {}
var _fade_tweens: Dictionary = {}
var _is_occluded: bool = false


func _ready() -> void:
	if not is_in_group(GROUP):
		add_to_group(GROUP)
	call_deferred("refresh_sprites")


func _exit_tree() -> void:
	_kill_fade_tweens()


## Re-discovers sprites. Safe to call after regenerating or baking a tree.
func refresh_sprites() -> void:
	_kill_fade_tweens()
	_sprites.clear()
	_original_modulates.clear()

	var root := get_node_or_null(sprite_root)
	if root == null:
		root = get_parent()
	if root == null:
		return

	_collect_sprites(root)
	if _is_occluded:
		_apply_modulate()


## Called by the camera occlusion raycast.
func set_occluded(value: bool) -> void:
	if _sprites.is_empty():
		refresh_sprites()
	if _is_occluded == value:
		return

	_is_occluded = value
	_apply_modulate()


func _collect_sprites(node: Node) -> void:
	var sprite := node as Sprite3D
	if sprite != null:
		_sprites.append(sprite)
		_original_modulates[sprite] = sprite.modulate

	for child in node.get_children():
		_collect_sprites(child)


func _apply_modulate() -> void:
	for sprite in _sprites:
		if not is_instance_valid(sprite):
			continue

		var target: Color = occluded_modulate
		if not _is_occluded:
			target = Color.WHITE
			if _original_modulates.has(sprite):
				target = _original_modulates[sprite]

		if sprite.modulate.is_equal_approx(target):
			continue

		var tween := _fade_tweens.get(sprite, null) as Tween
		if tween != null and tween.is_valid():
			tween.kill()

		tween = create_tween()
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.tween_property(sprite, "modulate", target, maxf(fade_duration, 0.0))
		_fade_tweens[sprite] = tween


func _kill_fade_tweens() -> void:
	for value in _fade_tweens.values():
		var tween := value as Tween
		if tween != null and tween.is_valid():
			tween.kill()
	_fade_tweens.clear()
