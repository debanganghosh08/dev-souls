extends RefCounted
## Paints skin, eyes, lashes and hair of the women of tools/build_women.py (W23-A) for FolkLook: the heads of tools/humans/folk_face.py
## wear the sheets of the main women, and data/women_skins.json says what colours they have. No class_name.

const FaceShape := preload("res://scripts/systems/face_shape.gd")
const DressBook := preload("res://scripts/systems/dress_book.gd")
const SKIN := preload("res://scripts/systems/folk_skin.gdshader")
const EYE := preload("res://scripts/systems/hero_eye.gdshader")
const BROW := preload("res://scripts/systems/human_brow.gdshader")
const BOOK := "res://data/women_skins.json"
const HEROES := "res://data/heroes.json"
const HER_OWN: Array[String] = ["skin", "flush", "blush", "freckles", "unevenness", "gloss", "lips", "lip_much", "lid", "lid_much", "brow"]
const HERS := "res://assets/textures/heroes/Hero_%s.png"
const HEAD := "Folk_head"
const TRESS := preload("res://scripts/systems/hero_hair.gdshader")
const PAINTED: Array[String] = [HEAD, "Skin", "Eyes", "Lashes", "Folk_hair"]
const BRIM := 1.84 # above this, at rest, a hat hides all hair
const CAPES: Array[String] = ["Capelet", "Cloak", "Mantle", "Shawl", "Fur", "Veil"] # over these no hair hangs down the back:
const NECKLINE := 1.52 # below this, at rest, it lies beneath the cloth
const PRESSED := {"Hood": 0.016, "Veil": 0.003, "Cap": 0.012, "Kettle": 0.012, "Wide": 0.01, "Straw": 0.01, "Scarf": 0.02} # metres
const HEAD_MAPS := {"paint_map": "head_paint", "form_map": "head_form", "normal_map": "head_normal", "folds_map": "folds", "brow_map": "brows_own", "micro_map": "micro_normal"}
const LONG_SLEEVE := 0.486
const UNDER := 0.05

static var _book: Dictionary = {}
static var _heroes: Dictionary = {}
static var _made: Dictionary = {}


static func book() -> Dictionary:
	if _book.is_empty():
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	return _book


## What data/heroes.json says of a main woman: from afar, on the plain body, she keeps her own colours.
static func _hero(look: Dictionary) -> Dictionary:
	if not look.has("hero"):
		return {}
	if _heroes.is_empty():
		_heroes = JSON.parse_string(FileAccess.get_file_as_string(HEROES))["women"]
	return _heroes.get(str(look["hero"]), {})


## Whether this body has been given one of the new heads.
static func has_head(model: Node) -> bool:
	var skin: MeshInstance3D = model.find_child("Skin", true, false) as MeshInstance3D
	if skin == null or skin.mesh == null:
		return false
	for s: int in skin.mesh.get_surface_count():
		if skin.mesh.surface_get_material(s) != null and skin.mesh.surface_get_material(s).resource_name == HEAD:
			return true
	return false


static func _said(look: Dictionary) -> Dictionary:
	var skins: Dictionary = book()["skins"]
	return skins.get(str(look.get("skin", "")), skins["w_fair"])


static func _kind(look: Dictionary) -> String:
	return str(DressBook.book().get("skins", {}).get(str(look.get("skin", "")), "white"))


## What her skin says of the form of her face: {"southern": 0.5, "aged": 1.0}.
static func ways(look: Dictionary) -> Dictionary:
	return _said(look).get("ways", {})


static func _pick(key: String, what: String, from: Array) -> Variant:
	return from[absi(hash("%s/%s" % [what, key])) % from.size()]


## `sheet`: one of PAINTED. `hood`: how much a hat or hood shades her brow.
static func paint(sheet: String, look: Dictionary, key: String, turn: int, hood: float, sheets: Dictionary) -> ShaderMaterial:
	match sheet:
		"Eyes":
			return _eye(DressBook.eyes(look).trim_prefix("Eyes_w_"))
		"Lashes":
			return _lashes()
		"Folk_hair":
			return _hair(str(look.get("hair", "#3a2c20")), look.get("parts", {}), _hero(look))
	var said: Dictionary = _said(look)
	var numbers: Dictionary = (said["paint"] as Dictionary).duplicate()
	var worn: Dictionary = look.get("parts", {})
	numbers["lift"] = lerpf(1.0, FaceShape.tone(key, turn), 0.5)
	numbers["grime"] = float(look.get("dirty_skin", 0.0))
	numbers["under"] = UNDER
	if worn.has("Sleeve_long") or worn.has("Chemise"):
		numbers["sleeved"] = LONG_SLEEVE
	if look.has("freckles"):
		numbers["freckles"] = float(look["freckles"])
	if sheet == "Skin":
		numbers["of_body"] = 1.0
		numbers["micro_tiles"] = 20.0
	else:
		_make_up(numbers, look, key, hood)
	var own: Dictionary = _hero(look).get("paint", {})
	for name: String in HER_OWN:
		if own.has(name) and (sheet != "Skin" or name in ["skin", "flush", "freckles", "unevenness", "gloss"]):
			numbers[name] = own[name]
	if not own.is_empty():
		numbers["lift"] = 1.0
		numbers["hair"] = _hero(look)["hair"]
	var cache: String = "%s|%s|%s" % [sheet, look.get("skin", ""), JSON.stringify(numbers)]
	if _made.has(cache):
		return _made[cache]
	var made := ShaderMaterial.new()
	made.shader = SKIN
	if sheet == "Skin":
		var from: Dictionary = sheets.get("Skin_" + str(look.get("skin", "")), sheets.get("Skin_w_fair", {}))
		_map(made, "albedo_map", str(from.get("albedo", "")))
		_map(made, "normal_map", str(from.get("normal", "")))
		_map(made, "micro_map", HERS % "micro_normal")
	else:
		for map: String in HEAD_MAPS:
			_map(made, map, HERS % HEAD_MAPS[map])
	_put(made, numbers)
	_made[cache] = made
	return made


