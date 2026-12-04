@tool
extends Resource
class_name Music

enum PlaybackType {
	NORMAL,
	LOOPED
}

@export var tag: String
@export var keywords: PackedStringArray = []

@export_group("Music Settings")
@export var playback_type: PlaybackType = PlaybackType.NORMAL
@export var stream: AudioStream
@export var loop_stream: AudioStream
@export var end_stream: AudioStream
@export_range(-50.0, 20.0, 0.5) var volume_db: float = 0.0
@export_range(0.5, 2.0, 0.05) var pitch_scale: float = 1.0

func _validate_property(property: Dictionary) -> void:
	if playback_type != PlaybackType.LOOPED:
		if property.name == "loop_stream" or property.name == "end_stream":
			property.usage &= ~PROPERTY_USAGE_EDITOR
