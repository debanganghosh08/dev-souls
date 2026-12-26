extends "res://tests/test_case.gd"
## The homes people live in (W23-C): the kit knows every thing in them, each home has all its rooms, a body can walk to
## everything there is to do, and sitting, sleeping, bathing, cooking and the candles do what their prompts say.

const Reach := preload("res://tests/support_reach.gd")
const Rooms := preload("res://scripts/systems/structures/kit_home_rooms.gd")
const Seat := preload("res://scripts/systems/interactables/seat.gd")
const SleepBed := preload("res://scripts/systems/interactables/sleep_bed.gd")
const Bath := preload("res://scripts/systems/interactables/bath.gd")
const Cook := preload("res://scripts/systems/interactables/cook.gd")
const Candles := preload("res://scripts/systems/interactables/candle_light.gd")
const Light := preload("res://scripts/systems/interactables/home_light.gd")
const FOLDER := "res://data/structures/homes/"
const SCENES := "res://scenes/props/home/"
const OWN := "home_wanderer"
const HALL := "sisters_hall"


class Body extends Node3D:
	signal damaged(amount: float, by: Node)
	var healed: float = 0.0
	var yaw: float = 0.0
	func heal(by: float) -> void: healed += by
	func warp(to: Vector3, turn: float = 0.0) -> void:
		position = to
		yaw = turn
	func hurt() -> void: damaged.emit(1.0, null)


class Clock extends Node:
	var time_of_day: float = 22.0
	func advance_time(by: float) -> void: time_of_day = fposmod(time_of_day + by, 24.0)


func _homes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("layout", "")).begins_with(FOLDER):
			out.append(site)
	return out


