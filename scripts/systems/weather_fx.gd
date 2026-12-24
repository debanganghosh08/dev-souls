class_name WeatherFx
extends Node3D
## What the weather shows near the eye (W-WEATHER): rain streaks and their splashes, snow, ash, and the light
## of a lightning flash. Weather makes one the first time something falls and calls blow() every frame; when
## nothing falls every emitter is off and hidden, so a clear day pays nothing.
##
## All of it follows the camera in world space. One GPUParticlesCollisionHeightField3D, re-drawn only when
## the camera has gone STEP metres, is what the drops fall onto: a roof, a tree, the ground, the sea. So it
## does not rain indoors, a splash sits on whatever the drop met, and under the ground (Weather tells) there
## is no fall at all.

const RAIN_SHADER := preload("res://scripts/systems/weather_rain.gdshader")
const RAIN_FALL := preload("res://scripts/systems/weather_rain_fall.gdshader")
const SPLASH_SHADER := preload("res://scripts/systems/weather_splash.gdshader")
const FLAKE_SHADER := preload("res://scripts/systems/weather_flake.gdshader")
const RAIN_COUNT := 6000
const SPLASH_COUNT := 1400
const SNOW_COUNT := 3600
const ASH_COUNT := 1500
## Half the side of the box the rain is born in, and how far over the eye.
const RAIN_REACH := 12.0
const RAIN_OVER := 9.0
const RAIN_SPEED := 15.5
const FLAKE_REACH := 14.0
const STEP := 4.0
const FIELD := Vector3(48.0, 44.0, 48.0)
const LIGHT := &"light"
const SNOW_TINT := Color(0.86, 0.88, 0.93)
const ASH_TINT := Color(0.16, 0.15, 0.15)

var rain: GPUParticles3D
var splash: GPUParticles3D
var snow: GPUParticles3D
var ash: GPUParticles3D
var bolt: DirectionalLight3D
var field: GPUParticlesCollisionHeightField3D

var _rain_fall: ShaderMaterial
var _lit: Array[ShaderMaterial] = []
var _bolt_energy: float = 1.9
var _was_flash: float = 0.0
var _strikes: int = 0


## Makes every emitter, off and hidden. Weather calls it once, before the node enters the tree.
func build(lightning: Dictionary) -> void:
	_bolt_energy = float(lightning.get("energy", 1.9))
	top_level = true
	field = GPUParticlesCollisionHeightField3D.new()
	field.name = "Field"
	field.size = FIELD
	field.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	field.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	field.top_level = true
	add_child(field)
	splash = _emitter("Splash", SPLASH_COUNT, 0.28, _quad(Vector2(0.26, 0.26), SPLASH_SHADER), GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD)
	splash.process_material = _still()
	rain = _emitter("Rain", RAIN_COUNT, 1.25, _quad(Vector2(1.0, 1.0), RAIN_SHADER), GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY)
	_rain_fall = ShaderMaterial.new()
	_rain_fall.shader = RAIN_FALL
	_rain_fall.set_shader_parameter(&"extents", Vector3(RAIN_REACH, 1.0, RAIN_REACH))
	rain.process_material = _rain_fall
	rain.collision_base_size = 0.02
	rain.fixed_fps = 60
	rain.sub_emitter = ^"../Splash"
	snow = _emitter("Snow", SNOW_COUNT, 9.0, _quad(Vector2(0.036, 0.036), FLAKE_SHADER), GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD)
	snow.process_material = _drift(Vector3(FLAKE_REACH, 5.0, FLAKE_REACH), 0.9, 1.5, 0.55, 1.6)
	(snow.draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"tint", SNOW_TINT)
	ash = _emitter("Ash", ASH_COUNT, 11.0, _quad(Vector2(0.034, 0.034), FLAKE_SHADER), GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD)
	ash.process_material = _drift(Vector3(FLAKE_REACH, 5.0, FLAKE_REACH), 0.45, 0.9, 0.8, 2.2)
	var ash_mat: ShaderMaterial = ash.draw_pass_1.surface_get_material(0) as ShaderMaterial
	ash_mat.set_shader_parameter(&"tint", ASH_TINT)
	ash_mat.set_shader_parameter(&"ember", 0.05)
	ash_mat.set_shader_parameter(&"opacity", 0.85)
	bolt = DirectionalLight3D.new()
	bolt.name = "Lightning"
	bolt.light_color = Color(0.78, 0.84, 1.0)
	bolt.light_energy = 0.0
	bolt.shadow_enabled = false
	bolt.light_volumetric_fog_energy = 0.6
	bolt.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	bolt.visible = false
	add_child(bolt)


