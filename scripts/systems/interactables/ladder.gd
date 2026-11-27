extends Interactable
class_name Ladder
## A ladder (S2-A): rails and rungs from StructureKitLadder, an E prompt at the foot (this node) and another
## at the top (the Top child), and nothing else. It never moves the player itself: interacting hands the
## climber's PlayerClimb the ladder's world-space path and the player does the rest, so a ladder nobody is
## on runs no code at all (no _process, and the base's glow pulse is off because there is no %Glow).
##
## Stand it with its origin at the foot and its -Z toward the wall: site props do that with `at` and `yaw`
## (yaw 0 faces a wall on the site's -Z side). `height` is the rise from the foot to the landing's floor.
## The foot may sit below the ground or the water -- the climber takes hold at their own height and lets go
## at the first floor on the way down -- so for a ladder out of the sea put the foot about 1.5 m under the
## surface, where a swimmer's feet hang.

const Kit := preload("res://scripts/systems/structures/kit_ladder.gd")
const Climb := preload("res://scripts/systems/player_climb.gd")

## Rise from the foot to the landing's floor, metres.
@export var height: float = 4.0
## Metres the top stands toward the wall (-Z) of the foot. 0 is vertical.
@export var lean: float = 0.0
@export var width: float = 0.5
@export var rung_spacing: float = 0.3
## Metres the rails run on above the landing. Negative keeps the style's own (0.9 wood, 0 iron).
@export var overrun: float = -1.0
## Metres beyond the top, toward the wall, where the climber is put down.
@export var landing: float = 0.7
## Metres the rails reach below the foot, for a foot standing on a slope.
@export var sink: float = 0.0
## "wood" (rails and rungs) or "iron" (staples in a stone face).
@export var style: String = "wood"
## Material kind from data/structures/materials.json; empty keeps the style's own (planks, iron).
@export var material: String = ""
## Whether the ladder is a thin wall to walk into. Off for one a body must pass through.
@export var solid: bool = true
## Off when a kit piece already drew the rails (StructureKitLadder.attach).
@export var build_geometry: bool = true
@export var draw_distance: float = 160.0

var _climb: Climb = null


## The E target at the top: same prompt, same ladder, same rule. On a short ladder the detector can pick
## this one from the ground (it reaches 3.2 m), so it must not assume the climber stands on the landing.
class TopMount extends Interactable:
	func prompt_text() -> String:
		return (get_parent() as Interactable).prompt_text()

	func _on_interact(who: Node) -> void:
		get_parent().call(&"mount", who)


func _init() -> void:
	prompt = "Climb"


func _ready() -> void:
	super()
	monitoring = false
	build()


## The kit's parameter table for this ladder (StructureKitLadder.spec_of fills and clamps it).
func spec() -> Dictionary:
	var p: Dictionary = {"h": height, "lean": lean, "w": width, "rung": rung_spacing, "landing": landing,
			"sink": sink, "style": style, "mat": material, "collide": solid}
	if overrun >= 0.0:
		p["over"] = overrun
	return Kit.spec_of(p)


func apply_spec(s: Dictionary) -> void:
	height = float(s["h"])
	lean = float(s["lean"])
	width = float(s["w"])
	rung_spacing = float(s["rung"])
	overrun = float(s["over"])
	landing = float(s["landing"])
	sink = float(s["sink"])
	style = str(s["style"])
	material = str(s["mat"])
	solid = bool(s["collide"])


## Rails, the two reach shapes and the top mount. Public because the test runner has no tree to ready in;
## safe to call again after changing a property.
func build() -> void:
	for child_name: String in ["Piece", "Reach", "Top"]:
		var old: Node = get_node_or_null(NodePath(child_name))
		if old != null:
			remove_child(old)
			old.free()
	var s: Dictionary = spec()
	if build_geometry:
		var piece: Node3D = StructureKit.make_node(Kit.ladder(s, String(id)), "Piece")
		var mesh: MeshInstance3D = piece.get_node(^"Mesh") as MeshInstance3D
		mesh.visibility_range_end = draw_distance
		add_child(piece)
	add_child(_reach("Reach", Vector3(0.0, 1.0, 0.3)))
	var top := TopMount.new()
	top.name = "Top"
	top.prompt = prompt
	top.position = top_local() + Vector3(0.0, 0.0, -float(s["landing"]) * 0.5)
	top.add_child(_reach("Reach", Vector3(0.0, 0.8, 0.0)))
	add_child(top)


## The top of the climb, in the ladder's own space.
func top_local() -> Vector3:
	return Vector3(0.0, height, -lean)


## Where the climber is put down at the top, in the ladder's own space.
func landing_local() -> Vector3:
	return top_local() + Vector3(0.0, 0.0, -landing)


## The climb path in world space (in the parent's space when there is no tree).
func path() -> Dictionary:
	var xform: Transform3D = global_transform if is_inside_tree() else transform
	return Climb.path_from(xform, height, lean, landing)


## Put `who` on the ladder at their own height: someone on the landing is above the top and so takes hold
## just below it, someone at the foot or in the water takes hold where they are, whichever prompt they used.
## False when they cannot climb or their climb refuses (mid-roll, aboard, dead).
func mount(who: Node) -> bool:
	var climb: Climb = who.call(&"get_climb") as Climb if who != null and who.has_method(&"get_climb") else null
	if climb == null or not climb.mount(who as PlayerController, path(), false, get_instance_id()):
		return false
	_climb = climb
	return true


## Whether someone is on this ladder now.
func is_climbed() -> bool:
	return _climb != null and _climb.active and _climb.ladder_id == get_instance_id()


func prompt_text() -> String:
	return "" if is_climbed() else super()


func _on_interact(who: Node) -> void:
	mount(who)


func _reach(shape_name: String, at: Vector3) -> CollisionShape3D:
	var reach := CollisionShape3D.new()
	reach.name = shape_name
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 2.0, 1.4)
	reach.shape = box
	reach.position = at
	return reach
