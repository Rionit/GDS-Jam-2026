extends CanvasLayer

@onready var settings_panel: Control = $SettingsPanel
@onready var help_panel: Control = $HelpPanel
@onready var _dim: ColorRect = $Dim
@onready var _panel: PanelContainer = $Panel

var _show_tween: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings_panel.hide()
	help_panel.hide()
	visibility_changed.connect(_on_visibility_changed)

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


func _on_visibility_changed() -> void:
	if visible:
		_play_show_tween()
	elif _show_tween and _show_tween.is_valid():
		_show_tween.kill()


func _play_show_tween() -> void:
	if _show_tween and _show_tween.is_valid():
		_show_tween.kill()

	if _dim:
		var dim_color := _dim.color
		dim_color.a = 0.0
		_dim.color = dim_color
	if _panel:
		_panel.modulate.a = 0.0
		_panel.scale = Vector2(0.96, 0.96)
		_panel.pivot_offset = _panel.size * 0.5

	_show_tween = create_tween()
	_show_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if _dim:
		_show_tween.tween_property(_dim, "color:a", 0.6, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _panel:
		_show_tween.parallel().tween_property(_panel, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_show_tween.parallel().tween_property(_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
