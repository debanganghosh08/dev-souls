extends "res://tests/test_case.gd"
## W23-B: the women of data/women/ are whole (a look that exists, a day that goes round, words of their own, real
## items, real places), stand where they can be spoken to in peace, and a conversation does what it says: trust
## that grows once a day, gifts, swaps, favours, stories told in order, a bed, the road.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const InventoryScript := preload("res://scripts/autoloads/inventory.gd")
const LONGEST_LINE := 230
const CLIPS: Array[String] = ["Stand", "Talk", "Nod", "Fold_Arms", "Shake_Head", "Harvest", "Plant", "Kneel_Work", "Lean_Rail", "Idle_Lantern", "Carry_Walk", "Drink", "Throw", "Chop", "Sit", "Sit_Talk", "Crouch", "Walk_Slow", "Walk_Formal"]

var _nodes: Array[Node] = []
var _flags: Node
var _inv: Node


func setup() -> void:
	_flags = FlagsScript.new()
	_inv = InventoryScript.new()
	_inv._load_definitions()
	_nodes = [_flags, _inv]


func teardown() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _talk(id: String, hour: float = 12.0, rain: float = 0.0) -> Talk:
	if _flags == null:
		setup()
	var talk := Talk.new()
	talk.setup(id, Women.of(id), _flags, _inv, {"hour": hour, "rain": rain, "places": Places.load_file(), "at": Vector2.ZERO})
	return talk


func _ids(talk: Talk) -> Array:
	var out: Array = []
	for choice: Dictionary in talk.choices():
		out.append(choice["id"])
	return out


func _first(with_key: String, trade: String = "") -> String:
	var all: Dictionary = Women.all()
	for id: String in all:
		if all[id].has(with_key) and (trade == "" or str(all[id]["trade"]) == trade):
			return id
	return ""


# --- the roster

func test_there_are_enough_of_them_and_they_differ() -> void:
	var all: Dictionary = Women.all()
	assert_true(all.size() >= 105, "at least 105 women (%d)" % all.size())
	var stories: int = 0
	var kinds: Dictionary = {}
	var names: Dictionary = {}
	var places: Dictionary = {}
	for id: String in all:
		var woman: Dictionary = all[id]
		if (woman.get("story", []) as Array).size() >= 3:
			stories += 1
		if woman.has("companion"):
			kinds[str(woman["companion"]["kind"])] = int(kinds.get(str(woman["companion"]["kind"]), 0)) + 1
		assert_false(names.has(woman["name"]), "%s is nobody else's name" % woman["name"])
		names[woman["name"]] = true
		places[woman["place"]] = true
	assert_true(stories >= 20, "twenty have a story of three steps or more (%d)" % stories)
	var companions: int = 0
	for kind: String in kinds:
		companions += int(kinds[kind])
	assert_true(companions >= 12, "twelve will take the road (%d)" % companions)
	for kind: String in ["fighter", "healer", "scout", "archer"]:
		assert_true(kinds.has(kind), "one of them is a " + kind)
	for island: String in ["Farrow", "Keel", "Cinder", "Sallow", "Hoar"]:
		var found: bool = false
		for place: String in places:
			found = found or place.contains(island)
		assert_true(found, "somebody lives on the " + island)
	assert_true(places.size() >= 20, "they are spread over the country (%d places)" % places.size())


