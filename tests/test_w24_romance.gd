extends "res://tests/test_case.gd"
## W24-R: courtship keeps its Limits in code (adults of data/women only, a kiss only for a beloved, an evening only
## for a beloved, nothing while a child is near, no banned word in any line), the ladder rises and falls as written,
## every woman has a story of her own, one partner at most, and a partner's day in the house can be taken back.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Home := preload("res://scripts/systems/romance/home.gd")
const Poses := preload("res://scripts/systems/romance/poses.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const InventoryScript := preload("res://scripts/autoloads/inventory.gd")
const LONGEST_LINE := 230
## Whole words that have no place in a line of courtship: anything of the body beyond a hand, a cheek and lips,
## anything of undressing or of bed, and any word for the young.
const BANNED: Array[String] = ["child", "children", "kid", "kids", "baby", "babe", "infant", "girl", "boy", "lad", "lass", "daughter", "son",
		"naked", "nude", "bare", "undress", "undressed", "strip", "bed", "bedded", "sheets", "breast", "breasts", "bosom", "thigh", "thighs",
		"lust", "sex", "moan", "flesh", "loins", "virgin", "seduce", "ravish", "nipple", "groin", "buttock", "caress", "mount"]

var _flags: Node
var _inv: Node


func setup() -> void:
	teardown()
	_flags = FlagsScript.new()
	_inv = InventoryScript.new()
	_inv._load_definitions()
	Heart.ensure_items(_inv)
	Heart.child_near = false


func teardown() -> void:
	Home.restore()
	Heart.child_near = false
	for node: Node in [_flags, _inv]:
		if node != null and is_instance_valid(node):
			node.free()
	_flags = null
	_inv = null


func _talk(id: String) -> Talk:
	var talk := Talk.new()
	talk.setup(id, Women.of(id) if Women.all().has(id) else {"name": "Old Pell", "lines": ["Fish."]}, _flags, _inv,
			{"hour": 12.0, "rain": 0.0, "places": Places.load_file(), "at": Vector2.ZERO})
	return talk


func _ids(talk: Talk) -> Array:
	return talk.choices().map(func(c: Dictionary) -> String: return str(c["id"]))


func _day() -> void:
	Trust.new_day(_flags)
	Heart.new_day(_flags)


## Courts `id` day by day (a visit, kind words, her story) until she is at `to`, or forty days have gone.
func _court(id: String, to: int) -> int:
	var days: int = 0
	while Heart.level(_flags, id) < to and days < 40:
		_day()
		days += 1
		var talk: Talk = _talk(id)
		talk.begin()
		for what: String in ["compliment", "flirt", "story", "walk", "hand", "hug"]:
			if Heart.level(_flags, id) >= int(Heart.ASK.get(what, 0)):
				talk.choose(what)
	return days


func _first(family: bool) -> String:
	for id: String in Women.all():
		if Heart.family(id) == family:
			return id
	return ""


func _words(text: String) -> PackedStringArray:
	var clean: String = ""
	for c: String in text.to_lower():
		clean += c if (c >= "a" and c <= "z") else " "
	return clean.split(" ", false)


func _every_line() -> Array[String]:
	var out: Array[String] = []
	var data: Dictionary = Heart.data()
	for temper: String in data["lines"]:
		for key: String in data["lines"][temper]:
			for line: String in data["lines"][temper][key]:
				out.append(line)
	for key: String in data["plain"]:
		# what is said about hoping for a family is not courtship, and is said only at home between partners
		if not key.begins_with("child"):
			for line: String in data["plain"][key]:
				out.append(line)
	for trade: String in data["beats"]:
		for row: Array in data["beats"][trade]:
			for line: String in row:
				out.append(line)
	for id: String in data.get("own", {}):
		for line: String in data["own"][id]:
			out.append(line)
	for key: String in data["menu"]:
		if not key.begins_with("child"):
			out.append(str(data["menu"][key]))
	return out


func test_no_line_of_courtship_breaks_the_limits() -> void:
	var lines: Array[String] = _every_line()
	assert_true(lines.size() > 250, "there is a good deal to say (%d lines)" % lines.size())
	for line: String in lines:
		assert_true(line.length() <= LONGEST_LINE, "fits the panel: " + line)
		for word: String in _words(line):
			assert_false(BANNED.has(word), "'%s' has no place in: %s" % [word, line])


func test_every_temper_has_every_answer() -> void:
	var data: Dictionary = Heart.data()
	for temper: String in Heart.TEMPERS:
		for key: String in ["compliment", "flirt", "tease", "tease_bad", "hand", "hug", "kiss", "soon", "rude", "jealous", "honest", "deny_ok",
				"deny_caught", "evening", "morning", "walk", "walk_after", "home_yes", "greet_home", "gift_liked"]:
			assert_false(((data["lines"][temper] as Dictionary).get(key, []) as Array).is_empty(), "%s has %s" % [temper, key])
	for key: String in ["heart", "house", "h_words", "h_near", "h_us", "h_home", "h_more", "compliment", "flirt", "tease", "hand", "hug", "kiss", "story", "walk",
			"evening", "our_home", "supper", "child", "child_wait", "home_end", "honest", "deny", "back"]:
		assert_true((data["menu"] as Dictionary).has(key), "the menu names " + key)


func test_every_woman_has_a_story_and_tastes_of_her_own() -> void:
	setup()
	var stories: Dictionary = {}
	var tempers: Dictionary = {}
	for id: String in Women.all():
		var story: Array[String] = Heart.story(id)
		assert_true(story.size() >= 3 and story.size() <= 5, "%s has three to five beats" % id)
		stories["|".join(story)] = true
		tempers[Heart.temper(id)] = true
		var liked: Array[String] = Heart.likes(id)
		assert_eq(liked.size(), 2, "%s likes two things" % id)
		assert_ne(liked[0], liked[1], "two different things")
		assert_false(liked.has(Heart.dislike(id)), "and dislikes a third")
		for item: String in liked + [Heart.dislike(id), Heart.keepsake(id)]:
			assert_false((_inv.definition(StringName(item)) as Dictionary).is_empty(), "%s is a real item" % item)
		assert_false(Heart.favour(id).is_empty(), "%s has a favour to give" % id)
	assert_true(stories.size() >= Women.all().size() * 3 / 5, "the stories differ (%d of %d)" % [stories.size(), Women.all().size()])
	assert_eq(tempers.size(), Heart.TEMPERS.size(), "all four tempers are about")
	teardown()


func test_a_third_are_willing_to_make_a_home_and_they_are_spread() -> void:
	var family: Array = Heart.data()["family"]
	var places: Dictionary = {}
	var bodies: Dictionary = {}
	for id: String in family:
		assert_true(Women.all().has(id), "%s is one of the women" % id)
		places[str(Women.of(id)["place"])] = true
		bodies[str((Women.of(id)["look"] as Dictionary).get("body", ""))] = true
	var share: float = float(family.size()) / float(Women.all().size())
	assert_true(share > 0.25 and share < 0.42, "about a third (%.2f)" % share)
	assert_true(places.size() >= 10 and bodies.size() >= 6, "over %d places and %d figures" % [places.size(), bodies.size()])


func test_the_hearth_lore_is_thirty_pieces_that_fit_a_line() -> void:
	var pieces: Dictionary = Heart.lore()["pieces"]
	assert_true(pieces.size() >= 30, "thirty pieces or more (%d)" % pieces.size())
	var kinds: Dictionary = {}
	var told: Dictionary = {}
	for key: String in pieces:
		var piece: Dictionary = pieces[key]
		assert_true(str(piece["title"]) != "" and str(piece["body"]).length() <= LONGEST_LINE, key + " has a title and fits")
		kinds[str(piece["kind"])] = true
		for trade: String in piece["tells"]:
			told[trade] = true
	assert_eq(kinds.size(), 4, "books, sayings, songs and stones")
	for id: String in Women.all():
		assert_true(told.has(str(Women.of(id)["trade"])), "somebody of %s's trade tells a piece" % id)


func test_only_the_women_of_the_vale_can_be_courted() -> void:
	setup()
	var old: Talk = _talk("old_pell")
	old.begin()
	assert_false(old.heart.open(), "nobody outside data/women has a heart menu")
	assert_false(old.heart.takes("kiss") or old.heart.takes("flirt") or old.heart.takes("heart"), "nor any answer of it")
	Heart.set_level(_flags, "old_pell", 4)
	assert_eq(Heart.level(_flags, "old_pell"), 0, "and no fondness can be written for them")
	assert_eq(Heart.warm(_flags, "old_pell", 3), 0, "by any road")
	Heart.set_partner(_flags, "old_pell")
	assert_eq(Heart.partner(_flags), "", "nor a home made")
	for id: String in Women.all():
		assert_true(float((Women.of(id)["look"] as Dictionary).get("scale", 1.0)) >= 0.95, "%s is a grown woman" % id)
	teardown()


func test_nothing_of_courtship_is_offered_near_a_child() -> void:
	setup()
	var id: String = _first(true)
	_court(id, Heart.BELOVED)
	var talk: Talk = _talk(id)
	talk.begin()
	talk.choose("ask")
	assert_true(_ids(talk).has("heart"), "offered when the two are alone")
	Heart.child_near = true
	assert_false(_ids(talk).has("heart"), "not offered with a child in earshot")
	for what: String in ["kiss", "hug", "flirt", "evening", "heart"]:
		assert_false(talk.heart.takes(what), what + " is not taken either")
	assert_true((talk.choose("kiss")["does"] as Array).is_empty(), "and asking by name does nothing")
	teardown()


func test_the_boys_and_girls_of_the_village_count_as_children() -> void:
	var Npc: GDScript = load("res://scripts/systems/enemies/cast_npc.gd")
	var young: int = 0
	for file: String in ["res://data/npcs.json", "res://data/villagers.json"]:
		var people: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(file)) as Dictionary)["people"]
		for who: String in people:
			var look: Dictionary = people[who]["look"]
			var small: bool = float(look.get("scale", 1.0)) <= 0.85
			assert_eq(Npc.call(&"is_child", look), small, who + " is counted as what they are")
			young += int(small)
	assert_true(young >= 4, "the village has its children")
	for id: String in Women.all():
		assert_false(Npc.call(&"is_child", (Women.of(id) as Dictionary).get("look", {})), id + " is a woman")


