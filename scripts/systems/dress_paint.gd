extends RefCounted
## Paints the women of tools/build_women.py (W23-A): which layer lies on which, what cloth is made of what, and the
## colours, patterns and borders data/dresses.json names. FolkLook asks for one material a surface; they are shared.

const DRESS := preload("res://scripts/systems/human_dress.gdshader")
const BROW := preload("res://scripts/systems/human_brow.gdshader")
const EYE := preload("res://scripts/systems/human_eye.gdshader")
## Metres a piece stands back behind what is worn over it; what is not named here lies on top.
const UNDER := {
	"Hose": 0.045, "Slippers": 0.040, "Boots": 0.034, "Trousers": 0.040, "Chemise": 0.030, "Mail": 0.026, "Sleeve_long": 0.020, "Top_round": 0.012, "Top_square": 0.012,
	"Top_high": 0.012, "Top_wrap": 0.010, "Skirt_line": 0.008, "Skirt_full": 0.010, "Skirt_knee": 0.008, "Skirt_short": 0.008, "Skirt_train": 0.008, "Skirt_wrap": 0.008,
	"Skirt_petal": 0.008, "Skirt_tier": 0.008, "Vestment": 0.008, "Shift": 0.012, "Sleeve_puff": 0.004, "Sleeve_short": 0.004, "Sleeve_bell": 0.0, "Sleeve_trail": 0.0,
	"Skirt_open": 0.0, "Bodice": -0.018, "Girdle": -0.024, "Tabard": -0.024, "Sash": -0.030, "Belt": -0.032, "Cord": -0.032, "Chain": -0.030, "Ribbons": -0.012, "Pinafore": -0.024,
	"Smithbib": -0.024, "Halfplate": -0.020, "Harness": -0.020, "Shawl": -0.055, "Capelet": -0.050, "Fur": -0.045, "Cloak": -0.030, "Mantle": -0.030, "Hood": -0.016, "Scarf": -0.010, "Veil": -0.030,
	"Bracers": -0.008, "Bag": -0.020, "Bangle": -0.006, "Bangles": -0.006, "Anklet": -0.006, "Necklace": -0.002, "Bindi": -0.006,
}
const LONG: Array[String] = ["Skirt_line", "Skirt_full", "Skirt_train", "Skirt_open", "Skirt_tier", "Skirt_wrap", "Vestment", "Shift"]
## Feet and legs under a long skirt: they stand well back, and nothing of them above the ankle is drawn at all.
const LEGS: Array[String] = ["Hose", "Slippers", "Boots", "Trousers"]
const LEG_UNDER := 0.16
const ANKLE := Vector3(1.0, 0.33, 3.0)
const CLOTHS := {
	"Linen": {"fuzz": 0.25, "gloss": 0.22, "bump": 0.55}, "Wool": {"fuzz": 0.55, "gloss": 0.2, "bump": 0.28}, "Velvet": {"fuzz": 1.7, "gloss": 0.35, "bump": 0.8},
	"Silk": {"fuzz": 0.35, "gloss": 0.62, "bump": 0.3}, "Suede": {"fuzz": 0.5, "gloss": 0.22, "bump": 0.8}, "Yarn": {"fuzz": 0.5, "gloss": 0.15, "bump": 1.1},
	"Fur": {"fuzz": 1.1, "gloss": 0.2, "bump": 0.6}, "Gold": {"fuzz": 0.0, "gloss": 0.5, "bump": 0.6}, "Hide": {"fuzz": 0.1, "gloss": 0.35, "bump": 0.9},
	"Steel": {"fuzz": 0.0, "gloss": 0.5, "bump": 0.35}, "Plate": {"fuzz": 0.0, "gloss": 0.5, "bump": 0.4}, "Mail": {"fuzz": 0.0, "gloss": 0.5}, "Straps": {"fuzz": 0.0, "gloss": 0.4}, "Boots": {"fuzz": 0.05, "gloss": 0.4},
}
const TRIMS: Array[String] = ["braid", "stitch", "vine", "lace", "leaf", "gold", "pearl", "key"]
const TRIM_WIDE := {"braid": 0.026, "stitch": 0.026, "vine": 0.045, "lace": 0.042, "leaf": 0.042, "gold": 0.046, "pearl": 0.026, "key": 0.034}
## The great hems carry a broader border than neck and cuff.
const HEM_WIDE := 1.7
const METAL: Array[String] = ["gold", "pearl"]
const HALF := 0.5 # a uv runs one in half a metre
const STOCKING := "#8a7f68"

static var _made: Dictionary = {}