func test_every_look_is_real_and_every_body_skin_and_dress_is_worn() -> void:
	var table: Dictionary = EnemyTable.read("res://data/dresses.json")
	var used: Dictionary = {"bodies": {}, "skins": {}, "dresses": {}}
	var all: Dictionary = Women.all()
	for id: String in all:
		var look: Dictionary = all[id]["look"]
		assert_true(table["bodies"].has(look["body"]), "%s: body %s" % [id, look["body"]])
		assert_true(table["skins"].has(look["skin"]), "%s: skin %s" % [id, look["skin"]])
		assert_true(table["dresses"].has(look["dress"]), "%s: dress %s" % [id, look["dress"]])
		assert_true(str(look["dress"]) != "shift", "%s is dressed for the street" % id)
		assert_true(str(look["model"]).begins_with("characters/folk_w"), "%s: a woman's model" % id)
		assert_true(float(look.get("scale", 1.0)) >= 0.95, "%s: a grown woman's height" % id)
		var age: String = str(table["bodies"][look["body"]].get("age", "young"))
		var skin_age: String = str(table["ages"][look["skin"]])
		assert_false((age == "old" and skin_age == "young") or (age == "young" and skin_age != "young"), "%s: skin %s suits a %s body" % [id, look["skin"], age])
		used["bodies"][look["body"]] = true
		used["skins"][look["skin"]] = true
		used["dresses"][look["dress"]] = true
	for part: String in ["bodies", "skins", "dresses"]:
		for key: String in table[part]:
			if key != "shift" and not key.begins_with("_"):
				assert_true(used[part].has(key), "%s %s is seen on somebody" % [part, key])


func test_no_two_neighbours_look_alike() -> void:
	var all: Dictionary = Women.all()
	var ids: Array = all.keys()
	var alike: int = 0
	for i: int in ids.size():
		for j: int in range(i + 1, ids.size()):
			var a: Dictionary = all[ids[i]]
			var b: Dictionary = all[ids[j]]
			if Vector2(a["at"][0], a["at"][1]).distance_to(Vector2(b["at"][0], b["at"][1])) > 60.0:
				continue
			var la: Dictionary = a["look"]
			var lb: Dictionary = b["look"]
			if la["dress"] == lb["dress"] and la["dye"] == lb["dye"]:
				alike += 1
			if la["body"] == lb["body"] and la["skin"] == lb["skin"] and la["hair_piece"] == lb["hair_piece"]:
				alike += 1
	assert_eq(alike, 0, "neighbours differ in dress and in figure")


func test_every_day_goes_round_with_clips_that_exist() -> void:
	var all: Dictionary = Women.all()
	for id: String in all:
		var woman: Dictionary = all[id]
		var day: Array = woman["day"]
		assert_true(day.size() >= 3, "%s: a day of at least three parts" % id)
		for part: Array in day:
			assert_true(float(part[0]) >= 0.0 and float(part[0]) < 24.0, "%s: an hour of the day" % id)
			assert_true((part[1] as Array).size() >= 1, "%s: somewhere to stand" % id)
			for stop: Array in part[1]:
				assert_true(CLIPS.has(stop[2]), "%s: clip %s" % [id, stop[2]])
		for clip: String in woman["idle"]:
			assert_true(CLIPS.has(clip), "%s: idle clip %s" % [id, clip])
		for hour: float in [0.5, 6.5, 12.5, 15.0, 19.0, 22.0]:
			assert_true(Women.stops_at(woman, hour).size() >= 1, "%s is somewhere at %.1f" % [id, hour])
		var span: Array = woman["asleep"]
		assert_true(Women.asleep(woman, fposmod(float(span[0]) + 1.0, 24.0)), "%s sleeps" % id)
		assert_false(Women.asleep(woman, fposmod(float(span[1]) + 3.0, 24.0)), "%s wakes" % id)
	assert_true(Women.is_night(23.0) and Women.is_night(2.0) and not Women.is_night(12.0), "night is night")


func test_they_stand_dry_and_out_of_harms_way() -> void:
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var spawns: Dictionary = EnemyTable.read(CastDirector.spawns_path("vale"))
	var all: Dictionary = Women.all()
	var wet: int = 0
	var seen: int = 0
	for id: String in all:
		for part: Array in all[id]["day"]:
			for stop: Array in part[1]:
				var at := Vector2(float(stop[0]), float(stop[1]))
				if hf.is_underwater(at.x, at.y) or hf.in_river(at.x, at.y):
					wet += 1
				for foe: Dictionary in spawns["enemies"]:
					if at.distance_to(Vector2(float(foe["x"]), float(foe["z"]))) <= float(EnemyTable.kind(str(foe["kind"]))["sight"]):
						seen += 1
	assert_eq(wet, 0, "nobody stands in water")
	assert_eq(seen, 0, "nobody stands in an enemy's sight")


