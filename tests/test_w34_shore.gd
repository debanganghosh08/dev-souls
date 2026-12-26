extends "res://tests/test_case.gd"
## W34. On a clear day each of the six main women spends a stretch by the water: where that is, when, who is there with
## her, how she comes and goes without being seen to, what she wears, and what she says of it.

const Women := preload("res://scripts/systems/people/women.gd")
const Wear := preload("res://scripts/systems/modern_wear.gd")
const People := preload("res://scripts/systems/people/people.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const Footpaths := preload("res://scripts/systems/footpaths.gd")
const SIX: Array[String] = ["aurora", "diya", "riya", "sophie", "maya", "elara"]
const CHILD_FAR := 14.0
## Clips in which nobody sits, dances or lays a hand on herself.
const CALM: Array[String] = ["Stand", "Talk", "Nod"]


func _stops(id: String) -> Array:
	return Women.of(id)["water"]["stops"]


func _at(stop: Array) -> Vector2:
	return Vector2(float(stop[0]), float(stop[1]))


func test_each_has_two_hours_by_the_water_and_three_share_the_pond() -> void:
	var most: int = 0
	var all: bool = false
	for id: String in SIX:
		var water: Dictionary = Women.of(id).get("water", {})
		assert_false(water.is_empty(), id + " has a stretch by the water")
		var from: float = float(water["from"])
		var to: float = float(water["to"])
		assert_true(from >= 9.5 and to <= 17.0, id + ": by day")
		assert_true(to - from >= 1.8 and to - from <= 2.6, id + ": about two hours")
		assert_false(Women.by_water(Women.of(id), from - 0.1, 0.0) or Women.by_water(Women.of(id), to + 0.1, 0.0), id + ": then only")
		assert_true(Women.by_water(Women.of(id), (from + to) * 0.5, 0.0), id + ": she is up and goes")
		assert_false(Women.by_water(Women.of(id), (from + to) * 0.5, 0.1), id + ": not in the rain")
	for i: int in 76:
		var hour: float = 9.5 + i * 0.1
		var there: Array = SIX.filter(func(id: String) -> bool: return Women.by_water(Women.of(id), hour, 0.0))
		all = all or there.size() == SIX.size()
		most = maxi(most, there.filter(func(id: String) -> bool: return Women.of(id)["water"]["shore"] == "The Mirror Pond").size())
	assert_true(most >= 3, "three at the pond together (%d)" % most)
	assert_false(all, "never all six at once")
	assert_false(Women.by_water(Women.of("maren_nobody"), 12.0, 0.0), "whoever has no water stops stays at home")


func test_the_shore_spots_are_dry_and_out_of_the_way() -> void:
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var walls: KeepOutMask = SiteRegistry.keep_out("vale", 0.45)
	var paths: RefCounted = Footpaths.of("vale")
	var grass: GrassZones = GrassZones.load_file("res://data/grass/zones_vale.json", hf)
	var spawns: Dictionary = EnemyTable.read(CastDirector.spawns_path("vale"))
	var folk: Dictionary = EnemyTable.read("res://data/npcs.json")["people"]
	var children: Array[Vector2] = [SiteRegistry.at_of(_site("home_wanderer"))]
	for row: Dictionary in spawns["people"]:
		if CastNpc.is_child((folk[row["who"]] as Dictionary).get("look", {})):
			children.append(Vector2(float(row["x"]), float(row["z"])))
	assert_true(children.size() >= 3, "the children's places are known")
	for id: String in SIX:
		var spots: Array = _stops(id).map(_at)
		for at: Vector2 in spots + [Women.way_of(Women.of(id))]:
			assert_false(_wet(hf, at), "%s %s is dry" % [id, at])
			assert_false(walls.blocks_near(at.x, at.y, 0.5), "%s %s is no wall" % [id, at])
			assert_true(hf.slope_at(at.x, at.y) < 16.0, "%s %s is level enough" % [id, at])
			for child: Vector2 in children:
				assert_true(at.distance_to(child) > CHILD_FAR, "%s %s is away from the children" % [id, at])
			for foe: Dictionary in spawns["enemies"]:
				assert_true(at.distance_to(Vector2(float(foe["x"]), float(foe["z"]))) > float(EnemyTable.kind(str(foe["kind"]))["sight"]), "%s %s is out of sight of %s" % [id, at, foe["kind"]])
		for at: Vector2 in spots:
			var edge: float = _edge(hf, at)
			assert_true(edge >= 0.9 and edge <= 4.0, "%s %s: %.1f m from the water" % [id, at, edge])
			assert_true(float(paths.call(&"at", at.x, at.y)) < 0.1 and grass.road_distance(at.x, at.y) > 3.0, "%s %s is on no path" % [id, at])


func test_the_way_in_is_short_and_open() -> void:
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var walls: KeepOutMask = SiteRegistry.keep_out("vale", 0.45)
	for id: String in SIX:
		var shore: Vector2 = Women.shore_of(Women.of(id))
		var way: Vector2 = Women.way_of(Women.of(id))
		assert_true(shore.distance_to(way) > 15.0 and shore.distance_to(way) < 35.0, "%s walks %.0f m at the most" % [id, shore.distance_to(way)])
		for i: int in 41:
			var at: Vector2 = way.lerp(shore, i / 40.0)
			assert_false(_wet(hf, at) or walls.blocks_near(at.x, at.y, 0.4), "%s: nothing in the way at %s" % [id, at])


func test_those_at_the_pond_do_not_stand_in_one_another() -> void:
	for a: int in SIX.size():
		for b: int in range(a + 1, SIX.size()):
			for one: Array in _stops(SIX[a]):
				for two: Array in _stops(SIX[b]):
					assert_true(_at(one).distance_to(_at(two)) > 1.5, "%s and %s" % [SIX[a], SIX[b]])


func test_there_she_stands_and_strolls_and_no_more() -> void:
	for id: String in SIX:
		for stop: Array in _stops(id):
			assert_true(CALM.has(str(stop[2])), "%s: %s" % [id, stop[2]])


func test_swimwear_goes_by_where_she_stands() -> void:
	var rule: Dictionary = Wear.who()["swim"]
	var passed: Array = rule["passed"]
	for id: String in SIX:
		var woman: Dictionary = Women.of(id)
		var noon: float = (float(woman["water"]["from"]) + float(woman["water"]["to"])) * 0.5
		rule["passed"] = SIX
		for stop: Array in _stops(id):
			assert_true(Wear.may_swim(id, _at(stop), noon, "clear"), id + " at the shore")
		assert_false(Wear.may_swim(id, Women.place_at(woman, noon), noon, "clear"), id + " at home")
		assert_false(Wear.may_swim(id, Women.way_of(woman), noon, "clear"), id + " on her way")
		assert_false(Wear.may_swim(id, Women.shore_of(woman), noon, "rain"), id + " in the rain")
		assert_false(Wear.may_swim(id, Women.shore_of(woman), 21.0, "clear"), id + " by night")
		assert_false(Wear.may_swim(id, Women.shore_of(woman), noon, "clear", true), id + " indoors")
		rule["passed"] = []
		assert_false(Wear.may_swim(id, Women.shore_of(woman), noon, "clear"), id + " before her suit has passed")
	rule["passed"] = passed


func test_no_kiss_or_dance_in_anything_the_book_calls_swimwear() -> void:
	var dresses: Dictionary = Wear.book()["dresses"]
	for outfit: String in dresses:
		assert_eq(Rules.in_swimwear({"modern": outfit}), bool((dresses[outfit] as Dictionary).get("swim", false)), outfit)
	assert_false(Rules.in_swimwear({}), "nor is a gown of the Vale swimwear")


func test_nobody_sees_her_appear() -> void:
	var life: People = People.new()
	var woman: Dictionary = Women.of("aurora")
	var home := Vector2(57.4, 185.4)
	var shore: Vector2 = Women.shore_of(woman)
	var way: Vector2 = Women.way_of(woman)
	var blind: Callable = func(_at: Vector2) -> bool: return false
	var stares: Callable = func(_at: Vector2) -> bool: return true
	var at_shore: Callable = func(at: Vector2) -> bool: return at == shore
	var at_home: Callable = func(at: Vector2) -> bool: return at == home
	assert_eq(life.whereabouts("a", woman, home, false, stares), home, "on entering the level she simply is at home")
	assert_eq(life.whereabouts("a", woman, home, true, stares), Vector2.INF, "her hour has come and every way is watched: not just now")
	assert_eq(life.whereabouts("a", woman, home, true, at_shore), way, "the shore is watched: she walks in from inland")
	assert_eq(life.whereabouts("a", woman, home, true, stares), way, "and that stands")
	assert_eq(life.whereabouts("a", woman, home, true, blind), shore, "later, unseen, she is there")
	assert_eq(life.whereabouts("a", woman, home, true, at_shore), shore, "and is found there by whoever walks up")
	assert_eq(life.whereabouts("a", woman, home, false, at_home), Vector2.INF, "her door is watched: not just now")
	assert_eq(life.whereabouts("a", woman, home, false, blind), home, "home again")
	assert_eq(life.whereabouts("b", woman, home, true, stares), shore, "on entering the level at noon she is at the shore")
	life.free()


func test_her_day_knows_which_side_she_is_on() -> void:
	for id: String in SIX:
		var woman: Dictionary = Women.of(id)
		for stop: Array in _stops(id):
			assert_true(WomanDay.is_shoreward(woman, _at(stop)), id + " at the water")
			assert_true(Women.at_shore(woman, _at(stop)), id + " can speak of the water")
		assert_true(WomanDay.is_shoreward(woman, Women.way_of(woman)), id + " on her way in")
		for row: Array in woman["day"]:
			for stop: Array in row[1]:
				assert_false(WomanDay.is_shoreward(woman, _at(stop)), "%s at home %s" % [id, stop])


func test_she_comes_and_goes_unseen_and_goes_on_foot_when_seen() -> void:
	var npc := FakeNpc.new()
	npc.person = Women.of("aurora")
	var shore: Vector2 = Women.shore_of(npc.person)
	npc.position = Vector3(shore.x, 0.0, shore.y)
	var day := WomanDay.new()
	npc.hidden = false
	assert_true(day._keep_shore(npc, 5.0, true), "the water has her")
	assert_eq(npc.round_given, _stops("aurora"), "and her stops there")
	assert_true(day._keep_shore(npc, 5.0, false), "her time is over, the player beside her")
	assert_false(npc.gone, "she does not vanish")
	assert_eq(_at(npc.round_given[0]), Women.way_of(npc.person), "she walks off")
	assert_false(npc.at_once, "on her own feet")
	npc.led = "Dance"
	npc.hidden = true
	day._keep_shore(npc, 20.0, false)
	assert_false(npc.gone, "whoever is led is not sent away")
	npc.led = ""
	day._keep_shore(npc, 20.0, false)
	assert_true(npc.gone, "unseen, she is let go")
	npc.gone = false
	npc.position = Vector3(57.4, 0.0, 185.4)
	var home := WomanDay.new()
	npc.hidden = false
	assert_false(home._keep_shore(npc, 5.0, true), "at home with the player looking on she keeps her day there")
	assert_false(npc.gone, "and stays")
	npc.hidden = true
	assert_true(home._keep_shore(npc, 20.0, true) and npc.gone, "till nobody looks")
	npc.free()


func test_she_and_others_speak_of_it() -> void:
	var flags: Node = (load("res://scripts/autoloads/flags.gd") as GDScript).new()
	var gossip: String = JSON.stringify(EnemyTable.read("res://data/drawn.json")["gossip"])
	for id: String in SIX:
		var woman: Dictionary = Women.of(id)
		var say: Dictionary = woman["say"]
		assert_true((say["water"] as Array).size() >= 2, id + " has words for the shore")
		var told: Array = (say["self"] as Array).filter(func(line: String) -> bool: return line.contains("clear") or line.contains("no cloud"))
		assert_true(told.size() >= 1, id + " says where she goes on a clear day")
		for line: String in say["water"] + told:
			assert_true(line.length() <= 230, "%s: short (%d)" % [id, line.length()])
		var shore: Vector2 = Women.shore_of(woman)
		var hour: float = float(woman["water"]["from"]) + 0.5
		flags.call(&"set_flag", StringName("met/" + id))
		assert_true(say["water"].has(_greets(flags, id, shore, hour, 0.0)), id + " greets the player at the water")
		assert_false(say["water"].has(_greets(flags, id, Women.place_at(woman, hour), hour, 0.0)), id + " says other things at home")
		assert_false(say["water"].has(_greets(flags, id, shore, hour, 0.6)), id + " and in the rain")
	for name: String in ["Aurora", "Diya", "Elara", "map-maker", "knight", "Maya"]:
		assert_true(gossip.contains(name), "others speak of " + name)
	flags.free()


## The low swim brief is cut for standing and walking only (W28): whoever has swimwear never sits in it.
func test_nobody_sits_in_swimwear() -> void:
	var said: Dictionary = Wear.who()["women"]
	var seen: int = 0
	for id: String in said:
		if not said[id].has("swim"):
			continue
		seen += 1
		var woman: Dictionary = Women.of(id)
		for part: String in ["idle", "talk", "water"]:
			assert_false(JSON.stringify(woman.get(part, [])).contains("\"Sit"), "%s does not sit (%s)" % [id, part])
	assert_true(seen >= 6, "the six main women at least (%d)" % seen)


func _greets(flags: Node, id: String, at: Vector2, hour: float, rain: float) -> String:
	var talk := Talk.new()
	talk.setup(id, Women.of(id), flags, null, {"hour": hour, "rain": rain, "places": {}, "at": at})
	return talk._greeting()


func _wet(hf: Heightfield, at: Vector2) -> bool:
	return hf.is_underwater(at.x, at.y) or hf.in_river(at.x, at.y)


func _edge(hf: Heightfield, at: Vector2) -> float:
	for i: int in range(1, 25):
		for k: int in 24:
			if _wet(hf, at + Vector2.from_angle(TAU * k / 24.0) * i * 0.2):
				return i * 0.2
	return INF


func _site(id: String) -> Dictionary:
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("id", "")) == id:
			return site
	return {}


class FakeNpc:
	extends CastNpc
	var hidden: bool = false
	var round_given: Array = []
	var at_once: bool = false

	func unseen(_away: float) -> bool:
		return hidden

	func take_round(stops: Array, now: bool) -> void:
		round_given = stops
		at_once = now
