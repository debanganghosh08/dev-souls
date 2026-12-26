extends RefCounted
## What every item looks like, in one place (I-ITEMS): in the hand, on the ground and in the inventory's
## picture. Weapons and shields built by tools/build_arms.py come first (ArmsLook). Else an item's `look` names a downloaded CC0 model when there is one (`model`, a folder in
## assets/models/props, with a `fit`) and always a procedural `shape`, used when the model is not there:
## assets/ is not in git (D-005) and the game must run without it.
##
## Everything is authored in metres in the frame the hand uses (PlayerWeapons): the grip at the origin, the
## blade running down -Y, its width across X.

const Knight := preload("res://scripts/systems/knight_kit.gd")
const Arms := preload("res://scripts/systems/arms_look.gd")
const Story := preload("res://scripts/systems/item_models_story.gd")
const PROPS := "res://assets/models/props/"
const TEXTURES := "res://assets/textures/shared/"
## Kinds of story item (items.json has no `look`) and the shape that stands for them.
const KIND_LOOKS := {
	"kindling": {"shape": "sticks"}, "fragment": {"shape": "shard"}, "key": {"shape": "key"}, "lore": {"shape": "paper"},
	"keepsake": {"shape": "pouch", "colour": "#4b4034"}, "garment": {"shape": "story", "form": "folded", "colour": "#4a4336"},
	"tool": {"shape": "bundle", "colour": "#3d3a35"},
}
const ID_LOOKS := {
	"sword": {"shape": "sword", "blade": 0.74, "width": 0.05}, "hammer": {"shape": "hammer", "haft": 0.62, "head": 0.2},
	"spear": {"shape": "spear", "haft": 1.4, "blade": 0.24}, "torch": {"shape": "torch"},
	"storm_lantern": {"shape": "bundle", "model": "Lantern_01", "fit": {}},
	"bell_ringers_hymnal": {"shape": "book"}, "toll_ledger": {"shape": "book"}, "rust_sickle": {"shape": "sabre", "blade": 0.42, "width": 0.03, "curve": 0.22},
	"candle_stub": {"shape": "relic", "form": "candle"}, "orchard_apple": {"shape": "relic", "form": "apple"},
	"siege_tally": {"shape": "sticks"}, "pell_fish": {"shape": "eel"}, "shepherd_crook": {"shape": "club", "haft": 1.3},
	"maren_spade": {"shape": "story", "form": "spade"}, "dog_collar": {"shape": "story", "form": "collar"},
	"cracked_mirror": {"shape": "story", "form": "mirror"}, "pruning_hook": {"shape": "story", "form": "hook"},
	"watchmans_horn": {"shape": "story", "form": "horn", "colour": "#4a3a26"}, "oath_ribbon": {"shape": "story", "form": "ribbon", "colour": "#5e2320"},
	"woodcutter_wedge": {"shape": "story", "form": "wedge"}, "pilgrim_token": {"shape": "story", "form": "token", "colour": "#4b3f2e"},
	"bell_rope": {"shape": "story", "form": "coil", "colour": "#6f5d42"}, "sluice_wheel": {"shape": "story", "form": "wheel"},
	"smith_tongs": {"shape": "story", "form": "tongs"}, "millers_measure": {"shape": "story", "form": "measure"},
	"lamplighters_wick": {"shape": "story", "form": "wick", "colour": "#8a7d63"}, "oxbow_yoke": {"shape": "story", "form": "yoke"},
	"travellers_cloak": {"shape": "story", "form": "folded", "colour": "#3b3f38"}, "leather_coat": {"shape": "story", "form": "folded", "colour": "#4a3222"},
	"hunters_mantle": {"shape": "story", "form": "folded", "colour": "#3c4230"}, "ashen_shroud": {"shape": "story", "form": "folded", "colour": "#6a6862"},
}

static var _materials: Dictionary = {}


static func look_of(id: StringName, definition: Dictionary) -> Dictionary:
	if definition.get("look", null) is Dictionary:
		return definition["look"]
	return ID_LOOKS.get(String(id), KIND_LOOKS.get(str(definition.get("kind", "")), {"shape": "bundle"}))


static func has_model(look: Dictionary) -> bool:
	return look.has("model") and ResourceLoader.exists(model_path(str(look["model"])))


static func model_path(folder: String) -> String:
	return "%s%s/%s_1k.gltf" % [PROPS, folder, folder]