func test_words_are_her_own_short_and_point_at_real_things() -> void:
	var all: Dictionary = Women.all()
	var common: Dictionary = Women.common()
	var named: Dictionary = {}
	var places: Dictionary = Places.load_file()
	for place: Dictionary in places.get("places", []):
		named[str(place["name"])] = true
	for region: Dictionary in places.get("regions", []):
		named[str(region["name"])] = true
	if _inv == null:
		setup()
	var long: int = 0
	for id: String in all:
		var woman: Dictionary = all[id]
		var say: Dictionary = woman["say"]
		var own: int = (say.get("self", []) as Array).size() + (woman.get("story", []) as Array).size()
		for key: String in ["first", "again", "place", "night", "rain", "morning"]:
			if say.has(key):
				own += 1
				long += 1 if str(say[key]).length() > LONGEST_LINE else 0
		own += (say.get("boss", {}) as Dictionary).size()
		assert_true(say.has("first") and say.has("again"), "%s greets a stranger and a face she knows" % id)
		assert_true(own >= 3, "%s has three lines of her own (%d)" % [id, own])
		for line: String in say.get("self", []):
			long += 1 if line.length() > LONGEST_LINE else 0
		var before: int = -1
		for step: Dictionary in woman.get("story", []):
			long += 1 if str(step["line"]).length() > LONGEST_LINE + 60 else 0
			assert_true(int(step.get("trust", 0)) >= before, "%s: her story asks more trust as it goes" % id)
			before = int(step.get("trust", 0))
			for key: String in ["gives", "has"]:
				if step.has(key):
					assert_false((_inv.definition(StringName(str(step[key]))) as Dictionary).is_empty(), "%s: item %s" % [id, step[key]])
			if step.has("mark"):
				assert_true(named.has(step["mark"]), "%s marks a real place (%s)" % [id, step["mark"]])
		for part: String in ["likes", "favours"]:
			assert_true((common[part] as Dictionary).has(woman["trade"]), "%s: her trade has %s" % [id, part])
	assert_eq(long, 0, "lines stay short")
	for rumour: Dictionary in common["rumours"]:
		assert_true(named.has(rumour["place"]), "a rumour names a real place (%s)" % rumour["place"])
	for part: String in ["likes", "gifts"]:
		for trade: String in common[part]:
			for item: String in common[part][trade]:
				assert_false((_inv.definition(StringName(item)) as Dictionary).is_empty(), "%s: item %s" % [part, item])
	for trade: String in common["trades"]:
		for swap: Array in common["trades"][trade]:
			for item: String in swap:
				assert_false((_inv.definition(StringName(item)) as Dictionary).is_empty(), "trade: item %s" % item)
	for trade: String in common["favours"]:
		for key: String in ["want", "reward"]:
			assert_false((_inv.definition(StringName(str(common["favours"][trade][key]))) as Dictionary).is_empty(), "favour: item %s" % common["favours"][trade][key])


# --- trust

func test_trust_is_one_flag_and_a_day_is_a_day() -> void:
	setup()
	assert_eq(Trust.level(_flags, "a"), 0, "a stranger")
	Trust.add(_flags, "a", 2)
	Trust.add(_flags, "a", 1)
	assert_eq(Trust.level(_flags, "a"), 3, "three")
	assert_eq(_flags.count_with_prefix("trust/a/"), 1, "kept as one flag")
	Trust.add(_flags, "a", 9)
	assert_eq(Trust.level(_flags, "a"), Trust.MAX, "no more than five")
	assert_true(Trust.once_today(_flags, "talk", "a"), "once")
	assert_false(Trust.once_today(_flags, "talk", "a"), "and not twice")
	Trust.new_day(_flags)
	assert_true(Trust.once_today(_flags, "talk", "a"), "until morning")
	assert_eq(Trust.level(_flags, "a"), Trust.MAX, "a new day forgets nothing else")
	assert_true(Trust.crossed_dawn(4.0, 6.0) and Trust.crossed_dawn(23.0, 6.5), "dawn passes by a tick and by a rest")
	assert_false(Trust.crossed_dawn(6.0, 9.0) or Trust.crossed_dawn(10.0, 10.0), "and not otherwise")
	Trust.set_companion(_flags, "x")
	Trust.set_companion(_flags, "y")
	assert_eq(Trust.companion(_flags), "y", "one companion at a time")
	assert_eq(_flags.count_with_prefix("companion/"), 1, "and one flag for her")
	Trust.set_companion(_flags, "")
	assert_eq(Trust.companion(_flags), "", "or none")


