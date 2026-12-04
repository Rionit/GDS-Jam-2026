extends CanvasLayer

## Debug-build-only overlay. Toggle it with the `debug_toggle` input action [F3].

var _providers: Dictionary = {}
var _custom_stats: Dictionary = {}
var _elapsed: float = 0.0

@onready var stats_label: Label = %STATS

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false

	_add_default_providers()
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if not InputMap.has_action("debug_toggle"):
		return
	if event.is_action_pressed("debug_toggle"):
		visible = not visible
		if visible:
			_elapsed = 0.0
			_refresh()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	if _elapsed >= Constants.REFRESH_INTERVAL:
		_elapsed = 0.0
		_refresh()

# --- Public API ---

## Adds or replaces a custom line. Passing the same key to add_provider() replaces it.
func set_stat(key: String, value: Variant) -> void:
	_providers.erase(key)
	_custom_stats[key] = value
	if visible:
		_refresh()

## Removes a custom line.
func clear_stat(key: String) -> void:
	_custom_stats.erase(key)
	if visible:
		_refresh()

## Removes all custom lines. Built-in providers are left intact.
func clear_custom_stats() -> void:
	_custom_stats.clear()
	if visible:
		_refresh()

## Adds a line whose value is recalculated on every refresh.
##
## Example:
## [code]Debug.add_provider("Enemies", func(): return enemies.size())[/code]
func add_provider(key: String, provider: Callable) -> void:
	_custom_stats.erase(key)
	_providers[key] = provider
	if visible:
		_refresh()

## Removes a provider line.
func remove_provider(key: String) -> void:
	_providers.erase(key)
	if visible:
		_refresh()

# --- Built-ins ---

func _add_default_providers() -> void:
	add_provider("FPS", func(): return str(Engine.get_frames_per_second()))
	add_provider("State", _get_state_text)
	add_provider("Scene", _get_scene_text)
	add_provider("BGM", _get_bgm_text)
	add_provider("RoomTone", _get_room_tone_text)
	add_provider("SFX", func(): return str(AudioManager.active_sfx_players.size()))

func _get_state_text() -> String:
	var value := GameManager.get_state()
	var names := GameManager.State.keys()
	return str(names[value]) if value >= 0 and value < names.size() else str(value)

func _get_scene_text() -> String:
	var scene := get_tree().current_scene
	if not scene or scene.scene_file_path.is_empty():
		return "N/A"
	return scene.scene_file_path.get_file()

func _get_bgm_text() -> String:
	var tag := AudioManager.get_current_bgm_tag()
	if tag.is_empty():
		return "None"
	var phase := AudioManager.get_bgm_phase()
	var names := AudioManager.BgmPhase.keys()
	return "%s (%s)" % [tag, str(names[phase]) if phase >= 0 and phase < names.size() else str(phase)]

func _get_room_tone_text() -> String:
	var tag := AudioManager.get_current_room_tone_tag()
	if tag.is_empty():
		return "None"
	return "%s (depth %d)" % [tag, AudioManager.get_room_tone_stack_size()]

func _refresh() -> void:
	var lines := PackedStringArray()
	for key in _providers:
		var provider: Callable = _providers[key]
		if provider.is_valid():
			lines.append("%s: %s" % [key, str(provider.call())])
	for key in _custom_stats:
		lines.append("%s: %s" % [key, str(_custom_stats[key])])
	stats_label.text = "\n".join(lines)
