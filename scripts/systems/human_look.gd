class_name HumanLook
extends RefCounted
## Gives a figure built by tools/build_humans.py its shaders. The glb carries plain materials with the textures in
## them; the name of a material says what it is made of. One ShaderMaterial per source material and look, shared by
## every figure that wears it. A model of the old flat-coloured family has no such names and is left alone.

const CLOTH := preload("res://scripts/systems/human_cloth.gdshader")
const SKIN := preload("res://scripts/systems/human_skin.gdshader")
const HAIR := preload("res://scripts/systems/human_hair.gdshader")
const MenLook := preload("res://scripts/systems/men_look.gd")
const HAIRY: Array[String] = ["Hair", "Beard", "Brows", "Lashes"]
## Surfaces that keep the glb's own material: a wet eye needs nothing more, the sword is the scene's business.
const PLAIN: Array[String] = ["Eyes", "Metal", "Metal_Dark", "Brown2"]
const NUMBERS: Array[String] = ["lift", "bump", "grime", "mud_line", "damp", "shade", "bounce", "wrap", "fuzz", "scatter", "cut", "fray", "hem", "sway", "holes", "holes_top", "matt", "hollow", "hooded"]
## Armour shaped for the figure waits hidden in its file (tools/humans/plate.py); ArmourKit takes it from there.
const FIT := "Fit_"
## The sheet an item's `cloth` is made of, and the node of the file that carries it.
const SHEETS := {"iron": "Fit_head_iron", "leather": "Fit_chest", "cloth": "Fit_legs"}
const ARMOUR := {
	"iron": {"grime": 0.3, "mud_line": 0.3, "fuzz": 0.0, "fray": 0.0, "lift": 6.0},
	"leather": {"grime": 0.35, "mud_line": 0.3, "fuzz": 0.0, "fray": 0.0, "lift": 3.4},
	"cloth": {"grime": 0.5, "mud_line": 0.4, "fuzz": 0.35, "fray": 0.0, "lift": 3.0},
}
## Where a cloak hangs from, metres above the ground: a garment's `length` is measured down from here.
const SHOULDER := 1.52
const COLOURS: Array[String] = ["tint", "grime_colour"]

static var _made: Dictionary = {}


## Whether this model came from tools/build_humans.py or tools/build_folk.py; the bare bones of the second count too.
static func is_human(model: Node) -> bool:
	if model != null and not model.find_children("Skull", "MeshInstance3D", true, false).is_empty():
		return true
	return model != null and not model.find_children("Skin", "MeshInstance3D", true, false).is_empty() \
			and not (model.find_children("Eyes", "MeshInstance3D", true, false) + model.find_children("Face", "MeshInstance3D", true, false)).is_empty()


## `look` may name a surface: {"grime": 0.5, "Robe": {"tint": "#8a8478"}}. `key` tells one look from another.
static func dress(model: Node, look: Dictionary = {}, key: String = "") -> void:
	var man: bool = MenLook.has_head(model) # his head and hands are those of the men of the Vale (W30)
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.mesh == null or part.skin == null:
			continue
		if part.name.begins_with(FIT):
			part.visible = false
			continue
		for s: int in part.mesh.get_surface_count():
			var source: BaseMaterial3D = part.mesh.surface_get_material(s) as BaseMaterial3D
			if man and source != null and MenLook.HIS.has(source.resource_name):
				part.set_surface_override_material(s, MenLook.paint_player(part, s))
				continue
			if source == null or PLAIN.has(source.resource_name):
				continue
			part.set_surface_override_material(s, material_for(source, look, key))


## What a piece of found armour is painted with on a figure of this kind: the item's colour over a real sheet.
static func armour(model: Node, definition: Dictionary, own: Dictionary = {}) -> Material:
	var made_of: String = str(definition.get("cloth", "iron"))
	var carrier: MeshInstance3D = model.get_node_or_null(NodePath(SHEETS.get(made_of, SHEETS["iron"]))) as MeshInstance3D
	if carrier == null or carrier.mesh == null:
		return null
	var look: Dictionary = own if not own.is_empty() else (ARMOUR.get(made_of, ARMOUR["iron"]) as Dictionary).duplicate()
	# the colours of the items were picked for flat paint; on a lit weave they shout
	var colour := Color(str(definition.get("colour", "#55544f")))
	look["tint"] = "#" + colour.lerp(Color.from_hsv(colour.h, 0.0, colour.v * 0.93), 0.35).to_html(false)
	return material_for(carrier.mesh.surface_get_material(0) as BaseMaterial3D, look, "armour%s%s" % [look["tint"], look.get("hem", "")])


## A garment of data/garments.json on a figure of this kind: the cloak from its file, in the garment's colour and
## cut to its length. Null when the figure brought none.
static func cloak(model: Node, entry: Dictionary) -> MeshInstance3D:
	var hung: MeshInstance3D = model.get_node_or_null(FIT + "cloak") as MeshInstance3D
	if hung == null or hung.mesh == null:
		return null
	var made_of: String = str(entry.get("cloth", "cloth"))
	var look: Dictionary = (ARMOUR.get(made_of, ARMOUR["cloth"]) as Dictionary).duplicate()
	look["hem"] = maxf(0.32, SHOULDER - float(entry.get("length", 0.8)))
	look["fray"] = float(entry.get("fray", 0.04))
	look["sway"] = float(entry.get("sway", 0.03))
	var painted: Material = armour(model, {"cloth": made_of, "colour": str(entry.get("colour", "#3a3129"))}, look)
	var worn := hung.duplicate() as MeshInstance3D
	worn.visible = true
	worn.material_override = painted
	return worn


static func material_for(source: BaseMaterial3D, look: Dictionary, key: String) -> ShaderMaterial:
	var name: String = source.resource_name
	var cache: String = "%s|%s|%d" % [key, name, source.get_instance_id()]
	if _made.has(cache):
		return _made[cache]
	var made := ShaderMaterial.new()
	made.shader = SKIN if name == "Skin" else (HAIR if HAIRY.has(name) else CLOTH)
	made.set_shader_parameter(&"albedo_map", source.albedo_texture)
	made.set_shader_parameter(&"normal_map", source.normal_texture)
	made.set_shader_parameter(&"orm_map", source.roughness_texture)
	if HAIRY.has(name):
		made.set_shader_parameter(&"cut", source.alpha_scissor_threshold)
	for layer: Dictionary in [look, look.get(name, {})]:
		for number: String in NUMBERS:
			if layer.has(number):
				made.set_shader_parameter(StringName(number), float(layer[number]))
		for colour: String in COLOURS:
			if layer.has(colour):
				made.set_shader_parameter(StringName(colour), Color(str(layer[colour])))
	_made[cache] = made
	return made
