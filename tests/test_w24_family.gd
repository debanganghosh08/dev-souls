extends "res://tests/test_case.gd"
## The player's House (W24-F): a child is born only by the player's choice with a willing partner, at most one in
## seven days and six in all; children are family and nothing else; they stay when a partner goes; the House has a
## name, a banner and a page; and the child figures are children, plainly dressed, and cheap.

const Book := preload("res://scripts/systems/family/family_book.gd")
const Family := preload("res://scripts/systems/family/family.gd")
const Child := preload("res://scripts/systems/family/child.gd")
const Things := preload("res://scripts/systems/family/house_things.gd")
const HousePage := preload("res://scripts/systems/family/house_page.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const FlagsScript := preload("res://scripts/autoloads/flags.gd")
const MODELS := "res://assets/models/"
const NOT_FOR_CHILDREN: Array[String] = ["kiss", "love", "flirt", "court", "belov", "hug", "sweetheart", "darling", "pretty", "handsome", "woo", "romanc", "tease", "blush", "bed with"]


class Clock extends Node:
	signal time_changed(hours: float)
	enum State { BOOT, PLAYING, PAUSED, DEAD }
	var state: State = State.PLAYING
	var time_of_day: float = 8.0
	func advance_time(by: float) -> void:
		time_of_day = fposmod(time_of_day + by, 24.0)
		time_changed.emit(time_of_day)


func _flags() -> Node:
	return FlagsScript.new()


func _willing() -> String:
	for id: String in Women.all():
		if Book.willing(id):
			return id
	return ""


func _unwilling() -> String:
	for id: String in Women.all():
		if not Book.willing(id):
			return id
	return ""


func _days(flags: Node, n: int) -> Array:
	var came: Array = []
	for _k: int in n:
		var day: Dictionary = Book.dawn(flags)
		if day.has("born"):
			came.append(day["born"])
	return came


func _home(flags: Node, who: String, wanted: bool = true) -> void:
	flags.set_flag(StringName("partner/" + who))
	if wanted:
		flags.set_flag(Book.WANTED)
	Book.plan(flags)


func test_there_are_women_who_would_and_women_who_would_not() -> void:
	var yes: int = 0
	for id: String in Women.all():
		if Book.willing(id):
			yes += 1
	assert_true(yes >= 10, "some women would raise a child (%d)" % yes)
	assert_true(yes <= Women.all().size() / 2, "but not most of them (%d of %d)" % [yes, Women.all().size()])


func test_no_child_without_a_partner_a_wish_and_her_will() -> void:
	var flags: Node = _flags()
	flags.set_flag(Book.WANTED)
	assert_eq(_days(flags, 20).size(), 0, "a wish alone: nobody to share it")
	assert_eq(Book.next_day(flags), -1, "and nothing is waited for")
	flags = _flags()
	_home(flags, _willing(), false)
	assert_eq(_days(flags, 20).size(), 0, "a partner alone: the player has not chosen")
	assert_eq(Book.count(flags), 0, "no child")
	flags = _flags()
	_home(flags, _unwilling())
	assert_eq(_days(flags, 20).size(), 0, "she is not willing")
	assert_false(Book.founded(_flags()), "no House before anybody has made a home")


func test_a_child_comes_some_days_after_the_choice_and_the_wish_is_spent() -> void:
	var flags: Node = _flags()
	var who: String = _willing()
	_days(flags, 4)
	_home(flags, who)
	var wait: int = int(Book.rule("wait_days"))
	assert_eq(Book.next_day(flags), 4 + wait, "the day is set when the wish is spoken")
	assert_eq(_days(flags, wait - 1).size(), 0, "not before its day")
	var came: Array = _days(flags, 1)
	assert_eq(came.size(), 1, "born at the dawn of its day")
	assert_true(flags.has(&"child/1"), "child/1 is set")
	assert_eq(Book.count(flags), 1, "one child")
	assert_eq(flags.count_with_prefix("child/"), 1, "child/ counts children and nothing else")
	assert_false(flags.has(Book.WANTED), "the wish is spent: another child is another choice")
	assert_eq(Book.next_day(flags), -1, "nothing more is waited for")
	assert_eq(str(came[0]["mother"]), who, "her child")
	assert_true(str(came[0]["name"]) != "", "it has a name")
	assert_eq(_days(flags, 30).size(), 0, "and no second one unasked")


func test_at_most_one_in_seven_days_and_six_in_all() -> void:
	var flags: Node = _flags()
	var who: String = _willing()
	_home(flags, who)
	var born: Array[int] = []
	for _k: int in 200:
		if not flags.has(Book.WANTED): # the player asks again at once, every time
			flags.set_flag(Book.WANTED)
			Book.plan(flags)
		if Book.dawn(flags).has("born"):
			born.append(Book.day(flags))
	assert_eq(born.size(), int(Book.rule("most")), "six and no more")
	assert_eq(int(Book.rule("most")), 6, "the brief's six")
	for k: int in range(1, born.size()):
		assert_true(born[k] - born[k - 1] >= 7, "seven days between %d and %d" % [born[k - 1], born[k]])
	assert_eq(Book.next_day(flags), -1, "a full house waits for nobody")


func test_the_wish_can_be_taken_back_and_a_partner_can_go_before_the_day() -> void:
	var flags: Node = _flags()
	_home(flags, _willing())
	_days(flags, 1)
	flags.clear_flag(Book.WANTED)
	Book.plan(flags)
	assert_eq(Book.next_day(flags), -1, "taken back: the day is dropped")
	assert_eq(_days(flags, 20).size(), 0, "and nobody is born")
	flags = _flags()
	var who: String = _willing()
	_home(flags, who)
	_days(flags, 1)
	flags.clear_flag(StringName("partner/" + who))
	assert_eq(_days(flags, 20).size(), 0, "she went back to her own door: nobody is born")


func test_children_stay_with_the_house_when_the_partner_leaves() -> void:
	var flags: Node = _flags()
	var who: String = _willing()
	_home(flags, who)
	_days(flags, 12)
	assert_eq(Book.count(flags), 1, "a child")
	var before: Dictionary = Book.children(flags)[0]
	flags.clear_flag(StringName("partner/" + who))
	Book.plan(flags)
	_days(flags, 5)
	var after: Dictionary = Book.children(flags)[0]
	assert_eq(Book.count(flags), 1, "the child stays")
	assert_eq(str(after["name"]), str(before["name"]), "with its name")
	assert_eq(JSON.stringify(after["look"]), JSON.stringify(before["look"]), "and its looks")
	assert_eq(str(after["mother"]), who, "and whose it is")
	assert_true(Book.founded(flags), "the House stands")
	var said: String = JSON.stringify(Book.tree(flags)["rows"])
	assert_true(said.contains(Book.text("partner_none")), "the page says nobody shares the hearth")
	assert_true(said.contains(Book.person_name(who)), "and still names the mother")


func test_a_babe_three_days_then_a_child_who_grows() -> void:
	var flags: Node = _flags()
	_home(flags, _willing())
	_days(flags, int(Book.rule("wait_days")))
	assert_eq(str(Book.children(flags)[0]["stage"]), "babe", "born a babe")
	_days(flags, 2)
	assert_eq(str(Book.children(flags)[0]["stage"]), "babe", "a babe for three days")
	assert_true(JSON.stringify(Book.coming(flags)).contains(str(Book.children(flags)[0]["name"])), "the page counts the days")
	var day: Dictionary = Book.dawn(flags)
	assert_true(day.has("grown"), "the day it leaves the cradle is told")
	var small: Dictionary = Book.children(flags)[0]
	assert_eq(str(small["stage"]), "child", "then a child")
	_days(flags, 60)
	var big: Dictionary = Book.children(flags)[0]
	assert_true(float(big["size"]) > float(small["size"]), "who grows with the days")
	assert_true(float(big["size"]) <= 1.0, "but never past its build")


func test_every_child_is_drawn_the_same_way_twice_and_no_two_share_a_name() -> void:
	var book: Dictionary = Book.data()
	var owned: Array[String] = ["Skin", "Face", "Short", "Pixie", "Bob", "Tail", "Braid", "Chemise", "Top_round", "Sleeve_long", "Sleeve_short", "Skirt_knee", "Skirt_short",
			"Shift", "Hose", "Slippers", "Trousers", "Boots", "Belt"]
	var skins: Dictionary = EnemyTable.read("res://data/dresses.json").get("ages", {})
	var seen_builds: Dictionary = {}
	var seen_outfits: Dictionary = {}
	var girls: int = 0
	var total: int = 0
	for mother: String in Women.all():
		if not Book.willing(mother):
			continue
		var taken: Array[String] = []
		for n: int in range(1, 7):
			var child: Dictionary = Book.draw(mother, n, taken)
			assert_eq(JSON.stringify(Book.draw(mother, n, taken)), JSON.stringify(child), "%s/%d is always the same child" % [mother, n])
			assert_false(taken.has(str(child["name"])), "%s/%d: a name of its own (%s)" % [mother, n, child["name"]])
			taken.append(str(child["name"]))
			var look: Dictionary = child["look"]
			assert_true(str(look["model"]).begins_with("children/"), "%s/%d: a child's body, never a woman's" % [mother, n])
			assert_eq(str(skins.get(str(look["skin"]), "")), "young", "%s/%d: a young skin (%s)" % [mother, n, look["skin"]])
			assert_false((book["grey_hair"] as Array).has(str(look["hair"])), "%s/%d: no grey hair" % [mother, n])
			var parts: Dictionary = look["parts"]
			for piece: String in parts:
				assert_true(owned.has(piece), "%s/%d: %s is a piece the child bodies have" % [mother, n, piece])
				if parts[piece] is Dictionary and (parts[piece] as Dictionary).has("trim"):
					assert_eq(str(parts[piece]["trim"]), "stitch", "plainly dressed: no border but a stitched hem")
			assert_true(parts.has("Top_round") or parts.has("Shift"), "%s/%d: the trunk is covered" % [mother, n])
			assert_true(parts.has("Hose") or parts.has("Trousers"), "%s/%d: the legs are covered" % [mother, n])
			assert_true(parts.has("Slippers") or parts.has("Boots"), "%s/%d: shod" % [mother, n])
			seen_builds[child["build"]] = true
			seen_outfits[child["outfit"]] = true
			girls += 1 if child["girl"] else 0
			total += 1
	assert_eq(seen_builds.size(), 4, "all four builds are born")
	assert_eq(seen_outfits.size(), 3, "tunic, dress and smock are all worn")
	assert_true(girls > total / 4 and girls < total * 3 / 4, "daughters and sons (%d of %d)" % [girls, total])


func test_a_child_looks_like_both_parents() -> void:
	var book: Dictionary = Book.data()
	var mine := Color(str(book["player"]["hair"]))
	for mother: String in Women.all():
		if not Book.willing(mother):
			continue
		var hers: Dictionary = Women.of(mother)["look"]
		var young: String = str((book["young_skin"] as Dictionary).get(str(hers["skin"]), hers["skin"]))
		var toward: String = str((book["toward_player"] as Dictionary).get(young, young))
		for n: int in range(1, 4):
			var look: Dictionary = Book.draw(mother, n)["look"]
			assert_true([young, toward].has(str(look["skin"])), "%s/%d: her skin or a step toward the player's (%s)" % [mother, n, look["skin"]])
			var hair := Color(str(look["hair"]))
			var her_hair := mine if (book["grey_hair"] as Array).has(str(hers["hair"])) else Color(str(hers["hair"]))
			var between: float = Vector3(hair.r - her_hair.r, hair.g - her_hair.g, hair.b - her_hair.b).length() + Vector3(hair.r - mine.r, hair.g - mine.g, hair.b - mine.b).length()
			var apart: float = Vector3(mine.r - her_hair.r, mine.g - her_hair.g, mine.b - her_hair.b).length()
			assert_true(between <= apart + 0.03, "%s/%d: hair between hers and the player's" % [mother, n])


func test_children_are_family_and_nothing_else() -> void:
	var book: Dictionary = Book.data()
	for id: String in Women.all():
		assert_false(str(Women.all()[id].get("look", {}).get("model", "")).begins_with("children/"), "%s is no child" % id)
	var words: Array = (book["greets"] as Array) + (book["passing"] as Array) + (book["text"] as Dictionary).values()
	for line: String in words:
		for word: String in NOT_FOR_CHILDREN:
			assert_false(line.to_lower().contains(word), "'%s' is not a word for the House's children ('%s')" % [word, line])
	var figure := Child.new()
	figure.setup(Book.draw(_willing(), 1), 0)
	var plain: Node = figure
	assert_false(plain is CastNpc, "a child is no CastNpc: it has no talk panel for anything to hook into")
	assert_false(plain is Interactable, "nothing can be done to a child")
	assert_null(figure.get(&"talk"), "no talk")
	for method: String in ["speak", "attend", "interact", "take_gift"]:
		assert_false(figure.has_method(method), "a child has no %s()" % method)
	assert_true(figure.has_signal(&"called"), "all it does is call a line in passing")
	figure.free()
	for file: String in ["res://data/romance.json", "res://data/lore_hearth.json"]:
		if FileAccess.file_exists(file):
			assert_false(FileAccess.get_file_as_string(file).contains("children/"), "%s knows no child figure" % file)
	assert_false(Family.children_near(null, Vector3.ZERO), "nobody near where nothing is")


func test_the_house_has_a_name_and_a_banner_the_player_gives() -> void:
	var flags: Node = _flags()
	var house: Dictionary = Book.data()["house"]
	assert_eq(Book.house_name(flags), str(house["names"][int(house["default"])]), "the name of the book until one is given")
	assert_false(flags.has(Book.NAMED), "not named yet")
	var seen: Dictionary = {Book.house_name(flags): true}
	for _k: int in (house["names"] as Array).size() - 1:
		seen[Book.rename(flags)] = true
	assert_eq(seen.size(), (house["names"] as Array).size(), "every name can be given")
	assert_true(flags.has(Book.NAMED), "house/named is set")
	assert_eq(flags.count_with_prefix("house/named/"), 1, "one name at a time")
	var first: String = str(Book.banner(flags)["name"])
	assert_ne(str(Book.next_banner(flags)["name"]), first, "another banner")
	assert_eq(flags.count_with_prefix("house/banner/"), 1, "one banner at a time")
	for banner: Dictionary in house["banners"]:
		var inked: int = 0
		for y: int in 60:
			for x: int in 30:
				if Things._in_sign(str(banner["sign"]), Vector2((float(x) / 30.0 - 0.5) * 0.62, (float(y) / 60.0 - 0.42) * 1.3)):
					inked += 1
		assert_true(inked > 40 and inked < 900, "the sign '%s' is drawn (%d)" % [banner["sign"], inked])


func test_the_house_page_shows_the_tree_and_the_days() -> void:
	var flags: Node = _flags()
	assert_false(bool(Book.tree(flags)["founded"]), "no House yet")
	var who: String = _willing()
	_home(flags, who)
	_days(flags, 2)
	var tree: Dictionary = Book.tree(flags)
	var said: String = JSON.stringify(tree)
	assert_eq(str(tree["title"]), Book.house_name(flags), "the House's name on top")
	assert_true(said.contains(Book.person_name(who)), "the partner by name")
	assert_true(said.contains(Book.text("no_children")), "no children yet")
	assert_true(said.contains(Book.when(1)), "the birth is a day off: %s" % said)
	flags.set_flag(&"kin/" + StringName(_unwilling()))
	_days(flags, 5)
	tree = Book.tree(flags)
	said = JSON.stringify(tree)
	assert_true(said.contains(str(Book.children(flags)[0]["name"])), "the child by name")
	assert_true(said.contains(Book.person_name(_unwilling())), "kin under the roof")
	# the page itself, on a panel laid out as the inventory panel is
	var panel := Control.new()
	var at: Control = panel
	for name: String in ["Root", "Panel", "VBox"]:
		var next := Control.new()
		next.name = name
		at.add_child(next)
		at = next
	var header := HBoxContainer.new()
	header.name = "Header"
	at.add_child(header)
	var body := HBoxContainer.new()
	body.name = "Body"
	at.add_child(body)
	var page: Node = HousePage.attach(panel, flags)
	assert_not_null(page, "the page finds its place")
	assert_not_null(header.get_node_or_null(^"HouseTab"), "a House button in the header")
	assert_false(page.call(&"is_shown"), "the pack first")
	page.call(&"toggle")
	assert_true(page.call(&"is_shown") and not body.visible, "the House in place of the rows")
	assert_eq(str((page.call(&"shown") as Dictionary)["title"]), Book.house_name(flags), "it shows the tree")
	page.call(&"toggle")
	assert_true(body.visible, "and the pack again")
	assert_null(HousePage.attach(Control.new(), flags), "a panel laid out otherwise is left alone")
	panel.free()


func test_the_day_turns_at_dawn_and_a_save_is_flags_only() -> void:
	assert_true(Book.crossed_dawn(4.9, 5.1), "a tick over dawn")
	assert_true(Book.crossed_dawn(22.0, 6.5), "a night's sleep")
	assert_false(Book.crossed_dawn(6.0, 20.0), "a day's walk")
	assert_false(Book.crossed_dawn(-1.0, 6.0), "nothing before the first reading")
	var flags: Node = _flags()
	var clock := Clock.new()
	var house := Family.new()
	house._inject(flags, clock, null)
	_home(flags, _willing())
	assert_true(Book.next_day(flags) >= 0, "the House hears the wish through the flag")
	var born: Array = []
	house.born.connect(func(child: Dictionary) -> void: born.append(child))
	for _k: int in 16:
		clock.advance_time(8.0)
	assert_eq(Book.day(flags), 5, "five dawns in five days and a third")
	assert_eq(born.size(), 1, "and the child came with one of them")
	var again: Node = _flags()
	again.restore(flags.all_flags())
	assert_eq(JSON.stringify(Book.children(again)), JSON.stringify(Book.children(flags)), "the same family out of the flags alone")
	assert_eq(Book.day(again), Book.day(flags), "on the same day")
	house.free()
	clock.free()


func test_the_day_plan_keeps_to_the_rooms() -> void:
	var book: Dictionary = Book.data()
	var rooms: Dictionary = book["rooms"]
	var clips: Dictionary = {}
	for row: Array in book["day"]:
		assert_true((row[1] as Array).size() >= 2, "more than one stop from %s on" % str(row[0]))
		for stop: Array in row[1]:
			assert_true(rooms.has(stop[0]), "a room: %s" % str(stop[0]))
			var box: Array = rooms[stop[0]]["box"]
			assert_true(float(stop[1]) >= float(box[0]) and float(stop[1]) <= float(box[2]) and float(stop[2]) >= float(box[1]) and float(stop[2]) <= float(box[3]),
					"%s is inside the %s" % [str(stop), stop[0]])
			clips[str(stop[3])] = true
	for room: String in rooms:
		assert_true(room == "living" or (rooms[room]["doors"] as Dictionary).has("living"), "the %s opens on the living room" % room)
	var asleep: Array = book["asleep"]
	assert_true(Women.in_span(23.0, float(asleep[0]), float(asleep[1])) and not Women.in_span(12.0, float(asleep[0]), float(asleep[1])), "children sleep at night")
	var path: String = MODELS + str(book["builds"]["slight"]["model"])
	if not ResourceLoader.exists(path):
		return
	var model: Node = (load(path) as PackedScene).instantiate()
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in clips.keys() + ["Walk", "Run", "Wave", "Idle"]:
		assert_true(player.has_animation("CharacterArmature|" + clip), "the bodies have the clip %s" % clip)
	model.free()


func test_the_child_bodies_are_children_and_cheap() -> void:
	var book: Dictionary = Book.data()
	assert_eq((book["builds"] as Dictionary).size(), 4, "four builds")
	for id: String in book["builds"]:
		var path: String = MODELS + str(book["builds"][id]["model"])
		assert_true(float(book["builds"][id]["tall"]) < 1.45, "%s: a child's height" % id)
		if not ResourceLoader.exists(path): # assets are not in git: python -I tools/build_children.py
			continue
		var model: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		var head: float = CastLook.rest_of(model, "Head").y
		assert_true(head > 0.85 and head < 1.32, "%s: its head sits at a child's height (%.2f m), in its own proportions" % [id, head])
		var tris: Dictionary = {}
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			var count: int = 0
			for s: int in mesh.get_surface_count():
				count += mesh.surface_get_array_index_len(s) / 3 if mesh is ArrayMesh else 0
			tris[String(node.name)] = count
		for outfit: String in book["outfits"]:
			var worn: int = int(tris.get("Skin", 0)) + int(tris.get("Face", 0)) + maxi(int(tris.get("Braid", 0)), int(tris.get("Tail", 0)))
			for piece: String in book["outfits"][outfit]["parts"]:
				assert_true(tris.has(piece), "%s has the piece %s" % [id, piece])
				worn += int(tris.get(piece, 0))
			assert_true(worn > 3000 and worn < 8000, "%s in a %s: under 8000 triangles (%d)" % [id, outfit, worn])
		model.free()


func test_the_home_gains_things_as_the_family_grows() -> void:
	var book: Dictionary = Book.data()
	var who: String = _willing()
	var none: Array[Node3D] = Things.build(book["things"], {"babes": [], "children": [], "night": false, "banner": {}, "founded": false})
	assert_null(none[0], "nothing indoors before there is a family")
	assert_null(none[1], "nothing by the door either")
	var founded: Array[Node3D] = Things.build(book["things"], {"babes": [], "children": [], "night": false, "banner": Book.banner(_flags()), "founded": true, "house": book["house"]})
	assert_null(founded[0], "a partner alone changes nothing indoors")
	assert_not_null(founded[1], "but the banner and the lantern hang by the door")
	var babe: Dictionary = Book.draw(who, 1)
	var cradle: Array[Node3D] = Things.build(book["things"], {"babes": [babe], "children": [], "night": false, "banner": Book.banner(_flags()), "founded": true, "house": book["house"]})
	assert_not_null(cradle[0], "a cradle for the babe")
	var young: Array = [Book.draw(who, 1), Book.draw(who, 2), Book.draw(who, 3)]
	var by_day: Array[Node3D] = Things.build(book["things"], {"babes": [], "children": young, "night": false, "banner": Book.banner(_flags()), "founded": true, "house": book["house"]})
	var by_night: Array[Node3D] = Things.build(book["things"], {"babes": [], "children": young, "night": true, "banner": Book.banner(_flags()), "founded": true, "house": book["house"]})
	assert_not_null(by_day[0], "toys, pegs, a leaf on the table, stools")
	assert_not_null(by_night[0], "and at night the bedrolls are slept in")
	for made: Array[Node3D] in [founded, cradle, by_day, by_night]:
		for node: Node3D in made:
			if node != null:
				assert_true((node.get_child(0) as GeometryInstance3D).visibility_range_end > 0.0, "%s is not drawn from far off" % node.name)
				node.free()
