@tool
extends Control
class_name AudioLevelMeter

const MIN_DB: float = -60.0
const DB_RANGE: float = 60.0

@export var bus_name: StringName = &"Master"
@export var hold_seconds: float = 0.5
@export var fall_speed: float = 1.25

var _left_level: float = 0.0
var _right_level: float = 0.0
var _left_rms: float = 0.0
var _right_rms: float = 0.0
var _left_peak: float = 0.0
var _right_peak: float = 0.0
var _left_hold_left: float = 0.0
var _right_hold_left: float = 0.0
var _clipping: bool = false

func _ready() -> void:
	custom_minimum_size = Vector2(96, 240)

func _process(delta: float) -> void:
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx == -1:
		reset()
		return

	var channels := AudioServer.get_bus_channels(bus_idx)
	var db_left := AudioServer.get_bus_peak_volume_left_db(bus_idx, 0)
	var db_right := db_left if channels <= 1 else AudioServer.get_bus_peak_volume_right_db(bus_idx, 1)

	_left_level = _db_to_level(db_left)
	_right_level = _db_to_level(db_right)
	_clipping = db_left >= 0.0 or db_right >= 0.0

	var left_peak_state := _advance_peak(_left_level, _left_peak, _left_hold_left, delta)
	_left_peak = left_peak_state.x
	_left_hold_left = left_peak_state.y
	var right_peak_state := _advance_peak(_right_level, _right_peak, _right_hold_left, delta)
	_right_peak = right_peak_state.x
	_right_hold_left = right_peak_state.y

	_left_rms = _advance_rms(_left_level, _left_rms, delta)
	_right_rms = _advance_rms(_right_level, _right_rms, delta)

	queue_redraw()

func reset() -> void:
	_left_level = 0.0
	_right_level = 0.0
	_left_rms = 0.0
	_right_rms = 0.0
	_left_peak = 0.0
	_right_peak = 0.0
	_left_hold_left = 0.0
	_right_hold_left = 0.0
	_clipping = false
	queue_redraw()

func _db_to_level(db: float) -> float:
	if is_nan(db) or is_inf(db):
		return 0.0
	return clampf((db - MIN_DB) / DB_RANGE, 0.0, 1.0)

func _advance_peak(level: float, peak: float, hold_left: float, delta: float) -> Vector2:
	if level >= peak:
		return Vector2(level, hold_seconds)
	if hold_left > 0.0:
		return Vector2(peak, hold_left - delta)
	return Vector2(maxf(level, peak - delta * fall_speed), 0.0)

func _advance_rms(level: float, rms: float, delta: float) -> float:
	if level >= rms:
		return lerpf(rms, level, clampf(delta * 14.0, 0.0, 1.0))
	return maxf(level, rms - delta * fall_speed * 0.55)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var track_top := 22.0
	var track_bottom := size.y - 22.0
	var track_height := maxf(track_bottom - track_top, 1.0)
	var margin := 8.0
	var gap := 8.0
	var bar_width := maxf((size.x - margin * 2.0 - gap) * 0.5, 8.0)

	draw_string(font, Vector2(margin, 14.0), "RMS + PEAK", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.78, 0.82))

	var left_rect := Rect2(margin, track_top, bar_width, track_height)
	var right_rect := Rect2(margin + bar_width + gap, track_top, bar_width, track_height)
	_draw_bar(left_rect, _left_level, _left_rms, _left_peak, "L")
	_draw_bar(right_rect, _right_level, _right_rms, _right_peak, "R")

	if _clipping:
		draw_string(font, Vector2(margin, size.y - 5.0), "CLIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.3, 0.25))
	else:
		draw_string(font, Vector2(margin, size.y - 5.0), String(bus_name), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.55, 0.58, 0.62))

func _draw_bar(rect: Rect2, level: float, rms: float, peak: float, channel_label: String) -> void:
	draw_rect(rect, Color(0.045, 0.05, 0.06, 0.9))

	for db in [-48.0, -24.0, -12.0, -6.0, 0.0]:
		var y := rect.position.y + rect.size.y * (1.0 - _db_to_level(db))
		var tick_color := Color(0.35, 0.38, 0.42, 0.6) if db < 0.0 else Color(1.0, 0.3, 0.25, 0.9)
		draw_line(Vector2(rect.position.x, y), Vector2(rect.position.x + rect.size.x, y), tick_color, 1.0)

	var rms_height := rect.size.y * clampf(rms, 0.0, 1.0)
	if rms_height > 0.0:
		var rms_rect := Rect2(rect.position.x, rect.position.y + rect.size.y - rms_height, rect.size.x, rms_height)
		draw_rect(rms_rect, Color(0.2, 0.65, 0.95, 0.45))

	var peak_height := rect.size.y * clampf(level, 0.0, 1.0)
	if peak_height > 0.0:
		var strip_width := maxf(rect.size.x * 0.3, 3.0)
		var strip_x := rect.position.x + (rect.size.x - strip_width) * 0.5
		var peak_rect := Rect2(strip_x, rect.position.y + rect.size.y - peak_height, strip_width, peak_height)
		draw_rect(peak_rect, _level_color(level))

	if peak > 0.0:
		var peak_y := rect.position.y + rect.size.y * (1.0 - clampf(peak, 0.0, 1.0))
		draw_line(Vector2(rect.position.x, peak_y), Vector2(rect.position.x + rect.size.x, peak_y), Color(1.0, 1.0, 1.0, 0.85), 2.0)

	draw_string(ThemeDB.fallback_font, Vector2(rect.position.x, rect.position.y - 5.0), channel_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.78, 0.82))

func _level_color(level: float) -> Color:
	if level >= 0.97:
		return Color(1.0, 0.25, 0.2)
	if level >= 0.8:
		return Color(1.0, 0.78, 0.2)
	return Color(0.2, 0.85, 0.45)
