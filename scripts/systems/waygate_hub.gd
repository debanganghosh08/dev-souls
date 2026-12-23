extends Node3D
class_name WaygateHub
## The ring of arches in the Between (W-GATES): one per destination in Waygates.destinations(), evenly round a
## circle, each facing the middle. An arch whose far gate is awake is lit and carries whoever walks into it
## there; the rest stand dark and are only stone. Nothing here names a place: a new gate row in data/sites is
## a new arch the next time this is built.
##
## Every node is made in build(), which _ready calls, and waking a gate changes material and light values
## only -- so Settlements counts and fingerprints the same subtree each time the site streams back in. The
## test runner never enters a tree: it calls build().

const PLAYER_LAYER := 2
const ARCH_W := 4.2
const ARCH_H := 5.2
const ARCH_T := 0.9
const OPEN_W := 2.5
const OPEN_H := 3.9
## An unseen wall round the floor: the stack falls 70 m on every side and nothing down there leads back.
const RIM_SEGMENTS := 24
const RIM_HEIGHT := 5.0

## Distance of the arches from the middle, and of the unseen rim.
@export var ring_radius: float = 10.2
@export var rim_radius: float = 15.0
## Local y of the floor the arches stand on.
@export var floor_y: float = 0.5
@export var stone: String = "blocks"

var _flags: Node
var _save: Node
var _arches: Array[Dictionary] = []
var _built: bool = false


func _ready() -> void:
	if _flags == null:
		_inject(get_node_or_null(^"/root/Flags"), get_node_or_null(^"/root/SaveGame"))
	if not _built:
		build()
	if _flags != null and _flags.has_signal(&"flag_set"):
		_flags.connect(&"flag_set", func(_id: StringName) -> void: refresh())
	if _save != null and _save.has_signal(&"loaded"):
		_save.connect(&"loaded", refresh)


func _inject(flags: Node, save: Node) -> void:
	_flags = flags
	_save = save


func build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_arches.clear()
	_built = true
	var rows: Array[Dictionary] = Waygates.destinations()
	var piece: Dictionary = StructureKit.arch(ARCH_W, ARCH_H, ARCH_T, stone, OPEN_W, OPEN_H, "between_arch")
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		var angle: float = TAU * float(i) / float(maxi(1, rows.size()))
		var out := Vector3(sin(angle), 0.0, cos(angle))
		var root := Node3D.new()
		root.name = "Arch_" + str(row["id"]).validate_node_name()
		# +Z of an arch looks at the middle of the ring.
		root.transform = Transform3D(Basis(Vector3.UP, angle + PI), out * ring_radius + Vector3.UP * floor_y)
		add_child(root)
		root.add_child(StructureKit.make_node(piece, "Stone"))
		var face: MeshInstance3D = Waygate.make_face(Vector2(OPEN_W, OPEN_H))
		face.position = Vector3(0.0, OPEN_H * 0.5, 0.0)
		root.add_child(face)
		var light: OmniLight3D = Waygate.make_light()
		light.position = Vector3(0.0, OPEN_H * 0.55, 1.0)
		root.add_child(light)
		var label := Label3D.new()
		label.name = "Name"
		label.text = str(row["name"])
		label.font_size = 56
		label.pixel_size = 0.006
		label.outline_size = 10
		label.double_sided = false
		label.position = Vector3(0.0, ARCH_H + 0.45, ARCH_T * 0.5 + 0.05)
		root.add_child(label)
		var trigger := Area3D.new()
		trigger.name = "Threshold"
		trigger.collision_layer = 0
		trigger.collision_mask = PLAYER_LAYER
		trigger.position = Vector3(0.0, OPEN_H * 0.5, 0.0)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(OPEN_W - 0.5, OPEN_H, 0.5)
		shape.shape = box
		trigger.add_child(shape)
		root.add_child(trigger)
		trigger.body_entered.connect(_on_entered.bind(str(row["id"])))
		_arches.append({"row": row, "root": root, "face": face, "light": light, "label": label})
	add_child(_rim())
	refresh()


## Lights the arches whose far gate is awake, darkens the rest.
func refresh() -> void:
	for arch: Dictionary in _arches:
		var awake: bool = Waygates.is_awake(arch["row"], _flags)
		Waygate.show_state(arch["face"], arch["light"], awake, 0.0)
		(arch["label"] as Label3D).modulate = Color(0.82, 0.88, 1.0, 1.0) if awake else Color(0.32, 0.32, 0.34, 0.75)


## Ids of the arches standing, in ring order, and whether each is lit.
func arches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for arch: Dictionary in _arches:
		out.append({"id": str((arch["row"] as Dictionary)["id"]), "lit": Waygates.is_awake(arch["row"], _flags),
			"at": (arch["root"] as Node3D).position})
	return out


## Sends `body` through the arch to `gate_id` if that gate is awake. True when a journey began.
func enter(body: Node3D, gate_id: String) -> bool:
	var row: Dictionary = Waygates.row_of(gate_id)
	if row.is_empty() or not Waygates.is_awake(row, _flags):
		return false
	return WaygateTravel.begin(body, Waygates.arrival(row, Waygates.heightfield()))


func _on_entered(body: Node3D, gate_id: String) -> void:
	if body != null and body.is_in_group(&"player"):
		# Deferred: the site this node belongs to is freed when the streams settle at the far end.
		enter.call_deferred(body, gate_id)


func _rim() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Rim"
	body.collision_layer = 1
	body.collision_mask = 0
	var width: float = TAU * rim_radius / float(RIM_SEGMENTS) + 0.3
	for i: int in RIM_SEGMENTS:
		var angle: float = TAU * float(i) / float(RIM_SEGMENTS)
		var shape := CollisionShape3D.new()
		shape.name = "Rim_%d" % i
		var box := BoxShape3D.new()
		box.size = Vector3(width, RIM_HEIGHT, 0.4)
		shape.shape = box
		shape.transform = Transform3D(Basis(Vector3.UP, angle),
				Vector3(sin(angle), 0.0, cos(angle)) * rim_radius + Vector3.UP * (floor_y + RIM_HEIGHT * 0.5))
		body.add_child(shape)
	return body
