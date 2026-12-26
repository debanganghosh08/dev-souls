extends "res://tests/test_case.gd"
## W33: the women of the Vale are drawn to the player. Every one of them has a way to be won and the shares hold in every
## village; what a hard woman asks for can be done; a no costs nothing; nothing happens with a child or an enemy near, asleep
## or in swimwear; the couples are left out; the lines are clean; and the dances stay upright, smooth and on their feet.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Book := preload("res://scripts/systems/romance/drawn_book.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const InventoryScript := preload("res://scripts/autoloads/inventory.gd")
const W27 := preload("res://tests/test_w27_open.gd")
const LONGEST_BARK := 120
## Of a woman below the neck nothing is said, and nothing coarse of anybody.
const NOT_HERS: Array[String] = ["hips", "waist", "legs", "curves", "bottom", "rear", "chest", "belly", "figure", "twerk", "grind", "lap", "naughty", "wench", "slut", "whore", "damn", "arse"]

var _flags: Node
var _bag: Node


func setup() -> void:
	teardown()
	_flags = FlagsScript.new()
	_bag = InventoryScript.new()
	_bag.call(&"_load_definitions")


func teardown() -> void:
	for node: Node in [_flags, _bag]:
		if node != null and is_instance_valid(node):
			node.free()
	_flags = null
	_bag = null


func _facts(key: String = "", value: Variant = null) -> Dictionary:
	var f: Dictionary = {"level": 0, "playing": true, "child": INF, "foe": INF, "health": 1.0, "hers": 1.0, "since": 400.0, "rain": 0.0}
	if key != "":
		f[key] = value
	return f


func _of(ease: String) -> Array:
	return Women.all().keys().filter(func(id: String) -> bool: return Book.ease_of(id) == ease)


func _texts(value: Variant, out: Array[String]) -> void:
	if value is String:
		out.append(value)
	elif value is Array:
		for one: Variant in value:
			_texts(one, out)
	elif value is Dictionary:
		for key: Variant in value:
			if str(key) != "flag":
				_texts(value[key], out)


func _spoken() -> Array[String]:
	var out: Array[String] = []
	for part: String in ["barks", "gossip", "deeds", "ask", "dares", "playful", "hard", "terms", "dance", "prompt"]:
		_texts(Book.data()[part], out)
	return out


func _name(item: String) -> String:
	return item.replace("_", " ")


# --- who

func test_everybody_has_one_way_and_nobody_else() -> void:
	var ease: Dictionary = Book.data()["ease"]
	assert_eq(ease.size(), Women.all().size(), "one for each woman of the roster")
	for id: String in Women.all():
		assert_true([Book.SMITTEN, Book.PLAYFUL, Book.HARD].has(Book.ease_of(id)), id + " has an ease")
	for id: String in ease:
		assert_true(Women.all().has(id), id + " is in the roster")
	assert_eq(Book.ease_of("elspeth_thatch") + Book.ease_of("corin"), "", "the couples are nobody's to win")
	for row: Dictionary in (EnemyTable.read("res://data/couples.json")["pairs"] as Dictionary).values():
		for one: Dictionary in row["two"]:
			assert_false(Women.all().values().any(func(w: Dictionary) -> bool: return str(w["name"]) == str(one["name"])), str(one["name"]) + " is in no list of ours")


func test_the_shares_hold_and_every_village_has_all_three() -> void:
	var all: float = float(Women.all().size())
	assert_true(absf(_of(Book.SMITTEN).size() / all - 0.40) < 0.03, "about two in five are smitten")
	assert_true(absf(_of(Book.PLAYFUL).size() / all - 0.35) < 0.03, "about a third are playful")
	assert_true(absf(_of(Book.HARD).size() / all - 0.25) < 0.03, "about a quarter are hard to win")
	var places: Dictionary = {}
	for id: String in Women.all():
		var place: String = str(Women.of(id)["place"])
		(places.get_or_add(place, []) as Array).append(Book.ease_of(id))
	for place: String in places:
		if (places[place] as Array).size() >= 4:
			for ease: String in [Book.SMITTEN, Book.PLAYFUL, Book.HARD]:
				assert_true((places[place] as Array).has(ease), "%s has somebody %s" % [place, ease])


