@tool
extends Node3D

@export var log: Sprite3D:
	set(value):
		log = value
		_sync_visibility()

@export var branches: Sprite3D:
	set(value):
		branches = value
		_sync_visibility()

@export var roots: Sprite3D:
	set(value):
		roots = value
		_sync_visibility()

@export_category("Sprite Visibility")
@export var show_log: bool = true:
	set(value):
		show_log = value
		if log:
			log.visible = show_log

@export var show_branches: bool = true:
	set(value):
		show_branches = value
		if branches:
			branches.visible = show_branches

@export var show_roots: bool = true:
	set(value):
		show_roots = value
		if roots:
			roots.visible = show_roots


func _ready() -> void:
	_sync_visibility()


func _sync_visibility() -> void:
	if not is_node_ready():
		return
	if log:
		log.visible = show_log
	if branches:
		branches.visible = show_branches
	if roots:
		roots.visible = show_roots
