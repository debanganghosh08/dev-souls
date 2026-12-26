extends "res://tests/test_case.gd"
## W29: Riya's second scene may be fought. Nobody can die of it, only the player's own blade counts, each way it can go
## has its own words and is heard of again, putting it off writes nothing, and the scene can still be told instead.

const Women := preload("res://scripts/systems/people/women.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Acts := preload("res://scripts/systems/romance/heart_acts.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Bout := preload("res://scripts/systems/romance/bout_life.gd")
const Duellist := preload("res://scripts/systems/romance/duellist.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")

class FakePlayer:
	extends Node3D
	var max_health: float = 100.0
	var health: float = 100.0

	func health_fraction() -> float:
		return health / max_health

	func take_damage(amount: float, _from: Node) -> float:
		health -= amount
		return amount

var _flags: Node


func setup() -> void:
	teardown()
	_flags = FlagsScript.new()
	Heart.child_near = false
	for flag: String in ["met/riya", "heart/tale/riya/1"]:
		_flags.set_flag(StringName(flag))


func teardown() -> void:
	if _flags != null and is_instance_valid(_flags):
		_flags.free()
	_flags = null


func _scene() -> Dictionary:
	return Tale.scenes("riya")[1]


func _talk() -> Talk:
	var talk := Talk.new()
	talk.setup("riya", Women.of("riya"), _flags, null, {"hour": 19.0, "rain": 0.0, "places": {}, "at": Vector2.ZERO})
	return talk


func _ids(talk: Talk) -> Array:
	return talk.choices().map(func(c: Dictionary) -> String: return str(c["id"]))


func _her() -> Duellist:
	var her := Duellist.new()
	her.ready_for("riya", _scene()["bout"]["foe"], Women.of("riya")["look"])
	return her


func test_nobody_can_die_of_it() -> void:
	setup()
	var her: Duellist = _her()
	var you := FakePlayer.new()
	you.add_to_group(&"player")
	var fell: Array[int] = [0]
	her.died.connect(func(_from: Node) -> void: fell[0] += 1)
	assert_eq(her.take_damage(30.0, null), 0.0, "a stray arrow is not a blow")
	var other := Node3D.new()
	assert_eq(her.take_damage(30.0, other), 0.0, "nor is a companion's")
	for i: int in 200:
		her.take_damage(25.0, you)
	assert_true(her.has_yielded() and not her.is_dead() and fell[0] == 0, "she yields at the last of it, and does not fall")
	assert_eq(her.take_damage(25.0, you), 0.0, "and is not struck again")
	her.position = Vector3(0.0, 0.0, 1.0)
	you.position = Vector3.ZERO
	for i: int in 60:
		for id: String in ["cut", "high", "lunge"]:
			her.brain.force_move(id)
			her.strike_at(you)
	assert_true(you.health >= 1.0 and you.health < 3.0, "nor can she end the player (%.1f)" % you.health)
	var told: Array = (_scene()["bout"]["foe"]["moves"] as Array).filter(func(m: Dictionary) -> bool: return m["id"] == "lunge")
	assert_eq(her.brain.move.damage, float(told[0]["damage"]), "her blows are as heavy as they were")
	assert_true(her.get(&"_drop_loot") == false and her.has_meta(&"bout"), "no loot, and no business of a companion")
	for node: Node in [her, you, other]:
		node.free()
	teardown()


func test_how_it_is_judged() -> void:
	for row: Array in [[-1.0, -1.0, 50.0, ""], [0.2, -1.0, 50.0, ""], [1.0, -1.0, 50.0, "won"], [-1.0, 1.0, 50.0, "lost"], [0.5, 0.1, 50.0, "drawn"], [-1.0, -1.0, 0.0, "drawn"], [0.2, -1.0, -1.0, ""]]:
		assert_eq(Bout.verdict(row[0], row[1], row[2]), row[3], str(row))


func test_it_is_offered_beside_the_telling_and_writes_nothing_by_itself() -> void:
	setup()
	var talk: Talk = _talk()
	talk.begin()
	talk.choose("tale")
	assert_eq(_ids(talk), ["tale:3", "tale:0", "tale:1", "tale:2"], "the bout first, and the three old ways as they were")
	var before: String = JSON.stringify(_flags.all_flags())
	var said: Dictionary = talk.choose("tale:3")
	assert_true(JSON.stringify(said["does"]).contains("bout") and bool(said.get("closes", said.get("done", true))), "the talk ends and the bout begins")
	assert_eq(JSON.stringify(_flags.all_flags()), before, "nothing is written until it is over")
	assert_true(Acts.apply(null, null, {"bout": "riya"}).has("note"), "with no world to fight in, nothing breaks")
	talk = _talk()
	talk.begin()
	assert_true(_ids(talk).has("tale"), "put off, it is offered again")
	teardown()


func test_each_way_it_goes_has_its_own_words() -> void:
	var said: Dictionary = {}
	for how: String in ["won", "lost", "drawn"]:
		setup()
		_flags.set_flag(StringName("heart/tale/riya/c/bout_" + how))
		var talk: Talk = _talk()
		var line: String = str(talk.begin()["line"])
		assert_eq(line, str(_scene()["steps"][how]["say"]), how + ": the talk goes on from there")
		said[line] = true
		for guard: int in 8:
			if _ids(talk).has("tale:0"):
				talk.choose("tale:0")
		assert_eq(Tale.told(_flags, "riya"), 2, how + ": and comes to the fox all the same")
		assert_true(Tale.hail_of(_flags, "riya", Tale.scenes("riya")[5]) != str(Tale.scenes("riya")[5]["hail"]), how + ": she speaks of it again")
		teardown()
	assert_eq(said.size(), 3, "three endings, three lines")


func test_the_ring_is_good_ground_and_her_lines_are_there() -> void:
	var bout: Dictionary = _scene()["bout"]
	var hf := Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	for i: int in 24:
		for far: float in [3.0, 8.0]:
			var p: Vector2 = Vector2(float(bout["at"][0]), float(bout["at"][1])) + Vector2.from_angle(TAU * i / 24.0) * far
			assert_false(hf.is_underwater(p.x, p.y), "dry at %s" % p)
	for key: String in ["begin", "first", "low", "leave", "off", "foe", "busy", "won", "lost", "drawn"]:
		assert_true(str(bout["lines"].get(key, "")) != "", "she has a word for " + key)
	var clips: Array = (bout["foe"]["moves"] as Array).map(func(m: Dictionary) -> String: return str(m["clip"]))
	for clip: String in clips:
		assert_false(EnemyTable.clip(clip).is_empty(), clip + " is a blow the figures know")