func test_they_are_grown() -> void:
	for id: String in Women.all():
		var woman: Dictionary = Women.of(id)
		var look: Dictionary = woman["look"]
		assert_false(str(look.get("model", "")).contains("youth") or str(look.get("body", "")).contains("youth"), id + " is a grown woman's figure")
		assert_true(float(look.get("scale", 1.0)) >= 0.95, id + " has a grown woman's height")
		var age: int = int((Book.data()["age"] as Dictionary).get(id, 0))
		assert_true(age >= 25 and age == int(woman.get("age", age)), id + " is twenty-five or more, and says the same everywhere")


# --- being won

func test_from_stranger_to_kiss() -> void:
	for id: String in Women.all():
		setup()
		assert_eq(Book.next(_flags, id, 0), "talk", id + " begins with a word")
		for what: String in ["cheek", "dared", "told"]:
			Book.mark(_flags, what, id)
		assert_false(Book.willing(_flags, id), id + " kisses no stranger, whatever they have danced")
		setup()
		_flags.set_flag(StringName("met/" + id))
		Trust.set_level(_flags, id, 1)
		var want: String = {Book.SMITTEN: "cheek", Book.PLAYFUL: "dare", Book.HARD: "terms"}[Book.ease_of(id)]
		assert_eq(Book.next(_flags, id, 0), want, id + " in her own way")
		Book.did(_flags, want, id)
		assert_eq(Book.next(_flags, id, 0), "", id + " asks the same thing once a day")
		Book.mark(_flags, {"cheek": "cheek", "dare": "dared", "terms": "told"}[want], id)
		if Book.ease_of(id) != Book.HARD:
			assert_eq(Book.next(_flags, id, 0), "kiss", id + " offers a kiss soon after")
		else:
			assert_eq(Book.next(_flags, id, 0), "talk", id + " waits until it is done")
		assert_eq(Book.next(_flags, id, Heart.BELOVED), "", "a beloved is asked for by HeartOpen")


func test_what_a_hard_woman_asks_can_be_done() -> void:
	var ways: Dictionary = {}
	for id: String in _of(Book.HARD):
		setup()
		_flags.set_flag(StringName("met/" + id))
		var way: String = Book.way_of(id)
		ways[way] = int(ways.get(way, 0)) + 1
		var said: String = Book.terms(id, _name)
		assert_true(said.begins_with("No") or said.contains("not going to say yes"), id + " says no first: " + said)
		assert_false(said.contains("%"), id + " names the thing")
		if way == "tale":
			assert_true(Tale.has(id), id + " has a tale to walk through")
			Book.mark(_flags, "told", id)
			assert_false(Book.willing(_flags, id), "and nothing goes round it")
			continue
		Book.mark(_flags, "told", id)
		assert_false(Book.willing(_flags, id), id + " is not won by asking")
		match way:
			"gift":
				var liked: Array = Women.common()["likes"][str(Women.of(id)["trade"])]
				assert_true(liked.has(Book.gift_of(id)), id + " asks for what the talk offers first")
				assert_true(_bag.all_definitions().has(StringName(Book.gift_of(id))), "a real thing")
				assert_true(said.contains(_name(Book.gift_of(id))), "and says so")
				Book.gave(_flags, id, "torch")
				assert_false(Book.willing(_flags, id), "not anything will do")
				Book.gave(_flags, id, Book.gift_of(id))
			"favour":
				assert_true((Women.common()["favours"] as Dictionary).has(str(Women.of(id)["trade"])), id + " has an errand")
				_flags.set_flag(StringName("favour/%s/done" % id))
			"walk":
				Book.mark(_flags, "walked", id)
			"days":
				Trust.set_level(_flags, id, Book.DAYS)
			"deed":
				_flags.set_flag(&"boss_keel_down")
			_:
				assert_true(false, id + " has no way: " + way)
		assert_true(Book.willing(_flags, id), id + " is won by " + way)
	for way: String in ["gift", "favour", "walk", "days", "deed"]:
		assert_true(int(ways.get(way, 0)) >= 3, "at least three by " + way)
	assert_eq(int(ways["tale"]), 6, "and the six by their own tales")