## What must be said to a piece besides its colour: how far back it stands, and what of it is never drawn.
static func layered(piece: String, worn: Dictionary, own: Dictionary) -> void:
	own["under"] = float(UNDER.get(piece, 0.0))
	if (piece == "Chemise" or piece == "Sleeve_long") and (worn.has("Sleeve_bell") or worn.has("Sleeve_trail")):
		own["under"] = 0.05
	if piece.begins_with("Skirt") or piece == "Vestment" or piece == "Shift":
		own["inside_back"] = 0.28
	elif piece.begins_with("Sleeve_bell") or piece.begins_with("Sleeve_trail"):
		own["inside_back"] = 0.05
	if LEGS.has(piece) and LONG.any(func(n: String) -> bool: return worn.has(n)):
		own["under"] = LEG_UNDER
		if not worn.has("Skirt_open") or worn.has("Skirt_full"):
			own["tucked"] = ANKLE
	if (piece.begins_with("Skirt") or piece == "Vestment") and own.has("trim") and not own.has("trim_wide"):
		own["trim_wide"] = float(TRIM_WIDE.get(own["trim"], 0.04)) * HEM_WIDE


static func eye(from: Dictionary) -> ShaderMaterial:
	var key: String = "eye" + str(from.get("albedo", ""))
	if not _made.has(key):
		var made := ShaderMaterial.new()
		made.shader = EYE
		made.set_shader_parameter(&"albedo_map", load(str(from["albedo"])))
		_made[key] = made
	return _made[key]


## Brows are a shade darker than the hair and never quite black; lashes are nearly so.
static func brow(from: Dictionary, lash: bool, hair: String, face: Dictionary, over: Callable) -> ShaderMaterial:
	var key: String = "brow%s%s%s" % [lash, hair, JSON.stringify(face)]
	if not _made.has(key):
		var made := ShaderMaterial.new()
		made.shader = BROW
		made.set_shader_parameter(&"albedo_map", load(str(from["albedo"])))
		var h := Color(hair)
		var want := Color.from_hsv(h.h, h.s * 0.85, clampf(h.v * 0.78, 0.11, 0.56))
		made.set_shader_parameter(&"tint", Color("#2a1d16") if lash else over.call(want, from.get("mean", [])))
		made.set_shader_parameter(&"lift", 3.0 if lash else 1.0)
		made.set_shader_parameter(&"inner", 0.0 if lash else 0.024)
		for shape: String in face:
			made.set_shader_parameter(StringName(shape), face[shape])
		_made[key] = made
	return _made[key]


## `over` turns a wanted colour into the tint that gives it on this sheet (FolkLook._over).
static func cloth(sheet: String, sheets: Dictionary, look: Dictionary, own: Dictionary, over: Callable) -> ShaderMaterial:
	var said: Dictionary = {"grime": 0.05, "mud_line": 0.22, "grain": 1.0}
	said.merge(CLOTHS.get(sheet, {}), true)
	for name: String in ["grime", "damp", "mud_line"]:
		if look.has(name):
			said[name] = look[name]
	said.merge(own, true)
	var key: String = sheet + JSON.stringify(said)
	if _made.has(key):
		return _made[key]
	var from: Dictionary = sheets.get(sheet, {})
	var made := ShaderMaterial.new()
	made.shader = DRESS
	for map: String in ["albedo", "normal", "orm"]:
		if from.has(map) and ResourceLoader.exists(str(from[map])):
			made.set_shader_parameter(StringName(map + "_map"), load(str(from[map])))
	if from.has("metres"):
		said["grain"] = HALF / float(from["metres"])
	for number: String in ["lift", "bump", "grime", "mud_line", "damp", "shade", "fuzz", "gloss", "grain", "under", "inside_back", "stir"]:
		if said.has(number):
			made.set_shader_parameter(StringName(number), float(said[number]))
	if said.has("tucked"):
		made.set_shader_parameter(&"tucked", said["tucked"])
	var mean: Array = from.get("mean", [])
	var tint := Color(str(said.get("tint", "#8a8070"))) if str(said.get("tint", "")) != "" else Color("#8a8070")
	var second := Color(str(said.get("second", "#c9b98e")))
	made.set_shader_parameter(&"tint", over.call(tint, mean))
	var woven: Dictionary = sheets.get("Pattern_" + str(said.get("pattern", "")), {})
	if not woven.is_empty() and ResourceLoader.exists(str(woven["albedo"])):
		made.set_shader_parameter(&"pattern_map", load(str(woven["albedo"])))
		made.set_shader_parameter(&"pattern", HALF / float(woven["metres"]))
		made.set_shader_parameter(&"second", over.call(second, mean))
	var row: int = TRIMS.find(str(said.get("trim", "")))
	if row >= 0 and sheets.has("Trims"):
		var name: String = TRIMS[row]
		made.set_shader_parameter(&"trim_map", load(str(sheets["Trims"]["albedo"])))
		made.set_shader_parameter(&"trim_row", float(row))
		made.set_shader_parameter(&"trim_wide", float(said.get("trim_wide", TRIM_WIDE[name])))
		made.set_shader_parameter(&"trim_colour", Color(str(said.get("trim_tint", said.get("second", "#d6c8a4")))))
		made.set_shader_parameter(&"trim_ground", over.call(Color.from_hsv(tint.h, minf(tint.s * 1.1, 1.0), tint.v * 0.55), mean))
		made.set_shader_parameter(&"trim_metal", 0.8 if METAL.has(name) and said.has("trim_tint") else 0.0)
	_made[key] = made
	return made
