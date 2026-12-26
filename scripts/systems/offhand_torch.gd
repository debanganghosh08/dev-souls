extends Node3D
## The torch in the left hand (I-ITEMS). Every traveller owns one from the first step: it is not an inventory
## item, cannot be lost and never burns out. The `torch` action raises and lowers it; the right hand keeps its
## weapon. It is `raised` (what the player chose, saved as a flag) and may be `stowed` for a while by what the
## body is doing: swimming douses it, a ladder, a guard behind a shield and a two-handed swing want the hand.
## When the reason passes it comes back up by itself and catches again.
##
## The torch that is a weapon (data/items.json `torch`, PlayerWeapons, TorchFlame) is a separate thing and is
## untouched. This node is a child of the unscaled player; the fist it follows comes from OffhandArm in the
## player's own frame, so nothing here inherits the armature's x100.

signal raised_changed(raised: bool)

const ArmModifier := preload("res://scripts/systems/offhand_arm.gd")
const Arms := preload("res://scripts/systems/arms_look.gd")
const COAL_GLOW := 3.4
const DATA_PATH := "res://data/hand_torch.json"
const RAISED_FLAG := &"gear/torch"
const HINT_FLAG := &"hint/torch"
const SHOW_WEIGHT := 0.3
## A two-handed swing keeps the hand this long after it ends, so a string of blows does not flicker.
const SWING_HOLD_SECONDS := 0.7
## Grip with no skeleton to follow (tests, a player without the model).
const FALLBACK_GRIP := Transform3D(Basis.IDENTITY, Vector3(-0.32, 1.28, -0.42))
## Up the stick from the fist to the middle of the burning head, and from there to the light.
const HEAD_HEIGHT := 0.47
const LIGHT_LIFT := 0.22
## How the flame rises, and how far each metre a second of the torch lays it over.
const FLAME_RISE := 0.9
const FLAME_BEND := 0.6
const DEFAULTS := {
	"energy": 5.0, "range": 14.0, "attenuation": 1.05, "color": [1.0, 0.66, 0.34], "flicker": 0.13, "fog": 2.2,
	"shadows": true, "by_day": 0.45, "relight_seconds": 0.8, "hint_delay_seconds": 6.0,
}

@export var skeleton_path: NodePath = ^"../Body/Model/RootNode/CharacterArmature/Skeleton3D"

## Multiplies the light's reach: a charm sets it (PlayerGear).
var reach_factor: float = 1.0
## 0 dark .. 1 burning.
var glow: float = 0.0

var _spec: Dictionary = {}
var _raised: bool = false
var _player: Node = null
var _melee: Node = null
var _flags: Node = null
var _game: Node = null
var _arm: ArmModifier = null
var _weight: float = 0.0
var _weapons: Node = null
var _both: bool = false
var _swing_hold: float = 0.0
var _time: float = 0.0
var _prop: Node3D
var _light: OmniLight3D
var _flame: GPUParticles3D
var _embers: GPUParticles3D
var _was_at: Vector3 = Vector3.INF
var _draught: Vector3 = Vector3.ZERO
var _coal: StandardMaterial3D
var _coals: ShaderMaterial = null


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	if _light == null:
		_inject(get_parent(), get_node_or_null(^"../Melee"), get_node_or_null(^"/root/Flags"))
	_weapons = get_node_or_null(^"../Weapons")
	var skeleton: Skeleton3D = get_node_or_null(skeleton_path) as Skeleton3D
	if skeleton != null and _arm == null:
		_arm = ArmModifier.new()
		_arm.name = "OffhandArm"
		skeleton.add_child(_arm)
		if not _arm.bind(skeleton, get_parent() as Node3D):
			push_warning("OffhandTorch: the rig has no left arm to raise; the torch floats beside the player")
	sync()


## Tests hand in fakes. Builds the torch once.
func _inject(player: Node, melee: Node, flags: Node) -> void:
	_player = player
	_melee = melee
	_flags = flags
	if _light == null:
		_spec = load_spec()
		_build()
	sync()


