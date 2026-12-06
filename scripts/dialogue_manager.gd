extends CanvasLayer

signal monologue_finished
signal dialogue_finished(dialogue_id: StringName)
signal _advance_requested

@export var line_delay: float = 1.5
@export var char_delay: float = 0.03
@export var comma_pause: float = 0.18
@export var period_pause: float = 0.35
@export var skip_action: StringName = &"jump"
@export var input_cooldown: float = 0.15
@export var show_duration: float = 0.22
@export var hide_duration: float = 0.18

@onready var label: RichTextLabel = %DialogueLable
@onready var background_box: TextureRect = %BackgroundBox
@onready var speaker: TextureRect = %Speaker

var played_dialogues: Dictionary = {}

var _queue: Array[DialogueData] = []
var _current_dialogue: DialogueData = null
var _is_playing: bool = false
var _is_processing_queue: bool = false
var _is_paused_by_menu: bool = false
var _paused_tree: bool = false
var _play_token: int = 0
var _waiting_for_input: bool = false
var _skip_typewriter: bool = false
var _input_lockout_until: float = 0.0
var _ui_tween: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_set_layer_alpha(0.0)
	hide()
	if label:
		label.text = ""
	_reset_visuals_to_hidden()
	_connect_game_events()

func _process(_delta: float) -> void:
	if not _is_playing:
		return
	var should_pause := _is_menu_pausing()
	if should_pause and not _is_paused_by_menu:
		_set_dialogue_paused(true)
	elif not should_pause and _is_paused_by_menu:
		_set_dialogue_paused(false)

func _unhandled_input(event: InputEvent) -> void:
	if not _is_playing or _is_paused_by_menu:
		return
	if Time.get_ticks_msec() / 1000.0 < _input_lockout_until:
		return
	if (event.is_action_pressed(skip_action) or event.is_action_pressed("left_click")) and (_paused_tree or get_tree().paused):
		get_viewport().set_input_as_handled()
		if _waiting_for_input:
			_waiting_for_input = false
			_advance_requested.emit()
		else:
			_skip_typewriter = true

func add_dialogue_to_queue(dialogue: DialogueData) -> void:
	if dialogue == null:
		return
	if dialogue.play_once and has_played_dialogue(dialogue.dialogue_id):
		return
	_queue.append(dialogue)
	if not _is_processing_queue:
		_process_queue()

func clear_queue() -> void:
	_queue.clear()

func has_played_dialogue(dialogue_id: StringName) -> bool:
	if dialogue_id == &"":
		return false
	return bool(played_dialogues.get(dialogue_id, false))

func mark_dialogue_played(dialogue_id: StringName, played: bool = true) -> void:
	if dialogue_id == &"":
		return
	played_dialogues[dialogue_id] = played

func _process_queue() -> void:
	_is_processing_queue = true
	while not _queue.is_empty():
		var next_dialogue: DialogueData = _queue.pop_front()
		if next_dialogue == null:
			continue
		if next_dialogue.play_once and has_played_dialogue(next_dialogue.dialogue_id):
			continue
		_current_dialogue = next_dialogue
		await play_monologue(
			next_dialogue.lines,
			next_dialogue.freeze_game,
			next_dialogue.delay_override,
			next_dialogue.dialogue_id
		)
		_current_dialogue = null
	_is_processing_queue = false

