extends Area3D

class_name Poop

## Duration of the poop effect in seconds before it gets removed
@export var duration: float = 10.0


signal destroyed(poop: Poop)

var _destroyed_emitted: bool = false

func _ready() -> void:
	add_to_group(&"poop")

	var expiration_timer := Timer.new()
	expiration_timer.name = "ExpirationTimer"
	expiration_timer.one_shot = true
	expiration_timer.wait_time = maxf(duration, 0.0)
	expiration_timer.timeout.connect(_expire)
	add_child(expiration_timer)
	expiration_timer.start()

	body_entered.connect(on_poop_body_entered)
	body_exited.connect(on_poop_body_exited)



func _exit_tree() -> void:
	_emit_destroyed()


func _expire() -> void:
	_emit_destroyed()
	queue_free()

func on_poop_body_entered(body: Node3D) -> void:
	if body is Enemy:
		print("Poop: Enemy entered poop area")
		body.on_poop_detected(self)

func on_poop_body_exited(body: Node3D) -> void:
	if body is Enemy:
		print("Poop: Enemy exited poop area")
		body.on_poop_exited(self)

func _emit_destroyed() -> void:
	if _destroyed_emitted:
		return
	_destroyed_emitted = true
	destroyed.emit(self)