func test_talking_grows_trust_once_a_day_and_no_further_than_three() -> void:
	setup()
	var talk: Talk = _talk("ysolt")
	var said: Dictionary = talk.begin()
	assert_eq(said["line"], Women.of("ysolt")["say"]["first"], "a stranger is greeted as one")
	assert_eq(talk.trust(), 1, "a first talk is a beginning")
	assert_true(_ids(talk).size() >= 2 and _ids(talk).size() <= 4, "two to four answers")
	assert_true(_ids(talk).has("bye"), "one of them goodbye")
	assert_true(talk.begin()["line"] != said["line"], "she knows the face the second time")
	assert_eq(talk.trust(), 1, "and one talk a day counts")
	for day: int in 5:
		Trust.new_day(_flags)
		talk.begin()
	assert_eq(talk.trust(), Talk.TALK_CAP, "talk alone goes so far")
	assert_true(talk.choose("bye")["done"], "goodbye ends it")


func test_the_hour_the_rain_and_a_fallen_boss_are_spoken_of() -> void:
	setup()
	var woman: Dictionary = Women.of("ysolt")
	var talk: Talk = _talk("ysolt", 23.0, 0.9)
	talk.begin()
	var heard: Dictionary = {}
	for i: int in 6:
		heard[talk.begin()["line"]] = true
	assert_true(heard.has(woman["say"]["night"]), "she speaks of the night at night")
	assert_true(heard.has(woman["say"]["rain"]), "and of the rain in the rain")
	_flags.set_flag(&"boss_unlaid_down")
	assert_eq(talk.begin()["line"], woman["say"]["boss"]["boss_unlaid_down"], "the news is the first thing said")
	assert_true(talk.begin()["line"] != woman["say"]["boss"]["boss_unlaid_down"], "and said once")


func test_a_story_is_told_in_order_as_trust_allows() -> void:
	setup()
	var woman: Dictionary = Women.of("ysolt")
	var story: Array = woman["story"]
	var talk: Talk = _talk("ysolt")
	talk.begin()
	var told: int = 0
	for round: int in 40:
		var step: int = Trust.step(_flags, "ysolt")
		if step >= story.size():
			break
		var want: Dictionary = story[step]
		var may: bool = talk.trust() >= int(want.get("trust", 0)) and (not want.has("flag") or _flags.has(StringName(str(want["flag"])))) and (not want.has("has") or _inv.count(StringName(str(want["has"]))) > 0)
		var said: Dictionary = talk.choose("self")
		if may:
			assert_eq(said["line"], want["line"], "step %d comes when it may" % (step + 1))
			told += 1
		else:
			assert_eq(Trust.step(_flags, "ysolt"), step, "and not before")
			if want.has("flag"):
				_flags.set_flag(StringName(str(want["flag"])))
			if want.has("has"):
				_inv.add(StringName(str(want["has"])), 1)
			Trust.add(_flags, "ysolt", 1)
	assert_eq(told, story.size(), "the whole story is told")
	assert_eq(Trust.step(_flags, "ysolt"), story.size(), "and remembered as flags")


