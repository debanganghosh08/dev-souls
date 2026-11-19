extends "res://tests/test_case.gd"
## The carried torch (S1-N): what data/items.json says about its light, the two burn modes TorchFlame
## supports (0 = a tool that never goes out, above 0 = a resource that gutters, dies and is relit at a
## fire), that the hand's light obeys both, the T-key swap, and that picking up a keepsake no longer takes
## a chosen torch out of the hand. Nothing here proves how the light looks or what it costs to draw:
## docs/reports/S1-N.md has the one real-renderer measurement.

const ITEMS := "res://data/items.json"
const INVENTORY_SCRIPT := "res://scripts/autoloads/inventory.gd"


class FakeInventory extends Node:
	signal item_added(id: StringName, amount: int)
	signal item_removed(id: StringName, amount: int)
	var held: Array[StringName] = []
	var light: Dictionary = {}

	func has(id: StringName) -> bool:
		return held.has(id)

	func definition(id: StringName) -> Dictionary:
		return {"name": "Torch", "light": light} if id == &"torch" else {}


## Melee's equip surface with a state the test sets, to stand in for a swing in progress.
class FakeMelee extends Node:
	var held: StringName = &"sword"
	var state: String = "IDLE"

	func equipped() -> StringName:
		return held

	func equip(id: StringName) -> bool:
		held = id
		return true

	func state_name() -> String:
		return state


var _nodes: Array[Node] = []


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	FireLight.clear_shared()


func _shipped_spec() -> Dictionary:
	var inv: Node = (load(INVENTORY_SCRIPT) as GDScript).new()
	_nodes.append(inv)
	inv._load_definitions()
	return TorchFlame.spec_of(inv, &"torch")


func _weapons(inventory: FakeInventory) -> PlayerWeapons:
	var hand := Node3D.new()
	var weapons := PlayerWeapons.new()
	weapons._inject(null, inventory, hand, null)
	_nodes.append_array([weapons, hand, inventory])
	return weapons


func _fire(at: Vector3, energy: float) -> OmniLight3D:
	var fire := OmniLight3D.new()
	fire.position = at
	fire.light_energy = energy
	_nodes.append(fire)
	return fire


func test_the_shipped_torch_describes_its_light_in_data() -> void:
	var spec: Dictionary = _shipped_spec()
	for key: String in ["energy", "range", "color", "flicker", "flame", "shadows", "burn_seconds",
			"gutter_share", "relight_radius"]:
		assert_true(spec.has(key), "items.json gives the torch's light a `%s`" % key)
	var flame: TorchFlame = TorchFlame.from_spec(spec)
	assert_true(flame.energy > 0.0 and flame.reach >= 8.0, "it lights at least the 10 x 9 m crypt (%.1f m)" % flame.reach)
	assert_true(flame.reach <= 14.0, "and stays a pool of light around the player, not a floodlight (%.1f m)" % flame.reach)
	assert_true(flame.colour.r > flame.colour.g and flame.colour.g > flame.colour.b, "the light is warm")
	assert_false(flame.shadows, "the shipped torch casts no shadows: that is the setting the laptop can afford")
	assert_false(flame.burns(), "the shipped torch never burns out (burn_seconds 0): it is a tool")


func test_a_torch_that_never_burns_out_is_always_at_full_light() -> void:
	var flame: TorchFlame = TorchFlame.from_spec({"burn_seconds": 0})
	for _i: int in range(3600):
		flame.burn(1.0)
	assert_true(flame.is_lit(), "an hour in the hand and it is still lit")
	assert_true(is_equal_approx(flame.brightness(), 1.0), "and still at full light")
	assert_true(is_equal_approx(flame.fuel, 1.0), "it spent nothing")
	assert_false(flame.wants_fire(10.0), "so it never goes looking for a fire")


func test_a_burning_torch_gutters_goes_out_and_keeps_its_item() -> void:
	var flame: TorchFlame = TorchFlame.from_spec({"burn_seconds": 100, "gutter_share": 0.2})
	assert_true(flame.burns(), "burn_seconds above 0 makes it a resource")
	flame.burn(50.0)
	assert_true(is_equal_approx(flame.fuel, 0.5), "50 of 100 seconds leaves half (%.3f)" % flame.fuel)
	assert_true(is_equal_approx(flame.brightness(), 1.0), "with fuel to spare it is at full light")
	flame.burn(40.0)
	var low: float = flame.brightness()
	assert_true(low < 1.0 and low >= TorchFlame.GUTTER_FLOOR, "inside the last fifth it gutters (%.2f)" % low)
	flame.burn(5.0)
	assert_true(flame.brightness() < low, "and keeps sinking as it runs down")
	assert_true(flame.is_lit(), "but it is alight until the fuel is gone")
	flame.burn(30.0)
	assert_false(flame.is_lit(), "past its time it is out")
	assert_true(is_equal_approx(flame.brightness(), 0.0), "and gives no light at all")
	assert_true(is_equal_approx(flame.fuel, 0.0), "fuel stops at nothing, never below (%.3f)" % flame.fuel)