## The item in metres, in the hand's frame. Never null.
static func build(id: StringName, definition: Dictionary) -> Node3D:
	var look: Dictionary = look_of(id, definition)
	var root := Node3D.new()
	root.name = String(id).to_pascal_case()
	var arm: MeshInstance3D = Arms.held(id)
	if arm != null:
		root.add_child(arm)
		return root
	if definition.has("set"):
		var suit: Node3D = Knight.thing(definition, str(definition.get("piece", "cape")))
		if suit != null:
			root.add_child(suit)
			if str(definition.get("piece", "")) == "chest":
				root.add_child(_armour_stand(bounds(suit)))
			return root
	if has_model(look):
		var packed: PackedScene = load(model_path(str(look["model"]))) as PackedScene
		if packed != null:
			var model: Node3D = packed.instantiate() as Node3D
			model.transform = _fit(look.get("fit", {}))
			root.add_child(model)
			return root
	_shape(root, look, definition)
	return root


## The same item set down for looking at: centred on the origin, its longest side no longer than `size`.
static func display(id: StringName, definition: Dictionary, size: float = 0.0) -> Node3D:
	var root := Node3D.new()
	var item: Node3D = build(id, definition)
	root.add_child(item)
	var box: AABB = bounds(item)
	item.position = -box.get_center()
	var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if size > 0.0 and longest > 0.001:
		root.scale = Vector3.ONE * (size / longest)
	return root


## A breastplate does not lie in the grass: it hangs on a cross of wood on three feet, wherever it is shown.
static func _armour_stand(box: AABB) -> Node3D:
	var stand := Node3D.new()
	stand.name = "Stand"
	var timber: StandardMaterial3D = wood()
	var foot: float = box.position.y - 0.42
	var neck: float = box.end.y + 0.07
	var bars: Array = [[Vector3(0, foot, 0), Vector3(0, neck, 0), 0.028], [Vector3(-0.20, box.end.y - 0.16, 0), Vector3(0.20, box.end.y - 0.16, 0), 0.024],
			[Vector3(0, foot + 0.16, 0), Vector3(0.30, foot, 0.18), 0.020], [Vector3(0, foot + 0.16, 0), Vector3(-0.30, foot, 0.18), 0.020],
			[Vector3(0, foot + 0.16, 0), Vector3(0, foot, -0.34), 0.020]]
	for bar: Array in bars:
		var along: Vector3 = bar[1] - bar[0]
		var mesh := CylinderMesh.new()
		mesh.top_radius = bar[2]
		mesh.bottom_radius = bar[2] * 1.1
		mesh.height = along.length()
		mesh.radial_segments = 8
		mesh.rings = 1
		mesh.material = timber
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.transform = Transform3D(Basis(Quaternion(Vector3.UP, along.normalized())), (bar[0] + bar[1]) * 0.5)
		stand.add_child(part)
	return stand


