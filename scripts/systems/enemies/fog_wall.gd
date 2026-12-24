class_name FogWall
extends Node3D
## One run of boss fog (W-WEATHER): a line of points along the ground, closed into a ring or open with two
## ends, drawn as three sheets of fog_wall.gdshader a hand apart and made solid by one box per stretch on
## the world layer, which stops the player, every enemy and their feeler rays alike. shut() makes it solid
## at once and gathers the fog over a second; opening lets go at once and lets the fog thin away after.

const SHADER := preload("res://scripts/systems/enemies/fog_wall.gdshader")
const SHEETS := 3
const GAP := 0.34
const THICK := 0.8
const SUNK := 0.5
const OVER := 2.5
const RISE_SEC := 1.1
const FALL_SEC := 1.7
const WORLD_LAYER := 1

var presence: float = 0.0

var _want: bool = false
var _material: ShaderMaterial
var _body: StaticBody3D
var _shapes: Array[CollisionShape3D] = []


## `points` are the wall's foot in world space; `closed` joins the last to the first.
func build(points: PackedVector3Array, height: float, closed: bool) -> void:
	top_level = true
	var count: int = points.size()
	var stretches: int = count if closed else count - 1
	var length: float = 0.0
	for i: int in stretches:
		length += points[i].distance_to(points[(i + 1) % count])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sheet: int in SHEETS:
		var out: float = (float(sheet) - float(SHEETS - 1) * 0.5) * GAP
		var run: float = 0.0
		for i: int in stretches:
			var j: int = (i + 1) % count
			var a: Vector3 = points[i] + _normal(points, i, closed) * out
			var b: Vector3 = points[j] + _normal(points, j, closed) * out
			var next: float = run + points[i].distance_to(points[j])
			_quad(tool, a, b, height, run, next, length, float(sheet) / float(SHEETS))
			run = next
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"presence", 0.0)
	var grain: float = clampf(7.0 / maxf(height, 0.5), 1.0, 2.5)
	_material.set_shader_parameter(&"grain", grain)
	_material.set_shader_parameter(&"wrap", maxf(roundf(length * 0.19 * grain), 3.0) if closed else 0.0)
	# An open wall thins over its last half metre or so; a doorway's jambs hide most of that.
	_material.set_shader_parameter(&"end_fade", 0.0 if closed else minf(0.6 / maxf(length, 0.1), 0.3))
	var sheets := MeshInstance3D.new()
	sheets.name = "Sheets"
	sheets.mesh = tool.commit()
	sheets.material_override = _material
	sheets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheets)
	_body = StaticBody3D.new()
	_body.name = "Body"
	_body.collision_layer = WORLD_LAYER
	_body.collision_mask = 0
	add_child(_body)
	for i: int in stretches:
		var a: Vector3 = points[i]
		var b: Vector3 = points[(i + 1) % count]
		var box := BoxShape3D.new()
		box.size = Vector3(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) + THICK, height + OVER + SUNK, THICK)
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = (a + b) * 0.5 + Vector3.UP * ((height + OVER - SUNK) * 0.5)
		shape.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
		shape.disabled = true
		_body.add_child(shape)
		_shapes.append(shape)
	visible = false
	set_process(false)


func shut(on: bool) -> void:
	if on == _want:
		return
	_want = on
	for shape: CollisionShape3D in _shapes:
		if shape.is_inside_tree():
			shape.set_deferred(&"disabled", not on)
		else:
			shape.disabled = not on
	visible = true
	set_process(true)


func is_shut() -> bool:
	return _want


func shapes() -> Array[CollisionShape3D]:
	return _shapes


func set_light(light: Color) -> void:
	if _material != null:
		_material.set_shader_parameter(&"light", Vector3(light.r, light.g, light.b))


func _process(delta: float) -> void:
	settle(delta)


## Eases the fog toward shut or open. Returns true once it is there.
func settle(delta: float) -> bool:
	presence = move_toward(presence, 1.0 if _want else 0.0, delta / (RISE_SEC if _want else FALL_SEC))
	_material.set_shader_parameter(&"presence", presence)
	var done: bool = is_equal_approx(presence, 1.0 if _want else 0.0)
	if done:
		visible = _want
		set_process(false)
	return done


static func _normal(points: PackedVector3Array, i: int, closed: bool) -> Vector3:
	var count: int = points.size()
	var before: Vector3 = points[(i - 1 + count) % count] if closed or i > 0 else points[i]
	var after: Vector3 = points[(i + 1) % count] if closed or i < count - 1 else points[i]
	var along := Vector3(after.x - before.x, 0.0, after.z - before.z).normalized()
	return Vector3(along.z, 0.0, -along.x)


## UV is in metres (along the wall, up it) for the noise; UV2 is 0..1 for the foot, the top and the ends.
static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, height: float, from: float, to: float, length: float, sheet: float) -> void:
	var low_a: Vector3 = a + Vector3.DOWN * SUNK
	var low_b: Vector3 = b + Vector3.DOWN * SUNK
	var corners: Array[Vector3] = [low_a, low_b, b + Vector3.UP * height, low_a, b + Vector3.UP * height, a + Vector3.UP * height]
	var along: Array[float] = [from, to, to, from, to, from]
	var up: Array[float] = [0.0, 0.0, 1.0, 0.0, 1.0, 1.0]
	for k: int in 6:
		tool.set_color(Color(sheet, 0.0, 0.0))
		tool.set_uv(Vector2(along[k], up[k] * (height + SUNK)))
		tool.set_uv2(Vector2(along[k] / length, up[k]))
		tool.add_vertex(corners[k])
