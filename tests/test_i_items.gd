extends "res://tests/test_case.gd"
## I-ITEMS: the gear catalogue, the torch in the left hand, the quick slot and what lies about in the Vale.
## The real player scene is wired by hand to its own Game, Flags, Inventory and SaveGame (the runner's autoloads
## have not started yet), so an effect is measured where a player would feel it: in the blow, the fall, the
## light, and not in the function that computes it.

const PLAYER := "res://scenes/player/player.tscn"
const Models := preload("res://scripts/systems/item_models.gd")
const Stats := preload("res://scripts/systems/gear_stats.gd")
const Thrown := preload("res://scripts/systems/thrown_item.gd")
const Field := preload("res://scripts/systems/pickup_field.gd")
const Reach := preload("res://tests/support_reach.gd")
const Loadout := preload("res://scripts/systems/player_loadout.gd")
const GEAR := "res://data/items_gear.json"
const SLOT := "user://test_i_items_slot.json"
const FRAME := 1.0 / 60.0

var _game: Node
var _flags: Node
var _inventory: Node
var _save: Node
var _player: PlayerController
var _gear: Node
var _torch: Node3D
var _items: Dictionary = {}


func setup() -> void:
	_flags = (load("res://scripts/autoloads/flags.gd") as GDScript).new()
	_inventory = (load("res://scripts/autoloads/inventory.gd") as GDScript).new()
	_inventory._load_definitions()
	_game = (load("res://scripts/autoloads/game.gd") as GDScript).new()
	_save = (load("res://scripts/autoloads/save_game.gd") as GDScript).new()
	_save._inject(_flags, _inventory, _game)
	_game._inject(_save)
	_save.use_slot_path(SLOT)
	for id: Variant in JSON.parse_string(FileAccess.get_file_as_string(GEAR)):
		if not str(id).begins_with("_"):
			_items[id] = _inventory.definition(StringName(str(id)))


func teardown() -> void:
	_drop()
	_save.delete()
	for node: Node in [_save, _game, _inventory, _flags]:
		node.free()


# A new player with nothing on and nothing held.
func _fresh() -> void:
	_drop()
	_flags.restore([])
	_inventory.restore({})
	_game.state = _game.State.PLAYING
	_game.time_of_day = 12.0
	_stand()


# What the scene's own _ready calls do, in their order, with this test's autoloads.
func _stand() -> void:
	_player = (load(PLAYER) as PackedScene).instantiate() as PlayerController
	_gear = _player.get_node(^"Gear")
	_torch = _player.get_node(^"OffhandTorch") as Node3D
	_player.set(&"_gear", _gear)
	_player._inject(_game, _inventory)
	_player.get_stamina().reset()
	var melee: Melee = _player.get_node(^"Melee") as Melee
	melee.set(&"_weapons", WeaponTable.load_from())
	melee._inject(_game, _inventory, _player.get_stamina(), _player)
	_torch._inject(_player, melee, _flags)
	_gear._inject(_player, _inventory, _flags, _game)
	_save.loaded.connect(_gear.sync)
	_gear.sync()


func _drop() -> void:
	if _player != null:
		if _save.loaded.is_connected(_gear.sync):
			_save.loaded.disconnect(_gear.sync)
		_player.free()
		_player = null


func assert_almost_eq(a: float, b: float, slack: float, message: String) -> void:
	assert_true(absf(a - b) <= slack, "%s (expected %.4f, got %.4f)" % [message, b, a])