## What the save says. Called on ready and again when a slot is loaded (main.gd loads it after the level).
func sync() -> void:
	_raised = _flags != null and _flags.has(RAISED_FLAG)
	_apply(0.0)


func toggle() -> void:
	set_raised(not _raised)


func set_raised(value: bool) -> void:
	if value == _raised:
		return
	_raised = value
	if _flags != null:
		if value:
			_flags.set_flag(RAISED_FLAG)
			_flags.set_flag(HINT_FLAG)
		else:
			_flags.clear_flag(RAISED_FLAG)
	raised_changed.emit(value)


## The player's choice, whatever the body is doing.
func is_raised() -> bool:
	return _raised


## In the hand and burning right now.
func is_lit() -> bool:
	return _light.visible


## Why the hand is wanted elsewhere this frame; "" when it is free.
func stowed_by() -> String:
	if _player != null:
		if _game != null and _game.state == _game.State.DEAD:
			return "death"
		if _player.has_method(&"is_swimming") and _player.is_swimming():
			return "water"
		if _player.has_method(&"get_climb") and _player.get_climb() != null and _player.get_climb().active:
			return "ladder"
		if _player.has_method(&"is_guarding") and _player.is_guarding():
			return "shield"
	if _swing_hold > 0.0:
		return "swing"
	return ""


func arm() -> SkeletonModifier3D:
	return _arm


func light() -> OmniLight3D:
	return _light


func prop() -> Node3D:
	return _prop


func reach() -> float:
	return float(_spec["range"]) * reach_factor


func _process(delta: float) -> void:
	step(delta)


## One frame of it. Public so a test can run time without a tree.
func step(delta: float) -> void:
	_time += delta
	_swing_hold = maxf(0.0, _swing_hold - delta)
	if _melee != null and _melee.has_method(&"state_name") and _melee.state_name() != "IDLE" and _is_two_handed():
		_swing_hold = SWING_HOLD_SECONDS
	var why: String = stowed_by()
	var up: bool = _raised and why == ""
	_drive_arm(up, why, delta)
	# Water puts it out on the spot; lowering lets the head die as the hand comes down.
	if why == "water" or why == "death":
		glow = 0.0
	var target: float = 1.0 if up and _weight > SHOW_WEIGHT else 0.0
	var seconds: float = maxf(0.05, float(_spec["relight_seconds"])) if target > glow else 0.15
	glow = move_toward(glow, target, delta / seconds)
	_apply(delta)


func _is_two_handed() -> bool:
	return _melee.has_method(&"weapon_stat") and float(_melee.weapon_stat(&"two_handed", 0.0)) > 0.0


## Both hands are on the weapon: the shield goes on the back for it.
func holds_haft() -> bool:
	return _both


# While a two-handed weapon is swung, and between blows for as long as the player watches a foe.
func _wants_both() -> bool:
	if _weapons == null or _melee == null or not _is_two_handed() or not _weapons.has_method(&"haft_hold"):
		return false
	if _player.has_method(&"is_riding") and _player.is_riding():
		return false
	return _swing_hold > 0.0 or (_player.has_method(&"is_locked") and _player.is_locked())


# The guard pose shares the arm: PlayerGear asks for it through is_guarding().
func _drive_arm(up: bool, why: String, delta: float) -> void:
	var guarding: bool = why == "shield"
	if _arm != null and _arm.is_bound():
		_both = not up and (why == "swing" or why == "") and _wants_both()
		if _both:
			_arm.haft = _weapons.haft_hold()
		_arm.wanted = 1.0 if up or guarding or _both else 0.0
		if up or guarding or _both:
			_arm.pose_name = ArmModifier.GUARD if guarding else (ArmModifier.HAFT if _both else ArmModifier.TORCH)
		var torch: bool = _arm.pose_name == ArmModifier.TORCH
		_weight = _arm.weight if torch and not guarding else 0.0
		if _arm.weight > 0.01 and torch and not guarding:
			transform = _arm.grip
	else:
		_weight = move_toward(_weight, 1.0 if up else 0.0, delta * ArmModifier.BLEND_PER_SEC)
		transform = FALLBACK_GRIP


