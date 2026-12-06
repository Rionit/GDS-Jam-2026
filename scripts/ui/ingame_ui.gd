extends Control

class_name InGameUI

@export var poop_parent : Control
@export var max_poops_label : Label
@export var current_poops_label : RichTextLabel

@export var times_died_label : RichTextLabel

# Called when the node enters the scene tree for the first time.
func _init() -> void:
	EventBus.poop_changed.connect(update_poop_count)
	EventBus.max_poops_changed.connect(update_max_poops)

func _ready() -> void:
	GameManager.death_count_changed.connect(update_death_count)
	update_death_count(GameManager.deaths_this_run)

func update_poop_count(new_poop_count : int) -> void:
	current_poops_label.text = str(new_poop_count)

func update_max_poops(new_max_poops : int) -> void:
	max_poops_label.text = str(new_max_poops)
	if new_max_poops == 0:
		poop_parent.visible = false
	else:
		poop_parent.visible = true

func update_death_count(death_count: int) -> void:
	times_died_label.text = "Times extinct: %d" % death_count