func test_near_a_child_a_partner_speaks_of_the_house_alone() -> void:
	setup()
	var id: String = _first(true)
	_court(id, Heart.BELOVED)
	Heart.set_partner(_flags, id)
	var talk: Talk = _talk(id)
	talk.begin()
	talk.choose("ask")
	assert_false(_ids(talk).has("house"), "alone, she has the whole menu")
	Heart.child_near = true
	assert_true(_ids(talk).has("house") and not _ids(talk).has("heart"), "with a child about, the house is what there is to talk of")
	talk.choose("house")
	assert_eq(_ids(talk), ["supper", "child", "home_end", "back"], "supper, a hope, living apart, and nothing else")
	for what: String in ["heart", "h_near", "h_words", "kiss", "hug", "hand", "flirt", "tease", "evening", "walk", "story"]:
		assert_false(talk.heart.takes(what), what + " is not taken")
	talk.choose("child")
	assert_true(_flags.has(&"family/wanted"), "a second child may be hoped for")
	assert_true(_ids(talk).has("child_wait"), "or waited with")
	talk.choose("home_end")
	assert_eq(Heart.partner(_flags), "", "and the two may live apart again")
	assert_false(talk.heart.open(), "then there is nothing to say of it here")
	teardown()


func test_the_ladder_rises_with_days_and_her_story() -> void:
	setup()
	var id: String = _first(false)
	var talk: Talk = _talk(id)
	talk.begin()
	talk.choose("ask")
	assert_true(_ids(talk).has("heart") and _ids(talk).has("travel") and _ids(talk).has("bed") and _ids(talk).has("back"), "the heart is asked after under Ask")
	talk.choose("heart")
	assert_eq(_ids(talk), ["h_words", "h_near", "h_us", "back"], "three pages and a way back")
	talk.choose("h_near")
	assert_eq(_ids(talk), ["hand", "hug", "kiss", "back"], "nearness")
	talk.choose("back")
	talk.choose("h_words")
	talk.choose("compliment")
	talk.choose("compliment")
	assert_eq(Heart.warmth(_flags, id), 1, "kind words warm her once a day")
	assert_eq(Heart.level(_flags, id), 0, "and one day does not make a friend")
	var days: int = _court(id, Heart.BELOVED)
	assert_eq(Heart.level(_flags, id), Heart.BELOVED, "courted day by day she is beloved")
	assert_true(days >= 4 and days <= 14, "in days, not in an afternoon (%d)" % days)
	assert_eq(Heart.beats(_flags, id), 5, "her whole story is told by then")
	assert_true(_flags.has(StringName("wooed/" + id)), "and she knows she is courted")
	assert_true(_inv.count(StringName(Heart.keepsake(id))) > 0, "her keepsake was given with the fourth beat")
	teardown()


