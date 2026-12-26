extends Node3D
class_name PlayerWeapons
## What the player's hand shows: the sword, the hammer, the torch (with its light) or another weapon, one at a time,
## or nothing when unarmed. The looks are ArmsLook's; the Wick's own Sword mesh and the plain props built here stay
## underneath for a machine without them. Visual only: damage, stamina and reach stay in WeaponTable
## and Melee. Follows Melee.equipped() (what actually hits) and re-checks on every inventory change.
## The torch's light, its burn-out and its relighting are TorchFlame, read from the item's `light` block in
## data/items.json; the `torch` input action (T) swaps the torch in and out of the hand.

const UNARMED := WeaponTable.UNARMED
const SWORD := &"sword"
const HAMMER := &"hammer"
const TORCH := &"torch"
const SPEAR := &"spear"

# The Wick's armature carries the x100 scale of its centimetre export, so one unit in the hand attachment's
# local space is 100 model-metres. Props are authored in metres and shrunk by this on the way in.
const HAND_METRE := 0.01
## Metres between the two hands on a long shaft.
const HOLD_APART := 0.26
# The Sword node's transform inside Middle1_R, read headlessly from the glb: grip centre at the origin, blade
# down local -Y, pommel +Y, blade width across X. Every prop is built in that frame so it sits where the sword
# sits, and this copy covers the case where the Sword node is gone.
const DEFAULT_GRIP := Transform3D(
	Vector3(-0.013944, -0.999902, -0.000923), Vector3(0.999902, -0.013945, 0.00091), Vector3(-0.000923, -0.00091, 0.999999),
	Vector3(-0.000004, 0.000911, -0.000251),
)
const EMBER_NAME := &"Ember"
const Models := preload("res://scripts/systems/item_models.gd")
const Arms := preload("res://scripts/systems/arms_look.gd")
## Up the built torch from the fist to the middle of its burning head, and how hot its coals are.
const TORCH_HEAD := 0.47
const COAL_GLOW := 3.4
const TORCH_ACTION := &"torch"

@export var hand_path: NodePath = ^"../Body/Model/RootNode/CharacterArmature/Skeleton3D/Middle1_R"
@export var sword_path: NodePath = ^"../Body/Model/RootNode/CharacterArmature/Skeleton3D/Middle1_R/Sword"
@export var melee_path: NodePath = ^"../Melee"
@export var offhand_path: NodePath = ^"../OffhandTorch"
@export_group("Materials")
@export var wood_material: Material
@export var iron_material: Material
@export var iron_dark_material: Material
@export var wrap_material: Material
@export var char_material: Material
@export var ember_material: Material

## Multiplies the reach of the torch held as a weapon: a ring sets it (PlayerGear).
var light_factor: float = 1.0
## Catalogue weapons (data/items_gear.json) built the first time they are held: id -> prop.
var _catalogue: Dictionary = {}
var _burning: bool = false
## Closes the hand round what it holds; null on a rig without fingers to close (C-BODY).
var _fists: HandHold = null
var _melee: Node
var _inventory: Node
var _hand: Node3D
var _sword: Node3D
var _hammer: Node3D
var _torch: Node3D
var _spear: Node3D
var _ember: Node3D
var _coals: ShaderMaterial = null
var _light: OmniLight3D
var _flame: TorchFlame
var _flame_quad: MeshInstance3D
var _shown: StringName = UNARMED
## Weapon -> how far along its shaft the second hand takes it.
var _holds: Dictionary = {}
var _time: float = 0.0
var _afloat: bool = false
var _stowed: bool = false


func _ready() -> void:
	if _hand == null:
		var hand: Node3D = get_node_or_null(hand_path) as Node3D
		var sword: Node3D = get_node_or_null(sword_path) as Node3D
		# assets/ is git-ignored (D-005): without the glb neither node exists and the game must still run.
		if hand == null:
			push_warning("PlayerWeapons: hand node %s not found; props are parented to %s" % [hand_path, name])
		if sword == null:
			push_warning("PlayerWeapons: sword node %s not found; the sword will not show" % sword_path)
		_inject(get_node_or_null(melee_path), get_node_or_null(^"/root/Inventory"), hand, sword)
		_fists = HandHold.on(hand)
		var player: Node = get_parent()
		if player != null and player.has_signal(&"water_state_changed"):
			player.connect(&"water_state_changed", _on_water_changed)
	refresh()