func test_a_spent_torch_is_relit_only_at_a_burning_fire_within_reach() -> void:
	var flame: TorchFlame = TorchFlame.from_spec({"burn_seconds": 10, "relight_radius": 3.0})
	flame.burn(60.0)
	assert_false(flame.is_lit(), "burnt out to begin with")
	assert_false(flame.wants_fire(0.1), "it does not walk the fires every frame")
	assert_true(flame.wants_fire(TorchFlame.FIRE_CHECK_SECONDS), "it looks about twice a second")
	assert_false(flame.relight_from(Vector3.ZERO, []), "no fires, no light")
	assert_false(flame.relight_from(Vector3.ZERO, [_fire(Vector3(8.0, 0.0, 0.0), 2.0)]), "a fire 8 m off is out of reach")
	assert_false(flame.relight_from(Vector3.ZERO, [_fire(Vector3(1.0, 0.0, 0.0), 0.0)]), "a dead fire lights nothing")
	assert_false(flame.is_lit(), "still out after all three")
	assert_true(flame.relight_from(Vector3.ZERO, [_fire(Vector3(2.0, 1.0, 0.0), 2.0)]), "a burning fire 2 m off relights it")
	assert_true(flame.is_lit() and is_equal_approx(flame.fuel, 1.0), "and it is a whole torch again")