static func bounds(node: Node3D, at: Transform3D = Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first: bool = true
	var here: Transform3D = at * node.transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out = here * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for child: Node in node.get_children():
		if child is Node3D:
			var box: AABB = bounds(child as Node3D, here)
			if box.size != Vector3.ZERO:
				out = box if first else out.merge(box)
				first = false
	return out


## `fit`: at [x,y,z] metres in the hand frame, turn [x,y,z] degrees, scale. Poly Haven's arms stand point up.
static func _fit(fit: Dictionary) -> Transform3D:
	var turn: Array = fit.get("turn", [0, 0, 0])
	var at: Array = fit.get("at", [0, 0, 0])
	var basis := Basis.from_euler(Vector3(deg_to_rad(float(turn[0])), deg_to_rad(float(turn[1])), deg_to_rad(float(turn[2]))))
	return Transform3D(basis.scaled(Vector3.ONE * float(fit.get("scale", 1.0))), Vector3(float(at[0]), float(at[1]), float(at[2])))


# --- shapes ----------------------------------------------------------------------------------------------

static func _shape(root: Node3D, look: Dictionary, definition: Dictionary) -> void:
	var colour: Color = Color(str(look.get("colour", definition.get("colour", "#5a4a38"))))
	match str(look.get("shape", "bundle")):
		"sword":
			_sword(root, look, 0.0)
		"sabre":
			_sword(root, look, _f(look, "curve", 0.1))
		"axe":
			_axe(root, look)
		"mace":
			_mace(root, look)
		"hammer":
			_hammer(root, look, 0.075)
		"maul":
			_hammer(root, look, 0.13)
		"spear":
			var haft: float = _f(look, "haft", 1.4)
			_rod(root, 0.0155, 0.018, haft, haft * -0.12, wood())
			_part(root, blade(_f(look, "blade", 0.24), 0.052, 0.016, 0.0, 0.7), iron(), Vector3(0.0, -haft * 0.62, 0.0))
			_rod(root, 0.017, 0.024, 0.1, -haft * 0.62 + 0.03, iron())
			_rod(root, 0.02, 0.012, 0.06, haft * 0.38 + 0.02, iron())
		"trident":
			var pole: float = _f(look, "haft", 1.4)
			_rod(root, 0.0155, 0.018, pole, pole * -0.12, wood())
			_box(root, Vector3(0.15, 0.022, 0.018), Vector3(0.0, -pole * 0.62, 0.0), iron())
			for side: int in [-1, 0, 1]:
				_part(root, blade(0.2 if side != 0 else 0.25, 0.018, 0.012, 0.0, 0.35), iron(), Vector3(0.066 * side, -pole * 0.62, 0.0))
		"club":
			var long: float = _f(look, "haft", 0.7)
			_rod(root, 0.058, 0.019, long * 0.75, -long * 0.42, bark(), true)
			_rod(root, 0.019, 0.024, long * 0.3, long * 0.08, bark(), true)
			_ball(root, 0.06, Vector3(0.004, -long * 0.79, 0.0), bark(), 1.1)
			_ball(root, 0.026, Vector3(0.045, -long * 0.6, 0.01), bark())
			_ball(root, 0.022, Vector3(-0.043, -long * 0.7, -0.016), bark())
		"torch":
			_rod(root, 0.017, 0.02, 0.5, -0.13, wood())
			_rod(root, 0.045, 0.04, 0.16, -0.4, cloth(Color(0.12, 0.09, 0.07)))
		"round_shield":
			_round_shield(root, _f(look, "radius", 0.3))
		"kite_shield":
			var kite := PackedVector2Array([Vector2(-0.26, 0.42), Vector2(-0.13, 0.55), Vector2(0.13, 0.55), Vector2(0.26, 0.42),
					Vector2(0.235, 0.05), Vector2(0.12, -0.42), Vector2(0.0, -0.66), Vector2(-0.12, -0.42), Vector2(-0.235, 0.05)])
			_part(root, prism(kite, 0.022, 0.008), planks(), Vector3.ZERO)
			_ball(root, 0.07, Vector3(0.0, 0.08, 0.012), iron(), 0.6)
		"tower_shield":
			_tower_shield(root)
		"armour":
			_armour(root, definition)
		"bottle":
			var glass := _tinted(colour, 0.12, _f(look, "glow", 0.0))
			_rod(root, 0.045, 0.05, 0.11, 0.0, glass, true)
			_rod(root, 0.016, 0.044, 0.035, 0.0725, glass, true)
			_rod(root, 0.0155, 0.0155, 0.05, 0.112, glass, true)
			_rod(root, 0.013, 0.015, 0.028, 0.145, leather(Color(0.3, 0.21, 0.13)))
			_rod(root, 0.0195, 0.0195, 0.008, 0.128, leather(Color(0.2, 0.15, 0.1)))
		"pot":
			var clay := _tinted(colour, 0.85)
			_ball(root, 0.075, Vector3.ZERO, clay, 0.9)
			_rod(root, 0.047, 0.04, 0.04, 0.07, clay, true)
			_rod(root, 0.05, 0.05, 0.02, 0.095, cloth(Color(0.42, 0.36, 0.27)))
			_rod(root, 0.006, 0.006, 0.05, 0.125, cloth(Color(0.3, 0.25, 0.18)))
		"bread":
			var crust := _tinted(Color(0.42, 0.27, 0.13), 0.95)
			_ball(root, 0.085, Vector3.ZERO, crust, 0.62)
			_ball(root, 0.066, Vector3(0.055, -0.006, 0.0), crust, 0.65)
			_box(root, Vector3(0.012, 0.012, 0.11), Vector3(-0.01, 0.05, 0.0), _tinted(Color(0.62, 0.48, 0.3), 1.0))
		"eel":
			for i: int in 7:
				_ball(root, 0.022 - 0.002 * absf(i - 2.0), Vector3(-0.12 + 0.04 * i, 0.0, 0.022 * sin(i * 1.3)), _tinted(Color(0.15, 0.12, 0.09), 0.45), 0.8)
			_rod(root, 0.002, 0.002, 0.13, 0.06, cloth(Color(0.5, 0.44, 0.33)))
		"lump":
			var amber := _tinted(colour, 0.2, 0.12)
			_ball(root, 0.04, Vector3.ZERO, amber, 0.8)
			_ball(root, 0.03, Vector3(0.035, -0.006, 0.012), amber, 0.85)
			_ball(root, 0.024, Vector3(-0.03, -0.01, 0.018), amber)
		"pouch":
			var bag := cloth(colour)
			_ball(root, 0.06, Vector3.ZERO, bag, 0.85)
			_rod(root, 0.03, 0.024, 0.04, 0.06, bag, true)
			_rod(root, 0.026, 0.026, 0.01, 0.05, leather(Color(0.24, 0.16, 0.1)))
		"ring":
			_ring(root, Color(str(look.get("stone", "#444444"))))
		"key":
			_key(root)
		"book":
			_box(root, Vector3(0.16, 0.21, 0.035), Vector3.ZERO, leather(Color(0.2, 0.12, 0.08)))
			_box(root, Vector3(0.15, 0.2, 0.027), Vector3(0.008, 0.0, 0.0), _tinted(Color(0.6, 0.54, 0.42), 1.0))
			for y: float in [-0.07, 0.07]:
				_box(root, Vector3(0.012, 0.014, 0.04), Vector3(-0.078, y, 0.0), brass())
		"paper":
			_part(root, _sheet(), _tinted(Color(0.62, 0.55, 0.41), 1.0), Vector3.ZERO)
			_ball(root, 0.011, Vector3(0.03, -0.055, 0.008), _tinted(Color(0.35, 0.06, 0.04), 0.4), 0.5)
		"sticks":
			for i: int in 5:
				var stick: MeshInstance3D = _rod(root, 0.009, 0.013, 0.34 - 0.02 * i, 0.0, bark(), true)
				stick.position = Vector3(0.018 * (i - 2), 0.012 * (i % 2), 0.014 * ((i * 2) % 3 - 1))
				stick.rotation = Vector3(0.05 * (i % 3 - 1), 0.0, 0.07 * (i - 2))
			_rod(root, 0.052, 0.052, 0.022, 0.0, cloth(Color(0.32, 0.26, 0.19)))
		"shard":
			_part(root, prism(PackedVector2Array([Vector2(-0.09, -0.06), Vector2(-0.05, 0.075), Vector2(0.04, 0.09), Vector2(0.09, 0.01), Vector2(0.03, -0.08)]), 0.03, 0.006), stone(), Vector3.ZERO)
		"relic":
			_relic(root, str(look.get("form", "nail")))
		"story":
			Story.build(root, str(look.get("form", "folded")), colour, {"wood": wood(), "iron": dark_iron(), "brass": brass(),
					"horn": _tinted(Color(0.33, 0.25, 0.16), 0.38), "cloth": cloth, "leather": leather})
		_:
			_box(root, Vector3(0.24, 0.09, 0.17), Vector3.ZERO, cloth(colour))
			_box(root, Vector3(0.25, 0.012, 0.03), Vector3(0.0, 0.04, 0.0), leather(Color(0.2, 0.14, 0.09)))
			_box(root, Vector3(0.03, 0.1, 0.18), Vector3(0.03, 0.0, 0.0), leather(Color(0.2, 0.14, 0.09)))


static func _sword(root: Node3D, look: Dictionary, curve: float) -> void:
	var grip: float = _f(look, "grip", 0.13)
	var length: float = _f(look, "blade", 0.7)
	var width: float = _f(look, "width", 0.048)
	var guard: float = _f(look, "guard", width * 2.2 + 0.07)
	_part(root, blade(length, width, maxf(width * 0.19, 0.005), curve), iron(), Vector3(0.0, -grip * 0.5, 0.0))
	_rod(root, 0.0135, 0.015, grip, 0.0, leather(Color(0.13, 0.09, 0.065)), true)
	for i: int in 4:
		_rod(root, 0.0162, 0.0162, 0.005, grip * (0.34 - 0.22 * i), leather(Color(0.08, 0.055, 0.04)))
	if guard > 0.0:
		_box(root, Vector3(guard, 0.02, 0.026), Vector3(0.0, -grip * 0.5 - 0.006, 0.0), dark_iron())
		for side: float in [-1.0, 1.0]:
			_ball(root, 0.0155, Vector3(guard * 0.5 * side, -grip * 0.5 - 0.006, 0.0), dark_iron())
	_ball(root, clampf(width * 0.45, 0.014, 0.034), Vector3(0.0, grip * 0.5 + 0.014, 0.0), dark_iron())


static func _axe(root: Node3D, look: Dictionary) -> void:
	var haft: float = _f(look, "haft", 0.7)
	var head: float = _f(look, "head", 0.18)
	var beard: float = _f(look, "beard", 0.03)
	var low: float = -haft * 0.72
	_rod(root, 0.0165, 0.0195, haft, -haft * 0.25, wood(), true)
	_rod(root, 0.023, 0.023, 0.03, haft * 0.24, dark_iron())
	var outline := PackedVector2Array([Vector2(-0.034, 0.03), Vector2(0.03, 0.032), Vector2(head * 0.55, 0.045), Vector2(head * 0.92, 0.1),
			Vector2(head * 1.03, 0.03), Vector2(head * 1.05, -0.02), Vector2(head * 0.98, -0.06 - beard * 0.5), Vector2(head * 0.78, -0.07 - beard),
			Vector2(head * 0.55, -0.05), Vector2(0.03, -0.034), Vector2(-0.034, -0.03)])
	# The outline is drawn with the beard toward the hand, which is +Y in the hand's frame.
	for i: int in outline.size():
		outline[i].y = -outline[i].y
	_part(root, prism(outline, 0.012, 0.0055, head * 0.8), iron(), Vector3(0.0, low, 0.0))
	_box(root, Vector3(0.062, 0.07, 0.04), Vector3(0.0, low, 0.0), dark_iron())


static func _mace(root: Node3D, look: Dictionary) -> void:
	var haft: float = _f(look, "haft", 0.6)
	var r: float = _f(look, "head", 0.058)
	_rod(root, 0.0135, 0.0165, haft, -haft * 0.27, dark_iron(), true)
	_ball(root, r * 0.6, Vector3(0.0, -haft * 0.77, 0.0), iron(), 1.4)
	for i: int in 6:
		var flange := _part(root, prism(PackedVector2Array([Vector2(0.01, 0.06), Vector2(r * 1.15, 0.022), Vector2(r * 1.2, -0.022), Vector2(0.01, -0.06)]), 0.009, 0.003), iron(), Vector3(0.0, -haft * 0.77, 0.0))
		flange.rotation.y = TAU * i / 6.0
	_ball(root, 0.021, Vector3(0.0, haft * 0.24, 0.0), dark_iron())


static func _hammer(root: Node3D, look: Dictionary, face: float) -> void:
	var haft: float = _f(look, "haft", 0.64)
	var head: float = _f(look, "head", 0.16)
	var low: float = -haft * 0.73
	_rod(root, 0.0165, 0.0195, haft, -haft * 0.25, wood(), true)
	_box(root, Vector3(head, face * 0.86, face * 0.8), Vector3(head * 0.16, low, 0.0), iron())
	_box(root, Vector3(0.02, face, face * 0.94), Vector3(head * 0.62, low, 0.0), dark_iron())
	if face < 0.1:
		var spike := _part(root, blade(head * 0.72, 0.034, 0.03, 0.0, 0.1), iron(), Vector3(-head * 0.3, low, 0.0))
		spike.rotation.z = -PI * 0.5
	else:
		_box(root, Vector3(0.02, face, face * 0.94), Vector3(-head * 0.32, low, 0.0), dark_iron())
	_rod(root, 0.024, 0.024, 0.05, low + face * 0.5 + 0.02, dark_iron())
	_rod(root, 0.023, 0.023, 0.03, haft * 0.24, dark_iron())


# Shields face +Z with the arm behind them, top at +Y.
static func _round_shield(root: Node3D, r: float) -> void:
	var outline := PackedVector2Array()
	for i: int in 22:
		outline.append(Vector2(sin(-TAU * i / 22.0), cos(-TAU * i / 22.0)) * r)
	_part(root, prism(outline, 0.024, 0.005), planks(), Vector3.ZERO)
	var rim := TorusMesh.new()
	rim.inner_radius = r - 0.012
	rim.outer_radius = r + 0.014
	rim.rings = 28
	rim.ring_segments = 8
	var hoop := _part(root, rim, iron(), Vector3.ZERO)
	hoop.rotation.x = PI * 0.5
	_ball(root, r * 0.24, Vector3(0.0, 0.0, 0.008), iron(), 1.0).scale.z = 0.62
	for y: float in [-0.42, 0.42]:
		_box(root, Vector3(r * 1.72, 0.028, 0.006), Vector3(0.0, y * r, 0.0145), dark_iron())


static func _tower_shield(root: Node3D) -> void:
	for i: int in 5:
		var x: float = (i - 2) * 0.112
		_box(root, Vector3(0.108, 0.98 - 0.03 * absf(i - 2.0), 0.026), Vector3(x, 0.02 * (i % 2), -0.012 * absf(i - 2.0)), planks())
	for y: float in [-0.34, 0.0, 0.34]:
		_box(root, Vector3(0.57, 0.046, 0.012), Vector3(0.0, y, 0.013), dark_iron())
		for x: float in [-0.22, 0.0, 0.22]:
			_ball(root, 0.013, Vector3(x, y, 0.021), iron())
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.05
	wheel.outer_radius = 0.068
	var turned := _part(root, wheel, iron(), Vector3(0.0, 0.17, 0.028))
	turned.rotation.x = PI * 0.5


# Armour on the ground is a folded or set-down piece; on the body it is cut from the body itself (ArmourKit).
static func _armour(root: Node3D, d: Dictionary) -> void:
	var m: Material = armour_material(d)
	match str(d.get("piece", "chest")):
		"head":
			_ball(root, 0.115, Vector3.ZERO, m, 1.0)
			_rod(root, 0.12, 0.17 if str(d.get("cloth", "")) == "iron" else 0.13, 0.02, -0.02, m, true)
		"chest":
			_rod(root, 0.15, 0.17, 0.16, 0.05, m, true).scale.z = 0.66
			_rod(root, 0.17, 0.125, 0.2, -0.13, m, true).scale.z = 0.66
			for side: float in [-1.0, 1.0]:
				_ball(root, 0.062, Vector3(0.155 * side, 0.11, 0.0), m, 0.7)
		"hands":
			for side: float in [-1.0, 1.0]:
				_rod(root, 0.046, 0.034, 0.17, 0.0, m, true).position.x = 0.065 * side
				_ball(root, 0.036, Vector3(0.065 * side, -0.1, 0.008), m, 1.15)
		_:
			for side: float in [-1.0, 1.0]:
				_rod(root, 0.056, 0.042, 0.3, 0.0, m, true).position.x = 0.075 * side
				_ball(root, 0.046, Vector3(0.075 * side, 0.155, 0.02), m, 0.9)


static func _ring(root: Node3D, stone_colour: Color) -> void:
	var band := TorusMesh.new()
	band.inner_radius = 0.0085
	band.outer_radius = 0.0115
	band.rings = 28
	band.ring_segments = 10
	_part(root, band, brass(), Vector3.ZERO).rotation.x = PI * 0.5
	_rod(root, 0.0046, 0.0036, 0.003, 0.0118, brass(), true)
	_ball(root, 0.0042, Vector3(0.0, 0.0138, 0.0), _tinted(stone_colour, 0.12, 0.25), 0.7)


static func _key(root: Node3D) -> void:
	var bow := TorusMesh.new()
	bow.inner_radius = 0.016
	bow.outer_radius = 0.024
	bow.rings = 20
	bow.ring_segments = 8
	_part(root, bow, brass(), Vector3(0.0, 0.062, 0.0)).rotation.x = PI * 0.5
	_rod(root, 0.005, 0.005, 0.1, -0.008, brass(), true)
	_box(root, Vector3(0.022, 0.009, 0.005), Vector3(0.012, -0.05, 0.0), brass())
	_box(root, Vector3(0.016, 0.009, 0.005), Vector3(0.009, -0.034, 0.0), brass())


static func _relic(root: Node3D, form: String) -> void:
	match form:
		"clapper":
			_rod(root, 0.011, 0.015, 0.26, 0.04, dark_iron(), true)
			_ball(root, 0.046, Vector3(0.0, -0.11, 0.0), iron(), 1.2)
			_ball(root, 0.021, Vector3(0.0, 0.175, 0.0), dark_iron())
		"tin":
			_box(root, Vector3(0.12, 0.035, 0.05), Vector3.ZERO, iron())
			_rod(root, 0.006, 0.0075, 0.07, 0.0, bone(), true).transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.026, 0.0))
		"glass":
			for y: float in [-0.07, 0.07]:
				_rod(root, 0.042, 0.042, 0.01, y, wood())
			_rod(root, 0.006, 0.034, 0.062, 0.033, _tinted(Color(0.55, 0.62, 0.62), 0.1), true).rotation.x = PI
			_rod(root, 0.006, 0.034, 0.062, -0.033, _tinted(Color(0.66, 0.66, 0.62), 0.3), true)
			for x: float in [-0.036, 0.036]:
				_rod(root, 0.003, 0.003, 0.14, 0.0, wood()).position.x = x
		"heart":
			var wax := _tinted(Color(0.55, 0.42, 0.3), 0.35)
			_ball(root, 0.036, Vector3(-0.021, 0.016, 0.0), wax)
			_ball(root, 0.036, Vector3(0.021, 0.016, 0.0), wax)
			_rod(root, 0.052, 0.004, 0.075, -0.028, wax, true).scale.z = 0.62
		"candle":
			_rod(root, 0.018, 0.022, 0.05, 0.0, _tinted(Color(0.72, 0.66, 0.52), 0.5), true)
			_rod(root, 0.0015, 0.0015, 0.016, 0.032, cloth(Color(0.08, 0.07, 0.06)))
		"apple":
			_ball(root, 0.036, Vector3.ZERO, _tinted(Color(0.4, 0.13, 0.07), 0.4), 0.92)
			_rod(root, 0.0018, 0.0018, 0.02, 0.04, wood())
		_:
			_rod(root, 0.0075, 0.002, 0.15, 0.0, dark_iron())
			_box(root, Vector3(0.026, 0.009, 0.026), Vector3(0.0, 0.078, 0.0), brass())


