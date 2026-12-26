extends Node3D
## A star that comes down: a streak across the night, a flash where it strikes, a thin light standing over the
## place until the player has been there. What it leaves can be picked up. world_events.gd lets one fall.

const Field := preload("res://scripts/systems/pickup_field.gd")
const HitFeel := preload("res://scripts/systems/hit_feel.gd")
## Where it is first seen, from where it strikes: metres beyond it as the player looks, to the side, and up.
const BEYOND := 330.0
const ASIDE := 150.0
const HIGH := 72.0
const FALL_SEC := 2.4
const PALE := Color(0.72, 0.86, 1.0)
const BEAM_TALL := 46.0

static var _shine: ShaderMaterial

var _streak: MeshInstance3D
var _beam: MeshInstance3D
var _light: OmniLight3D
var _gift: Interactable


## `gift` may be empty: then it is only a light in the grass.
func fall(at: Vector3, seen_from: Vector3, gift: StringName, inventory: Node) -> void:
	position = at
	var ahead := Vector3(at.x - seen_from.x, 0.0, at.z - seen_from.z).normalized()
	var from: Vector3 = ahead * BEYOND + ahead.cross(Vector3.UP) * ASIDE + Vector3.UP * HIGH
	_light = OmniLight3D.new()
	_light.light_color = PALE
	_light.omni_range = 26.0
	_light.light_energy = 3.0
	_light.shadow_enabled = false
	_light.position = from
	add_child(_light)
	_streak = bar(3.4, 150.0)
	add_child(_streak)
	_streak.position = from
	# the bar stands along +Y with its bright end down, so it is leant back along the way it came
	_streak.quaternion = Quaternion(Vector3.UP, from.normalized())
	var tween: Tween = create_tween()
	tween.tween_property(_streak, ^"position", Vector3.ZERO, FALL_SEC).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(_light, ^"position", Vector3.UP * 1.4, FALL_SEC).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(_strike.bind(gift, inventory))


func _strike(gift: StringName, inventory: Node) -> void:
	_streak.queue_free()
	var burst: GPUParticles3D = HitFeel.sparks()
	burst.amount = 60
	burst.scale = Vector3.ONE * 3.0
	burst.rotation.x = PI * 0.5
	add_child(burst)
	burst.emitting = true
	_beam = bar(1.1, BEAM_TALL)
	_beam.set_instance_shader_parameter(&"glow", 0.28)
	add_child(_beam)
	_light.light_energy = 22.0
	var tween: Tween = create_tween()
	tween.tween_property(_light, ^"light_energy", 1.6, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	if gift == &"":
		tween.tween_interval(20.0)
		tween.tween_callback(_go_out)
		return
	_gift = Field.make({"id": "star_%s" % gift, "item": String(gift)}, inventory)
	if _gift == null:
		return
	add_child(_gift)
	_gift.interacted.connect(func(_who: Node) -> void: _go_out())


func _go_out() -> void:
	var tween: Tween = create_tween()
	tween.tween_property(_light, ^"light_energy", 0.0, 1.2)
	if _beam != null:
		tween.parallel().tween_property(_beam, ^"scale", Vector3(0.02, 1.0, 0.02), 1.2)


## A bar of light `tall` metres high standing on its bright end.
static func bar(wide: float, tall: float) -> MeshInstance3D:
	if _shine == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;\ninstance uniform float glow = 0.9;\n" \
				+ "void fragment() {\n\tfloat edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);\n" \
				+ "\tALBEDO = vec3(0.72, 0.86, 1.0) * 1.6;\n\tALPHA = edge * pow(clamp(UV.y * 2.0, 0.0, 1.0), 2.2) * glow * mix(0.12, 1.0, smoothstep(6.0, 60.0, length(VERTEX)));\n}\n"
		_shine = ShaderMaterial.new()
		_shine.shader = shader
	var mesh := CylinderMesh.new()
	mesh.top_radius = wide * 0.15
	mesh.bottom_radius = wide * 0.5
	mesh.height = tall
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.material = _shine
	var out := MeshInstance3D.new()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.extra_cull_margin = 40.0
	out.mesh = _raised(mesh, tall * 0.5) # its foot at the origin
	return out


static func _raised(mesh: CylinderMesh, by: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.append_from(mesh, 0, Transform3D(Basis.IDENTITY, Vector3.UP * by))
	tool.set_material(mesh.material)
	return tool.commit()