func _apply(_delta: float) -> void:
	_prop.visible = _weight > SHOW_WEIGHT
	_light.visible = _prop.visible and glow > 0.01
	_flame.emitting = _light.visible
	_embers.emitting = _light.visible
	if not _prop.visible:
		_was_at = Vector3.INF
		_flame.visible = false
		_embers.visible = false
		return
	_flame.visible = true
	_blow(_delta)
	_embers.visible = true
	var f: float = PlayerWeapons.flicker(_time * 0.8)
	var amount: float = float(_spec["flicker"])
	var share: float = daylight_share(float(_game.time_of_day), float(_spec["by_day"])) if _game != null else 1.0
	_light.light_energy = float(_spec["energy"]) * share * glow * (1.0 + amount * f)
	_light.omni_range = reach() * lerpf(0.6, 1.0, glow) * (1.0 + 0.25 * amount * f)
	_coal.emission_energy_multiplier = 0.05 + 3.2 * glow * (1.0 + amount * f)
	if _coals != null:
		_coals.set_shader_parameter(&"glow", COAL_GLOW * glow * (1.0 + amount * f))
	# The light leans with the flame, never with the stick: straight up from the head in the world.
	_light.position = Vector3(0.0, HEAD_HEIGHT, 0.0) + basis.inverse() * Vector3(0.012 * f, LIGHT_LIFT, 0.0)


# The flame stands up in the world however the stick is held, and leans away from where the torch is going.
func _blow(delta: float) -> void:
	if not is_inside_tree() or delta <= 0.0:
		return
	var at: Vector3 = _flame.global_position
	var speed: Vector3 = ((at - _was_at) / delta).limit_length(9.0) if _was_at != Vector3.INF else Vector3.ZERO
	_was_at = at
	_draught = _draught.lerp(speed, minf(delta * 10.0, 1.0))
	_flame.global_basis = Basis.IDENTITY
	(_flame.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, FLAME_RISE, 0.0) - _draught * FLAME_BEND


## 1 through the night, `by_day` from mid-morning to mid-afternoon, sliding between.
static func daylight_share(hour: float, by_day: float) -> float:
	return lerpf(1.0, by_day, smoothstep(6.0, 9.0, hour) * (1.0 - smoothstep(16.0, 19.0, hour)))


func _build() -> void:
	_prop = build_prop()
	add_child(_prop)
	_coal = (_prop.get_node(^"Coal") as MeshInstance3D).material_override as StandardMaterial3D
	var arm: MeshInstance3D = Arms.dress(_prop, &"torch")
	if arm != null:
		# this fist holds it point up, and the light sits on its head: its shadow would black out the ground at the feet
		arm.transform = Transform3D.IDENTITY
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_coals = Arms.own_glow(arm)
	var raw: Array = _spec["color"]
	_light = OmniLight3D.new()
	_light.name = "HandTorchLight"
	_light.light_color = Color(float(raw[0]), float(raw[1]), float(raw[2]))
	_light.omni_attenuation = float(_spec["attenuation"])
	_light.light_volumetric_fog_energy = float(_spec["fog"])
	_light.light_specular = 0.35
	_light.light_size = 0.04
	_light.shadow_enabled = bool(_spec["shadows"])
	_light.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	_light.shadow_bias = 0.06
	_light.shadow_normal_bias = 1.6
	_light.shadow_opacity = 0.85
	add_child(_light)
	_flame = _build_flame()
	_embers = _build_embers()
	for fire: GPUParticles3D in [_flame, _embers]:
		fire.position = Vector3(0.0, HEAD_HEIGHT, 0.0)
		add_child(fire)


