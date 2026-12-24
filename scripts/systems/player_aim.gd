class_name PlayerAim
extends RefCounted
## Whom a blow is meant for. The player turns to the nearest creature in front of them as they swing, so a sword
## lands where they were plainly looking and never where the mouse was a hand off.

## Metres past the weapon's reach that still count.
const SPARE := 1.6
## Half the angle, either side of the wished direction, in which a creature is meant.
const HALF_ANGLE_DEG := 75.0
## Metres past the weapon's reach at which somebody is on top of the player, and is meant wherever they stand.
const CLOSE := 0.7


## The body a blow is for. Where the player pushes comes first, then where they look, and whoever stands on top of
## them after that: a body is shoved about in a fight, and which way it happens to face says nothing about the aim.
static func meant(at: Vector3, wish: Vector3, look: Vector3, reach: float, bodies: Array) -> Node3D:
	for way: Vector3 in [wish, look]:
		if way.length_squared() > 0.0001:
			var found: Node3D = pick(at, way, reach, bodies)
			if found != null:
				return found
	return pick(at, look, reach + CLOSE - SPARE, bodies, 181.0)


## The body meant from `at` looking along `way`, or null. A nearer one wins; one off to the side counts as further.
static func pick(at: Vector3, way: Vector3, reach: float, bodies: Array, half_angle: float = HALF_ANGLE_DEG) -> Node3D:
	var best: Node3D = null
	var least: float = INF
	var ahead: Vector3 = Vector3(way.x, 0.0, way.z).normalized()
	for body: Variant in bodies:
		var target: Damageable = body as Damageable
		if target == null or target.is_dead():
			continue
		var to: Vector3 = (target.global_position if target.is_inside_tree() else target.position) - at
		if absf(to.y) > 2.5:
			continue
		to.y = 0.0
		var away: float = to.length()
		if away > reach + SPARE + target.girth:
			continue
		var off: float = rad_to_deg(ahead.angle_to(to)) if away > 0.05 and ahead != Vector3.ZERO else 0.0
		if off > half_angle:
			continue
		var cost: float = away + off / 45.0
		if cost < least:
			least = cost
			best = target
	return best