func test_the_hand_takes_its_light_from_the_item_data() -> void:
	var inventory := FakeInventory.new()
	inventory.light = {"energy": 3.5, "range": 12.5, "color": [0.2, 0.4, 0.9], "shadows": true, "flame": 0.3}
	inventory.held = [&"torch"]
	var weapons: PlayerWeapons = _weapons(inventory)
	weapons.show_weapon(&"torch")
	var light: OmniLight3D = weapons.light()
	assert_true(is_equal_approx(light.omni_range, 12.5), "range comes from the data (%.2f)" % light.omni_range)
	assert_true(is_equal_approx(light.light_energy, 3.5), "energy comes from the data (%.2f)" % light.light_energy)
	assert_true(light.light_color.is_equal_approx(Color(0.2, 0.4, 0.9)), "colour comes from the data")
	assert_true(light.shadow_enabled, "shadows are on only because the data asked")
	var quad: MeshInstance3D = light.get_node_or_null(^"Flame") as MeshInstance3D
	assert_not_null(quad, "the torch head wears a flame")
	if quad != null:
		assert_eq(quad.mesh, FireLight.flame_mesh(), "it is the same flame every fire in the valley wears")
		assert_eq(quad.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the flame casts nothing")
	var plain := FakeInventory.new()
	var bare: PlayerWeapons = _weapons(plain)
	assert_false(bare.light().shadow_enabled, "with no data the light casts no shadows")
	assert_true(is_equal_approx(bare.light().omni_range, 9.0), "and falls back to the crypt-tuned 9 m")


func test_the_shipped_hand_light_matches_the_shipped_data() -> void:
	var spec: Dictionary = _shipped_spec()
	var inventory := FakeInventory.new()
	inventory.light = spec
	var weapons: PlayerWeapons = _weapons(inventory)
	weapons.show_weapon(&"torch")
	assert_false(weapons.light().shadow_enabled, "the torch the player carries casts no shadows")
	assert_true(is_equal_approx(weapons.light().omni_range, float(spec["range"])), "and reaches what items.json says")
	for _i: int in range(600):
		weapons._process(1.0)
	assert_true(weapons.torch_light_on(), "ten minutes in the hand and it is still lit")


func test_a_burnt_out_torch_stays_in_the_hand_dark() -> void:
	var inventory := FakeInventory.new()
	inventory.light = {"burn_seconds": 20, "energy": 2.0}
	inventory.held = [&"torch"]
	var weapons: PlayerWeapons = _weapons(inventory)
	weapons.show_weapon(&"torch")
	assert_true(weapons.torch_light_on(), "lit when it comes out")
	for _i: int in range(10):
		weapons._process(1.0)
	assert_true(weapons.torch_light_on(), "still lit half way through")
	for _i: int in range(15):
		weapons._process(1.0)
	assert_false(weapons.torch_light_on(), "after its 20 seconds the light is off")
	assert_eq(weapons.shown(), &"torch", "but the torch is still what the hand holds")
	assert_true(weapons.torch().visible, "and it is still drawn")
	assert_true(inventory.has(&"torch"), "and it was never taken from the inventory")
	weapons.flame().refill()
	weapons._process(0.016)
	assert_true(weapons.torch_light_on(), "relit, the light comes back")
	assert_true(weapons.light().light_energy > 1.0, "at its full energy (%.2f)" % weapons.light().light_energy)
	weapons.show_weapon(&"unarmed")
	assert_false(weapons.torch_light_on(), "putting it away turns the light off whatever the fuel")


func test_the_torch_key_swaps_the_torch_in_and_out() -> void:
	assert_true(InputMap.has_action(PlayerWeapons.TORCH_ACTION), "project.godot defines the torch action")
	var keys: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(PlayerWeapons.TORCH_ACTION):
		if event is InputEventKey:
			keys.append((event as InputEventKey).physical_keycode)
	assert_true(keys.has(KEY_T), "it is on T")
	for action: StringName in InputMap.get_actions():
		if action == PlayerWeapons.TORCH_ACTION or String(action).begins_with("ui_"):
			continue
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey:
				assert_true((event as InputEventKey).physical_keycode != KEY_T, "T is not also %s" % action)
	var inventory := FakeInventory.new()
	inventory.held = [&"sword", &"torch"]
	var melee := Melee.new()
	_nodes.append_array([melee, inventory])
	melee._inject(null, inventory, null, null)
	melee.equip(&"sword")
	assert_eq(PlayerLoadout.toggle_torch(melee, inventory), &"torch", "with the sword out, T brings out the torch")
	assert_eq(PlayerLoadout.toggle_torch(melee, inventory), &"sword", "and T again puts the sword back")
	inventory.held = [&"hammer", &"torch"]
	melee.equip(&"torch")
	assert_eq(PlayerLoadout.toggle_torch(melee, inventory), &"hammer", "it goes back to the best other weapon held")
	inventory.held = [&"torch"]
	melee.equip(&"torch")
	assert_eq(PlayerLoadout.toggle_torch(melee, inventory), &"torch", "with nothing else to hold, the torch stays out")
	inventory.held = [&"sword"]
	melee.equip(&"sword")
	assert_eq(PlayerLoadout.toggle_torch(melee, inventory), &"sword", "with no torch, T changes nothing")
	assert_eq(PlayerLoadout.toggle_torch(null, null), WeaponTable.UNARMED, "and it survives having nothing to work with")
	var swinging := FakeMelee.new()
	_nodes.append(swinging)
	inventory.held = [&"sword", &"torch"]
	for state: String in ["WINDUP", "ACTIVE", "RECOVERY"]:
		swinging.state = state
		assert_eq(PlayerLoadout.toggle_torch(swinging, inventory), &"sword", "a press during %s is dropped: the swing keeps its weapon" % state)
	swinging.state = "IDLE"
	assert_eq(PlayerLoadout.toggle_torch(swinging, inventory), &"torch", "and once the swing is over T works again")


func test_only_a_new_weapon_re_ranks_the_hand() -> void:
	# The bug this guards: every pickup used to re-equip the best weapon, so a player who chose the torch
	# over the sword lost the light the moment they picked up a keepsake.
	for id: StringName in [&"candle_stub", &"castle_key", &"kindling_grey", &"travellers_cloak"]:
		assert_false(PlayerLoadout.should_reequip(id, &"torch"), "picking up %s leaves a chosen torch alone" % id)
	assert_true(PlayerLoadout.should_reequip(&"sword", &"torch"), "finding a sword still hands the player the sword")
	assert_true(PlayerLoadout.should_reequip(&"torch", WeaponTable.UNARMED), "empty hands take the first weapon found")
	assert_true(PlayerLoadout.should_reequip(&"candle_stub", WeaponTable.UNARMED), "empty hands always re-rank")
	assert_true(PlayerLoadout.should_reequip(&"candle_stub", &"hammer", false), "and so does a hand whose weapon is no longer held")
	assert_false(PlayerLoadout.should_reequip(&"candle_stub", &"hammer", true), "but not one whose weapon is still there")