## One frame. `at` is the eye; rain, snow and ash are 0..1; `light` tints everything that falls.
func blow(_delta: float, at: Vector3, rain_now: float, snow_now: float, ash_now: float, wind: float, light: Color, flash: float) -> void:
	var lit := Vector3(light.r, light.g, light.b) * (1.0 + 2.5 * flash)
	for material: ShaderMaterial in _lit:
		material.set_shader_parameter(LIGHT, lit)
	var falling: bool = rain_now > 0.001 or snow_now > 0.001 or ash_now > 0.001
	if falling:
		var cell := Vector3(snappedf(at.x, STEP), snappedf(at.y, STEP), snappedf(at.z, STEP))
		if not field.position.is_equal_approx(cell):
			field.position = cell
	# The wind leans the rain; it is a share of the fall, so a storm's rain drives and a shower's drops.
	var lean: float = clampf((wind - 1.0) * 0.16, 0.0, 0.42)
	_rain_fall.set_shader_parameter(&"fall", Vector3(0.82 * lean, -1.0, 0.57 * lean) * RAIN_SPEED)
	_feed(rain, rain_now, at + Vector3(-0.82 * lean, 1.0, -0.57 * lean) * RAIN_OVER)
	_feed(splash, 1.0 if rain_now > 0.001 else 0.0, at)
	_feed(snow, snow_now, at + Vector3.UP * 5.5)
	_feed(ash, ash_now, at + Vector3.UP * 5.5)
	if flash > 0.0 and _was_flash <= 0.0:
		_strikes += 1
		# Somewhere up and off to one side, a new side each time.
		bolt.rotation = Vector3(deg_to_rad(-38.0 - 17.0 * sin(float(_strikes) * 2.4)), float(_strikes) * 2.399, 0.0)
	_was_flash = flash
	bolt.light_energy = flash * _bolt_energy
	bolt.visible = flash > 0.0


func _feed(emitter: GPUParticles3D, amount: float, at: Vector3) -> void:
	var on: bool = amount > 0.001
	if on:
		emitter.position = at
		emitter.amount_ratio = clampf(amount, 0.02, 1.0)
	if emitter.emitting != on:
		emitter.emitting = on
	emitter.visible = on


func _emitter(node_name: String, count: int, life: float, mesh: Mesh, align: GPUParticles3D.TransformAlign) -> GPUParticles3D:
	var out := GPUParticles3D.new()
	out.name = node_name
	out.amount = count
	out.lifetime = life
	out.local_coords = false
	out.emitting = false
	out.visible = false
	out.top_level = true
	out.draw_pass_1 = mesh
	out.transform_align = align
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visibility_aabb = AABB(Vector3(-40.0, -40.0, -40.0), Vector3(80.0, 80.0, 80.0))
	add_child(out)
	return out


func _quad(size: Vector2, shader: Shader) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = shader
	_lit.append(material)
	var out := QuadMesh.new()
	out.size = size
	out.material = material
	return out


## A splash stays where the drop that made it ended.
func _still() -> ParticleProcessMaterial:
	var out := ParticleProcessMaterial.new()
	out.gravity = Vector3.ZERO
	out.initial_velocity_min = 0.0
	out.initial_velocity_max = 0.0
	out.scale_min = 0.7
	out.scale_max = 1.3
	return out


## Snow and ash: born in a slab over the eye, sinking slowly, pushed about by a slow turbulence.
func _drift(extents: Vector3, slow: float, fast: float, sway: float, size_to: float) -> ParticleProcessMaterial:
	var out := ParticleProcessMaterial.new()
	out.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	out.emission_box_extents = extents
	out.direction = Vector3(0.35, -1.0, 0.25)
	out.spread = 12.0
	out.initial_velocity_min = slow
	out.initial_velocity_max = fast
	out.gravity = Vector3.ZERO
	out.scale_min = 1.0
	out.scale_max = size_to
	out.turbulence_enabled = true
	out.turbulence_noise_strength = sway
	out.turbulence_noise_scale = 3.0
	out.turbulence_noise_speed = Vector3(0.12, 0.05, 0.1)
	out.turbulence_influence_min = 0.06
	out.turbulence_influence_max = 0.16
	out.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	return out