# Nobody swims with a drawn sword: it is put by until there is ground underfoot.
func _on_water_changed(band: int) -> void:
	_afloat = band == PlayerSwim.Band.SWIM
	refresh()


## Both hands are wanted elsewhere: a ladder.
func stow(on: bool) -> void:
	_stowed = on
	refresh()


# Same idiom as Melee._inject: tests hand in fakes (or null) before any autoload exists.
func _inject(melee: Node, inventory: Node, hand: Node3D, sword: Node3D) -> void:
	_melee = melee
	_inventory = inventory
	_hand = hand if hand != null else self
	_sword = sword
	if _hammer == null:
		_build_props()
	if _melee != null and _melee.has_signal(&"weapon_changed") and not _melee.is_connected(&"weapon_changed", _on_weapon_changed):
		_melee.connect(&"weapon_changed", _on_weapon_changed)
	if _inventory != null:
		for sig: StringName in [&"item_added", &"item_removed"]:
			if _inventory.has_signal(sig) and not _inventory.is_connected(sig, _on_inventory_changed):
				_inventory.connect(sig, _on_inventory_changed)
	set_process(false)


# The light lives here, under the unscaled player, not under the x93 hand: Light3D range and shadows are not
# meant to inherit a scale like that. It is moved onto the ember every frame the torch is out.
func _process(delta: float) -> void:
	_time += delta
	if _ember.is_inside_tree() and _light.is_inside_tree():
		_light.global_position = _ember.global_position
	_flame.burn(delta)
	if _flame.wants_fire(delta) and is_inside_tree():
		_flame.relight_from(_light.global_position, get_tree().get_nodes_in_group(FireLight.GROUP))
	_paint_light(flicker(_time))


# A torch that has burnt out stays in the hand, dark, until it is carried to a fire.
func _paint_light(f: float) -> void:
	var glow: float = _flame.brightness()
	_light.visible = _shown == TORCH and glow > 0.0
	_light.light_energy = _flame.energy * glow * (1.0 + _flame.flicker * f)
	_light.omni_range = _flame.reach * light_factor * (1.0 + 0.5 * _flame.flicker * f)
	if _flame_quad != null:
		_flame.shape_flame(_flame_quad, f)
	if _coals != null:
		_coals.set_shader_parameter(&"glow", COAL_GLOW * glow * (1.0 + 0.2 * f))


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(TORCH_ACTION) and event.is_action_pressed(TORCH_ACTION):
		press_torch()


## The key raises and lowers the left hand's torch (OffhandTorch, I-ITEMS). Only when the torch is out as the
## weapon does it put that one away first, as it always did.
func press_torch() -> void:
	var offhand: Node = get_node_or_null(offhand_path) if is_inside_tree() else null
	if offhand == null or (_melee != null and _melee.equipped() == TORCH):
		PlayerLoadout.toggle_torch(_melee, _inventory)
	else:
		offhand.toggle()


func refresh() -> void:
	var equipped: StringName = _melee.equipped() if _melee != null and _melee.has_method(&"equipped") else UNARMED
	show_weapon(UNARMED if _afloat or _stowed else resolve(equipped, _inventory))


# Exactly one prop, or none. An id with no prop (unarmed, unknown, or sword with the node missing) empties the hand.
func show_weapon(id: StringName) -> void:
	var prop: Node3D = _prop_for(id)
	for candidate: Node3D in _props():
		candidate.visible = candidate == prop
	_shown = id if prop != null else UNARMED
	_coat(prop)
	if _fists != null:
		_fists.holding = prop != null
	set_process(_shown == TORCH)
	_paint_light(0.0)


func shown() -> StringName:
	return _shown


func visible_prop_count() -> int:
	var count: int = 0
	for candidate: Node3D in _props():
		if candidate.visible:
			count += 1
	return count


func _props() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for candidate: Variant in [_sword, _hammer, _torch, _spear] + _catalogue.values():
		if candidate != null:
			out.append(candidate)
	return out


## Resin on the blade (PlayerGear): the weapon in the hand glows like the coal it is.
func set_burning(value: bool) -> void:
	if value != _burning:
		_burning = value
		_coat(_prop_for(_shown))