func test_too_much_too_soon_costs_and_a_kiss_is_for_a_beloved() -> void:
	setup()
	var id: String = _first(false)
	_court(id, Heart.FOND)
	_day()
	var talk: Talk = _talk(id)
	talk.begin()
	var said: Dictionary = talk.choose("kiss")
	var embraces: Array = (said["does"] as Array).filter(func(act: Dictionary) -> bool: return act.has("embrace"))
	assert_true(embraces.is_empty() and not bool(said["done"]), "no kiss for one who is only fond")
	assert_true(str(said["line"]) != "", "she says why")
	talk.choose("kiss")
	assert_true(Heart.level(_flags, id) < Heart.FOND, "asked again and again she cools")
	assert_true((talk.choose("evening")["does"] as Array).filter(func(act: Dictionary) -> bool: return act.has("evening")).is_empty(), "nor an evening")
	teardown()


func test_a_beloved_gives_her_hand_a_hug_a_kiss_and_an_evening() -> void:
	setup()
	var id: String = _first(false)
	_court(id, Heart.BELOVED)
	_day()
	var talk: Talk = _talk(id)
	talk.begin()
	var hug: Dictionary = talk.choose("hug")
	assert_true(bool(hug["done"]) and (hug["does"] as Array).has({"warmth": true}), "a hug ends the talk and warms")
	assert_true((hug["does"] as Array).any(func(act: Dictionary) -> bool: return str(act.get("embrace", "")) == "hug" and str(act.get("line", "")) != ""), "and is acted, with her word")
	talk = _talk(id)
	talk.begin()
	var kiss: Dictionary = talk.choose("kiss")
	assert_true((kiss["does"] as Array).has({"favour": id}), "a kiss leaves her favour")
	assert_true((kiss["does"] as Array).any(func(act: Dictionary) -> bool: return str(act.get("embrace", "")) == "kiss"), "and is acted")
	talk = _talk(id)
	talk.begin()
	var again: Dictionary = talk.choose("kiss")
	assert_true((again["does"] as Array).is_empty() and str(again["line"]) != "", "once a day")
	var evening: Dictionary = talk.choose("evening")
	assert_true(bool(evening["done"]), "an evening ends the talk")
	var act: Dictionary = (evening["does"] as Array)[0]
	assert_eq(str(act.get("evening", "")), id, "behind a fade")
	assert_true(str(act.get("after", "")) != "", "with a morning line and nothing between")
	teardown()


