extends Node3D

const BUSH_WITH_BERRIES = preload("uid://b8p1neen13tlu")
const BUSH = preload("uid://bmxx6n076bkge")

@onready var bush: Sprite3D = %Bush

var is_interactable := false
var player: PlayerController = null
var max_poops: int = 0

func _init() -> void:
	EventBus.poop_changed.connect(_on_poop_changed)
	EventBus.max_poops_changed.connect(_on_max_poops_changed)

func _ready() -> void:
	bush.texture = BUSH_WITH_BERRIES

func _on_max_poops_changed(new_max: int):
	max_poops = new_max

func _on_poop_changed(poop_count: int):
	if poop_count < max_poops and bush:
		bush.texture = BUSH_WITH_BERRIES

func _on_interact_area_body_entered(body: Node3D) -> void:
	if body is PlayerController:
		is_interactable = true
		player = body
		player.show_question_mark()

func _on_interact_area_body_exited(body: Node3D) -> void:
	if body is PlayerController:
		if player != null and is_instance_valid(player):
			player.hide_question_mark()
		is_interactable = false
		player = null

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and is_interactable and bush.texture == BUSH_WITH_BERRIES:
		player.refill_poops()
		bush.texture = BUSH
		AudioManager.play_sfx("pick_berry")
