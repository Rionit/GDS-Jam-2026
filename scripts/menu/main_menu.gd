extends Control

@onready var settings_panel: Control = $SettingsPanel
@onready var help_panel: Control = $HelpPanel

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	AudioManager.play_bgm("menu")
	settings_panel.hide()
	
func _on_play_pressed() -> void:
	AudioManager.stop_bgm()
	GameManager.start_game()

func _on_settings_pressed() -> void:
	settings_panel.show()

func _on_controls_pressed() -> void:
	help_panel.show()

func _on_quit_pressed() -> void:
	GameManager.quit_game()
