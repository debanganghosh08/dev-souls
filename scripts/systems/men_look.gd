extends RefCounted
## Paints the men of tools/build_men.py (W30) for FolkLook: folk_man, folk_lad, folk_broad, folk_elder. The looks in data/ are the
## old ones: a sheet they name is found among the cloths by the metre, `<hair>_low` is only for under a hat, and torn hems, holes and
## the worst of the dirt are kept for those with dirt on their skin, who fight. No class_name.

const FaceShape := preload("res://scripts/systems/face_shape.gd")
const DressPaint := preload("res://scripts/systems/dress_paint.gd")
const SKIN := preload("res://scripts/systems/men_skin.gdshader")
const CLOTH := preload("res://scripts/systems/men_cloth.gdshader")
const TRESS := preload("res://scripts/systems/men_hair.gdshader")
const EYE := preload("res://scripts/systems/hero_eye.gdshader")
const BROW := preload("res://scripts/systems/human_brow.gdshader")
const BOOK := "res://data/men_skins.json"
const MEN := "res://assets/textures/men/Men_%s.png"
const HERS := "res://assets/textures/heroes/Hero_%s.png"
const BODIES: Array[String] = ["folk_man", "folk_lad", "folk_broad", "folk_elder"]
const HATS: Array[String] = ["Hood", "Cap", "Wide", "Straw", "Kettle", "Helm", "Scarf"]
const CUTS: Array[String] = ["Crop", "Swept", "Short", "Bob", "Long", "Braid"]
const BEARDS := {"Beard": 0.92, "Greatbeard": 0.95, "Stubble": 0.72}
const FACED: Array[String] = ["Skin", "Beard", "Greatbeard", "Stubble"]
## What the old sheets are woven of now.
const NOW := {"Robe": "Wool", "Weave": "Linen", "Knit": "Yarn", "Trousers": "Wool", "Straps": "Hide", "Boots": "Hide"}
## Metres a piece stands back behind what is worn over it, where it differs from the women's.
const UNDER := {"Shirt": 0.022, "Jersey": 0.012, "Smock": 0.012, "Mail": 0.014, "Tunic": 0.004, "Rags": 0.004, "Bib": -0.003, "Apron": -0.003, "Pinny": -0.003, "Cape": -0.030, "Bundle": -0.030}
const LONG: Array[String] = ["Gown", "Habit"]
const LEGS: Array[String] = ["Trousers", "Boots"]
const HANGS: Array[String] = ["Tunic", "Coat", "Gown", "Habit", "Rags"]
## The living come home and wash.
const CLEAN := 0.3
const FRAY := 0.03

## The player's body carries the same head (tools/build_men_player.py): these of his surfaces are painted here.
const HIS: Array[String] = ["Man_head", "Skin", "Eyes", "Lashes", "Man_hair", "Man_beard"]
const TRAVELLER := {"skin": "traveller", "hair": "#4a3626", "eyes": "traveller", "dirty_skin": 0.12, "parts": {"Hood": "", "Crop": "", "Beard": ""}}
const SHEETS := "res://data/people_sheets.json"

static var _book: Dictionary = {}
static var _made: Dictionary = {}


static func is_man(look: Dictionary) -> bool:
	return BODIES.has(str(look.get("model", "")).get_file().get_basename())


## Whether a figure of tools/build_humans.py has been given the new head.
static func has_head(model: Node) -> bool:
	var skin: MeshInstance3D = model.find_child("Skin", true, false) as MeshInstance3D
	return skin != null and skin.mesh != null and skin.mesh.surface_get_material(0) != null and skin.mesh.surface_get_material(0).resource_name == "Man_head"


## `bare`: as he looks with his hood down (bare_head.gd), no shade of it on his brow.
static func paint_player(part: MeshInstance3D, s: int, bare: bool = false) -> Material:
	var look: Dictionary = TRAVELLER
	if bare:
		look = TRAVELLER.merged({"parts": {"Crop": "", "Beard": ""}}, true)
	return paint(part, s, look, "traveller", 0, JSON.parse_string(FileAccess.get_file_as_string(SHEETS))["sheets"], Callable())


static func book() -> Dictionary:
	if _book.is_empty():
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	return _book


static func _hatted(worn: Dictionary) -> bool:
	return HATS.any(func(n: String) -> bool: return worn.has(n))


## Hair cut off at the rim of a hat is worn whole when there is no hat; and whoever has only a hat has hair under it.
static func combed(look: Dictionary) -> Dictionary:
	var worn: Dictionary = look.get("parts", {})
	if _hatted(worn):
		if ["Hood", "Helm"].any(func(n: String) -> bool: return worn.has(n)) or CUTS.any(func(n: String) -> bool: return worn.has(n) or worn.has(n + "_low")):
			return look
		var under: Dictionary = look.duplicate()
		under["parts"] = worn.merged({"Crop_low": ""})
		return under
	var parts: Dictionary = {}
	for name: String in worn:
		parts[name.trim_suffix("_low")] = worn[name]
	var out: Dictionary = look.duplicate()
	out["parts"] = parts
	return out