func test_gifts_swaps_and_favours_move_real_things() -> void:
	setup()
	var id: String = _first("day", "smith")
	var talk: Talk = _talk(id)
	talk.begin()
	assert_eq(talk.trust(), 1, "met")
	talk.choose("deal")
	assert_true(_ids(talk).has("gift") and _ids(talk).has("trade") and _ids(talk).has("favour"), "what can pass between two people")
	_inv.add(&"pine_resin", 4)
	talk.choose("gift")
	assert_true(_ids(talk).has("give:pine_resin"), "what she likes is offered")
	var said: Dictionary = talk.choose("give:pine_resin")
	assert_eq(_inv.count(&"pine_resin"), 3, "the gift leaves the pack")
	assert_eq(talk.trust(), 2, "a liked gift is felt")
	assert_true(said["does"].has({"took": "pine_resin"}), "and the panel is told")
	talk.choose("give:pine_resin")
	assert_eq(talk.trust(), 2, "once a day")
	talk.choose("trade")
	assert_true(_ids(talk).has("swap:0"), "a swap she would make")
	talk.choose("swap:0")
	assert_eq(_inv.count(&"throwing_knife"), 1, "resin for a knife")
	assert_eq(_inv.count(&"pine_resin"), 1, "the resin is hers now")
	_inv.add(&"pine_resin", 1)
	talk.choose("favour")
	assert_true(_flags.has(StringName("favour/%s/asked" % id)), "she asks")
	var knives: int = _inv.count(&"throwing_knife")
	talk.choose("favour")
	assert_true(_flags.has(StringName("favour/%s/done" % id)), "it is done")
	assert_eq(_inv.count(&"pine_resin"), 0, "with what she wanted")
	assert_true(_inv.count(&"throwing_knife") > knives, "and she pays")
	assert_true(talk.trust() >= 3, "a favour is felt")
	assert_true(_flags.has(StringName("gave/%s/3" % id)), "and at three she gives something of her own")


func test_a_rumour_names_a_place_and_marks_it() -> void:
	setup()
	var talk: Talk = _talk("ysolt")
	talk.begin()
	var said: Dictionary = talk.choose("rumour")
	assert_true(str(said["line"]).length() > 10, "something is said")
	assert_eq(_flags.count_with_prefix("rumour/"), 1, "and a place is marked")
	var marked: bool = false
	for did: Dictionary in said["does"]:
		marked = marked or did.has("mark")
	assert_true(marked, "the panel is told which")


func test_the_road_and_the_bed_wait_for_trust() -> void:
	setup()
	var id: String = ""
	var all: Dictionary = Women.all()
	for who: String in all:
		if all[who].has("companion") and bool(all[who].get("bed", false)) and str(all[who]["trade"]) != "stall":
			id = who
			break
	assert_true(id != "", "somebody both travels and keeps a bed")
	var talk: Talk = _talk(id)
	talk.begin()
	talk.choose("ask")
	assert_true(_ids(talk).has("travel") and _ids(talk).has("bed"), "both can be asked")
	assert_true((talk.choose("travel")["does"] as Array).is_empty(), "not on the first day")
	talk.choose("bed")
	assert_eq(_flags.count_with_prefix("lodging/"), 0, "nor a bed")
	Trust.set_level(_flags, id, 2)
	talk.choose("bed")
	assert_true(_flags.has(StringName("lodging/" + str(all[id]["home"]))), "a bed is a flag on her house")
	assert_true(_ids(talk).has("sleep"), "to sleep now or later")
	assert_true(talk.choose("sleep")["does"].has({"sleep": id}), "sleeping is the panel's to do")
	talk.choose("ask")
	assert_true(talk.choose("travel")["does"].has({"travel": id}), "and she will take the road")
	assert_true(_ids(talk).has("wait") and _ids(talk).has("home"), "on the road she can be told to wait or go home")
	assert_true(talk.choose("wait")["does"].has({"wait": true}), "wait")
	assert_true(_ids(talk).has("come"), "then come")
	assert_true(talk.choose("home")["does"].has({"send_home": id}), "home")


