extends "res://tests/test_case.gd"
## W23-D: the suits of armour with their capes, the knights' arms, where each is found and what the player has on from
## the first step. assets/ is not in git: what was not built is not measured, but everything that only needs data is.

const Knight := preload("res://scripts/systems/knight_kit.gd")
const Arms := preload("res://scripts/systems/arms_look.gd")
const Models := preload("res://scripts/systems/item_models.gd")
const Sway := preload("res://scripts/systems/cape_sway.gd")
const Field := preload("res://scripts/systems/pickup_field.gd")
const Figure := preload("res://scripts/ui/figure_preview.gd")
const PLAYER := "res://scenes/player/player.tscn"
const PIECES: Array[String] = ["head", "chest", "hands", "legs", "cape"]
const SETS: Array[String] = ["wayfarer", "royal", "ash", "raven", "hoar", "keel", "saint"]
const WEAPONS: Array[String] = ["wayfarer_longsword", "hoar_longsword", "morrow_claymore", "lamplighters_sabre", "twin_vigil", "kiln_tongue", "court_rapier",
		"crescent_hymn", "cinder_fang", "morrow_battle_axe", "twin_moon_axe", "tidebeard_axe", "gatewardens_halberd", "mourners_glaive", "morning_star", "ravens_beak"]
const SHIELDS: Array[String] = ["wayfarer_shield", "morrow_sunshield", "scallop_shield", "saints_mirror"]
## The body that still shows under a full suit: skin, eyes, boots and the fingers.
const BODY := 11300
const DRESSED := 48000

var _items: Dictionary = {}
var _bag: Node
var _flags: Node


func setup() -> void:
	_bag = (load("res://scripts/autoloads/inventory.gd") as GDScript).new()
	_bag._load_definitions()
	_flags = (load("res://scripts/autoloads/flags.gd") as GDScript).new()
	_items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items_gear.json"))
	_items.erase("_comment")


func teardown() -> void:
	_bag.free()
	_flags.free()


func _suit(set_name: String) -> Dictionary:
	var out: Dictionary = {}
	for id: String in _items:
		if _items[id] is Dictionary and str(_items[id].get("set", "")) == set_name:
			out[str(_items[id].get("piece", "cape"))] = id
	return out


func test_seven_suits_are_whole_and_each_has_its_own_cape() -> void:
	for set_name: String in SETS:
		var suit: Dictionary = _suit(set_name)
		assert_eq(suit.size(), PIECES.size(), "%s is dressed from helm to hem" % set_name)
		for piece: String in PIECES:
			assert_true(suit.has(piece), "%s has its %s" % [set_name, piece])
		assert_true(Knight.capes().has(suit.get("cape", "")), "%s: the wardrobe knows its cape" % set_name)


func test_a_dressed_player_is_not_too_heavy() -> void:
	for set_name: String in SETS:
		if not Knight.has(set_name):
			continue
		var all: int = 0
		var shapes: Dictionary = {}
		for piece: String in PIECES:
			var part: MeshInstance3D = Knight.worn({"set": set_name}, piece)
			assert_not_null(part, "%s has a %s in its file" % [set_name, piece])
			if part == null:
				continue
			assert_eq(part.mesh.get_surface_count(), 1, "%s %s is one draw" % [set_name, piece])
			assert_not_null(part.skin, "%s %s moves with the bones" % [set_name, piece])
			all += part.mesh.surface_get_array_index_len(0) / 3
			shapes[piece] = part.mesh.get_aabb().size
			part.free()
		assert_true(all > 15000 and all + BODY <= DRESSED, "%s: %d triangles and the body, %d at most" % [set_name, all, DRESSED])


