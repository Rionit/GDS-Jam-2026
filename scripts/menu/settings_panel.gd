extends Control

## Paths and defaults live in [code]Constants[/code]; audio settings stay in AudioManager's config.

signal back_pressed

const VIDEO_SECTION := "video"
const PLAYER_SECTION := "player"
const KEY_FULLSCREEN := "fullscreen"
const KEY_VSYNC := "vsync"
const KEY_MAX_FPS := "max_fps"
const KEY_HEADBOB := "headbob"

@onready var _audio_sliders: Dictionary[StringName, HSlider] = {
	AudioManager.master_bus: %VOLUME,
	AudioManager.sfx_bus: %SFX,
	AudioManager.bgm_bus: %MUSIC,
	AudioManager.room_tone_bus: %ROOM_TONE,
}
@onready var _fullscreen_check: CheckButton = %FULLSCREEN
@onready var _vsync_check: CheckButton = %VSYNC
@onready var _fps_option: OptionButton = %FPS_CAP
@onready var _headbob_check: CheckButton = %HEADBOB
@onready var _reset_button: Button = %RESET

var _syncing_ui := false

func _ready() -> void:
	add_to_group(Constants.OVERLAY_PANEL_GROUP)
	_populate_fps_options()
	_connect_signals()
	_refresh_settings()
	hide()

func _connect_signals() -> void:
	for bus: StringName in _audio_sliders:
		var slider := _audio_sliders[bus]
		slider.value_changed.connect(_on_audio_slider_changed.bind(bus))

	_fullscreen_check.toggled.connect(_on_video_setting_changed)
	_vsync_check.toggled.connect(_on_video_setting_changed)
	_fps_option.item_selected.connect(_on_video_setting_changed)
	_headbob_check.toggled.connect(_on_headbob_changed)
	_reset_button.pressed.connect(_on_reset_pressed)
	visibility_changed.connect(_on_visibility_changed)

func _refresh_settings() -> void:
	_syncing_ui = true
	_load_audio_values()
	_load_video_settings()
	_load_player_settings()
	_syncing_ui = false
	_apply_video_settings()

# --- Audio ---

func _load_audio_values() -> void:
	for bus: StringName in _audio_sliders:
		_audio_sliders[bus].value = AudioManager.get_bus_volume_linear(bus)

func _on_audio_slider_changed(value: float, bus: StringName) -> void:
	if _syncing_ui:
		return
	AudioManager.set_bus_volume_linear(bus, value)
	AudioManager.save_audio_settings()

# --- Video ---

func _populate_fps_options() -> void:
	_fps_option.clear()
	for fps: int in Constants.FPS_OPTIONS:
		_fps_option.add_item("Uncapped" if fps == 0 else "%d FPS" % fps)

func _load_video_settings() -> void:
	var config := ConfigFile.new()
	if config.load(Constants.VIDEO_SETTINGS_PATH) != OK:
		_set_video_controls(
			Constants.DEFAULT_FULLSCREEN,
			Constants.DEFAULT_VSYNC,
			Constants.DEFAULT_MAX_FPS
		)
		return

	_set_video_controls(
		bool(config.get_value(VIDEO_SECTION, KEY_FULLSCREEN, Constants.DEFAULT_FULLSCREEN)),
		bool(config.get_value(VIDEO_SECTION, KEY_VSYNC, Constants.DEFAULT_VSYNC)),
		int(config.get_value(VIDEO_SECTION, KEY_MAX_FPS, Constants.DEFAULT_MAX_FPS))
	)

func _save_video_settings() -> void:
	var config := ConfigFile.new()
	config.set_value(VIDEO_SECTION, KEY_FULLSCREEN, _fullscreen_check.button_pressed)
	config.set_value(VIDEO_SECTION, KEY_VSYNC, _vsync_check.button_pressed)
	config.set_value(VIDEO_SECTION, KEY_MAX_FPS, _selected_fps())
	config.save(Constants.VIDEO_SETTINGS_PATH)

func _apply_video_settings() -> void:
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if _fullscreen_check.button_pressed else DisplayServer.WINDOW_MODE_WINDOWED
	)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if _vsync_check.button_pressed else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = _selected_fps()

func _set_video_controls(fullscreen: bool, vsync: bool, max_fps: int) -> void:
	_fullscreen_check.button_pressed = fullscreen
	_vsync_check.button_pressed = vsync
	var index := Constants.FPS_OPTIONS.find(max_fps)
	_fps_option.select(maxi(index, 0))

func _selected_fps() -> int:
	return Constants.FPS_OPTIONS[clampi(_fps_option.selected, 0, Constants.FPS_OPTIONS.size() - 1)]

func _on_video_setting_changed(_value: Variant) -> void:
	if _syncing_ui:
		return
	_apply_video_settings()
	_save_video_settings()

# --- Player ---

func _load_player_settings() -> void:
	var config := ConfigFile.new()
	var enabled := Constants.DEFAULT_HEADBOB
	if config.load(Constants.PLAYER_SETTINGS_PATH) == OK:
		enabled = bool(config.get_value(PLAYER_SECTION, KEY_HEADBOB, Constants.DEFAULT_HEADBOB))
	_headbob_check.button_pressed = enabled


func _save_player_settings() -> void:
	var config := ConfigFile.new()
	config.set_value(PLAYER_SECTION, KEY_HEADBOB, _headbob_check.button_pressed)
	config.save(Constants.PLAYER_SETTINGS_PATH)


func _on_headbob_changed(_enabled: bool) -> void:
	if _syncing_ui:
		return
	_save_player_settings()
	EventBus.headbob_setting_changed.emit(_headbob_check.button_pressed)

# --- Reset / close ---

func _on_visibility_changed() -> void:
	if visible:
		_refresh_settings()

func _on_reset_pressed() -> void:
	_syncing_ui = true
	for bus: StringName in _audio_sliders:
		_audio_sliders[bus].value = Constants.DEFAULT_VOLUME
	_set_video_controls(
		Constants.DEFAULT_FULLSCREEN,
		Constants.DEFAULT_VSYNC,
		Constants.DEFAULT_MAX_FPS
	)
	_headbob_check.button_pressed = Constants.DEFAULT_HEADBOB
	_syncing_ui = false

	_apply_video_settings()
	AudioManager.save_audio_settings()
	_save_video_settings()
	_save_player_settings()
	EventBus.headbob_setting_changed.emit(Constants.DEFAULT_HEADBOB)

func _on_back_pressed() -> void:
	hide()
	back_pressed.emit()