func test_a_no_costs_nothing() -> void:
	var id: String = _of(Book.HARD).filter(func(who: String) -> bool: return Book.way_of(who) == "days")[0]
	_flags.set_flag(StringName("met/" + id))
	Heart.warm(_flags, id, 1)
	var talk: RefCounted = Talk.new()
	talk.setup(id, Women.of(id), _flags, _bag, {"hour": 12.0})
	talk.begin()
	talk.choose("heart")
	talk.choose("h_near")
	var said: Dictionary = talk.choose("kiss")
	assert_true((Book.data()["terms"]["days"] as Array).has(str(said["line"])), "she says no and what would change it: " + str(said["line"]))
	assert_eq(Heart.warmth(_flags, id), 1, "and is no cooler for having been asked")
	assert_eq(Heart.level(_flags, id), 0, "nor any further")
	Trust.set_level(_flags, id, Book.DAYS)
	var kiss: Dictionary = talk.choose("kiss")
	assert_true((kiss["does"] as Array).any(func(act: Dictionary) -> bool: return str(act.get("embrace", "")) == "kiss"), "once she trusts him she means yes")


func test_her_kiss_leaves_the_better_favour() -> void:
	var plain: Dictionary = Heart.data()["favours"]
	for id: String in Women.all():
		var gift: Dictionary = Heart.favour(id)
		var was: Dictionary = plain[gift["id"]]
		assert_eq(gift["effects"] != was["effects"], Book.ease_of(id) == Book.HARD, id + (" gives more" if Book.ease_of(id) == Book.HARD else " gives the plain one"))
		assert_eq((gift["effects"] as Dictionary).keys(), (was["effects"] as Dictionary).keys(), "of the same kind")


# --- the limits

func test_the_limits() -> void:
	assert_eq(Book.why_not(_facts()), "", "a stranger may be asked, by her own ease")
	assert_eq(Book.why_no_visit(_facts()), "", "and she may walk up")
	for row: Array in [["child", 13.9, "child"], ["foe", 29.0, "foe"], ["riding", true, "riding"], ["swimming", true, "riding"], ["health", 0.2, "hurt"],
			["asleep", true, "asleep"], ["swimwear", true, "swimwear"], ["allowed", false, "tale"], ["playing", false, "busy"]]:
		assert_eq(Book.why_not(_facts(row[0], row[1])), row[2], "not with " + str(row[0]))
		assert_eq(Book.why_no_visit(_facts(row[0], row[1])), row[2], "nor does she come")
	assert_eq(Book.why_no_visit(_facts("since", 10.0)), "soon", "there is a gap between two of them")
	assert_eq(Book.why_no_visit(_facts("hurt_by", true)), "rival", "who has something to say first says it in a talk")
	assert_eq(Book.why_no_visit(_facts("rain", 0.9)), "rain", "nor in the rain")


func test_she_who_forgets_is_let_be() -> void:
	for n: int in [1, 2]:
		_flags.set_flag(StringName("heart/tale/diya/%d" % n))
	for what: String in ["cheek", "dance"]:
		assert_false(Tale.allows(_flags, "diya", what), "nothing of the kind on a morning she does not know him: " + what)


# --- the words

func test_the_lines_are_clean_and_many() -> void:
	var all: Array[String] = _spoken()
	assert_true(all.size() >= 200, "there are many (%d)" % all.size())
	var seen: Dictionary = {}
	for line: String in all:
		assert_false(seen.has(line), "said once only: " + line)
		seen[line] = true
		assert_true(line.length() <= W27.LONGEST_LINE, "fits the panel: " + line)
		var words: PackedStringArray = _words(line)
		for word: String in W27.BANNED + NOT_HERS:
			assert_false(words.has(word), "'%s' in: %s" % [word, line])
	for temper: String in Heart.TEMPERS:
		for band: String in ["stranger", "known", "fond", "loved"]:
			var some: Array = Book.data()["barks"][temper][band]
			assert_true(some.size() >= 4, "%s %s has a choice" % [temper, band])
			for line: String in some:
				assert_true(line.length() <= LONGEST_BARK, "short enough in passing: " + line)
		for key: String in ["come", "talk", "cheek", "kiss", "yes", "no", "silence"]:
			assert_true((Book.data()["ask"][temper][key] as Array).size() >= 2, "%s has words for %s" % [temper, key])


func _words(text: String) -> PackedStringArray:
	var clean: String = ""
	for c: String in text.to_lower():
		clean += c if (c >= "a" and c <= "z") else " "
	return clean.split(" ", false)


func test_no_line_twice_in_a_row() -> void:
	var last: String = ""
	for i: int in 300:
		var line: String = Book.bark(_flags, "ysolt", "bold", 0)
		assert_true(line != last and line != "", "another one each time")
		last = line