## Lips, brows and lids: somebody's own, always the same; `lips` and `brows` (0 to 4, a row of Hero_brows_own) of the look go first.
static func _make_up(numbers: Dictionary, look: Dictionary, key: String, hood: float) -> void:
	var kind: String = _kind(look)
	var old: float = float(numbers.get("age", 0.0))
	var hair := Color(str(look.get("hair", "#3a2c20")))
	var lips: String = str(book()["old_lips"][kind]) if old > 0.7 else str(_pick(key, "lips", book()["lips"][kind]))
	numbers["lips"] = str(look.get("lips", lips))
	numbers["brow_row"] = float(look.get("brows", _pick(key, "brows", book()["brows"][kind])))
	numbers["hair"] = "#" + hair.to_html(false)
	# brows are darker than the hair and never quite black; those of an old woman have gone with it
	var dark: Color = Color.from_hsv(hair.h, minf(hair.s * 0.8, 0.62), clampf(hair.v * 0.55, 0.08, 0.34 if old < 0.7 else 0.5))
	numbers["brow"] = "#" + dark.to_html(false)
	numbers["brow_much"] = lerpf(0.86, 0.6, old)
	numbers["lid_much"] = lerpf(float(_pick(key, "lids", [0.6, 0.72, 0.85])), 0.4, old)
	numbers["hooded"] = hood


static func _map(made: ShaderMaterial, name: String, path: String) -> void:
	if path != "" and ResourceLoader.exists(path):
		made.set_shader_parameter(StringName(name), load(path))


static func _put(made: ShaderMaterial, numbers: Dictionary) -> void:
	for name: String in numbers:
		var value: Variant = numbers[name]
		made.set_shader_parameter(StringName(name), Color(str(value)) if value is String else value)


static func _eye(name: String) -> ShaderMaterial:
	var cache: String = "eye" + name
	if not _made.has(cache):
		var kinds: Dictionary = book()["eyes"]
		var made := ShaderMaterial.new()
		made.shader = EYE
		_put(made, {"white": "#b2a8a3"})
		_put(made, kinds.get(name, kinds["brown"]))
		_made[cache] = made
	return _made[cache]


## The hair of tools/humans/folk_hair.py: a tenth of it is paler, and so are the tips.
static func _hair(colour: String, worn: Dictionary, own: Dictionary) -> ShaderMaterial:
	colour = str(own.get("hair", colour))
	var hat: String = ""
	for name: String in PRESSED:
		if worn.has(name):
			hat = name
	var caped: bool = CAPES.any(func(cape: String) -> bool: return worn.has(cape))
	var cache: String = "hair" + colour + hat + ("cape" if caped else "") + ("own" if own.has("hair") else "")
	if not _made.has(cache):
		var made := ShaderMaterial.new()
		var hair := Color(colour)
		made.shader = TRESS
		_map(made, "albedo_map", HERS % "hair")
		_put(made, {"tint": colour, "pale": own.get("hair_pale", "#" + Color.from_hsv(hair.h, hair.s * 0.82, minf(hair.v * 1.35 + 0.13, 0.95)).to_html(false))})
		_put(made, own.get("hair_paint", {}))
		if caped:
			_put(made, {"cape": NECKLINE, "over_cloth": 0.0})
		if hat != "":
			_put(made, {"pressed": PRESSED[hat]})
			if DressBook.ON_THE_HEAD.has(hat):
				made.set_shader_parameter(&"hat", BRIM)
		_made[cache] = made
	return _made[cache]


static func _lashes() -> ShaderMaterial:
	if not _made.has("lashes"):
		var made := ShaderMaterial.new()
		made.shader = BROW
		_map(made, "albedo_map", HERS % "lashes")
		_put(made, {"tint": "#17100c", "nearer": 0.001, "dense": 1.9})
		_made["lashes"] = made
	return _made["lashes"]
