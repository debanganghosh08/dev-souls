extends RefCounted
## The golden dust that leaves the fallen: soft sparks that well up, drift on a slow curl of air and go out one by
## one. One process, one mesh, shared by every enemy and creature.

## Deep, or the tonemapper bleaches the sparks white.
const HOT := Color(1.0, 0.36, 0.07, 1.0)
const Torch := preload("res://scripts/systems/offhand_torch.gd")

static var _process: ParticleProcessMaterial
static var _quad: QuadMesh


static func process() -> ParticleProcessMaterial:
	if _process != null:
		return _process
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0.0, 0.42, 0.0)
	p.damping_min = 0.3
	p.damping_max = 0.8
	p.scale_min = 0.25
	p.scale_max = 1.0
	p.lifetime_randomness = 0.45
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 0.7
	p.turbulence_noise_scale = 2.4
	p.turbulence_influence_min = 0.04
	p.turbulence_influence_max = 0.14
	var size := Curve.new()
	size.add_point(Vector2(0.0, 0.0))
	size.add_point(Vector2(0.12, 1.0))
	size.add_point(Vector2(1.0, 0.15))
	var sizes := CurveTexture.new()
	sizes.curve = size
	p.scale_curve = sizes
	p.color_ramp = Torch._ramp([0.0, 0.5, 1.0], [HOT, Color(0.9, 0.24, 0.035, 0.85), Color(0.5, 0.07, 0.01, 0.0)])
	_process = p
	return p


static func mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE * 0.06
		_quad.material = Torch._glow_material()
	return _quad


## A single burst of `amount` sparks, to be put where the body lies; set `emitting` once it is in the tree.
static func burst(amount: int) -> GPUParticles3D:
	var dust := GPUParticles3D.new()
	dust.amount = amount
	dust.lifetime = 2.4
	dust.one_shot = true
	dust.explosiveness = 0.5
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.process_material = process()
	dust.draw_pass_1 = mesh()
	return dust
