extends Node3D

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var moving_player: Node3D = $moving_player

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	get_tree().create_timer(randi_range(1, 3)).timeout.connect(fart)
	get_tree().create_timer(randi_range(1, 3)).timeout.connect(fart)
	get_tree().create_timer(randi_range(1, 3)).timeout.connect(fart)
	AudioManager.audio_library = load(Constants.AUDIO_LIBRARY_PATH)
	AudioManager.play_sfx("wow")
	AudioManager.play_bgm("amen", 0.0)
	animation_player.play("moving player")
	AudioManager.play_sfx_at_3d("stone", moving_player)
	await get_tree().create_timer(5).timeout
	AudioManager.play_bgm("bm", 5.0)

func fart():
	AudioManager.play_sfx_at_3d("fart", Vector3(randi_range(-5,5), randi_range(-5,5), randi_range(-5,5)))
	get_tree().create_timer(randi_range(1, 3)).timeout.connect(fart)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
