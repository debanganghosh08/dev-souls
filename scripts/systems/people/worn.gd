extends RefCounted
## What a woman of the Vale has on now: her outfit of data/women_modern.json laid over her look (ModernWear), and
## swimwear only where and when ModernWear.may_swim allows it: by where she stands, not where she lives (W34). For cast_npc.gd, companion.gd and warm_up.gd.

const Modern := preload("res://scripts/systems/modern_wear.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const Women := preload("res://scripts/systems/people/women.gd")


static func swims(id: String, _person: Dictionary, from: Node3D) -> bool:
	var game: Node = from.get_node_or_null(^"/root/Game") if from.is_inside_tree() else null
	if game == null:
		return false
	return Modern.may_swim(id, Vector2(from.global_position.x, from.global_position.z), float(game.get(&"time_of_day")), "clear" if WomanDay.rain_now(from) <= Women.CLEAR else "rain")


static func look(id: String, person: Dictionary, in_water: bool = false) -> Dictionary:
	return Modern.look_of(id, person.get("look", {}), in_water)


## Garments and paints are kept by key: another outfit is another key.
static func build(prefix: String, id: String, worn: Dictionary) -> Node3D:
	var outfit: String = str(worn.get("modern", ""))
	return Modern.build(worn, prefix + id + ("_" + outfit if outfit != "" else ""), EnemyTable.gear())