func _props(site: Dictionary, scene: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in site.get("props", []):
		if str((raw as Dictionary)["scene"]) == SCENES + scene + ".tscn":
			out.append(raw)
	return out


func _triangles(mesh: ArrayMesh) -> int:
	var n: int = 0
	for s: int in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func test_the_kit_draws_every_thing_of_a_home() -> void:
	for thing: String in Rooms.THINGS:
		var piece: Dictionary = StructureBuilder.make_piece("room", {"scheme": "rose", "seed": 2, "items": [{"k": thing}]}, "t_" + thing)
		assert_false(piece.is_empty(), "the kit knows a room with a %s" % thing)
		var drawn: ArrayMesh = piece.get("drawn", null) as ArrayMesh
		assert_true(drawn != null and drawn.get_surface_count() > 0, "a %s is drawn" % thing)
		for s: int in drawn.get_surface_count():
			assert_not_null(drawn.surface_get_material(s), "%s surface %d has a material" % [thing, s])
		assert_true(_triangles(drawn) < 12000, "%s is light enough (%d)" % [thing, _triangles(drawn)])


func test_there_are_homes_enough_and_each_has_its_rooms_and_its_own_taste() -> void:
	var village: int = 0
	var tastes: Dictionary = {}
	var layouts: Dictionary = {}
	for site: Dictionary in _homes():
		var id: String = str(site["id"])
		var layout: Dictionary = StructureBuilder.load_layout(str(site["layout"]))
		assert_false(layouts.has(site["layout"]), "%s has a layout of its own" % id)
		layouts[site["layout"]] = true
		var has: Dictionary = {}
		var total: int = 0
		for e: Dictionary in layout["pieces"]:
			if str(e["kind"]) != "room":
				continue
			var piece: Dictionary = StructureBuilder.make_piece("room", e["params"], str(e["name"]))
			total += _triangles(piece["drawn"])
			for item: Dictionary in e["params"]["items"]:
				has[item["k"]] = true
				assert_true(Rooms.THINGS.has(item["k"]), "%s: the kit knows %s" % [id, item["k"]])
			if str(e["name"]) in ["room_living", "room_hall"]:
				tastes[e["params"]["scheme"]] = id
		for thing: String in ["settle", "armchair", "table", "cooker", "sink", "larder", "bed", "wardrobe", "tub", "washstand", "privy", "curtains", "rug"]:
			assert_true(has.has(thing), "%s has a %s" % [id, thing])
		for scene: String in ["seat", "sleep_bed", "bath", "cook", "candles", "wardrobe", "home_light"]:
			assert_true(_props(site, scene).size() > 0, "%s: %s" % [id, scene])
		assert_true(total < (260000 if id == HALL else 130000), "%s: %d triangles of furniture" % [id, total])
		print("W23 HOME %s furniture tris=%d" % [id, total])
		if id.begins_with("hollowmere"):
			village += 1
	assert_true(village >= 8, "at least eight homes in the village (%d)" % village)
	assert_true(tastes.size() >= village + 1, "no two homes share their colours (%d)" % tastes.size())
	assert_true(layouts.has(FOLDER + HALL + ".json"), "the Sisterhood has its hall")


func test_one_can_walk_to_everything_there_is_to_do() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var ids: Dictionary = {}
	for site: Dictionary in _homes():
		var reach := Reach.new()
		reach.survey(site, hf)
		for raw: Variant in site["props"]:
			var prop: Dictionary = raw
			var id: String = str((prop.get("set", {}) as Dictionary).get("id", ""))
			if id != "":
				assert_false(ids.has(id), "%s is there once" % id)
				ids[id] = true
			if not str(prop["scene"]).begins_with(SCENES) or str(prop["scene"]).ends_with("home_light.tscn"):
				continue
			var at := Vector3(float(prop["at"][0]), float(prop["at"][1]), float(prop["at"][2]))
			var near: float = INF
			for key: Vector3i in reach.reached:
				var spot: Vector3 = reach.reached[key]["at"]
				if absf(spot.y - at.y) < 0.9:
					near = minf(near, Vector2(spot.x - at.x, spot.z - at.z).length())
			assert_true(near < 2.3, "%s can be walked to (%.2f m)" % [id, near])


func test_a_seat_holds_whoever_sits_and_puts_them_back() -> void:
	var seat := Seat.new()
	seat.position = Vector3(3, 0.12, 1)
	var who := Body.new()
	who.position = Vector3(3, 0.12, 2)
	seat._on_interact(who)
	assert_true(seat.is_taken(), "somebody sits")
	assert_eq(who.position, seat.position, "on the seat")
	assert_false(who.is_physics_processing(), "and stays there")
	assert_eq(seat.prompt_text(), "Stand up", "the prompt offers to get up")
	seat._on_interact(who)
	assert_false(seat.is_taken(), "the seat is free again")
	assert_eq(who.position, Vector3(3, 0.12, 2), "they stand where they stood")
	assert_true(who.is_physics_processing(), "and can walk")
	seat._on_interact(who)
	who.hurt()
	assert_false(seat.is_taken(), "a blow brings one to one's feet")
	seat.free()
	who.free()


func test_a_bed_is_yours_or_offered() -> void:
	var own: int = 0
	for site: Dictionary in _homes():
		for prop: Dictionary in _props(site, "sleep_bed"):
			var values: Dictionary = prop["set"]
			assert_eq(str(values["home"]), str(site["id"]), "a bed knows its home")
			assert_eq(bool(values.get("own", false)), str(site["id"]) == OWN, "only the cottage's bed is the player's own")
			assert_true(bool(values.get("own", false)) or str(values.get("whose", "")) != "", "%s: the prompt says whose bed it is" % values["id"])
			own += int(bool(values.get("own", false)))
	assert_eq(own, 1, "one bed of one's own")
	var bed := SleepBed.new()
	bed.home = &"nowhere"
	bed.whose = "the miller"
	assert_eq(String(bed.lodging_flag()), "lodging/nowhere", "the flag B sets")
	assert_false(bed.can_interact(), "not without being asked")
	assert_eq(bed.prompt_text(), "The bed of the miller", "says whose")
	bed.own = true
	assert_true(bed.can_interact(), "one's own")
	var clock := Clock.new()
	bed._inject_game(clock)
	var who := Body.new()
	var told: Array = []
	bed.rested.connect(func(by: Node) -> void: told.append(by))
	bed._sleep(who)
	assert_true(absf(clock.time_of_day - SleepBed.MORNING) < 0.01, "it is morning (%.2f)" % clock.time_of_day)
	assert_true(who.healed > 1000.0 and told == [who], "rested")
	bed.free()
	who.free()
	clock.free()


func test_a_bath_washes_and_a_supper_warms() -> void:
	var who := Body.new()
	var skin := MeshInstance3D.new()
	skin.mesh = BoxMesh.new()
	var worn := ShaderMaterial.new()
	worn.shader = Shader.new()
	worn.shader.code = "shader_type spatial; uniform float grime = 0.5;"
	worn.set_shader_parameter(&"grime", 0.8)
	skin.set_surface_override_material(0, worn)
	who.add_child(skin)
	skin.owner = who
	var bath := Bath.new()
	bath._wash(who)
	assert_true(float(worn.get_shader_parameter(&"grime")) < 0.2, "the road's dirt is off")
	assert_true(who.healed > 0.0 and who.healed < 60.0, "a small heal")
	Cook.forget()
	var clock := Clock.new()
	clock.time_of_day = 12.0
	var cook := Cook.new()
	cook._inject_game(clock)
	assert_true(cook.can_interact(), "hungry")
	who.healed = 0.0
	cook._on_interact(who)
	assert_true(who.healed > 0.0, "a warm meal heals")
	assert_false(cook.can_interact(), "and lasts a while")
	clock.time_of_day = 16.5
	assert_true(cook.can_interact(), "hungry again by evening")
	Cook.forget()
	for n: Node in [who, bath, cook, clock]:
		n.free()


func test_candles_say_what_a_hand_would_do_and_day_goes_at_night() -> void:
	var tray := Candles.new()
	tray.id = &"t"
	assert_eq(tray.prompt_text(), "Put out the candles", "they burn at first")
	tray.free()
	assert_true(Light.share(12.0) > 0.9, "noon comes in at the window")
	assert_true(Light.share(0.0) < 0.05, "midnight does not")
