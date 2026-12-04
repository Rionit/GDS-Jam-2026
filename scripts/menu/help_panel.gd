extends Control

## Simple overlay for a game's controls list. Edit the labels in help_panel.tscn.

signal back_pressed

func _ready() -> void:
	add_to_group(Constants.OVERLAY_PANEL_GROUP)
	hide()

func _on_back_pressed() -> void:
	hide()
	back_pressed.emit()