## Somewhere between the two ways a face can go, and for good.
static func set_face(part: MeshInstance3D, key: String, turn: int) -> void:
	if not FACED.has(String(part.name)):
		return
	var ways: Dictionary = _ways(key, turn)
	for way: String in ways:
		var at: int = part.find_blend_shape_by_name(StringName(way))
		if at >= 0:
			part.set_blend_shape_value(at, float(ways[way]))


static func _ways(key: String, turn: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("man/%s/%d" % [key, turn % 12])
	var lean: float = rng.randf_range(-0.6, 1.25)
	return {"lean": lean, "heavy": rng.randf_range(-0.5, 1.2) * (0.55 if lean > 0.5 else 1.0)}


static func _pick(key: String, turn: int, what: String, count: int) -> int:
	return absi(hash("%s/%s/%d" % [what, key, turn % 12])) % count


## The material of one surface. `sheets`: data/people_sheets.json; `over` turns a wanted colour into the tint that gives it on a sheet.
static func paint(part: MeshInstance3D, s: int, look: Dictionary, key: String, turn: int, sheets: Dictionary, over: Callable) -> Material:
	var kind: String = part.mesh.surface_get_material(s).resource_name
	var worn: Dictionary = look.get("parts", {})
	match kind:
		"Man_head", "Skin":
			return _skin(kind, look, worn, key, turn, sheets)
		"Eyes":
			return _eye(str(look.get("eyes", "")), _pick(key, turn, "iris", 3))
		"Lashes":
			return _lashes()
		"Man_hair", "Man_beard":
			return _tress(kind, String(part.name), Color(str(look.get("hair", "#3a2c20"))), worn)
	var said: Variant = worn.get(String(part.name), "")
	var own: Dictionary = (said as Dictionary).duplicate() if said is Dictionary else {"tint": str(said)}
	if kind == "Steel": # a buckle in a belt of any colour
		own = {"tint": "#8d867a"}
	return _cloth(kind, String(part.name), look, own, worn, sheets, over)


static func _maps(made: ShaderMaterial, maps: Dictionary) -> void:
	for map: String in maps:
		if ResourceLoader.exists(maps[map]):
			made.set_shader_parameter(StringName(map), load(maps[map]))


static func _skin(kind: String, look: Dictionary, worn: Dictionary, key: String, turn: int, sheets: Dictionary) -> ShaderMaterial:
	var name: String = str(look.get("skin", "man_worn"))
	var skins: Dictionary = book()["skins"]
	var said: Dictionary = skins.get(name, skins["man_worn"])
	var hair := Color(str(look.get("hair", "#3a2c20")))
	var numbers: Dictionary = (said["paint"] as Dictionary).duplicate()
	numbers["lift"] = lerpf(1.0, FaceShape.tone(key, turn), 0.8)
	numbers["grime"] = float(look.get("dirty_skin", 0.0))
	numbers["under"] = 0.05
	if kind == "Skin":
		numbers["of_body"] = 1.0
		numbers["micro_tiles"] = 20.0
	else:
		var hat: bool = _hatted(worn)
		numbers["hooded"] = 1.0 if worn.has("Hood") or worn.has("Helm") else (0.4 if hat else 0.0)
		numbers["cropped"] = 1.0 if hat or CUTS.any(func(n: String) -> bool: return worn.has(n) or worn.has(n + "_low")) else 0.3
		for beard: String in BEARDS:
			if worn.has(beard):
				numbers["shaved"] = BEARDS[beard]
		numbers["brow_row"] = float(said.get("brows", _pick(key, turn, "brows", 3)))
	var cache: String = kind + name + hair.to_html() + JSON.stringify(numbers)
	if _made.has(cache):
		return _made[cache]
	var made := ShaderMaterial.new()
	made.shader = SKIN
	if kind == "Skin":
		var from: Dictionary = sheets.get("Skin_" + name, sheets.get("Skin_man_worn", {}))
		_maps(made, {"albedo_map": str(from.get("albedo", "")), "normal_map": str(from.get("normal", "")), "micro_map": HERS % "micro_normal"})
	else:
		_maps(made, {"albedo_map": MEN % "paint", "paint_map": MEN % "paint", "form_map": MEN % "form", "hairs_map": MEN % "hairs", "normal_map": MEN % "normal", "old_map": MEN % "old", "brow_map": MEN % "brows", "micro_map": HERS % "micro_normal"})
	made.set_shader_parameter(&"hair", hair)
	made.set_shader_parameter(&"brow", Color.from_hsv(hair.h, hair.s * 0.75, clampf(hair.v * 0.45, 0.06, 0.34)))
	_put(made, numbers)
	_made[cache] = made
	return made


static func _put(made: ShaderMaterial, numbers: Dictionary) -> void:
	for name: String in numbers:
		var value: Variant = numbers[name]
		made.set_shader_parameter(StringName(name), Color(str(value)) if value is String else value)


static func _eye(name: String, which: int) -> ShaderMaterial:
	var kinds: Array = (book()["eyes"] as Dictionary).get(name, (book()["eyes"] as Dictionary)[""])
	var said: Dictionary = kinds[which % kinds.size()]
	var cache: String = "eye" + JSON.stringify(said)
	if not _made.has(cache):
		var made := ShaderMaterial.new()
		made.shader = EYE
		_put(made, {"white": "#b6aca4", "deep": 0.45})
		_put(made, said)
		_made[cache] = made
	return _made[cache]


static func _lashes() -> ShaderMaterial:
	if not _made.has("lashes"):
		var made := ShaderMaterial.new()
		made.shader = BROW
		_maps(made, {"albedo_map": HERS % "lashes"})
		_put(made, {"tint": "#1c120d", "nearer": 0.001, "dense": 1.3})
		_made["lashes"] = made
	return _made["lashes"]


## The hair of a beard is a little redder and darker than that of the head.
static func _tress(kind: String, name: String, hair: Color, _worn: Dictionary) -> ShaderMaterial:
	var beard: bool = kind == "Man_beard"
	var cache: String = kind + hair.to_html() + (name if beard else "")
	if _made.has(cache):
		return _made[cache]
	var made := ShaderMaterial.new()
	made.shader = TRESS
	_maps(made, {"albedo_map": MEN % "hair"})
	var tint: Color = Color.from_hsv(fposmod(hair.h - 0.008, 1.0), minf(hair.s * 1.08, 1.0), hair.v * 0.86) if beard else Color.from_hsv(hair.h, hair.s * 0.92, hair.v * 0.92)
	_put(made, {"tint": tint, "pale": tint.lightened(0.2), "pale_much": 0.42, "tips": 0.16, "roots": 0.35, "gloss": 0.55 if beard else 0.8, "glow": 0.25})
	_made[cache] = made
	return made


static func _cloth(kind: String, piece: String, look: Dictionary, own: Dictionary, worn: Dictionary, sheets: Dictionary, over: Callable) -> ShaderMaterial:
	var sheet: String = str(own.get("sheet", kind))
	sheet = str(NOW.get(sheet, sheet))
	if sheets.get(sheet, {}).is_empty():
		sheet = kind
	var fights: bool = look.has("dirty_skin")
	var said: Dictionary = {"grime": 0.12, "mud_line": 0.3, "grain": 1.0, "fray": FRAY if fights else 0.0, "seams": 0.0 if fights else 0.6}
	said.merge(DressPaint.CLOTHS.get(sheet, {}), true)
	for name: String in ["grime", "damp", "mud_line", "grime_colour"]:
		if look.has(name):
			said[name] = look[name]
	said.merge(own, true)
	if ["Hide", "Plate", "Mail", "Steel"].has(sheet):
		said["fray"] = 0.0
		said["seams"] = 0.0
	if not fights:
		said["fray"] = 0.0
		said["holes"] = 0.0
		said["grime"] = float(said["grime"]) * CLEAN
	said["under"] = float(UNDER.get(piece, DressPaint.UNDER.get(piece, 0.0)))
	if LEGS.has(piece) and LONG.any(func(n: String) -> bool: return worn.has(n)):
		said["under"] = DressPaint.LEG_UNDER
		said["tucked"] = DressPaint.ANKLE
	elif HANGS.has(piece):
		said["inside_back"] = 0.2
	said.erase("sheet")
	var cache: String = "%s|%s" % [sheet, JSON.stringify(said)]
	if _made.has(cache):
		return _made[cache]
	var from: Dictionary = sheets.get(sheet, {})
	var made := ShaderMaterial.new()
	made.shader = CLOTH
	_maps(made, {"albedo_map": str(from.get("albedo", "")), "normal_map": str(from.get("normal", "")), "orm_map": str(from.get("orm", ""))})
	if from.has("metres"):
		said["grain"] = DressPaint.HALF / float(from["metres"])
	var tint: String = str(said.get("tint", ""))
	said["tint"] = over.call(Color(tint if tint != "" else "#8a8070"), from.get("mean", []))
	_put(made, said)
	_made[cache] = made
	return made
