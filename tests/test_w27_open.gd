extends "res://tests/test_case.gd"
## W27-A: love in the open keeps its Limits in code. Nothing is offered with a child within 14 m, an enemy within
## 30 m, on horseback, hurt, asleep or in swimwear; a kind no writes nothing down; the rewards are those of a talk,
## once a day; every place of the heart is dry, level, reachable and away from every enemy's post; the couples are
## grown, are nobody the player may court, and no line has a word in it that does not belong.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const Places := preload("res://scripts/systems/romance/heart_places.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const HeartOpen := preload("res://scripts/systems/romance/heart_open.gd")
const Couples := preload("res://scripts/systems/romance/couples.gd")
const Couple := preload("res://scripts/systems/romance/couple.gd")
const Embrace := preload("res://scripts/systems/romance/embrace.gd")
const Poses := preload("res://scripts/systems/romance/poses.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const LONGEST_LINE := 230
const BANNED: Array[String] = ["child", "children", "kid", "kids", "baby", "babe", "infant", "girl", "boy", "lad", "lass", "daughter", "son",
		"naked", "nude", "bare", "undress", "undressed", "strip", "bed", "bedded", "sheets", "breast", "breasts", "bosom", "thigh", "thighs",
		"lust", "sex", "sexy", "moan", "flesh", "loins", "virgin", "seduce", "ravish", "nipple", "groin", "buttock", "caress", "mount", "passion",
		"student", "students", "school", "pupil", "campus", "college", "teen", "young", "youth"]

var _flags: Node


func setup() -> void:
	teardown()
	_flags = FlagsScript.new()


func teardown() -> void:
	if _flags != null and is_instance_valid(_flags):
		_flags.free()
	_flags = null


func _words(text: String) -> PackedStringArray:
	var clean: String = ""
	for c: String in text.to_lower():
		clean += c if (c >= "a" and c <= "z") else " "
	return clean.split(" ", false)


func _good() -> Dictionary:
	return {"level": Heart.BELOVED, "playing": true, "child": INF, "foe": INF, "health": 1.0, "hers": 1.0, "public": true, "since": 400.0, "rain": 0.0}


func _but(key: String, value: Variant) -> Dictionary:
	var f: Dictionary = _good()
	f[key] = value
	return f


func _posts() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for file: String in ["vale", "vale_beasts"]:
		for e: Dictionary in EnemyTable.read("res://data/spawns/%s.json" % file).get("enemies", []):
			out.append(Vector2(float(e["x"]), float(e["z"])))
	return out


func _to_foe(posts: Array[Vector2], at: Vector2) -> float:
	var least: float = INF
	for p: Vector2 in posts:
		least = minf(least, p.distance_to(at))
	return least


func _lines() -> Array[String]:
	var out: Array[String] = []
	for key: String in Places.spots():
		out.append(str(Places.spot(key)["name"]))
		for l: String in Places.spot(key)["lines"]:
			out.append(l)
	for part: String in ["village", "plain"]:
		for key: String in World.data()[part]:
			for l: String in World.data()[part][key]:
				out.append(l)
	for temper: String in World.data()["lines"]:
		for key: String in World.data()["lines"][temper]:
			for l: String in World.data()["lines"][temper][key]:
				out.append(l)
	for key: String in World.data()["prompts"]:
		out.append(str(World.data()["prompts"][key]))
	for key: String in Couples.pairs():
		for who: Dictionary in Couples.pairs()[key]["two"]:
			for l: String in who["lines"]:
				out.append(l)
	return out


func test_no_line_breaks_the_limits_and_none_is_said_twice() -> void:
	var lines: Array[String] = _lines()
	assert_true(lines.size() > 200, "a good deal is said in the open (%d)" % lines.size())
	var seen: Dictionary = {}
	for l: String in lines:
		assert_true(l.length() <= LONGEST_LINE, "fits its place: " + l)
		assert_false(seen.has(l), "said once only: " + l)
		seen[l] = true
		for word: String in _words(l):
			assert_false(BANNED.has(word), "'%s' has no place in: %s" % [word, l])


func test_nothing_is_offered_where_it_should_not_be() -> void:
	assert_eq(Rules.why_no_offer(_good()), "", "a beloved in the square may walk up")
	for row: Array in [["level", 3, "level"], ["playing", false, "busy"], ["child", 13.9, "child"], ["foe", 29.0, "foe"], ["riding", true, "riding"],
			["aboard", true, "riding"], ["swimming", true, "riding"], ["health", 0.2, "hurt"], ["hers", 0.2, "hurt"], ["asleep", true, "asleep"],
			["swimwear", true, "swimwear"], ["allowed", false, "tale"]]:
		assert_eq(Rules.why_not(_but(str(row[0]), row[1])), str(row[2]), "never when %s is %s" % [row[0], row[1]])
		assert_ne(Rules.why_no_offer(_but(str(row[0]), row[1])), "", "nor of her own accord")
	for row: Array in [["public", false], ["since", 359.0], ["asked", true], ["hurt_by", true], ["indoors", true], ["rain", 0.9]]:
		assert_ne(Rules.why_no_offer(_but(str(row[0]), row[1])), "", "she does not walk up when %s is %s" % [row[0], row[1]])
		assert_eq(Rules.why_not(_but(str(row[0]), row[1])), "", "but the player may still ask")
	assert_true(Rules.CHILD_FAR >= 14.0 and Rules.FOE_FAR >= 30.0 and Rules.OFFER_GAP >= 360.0, "the numbers of the brief")
	var one: Array[Vector3] = [Vector3(20.0, 5.0, 0.0)]
	assert_eq(Rules.nearest(one, Vector3.ZERO, Vector3(8.0, 0.0, 0.0)), 12.0, "measured from the nearer of the two, on the ground")
	var none: Array[Vector3] = []
	assert_eq(Rules.nearest(none, Vector3.ZERO, Vector3.ZERO), INF, "nobody about is nobody near")
	assert_true(Rules.in_swimwear({"modern": "swim_two"}) and Rules.in_swimwear({"modern": "aurora_bikini"}), "swimwear is known for what it is")
	assert_false(Rules.in_swimwear({"dress": "kirtle"}) or Rules.in_swimwear({"modern": "ruffle_tube"}), "and a dress is not")


func test_what_she_offers_suits_her() -> void:
	for turn: int in 12:
		assert_eq(Rules.offer_of("shy", 5, turn), "hand", "a shy woman in a crowd offers her hand")
		for temper: String in Heart.TEMPERS:
			for crowd: int in [0, 5]:
				var kind: String = Rules.offer_of(temper, crowd, turn)
				assert_true(["hand", "hug", "kiss"].has(kind), "only what poses.gd knows")
				assert_ne(World.line(_of_temper(temper), "offer_" + kind, turn), "", "%s has words for a %s" % [temper, kind])
	assert_eq(Rules.granted("kiss", "shy", 5), "hand", "asked for a kiss in a crowd she gives her hand")
	assert_eq(Rules.granted("kiss", "bold", 5), "kiss", "and the bold one does not mind")
	for temper: String in Heart.TEMPERS:
		for key: String in ["come", "offer_hand", "offer_hug", "offer_kiss", "yes", "no", "unanswered", "asked_yes", "instead", "later", "child", "foe", "hurt"]:
			assert_ne(World.line(_of_temper(temper), key, 1), "", "%s has %s" % [temper, key])
		assert_true(World.line(_of_temper(temper), "later", 0).contains("%s"), "she names the other")


func _of_temper(temper: String) -> String:
	for id: String in Women.all():
		if Heart.temper(id) == temper:
			return id
	return ""


func test_rewards_are_shared_with_the_talk_and_a_no_costs_nothing() -> void:
	setup()
	var id: String = "ysolt"
	_flags.set_flag(&"wooed/ysolt")
	Heart.set_level(_flags, id, Heart.BELOVED)
	assert_eq(Heart.warmth(_flags, id), 0, "begins cool")
	HeartOpen.reward(_flags, id, "kiss", null)
	assert_eq(Heart.warmth(_flags, id), 1, "the first kiss of the day warms")
	HeartOpen.reward(_flags, id, "kiss", null)
	assert_eq(Heart.warmth(_flags, id), 1, "the second is only a kiss")
	assert_false(Heart.once_today(_flags, "kiss", id), "and the talk knows of it")
	# the only thing her walking up writes is that she did; a no and no answer write nothing at all
	var source: String = FileAccess.get_file_as_string("res://scripts/systems/romance/heart_open.gd")
	var refusal: String = source.get_slice("# a kind no", 1).get_slice("elif _mode", 0)
	assert_false(refusal.contains("_flags") or refusal.contains("warm("), "a no goes nowhere near her heart")
	var letting: String = source.get_slice("func _let_go()", 1).get_slice("\nfunc ", 0)
	assert_false(letting.contains("_flags") or letting.contains("warm("), "nor does letting go")
	var other: String = "brida"
	_flags.set_flag(&"wooed/brida")
	Heart.set_level(_flags, other, Heart.BELOVED)
	HeartOpen.reward(_flags, id, "hug", null)
	assert_eq(World.rival_of(_flags, other), id, "another beloved hears of it, as in W24-R")
	teardown()


func test_the_places_of_the_heart_are_real_ground() -> void:
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var posts: Array[Vector2] = _posts()
	assert_true(Places.spots().size() >= 24, "at least two dozen places (%d)" % Places.spots().size())
	var isles: int = 0
	for key: String in Places.spots():
		var row: Dictionary = Places.spot(key)
		var at: Vector2 = Places.at_of(key)
		assert_true(hf.sample_walkable(at.x, at.y, 14.0), "%s is level enough to stand on (%.1f)" % [key, hf.slope_at(at.x, at.y)])
		assert_false(hf.is_underwater(at.x, at.y) or hf.in_river(at.x, at.y, 1.0), "%s is dry" % key)
		assert_true(_to_foe(posts, at) >= Rules.FOE_FAR, "%s is %.0f m from the nearest enemy's post" % [key, _to_foe(posts, at)])
		assert_true((row["lines"] as Array).size() >= 3, "%s has lines of its own" % key)
		assert_true(at.distance_to(Vector2(float(row["face"][0]), float(row["face"][1]))) > 1.0, "%s looks at something" % key)
		for hour: String in row["hours"]:
			assert_true(Places.HOURS.has(hour), "%s: %s is an hour" % [key, hour])
		assert_eq(Places.near(at), key, "%s is found where it is" % key)
		assert_true(Places.is_public(at), "%s is a place to be seen" % key)
		isles += 1 if absf(at.x) > 420.0 or absf(at.y) > 420.0 else 0
	assert_true(isles >= 3, "and some are over the water (%d)" % isles)


func test_a_place_becomes_ours_once() -> void:
	setup()
	assert_true(Places.make_ours(_flags, "square", "ysolt"), "the first time")
	assert_false(Places.make_ours(_flags, "square", "ysolt"), "and not again")
	assert_true(Places.make_ours(_flags, "square", "brida"), "with another it is another's")
	var at: Vector2 = Places.at_of("square")
	assert_ne(Places.for_walk(_flags, "ysolt", at, 12.0, 0.0, 120.0), "square", "a walk goes somewhere new")
	assert_true(Places.for_walk(_flags, "ysolt", Vector2(5000.0, 0.0), 12.0, 0.0, 120.0) == "", "or nowhere, when there is nowhere")
	assert_true(Places.is_time("well", 21.0, 0.0) and not Places.is_time("well", 12.0, 0.0), "the lamp is lit at night")
	assert_false(Places.is_time("orchard", 7.0, 0.8), "the wet grass can wait")
	teardown()


func test_the_couples_are_grown_and_nobody_the_player_courts() -> void:
	var hf: Heightfield = Heightfield.from_dict(EnemyTable.read("res://data/areas/vale.json"))
	var posts: Array[Vector2] = _posts()
	var names: Dictionary = {}
	for id: String in Women.all():
		names[str(Women.of(id)["name"])] = true
	assert_true(Couples.pairs().size() >= 12, "a dozen pairs and more (%d)" % Couples.pairs().size())
	var two_women: int = 0
	var kinds: Dictionary = {}
	for key: String in Couples.pairs():
		var row: Dictionary = Couples.pairs()[key]
		assert_false(Women.all().has(key), "%s is no woman of the Vale's heart" % key)
		assert_true(["walk", "view", "bench", "dance", "gate"].has(str(row["kind"])), "%s does something couple.gd knows" % key)
		kinds[str(row["kind"])] = true
		var women: int = 0
		for who: Dictionary in row["two"]:
			assert_true(int(who["age"]) >= 25, "%s is grown (%d)" % [who["name"], int(who["age"])])
			assert_false(names.has(str(who["name"])), "%s is somebody else" % who["name"])
			names[str(who["name"])] = true
			var model: String = str(who["look"]["model"])
			assert_true(ResourceLoader.exists("res://assets/models/" + model), "%s has a body" % who["name"])
			assert_false(CastNpc.is_child(who["look"]) or model.contains("lad") or model.contains("youth"), "%s is a grown body" % who["name"])
			assert_true(float(who["look"]["scale"]) >= 0.95, "at full size")
			assert_false(Rules.in_swimwear(who["look"]), "and dressed")
			women += 1 if model.contains("_w_") or model.contains("crone") else 0
		assert_true(women >= 1, "%s: a man and a woman, or two women" % key)
		two_women += 1 if women == 2 else 0
		for p: Array in row.get("path", [row.get("at", [0, 0])]):
			var at := Vector2(float(p[0]), float(p[1]))
			assert_true(_to_foe(posts, at) >= Rules.FOE_FAR, "%s keep away from enemies (%.0f)" % [key, _to_foe(posts, at)])
			assert_true(hf.sample_walkable(at.x, at.y, 20.0) and not hf.is_underwater(at.x, at.y), "%s stand on dry ground at %s" % [key, at])
	assert_true(two_women >= 4, "some of them are two women (%d)" % two_women)
	assert_eq(kinds.size(), 4, "all four things are done")


func test_no_pair_comes_out_with_a_child_near() -> void:
	var rows: Dictionary = Couples.pairs()
	var at: Vector2 = Couples.at_of(rows["thatch"])
	var none: Array[Vector3] = []
	var out: Array[String] = Couples.choose(rows, at, 10.0, 0.0, none, none)
	assert_true(out.has("thatch") and out.size() <= Couples.MOST, "two pairs at most: %s" % [out])
	var near: Array[Vector3] = [Vector3(at.x + 10.0, 0.0, at.y)]
	assert_false(Couples.choose(rows, at, 10.0, 0.0, near, none).has("thatch"), "a child ten metres off and they stay in")
	assert_false(Couples.choose(rows, at, 10.0, 0.0, none, near).has("thatch"), "and an enemy likewise")
	assert_true(Couples.choose(rows, at, 10.0, 0.9, none, none).is_empty(), "nobody walks out in the rain")
	assert_true(Couples.choose(rows, at + Vector2(300.0, 0.0), 10.0, 0.0, none, none).is_empty(), "only near the player")
	assert_true(Couples.choose(rows, at, 3.0, 0.0, none, none).is_empty(), "and not in the small hours")
	assert_eq(Couples.CAST_ROOM, CastDirector.MAX_PEOPLE + CastDirector.MAX_OLD_CAST, "they live within the director's own limits")
	assert_true(Couples.NEAR <= 40.0 and Couples.MOST <= 2, "the numbers of the brief")


func test_every_kiss_is_short() -> void:
	assert_true(Couple.FOND_HOLD + Poses.EASE * 2.0 < 3.0, "at the gate")
	assert_true(Poses.EASE * 2.0 + float((Poses.SPECS["kiss"] as Dictionary)["hold"]) < 3.0, "and the player's")
	var held: Node3D = Embrace.new()
	assert_true(held.has_method(&"part") and Embrace.GROUP == &"embraces", "it can be found, and ended early")
	held.call(&"part")
	assert_true(float(held.get(&"_clock")) >= float(held.get(&"_hold")), "then both let go at once")
	held.free()
