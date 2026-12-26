extends RefCounted
## W27-A. Where a walk of the two ends: behind the dark, at the nearest of the places of the heart that is at its
## hour, side by side and facing what there is to see. Nothing is moved when no such place is near, when something
## dangerous stands there, or when the ground there cannot be made ready.

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const Places := preload("res://scripts/systems/romance/heart_places.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const REACH := 120.0
const BESIDE := 1.15


## Brings the two there; the line that belongs to the place, or "" when they simply came back to where they were.
static func arrive(life: Node, flags: Node, game: Node, player: Node3D, id: String) -> String:
	if player == null or game == null or (player.has_method(&"is_aboard") and bool(player.call(&"is_aboard"))):
		return ""
	var hour: float = float(game.time_of_day)
	var from := Vector2(player.global_position.x, player.global_position.z)
	var key: String = Places.for_walk(flags, id, from, hour, WomanDay.rain_now(life), REACH)
	if key == "":
		return ""
	var to: Vector2 = Places.at_of(key)
	var her: Node3D = null
	for who: Node in player.get_tree().get_nodes_in_group(&"companion"):
		her = who as Node3D if str(who.get(&"id")) == id else her
	var cast: Node = life.get_parent().get_parent()
	if her == null and cast != null:
		her = cast.get_node_or_null("Npc_" + id) as Node3D
	var ground: Node = cast.get_parent().get_node_or_null(^"Terrain") if cast != null and cast.get_parent() != null else null
	if her == null or ground == null or not ground.has_method(&"height_at") or not player.has_method(&"warp"):
		return ""
	var at := Vector3(to.x, float(ground.call(&"height_at", to.x, to.y)) + 0.15, to.y)
	if Rules.nearest(World.foes(player.get_tree()), at, at) < Rules.FOE_FAR:
		return ""
	var look: Array = Places.spot(key).get("face", [to.x, to.y - 10.0])
	var way: Vector3 = (Vector3(float(look[0]), at.y, float(look[1])) - at).normalized()
	var side: Vector3 = way.cross(Vector3.UP)
	WaygateTravel.make_ready(player, at)
	player.call(&"warp", at, atan2(-way.x, -way.z))
	if her is CastNpc:
		var hers: Vector3 = at + side * BESIDE
		her.global_position = hers
		(her as CastNpc).take_round([[hers.x, hers.z, "Stand", 60.0, float(look[0]), float(look[1])]], true)
	elif her.has_method(&"rejoin"):
		her.call(&"rejoin", player)
	Heart.once_today(flags, "seen", id)
	return Places.line(key, int(hour))
