extends Control

class_name InGameUI

@export var max_poops_label : Label
@export var current_poops_label : RichTextLabel

# Called when the node enters the scene tree for the first time.
func _init() -> void:
	EventBus.poop_changed.connect(update_poop_count)
	EventBus.max_poops_changed.connect(update_max_poops)
	
	
func update_poop_count(new_poop_count : int) -> void:
	current_poops_label.text = str(new_poop_count)

func update_max_poops(new_max_poops : int) -> void:
	max_poops_label.text = str(new_max_poops)