func test_the_arms_are_built_and_feel_different() -> void:
	var feels: Dictionary = {}
	var weapons: Dictionary = WeaponTable.load_from()
	for id: String in WEAPONS:
		assert_true(_items.has(id) and weapons.has(StringName(id)), "%s is in both books" % id)
		if not weapons.has(StringName(id)):
			continue
		var w: Dictionary = weapons[StringName(id)]
		var key: String = "%.2f %.2f %.2f" % [w["damage_multiplier"], w["speed_multiplier"], w["reach_bonus"]]
		assert_false(feels.has(key), "%s does not feel like %s" % [id, feels.get(key, "")])
		feels[key] = id
	for id: String in WEAPONS + SHIELDS:
		assert_true(str(_items[id].get("lore", "")).length() > 20, "%s has a line to it" % id)
		if not ResourceLoader.exists(Arms.ARMOURY + id + ".glb"):
			continue
		var part: MeshInstance3D = Arms.part(StringName(id))
		var triangles: int = part.mesh.surface_get_array_index_len(0) / 3
		assert_true(triangles >= 700 and triangles <= 5000, "%s has %d triangles" % [id, triangles])
		if id in WEAPONS:
			var box: AABB = part.mesh.get_aabb()
			assert_true(box.position.y < 0.0 and box.end.y > 0.0, "%s passes through the hand" % id)
		part.free()


func test_the_new_files_fit_their_budget() -> void:
	var bytes: int = 0
	for dir: String in [Arms.ARMOURY, Knight.DIR]:
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".import"):
				continue
			var note := ConfigFile.new()
			assert_eq(note.load(dir + file), OK, "%s can be read" % file)
			var kind: String = str(note.get_value("remap", "importer"))
			if kind == "texture":
				assert_eq(int(note.get_value("params", "compress/mode")), 2, "%s is compressed for the card" % file)
			elif kind == "scene":
				assert_true(note.get_value("params", "meshes/generate_lods"), "%s gets simpler far levels" % file)
			for path: String in note.get_value("deps", "dest_files", []):
				bytes += FileAccess.get_file_as_bytes(path).size()
	assert_true(bytes <= 70 * 1048576, "%.1f MB in the pack, 70 at most" % (bytes / 1048576.0))


## Where each thing comes from: lying about, in a chest, from a boss, or on the player's own back.
func test_every_new_thing_has_exactly_one_source() -> void:
	var from: Dictionary = {}
	for entry: Dictionary in Field.load_entries("vale"):
		for item: Variant in ((entry["chest"] as Dictionary).keys() if entry.has("chest") else [entry["item"]]):
			from[str(item)] = (from.get(str(item), []) as Array) + [str(entry["id"])]
	var kinds: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json")) as Dictionary)["kinds"]
	for kind: String in kinds:
		for item: String in (kinds[kind] as Dictionary).get("loot", {}):
			from[item] = (from.get(item, []) as Array) + [kind]
	for site: Dictionary in Field.sites_by_id("vale").values():
		for prop: Dictionary in site.get("props", []):
			var given: Dictionary = prop.get("set", {})
			var held: Array = (given["contents"] as Dictionary).keys() if given.get("contents") is Dictionary else []
			for item: Variant in held + ([given["item"]] if given.has("item") else []):
				from[str(item)] = (from.get(str(item), []) as Array) + [str(site["id"])]
	for item: StringName in PlayerLoadout.FIRST_GEAR.values() + [PlayerLoadout.FIRST]:
		from[String(item)] = (from.get(String(item), []) as Array) + ["the first step"]
	var mine: Array = WEAPONS + SHIELDS
	for set_name: String in SETS:
		mine += _suit(set_name).values()
	assert_eq(mine.size(), 55, "thirty-five pieces, sixteen weapons, four shields")
	for item: String in mine:
		assert_eq((from.get(item, []) as Array).size(), 1, "%s comes from one place (%s)" % [item, from.get(item, [])])


func test_the_first_step_is_taken_in_the_wayfarers_gear() -> void:
	_bag.restore({})
	assert_true(PlayerLoadout.dress(_bag, _flags), "a new traveller is dressed")
	for slot: StringName in PlayerLoadout.FIRST_GEAR:
		var item: StringName = PlayerLoadout.FIRST_GEAR[slot]
		assert_true(_bag.has(item), "%s is in the bag" % item)
		assert_true(_flags.has(StringName("gear/%s/%s" % [slot, item])), "and on")
	assert_true(_bag.has(PlayerLoadout.FIRST), "with the sword")
	var held: Dictionary = _bag.to_dict()
	assert_false(PlayerLoadout.dress(_bag, _flags), "once and no more")
	_flags.clear_flag(&"gear/head/wayfarer_helm")
	PlayerLoadout.dress(_bag, _flags)
	assert_false(_flags.has(&"gear/head/wayfarer_helm"), "what was taken off stays off")
	assert_eq(_bag.to_dict(), held, "and nothing is given twice")


