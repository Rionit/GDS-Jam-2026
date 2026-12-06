extends Node3D
class_name Trap

## Generic 2.5D trap hazard.
##
## Place in a level and configure textures/messages per instance. When the player
## enters [member kill_area], the trap triggers death through [GameManager].
## Revelation is tracked per trap instance ID (not per trap type) and persisted
## by [GameManager], so only the specific trap that killed the player looks
## revealed after restart/crash reload.

signal trap_triggered(trap: Trap, victim: Node)
signal trap_defused(trap: Trap, by: Node)

@export_group("Identity")
## Optional stable per-instance ID. Leave empty to auto-generate from scene/path.
@export var trap_id: StringName = &""
@export var death_type: StringName = &""
## Message fragment appended to "Everything will be OK... If you ".
@export_multiline var death_message: String = "don't fall in the trap next time..."

@export_group("Visuals")
## Sprite shown before this trap instance has ever killed the player.
@export var hidden_texture: Texture2D = preload("res://icon.svg")
## Sprite shown after this trap instance has killed the player before.
@export var revealed_texture: Texture2D = preload("res://icon.svg")
## Optional sprite shown when defused. If null, revealed/hidden texture is kept.
@export var defused_texture: Texture2D

@export_group("Behavior")
## If true, the trap can kill the player.
@export var armed: bool = true
## If true, the trap only triggers once until scene reload.
@export var one_shot: bool = true
## Nodes in this group can defuse the trap when they enter the defuse area.
@export var defuse_item_group: StringName = &"trap_defuse_item"
## Also accept nodes that implement `is_trap_defuse_item() -> bool`.
@export var accept_defuse_method: bool = true

@export_group("References")
@export var sprite: Sprite3D
@export var kill_area: Area3D
@export var defuse_area: Area3D

var is_defused: bool = false
var is_revealed: bool = false
var _triggered: bool = false
var _warning_bodies: Dictionary = {}
var _players_in_defuse_zone: Dictionary = {}


func _ready() -> void:
	trap_id = _resolve_trap_id()

	_warn_if_missing()
	_connect_areas()

	is_revealed = _is_always_revealed() or GameManager.is_trap_revealed(trap_id)
	_refresh_visual()
	_refresh_areas()
	call_deferred("_sync_warning_overlaps")


func _unhandled_input(event: InputEvent) -> void:
	if is_defused or _players_in_defuse_zone.is_empty():
		return
	if not _is_interact_pressed(event):
		return

	for id in _players_in_defuse_zone.keys():
		var player: Node = _players_in_defuse_zone[id]
		if player == null or not is_instance_valid(player):
			continue
		var item := _find_player_defuse_item(player)
		if item != null:
			if player.has_method("consume_beak_berry"):
				player.call("consume_beak_berry")
			elif item.has_method("consume"):
				item.call("consume")
			elif item is Node:
				item.queue_free()
			defuse(item)
			return


func _is_interact_pressed(event: InputEvent) -> bool:
	if event.is_action_pressed(&"interact"):
		return true
	return false

func _find_player_defuse_item(player: Node) -> Node:
	if "held_berry" in player and player.held_berry is Node and is_instance_valid(player.held_berry):
		if can_defuse_with(player.held_berry):
			return player.held_berry

	var hold_point := player.get_node_or_null("%HoldPoint")
	if hold_point == null:
		hold_point = player.find_child("HoldPoint", true, false)
	if hold_point != null:
		for child in hold_point.get_children():
			if child is Node and can_defuse_with(child):
				return child

	return null


func trigger(victim: Node) -> void:
	if not _can_trigger(victim):
		return

	_triggered = true
	is_revealed = true
	GameManager.mark_trap_revealed(trap_id)
	_refresh_visual()
	_refresh_areas()

	trap_triggered.emit(self, victim)
	_on_triggered(victim)


## Hook for trap-specific kill behavior. Default: kill immediately via GameManager.
func _on_triggered(victim: Node) -> void:
	GameManager.kill_player(death_message, death_type, victim)


func defuse(by: Node = null) -> void:
	if is_defused:
		return
	is_defused = true
	_players_in_defuse_zone.clear()
	_refresh_visual()
	_refresh_areas()
	trap_defused.emit(self, by)


func can_defuse_with(node: Node) -> bool:
	if node == null:
		return false
	if defuse_item_group != &"" and node.is_in_group(defuse_item_group):
		return true
	if accept_defuse_method and node.has_method("is_trap_defuse_item"):
		return bool(node.call("is_trap_defuse_item"))
	return false


