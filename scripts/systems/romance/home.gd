extends RefCounted
## W24-R. Where a partner lives: the player's own house (`home` of data/romance.json, a site of the village). Her
## day there (the hearth, the kitchen, the door) is written in the house's own measure and put into the world by the
## site's place and turn. The women's data is shared by everybody who reads it (Women caches it), so her own day is
## kept aside while she is away from it and put back the moment she is no partner any more, on a load, and in tests.

const Women := preload("res://scripts/systems/people/women.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const SITES := "res://data/sites/vale_village.json"
const KEYS: Array[String] = ["day", "asleep", "at", "home"]

static var _kept: Dictionary = {}
static var _plan: Dictionary = {}


## Her day in the house, in the world's measure: {"day", "asleep", "at", "home"}; empty when the house is not there.
static func plan() -> Dictionary:
	if not _plan.is_empty():
		return _plan
	var home: Dictionary = Heart.data().get("home", {})
	var site: Dictionary = _find(EnemyTable.read(SITES), str(home.get("site", "")))
	if site.is_empty() or not site.has("at"):
		return {}
	var at: Array = site["at"]
	var to_world := Transform3D(Basis(Vector3.UP, deg_to_rad(float(site.get("yaw", 0.0)))), Vector3(float(at[0]), 0.0, float(at[1])))
	var day: Array = []
	for row: Array in home.get("day", []):
		var stops: Array = []
		for stop: Array in row[1]:
			var here: Vector3 = to_world * Vector3(float(stop[0]), 0.0, float(stop[1]))
			var put: Array = [snappedf(here.x, 0.01), snappedf(here.z, 0.01), stop[2], stop[3]]
			if stop.size() > 5:
				var look: Vector3 = to_world * Vector3(float(stop[4]), 0.0, float(stop[5]))
				put.append(snappedf(look.x, 0.01))
				put.append(snappedf(look.z, 0.01))
			stops.append(put)
		day.append([row[0], stops])
	if day.is_empty():
		return {}
	var first: Array = (day[0][1] as Array)[0]
	_plan = {"day": day, "asleep": home.get("asleep", [22.5, 5.5]), "at": [first[0], first[1]], "home": str(home.get("site", ""))}
	return _plan


## Whoever is the partner by the flags lives in the house; everybody else keeps her own day.
static func apply(flags: Node) -> void:
	var who: String = Heart.partner(flags)
	for id: String in _kept.keys():
		if id != who:
			_put_back(id)
	if who == "" or _kept.has(who) or plan().is_empty():
		return
	var woman: Dictionary = Women.all().get(who, {})
	if woman.is_empty():
		return
	var kept: Dictionary = {}
	for key: String in KEYS:
		kept[key] = woman.get(key)
		woman[key] = plan()[key]
	_kept[who] = kept


static func restore() -> void:
	for id: String in _kept.keys():
		_put_back(id)


static func lives_here(id: String) -> bool:
	return _kept.has(id)


static func _put_back(id: String) -> void:
	var woman: Dictionary = Women.all().get(id, {})
	var kept: Dictionary = _kept.get(id, {})
	for key: String in kept:
		if kept[key] == null:
			woman.erase(key)
		else:
			woman[key] = kept[key]
	_kept.erase(id)


static func _find(node: Variant, id: String) -> Dictionary:
	if node is Dictionary:
		if str((node as Dictionary).get("id", "")) == id and (node as Dictionary).has("layout"):
			return node
		for value: Variant in (node as Dictionary).values():
			var found: Dictionary = _find(value, id)
			if not found.is_empty():
				return found
	elif node is Array:
		for value: Variant in node:
			var found: Dictionary = _find(value, id)
			if not found.is_empty():
				return found
	return {}
