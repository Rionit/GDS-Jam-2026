extends Node
class_name OccluderFade

const META_CONTROLLER: StringName = &"occluder_fade_controller"

@export var root: NodePath = NodePath()
@export var occluded_modulate: Color = Color(1.0, 1.0, 1.0, 0.125)
@export var fade_duration: float = 0.12

var _sprites: Array[SpriteBase3D] = []
var _originals: Dictionary = {}
var _tweens: Dictionary = {}
var _is_occluded: bool = false


func _ready() -> void:
	var search_root := get_node_or_null(root)
	if search_root == null:
		search_root = get_parent() if get_parent() != null else self

	_discover.call_deferred(search_root)

func set_occluded(value: bool) -> void:
	if _is_occluded == value:
		return
	_is_occluded = value
	_apply()


func _discover(node: Node) -> void:
	if node is SpriteBase3D:
		var sprite := node as SpriteBase3D
		if not _sprites.has(sprite):
			_sprites.append(sprite)
			_originals[sprite] = sprite.modulate
	elif node is CollisionObject3D:
		var body := node as CollisionObject3D
		if body.collision_layer & Constants.OCCLUDER_MASK != 0:
			body.set_meta(META_CONTROLLER, self)

	for child in node.get_children():
		_discover(child)


func _apply() -> void:
	for sprite in _sprites:
		if not is_instance_valid(sprite):
			continue
		var target: Color = occluded_modulate if _is_occluded else _originals.get(sprite, Color.WHITE)
		if _tweens.has(sprite) and (_tweens[sprite] as Tween).is_valid():
			(_tweens[sprite] as Tween).kill()
		if fade_duration <= 0.0:
			sprite.modulate = target
			continue
		var tween := create_tween()
		tween.tween_property(sprite, "modulate", target, fade_duration)
		_tweens[sprite] = tween
