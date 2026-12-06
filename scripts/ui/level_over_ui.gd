extends Control

class_name LevelOverUI

const REVEAL_DURATION: float = 0.6
const REVEAL_STAGGER: float = 0.03

@export var times_died_label : RichTextLabel
@export var times_died_header : Label

@export var has_next_level : bool = true

@export var next_level_button : Button
@export var main_menu_button : Button
@export var exit_game_button : Button

var _next_level_scene_path: String = ""
var _show_tween: Tween
var _has_assigned_focus: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func show_level_complete(next_scene_path: String) -> void:
	_next_level_scene_path = next_scene_path
	times_died_header.text = "Times extinct:"
	times_died_label.text = str(GameManager.deaths_this_run)
	next_level_button.visible = has_next_level

	var next_scene_is_valid := not _next_level_scene_path.is_empty() \
		and ResourceLoader.exists(_next_level_scene_path)
	next_level_button.disabled = not next_scene_is_valid
	main_menu_button.disabled = false
	exit_game_button.disabled = false
	if has_next_level and not next_scene_is_valid:
		push_warning("LevelOverUI: Next level is enabled but no valid next scene is configured on the FinishLine.")

	show()
	_play_intro_tween()

func _play_intro_tween() -> void:
	if _show_tween and _show_tween.is_valid():
		_show_tween.kill()

	times_died_header.modulate.a = 0.0
	times_died_label.modulate.a = 0.0

	var buttons: Array[Button] = []
	if has_next_level:
		buttons.append(next_level_button)
	buttons.append(main_menu_button)
	buttons.append(exit_game_button)

	var disabled_after_reveal: Array[bool] = []
	for button in buttons:
		disabled_after_reveal.append(button.disabled)
		button.disabled = true
		button.modulate.a = 0.0

	_has_assigned_focus = false
	_show_tween = create_tween()
	_show_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_show_tween.tween_property(times_died_header, "modulate:a", 1.0, REVEAL_DURATION)
	_show_tween.parallel().tween_property(times_died_label, "modulate:a", 1.0, REVEAL_DURATION)

	for index in range(buttons.size()):
		_show_tween.tween_interval(REVEAL_STAGGER)
		_show_tween.tween_property(buttons[index], "modulate:a", 1.0, REVEAL_DURATION)
		_show_tween.tween_callback(
			_restore_button.bind(buttons[index], disabled_after_reveal[index])
		)

func _restore_button(button: Button, remain_disabled: bool) -> void:
	button.disabled = remain_disabled
	if not remain_disabled and not _has_assigned_focus:
		button.grab_focus()
		_has_assigned_focus = true

func _on_next_level_pressed() -> void:
	if not has_next_level:
		return
	if _next_level_scene_path.is_empty() or not ResourceLoader.exists(_next_level_scene_path):
		push_error("LevelOverUI: Cannot load the next level because its scene path is invalid.")
		return
	GameManager.start_game(_next_level_scene_path)

func _on_main_menu_pressed() -> void:
	GameManager.back_to_menu()

func _on_exit_game_pressed() -> void:
	GameManager.quit_game()