func test_the_people_already_there_talk_the_same_way() -> void:
	setup()
	var people: Dictionary = EnemyTable.read("res://data/npcs.json").get("people", EnemyTable.read("res://data/npcs.json"))
	var id: String = ""
	for who: String in people:
		if people[who] is Dictionary and (people[who] as Dictionary).has("lines"):
			id = who
			break
	assert_true(id != "", "somebody with lines")
	var talk := Talk.new()
	talk.setup(id, people[id], _flags, _inv, {"hour": 12.0, "places": Places.load_file(), "at": Vector2.ZERO})
	assert_eq(talk.begin()["line"], str(people[id]["lines"][0]), "the first line they always had")
	assert_eq(_ids(talk), ["listen", "place", "bye"], "listen, the place, goodbye")
	assert_eq(talk.choose("listen")["line"], str(people[id]["lines"][1 % (people[id]["lines"] as Array).size()]), "and the next")
	assert_eq(_flags.count_with_prefix("trust/"), 0, "no trust is kept for them")


func test_a_talk_goes_to_the_panel_only_when_there_is_one() -> void:
	var talk := NpcTalk.new()
	var who := Node3D.new()
	_nodes.append(talk)
	_nodes.append(who)
	talk.who = who
	var got: Array = []
	talk.talk_requested.connect(func(node: Node3D) -> void: got.append(node))
	talk.reading_requested.connect(func(_title: String, _body: String) -> void: got.append("card"))
	talk.panel = true
	talk._on_interact(null)
	assert_eq(got, [who], "with a panel the panel is asked")


func test_they_are_posts_and_few_stand_built() -> void:
	assert_true(CastDirector.MAX_PEOPLE <= 14, "at most fourteen stand built")
	assert_true(CastDirector.PEOPLE_NEAR < CastDirector.PEOPLE_FAR, "built near, let go farther off")
	var woman: Dictionary = Women.of("ysolt")
	var noon: Vector2 = Women.place_at(woman, 12.5)
	var night: Vector2 = Women.place_at(woman, 21.0)
	assert_true(noon != night or Women.asleep(woman, 12.5), "her post moves with the hour")


func test_whoever_takes_the_road_can_fight() -> void:
	var all: Dictionary = Women.all()
	var gear: Dictionary = EnemyTable.gear()
	for id: String in all:
		if not all[id].has("companion"):
			continue
		var spec: Dictionary = all[id]["companion"]
		assert_true(gear.has(spec["right"]), "%s: her weapon %s is real" % [id, spec["right"]])
		assert_true(not spec.has("left") or gear.has(spec["left"]), "%s: and what she holds in the other hand" % id)
		var moves: Array[EnemyMove] = EnemyTable.parse_moves(spec["moves"])
		assert_true(moves.size() >= 1, "%s: a blow of her own" % id)
		var usable: bool = false
		for move: EnemyMove in moves:
			usable = usable or (float(spec["prefer"]) >= move.near and float(spec["prefer"]) <= move.far)
			assert_true(move.damage > 0.0 and move.windup > 0.0, "%s: a blow that lands after a windup" % id)
			assert_true(move.shot.is_empty() or str(spec["kind"]) == "archer", "%s: only an archer looses" % id)
		assert_true(usable, "%s: a blow for the distance she keeps" % id)
		assert_true(float(spec["run"]) >= 8.0, "%s keeps up with a sprint" % id)
		assert_true((spec["kind"] == "healer") == (float(spec.get("heals", 0.0)) > 0.0), "%s: the healer heals" % id)


func test_a_blow_is_taken_once_and_halved() -> void:
	var arms: RefCounted = (load("res://scripts/systems/people/companion_arms.gd") as GDScript).new()
	arms.setup(Women.of("halla")["companion"]["moves"])
	assert_true(arms.moves.size() >= 2 and not arms.busy(), "her blows are read and she begins at rest")
	var none: Array[Enemy] = []
	var here := Node3D.new()
	_nodes.append(here)
	assert_eq(arms.blows(here, none), 0.0, "nobody near, nothing taken")
	assert_true(arms.HARM <= 0.5, "she takes half of what the player would")
