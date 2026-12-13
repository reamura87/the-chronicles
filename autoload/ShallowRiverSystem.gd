extends Node
## Placeholder stub for shallow river crossings. It is NOT registered as an autoload in
## project.godot and nothing calls it at the moment.
##
## Runs as: unused script (no autoload entry, not attached to any scene).
## Uses: nothing.
## Used by: nobody yet.
## Add here: if shallow-water crossing logic is wanted, the "can walk across this river tile" check.
## Not here: terrain generation (world scripts); movement speed in water (player/NPC scripts).

## Always false for now: no position counts as a shallow crossing.
## [param _world_pos] is a world position in px (unused).
func is_shallow_crossing(_world_pos: Vector2) -> bool:
	return false
