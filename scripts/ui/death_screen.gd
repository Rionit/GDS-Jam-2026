extends CanvasLayer

## Reusable game-over/death screen. Instanced by [code]GameManager[/code].
##
## Any lethal system can trigger it through [code]GameManager.kill_player()[/code]
## by passing a death-type message fragment.

const DEFAULT_DEATH_TYPE: String = "you are more careful next time..."

@onready var _message_label: RichTextLabel = %MessageLabel
@onready var _retry_button: Button = %RetryButton
@onready var _dim: ColorRect = $Dim
@onready var _panel: PanelContainer = $Panel

var _show_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()


## Shows the death screen with a composed message.
## [param death_type] is the fragment after "Everything will be OK... If you ".
func show_death(death_type: String) -> void:
	var fragment := death_type.strip_edges()
	if fragment.is_empty():
		fragment = DEFAULT_DEATH_TYPE
	print("fragment: ", fragment)
	_message_label.text = "Everything will be OK... If you %s" % fragment
	print("Death screen: ", _message_label.text)
	_prepare_show_visuals()
	show()
	_play_show_tween()
	_retry_button.grab_focus()


func _prepare_show_visuals() -> void:
	if _dim:
		var dim_color := _dim.color
		dim_color.a = 0.0
		_dim.color = dim_color
	if _panel:
		_panel.modulate.a = 0.0
		_panel.scale = Vector2(0.96, 0.96)
		_panel.pivot_offset = _panel.size * 0.5


func _play_show_tween() -> void:
	if _show_tween and _show_tween.is_valid():
		_show_tween.kill()

	_show_tween = create_tween()
	_show_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if _dim:
		_show_tween.tween_property(_dim, "color:a", 0.72, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _panel:
		_show_tween.parallel().tween_property(_panel, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_show_tween.parallel().tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_retry_pressed() -> void:
	GameManager.restart_game()


func _on_main_menu_pressed() -> void:
	GameManager.back_to_menu()