func test_they_talk_of_what_he_did() -> void:
	assert_eq(Book.deed(_flags), "", "nothing yet")
	for i: int in 40:
		assert_true(Book.gossip(_flags).size() == 2 or i > 11, "two speak")
	_flags.set_flag(&"favour/ysolt/asked")
	assert_eq(Book.deed(_flags), "", "an errand counts when it is done")
	for flag: String in ["boss_unlaid_down", "boss_keel_down", "boss_weaver_down", "saved/neve", "favour/ysolt/done"]:
		setup()
		_flags.set_flag(StringName(flag))
		assert_true(Book.deed(_flags) != "", "they know of " + flag)


func test_the_reason_is_told_and_takes_no_will() -> void:
	var pieces: Dictionary = Heart.lore()["pieces"]
	var ours: Array = ["why_they_look_up", "what_it_does_not_do", "cold_and_warm", "the_ones_who_do_not", "the_nine_were_looked_at", "song_of_the_lane"]
	for key: String in ours:
		assert_true(pieces.has(key), key + " is told")
	assert_eq(str(pieces["song_of_the_lane"]["kind"]), "song", "one of them is sung")
	assert_true(str(pieces["what_it_does_not_do"]["body"]).contains("I did by myself"), "a woman says so herself")
	var lore: Dictionary = EnemyTable.read("res://data/lore.json")
	for key: String in ["drawn_step_note", "drawn_washing_note"]:
		assert_true(lore.has(key), "a note to find: " + key)


# --- who dances

func test_the_dancers_are_spread() -> void:
	var dancers: Dictionary = Book.data()["dancers"]
	assert_true(dancers.size() >= 12 and dancers.size() <= 16, "twelve to sixteen")
	var places: Dictionary = {}
	var kinds: Dictionary = {}
	for id: String in dancers:
		assert_true(Women.all().has(id), id + " is in the roster")
		places[Women.of(id)["place"]] = true
		kinds[dancers[id]["dance"]] = true
		var hours: Array = dancers[id]["hours"]
		assert_eq(hours.size(), 2, id + " has her hours")
		assert_true(range(0, 24).any(func(h: int) -> bool: return Women.in_span(float(h), float(hours[0]), float(hours[1])) and not Women.asleep(Women.of(id), float(h))), id + " is awake for them")
	assert_true(places.size() >= 9, "in many places")
	assert_true(kinds.size() >= 3, "and not all the same dance")


# --- the dances, as curves

const DanceBook := preload("res://scripts/systems/romance/dance_book.gd")
const DanceFeet := preload("res://scripts/systems/romance/dance_feet.gd")
const DARE := preload("res://scripts/systems/romance/dare.gd")
const STEP := 0.05


func _flat(p: Dictionary) -> Array[float]:
	var out: Array[float] = []
	for key: String in p:
		if key == "beckon": # the flick of a wrist, about once in a second
			out.append(float(p[key]) * 0.5)
		elif p[key] is Vector3:
			for i: int in 3:
				out.append((p[key] as Vector3)[i])
		else:
			out.append(float(p[key]))
	return out


func test_every_dance_is_smooth_upright_and_goes_round() -> void:
	for dance: String in DanceBook.SPECS:
		var beats: float = float(DanceBook.SPECS[dance]["beats"])
		assert_true(DanceBook.length(dance) >= 5.0, dance + " is no twitch")
		var last: Array[float] = _flat(DanceBook.pose(dance, 0.0))
		var end: Array[float] = _flat(DanceBook.pose(dance, beats - 0.0001))
		for i: int in last.size():
			assert_true(absf(last[i] - end[i]) < 0.01, "%s ends as it began (%d)" % [dance, i])
		var b: float = 0.0
		while b < beats:
			var p: Dictionary = DanceBook.pose(dance, b)
			var now: Array[float] = _flat(p)
			for i: int in now.size():
				assert_true(absf(now[i] - last[i]) < 0.09, "%s snaps at beat %.2f (%d): %.3f" % [dance, b, i, now[i] - last[i]])
			last = now
			assert_true((p["hips"] as Vector3).y >= -DanceBook.LOW, "%s does not crouch at %.2f" % [dance, b])
			assert_true(absf((p["hips"] as Vector3).x) <= 0.07, "nor throw the hips about")
			assert_true(float(p["lean"]) <= DanceBook.BOW and float(p["lean"]) >= -0.12, "%s stands upright at %.2f" % [dance, b])
			for hand: String in ["right", "left"]:
				assert_true((p[hand] as Vector3).length() <= DanceBook.REACH + 0.001, "an arm is no longer than it is")
			b += STEP
		if DanceBook.TURNS.has(dance):
			var turned: float = wrapf(DanceBook.turn(dance, beats) - DanceBook.turn(dance, 0.0), -PI, PI)
			assert_true(absf(turned) < 0.001, dance + " faces him again")
			for i: int in int(beats / STEP):
				assert_true(absf(DanceBook.turn(dance, (i + 1) * STEP) - DanceBook.turn(dance, i * STEP)) < 0.10, dance + " does not spin like a top")