func _coat(prop: Node3D) -> void:
	for candidate: Node3D in _props():
		for mesh: Node in candidate.find_children("*", "MeshInstance3D", true, false) + [candidate]:
			if mesh is MeshInstance3D:
				(mesh as MeshInstance3D).material_overlay = Models.burning() if _burning and candidate == prop else null


func torch_light_on() -> bool:
	return _light.visible


func hammer() -> Node3D:
	return _hammer


func torch() -> Node3D:
	return _torch


func light() -> OmniLight3D:
	return _light


func flame() -> TorchFlame:
	return _flame


# What the hand should show: the weapon Melee actually hits with, as long as it is still held (the controller
# only re-equips on pickups, so a dropped weapon is stale in Melee), else the best weapon held.
static func resolve(equipped: StringName, inventory: Node) -> StringName:
	if equipped != UNARMED and (inventory == null or inventory.has(equipped)):
		return equipped
	return PlayerLoadout.best_weapon(inventory)


# Three sines at unrelated rates read as a guttering flame; in [-1, 1], never settles, costs nothing.
static func flicker(t: float) -> float:
	return 0.5 * sin(t * 13.0) + 0.3 * sin(t * 29.0 + 1.7) + 0.2 * sin(t * 53.0 + 0.4)


## One-handed war hammer, ~0.62 m: wooden shaft with two iron bands, iron head whose faces strike along X,
## the sword's blade-width axis, so a slash lands it face first. Four primitives, ~140 vertices.
static func build_hammer(wood: Material, iron: Material, iron_dark: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Hammer"
	_cylinder(root, "Shaft", 0.016, 0.02, 0.62, -0.19, wood)
	_box(root, "Head", Vector3(0.24, 0.11, 0.1), -0.46, iron)
	_cylinder(root, "BandTop", 0.023, 0.023, 0.03, -0.37, iron_dark)
	_cylinder(root, "BandButt", 0.023, 0.023, 0.03, 0.1, iron_dark)
	return root


## Torch, ~0.55 m: wooden shaft, a wrapped head, a charred rim and an ember core. The Ember child marks where
## the light sits. Four primitives, ~150 vertices.
static func build_torch(wood: Material, wrap: Material, char_mat: Material, ember: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Torch"
	_cylinder(root, "Shaft", 0.017, 0.02, 0.5, -0.13, wood)
	_cylinder(root, "Wrap", 0.045, 0.04, 0.16, -0.4, wrap)
	_cylinder(root, "Char", 0.035, 0.045, 0.05, -0.505, char_mat)
	_cylinder(root, EMBER_NAME, 0.028, 0.034, 0.04, -0.545, ember)
	return root


## Boar spear, ~1.55 m in the hand: ash shaft, a leaf blade, a socket band and the cross-bar below the head
## that stops a charge running up the shaft. Cosmetic for now, like every weapon here: WeaponTable gives it
## the longest reach in the game and the slowest swing. Five primitives, ~190 vertices.
static func build_spear(wood: Material, iron: Material, iron_dark: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Spear"
	_cylinder(root, "Shaft", 0.014, 0.018, 1.3, 0.1, wood)
	_cylinder(root, "Socket", 0.024, 0.026, 0.09, -0.59, iron_dark)
	_box(root, "Blade", Vector3(0.055, 0.26, 0.016), -0.76, iron)
	_box(root, "Tip", Vector3(0.02, 0.08, 0.012), -0.92, iron)
	_box(root, "CrossBar", Vector3(0.2, 0.014, 0.014), -0.63, iron_dark)
	_cylinder(root, "Butt", 0.019, 0.019, 0.04, 0.73, iron_dark)
	return root


static func vertex_count(node: Node) -> int:
	var total: int = 0
	if node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh != null and mesh.get_surface_count() > 0:
			total += (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for child: Node in node.get_children():
		total += vertex_count(child)
	return total


func _build_props() -> void:
	_hammer = build_hammer(wood_material, iron_material, iron_dark_material)
	_torch = build_torch(wood_material, wrap_material, char_material, ember_material)
	_spear = build_spear(wood_material, iron_material, iron_dark_material)
	_ember = _torch.get_node(NodePath(EMBER_NAME))
	var grip: Transform3D = _sword.transform if _sword != null else DEFAULT_GRIP
	for prop: Node3D in [_hammer, _torch, _spear]:
		prop.transform = grip.scaled_local(Vector3.ONE * HAND_METRE)
		prop.visible = false
		_hand.add_child(prop)
	Arms.dress(_sword, SWORD, HAND_METRE)
	Arms.dress(_hammer, HAMMER)
	Arms.dress(_spear, SPEAR)
	var torch_arm: MeshInstance3D = Arms.dress(_torch, TORCH)
	if torch_arm != null:
		_coals = Arms.own_glow(torch_arm)
		_ember.position.y = -TORCH_HEAD
	# TorchFlame's own defaults are the fallback (the crypt-tuned 9 m) when the item names no light.
	_flame = TorchFlame.from_spec(TorchFlame.spec_of(_inventory, TORCH))
	_light = OmniLight3D.new()
	_light.name = "TorchLight"
	_light.light_color = _flame.colour
	_light.light_energy = _flame.energy
	_light.omni_range = _flame.reach
	# Off unless the data asks: a shadowed omni redraws the trees around the player six times a frame.
	_light.shadow_enabled = _flame.shadows
	_light.visible = false
	add_child(_light)
	_flame_quad = _flame.build_flame()
	if _flame_quad != null:
		_light.add_child(_flame_quad)


## Where the second hand takes a two-handed weapon, in the frame of the bone it hangs on and with +Y toward its head:
## down the grip as far as there is grip, and on a shaft that ends under the first hand, up it instead. A weapon hangs
## in the hand with its head along -Y.
func haft_hold() -> Transform3D:
	var prop: Node3D = _prop_for(_shown)
	if prop == null or _hand == null:
		return Transform3D.IDENTITY
	if not _holds.has(_shown):
		var foot: float = _foot_of(prop)
		_holds[_shown] = minf(foot - 0.05, HOLD_APART) if foot > 0.16 else -HOLD_APART
	var at: Transform3D = prop.transform
	return Transform3D(at.basis.orthonormalized() * Basis(Vector3.RIGHT, PI), at * Vector3(0.0, _holds[_shown], 0.0))


# How far a weapon goes on under the first hand, in metres along its shaft.
static func _foot_of(prop: Node3D) -> float:
	var foot: float = 0.0
	for node: Node in prop.find_children("*", "MeshInstance3D", true, false) + [prop]:
		var part: MeshInstance3D = node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		var place := Transform3D.IDENTITY
		var up: Node = part
		while up != prop:
			place = (up as Node3D).transform * place
			up = up.get_parent()
		foot = maxf(foot, (place * part.mesh.get_aabb()).end.y)
	return foot


func _prop_for(id: StringName) -> Node3D:
	match id:
		SWORD:
			return _sword
		HAMMER:
			return _hammer
		TORCH:
			return _torch
		SPEAR:
			return _spear
	return _catalogue_prop(id)


func _catalogue_prop(id: StringName) -> Node3D:
	if _catalogue.has(id):
		return _catalogue[id]
	if _inventory == null or not _inventory.has_method(&"definition"):
		return null
	var definition: Dictionary = _inventory.definition(id)
	if str(definition.get("slot", "")) != "weapon" or not definition.has("look"):
		return null
	var prop: Node3D = Models.build(id, definition)
	var grip: Transform3D = _sword.transform if _sword != null else DEFAULT_GRIP
	prop.transform = grip.scaled_local(Vector3.ONE * HAND_METRE)
	prop.visible = false
	_hand.add_child(prop)
	_catalogue[id] = prop
	return prop


# Eight sides is enough for a stick seen at arm's length and keeps every prop far under the 400-vertex budget.
static func _cylinder(parent: Node3D, name: String, r_top: float, r_bottom: float, height: float, y: float, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bottom
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 0
	mesh.material = mat
	_instance(parent, name, mesh, y)


static func _box(parent: Node3D, name: String, size: Vector3, y: float, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	_instance(parent, name, mesh, y)


static func _instance(parent: Node3D, name: String, mesh: Mesh, y: float) -> void:
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	instance.position = Vector3(0.0, y, 0.0)
	parent.add_child(instance)


func _on_weapon_changed(_id: StringName) -> void:
	refresh()


func _on_inventory_changed(_id: StringName, _amount: int) -> void:
	refresh()
