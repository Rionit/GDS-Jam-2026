@tool
extends Enemy
class_name Snake

var previousPosition : Vector3

var direction_vectors = [ Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 1).normalized(), Vector3(-1, 0, 1).normalized(), Vector3(1, 0, -1).normalized(), Vector3(-1, 0, -1).normalized() ]

func _ready():
	flips = false
	super._ready()

func _physics_process(_delta: float) -> void:
	var direction = (position - previousPosition).normalized()


	previousPosition = position

	#Make the sprite face the direction of movement
	if direction.length() > 0.01:
		var angle = atan2(direction.x, direction.z) - deg_to_rad(90)
		enemy_sprite.rotation.z = angle

	super._physics_process(_delta)