func test_the_three_dances_look_different() -> void:
	assert_true(DanceBook.NAMES.size() >= 3, "three at least")
	for id: String in Book.data()["dancers"]:
		assert_true(DanceBook.NAMES.has(str(Book.dancer(id)["dance"])), id + " knows her dance")
	for one: String in DanceBook.NAMES:
		for two: String in DanceBook.NAMES:
			if one >= two:
				continue
			var apart: float = 0.0
			for i: int in 160:
				var a: Dictionary = DanceBook.pose(one, i * 0.1)
				var b: Dictionary = DanceBook.pose(two, i * 0.1)
				apart += ((a["right"] as Vector3).distance_to(b["right"]) + (a["left"] as Vector3).distance_to(b["left"])) / 320.0
			assert_true(apart > 0.3, "%s and %s: %.2f" % [one, two, apart])


func test_the_feet_stand_where_they_were_set() -> void:
	for dance: String in DanceBook.NAMES:
		var feet: RefCounted = DanceFeet.new()
		var beat_sec: float = float(DanceBook.SPECS[dance]["beat"])
		feet.lift = float(DanceBook.SPECS[dance]["lift"])
		var z: float = 0.0
		var last: Array[Transform3D] = []
		var slid: float = 0.0
		var high: float = 0.0
		for i: int in 900:
			var beat: float = i / 60.0 / beat_sec
			z -= float(DanceBook.SPECS[dance]["pace"]) / 60.0
			var here := Transform3D(Basis(Vector3.UP, DanceBook.turn(dance, beat)), Vector3(0.0, 0.0, z))
			var then := Transform3D(Basis(Vector3.UP, DanceBook.turn(dance, beat + 0.45)), Vector3(0.0, 0.0, z - float(DanceBook.SPECS[dance]["pace"]) * beat_sec * 0.5))
			var now: Array[Transform3D] = feet.step(beat, here, then)
			var air: int = posmod(floori(beat), 2) if fposmod(beat, 1.0) < DanceFeet.AIR else -1
			for k: int in 2:
				high = maxf(high, now[k].origin.y)
				if not last.is_empty():
					assert_true(now[k].origin.distance_to(last[k].origin) < 0.045, "%s: no foot jumps (%.3f)" % [dance, now[k].origin.distance_to(last[k].origin)])
					if k != air and k != posmod(floori(beat - 1.0 / 60.0 / beat_sec), 2):
						slid = maxf(slid, now[k].origin.distance_to(last[k].origin))
				assert_true(now[k].origin.distance_to(here.origin) < 0.40, dance + ": she stands over her feet")
			last = now
		assert_true(slid < 0.0005, "%s: a foot that stands stands (%.4f)" % [dance, slid])
		assert_true(high > 0.02 and high < 0.09, dance + " lifts them, a little")


func test_a_dare_is_won_and_lost() -> void:
	for kind: String in ["still", "jump", "round", "back"]:
		for well: bool in [true, false]:
			var at := Vector3(0.0, 0.0, 1.3) # she is ahead of him, at nought
			var dare: RefCounted = DARE.new(kind, at, Vector3.ZERO)
			var how: String = ""
			for i: int in 1600:
				var faces := Vector3.FORWARD
				if well and kind == "jump" and i % 60 == 10:
					dare.hop()
				if well and kind == "round":
					at = Vector3(sin(i * 0.01), 0.0, cos(i * 0.01)) * 1.3
				if kind == "back" and (well or i < 120):
					faces = Vector3.BACK
				if not well and kind == "still":
					at.x = 0.5 if i > 100 else 0.0
				how = dare.step(1.0 / 60.0, at, Vector3.ZERO, faces)
				if how != "":
					break
			assert_eq(how, "won" if well else "lost", "%s, %s" % [kind, "done" if well else "not done"])
