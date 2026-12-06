class_name DialogueData
extends Resource

@export var dialogue_id: StringName = &""
@export var lines: Array[MonologueLine] = []
@export var freeze_game: bool = false
@export var delay_override: float = -1.0
@export var play_once: bool = false
