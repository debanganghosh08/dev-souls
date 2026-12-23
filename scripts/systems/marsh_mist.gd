extends Node3D
class_name MarshMist
## Ground mist over a marsh (W-GATES): `layers` flat discs of slow noise stacked over the water, placed in
## the world by `centre_x`/`centre_z`/`level` whatever site the prop row belongs to (as tree_stand.tscn is).
## Three quads and one small shader; it lights nothing and collides with nothing.

const SHADER := preload("res://scripts/systems/marsh_mist.gdshader")

@export var centre_x: float = 0.0
@export var centre_z: float = 0.0
## World height of the lowest sheet.
@export var level: float = 0.0
@export var radius: float = 110.0
@export var layers: int = 3
@export var spacing: float = 0.55
@export var density: float = 0.3
@export var colour: Color = Color(0.74, 0.76, 0.72)
@export var cull_distance: float = 420.0
## Up to four [x, z, radius] circles (world) with no mist in them: a hill with rooms under it. The sheets lie
## lower than such ground, so without this they would hang inside whatever is dug there.
@export var dry: Array = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, Vector3(centre_x, level, centre_z))
	build()


func build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	var circles: Array[Vector3] = []
	for raw: Variant in dry:
		if raw is Array and (raw as Array).size() >= 3 and circles.size() < 4:
			circles.append(Vector3(float(raw[0]), float(raw[1]), float(raw[2])))
	var count: int = circles.size()
	while circles.size() < 4:
		circles.append(Vector3.ZERO)
	for i: int in maxi(1, layers):
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * radius * 2.0
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"colour", Vector3(colour.r, colour.g, colour.b))
		material.set_shader_parameter(&"density", density * (1.0 - 0.22 * float(i)))
		material.set_shader_parameter(&"radius", radius)
		material.set_shader_parameter(&"seed", 17.3 * float(i))
		material.set_shader_parameter(&"dry", circles)
		material.set_shader_parameter(&"dry_count", count)
		var sheet := MeshInstance3D.new()
		sheet.name = "Sheet_%d" % i
		sheet.mesh = plane
		sheet.material_override = material
		sheet.position = Vector3(0.0, spacing * float(i), 0.0)
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.visibility_range_end = cull_distance
		add_child(sheet)