func _of_kind(kind: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in _items:
		if str(_items[id].get("kind", "")) == kind:
			out.append(id)
	return out


# --- the catalogue ----------------------------------------------------------------------------------------

func test_the_catalogue_is_as_big_as_it_says_and_every_id_resolves() -> void:
	assert_true(_items.size() >= 60, "at least sixty new entries (%d)" % _items.size())
	for want: Array in [["weapon", 12], ["shield", 3], ["armour", 8], ["consumable", 8], ["ring", 8], ["key", 2], ["curio", 5], ["writing", 5]]:
		assert_true(_of_kind(want[0]).size() >= int(want[1]), "%d or more of %s (%d)" % [want[1], want[0], _of_kind(want[0]).size()])
	var names: Dictionary = {}
	for id: String in _items:
		var d: Dictionary = _items[id]
		assert_false(d.is_empty(), "%s resolves in the Inventory autoload" % id)
		assert_true(str(d.get("name", "")) != "" and str(d.get("lore", "")).length() > 10, "%s has a name and a line" % id)
		assert_false(names.has(d.get("name")), "%s shares its name with nothing" % id)
		names[d.get("name")] = true
		var label: String = InventoryRows.kind_label(str(d["kind"]))
		assert_true(label != "" and not label.begins_with("kind_"), "%s is filed under a heading" % id)
		var works: bool = str(d.get("effect", "")) != ""
		assert_eq(works, not str(d["kind"]) in ["curio", "writing"], "%s says what it does when it does something" % id)


func test_every_item_has_a_picture_even_with_no_downloaded_model() -> void:
	for id: Variant in _inventory.all_definitions():
		var d: Dictionary = _inventory.definition(id)
		var bare: Dictionary = d.duplicate(true)
		if bare.has("look"):
			(bare["look"] as Dictionary).erase("model")
		for version: Dictionary in [d, bare]:
			var node: Node3D = Models.build(StringName(str(id)), version)
			var box: AABB = Models.bounds(node)
			var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
			assert_true(longest > 0.015 and longest < 3.5, "%s is a thing of a sensible size (%.2f m)" % [id, longest])
			node.free()


func test_weapons_feel_different_and_say_so() -> void:
	_fresh()
	var melee: Melee = (_player.get_node(^"Melee") as Melee)
	_inventory.add(&"sword")
	melee.equip(&"sword")
	var sword_damage: float = melee.damage_for(false)
	var sword_windup: float = melee.windup_time(false)
	var feels: Dictionary = {}
	for id: String in _of_kind("weapon"):
		_inventory.add(StringName(id))
		assert_true(_gear.equip(StringName(id)), "%s goes in the hand" % id)
		assert_eq(melee.equipped(), StringName(id), "%s is the one that swings" % id)
		var damage: float = melee.damage_for(false) / sword_damage
		var speed: float = sword_windup / melee.windup_time(false)
		var text: String = str(_items[id]["effect"])
		assert_true(text.contains("Damage %d%%" % roundi(damage * 100.0)), "%s: damage is what it says (%.2f)" % [id, damage])
		assert_true(text.contains("speed %d%%" % roundi(speed * 100.0)), "%s: speed is what it says (%.2f)" % [id, speed])
		assert_true(text.contains("reach %.1f m" % melee.effective_reach()), "%s: reach is what it says (%.2f)" % [id, melee.effective_reach()])
		assert_true(text.contains("stagger %.2f s" % melee.stagger_time(false)), "%s: stagger is what it says" % id)
		assert_eq(text.contains("Two hands"), melee.weapon_stat(&"two_handed", 0.0) > 0.0, "%s: two hands or one" % id)
		var feel: String = "%.2f/%.2f/%.1f/%.2f" % [damage, speed, melee.effective_reach(), melee.stagger_time(false)]
		assert_false(feels.has(feel), "%s is not %s again" % [id, feels.get(feel, "")])
		feels[feel] = id


# --- what is worn -----------------------------------------------------------------------------------------

func test_armour_takes_its_defence_off_every_blow() -> void:
	for id: String in _of_kind("armour"):
		_fresh()
		var foe := Node3D.new()
		_inventory.add(StringName(id))
		assert_true(_gear.is_worn(StringName(id)), "%s goes on when it is picked up" % id)
		var defence: float = float(_items[id]["defence"])
		assert_true(str(_items[id]["effect"]).contains("Defence %d" % int(defence)), "%s says its defence" % id)
		assert_almost_eq(_player.take_damage(50.0, foe), 50.0 * (1.0 - defence / 100.0), 0.01, "%s: a blow of 50" % id)
		_gear.take_off(StringName(id))
		assert_almost_eq(float(_gear.defence()), 0.0, 0.001, "%s comes off again" % id)
		foe.free()
	_fresh()
	for id: String in ["castellans_helm", "castellans_breastplate", "iron_gauntlets", "iron_greaves", "slate_ring"]:
		_inventory.add(StringName(id))
	assert_almost_eq(float(_gear.defence()), 46.0, 0.001, "a full suit and the slate ring add up")
	assert_almost_eq(Stats.through_armour(100.0, 500.0), 40.0, 0.001, "nobody is ever more than sixty per cent safe")
	var health: float = _player.get_health().current
	_player.take_damage(10.0, null)
	assert_almost_eq(health - _player.get_health().current, 10.0, 0.001, "a fall is not a blow: armour does nothing for it")


func test_shields_stop_the_front_and_not_the_back() -> void:
	for id: String in _of_kind("shield"):
		_fresh()
		_inventory.add(StringName(id))
		assert_eq(_gear.worn(&"shield"), StringName(id), "%s goes on the arm" % id)
		var foe := Node3D.new()
		foe.position = _player.position - _player.basis.z * 1.5
		assert_almost_eq(float(_gear.incoming(40.0, foe)), 40.0, 0.001, "%s does nothing until it is raised" % id)
		_gear.step(FRAME, true)
		assert_true(_gear.is_guarding(), "the guard key raises %s" % id)
		var block: float = float(_items[id]["block"])
		assert_almost_eq(float(_gear.incoming(40.0, foe)), 40.0 * (1.0 - block), 0.001, "%s stops its share from the front" % id)
		assert_true(str(_items[id]["effect"]).contains("%d%%" % roundi(block * 100.0)), "%s says its share" % id)
		assert_almost_eq(float(_gear.pace()), float(_items[id]["pace"]), 0.001, "%s slows the walk" % id)
		assert_false((_player.get_node(^"Melee") as Melee).try_attack(false), "no swinging from behind %s" % id)
		foe.position = _player.position + _player.basis.z * 1.5
		assert_almost_eq(float(_gear.incoming(40.0, foe)), 40.0, 0.001, "%s is no help from behind" % id)
		_gear.step(FRAME, false)
		assert_false(_gear.is_guarding(), "letting go lowers %s" % id)
		foe.free()


func test_every_ring_does_what_it_says() -> void:
	# ring -> [stat key, what the text must contain]
	var claims: Dictionary = {
		"ember_ring": ["max_health", 25.0, "+25"], "slate_ring": ["defence", 8.0, "+8"],
		"last_wall_ring": ["low_health_damage", 1.35, "35%"], "lamplighters_ring": ["torch", 1.35, "35%"],
		"eel_ring": ["swim_speed", 1.35, "35%"], "drowned_ring": ["swim_drain", 0.5, "half"], "thatchers_ring": ["fall_damage", 0.5, "half"],
		"hush_ring": ["noise", 0.6, "60%"], "tick_bone_ring": ["heal_on_hit", 3.0, "3 health"], "bakers_ring": ["healing", 1.3, "30%"],
		"thiefs_knot": ["swing_speed", 1.1, "10%"],
	}
	assert_eq(claims.size(), _of_kind("ring").size(), "every ring is claimed for here")
	for id: String in claims:
		_fresh()
		var claim: Array = claims[id]
		_inventory.add(StringName(id))
		assert_true(_gear.is_worn(StringName(id)), "%s goes on" % id)
		assert_almost_eq(float(_gear.stat(claim[0])), float(claim[1]), 0.0001, "%s moves %s" % [id, claim[0]])
		assert_true(str(_items[id]["effect"]).contains(claim[2]), "%s says %s" % [id, claim[2]])
	# And each of those numbers is felt where it should be.
	_fresh()
	var full: float = _player.get_health().max_value
	var fall: float = _player.fall_damage_for(12.0)
	var reach: float = _torch.reach()
	var melee: Melee = (_player.get_node(^"Melee") as Melee)
	_inventory.add(&"sword")
	melee.equip(&"sword")
	var blow: float = melee.current_damage()
	var windup: float = melee.windup_time(false)
	_wear(["ember_ring", "thatchers_ring"])
	assert_almost_eq(_player.get_health().max_value, full + 25.0, 0.001, "ember ring: more health to lose")
	assert_almost_eq(_player.fall_damage_for(12.0), fall * 0.5, 0.001, "thatcher's ring: half the fall")
	_wear(["lamplighters_ring", "thiefs_knot"])
	assert_almost_eq(_player.get_health().max_value, full, 0.001, "and the ember ring's health goes with it")
	assert_almost_eq(_torch.reach(), reach * 1.35, 0.001, "lamplighter's ring: a longer light")
	assert_almost_eq(melee.windup_time(false), windup / 1.1, 0.0001, "thief's knot: a quicker arm")
	_wear(["last_wall_ring", "hush_ring"])
	assert_almost_eq(melee.current_damage(), blow, 0.001, "last wall ring: nothing while whole")
	assert_almost_eq(_player.noise_factor(), 0.6, 0.001, "hush ring: the player answers for it, and Creature asks")
	_player.take_damage(_player.get_health().max_value * 0.75, null)
	assert_almost_eq(melee.current_damage(), blow * 1.35, 0.001, "last wall ring: harder when low")
	_wear(["tick_bone_ring", "bakers_ring"])
	var low: float = _player.get_health().current
	melee.hit_landed.emit(null, 10.0)
	assert_almost_eq(_player.get_health().current, low + 3.0, 0.001, "tick-bone ring: a blow gives a little back")
	low = _player.get_health().current
	_inventory.add(&"heel_of_bread")
	assert_true(_gear.use(&"heel_of_bread"), "the bread is eaten")
	assert_almost_eq(_player.get_health().current, low + 26.0, 0.001, "baker's ring: twenty is twenty-six")


func _wear(rings: Array) -> void:
	for slot: StringName in [&"ring1", &"ring2"]:
		_gear.take_off(_gear.worn(slot))
	for id: String in rings:
		_inventory.add(StringName(id))
		_gear.equip(StringName(id))


func test_a_quiet_ring_is_what_a_creature_sees_by() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/systems/creature.gd")
	assert_true(source.contains("sight_range * _player_noise()"), "Creature's sight goes through the player's noise")
	assert_true(source.contains("&\"noise_factor\""), "and asks the player for it")


# --- what is used -----------------------------------------------------------------------------------------

func test_every_consumable_does_what_it_says() -> void:
	var tried: Array[String] = []
	var heals: Dictionary = {}
	for id: String in _of_kind("consumable"):
		var use: Dictionary = _items[id]["use"]
		var text: String = str(_items[id]["effect"])
		_fresh()
		_inventory.add(StringName(id), 2)
		assert_eq(_gear.quick(), StringName(id), "%s takes the empty quick slot" % id)
		match str(use["effect"]):
			"heal":
				assert_false(_gear.use_quick(), "%s is not wasted on the whole" % id)
				assert_eq(_inventory.count(StringName(id)), 2, "and none is spent")
				_player.take_damage(95.0, null)
				assert_true(_gear.use_quick(), "%s is used" % id)
				var healed: float = _player.get_health().current - 5.0
				assert_almost_eq(healed, minf(float(use["amount"]), 95.0), 0.001, "%s heals its amount" % id)
				heals[healed] = true
				assert_true(text.contains("all") if healed >= 95.0 else text.contains("%d health" % int(healed)), "%s says so" % id)
			"regen":
				_player.take_damage(95.0, null)
				assert_true(_gear.use_quick(), "%s is used" % id)
				_run_for(float(use["seconds"]) + 0.5)
				assert_almost_eq(_player.get_health().current, 5.0 + float(use["amount"]), 0.6, "%s heals over its time" % id)
				assert_true(text.contains("%d health over %d seconds" % [int(use["amount"]), int(use["seconds"])]), "%s says so" % id)
			"tonic":
				assert_true(_gear.use_quick(), "%s is used" % id)
				assert_almost_eq(float(_gear.stat("swim_drain")), 0.5, 0.001, "%s halves what swimming costs" % id)
				assert_almost_eq(_player.stamina_fraction(), 1.0, 0.001, "and the gauge is full")
				assert_true(text.contains("90 seconds"), "%s says so" % id)
			"weapon_fire":
				assert_false(_gear.use_quick(), "%s wants a weapon" % id)
				_inventory.add(&"sword")
				(_player.get_node(^"Melee") as Melee).equip(&"sword")
				var plain: float = (_player.get_node(^"Melee") as Melee).current_damage()
				assert_true(_gear.use_quick(), "%s is used" % id)
				assert_almost_eq((_player.get_node(^"Melee") as Melee).current_damage(), plain + float(use["amount"]), 0.001, "%s adds its fire" % id)
				_run_for(float(use["seconds"]) + 0.5)
				assert_almost_eq((_player.get_node(^"Melee") as Melee).current_damage(), plain, 0.001, "and burns out")
				assert_true(text.contains("%d seconds" % int(use["seconds"])) and text.contains("%d more damage" % int(use["amount"])), "%s says so" % id)
			"torch_oil":
				var reach: float = _torch.reach()
				assert_true(_gear.use_quick(), "%s is used" % id)
				assert_almost_eq(_torch.reach(), reach * float(use["amount"]), 0.001, "%s lengthens the light" % id)
				assert_true(text.contains("%d%%" % roundi((float(use["amount"]) - 1.0) * 100.0)), "%s says so" % id)
			"ward":
				assert_true(_gear.use_quick(), "%s is used" % id)
				assert_almost_eq(float(_gear.defence()), float(use["amount"]), 0.001, "%s hardens the skin" % id)
				_run_for(float(use["seconds"]) + 0.5)
				assert_almost_eq(float(_gear.defence()), 0.0, 0.001, "and wears off")
				assert_true(text.contains("+%d for %d seconds" % [int(use["amount"]), int(use["seconds"])]), "%s says so" % id)
			"feather":
				var fall: float = _player.fall_damage_for(12.0)
				assert_true(_gear.use_quick(), "%s is used" % id)
				assert_almost_eq(_player.fall_damage_for(12.0), fall * 0.25, 0.001, "%s softens a fall to a quarter" % id)
				assert_true(text.contains("quarter"), "%s says so" % id)
			"throw":
				assert_true(_gear.use_quick(), "%s is thrown" % id)
				var flight: Node3D = Thrown.new()
				flight.setup(StringName(id), _items[id], _player)
				var target := Damageable.new()
				target.max_health = 200.0
				target.sync_health()
				assert_eq(flight.strike(target), 1, "%s lands" % id)
				assert_almost_eq(200.0 - target.health.current, float(use["damage"]), 0.001, "%s does its damage" % id)
				assert_true(text.contains("%d damage" % int(use["damage"])), "%s says so" % id)
				target.free()
			_:
				assert_true(false, "%s has an effect nobody implements: %s" % [id, use["effect"]])
		assert_eq(_inventory.count(StringName(id)), 1, "one %s is gone" % id)
		if _gear.quick_cooldown() > 0.0:
			assert_false(_gear.use_quick(), "not twice in the same breath")
		tried.append(id)
	assert_true(tried.size() >= 8 and heals.size() >= 4, "%d consumables, %d strengths of healing" % [tried.size(), heals.size()])


func _run_for(seconds: float) -> void:
	for _i: int in int(ceilf(seconds / 0.1)):
		_gear.step(0.1)


func test_a_throw_reaches_what_it_is_thrown_at_and_a_burst_fades() -> void:
	var from := Vector3(0.0, 1.45, 0.0)
	for to: Vector3 in [Vector3(0, 0.6, -6), Vector3(5, 3.0, -7), Vector3(-8, -2.0, 3)]:
		var v: Vector3 = Thrown.velocity_to(from, to, 18.0)
		var t: float = Vector2(to.x, to.z).length() / Vector2(v.x, v.z).length()
		var end: Vector3 = from + v * t + Vector3.DOWN * 0.5 * Thrown.GRAVITY * t * t
		assert_true(end.distance_to(to) < 0.05, "it comes down on %s (%s)" % [to, end])
	assert_almost_eq(Thrown.burst_damage(45.0, 2.8, 0.5), 45.0, 0.001, "all of it in the middle")
	assert_almost_eq(Thrown.burst_damage(45.0, 2.8, 2.8), 15.0, 0.001, "a third at the rim")
	assert_almost_eq(Thrown.burst_damage(45.0, 2.8, 2.9), 0.0, 0.001, "nothing past it")


func test_the_quick_slot_turns_and_empties() -> void:
	_fresh()
	assert_eq(_gear.quick(), &"", "nothing held, nothing ready")
	_inventory.add(&"heel_of_bread")
	_inventory.add(&"ash_ward", 3)
	assert_eq(_gear.quick(), &"heel_of_bread", "the first food found is ready")
	_gear.next_quick()
	assert_eq(_gear.quick(), &"ash_ward", "R turns to the next")
	assert_eq(_gear.quick_count(), 3, "and counts it")
	_gear.next_quick()
	assert_eq(_gear.quick(), &"heel_of_bread", "and round again")
	_player.take_damage(50.0, null)
	assert_true(_gear.use_quick(), "Q eats it")
	assert_eq(_gear.quick(), &"ash_ward", "the last one gone, the next thing steps up")
	for action: String in ["torch", "use_quick", "next_quick", "guard"]:
		assert_true(InputMap.has_action(action) or ProjectSettings.has_setting("input/" + action), "the %s key is bound" % action)


# --- the torch in the left hand ---------------------------------------------------------------------------

func _torch_for(seconds: float) -> void:
	for _i: int in int(ceilf(seconds / 0.05)):
		_torch.step(0.05)


func test_the_torch_is_owned_from_the_start_and_leaves_the_right_hand_alone() -> void:
	_fresh()
	assert_false(_torch.is_raised(), "a journey starts with it lowered")
	_inventory.add(&"sword")
	(_player.get_node(^"Melee") as Melee).equip(&"sword")
	_torch.toggle()
	assert_true(_torch.is_raised(), "one key raises it, with no torch in the bag")
	assert_eq((_player.get_node(^"Melee") as Melee).equipped(), &"sword", "and the sword stays where it was")
	assert_true(absf(_torch.reach() - 14.0) < 2.0, "it lights about fourteen metres (%.1f)" % _torch.reach())
	var light: OmniLight3D = _torch.light()
	assert_true(light.light_color.r > light.light_color.b * 1.5, "warm")
	assert_true(light.light_volumetric_fog_energy > 1.0, "and it shows in fog")
	assert_almost_eq(_torch.daylight_share(23.0, 0.45), 1.0, 0.001, "all of it by night")
	assert_almost_eq(_torch.daylight_share(12.0, 0.45), 0.45, 0.001, "less than half of it to eyes used to noon")
	_torch.toggle()
	assert_false(_torch.is_raised(), "the same key lowers it")


class Body extends Node3D:
	var swimming: bool = false
	var guarding: bool = false
	func is_swimming() -> bool: return swimming
	func is_guarding() -> bool: return guarding


class Arms extends Node:
	var state: String = "IDLE"
	var two: float = 0.0
	func state_name() -> String: return state
	func weapon_stat(_key: StringName, _fallback: float) -> float: return two


func test_water_a_shield_and_two_hands_put_the_torch_away_and_it_comes_back() -> void:
	var torch: Node3D = (load("res://scripts/systems/offhand_torch.gd") as GDScript).new()
	var body := Body.new()
	var arms := Arms.new()
	var flags: Node = (load("res://scripts/autoloads/flags.gd") as GDScript).new()
	torch._inject(body, arms, flags)
	_torch = torch
	torch.set_raised(true)
	_torch_for(2.0)
	assert_true(torch.is_lit(), "raised and burning")
	body.swimming = true
	torch.step(FRAME)
	assert_false(torch.is_lit(), "out the moment the player swims")
	assert_true(torch.is_raised(), "but still wanted")
	_torch_for(1.0)
	body.swimming = false
	_torch_for(2.0)
	assert_true(torch.is_lit(), "and lit again ashore with no key pressed")
	body.guarding = true
	assert_eq(torch.stowed_by(), "shield", "a raised shield needs the hand")
	_torch_for(1.0)
	assert_false(torch.is_lit(), "so the torch goes down")
	body.guarding = false
	arms.state = "ACTIVE"
	_torch_for(0.5)
	assert_eq(torch.stowed_by(), "", "a one-handed swing leaves it up")
	arms.two = 1.0
	_torch_for(0.5)
	assert_eq(torch.stowed_by(), "swing", "a two-handed one takes the hand")
	arms.state = "IDLE"
	_torch_for(4.0)
	assert_true(torch.is_lit(), "and gives it back")
	_torch = null
	for node: Node in [torch, body, arms, flags]:
		node.free()


func test_the_hint_comes_once_and_only_at_night() -> void:
	_fresh()
	var said: Array[String] = []
	_gear.notice.connect(func(text: String) -> void: said.append(text))
	_run_for(10.0)
	assert_eq(said.size(), 0, "nothing by day")
	_game.time_of_day = 23.0
	_run_for(20.0)
	assert_eq(said.size(), 1, "once in the dark")
	assert_true(said.size() == 1 and said[0].contains("T"), "and it names the key")
	_gear.sync()
	_run_for(20.0)
	assert_eq(said.size(), 1, "never again on that journey")


# --- the save ---------------------------------------------------------------------------------------------

func test_what_is_worn_ready_and_raised_comes_back_from_the_save() -> void:
	_fresh()
	for id: String in ["keel_longsword", "keel_kite", "kettle_helm", "castellans_breastplate", "hush_ring", "ember_ring", "ash_ward", "red_tincture"]:
		_inventory.add(StringName(id))
	_gear.equip(&"keel_longsword")
	_gear.equip(&"red_tincture")
	_torch.set_raised(true)
	var worn: Dictionary = (_gear.get(&"_worn") as Dictionary).duplicate()
	assert_true(worn.size() >= 7, "a good deal is worn (%d)" % worn.size())
	assert_true(_save.save(), "the slot is written")
	_drop()
	_flags.restore([])
	_inventory.restore({})
	_stand()
	assert_eq((_gear.get(&"_worn") as Dictionary).size(), 0, "a blank player wears nothing")
	assert_true(_save.load_slot(), "the slot loads")
	_game.state = _game.State.PLAYING
	assert_eq(_gear.get(&"_worn"), worn, "everything is back where it was")
	assert_eq((_player.get_node(^"Melee") as Melee).equipped(), &"keel_longsword", "the sword is in the hand")
	assert_true(_torch.is_raised(), "and the torch is up")
	assert_almost_eq(_player.get_health().max_value, 125.0, 0.001, "the ring's health counts at once")


# --- what lies about --------------------------------------------------------------------------------------

func test_the_vale_holds_every_new_thing_and_every_lock_a_key() -> void:
	var entries: Array[Dictionary] = Field.load_entries("vale")
	assert_true(entries.size() >= 40, "at least forty places (%d)" % entries.size())
	var ids: Dictionary = {}
	var found: Dictionary = {}
	var regions: Dictionary = {}
	for entry: Dictionary in entries:
		var id: String = str(entry["id"])
		assert_false(ids.has(id), "%s is the only one of its name" % id)
		ids[id] = true
		regions["farrow" if id.begins_with("farrow") else ("keel" if id.begins_with("keel") else "vale")] = true
		var held: Array = (entry["chest"] as Dictionary).keys() if entry.has("chest") else [entry["item"]]
		for item: String in held:
			assert_false(_inventory.definition(StringName(item)).is_empty(), "%s holds a real thing (%s)" % [id, item])
			assert_true(_items.has(item) or id.begins_with("quest_"), "%s leaves the story finds that stand in the sites where they are (%s)" % [id, item])
			found[item] = str(entry.get("needs", ""))
	assert_eq(regions.size(), 3, "the Vale, Farrow and the Keel all have some")
	# A boss's own weapon lies nowhere: it falls with the boss, who has to stand somewhere to be fought.
	var kinds: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json")) as Dictionary)["kinds"]
	var posted: String = FileAccess.get_file_as_string("res://data/spawns/vale.json")
	for kind: String in kinds:
		if (kinds[kind] as Dictionary).has("boss") and posted.contains("\"%s\"" % kind):
			for item: String in (kinds[kind] as Dictionary).get("loot", {}):
				found[item] = ""
	# What is worn from the first step lies nowhere else.
	for item: StringName in Loadout.FIRST_GEAR.values() + [Loadout.FIRST]:
		assert_false(found.has(String(item)), "%s has one source, the start" % item)
		found[String(item)] = ""
	for item: String in _items:
		assert_true(found.has(item), "%s can be found somewhere" % item)
	for key: String in _of_kind("key"):
		assert_true(found.values().has(key), "%s opens something" % key)
		assert_eq(str(found.get(key, "?")), "", "and is not locked away itself")


func test_every_one_of_them_lies_where_a_person_can_walk_to_it() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var sites: Dictionary = Field.sites_by_id("vale")
	var by_site: Dictionary = {}
	for entry: Dictionary in Field.load_entries("vale"):
		var site: String = str(entry.get("site", ""))
		if site != "":
			assert_true(sites.has(site), "%s names a site that exists (%s)" % [entry["id"], site])
		if not by_site.has(site):
			by_site[site] = []
		by_site[site].append(entry)
		var at: Transform3D = Field.place(entry, sites, hf)
		assert_false(hf.is_underwater(at.origin.x, at.origin.z) and at.origin.y <= hf.height_at(at.origin.x, at.origin.z) + 0.1, "%s is not under water" % entry["id"])
		if site == "":
			assert_true(hf.slope_at(at.origin.x, at.origin.z) < 40.0, "%s lies on ground that can be stood on" % entry["id"])
	for site: String in by_site:
		# The catacomb's way in is the chapel's stair, another site: test_w_gates walks it, test_main_quest its things.
		if site == "" or site == "sallow_catacomb" or not sites.has(site):
			continue
		var reach: RefCounted = Reach.new()
		reach.survey(sites[site], hf)
		var others: Array[Vector3] = []
		for raw: Variant in (sites[site] as Dictionary).get("props", []):
			if (raw as Dictionary).has("at") and not str(raw["scene"]).ends_with("ladder.tscn"):
				others.append(Vector3(raw["at"][0], raw["at"][1], raw["at"][2]))
		for entry: Dictionary in by_site[site]:
			var a: Array = entry["at"]
			var spot := Vector3(float(a[0]), float(a[1]) if a.size() >= 3 else 0.0, float(a[a.size() - 1]))
			if a.size() < 3:
				spot.y = reach.ground(Vector2(spot.x, spot.z))
			var floor_at: float = reach.floor_near(spot, 0.2)
			assert_true(floor_at != INF, "%s can be walked to and has a floor under it" % entry["id"])
			assert_true(absf(floor_at - spot.y) < 0.15, "%s neither hangs nor sinks (%.2f m)" % [entry["id"], spot.y - floor_at])
			for other: Vector3 in others:
				assert_true(other.distance_to(spot) > 0.6, "%s is not on top of something else" % entry["id"])
			others.append(spot)


## The walk above is only worth something if it can say no.
func test_the_reach_survey_refuses_what_nobody_can_stand_on() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var sites: Dictionary = Field.sites_by_id("vale")
	var tower: RefCounted = Reach.new()
	tower.survey(sites["keel_fort_lamp_tower"], hf)
	assert_true(tower.floor_near(Vector3(-2.4, 6.8, -2.4), 0.2) != INF, "the lamp floor is reached by its stairs")
	assert_eq(tower.floor_near(Vector3(-2.4, 7.8, -2.4), 0.2), INF, "a metre above the lamp floor there is nothing")
	assert_eq(tower.floor_near(Vector3(-1.3, 7.7, -1.2), 0.2), INF, "the lamp plinth is there but too high to step onto")
	assert_eq(tower.floor_near(Vector3(3.2, 0.0, 0.0), 0.2), INF, "nobody stands inside the tower's wall")
	var perch: Dictionary = (sites["keel_tally_perch"] as Dictionary).duplicate(true)
	var up: RefCounted = Reach.new()
	up.survey(perch, hf)
	assert_true(up.floor_near(Vector3(0.9, 4.6, -0.9), 0.2) != INF, "the perch is reached by its ladder")
	perch["props"] = []
	var cut: RefCounted = Reach.new()
	cut.survey(perch, hf)
	assert_eq(cut.floor_near(Vector3(0.9, 4.6, -0.9), 0.2), INF, "take the ladder away and it is not")


## A chest is a metre wide: the whole of it has to stand clear of the walls, whichever way it is turned.
func test_chests_fit_where_they_stand() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var sites: Dictionary = Field.sites_by_id("vale")
	var chests: int = 0
	for entry: Dictionary in Field.load_entries("vale"):
		if not entry.has("chest"):
			continue
		chests += 1
		var reach: RefCounted = Reach.new()
		reach.survey(sites[entry["site"]], hf)
		var a: Array = entry["at"]
		var y: float = float(a[1]) if a.size() >= 3 else reach.ground(Vector2(float(a[0]), float(a[1])))
		var turn := Basis(Vector3.UP, deg_to_rad(float(entry.get("yaw", 0.0))))
		for corner: Vector3 in [Vector3(-0.5, 0, -0.35), Vector3(0.5, 0, -0.35), Vector3(-0.5, 0, 0.3), Vector3(0.5, 0, 0.3), Vector3(0, 0, -0.35)]:
			var p: Vector3 = Vector3(float(a[0]), y, float(a[a.size() - 1])) + turn * corner
			var clear: bool = true
			for solid: Vector2 in reach._intervals(Vector2(p.x, p.z)):
				clear = clear and (solid.y <= y + 0.06 or solid.x >= y + 1.1)
			assert_true(clear, "%s: its corner %s is clear of the wall" % [entry["id"], corner])
		var front: Vector3 = Vector3(float(a[0]), y, float(a[a.size() - 1])) + turn * Vector3(0, 0, 0.8)
		assert_true(reach.floor_near(front, 0.45) != INF, "%s can be stood in front of" % entry["id"])
	assert_eq(chests, 7, "every chest was tried")


func test_the_spawner_stands_near_things_up_and_remembers_what_was_taken() -> void:
	_fresh()
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var field: Node3D = Field.new()
	field._inject(_flags, _inventory, _save)
	field.prepare(hf)
	var sites: Dictionary = Field.sites_by_id("vale")
	var tower: Vector3 = Vector3.ZERO
	for entry: Dictionary in Field.load_entries("vale"):
		if entry["id"] == "watchtower_north_chest":
			tower = Field.place(entry, sites, hf).origin
	field.update(tower)
	var standing: Dictionary = field.standing()
	assert_true(standing.has("watchtower_north_chest") and standing.has("watchtower_north_throwing_knife"), "both of the tower's are up")
	assert_false(standing.has("keel_fort_hold_chest"), "and the Keel's are not")
	var knives: Pickup = standing["watchtower_north_throwing_knife"]
	assert_true(knives.prompt_text().contains("Throwing Knife") and knives.prompt_text().contains("5"), "the prompt names it (%s)" % knives.prompt_text())
	assert_not_null(knives.get_node_or_null(^"Glint"), "it glints")
	assert_true(knives.interact(_player), "and is taken")
	assert_eq(_inventory.count(&"throwing_knife"), 5, "all five")
	assert_true((standing["watchtower_north_chest"] as Chest).interact(_player), "the chest opens")
	assert_true(_inventory.has(&"kettle_helm"), "and gives the helm")
	field.update(tower + Vector3(500, 0, 0))
	assert_false(field.standing().has("watchtower_north_chest"), "walk away and they are put away")
	field.clear()
	field.update(tower)
	assert_true((field.standing()["watchtower_north_throwing_knife"] as Pickup).is_spent(), "come back and it is still taken")
	assert_null(field.standing()["watchtower_north_throwing_knife"].get_node_or_null(^"Glint"), "and does not glint")
	assert_true((field.standing()["watchtower_north_chest"] as Chest).is_spent(), "and the chest is still open")
	field.update(Field.place(_entry("keel_fort_hold_chest"), sites, hf).origin)
	var locked: Chest = field.standing()["keel_fort_hold_chest"]
	assert_false(locked.interact(_player), "the hold's chest is locked")
	_inventory.add(&"wardens_key")
	assert_true(locked.interact(_player), "and the warden's key opens it")
	field.free()


func _entry(id: String) -> Dictionary:
	for entry: Dictionary in Field.load_entries("vale"):
		if entry["id"] == id:
			return entry
	return {}


func test_the_vale_has_the_spawner_in_it() -> void:
	var scene: String = FileAccess.get_file_as_string("res://scenes/levels/vale.tscn")
	assert_true(scene.contains("pickup_field.gd"), "the node is in the level")
	assert_true(FileAccess.get_file_as_string("res://scenes/levels/vale.gd").contains("%Pickups"), "and the level hands it the ground and the player")
