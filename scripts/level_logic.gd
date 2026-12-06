extends Node3D

@export var level_id: StringName = &"level_"
@export var first_load_dialogue: DialogueData = preload("uid://ckfp4fayiw302")
@export var second_load_dialogue: DialogueData
@export var repeat_load_dialogue: DialogueData

@export var death_bush_dialogue: DialogueData =  preload("uid://bpg1oayc8lojs")
@export var death_rock_dialogue: DialogueData = preload("uid://v7w2mxsormmu")
@export var death_water_dialogue: DialogueData = preload("uid://wc58gtxevri4")
@export var death_leaf_dialogue: DialogueData = preload("uid://cf6mn8khb7477")
@export var death_cat_dialogue: DialogueData = preload("uid://loiqre1sm2ce")
@export var death_poacher_dialogue: DialogueData = preload("uid://ceu5d2so2ce10")
@export var death_snake_dialogue: DialogueData = preload("uid://dnkhelgr3gb3q")
@export var death_forest_dialogue: DialogueData = preload("uid://bqw7rlyjaiyhe")


func _ready() -> void:
	await get_tree().create_timer(0.01).timeout
	AudioManager.stop_all_sfx(true)
	AudioManager.play_bgm("bg_music") 
	AudioManager.play_sfx("ambient_forest")
	var had_death := false
	var chosen_dialogue: DialogueData = null
	
	if GameManager.last_death_type != StringName(""):
		had_death = true
		match GameManager.last_death_type:
			&"bush", "bush":
				chosen_dialogue = death_bush_dialogue
			&"rock", "rock":
				chosen_dialogue = death_rock_dialogue
			&"water", "water":
				chosen_dialogue = death_water_dialogue
			&"leaf", "leaf":
				chosen_dialogue = death_leaf_dialogue
			&"cat", "cat":
				chosen_dialogue = death_cat_dialogue
			&"poacher", "poacher":
				chosen_dialogue = death_poacher_dialogue
			&"snake", "snake":
				chosen_dialogue = death_snake_dialogue
			&"forest", "forest":
				chosen_dialogue = death_forest_dialogue
	else:
		var load_count := GameManager.record_level_load(level_id)
		match load_count:
			1:
				chosen_dialogue = first_load_dialogue
			2:
				chosen_dialogue = second_load_dialogue
			_:
				chosen_dialogue = repeat_load_dialogue

	if chosen_dialogue:
		DialogueManager.add_dialogue_to_queue(chosen_dialogue)

	if had_death:
		GameManager.last_death_type = StringName("")
