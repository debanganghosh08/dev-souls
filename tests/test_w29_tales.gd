extends "res://tests/test_case.gd"
## W29: the love stories of Sophie, Maya and Elara. Each can be won, day by day, to every one of her endings; her short
## story of the roster comes before the scene that needs it; an errand with several places is done in their order and
## no other; a race is won only by running it; what was chosen colours what is said later; and she is awake for it.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const TaleLife := preload("res://scripts/systems/romance/tale_life.gd")
const TaleRun := preload("res://scripts/systems/romance/tale_run.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const InventoryScript := preload("res://scripts/autoloads/inventory.gd")
const Open := preload("res://tests/test_w27_open.gd")
const NEW: Array[String] = ["sophie", "maya", "elara"]
const ITEMS: Array[String] = ["heart_ring_compass", "heart_tale_map", "heart_ring_button", "heart_tale_oarlock", "heart_ring_ink", "heart_tale_letter"]

var _flags: Node
var _inv: Node


func setup() -> void:
	teardown()
	_flags = FlagsScript.new()
	_inv = InventoryScript.new()
	_inv.call(&"_load_definitions")
	Heart.ensure_items(_inv)
	Heart.child_near = false


func teardown() -> void:
	for node: Node in [_flags, _inv]:
		if node != null and is_instance_valid(node):
			node.free()
	_flags = null
	_inv = null


func _day() -> void:
	Trust.new_day(_flags)
	Tale.before_dawn(_flags)
	Heart.new_day(_flags)


## An hour at which the scene may be told and she is up.
func _hour(id: String, scene: Dictionary) -> float:
	for i: int in 48:
		var h: float = fposmod(6.0 + i * 0.5, 24.0)
		if Tale.in_hours(scene, h) and not Women.asleep(Women.of(id), h):
			return h
	return -1.0


func _talk(id: String, hour: float) -> Talk:
	var talk := Talk.new()
	talk.setup(id, Women.of(id), _flags, _inv, {"hour": hour, "rain": 0.0, "places": Places.load_file(), "at": Vector2.ZERO})
	return talk


func _ids(talk: Talk) -> Array:
	return talk.choices().map(func(c: Dictionary) -> String: return str(c["id"]))


func _at(spot: Dictionary) -> Vector2:
	return Vector2(float(spot["at"][0]), float(spot["at"][1]))


func _when(spot: Dictionary) -> float:
	for i: int in 48:
		if Tale.in_hours(spot, i * 0.5):
			return i * 0.5
	return -1.0


## Does the errand of the scene that comes next, place after place, as TaleLife does.
func _errand(id: String) -> void:
	var scene: Dictionary = Tale.coming(_flags, id)
	var goal: Dictionary = scene.get("goal", {})
	if goal.is_empty():
		return
	for spot: Dictionary in goal.get("stops", []):
		assert_false(TaleLife.reaches(_flags, id, _at(goal), _when(goal)), id + ": the last place is no use before the others")
		assert_eq(TaleLife.finds(_flags, id, _at(spot), _when(spot)), spot, id + ": it is found where it is said to be")
		_flags.set_flag(StringName(Tale.stop_flag(id, int(scene["n"]), Tale.stop(_flags, id))))
	assert_true(TaleLife.reaches(_flags, id, _at(goal), _when(goal)), "%s %d: the errand can be done" % [id, int(scene["n"])])
	_flags.set_flag(StringName("heart/tale/%s/g/%d" % [id, int(scene["n"])]))


func _through(talk: Talk, want: Array) -> void:
	if _ids(talk).has("tale"):
		talk.choose("tale")
	for guard: int in 20:
		if not _ids(talk).has("tale:0"):
			return
		var ways: Array = (talk.heart.tale.get(&"_step") as Dictionary).get("choices", [])
		var pick: int = 0
		for i: int in ways.size():
			if want.has(ways[i]["to"]):
				pick = i
		talk.choose("tale:%d" % pick)
	assert_true(false, "a scene comes to its end")


## Courts her as a player would, until `until` scenes are told or she has ended it. The days it took.
func _court(id: String, want: Array, until: int = 99) -> int:
	var days: int = 0
	while days < 60 and Tale.running(_flags, id) and Tale.told(_flags, id) < until:
		_day()
		days += 1
		_errand(id)
		var hour: float = _hour(id, Tale.coming(_flags, id))
		_through_day(id, hour, want)
		if Trust.met(_flags, id):
			_talk_of_herself(id, hour)
	return days


func _through_day(id: String, hour: float, want: Array) -> void:
	for turn: int in 2: # the first good day of all is only that
		var talk: Talk = _talk(id, hour)
		talk.begin()
		_through(talk, want)
		if Tale.ending(_flags, id) != "":
			return
	for what: String in ["compliment", "flirt", "walk", "hand", "hug"]:
		if Heart.level(_flags, id) >= int(Heart.ASK.get(what, 0)):
			var talk: Talk = _talk(id, hour)
			talk.begin()
			talk.choose("heart")
			talk.choose(what)


## "Tell me about yourself", once a day: the numbered story of the roster.
func _talk_of_herself(id: String, hour: float) -> void:
	var talk: Talk = _talk(id, hour)
	talk.begin()
	talk.call(&"_about_her")


func test_each_of_the_new_three_can_be_won_to_each_ending() -> void:
	var ways: Dictionary = {
		"sophie": [[["paint", "painted"], "together", "painted", "heart_ring_compass"], [["blank", "blanked"], "together", "blank_map", "heart_ring_compass"], [["part", "parted"], "parted", "kept_walking", "heart_tale_map"]],
		"maya": [[["honest", "honested"], "together", "went_straight", "heart_ring_button"], [["crooked", "rule"], "together", "partners", "heart_ring_button"], [["part", "parted"], "parted", "dark_water", "heart_tale_oarlock"]],
		"elara": [[["name", "named"], "together", "wrote_name", "heart_ring_ink"], [["aloud", "opened"], "together", "open_library", "heart_ring_ink"], [["these", "parted"], "parted", "kept_library", "heart_tale_letter"]]}
	for id: String in ways:
		for way: Array in ways[id]:
			setup()
			var days: int = _court(id, way[0])
			assert_eq(Tale.ending(_flags, id), way[1], "%s, %s: so it ends (after %d days, scene %d, level %d)" % [id, way[2], days, Tale.told(_flags, id), Heart.level(_flags, id)])
			assert_true(Tale.chose(_flags, id, way[2]), "%s: %s is remembered" % [id, way[2]])
			assert_true(_inv.count(StringName(way[3])) > 0, "%s: %s stays with the player" % [id, way[3]])
			assert_eq(Heart.level(_flags, id) >= Heart.BELOVED, way[1] == "together", id + ": beloved, or friends")
			assert_true(days >= 9 and days <= 24, "%s: neither rushed nor a chore (%d days)" % [id, days])
			teardown()


func test_her_own_short_story_leads_into_the_long_one() -> void:
	for id: String in NEW:
		setup()
		var need: Array = Tale.scenes(id).filter(func(s: Dictionary) -> bool: return s.has("needs"))
		assert_eq(need.size(), 1, id + ": one scene waits for it")
		var n: int = int(need[0]["n"])
		assert_eq(str(need[0]["needs"]), "story/%s/%d" % [id, (Women.of(id)["story"] as Array).size()], id + ": the last step of it")
		for i: int in range(1, n):
			_flags.set_flag(StringName("heart/tale/%s/%d" % [id, i]))
		assert_true(Tale.ready(_flags, id, Heart.BELOVED, _hour(id, need[0])).is_empty(), id + ": not before it is told")
		assert_true(Tale.waiting(_flags, id).to_lower().contains("ask me about myself"), id + ": and she says how to hear it")
		_flags.set_flag(StringName(str(need[0]["needs"])))
		assert_eq(int(Tale.ready(_flags, id, Heart.BELOVED, _hour(id, need[0])).get("n", 0)), n, id + ": and then it is")
		teardown()


func test_places_are_found_in_their_order_and_she_says_where_it_goes_on() -> void:
	setup()
	for i: int in 2:
		_flags.set_flag(StringName("heart/tale/sophie/%d" % (i + 1)))
	var goal: Dictionary = Tale.scenes("sophie")[2]["goal"]
	var stops: Array = goal["stops"]
	assert_eq(Tale.waiting(_flags, "sophie"), str(Tale.scenes("sophie")[2]["wait"]), "first she sends the player out")
	assert_true(TaleLife.finds(_flags, "sophie", _at(stops[1]), 12.0).is_empty(), "the second place holds nothing before the first")
	_flags.set_flag(StringName(Tale.stop_flag("sophie", 3, 0)))
	assert_eq(Tale.waiting(_flags, "sophie"), str(stops[1]["wait"]), "then she helps with the second")
	_flags.set_flag(StringName(Tale.stop_flag("sophie", 3, 1)))
	assert_eq(Tale.waiting(_flags, "sophie"), str(goal["wait"]), "then with the last")
	_flags.set_flag(&"heart/tale/sophie/g/3")
	assert_eq(Tale.waiting(_flags, "sophie"), str(Tale.scenes("sophie")[2]["back"]), "and done too soon, she knows that it is done")
	teardown()


func test_every_place_is_dry_ground_and_the_race_can_be_run() -> void:
	setup()
	var hf := Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	for id: String in NEW:
		var errands: int = 0
		for scene: Dictionary in Tale.scenes(id):
			assert_true(_hour(id, scene) >= 0.0, "%s %d: she is up at some hour of it" % [id, int(scene["n"])])
			var goal: Dictionary = scene.get("goal", {})
			errands += 0 if goal.is_empty() else 1
			var spots: Array = (goal.get("stops", []) as Array).duplicate()
			if goal.has("run"):
				spots.append({"at": goal["run"]["from"], "r": goal["run"]["r"], "note": goal["run"]["start"]})
				for from: Array in goal["run"]["chase"]["at"]:
					spots.append({"at": from, "r": 1.0, "note": "somebody rises here, behind the player"})
			for spot: Dictionary in spots:
				var stand: bool = false
				for i: int in 24:
					var p: Vector2 = _at(spot) + Vector2.from_angle(TAU * i / 24.0) * float(spot["r"]) * 0.8
					stand = stand or not (hf.is_underwater(p.x, p.y) or hf.in_river(p.x, p.y, 1.0) or hf.slope_at(p.x, p.y) > 30.0)
				assert_true(stand and str(spot["note"]).length() > 20, "%s %d: %s is a place to stand" % [id, int(scene["n"]), spot["at"]])
		assert_true(errands >= 2, id + " sends the player out more than once")
	teardown()


func test_the_race_is_won_only_by_running_it() -> void:
	setup()
	for i: int in 5:
		_flags.set_flag(StringName("heart/tale/maya/%d" % (i + 1)))
	var run: Dictionary = TaleRun.race(_flags, "maya")
	var from := Vector2(float(run["from"][0]), float(run["from"][1]))
	assert_true(TaleRun.begins(run, from, 19.0), "at his hour, at his landing")
	assert_false(TaleRun.begins(run, from, 12.0) or TaleRun.begins(run, from + Vector2(20.0, 0.0), 19.0), "not at noon, nor from the next bay")
	var runner := TaleRun.new()
	runner.set(&"_flags", _flags)
	assert_false(runner.lets("maya"), "sitting by her fire wins nothing")
	assert_true(runner.lets("sophie"), "and an errand that is no race is not held up by it")
	runner.set(&"_id", "maya")
	runner.set(&"_left", 5.0)
	assert_true(runner.lets("maya"), "on the way, with time left")
	runner.set(&"_left", -0.1)
	assert_false(runner.lets("maya"), "too late")
	runner.stop()
	assert_true(not runner.running() and runner.foes().is_empty(), "and then it is over")
	# at a walk it is close, at a run it is not: the way round by the bridge is some 200 metres
	assert_true(float(run["seconds"]) * 4.2 > 260.0 and float(run["chase"]["pace"]) < 7.0, "it can be done on foot")
	_flags.set_flag(&"heart/tale/maya/g/6")
	assert_true(TaleRun.race(_flags, "maya").is_empty(), "once is enough")
	runner.free()
	teardown()


func test_what_was_chosen_is_said_again_later() -> void:
	for id: String in NEW:
		var later: int = 0
		for scene: Dictionary in Tale.scenes(id):
			for way: Array in scene.get("hail_or", []):
				setup()
				assert_eq(Tale.hail_of(_flags, id, scene), str(scene["hail"]), id + ": plainly, when nothing was")
				_flags.set_flag(StringName("heart/tale/%s/c/%s" % [id, way[0]]))
				assert_eq(Tale.hail_of(_flags, id, scene), str(way[1]), "%s %d remembers %s" % [id, int(scene["n"]), way[0]])
				later += 1
				teardown()
			for step: String in scene["steps"]:
				later += (scene["steps"][step].get("or", []) as Array).size()
		assert_true(later >= 6, "%s: choices colour what comes after (%d)" % [id, later])


func test_the_new_things_may_be_read_aloud() -> void:
	setup()
	var clean := Open.new()
	for item: String in ITEMS:
		var row: Dictionary = (Heart.data()["items"] as Dictionary)[item]
		for line: String in [str(row["name"]), str(row["lore"])]:
			assert_true(line.length() <= 230, item + " fits its card")
			for word: String in clean._words(line):
				assert_false(Open.BANNED.has(word), "'%s' has no place in %s" % [word, item])
		assert_false(_inv.definition(StringName(item)).is_empty(), item + " is known to the bag")
	for id: String in NEW:
		assert_true(["shy", "bold", "wry", "warm"].has(Heart.temper(id)) and (Heart.data()["temper"] as Dictionary).has(id), id + " has her temper")
	teardown()
