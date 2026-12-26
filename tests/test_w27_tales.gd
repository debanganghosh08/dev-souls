extends "res://tests/test_case.gd"
## W27-B: the three long love stories hold together and keep the Limits. Every step leads somewhere, every line may be
## said aloud, each woman can be won by talk alone, day by day, to each of her endings; "another time" costs nothing;
## and the one who forgets is offered nothing past a held hand on a day she has not herself chosen, nor an evening or a
## house while her curse holds.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Story := preload("res://scripts/systems/romance/heart_story.gd")
const TaleLife := preload("res://scripts/systems/romance/tale_life.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const InventoryScript := preload("res://scripts/autoloads/inventory.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const Open := preload("res://tests/test_w27_open.gd")
const ROSTER := "res://tools/people/09_hearts.txt"
const LONGEST_LINE := 230
const HOURS: Array[float] = [8.0, 11.0, 12.0, 18.0, 20.0, 5.0]

var _flags: Node
var _inv: Node
var _added: Array[String] = []


func setup() -> void:
	teardown()
	_flags = FlagsScript.new()
	_inv = InventoryScript.new()
	_inv.call(&"_load_definitions")
	Heart.ensure_items(_inv)
	Heart.child_near = false
	Story.decides = 1
	for id: String in Tale.IDS: # until the roster is built into data/women somebody stands in for her
		if not Women.all().has(id):
			Women.all()[id] = {"name": id.capitalize(), "role": "", "trade": "craft", "place": "Hollowmere", "day": [[0.0, [[0.0, 0.0, "Stand", 5.0]]]],
					"look": {}, "say": {"first": "Good day.", "again": "Again.", "self": ["One.", "Two."]}}
			_added.append(id)


func teardown() -> void:
	Heart.child_near = false
	Story.decides = -1
	for id: String in _added:
		Women.all().erase(id)
	_added.clear()
	for node: Node in [_flags, _inv]:
		if node != null and is_instance_valid(node):
			node.free()
	_flags = null
	_inv = null


func _talk(id: String, hour: float) -> Talk:
	var talk := Talk.new()
	talk.setup(id, Women.of(id), _flags, _inv, {"hour": hour, "rain": 0.0, "places": Places.load_file(), "at": Vector2.ZERO})
	return talk


func _day() -> void:
	Trust.new_day(_flags)
	Tale.before_dawn(_flags)
	Heart.new_day(_flags)


func _ids(talk: Talk) -> Array:
	return talk.choices().map(func(c: Dictionary) -> String: return str(c["id"]))


func _on(id: String, key: String) -> bool:
	return _flags.has(StringName("heart/tale/%s/%s" % [id, key]))


func _hour_for(scene: Dictionary) -> float:
	for h: float in HOURS:
		if Tale.in_hours(scene, h):
			return h
	return -1.0


## Goes through an open scene, taking the way whose `to` is in `want` when there is one, else the first.
func _walk_through(talk: Talk, want: Array) -> void:
	var tale: Story = talk.heart.tale
	if _ids(talk).has("tale"):
		talk.choose("tale")
	var guard: int = 0
	while _ids(talk).has("tale:0") and guard < 20:
		guard += 1
		var ways: Array = (tale.get(&"_step") as Dictionary).get("choices", [])
		var pick: int = 0
		for i: int in ways.size():
			if want.has(ways[i]["to"]):
				pick = i
		talk.choose("tale:%d" % pick)
	assert_true(guard < 20, "a scene comes to its end")


## Courts her by talk alone, day by day, until her tale has ended or sixty days have gone.
func _court(id: String, want: Array, until: int = 99) -> int:
	var days: int = 0
	while days < 60 and Tale.running(_flags, id) and Tale.told(_flags, id) < until:
		_day()
		days += 1
		var scene: Dictionary = Tale.coming(_flags, id)
		if scene.has("goal"):
			var at: Array = scene["goal"]["at"]
			if TaleLife.reaches(_flags, id, Vector2(float(at[0]), float(at[1])), _hour_for(scene["goal"])):
				_flags.set_flag(StringName("heart/tale/%s/g/%d" % [id, int(scene["n"])]))
		var talk: Talk = _talk(id, _hour_for(scene))
		talk.begin()
		if _ids(talk).has("tale_tell"):
			talk.choose("tale_tell")
		_walk_through(talk, want)
		if Tale.ending(_flags, id) != "":
			break
		talk = _talk(id, _hour_for(scene))
		talk.begin()
		if _ids(talk).has("tale"):
			_walk_through(talk, want)
		for what: String in ["compliment", "flirt", "walk", "hand", "hug"]:
			if Heart.level(_flags, id) >= int(Heart.ASK.get(what, 0)) and Tale.allows(_flags, id, what):
				talk = _talk(id, _hour_for(scene))
				talk.begin()
				talk.choose("heart")
				talk.choose(what)
	return days


func _strings(value: Variant, out: Array[String]) -> void:
	if value is String:
		out.append(value)
	elif value is Array:
		for v: Variant in value:
			_strings(v, out)
	elif value is Dictionary:
		for k: Variant in value:
			if k != "_comment":
				_strings(value[k], out)


func test_every_step_leads_somewhere() -> void:
	setup()
	for id: String in Tale.IDS:
		assert_true(Tale.has(id), "%s has her story" % id)
		var scenes: Array = Tale.scenes(id)
		assert_true(scenes.size() >= 8 and scenes.size() <= 10, "%s: 8 to 10 scenes (%d)" % [id, scenes.size()])
		var level: int = 0
		var ends: Dictionary = {}
		for i: int in scenes.size():
			var scene: Dictionary = scenes[i]
			var here: String = "%s %d" % [id, i + 1]
			assert_eq(int(scene["n"]), i + 1, here + " is numbered in order")
			assert_true(int(scene["level"]) >= level, here + " asks no less than the one before")
			level = int(scene["level"])
			for key: String in ["title", "hail", "ask", "wait"]:
				assert_true(str(scene.get(key, "")) != "", "%s has its %s" % [here, key])
			assert_true(_hour_for(scene) >= 0.0, here + " has an hour")
			var steps: Dictionary = scene["steps"]
			var seen: Dictionary = {"start": true}
			var todo: Array = ["start"]
			while not todo.is_empty():
				var step: Dictionary = steps.get(todo.pop_back(), {})
				assert_true(str(step.get("say", "")) != "", here + ": every way leads to words")
				var next: Array = (step.get("choices", []) as Array).map(func(c: Dictionary) -> String: return str(c["to"]))
				assert_true(next.size() <= 4, here + ": four answers at most")
				for way: Array in step.get("or", []):
					next.append(str(way[1]))
				for to: String in next:
					if not seen.has(to):
						seen[to] = true
						todo.append(to)
				if step.has("gives"):
					assert_true(not _inv.definition(StringName(str(step["gives"]))).is_empty(), "%s gives a real thing (%s)" % [here, step["gives"]])
				if step.has("embrace"):
					assert_true(["hand", "hug", "kiss"].has(step["embrace"]) and int(scene["level"]) >= int(Heart.ASK[step["embrace"]]), here + ": no nearer than she is fond")
				if step.has("end"):
					ends[step["end"]] = true
					assert_eq(i, scenes.size() - 1, here + ": it ends at the end")
			assert_eq(seen.size(), steps.size(), here + ": no step is out of reach")
		assert_eq(ends.size(), 2, "%s: together, or parted" % id)
	teardown()


func test_every_line_may_be_said_aloud() -> void:
	setup()
	var clean := Open.new()
	var early := RegEx.create_from_string("\\b(i was|i am|you are|you were|she was|she is|aged|at) (only |just |barely )?(\\d|1\\d|2[0-5]|ten|eleven|twelve|(thir|four|fif|six|seven|eigh|nine)teen|twenty(-(one|two|three|four|five))?)\\b(?![- ](paces|hours|days|names|chimneys|minutes|inches))")
	var lines: Array[String] = []
	for id: String in Tale.IDS:
		_strings(Tale.book(id), lines)
	for item: String in ["heart_ring_morrow", "heart_tale_pot", "heart_tale_thread", "heart_tale_spur"]:
		lines.append(str((Heart.data()["items"] as Dictionary)[item]["lore"]))
	var text: String = FileAccess.get_file_as_string(ROSTER)
	for row: String in text.split("\n", false):
		if row.contains(": ") and not row.begins_with("#"):
			lines.append(row.get_slice(" {", 0).split(": ", true, 1)[1])
	assert_true(lines.size() > 400, "there is a good deal to read (%d)" % lines.size())
	for line: String in lines:
		assert_true(line.length() <= LONGEST_LINE, "fits the panel: " + line.left(50))
		for word: String in clean._words(line):
			assert_false(Open.BANNED.has(word), "'%s' has no place in: %s" % [word, line.left(60)])
		assert_null(early.search(line.to_lower()), "nobody is said to have been under 26: " + line.left(60))
	teardown()


func test_the_six_are_in_the_roster_and_grown() -> void:
	setup()
	var text: String = FileAccess.get_file_as_string(ROSTER)
	for id: String in ["aurora", "diya", "riya", "sophie", "maya", "elara"]:
		assert_true(text.contains("\n%s | " % id), id + " has her entry")
		var at: int = text.find("  ", text.find("%s " % id))
		assert_true(at > 0, id + " has her look")
	var age := RegEx.create_from_string("(?:hourglass|round|tall|slim)\\s+(\\d\\d)")
	var ages: Array[RegExMatch] = age.search_all(text)
	assert_eq(ages.size(), 6, "six ages are written")
	for m: RegExMatch in ages:
		assert_true(int(m.get_string(1)) >= 26 and int(m.get_string(1)) <= 34, "26 to 34 (%s)" % m.get_string(1))
	teardown()


func test_each_ending_can_be_reached_by_talk() -> void:
	var ways: Dictionary = {
		"aurora": [[["keep", "kept"], "together", "bound_by_choice", "heart_ring_amber"], [["free", "turn", "stayed"], "together", "unbound", "heart_ring_amber"], [["part", "parted"], "parted", "unbound", "heart_tale_pot"]],
		"diya": [[["give", "give2", "cured"], "together", "cured", "heart_ring_reed"], [["keep", "kept"], "together", "sign", "heart_ring_reed"], [["part", "both", "parted"], "parted", "sign", "heart_tale_thread"]],
		"riya": [[["lay", "laid"], "together", "laid_down", "heart_ring_morrow"], [["both", "met"], "together", "open_bridge", "heart_ring_morrow"], [["part", "parted"], "parted", "kept_oath", "heart_tale_spur"]]}
	for id: String in ways:
		for way: Array in ways[id]:
			setup()
			var days: int = _court(id, way[0])
			assert_eq(Tale.ending(_flags, id), way[1], "%s, %s: so it ends (after %d days, scene %d, level %d)" % [id, way[2], days, Tale.told(_flags, id), Heart.level(_flags, id)])
			assert_true(_on(id, "c/" + str(way[2])), "%s: %s is remembered" % [id, way[2]])
			assert_true(_inv.count(StringName(way[3])) > 0, "%s: %s stays with the player" % [id, way[3]])
			if way[1] == "parted":
				assert_eq(Heart.level(_flags, id), Heart.FRIEND, id + ": friends")
				assert_true(not Tale.allows(_flags, id, "kiss") and Tale.allows(_flags, id, "story"), id + ": words, and no more")
				assert_false(_flags.has(StringName("wooed/" + id)), id + ": and nobody is jealous")
			else:
				assert_true(Heart.level(_flags, id) >= Heart.BELOVED, id + ": beloved")
			teardown()


func test_another_time_costs_nothing() -> void:
	for id: String in Tale.IDS:
		setup()
		var talk: Talk = _talk(id, _hour_for(Tale.coming(_flags, id)))
		talk.begin() # the meeting itself
		talk = _talk(id, _hour_for(Tale.coming(_flags, id)))
		talk.begin()
		assert_true(_ids(talk).has("tale") and _ids(talk).has("tale_no"), id + " begins, and may be put off")
		var before: String = JSON.stringify(_flags.all_flags())
		assert_true(str(talk.choose("tale_no")["line"]) != "", id + " takes it kindly")
		assert_eq(JSON.stringify(_flags.all_flags()), before, id + ": and nothing is written")
		talk = _talk(id, _hour_for(Tale.coming(_flags, id)))
		talk.begin()
		assert_true(_ids(talk).has("tale"), id + ": it is offered again")
		teardown()


func test_no_scene_goes_on_with_a_child_near() -> void:
	setup()
	var talk: Talk = _talk("aurora", 12.0)
	talk.begin()
	talk = _talk("aurora", 12.0)
	talk.begin()
	Heart.child_near = true
	assert_false(_ids(talk).has("tale"), "nothing is begun")
	talk.choose("tale")
	assert_eq(Tale.told(_flags, "aurora"), 0, "and nothing told")
	teardown()


func test_she_who_forgets_is_never_taken_at_her_word_of_yesterday() -> void:
	setup()
	_court("diya", [], 6)
	assert_true(Tale.told(_flags, "diya") == 6 and Tale.has_sign(_flags, "diya"), "she has left herself a sign")
	Heart.set_level(_flags, "diya", Heart.BELOVED)
	_day()
	for what: String in ["hand", "hug", "kiss", "flirt", "walk", "evening", "home"]:
		assert_false(Tale.allows(_flags, "diya", what), "a new morning, and nobody has told her: no " + what)
	Story.decides = 0
	var talk: Talk = _talk("diya", 9.0)
	talk.begin()
	assert_eq(_ids(talk), ["tale_tell", "tale_no"], "she may be told, or only wished good day")
	talk.choose("tale_tell")
	assert_true(Tale.allows(_flags, "diya", "hand") and not Tale.allows(_flags, "diya", "hug") and not Tale.allows(_flags, "diya", "kiss"), "told, and not chosen: a hand at most")
	assert_eq(Tale.told(_flags, "diya"), 6, "and her story waits for a day she has chosen")
	assert_true(Tale.ready(_flags, "diya", Heart.BELOVED, 9.0).is_empty(), "all that day")
	talk = _talk("diya", 9.0)
	talk.begin()
	talk.choose("heart")
	talk.choose("h_near")
	var said: Dictionary = talk.choose("kiss")
	assert_true(str(said["line"]) != "" and not JSON.stringify(said.get("does", [])).contains("embrace"), "asked for a kiss she says no, kindly")
	_day()
	Story.decides = 1
	talk = _talk("diya", 14.0)
	talk.begin()
	talk.choose("tale_tell")
	assert_true(Tale.allows(_flags, "diya", "kiss"), "a day she has chosen with her own hand")
	for what: String in ["evening", "home"]:
		assert_false(Tale.allows(_flags, "diya", what), "but never, while the curse holds, " + what)
	_day()
	assert_false(Tale.allows(_flags, "diya", "kiss"), "and the dawn takes that too")
	teardown()


func test_in_the_open_she_who_forgets_is_asked_for_nothing_either() -> void:
	setup()
	_court("diya", [], 6)
	Heart.set_level(_flags, "diya", Heart.BELOVED)
	_day()
	var facts: Dictionary = {"level": Heart.BELOVED, "playing": true, "child": INF, "foe": INF, "health": 1.0, "hers": 1.0, "public": true, "since": 900.0, "rain": 0.0}
	for day: Array in [["", false], ["hday/told/diya", false], ["hday/chosen/diya", true]]: # not told, told, chosen
		if day[0] != "":
			_flags.set_flag(StringName(day[0]))
		facts["allowed"] = Tale.allows(_flags, "diya", "kiss") # what HeartOpen asks HeartLife before prompt, offer and answer
		assert_eq(Rules.why_not(facts) == "", day[1], "the key beside her, after '%s'" % day[0])
		assert_eq(Rules.why_no_offer(facts) == "", day[1], "her own offer, after '%s'" % day[0])
	for what: String in ["evening", "our_home"]:
		var talk: Talk = _talk("diya", 20.0)
		talk.begin()
		for page: String in ["heart", "h_us", "h_home"]:
			talk.choose(page)
		var said: Dictionary = talk.choose(what)
		assert_true(str(said["line"]) != "" and (said["does"] as Array).is_empty(), "even on a chosen day, %s is a kind no" % what)
	assert_eq(Heart.partner(_flags), "", "and no home is made while the curse holds")
	teardown()


func test_she_who_forgets_does_not_cool_nor_hold_a_grudge() -> void:
	setup()
	_court("diya", [], 5)
	var level: int = Heart.level(_flags, "diya")
	_flags.set_flag(&"heart/rival/diya/wren")
	for i: int in 9:
		_day()
	assert_eq(Heart.level(_flags, "diya"), level, "she cannot know that she was left alone")
	assert_eq(_flags.count_with_prefix("heart/rival/diya/"), 0, "nor whom the player was seen with")
	teardown()


func test_the_bond_is_felt_until_it_is_undone() -> void:
	setup()
	assert_false(TaleLife.bound(_flags, "aurora"), "not before they have seen their palms")
	_court("aurora", ["free", "turn", "stayed"], 2)
	assert_true(TaleLife.bound(_flags, "aurora"), "then it is there")
	_court("aurora", ["free", "turn", "stayed"])
	assert_true(Tale.ending(_flags, "aurora") == "together" and not TaleLife.bound(_flags, "aurora"), "free, and still together")
	teardown()


func test_the_errands_can_be_done() -> void:
	setup()
	var hf := Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	for id: String in Tale.IDS:
		var errands: int = 0
		for scene: Dictionary in Tale.scenes(id):
			var goal: Dictionary = scene.get("goal", {})
			if goal.is_empty():
				continue
			errands += 1
			var at := Vector2(float(goal["at"][0]), float(goal["at"][1]))
			var stand: bool = false
			for i: int in 24:
				var p: Vector2 = at + Vector2.from_angle(TAU * i / 24.0) * float(goal["r"]) * 0.8
				stand = stand or not (hf.is_underwater(p.x, p.y) or hf.in_river(p.x, p.y, 1.0) or hf.slope_at(p.x, p.y) > 30.0)
			assert_true(stand, "%s %d: there is dry ground to do it from" % [id, int(scene["n"])])
			assert_true(str(goal["note"]).length() > 20, "and it is noticed")
		assert_true(errands >= 1, id + " sends the player somewhere")
	teardown()
