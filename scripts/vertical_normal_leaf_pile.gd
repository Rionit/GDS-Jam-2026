@tool
extends Node3D

enum LeafPileSize {
	BIG,
	SMOL,
}

@export var leaf_pile_size: LeafPileSize = LeafPileSize.SMOL:
	set(value):
		leaf_pile_size = value
		_change_sprite()

@onready var big: Sprite3D = $Rotator/Big
@onready var smol: Sprite3D = $Rotator/Smol

func _ready() -> void:
	_change_sprite()


func _change_sprite() -> void:
	if not is_node_ready():
		return
	if not big or not smol:
		return

	match leaf_pile_size:
		LeafPileSize.BIG:
			big.visible = true
			smol.visible = false
		LeafPileSize.SMOL:
			big.visible = false
			smol.visible = true