func test_a_gift_she_likes_warms_her_and_one_she_dislikes_does_not() -> void:
	setup()
	var id: String = _first(false)
	_court(id, Heart.FRIEND)
	_day()
	_inv.add(StringName(Heart.likes(id)[0]), 1)
	_inv.add(StringName(Heart.dislike(id)), 1)
	var talk: Talk = _talk(id)
	talk.begin()
	var before: int = Heart.warmth(_flags, id) + Heart.level(_flags, id) * Heart.NEED
	talk.choose("give:" + Heart.likes(id)[0])
	var liked: int = Heart.warmth(_flags, id) + Heart.level(_flags, id) * Heart.NEED
	assert_true(liked > before, "what she likes warms her")
	talk.choose("give:" + Heart.dislike(id))
	assert_true(Heart.warmth(_flags, id) + Heart.level(_flags, id) * Heart.NEED < liked, "what she cannot abide cools her")
	teardown()


func test_neglect_cools_a_courted_woman() -> void:
	setup()
	var id: String = _first(false)
	_court(id, Heart.CLOSE)
	var cooled: Array[String] = []
	for _i: int in Heart.MISSED + 1:
		cooled.append_array(Heart.new_day(_flags))
	assert_true(cooled.has(id), "days unseen are noticed")
	assert_eq(Heart.level(_flags, id), Heart.FOND, "and she is a step cooler")
	teardown()


func test_a_beloved_minds_another_being_courted() -> void:
	setup()
	var first: String = _first(false)
	var second: String = _first(true)
	_court(first, Heart.BELOVED)
	_court(second, Heart.FRIEND)
	_day()
	var talk: Talk = _talk(second)
	talk.begin()
	talk.choose("flirt")
	assert_true(_flags.has(StringName("heart/rival/%s/%s" % [first, second])), "the beloved hears of it")
	talk = _talk(first)
	var said: Dictionary = talk.begin()
	assert_eq(_ids(talk), ["honest", "deny"], "and asks")
	assert_true(str(said["line"]).contains(str(Women.of(second)["name"])), "by name")
	var answer: Dictionary = talk.choose("honest")
	assert_true(str(answer["line"]) != "" and not _flags.has(StringName("heart/rival/%s/%s" % [first, second])), "the truth settles it")
	assert_eq(Heart.level(_flags, first), Heart.BELOVED, "at the cost of some warmth, not of her")
	teardown()