func test_an_old_journey_keeps_what_it_chose_to_wear() -> void:
	_bag.restore({"levy_shortsword": 1, "kettle_helm": 1, "abbots_mace": 1})
	_flags.restore([&"gear/head/kettle_helm", &"gear/weapon/abbots_mace"])
	var said: Array[StringName] = []
	_bag.item_added.connect(func(id: StringName, _n: int) -> void: said.append(id))
	assert_true(PlayerLoadout.dress(_bag, _flags), "the gear is handed over")
	assert_true(_flags.has(&"gear/head/kettle_helm") and not _flags.has(&"gear/head/wayfarer_helm"), "the helm that was chosen stays on")
	assert_true(_flags.has(&"gear/chest/wayfarer_plate"), "a bare chest is not left bare")
	assert_true(_flags.has(&"gear/weapon/abbots_mace") and not _flags.has(&"gear/weapon/wayfarer_longsword"), "and so does the mace")
	assert_eq(said.size(), 0, "nothing is announced")


## The whole way in: the bag and flags of an old journey, a real player, the first gear, then what PlayerGear reads back.
func test_a_cloak_that_was_chosen_stays_on_the_back() -> void:
	for old: bool in [true, false]:
		_bag.restore({"travellers_cloak": 1, "leather_coat": 1} if old else {})
		_flags.restore([&"gear/cloak/travellers_cloak"] if old else [])
		assert_true(PlayerLoadout.dress(_bag, _flags), "the gear is handed over")
		var body: Node = (load(PLAYER) as PackedScene).instantiate()
		var wardrobe: Node = body.get_node(^"Wardrobe")
		wardrobe._inject(_bag)
		wardrobe._ready()
		var gear: Node = body.get_node(^"Gear")
		gear._inject(body, _bag, _flags, null)
		gear.set(&"_torch", null) # not what is asked here, and it is not ready outside a tree
		gear.sync()
		var hopes: StringName = &"travellers_cloak" if old else PlayerLoadout.FIRST_GEAR[&"cloak"]
		assert_eq(gear.worn(&"cloak"), hopes, "worn")
		assert_eq(wardrobe.worn(), hopes, "and drawn")
		body.free()


func test_a_cape_trails_and_never_presses_forward() -> void:
	var sway: Node = Sway.new()
	for _i: int in 120:
		sway.step(1.0 / 60.0, 5.5, 0.0, 0.0)
	assert_true(sway.slope().x > 0.4, "at a run it stands out behind (%.2f)" % sway.slope().x)
	var least: float = 9.0
	for _i: int in 240:
		sway.step(1.0 / 60.0, -3.0, 0.0, 0.0)
		least = minf(least, sway.slope().x)
	assert_true(least >= 0.0, "walking backwards does not push it through the legs (%.3f)" % least)
	for _i: int in 200:
		sway.step(1.0 / 60.0, 0.0, 0.0, 0.0)
	assert_true(sway.slope().x < 0.25, "and at rest it hangs (%.2f)" % sway.slope().x)
	sway.free()


func test_the_figure_costs_nothing_until_it_is_shown() -> void:
	var figure: SubViewportContainer = Figure.new()
	var view: SubViewport = figure.get_child(0) as SubViewport
	assert_false(figure.visible, "put away at first")
	assert_eq(view.render_target_update_mode, SubViewport.UPDATE_DISABLED, "and drawing nothing")
	for kind: String in ["OmniLight3D", "SpotLight3D"]:
		assert_eq(view.find_children("*", kind, true, false).size(), 0, "no lamp that sees only some layers: the engine crashed on one")
	figure.show_figure(null)
	assert_eq(view.render_target_update_mode, SubViewport.UPDATE_DISABLED, "with nobody to show it stays so")
	figure.free()


func test_a_breastplate_hangs_on_a_stand() -> void:
	if not Knight.has("royal"):
		return
	var shown: Node3D = Models.build(&"morrow_plate", _items["morrow_plate"])
	assert_not_null(shown.get_node_or_null(^"Stand"), "on wood")
	assert_true(Models.bounds(shown).size.y > 1.0, "about as high as it is worn")
	shown.free()
