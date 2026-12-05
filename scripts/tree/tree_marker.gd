@tool
extends Marker3D
class_name TreeMarker

## Distance used to push a spawned branch or leaf in front of or behind its parent.
const DEPTH_OFFSET := 0.01

enum DepthLayer { BEHIND, FRONT, RANDOM }

## Chance that this marker creates its branch/leaf. 0 = never, 1 = always.
@export_range(0.0, 1.0) var spawn_chance: float = 1.0

## Whether the spawned node sits behind, in front of, or randomly around its parent.
@export var depth: DepthLayer = DepthLayer.RANDOM

func get_depth_offset(rng: RandomNumberGenerator) -> float:
	match depth:
		DepthLayer.BEHIND:
			return -DEPTH_OFFSET
		DepthLayer.FRONT:
			return DEPTH_OFFSET
		_:
			return DEPTH_OFFSET if rng.randi() % 2 == 0 else -DEPTH_OFFSET
