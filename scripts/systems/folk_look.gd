class_name FolkLook
extends RefCounted
## Dresses one of the textured people of tools/build_folk.py (C-BODY): characters/folk_<body>.glb holds a chest of
## clothes that fit that body, and a `look` (data/npcs.json, data/enemies.json) says which are worn and in what colour:
##   skin          a skin of data/people_sheets.json ("man_old"); hair: the colour of hair, brows and beard
##   eyes          "" grey, "brown", "dead"
##   parts         {"Tunic": "#5a5040", "Hood": {"tint": "#444036", "fray": 0.1}, "Apron": {"sheet": "Hide", ...}}
##   grime damp mud_line rust     for the whole figure; ghost: the cold breath of the Bell-Ringer
##   right left                   gear, as CastLook.hold gives it
##   less                         what the dress hides anyway: ["Face"] behind a closed helm, a skeleton's ["Hidebits"]
##   bone sinew                   a skeleton's two colours
##   ways                         [{...}, ...]: every new figure takes the next one's keys over these
## Nobody has the same face as another: face_shape.gd draws one from `key`.
## A colour is the average the finished cloth has, whatever sheet it is woven of. What is not worn is freed.

const SHEETS := "res://data/people_sheets.json"
const PREFIX := "folk_"
const FaceShape := preload("res://scripts/systems/face_shape.gd")
const ON_THE_FACE: Array[String] = ["Brows", "Brows_thin", "Brows_old", "Beard"]
const ALWAYS: Array[String] = ["Skin", "Face"]
## What a skeleton is made of, and which colour of the look each has.
const BONES := {"Skull": "bone", "Spine": "bone", "Cage": "bone", "Limbs": "bone", "Sinew": "sinew", "Hidebits": "sinew", "Grip": "sinew"}
const BONE_COLOURS := {"bone": "#76684f", "sinew": "#35231a"}
## Pieces nobody can make out further off than this, in metres.
const FACE_FAR := 32.0
const SMALL_FAR := 70.0
const SMALL: Array[String] = ["Belt", "Bracers", "Stubble", "Blindfold", "Hidebits", "Grip"]
const HAIR_SHEETS: Array[String] = ["Brows", "Brows_thin", "Brows_old", "Lashes", "Beard"]
const WAYS := {
	"cloth": {"grime": 0.5, "fuzz": 0.35, "fray": 0.03},
	"Hide": {"fuzz": 0.0, "fray": 0.0, "bump": 1.0}, "Straps": {"fuzz": 0.0, "fray": 0.0}, "Boots": {"fuzz": 0.0, "fray": 0.0},
	"Bone": {"fuzz": 0.0, "fray": 0.0, "hollow": 1.0, "bump": 1.0},
	"Plate": {"fuzz": 0.0, "fray": 0.0, "grime": 0.35, "mud_line": 0.3, "bump": 0.45}, "Mail": {"fuzz": 0.0, "fray": 0.02},
}
## Under what each piece is hidden, and where: half a width from the middle, from this height up to that one, in metres
## of the resting figure. A knee or a shoulder blade would push it through the cloth over it.
const TUCKED := {
	"Shirt": [["Tunic", "Coat", "Gown"], Vector3(0.17, 0.0, 1.485)],
	"Mail": [["Tunic", "Coat"], Vector3(0.15, 0.80, 1.47)],
	"Boots": [["Gown", "Habit", "Skirt"], Vector3(1.0, 0.29, 3.0)],
}

static var _sheets: Dictionary = {}
static var _made: Dictionary = {}
static var _turn: Dictionary = {}
static var _faces: Dictionary = {}


static func is_folk(path: String) -> bool:
	return path.get_file().begins_with(PREFIX)


static func sheets() -> Dictionary:
	if _sheets.is_empty() and FileAccess.file_exists(SHEETS):
		_sheets = (JSON.parse_string(FileAccess.get_file_as_string(SHEETS)) as Dictionary)["sheets"]
	return _sheets


## `model` is a fresh instance of a folk glb.
static func dress(model: Node3D, said: Dictionary, key: String, gear: Dictionary = {}) -> void:
	var look: Dictionary = next_way(said, key)
	var worn: Dictionary = look.get("parts", {})
	var hood: float = 1.0 if worn.has("Hood") or worn.has("Helm") else (0.55 if worn.has("Scarf") or worn.has("Wide") or worn.has("Straw") else 0.0)
	var turn: int = _next_face(said, key)
	var face: Dictionary = FaceShape.of(str(look.get("model", "")), key, turn)
	var ghost: ShaderMaterial = CastLook.material_for(look, key) if bool(look.get("ghost", false)) else null
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.name == &"Sword":
			_learn_grip(model, part)
		var bone: String = str(BONES.get(String(part.name), ""))
		if not worn.has(String(part.name)) and not ALWAYS.has(String(part.name)) and bone == "":
			part.get_parent().remove_child(part)
			part.free()
			continue
		if part.name == &"Face":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.visibility_range_end = FACE_FAR
		elif SMALL.has(String(part.name)):
			part.visibility_range_end = SMALL_FAR
		if ghost != null:
			part.material_override = ghost
			continue
		for s: int in part.mesh.get_surface_count():
			var sheet: String = part.mesh.surface_get_material(s).resource_name
			var own: Dictionary = _own(worn.get(String(part.name), ""))
			match sheet:
				"Skin":
					sheet = "Skin_" + str(look.get("skin", "man_worn"))
					own = {"hooded": hood, "grime": float(look.get("dirty_skin", 0.3)), "lift": FaceShape.tone(key, turn)}
					own.merge(face)
				"Eyes":
					sheet = "Eyes" if str(look.get("eyes", "")) == "" else "Eyes_" + str(look["eyes"])
				_:
					sheet = str(own.get("sheet", sheet))
					if bone != "":
						own = {"tint": str(look.get(bone, BONE_COLOURS[bone]))}
						if part.name == &"Hidebits":
							own["fray"] = 0.09
			if part.name == &"Scarf" and not own.has("fray"):
				own["fray"] = 0.004 # hemmed: its face is cut out by the same distance
			if own.get("tint", "") == "" and (HAIR_SHEETS.has(sheet) or sheet.begins_with("Hair")):
				own["tint"] = str(look.get("hair", "#3a2c20"))
			if ON_THE_FACE.has(sheet):
				own.merge(face)
			if TUCKED.has(String(part.name)) and (TUCKED[String(part.name)][0] as Array).any(func(n: String) -> bool: return worn.has(n)):
				own["tucked"] = TUCKED[String(part.name)][1]
			part.set_surface_override_material(s, paint(sheet, look, own))
	for slot: String in ["right", "left", "back"]:
		var id: String = str(look.get(slot, ""))
		if id != "" and gear.has(id):
			CastLook.hold(model, slot, id, gear[id], null, look, key)
	_close_fists(model, look)
	for name: String in look.get("less", []): # only now: a face is one of the marks of a human hand
		var hidden: Node = model.find_child(name, true, false)
		if hidden != null:
			hidden.get_parent().remove_child(hidden)
			hidden.free()


