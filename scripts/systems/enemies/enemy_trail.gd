extends RefCounted
## A walked path, kept as crumbs a stride apart. The world streams in and has no navmesh, but wherever the player
## walked is walkable by definition: a hunter that loses sight makes for the freshest of the player's crumbs it can
## see, and so comes round the wall, through the door and up the stair it was led by. Its own crumbs bring it home.
##
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const STRIDE := 1.1
## A longer step than any walk: a gate, a respawn, a fall. The old path leads nowhere now.
const LEAP := 9.0
const KEEP := 64
## Rays one look may cost.
const LOOKS := 14

## The player's own path, shared by everything that hunts.
static var prey: RefCounted

var points := PackedVector3Array()


static func of_prey() -> RefCounted:
	if prey == null:
		prey = new()
	return prey


func clear() -> void:
	points.clear()


func mark(at: Vector3) -> void:
	if not points.is_empty():
		var gone: float = points[points.size() - 1].distance_to(at)
		if gone < STRIDE:
			return
		if gone > LEAP:
			points.clear()
	points.append(at)
	if points.size() > KEEP:
		points.remove_at(0)


## The freshest crumb `sees` (a Callable: Vector3 -> bool) allows, or `none` when there is no such crumb. The last few
## are tried one by one, older ones at a growing pace, so a long path costs no more looks than a short one.
func freshest(sees: Callable, none: Vector3) -> Vector3:
	var back: int = 0
	for look: int in LOOKS:
		var i: int = points.size() - 1 - back
		if i < 0:
			break
		if sees.call(points[i]):
			return points[i]
		back += 1 + look / 2
	return none


## The oldest crumb in sight: the one nearest home on the way back.
func oldest(sees: Callable, none: Vector3) -> Vector3:
	var on: int = 0
	for look: int in LOOKS:
		if on >= points.size():
			break
		if sees.call(points[on]):
			return points[on]
		on += 1 + look / 2
	return none