## A split of pine 0.62 m long, held a third of the way up, with a pitch-soaked rag bound round the head.
static func build_prop() -> Node3D:
	var root := Node3D.new()
	root.name = "HandTorch"
	var wood := _plain(Color(0.23, 0.155, 0.095), 0.95)
	var rag := _plain(Color(0.10, 0.075, 0.055), 1.0)
	var iron := _plain(Color(0.17, 0.165, 0.16), 0.55, 0.7)
	var coal := _plain(Color(0.05, 0.03, 0.02), 1.0)
	coal.emission_enabled = true
	coal.emission = Color(1.0, 0.36, 0.09)
	_tube(root, "Shaft", 0.019, 0.013, 0.60, 0.12, wood)
	_tube(root, "Rag", 0.040, 0.028, 0.13, 0.405, rag)
	_tube(root, "BandLow", 0.031, 0.031, 0.014, 0.345, iron)
	_tube(root, "BandHigh", 0.042, 0.042, 0.012, 0.455, iron)
	_tube(root, "Coal", 0.022, 0.038, 0.05, 0.49, coal)
	return root


static func load_spec(path: String = DATA_PATH) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not data is Dictionary:
		push_error("OffhandTorch: %s is missing or not a JSON object; using the built-in light" % path)
		return out
	out.merge(data as Dictionary, true)
	return out


static func _tube(parent: Node3D, name: String, top: float, bottom: float, height: float, y: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	var part := MeshInstance3D.new()
	part.name = name
	part.mesh = mesh
	part.material_override = material
	part.position = Vector3(0.0, y, 0.0)
	# The light sits on the head: a shadow of the stick itself would black out the ground at the feet.
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


static func _plain(colour: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	m.metallic = metallic
	return m


# The flame goes with the head and the wind of running bends it back (_blow). Left in the world it broke up at a sprint
# into a string of separate puffs.
static func _build_flame() -> GPUParticles3D:
	var p: GPUParticles3D = _particles("Flame", 26, 0.5, 0.16)
	p.local_coords = true
	var m: ParticleProcessMaterial = p.process_material
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.026
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = 0.25
	m.initial_velocity_max = 0.55
	m.gravity = Vector3(0.0, FLAME_RISE, 0.0)
	m.scale_min = 0.75
	m.scale_max = 1.2
	m.angle_min = -25.0
	m.angle_max = 25.0
	m.scale_curve = _curve([Vector2(0.0, 0.55), Vector2(0.25, 1.0), Vector2(1.0, 0.12)])
	m.color_ramp = _ramp([0.0, 0.18, 0.55, 1.0],
			[Color(1.0, 0.80, 0.42, 0.0), Color(1.0, 0.66, 0.26, 0.75), Color(0.95, 0.30, 0.06, 0.5), Color(0.35, 0.05, 0.01, 0.0)])
	return p


static func _build_embers() -> GPUParticles3D:
	var p: GPUParticles3D = _particles("Embers", 7, 1.3, 0.014)
	var m: ParticleProcessMaterial = p.process_material
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.035
	m.direction = Vector3.UP
	m.spread = 38.0
	m.initial_velocity_min = 0.35
	m.initial_velocity_max = 0.95
	m.gravity = Vector3(0.15, 0.35, 0.0)
	m.inherit_velocity_ratio = 0.35
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.6
	m.turbulence_noise_scale = 3.0
	m.color_ramp = _ramp([0.0, 0.6, 1.0], [Color(1.0, 0.72, 0.3, 1.0), Color(1.0, 0.35, 0.08, 0.9), Color(0.5, 0.08, 0.02, 0.0)])
	return p


static func _particles(name: String, amount: int, lifetime: float, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = name
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2.0, -1.0, -2.0), Vector3(4.0, 4.0, 4.0))
	p.process_material = ParticleProcessMaterial.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = _glow_material()
	p.draw_pass_1 = quad
	return p


static func _glow_material() -> StandardMaterial3D:
	var texture := GradientTexture2D.new()
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	texture.gradient = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = texture
	m.albedo_color = Color(1.6, 1.6, 1.6, 1.0)
	m.disable_receive_shadows = true
	return m


static func _ramp(at: Array, colours: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(at)
	g.colors = PackedColorArray(colours)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for point: Vector2 in points:
		c.add_point(point)
	var t := CurveTexture.new()
	t.curve = c
	return t