func _is_always_revealed() -> bool:
	return trap_id == &"hint"


func _can_trigger(node: Node) -> bool:
	if is_defused or not armed:
		return false
	if one_shot and _triggered:
		return false
	return _is_player(node)


func _is_player(node: Node) -> bool:
	return node != null and node.is_in_group("player")


func _connect_areas() -> void:
	if kill_area and not kill_area.body_entered.is_connected(_on_kill_area_body_entered):
		kill_area.body_entered.connect(_on_kill_area_body_entered)
	if defuse_area:
		if not defuse_area.body_entered.is_connected(_on_defuse_area_body_entered):
			defuse_area.body_entered.connect(_on_defuse_area_body_entered)
		if not defuse_area.body_exited.is_connected(_on_defuse_area_body_exited):
			defuse_area.body_exited.connect(_on_defuse_area_body_exited)
		if not defuse_area.area_entered.is_connected(_on_defuse_area_area_entered):
			defuse_area.area_entered.connect(_on_defuse_area_area_entered)


func _on_kill_area_body_entered(body: Node3D) -> void:
	trigger(body)


func _on_defuse_area_body_entered(body: Node3D) -> void:
	_set_player_in_defuse_zone(body, true)
	_update_warning_for_body(body, true)


func _on_defuse_area_body_exited(body: Node3D) -> void:
	_set_player_in_defuse_zone(body, false)
	_update_warning_for_body(body, false)


func _on_defuse_area_area_entered(area: Area3D) -> void:
	_try_defuse(area)


func _set_player_in_defuse_zone(body: Node, entered: bool) -> void:
	if body == null or not body.is_in_group("player"):
		return
	var id := body.get_instance_id()
	if entered:
		_players_in_defuse_zone[id] = body
	else:
		_players_in_defuse_zone.erase(id)


func _try_defuse(node: Node) -> void:
	if is_defused:
		return
	if can_defuse_with(node):
		defuse(node)


func _update_warning_for_body(body: Node, entered: bool) -> void:
	if body == null or not body.is_in_group("player"):
		return
	var id := body.get_instance_id()
	if entered:
		_warning_bodies[id] = body
	else:
		_warning_bodies.erase(id)
	_refresh_player_warning(body)


func _refresh_player_warning(player: Node) -> void:
	if player == null or not player.has_method("set_trap_warning_source"):
		return
	var should_warn := not is_defused and (is_revealed or _is_always_revealed()) and _warning_bodies.has(player.get_instance_id())
	player.call("set_trap_warning_source", self, should_warn)


func _clear_warning_sources() -> void:
	for id in _warning_bodies.keys():
		var body: Object = _warning_bodies[id]
		if body is Node and is_instance_valid(body) and body.has_method("set_trap_warning_source"):
			body.call("set_trap_warning_source", self, false)
	_warning_bodies.clear()


func _sync_warning_overlaps() -> void:
	if defuse_area == null or is_defused:
		return
	for body in defuse_area.get_overlapping_bodies():
		_set_player_in_defuse_zone(body, true)
		_update_warning_for_body(body, true)


func _refresh_visual() -> void:
	if sprite == null:
		return

	var show_revealed := is_revealed or _is_always_revealed()
	var texture := hidden_texture
	if is_defused and defused_texture != null:
		texture = defused_texture
	elif show_revealed and revealed_texture != null:
		texture = revealed_texture
	sprite.texture = texture


func _refresh_areas() -> void:
	if kill_area:
		kill_area.set_deferred("monitoring", armed and not is_defused and not (one_shot and _triggered))
		kill_area.set_deferred("monitorable", false)
	if defuse_area:
		defuse_area.set_deferred("monitoring", not is_defused)
		defuse_area.set_deferred("monitorable", false)
	if is_defused:
		_clear_warning_sources()


func _resolve_trap_id() -> StringName:
	if trap_id != &"":
		return trap_id

	var scene_path := ""
	if owner and not owner.scene_file_path.is_empty():
		scene_path = owner.scene_file_path
	elif not scene_file_path.is_empty():
		scene_path = scene_file_path
	return StringName(scene_path + "::" + String(get_path()))


func _warn_if_missing() -> void:
	if trap_id == &"":
		push_warning("Trap %s could not resolve a trap_id; revelation persistence may not work as intended." % name)
	if sprite == null:
		push_warning("Trap %s has no sprite assigned." % name)
	if kill_area == null:
		push_warning("Trap %s has no kill_area assigned." % name)
	if defuse_area == null:
		push_warning("Trap %s has no defuse_area assigned." % name)