## A person of the village is always the same one; the fighters of a kind (they alone name their `eyes` dead or have
## dirt on their skin) take the next face each time one is made.
static func _next_face(look: Dictionary, key: String) -> int:
	if not look.has("dirty_skin"):
		return 0
	var turn: int = int(_faces.get(key, 0))
	_faces[key] = turn + 1
	return turn


## The look with one of its `ways` laid over it; they are taken in turn, so a group is never all alike.
static func next_way(look: Dictionary, key: String) -> Dictionary:
	var ways: Array = look.get("ways", [])
	if ways.is_empty():
		return look
	var turn: int = int(_turn.get(key, 0))
	_turn[key] = turn + 1
	var out: Dictionary = look.duplicate()
	out.merge(ways[turn % ways.size()], true)
	return out


static func _own(said: Variant) -> Dictionary:
	return (said as Dictionary).duplicate() if said is Dictionary else {"tint": str(said)}


# The figure's own sword says where its fist is; CastLook.hold asks for it.
static func _learn_grip(model: Node3D, sword: Node3D) -> void:
	var up: Vector3 = CastLook.chain(sword, model).origin
	model.set_meta(&"grip", up - CastLook.rest_of(model, "Middle1.R"))


static func _close_fists(model: Node3D, look: Dictionary) -> void:
	var right: bool = str(look.get("right", "")) != ""
	var left: bool = str(look.get("left", "")) != ""
	if not right and not left:
		return
	var seat: Node = model.find_child("Ride_Middle1_R", true, false)
	if seat == null:
		seat = model.find_child("Ride_Middle1_L", true, false)
	if seat == null:
		seat = model.find_child("Ride_LowerArm_L", true, false)
	var fist: HandHold = HandHold.on(seat)
	if fist != null:
		fist.holding = right
		fist.left_holding = left


## One material for everybody who wears this sheet in this state.
static func paint(sheet: String, look: Dictionary, own: Dictionary) -> ShaderMaterial:
	var from: Dictionary = sheets().get(sheet, {})
	var said: Dictionary = (WAYS["cloth"] as Dictionary).duplicate() if str(from.get("kind", "")) == "cloth" else {}
	said.merge(WAYS.get(sheet, {}), true)
	for name: String in ["grime", "damp", "mud_line", "grime_colour"]:
		if look.has(name):
			said[name] = look[name]
	said.merge(own, true)
	var cache: String = sheet + JSON.stringify(said)
	if _made.has(cache):
		return _made[cache]
	var made := ShaderMaterial.new()
	match str(from.get("kind", "cloth")):
		"hair": made.shader = HumanLook.HAIR
		"skin": made.shader = HumanLook.SKIN
		"eyes":
			made.shader = HumanLook.SKIN
			said = {"damp": 1.0, "grime": 0.0, "bump": 0.0, "scatter": 0.0}
		_: made.shader = HumanLook.CLOTH
	for map: String in ["albedo", "normal", "orm"]:
		if from.has(map) and ResourceLoader.exists(str(from[map])):
			made.set_shader_parameter(StringName(map + "_map"), load(str(from[map])))
	for number: String in HumanLook.NUMBERS:
		if said.has(number):
			made.set_shader_parameter(StringName(number), float(said[number]))
	for shape: String in ["nose_at", "face_nose", "face_side", "face_brow"]:
		if said.has(shape):
			made.set_shader_parameter(StringName(shape), said[shape])
	if said.has("tucked"):
		made.set_shader_parameter(&"tucked", said["tucked"])
	if said.has("grime_colour"):
		made.set_shader_parameter(&"grime_colour", Color(str(said["grime_colour"])))
	if str(said.get("tint", "")) != "":
		made.set_shader_parameter(&"tint", _over(Color(str(said["tint"])), from.get("mean", [])))
	_made[cache] = made
	return made


# The tint that turns a sheet's average into the wanted colour. The shader multiplies in linear light.
static func _over(want: Color, mean: Array) -> Color:
	if mean.size() != 3:
		return want
	var w: Color = want.srgb_to_linear()
	return Color(w.r / maxf(float(mean[0]), 0.01), w.g / maxf(float(mean[1]), 0.01), w.b / maxf(float(mean[2]), 0.01)).linear_to_srgb()
