class_name StructureKitLadder
extends RefCounted
## The ladder (S2-A): one builder for the kit kind `ladder` and for the prop scenes/props/ladder.tscn, so a
## ladder in a layout and a ladder placed on a site are the same rails and rungs. Conventions follow
## StructureKit: origin at the FOOT, on the line the climber's feet travel; width along X; the wall (and the
## landing at the top) is toward -Z and the climber hangs on the +Z side, facing -Z, as stairs climb toward
## -Z. `h` is the rise from the foot to the landing's floor; `lean` is how far the top stands toward -Z of
## the foot (0 is a vertical ladder, a ladder up a 61 degree flank of rise h leans h / tan(61)).
##
## Two styles. "wood": two rails with rungs between, running `over` metres past the landing so there is
## something to hold while stepping off. "iron": no rails, each rung a staple driven into a stone face.
## The visible bars carry no collision of their own; one thin box stands for the whole ladder (`collide`),
## so a body can neither walk through it nor snag on a rung.
##
## A piece from here carries a `climb` spec the way a lit piece carries `lights`: attach() gives every
## placement of the piece its Ladder interactable (the E prompt at the foot and at the top), which is what
## makes a layout's ladder climbable. Other scripts reach this file by preload, not by class name: a class
## added without an editor import is not in .godot's class cache, and the headless suite runs from that.

const LADDER_SCRIPT := "res://scripts/systems/interactables/ladder.gd"
const KIND := "ladder"
const STYLE_WOOD := "wood"
const STYLE_IRON := "iron"
const RAIL := 0.07
const RUNG := 0.04
## Metres the rails (wood) or the rung bar (iron) stand off the z = 0 line, toward the climber.
const WOOD_FACE := 0.06
const IRON_FACE := 0.12
const MIN_SPACING := 0.15
const MAX_SPACING := 0.4

const DEFAULTS := {
	"h": 4.0, "lean": 0.0, "w": 0.5, "rung": 0.3, "over": 0.9, "landing": 0.7, "sink": 0.0,
	"style": STYLE_WOOD, "mat": "", "collide": true,
}


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	if kind != KIND:
		return {}
	return ladder(spec_of(p), name)


## Every parameter with its default, numbers clamped to what can be built. `mat` empty picks the style's
## own (planks for wood, iron for iron); `over` defaults to 0 for iron, which has no rails to run on.
static func spec_of(p: Dictionary) -> Dictionary:
	var style: String = STYLE_IRON if str(p.get("style", STYLE_WOOD)) == STYLE_IRON else STYLE_WOOD
	var mat: String = str(p.get("mat", ""))
	if mat.is_empty():
		mat = "iron" if style == STYLE_IRON else "planks"
	return {
		"h": maxf(_f(p, "h", DEFAULTS["h"]), 0.5),
		"lean": maxf(_f(p, "lean", 0.0), 0.0),
		"w": clampf(_f(p, "w", DEFAULTS["w"]), 0.3, 1.2),
		"rung": clampf(_f(p, "rung", DEFAULTS["rung"]), MIN_SPACING, MAX_SPACING),
		"over": maxf(_f(p, "over", 0.0 if style == STYLE_IRON else DEFAULTS["over"]), 0.0),
		"landing": maxf(_f(p, "landing", DEFAULTS["landing"]), 0.0),
		"sink": maxf(_f(p, "sink", 0.0), 0.0),
		"style": style, "mat": mat, "collide": bool(p.get("collide", true)),
	}


## Foot-to-landing distance along the ladder.
static func length_of(spec: Dictionary) -> float:
	return Vector2(float(spec["h"]), float(spec["lean"])).length()


## Heights along the ladder (0 at the foot) of every rung: one spacing above the foot, then every spacing
## up to the top of the rails, so the last one is never more than a spacing short of the landing.
static func rung_heights(spec: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var spacing: float = float(spec["rung"])
	var top: float = length_of(spec) + float(spec["over"])
	var at: float = spacing
	while at <= top - RUNG:
		out.append(at)
		at += spacing
	return out


## The slope of the ladder as a transform: +Y of it runs foot to top, +Z of it faces the climber.
static func slope_of(spec: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -atan2(float(spec["lean"]), float(spec["h"]))), Vector3.ZERO)


static func ladder(spec: Dictionary, name: String = "") -> Dictionary:
	var mat: String = str(spec["mat"])
	var b: StructureMeshBuilder = StructureKit.builder(mat, name)
	var slope: Transform3D = slope_of(spec)
	var w: float = float(spec["w"])
	var sink: float = float(spec["sink"])
	var top: float = length_of(spec) + float(spec["over"])
	var iron: bool = str(spec["style"]) == STYLE_IRON
	var face: float = IRON_FACE if iron else WOOD_FACE
	if not iron:
		for side: float in [-1.0, 1.0]:
			b.add_box(slope * _at(side * w * 0.5, (top - sink) * 0.5, face), Vector3(RAIL, top + sink, RAIL), false)
	for at: float in rung_heights(spec):
		b.add_box(slope * _at(0.0, at, face), Vector3(w, RUNG, RUNG), false)
		if iron:
			for side: float in [-1.0, 1.0]:
				b.add_box(slope * _at(side * (w - RUNG) * 0.5, at, face * 0.5), Vector3(RUNG, RUNG, face), false)
	if bool(spec["collide"]):
		var shape := BoxShape3D.new()
		shape.size = Vector3(w + RAIL, top + sink, face + RAIL * 0.5)
		b.shapes.append({"shape": shape, "transform": slope * _at(0.0, (top - sink) * 0.5, shape.size.z * 0.5)})
	var piece: Dictionary = StructureKitProps.finish(KIND, [[b, mat]])
	piece["climb"] = spec
	return piece


## One Ladder interactable per placement of a piece that carries a `climb` spec; nothing for any other
## piece. The node is named by its index, so a site built twice has the same tree (Settlements.fingerprint).
static func attach(root: Node3D, piece: Dictionary, placements: Array) -> int:
	var spec: Variant = piece.get("climb", null)
	if not spec is Dictionary:
		return 0
	var script: GDScript = load(LADDER_SCRIPT) as GDScript
	for i: int in placements.size():
		var mount: Node3D = script.new() as Node3D
		mount.name = "Climb%d" % i
		mount.set(&"build_geometry", false)
		mount.call(&"apply_spec", spec)
		mount.transform = placements[i]
		root.add_child(mount)
		mount.call(&"build")
	return placements.size()


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


static func _f(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if v is float or v is int else fallback
