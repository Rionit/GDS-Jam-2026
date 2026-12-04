@tool
extends Resource
class_name RoomTone

## A tagged, looping ambient bed played on the RoomTone bus.
##
## Room tones are intentionally simpler than [code]Music[/code]: one stream,
## no intro/loop/outro phases. Import the assigned stream with looping enabled
## so it continues seamlessly while a trigger area is active.

@export var tag: String
@export var keywords: PackedStringArray = []

@export_group("Room Tone Settings")
## Looping audio stream used as the ambient bed.
@export var stream: AudioStream
@export_range(-50.0, 20.0, 0.5) var volume_db: float = 0.0
@export_range(0.5, 2.0, 0.05) var pitch_scale: float = 1.0
