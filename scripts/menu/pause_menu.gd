extends CanvasLayer

@onready var settings_panel: Control = $SettingsPanel
@onready var help_panel: Control = $HelpPanel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings_panel.hide()
	help_panel.hide()

func _on_resume_pressed() -> void:
	GameManager.resume_game()

func _on_settings_pressed() -> void:
	settings_panel.show()

func _on_controls_pressed() -> void:
	help_panel.show()

func _on_main_menu_pressed() -> void:
	GameManager.back_to_menu()

func _on_quit_pressed() -> void:
	GameManager.quit_game()