func play_monologue(
	lines: Array[MonologueLine],
	freeze_game: bool = false,
	delay_override: float = -1.0,
	dialogue_id: StringName = &""
) -> void:
	_play_token += 1
	var token := _play_token

	_cleanup_freeze()
	_is_paused_by_menu = false
	_waiting_for_input = false
	_skip_typewriter = false

	if lines.is_empty():
		await _finish_monologue(token, false, dialogue_id, true)
		return

	_is_playing = true
	await _tween_show(token)
	if token != _play_token:
		return

	if freeze_game:
		var gm := get_node_or_null("/root/GameManager")
		if gm and gm.has_method("set_dialogue_pause"):
			gm.set_dialogue_pause(true)
			_paused_tree = true
		elif not get_tree().paused:
			get_tree().paused = true
			_paused_tree = true

	var wait_time := delay_override if delay_override >= 0.0 else line_delay

	for line in lines:
		if token != _play_token:
			return
		if line == null:
			continue

		_skip_typewriter = false
		_input_lockout_until = (Time.get_ticks_msec() / 1000.0) + input_cooldown

		if label:
			label.text = line.text
			label.visible_characters = 0

			if char_delay > 0.0:
				var plain_text := label.get_parsed_text()
				var total_chars := label.get_total_character_count()
				var sfx_step := 0
				while label.visible_characters < total_chars:
					if token != _play_token:
						return
					if _is_paused_by_menu:
						await get_tree().process_frame
						continue
					if _skip_typewriter:
						label.visible_characters = total_chars
						break
					var idx := label.visible_characters
					var ch := plain_text[idx] if idx < plain_text.length() else ""
					label.visible_characters += 1
					if not ch.is_empty() and _is_audible_char(ch):
						if sfx_step % 2 == 0:
							AudioManager.play_sfx("tsk")
						sfx_step += 1
					var wait := _get_char_wait(ch)
					if wait > 0.0:
						await _wait_unpaused(wait, token)
						if token != _play_token:
							return
			else:
				label.visible_characters = -1

		if token != _play_token:
			return

		if freeze_game:
			_waiting_for_input = true
			_input_lockout_until = (Time.get_ticks_msec() / 1000.0) + input_cooldown
			while _waiting_for_input and token == _play_token:
				await _advance_requested
			if token != _play_token:
				return
		elif wait_time > 0.0:
			await _wait_unpaused(wait_time, token)
			if token != _play_token:
				return

	await _finish_monologue(token, false, dialogue_id, true)

func stop_dialogue(clear_queued: bool = false) -> void:
	if clear_queued:
		clear_queue()
	stop_monologue(false, clear_queued)

func stop_monologue(immediate: bool = false, clear_queued: bool = false) -> void:
	if clear_queued:
		clear_queue()
	_current_dialogue = null
	_play_token += 1
	_finish_monologue(_play_token, immediate, &"", false)

func is_playing() -> bool:
	return _is_playing

func _connect_game_events() -> void:
	if Engine.has_singleton("GameManager") or has_node("/root/GameManager"):
		var gm := get_node_or_null("/root/GameManager")
		if gm:
			if gm.has_signal("state_changed") and not gm.state_changed.is_connected(_on_game_state_changed):
				gm.state_changed.connect(_on_game_state_changed)
			if gm.has_signal("level_completed") and not gm.level_completed.is_connected(_on_level_completed):
				gm.level_completed.connect(_on_level_completed)
			_on_game_state_changed(gm.get("state"))

	if Engine.has_singleton("EventBus") or has_node("/root/EventBus"):
		var eb := get_node_or_null("/root/EventBus")
		if eb:
			if eb.has_signal("player_died") and not eb.player_died.is_connected(_on_player_death):
				eb.player_died.connect(_on_player_death.unbind(1))
			if eb.has_signal("player_killed") and not eb.player_killed.is_connected(_on_player_death):
				eb.player_killed.connect(_on_player_death.unbind(2))
			if eb.has_signal("level_completed") and not eb.level_completed.is_connected(_on_level_completed):
				eb.level_completed.connect(_on_level_completed)

func _on_game_state_changed(new_state: Variant) -> void:
	var gm := get_node_or_null("/root/GameManager")
	if gm and "State" in gm:
		if new_state == gm.State.GAME_OVER or ("LEVEL_COMPLETE" in gm.State and new_state == gm.State.LEVEL_COMPLETE):
			stop_monologue(true, true)
			return
	_refresh_pause_state()

func _on_player_death() -> void:
	stop_monologue(true, true)

func _on_level_completed(_level) -> void:
	stop_monologue(true, true)

func _is_menu_pausing() -> bool:
	var gm := get_node_or_null("/root/GameManager")
	if gm:
		if "pause_menu" in gm and gm.pause_menu is CanvasItem and gm.pause_menu.visible:
			return true
		if "State" in gm and "state" in gm and gm.state == gm.State.PAUSED:
			return true
	return false

func _refresh_pause_state() -> void:
	if not _is_playing:
		_is_paused_by_menu = false
		return
	var should_pause := _is_menu_pausing()
	if should_pause != _is_paused_by_menu:
		_set_dialogue_paused(should_pause)

