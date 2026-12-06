@tool
extends Node3D

class_name BushScaler
@export_category("Generation")
## Fixed recipe for the tree. Press "Randomize Preview" to pick a new one.
@export var seed: int = 12345
@export var minimal_scale : float = 0.9
@export var maximal_scale : float = 1.1

@export_range(0.0 , 1.0) var flip_h_chance : float = 0.3 

@export var sprite : Sprite3D

@export_category("Actions")
@export_tool_button("Randomize Preview") var _randomize_preview_button = randomize_preview

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass


## Picks a new seed and rebuilds the editor preview.
func randomize_preview() -> void:
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.randomize()
	seed = seed_rng.randi()
	generate_from_seed()


## Rebuilds the generated content using the currently assigned seed.
func generate_from_seed() -> void:
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = seed

	var scale := seed_rng.randf_range(minimal_scale, maximal_scale)
	self.scale = Vector3(scale, scale, scale)

	var flip_h := seed_rng.randf() < flip_h_chance
	sprite.flip_h = flip_h