func test_a_home_is_made_with_one_willing_beloved_and_ended_kindly() -> void:
	setup()
	var willing: String = _first(true)
	var not_willing: String = _first(false)
	_court(not_willing, Heart.BELOVED)
	var talk: Talk = _talk(not_willing)
	talk.begin()
	var no: Dictionary = talk.choose("our_home")
	assert_true(Heart.partner(_flags) == "" and str(no["line"]) != "", "she who keeps her own door says so kindly")
	_court(willing, Heart.FOND)
	talk = _talk(willing)
	talk.begin()
	talk.choose("our_home")
	assert_eq(Heart.partner(_flags), "", "nor one who is not yet beloved")
	assert_true((talk.choose("child")["does"] as Array).is_empty() and not _flags.has(&"family/wanted"), "and no child is hoped for outside a home")
	_court(willing, Heart.BELOVED)
	talk = _talk(willing)
	talk.begin()
	var yes: Dictionary = talk.choose("our_home")
	assert_eq(Heart.partner(_flags), willing, "a willing beloved makes a home")
	assert_true(_flags.has(StringName("partner/" + willing)) and Heart.level(_flags, willing) == Heart.PARTNER, "by the shared flag")
	assert_true((yes["does"] as Array).has({"home": willing}) and _inv.count(&"house_ring") == 1, "the world is told, and the ring of the House given")
	assert_eq(_ids(talk), ["evening", "supper", "h_more", "back"], "home has its own answers")
	Heart.set_partner(_flags, not_willing)
	assert_eq(_flags.count_with_prefix("partner/"), 1, "one partner at a time")
	Heart.set_partner(_flags, willing)
	talk.choose("h_more")
	talk.choose("child")
	assert_true(_flags.has(&"family/wanted"), "a child may be hoped for")
	talk.choose("child_wait")
	assert_false(_flags.has(&"family/wanted"), "or waited with")
	talk.choose("child")
	var end: Dictionary = talk.choose("home_end")
	assert_true(Heart.partner(_flags) == "" and str(end["line"]) != "", "the home is ended with a kind word")
	assert_true(Heart.level(_flags, willing) == Heart.BELOVED and not _flags.has(&"family/wanted"), "she is beloved still, and the hope is laid by")
	teardown()


func test_a_partner_lives_in_the_players_house_and_her_own_day_comes_back() -> void:
	setup()
	var id: String = _first(true)
	var own_day: Array = Women.of(id)["day"]
	var own_home: String = str(Women.of(id)["home"])
	var plan: Dictionary = Home.plan()
	assert_false(plan.is_empty(), "the house is a site of the village")
	Heart.set_level(_flags, id, Heart.BELOVED)
	Heart.set_partner(_flags, id)
	Home.apply(_flags)
	assert_eq(str(Women.of(id)["home"]), "home_wanderer", "she lives in the player's house")
	var door: Vector2 = Women.place_at(Women.of(id), 12.0)
	for row: Array in Women.of(id)["day"]:
		for stop: Array in row[1]:
			assert_true(Vector2(float(stop[0]), float(stop[1])).distance_to(door) < 12.0, "every stop of her day is in or by the house")
	assert_true(Women.asleep(Women.of(id), 1.0) and not Women.asleep(Women.of(id), 12.0), "she is in for the night, and about by day")
	Heart.set_partner(_flags, "")
	Home.apply(_flags)
	assert_true(Women.of(id)["day"] == own_day and str(Women.of(id)["home"]) == own_home, "and has her own day back when the home is ended")
	teardown()


func test_two_stand_apart_enough_for_each_pose() -> void:
	for kind: String in ["hand", "hug", "kiss"]:
		var spec: Dictionary = Poses.SPECS[kind]
		assert_true(float(spec["gap"]) >= 0.3 and float(spec["gap"]) <= 0.8, kind + ": close, and not inside one another")
		assert_true(float(spec["hold"]) + 2.0 * Poses.EASE <= 3.0, kind + " is over in under three seconds")
	assert_true(Poses.room_needed("hug") >= 0.5, "and room is asked for round both")


func test_the_one_who_steps_up_stops_short_of_her() -> void:
	var embrace: GDScript = load("res://scripts/systems/romance/embrace.gd")
	var her := Vector3(10.0, 2.0, -4.0)
	for kind: String in ["hand", "hug", "kiss"]:
		for from: Vector3 in [Vector3(12.0, 2.1, -4.0), Vector3(10.0, 2.0, -9.0), Vector3(9.2, 2.0, -3.1)]:
			var at: Vector3 = embrace.stand_at(from, her, kind)
			var apart: float = Vector2(at.x - her.x, at.z - her.z).length()
			assert_true(apart >= float(Poses.SPECS[kind]["gap"]) - 0.001 and apart < 0.8, "%s: %.2f m from her" % [kind, apart])
			assert_true((at - her).normalized().dot((from - her).normalized()) > 0.9, "on the side the player came from")