func _set_dialogue_paused(paused: bool) -> void:
	_is_paused_by_menu = paused
	if _ui_tween and _ui_tween.is_valid():
		_ui_tween.set_speed_scale(0.0 if paused else 1.0)
	if not paused:
		_input_lockout_until = (Time.get_ticks_msec() / 1000.0) + input_cooldown

func _wait_unpaused(duration: float, token: int) -> void:
	var remaining := duration
	while remaining > 0.0:
		if token != _play_token:
			return
		var delta := get_process_delta_time()
		await get_tree().process_frame
		if not _is_paused_by_menu:
			remaining -= delta

func _tween_show(token: int) -> void:
	_kill_ui_tween()
	show()
	_set_layer_alpha(0.0)
	_reset_visuals_to_hidden()

	if show_duration <= 0.0:
		_set_layer_alpha(1.0)
		_set_visuals_to_shown()
		return

	_ui_tween = create_tween()
	_ui_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_ui_tween.set_parallel(true)

	var alpha_target := _get_alpha_target()
	if alpha_target != null:
		_ui_tween.tween_property(alpha_target, "modulate:a", 1.0, show_duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	if background_box:
		_ui_tween.tween_property(background_box, "scale:x", 1.0, show_duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if speaker:
		_ui_tween.tween_property(speaker, "scale", Vector2.ONE, show_duration) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if _is_paused_by_menu:
		_ui_tween.set_speed_scale(0.0)

	await _ui_tween.finished
	if token != _play_token:
		return

func _finish_monologue(
	token: int,
	immediate: bool = false,
	dialogue_id: StringName = &"",
	completed_naturally: bool = false
) -> void:
	if token != _play_token:
		return
	_is_playing = false
	_is_paused_by_menu = false
	_waiting_for_input = false
	_skip_typewriter = false
	_cleanup_freeze()

	_kill_ui_tween()
	if not immediate and visible and hide_duration > 0.0:
		_ui_tween = create_tween()
		_ui_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_ui_tween.set_parallel(true)

		var alpha_target := _get_alpha_target()
		if alpha_target != null:
			_ui_tween.tween_property(alpha_target, "modulate:a", 0.0, hide_duration) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

		if background_box:
			_ui_tween.tween_property(background_box, "scale:x", 0.0, hide_duration) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

		if speaker:
			_ui_tween.tween_property(speaker, "scale", Vector2.ZERO, hide_duration) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)

		await _ui_tween.finished
		if token != _play_token:
			return

	if label:
		label.text = ""
		label.visible_characters = -1
	_set_layer_alpha(0.0)
	_reset_visuals_to_hidden()
	hide()

	if completed_naturally and dialogue_id != &"":
		mark_dialogue_played(dialogue_id, true)
		dialogue_finished.emit(dialogue_id)

	monologue_finished.emit()

func _reset_visuals_to_hidden() -> void:
	if background_box:
		background_box.scale = Vector2(0.0, 1.0)
	if speaker:
		speaker.scale = Vector2.ZERO

func _set_visuals_to_shown() -> void:
	if background_box:
		background_box.scale = Vector2.ONE
	if speaker:
		speaker.scale = Vector2.ONE

func _get_alpha_target() -> CanvasItem:
	for child in get_children():
		if child is CanvasItem:
			return child
	return null

func _set_layer_alpha(alpha: float) -> void:
	var target := _get_alpha_target()
	if target != null:
		target.modulate.a = alpha

func _kill_ui_tween() -> void:
	if _ui_tween and _ui_tween.is_valid():
		_ui_tween.kill()
	_ui_tween = null

func _get_char_wait(ch: String) -> float:
	match ch:
		".", "!", "?":
			return char_delay + period_pause
		",", ";", ":":
			return char_delay + comma_pause
		_:
			return char_delay

func _is_audible_char(ch: String) -> bool:
	if ch.strip_edges().is_empty():
		return false
	var code := ch.unicode_at(0)
	var is_ascii_letter := (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
	var is_ascii_digit := code >= 48 and code <= 57
	return is_ascii_letter or is_ascii_digit or code > 127

func _cleanup_freeze() -> void:
	if _paused_tree:
		_paused_tree = false
		var gm := get_node_or_null("/root/GameManager")
		if gm and gm.has_method("set_dialogue_pause"):
			gm.set_dialogue_pause(false)
		elif get_tree().paused:
			get_tree().paused = false