# --- meshes ----------------------------------------------------------------------------------------------

## A blade from the origin down -Y: a flattened diamond in section, tapering to a point, bowing toward +X by
## `curve` of its length. `belly` is how far down it keeps its width.
static func blade(length: float, width: float, thick: float, curve: float = 0.0, belly: float = 0.8) -> ArrayMesh:
	var rows: int = 12
	var ring: Array[PackedVector3Array] = []
	for i: int in rows + 1:
		var t: float = float(i) / rows
		var taper: float = 1.0 - 0.16 * t if t < belly else (1.0 - 0.16 * belly) * sqrt(maxf(0.0, 1.0 - pow((t - belly) / maxf(1.0 - belly, 0.001), 1.6)))
		var half: float = width * 0.5 * maxf(taper, 0.02)
		var x: float = curve * length * (t * t - 0.25 * t)
		var y: float = -length * t * (1.0 - 0.22 * curve * t)
		var z: float = thick * 0.5 * maxf(taper, 0.05)
		ring.append(PackedVector3Array([Vector3(x - half, y, 0.0), Vector3(x, y, z), Vector3(x + half, y, 0.0), Vector3(x, y, -z)]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i: int in rows:
		for k: int in 4:
			var n: int = (k + 1) % 4
			_quad(st, ring[i][k], ring[i][n], ring[i + 1][n], ring[i + 1][k])
	st.generate_normals()
	return st.commit()


## A flat outline (any winding) given thickness along Z. `bevel` thins the rim; past `edge_from` in x the plate
## comes down to an edge, which is what makes an axe an axe.
static func prism(outline: PackedVector2Array, thickness: float, bevel: float = 0.0, edge_from: float = INF) -> ArrayMesh:
	var points: PackedVector2Array = outline.duplicate()
	var area: float = 0.0
	for i: int in points.size():
		area += points[i].cross(points[(i + 1) % points.size()])
	if area > 0.0:
		points.reverse()
	var centre := Vector2.ZERO
	for p: Vector2 in points:
		centre += p / points.size()
	var half: float = thickness * 0.5
	var inner := PackedVector2Array()
	var rim := PackedFloat32Array()
	for p: Vector2 in points:
		inner.append(p.move_toward(centre, bevel * 2.0))
		rim.append(0.0006 if p.x >= edge_from else maxf(half - bevel, 0.0008))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var faces: PackedInt32Array = Geometry2D.triangulate_polygon(inner)
	for i: int in range(0, faces.size(), 3):
		var a: Vector2 = inner[faces[i]]
		var b: Vector2 = inner[faces[i + 1]]
		var c: Vector2 = inner[faces[i + 2]]
		if (b - a).cross(c - a) > 0.0:
			var swap: Vector2 = b
			b = c
			c = swap
		_tri(st, Vector3(a.x, a.y, half), Vector3(b.x, b.y, half), Vector3(c.x, c.y, half))
		_tri(st, Vector3(a.x, a.y, -half), Vector3(c.x, c.y, -half), Vector3(b.x, b.y, -half))
	var count: int = points.size()
	for i: int in count:
		var n: int = (i + 1) % count
		var p0: Vector2 = points[i]
		var p1: Vector2 = points[n]
		var q0: Vector2 = inner[i]
		var q1: Vector2 = inner[n]
		_quad(st, Vector3(q0.x, q0.y, half), Vector3(p0.x, p0.y, rim[i]), Vector3(p1.x, p1.y, rim[n]), Vector3(q1.x, q1.y, half))
		_quad(st, Vector3(p0.x, p0.y, rim[i]), Vector3(p0.x, p0.y, -rim[i]), Vector3(p1.x, p1.y, -rim[n]), Vector3(p1.x, p1.y, rim[n]))
		_quad(st, Vector3(p0.x, p0.y, -rim[i]), Vector3(q0.x, q0.y, -half), Vector3(q1.x, q1.y, -half), Vector3(p1.x, p1.y, -rim[n]))
	st.generate_normals()
	return st.commit()


static func _sheet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 6:
		var y0: float = 0.09 - 0.03 * i
		var y1: float = y0 - 0.03
		var z0: float = 0.006 * sin(i * 1.1)
		var z1: float = 0.006 * sin((i + 1) * 1.1)
		_quad(st, Vector3(-0.065, y0, z0), Vector3(0.065, y0, z0), Vector3(0.065, y1, z1), Vector3(-0.065, y1, z1))
		_quad(st, Vector3(0.065, y0, z0 - 0.002), Vector3(-0.065, y0, z0 - 0.002), Vector3(-0.065, y1, z1 - 0.002), Vector3(0.065, y1, z1 - 0.002))
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for p: Vector3 in [a, b, c]:
		st.set_uv(Vector2(p.x, p.y))
		st.add_vertex(p)


static func _part(root: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	root.add_child(part)
	return part


static func _box(root: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(root, mesh, material, at)


static func _rod(root: Node3D, top: float, bottom: float, height: float, y: float, material: Material, round_off: bool = false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	# In the hand's frame the business end is -Y, so "top" is what the caller calls the far end.
	mesh.top_radius = bottom if not round_off else top
	mesh.bottom_radius = top if not round_off else bottom
	mesh.height = height
	mesh.radial_segments = 14 if round_off else 10
	mesh.rings = 1
	return _part(root, mesh, material, Vector3(0.0, y, 0.0))


static func _ball(root: Node3D, r: float, at: Vector3, material: Material, squash: float = 1.0) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var part := _part(root, mesh, material, at)
	part.scale = Vector3(1.0, squash, 1.0)
	return part


# --- materials: one of each, shared -----------------------------------------------------------------------

static func iron() -> StandardMaterial3D:
	return _steel("iron", Color(0.52, 0.53, 0.55), 3.0)


static func dark_iron() -> StandardMaterial3D:
	return _textured("dark_iron", "rusty_metal_04", Color(0.33, 0.32, 0.32), 0.7, 0.8, 3.0)


static func wood() -> StandardMaterial3D:
	return _textured("wood", "weathered_planks", Color(0.52, 0.42, 0.33), 0.9, 0.0, 2.2)


static func planks() -> StandardMaterial3D:
	return _textured("planks", "old_planks_02", Color(0.62, 0.54, 0.45), 0.9, 0.0, 1.3)


static func bark() -> StandardMaterial3D:
	return _textured("bark", "bark_brown_02", Color(0.5, 0.42, 0.36), 0.95, 0.0, 3.0)


static func stone() -> StandardMaterial3D:
	return _textured("stone", "dark_rock", Color(0.8, 0.78, 0.74), 0.95, 0.0, 2.0)


static func brass() -> StandardMaterial3D:
	return _keyed("brass", Color(0.45, 0.34, 0.16), 0.42, 0.9)


static func bone() -> StandardMaterial3D:
	return _keyed("bone", Color(0.66, 0.6, 0.48), 0.6, 0.0)


static func cloth(colour: Color) -> StandardMaterial3D:
	return _keyed("cloth%s" % colour.to_html(), colour, 1.0, 0.0)


static func leather(colour: Color) -> StandardMaterial3D:
	return _keyed("leather%s" % colour.to_html(), colour, 0.62, 0.0)


static func armour_material(d: Dictionary) -> StandardMaterial3D:
	var colour: Color = Color(str(d.get("colour", "#55544f")))
	match str(d.get("cloth", "iron")):
		"iron":
			return _steel("armour" + colour.to_html(), Color(colour.r * 1.55, colour.g * 1.55, colour.b * 1.55), 2.4)
		"leather":
			return leather(colour)
	return cloth(colour)


static func _tinted(colour: Color, roughness: float, glow: float = 0.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = _keyed("tint%s%.2f%.2f" % [colour.to_html(), roughness, glow], colour, roughness, 0.0)
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = colour
		m.emission_energy_multiplier = glow
	return m


static func _keyed(key: String, colour: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(colour, 1.0)
	m.roughness = roughness
	m.metallic = metallic
	m.cull_mode = BaseMaterial3D.CULL_DISABLED if key.begins_with("cloth") else BaseMaterial3D.CULL_BACK
	_materials[key] = m
	return m


## Worn grey steel: the rust scan's dents without its brown, or a breastplate reads as leather.
static func _steel(key: String, colour: Color, tiles: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m: StandardMaterial3D = _textured(key, "rusty_metal_04", colour, 0.46, 0.6, tiles)
	m.albedo_texture = null
	m.albedo_color = Color(colour, 1.0)
	return m


static func _textured(key: String, texture: String, tint: Color, roughness: float, metallic: float, tiles: float) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var m: StandardMaterial3D = _keyed(key, tint, roughness, metallic)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * tiles
	for res: String in ["1k", "2k"]:
		var path: String = "%s%s/%s_%%s_%s.jpg" % [TEXTURES, texture, texture, res]
		if ResourceLoader.exists(path % "diff"):
			m.albedo_texture = load(path % "diff") as Texture2D
			if ResourceLoader.exists(path % "nor_gl"):
				m.normal_enabled = true
				m.normal_texture = load(path % "nor_gl") as Texture2D
			break
	if m.albedo_texture == null:
		m.albedo_color = Color(tint.r * 0.5, tint.g * 0.5, tint.b * 0.5)
	return m


## Laid over a weapon with resin on it.
static func burning() -> StandardMaterial3D:
	if _materials.has("burning"):
		return _materials["burning"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.34, 0.07, 0.6)
	m.rim_enabled = false
	_materials["burning"] = m
	return m


## A fire pot going up, about `radius` across.
static func burst_particles(radius: float) -> GPUParticles3D:
	var p: GPUParticles3D = preload("res://scripts/systems/offhand_torch.gd")._build_flame()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = 60
	p.lifetime = 0.75
	var m: ParticleProcessMaterial = p.process_material
	m.emission_sphere_radius = radius * 0.22
	m.spread = 88.0
	m.initial_velocity_min = radius * 0.6
	m.initial_velocity_max = radius * 1.9
	m.scale_min = 3.0
	m.scale_max = 7.0
	m.damping_min = radius * 1.5
	m.damping_max = radius * 2.2
	return p


static func _f(d: Dictionary, key: String, fallback: float) -> float:
	return float(d.get(key, fallback))
