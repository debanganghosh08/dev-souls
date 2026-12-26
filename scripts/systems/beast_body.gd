extends Damageable
## One peaceful beast of a herd (scripts/systems/beasts.gd): a coated model, a collider a blade can find, and a
## handful of numbers its herd steers. It does not think and has no physics of its own: the herd tells it where to
## go, the director moves it over the ground, and its AnimationPlayer runs by itself.

const CoatLook := preload("res://scripts/systems/coat_look.gd")
const Dust := preload("res://scripts/systems/dust.gd")

enum { REST, STROLL, FLEE, FLY, LAND, DEAD }

const LAYER := 16
const GROUP := &"beasts"
const CORPSE_SEC := 1.6
const FADE_SEC := 1.4
const TURN := 5.0

static var _shapes: Dictionary = {}

var kind_id: String = ""
var kind: Dictionary = {}
var state: int = REST
var heading := Vector2(0.0, 1.0)
var speed: float = 0.0
var goal := Vector2.ZERO
var timer: float = 0.0
## Seconds until this one notices what the herd has noticed.
var slow: float = 0.0
## Metres over the ground (birds).
var air: float = 0.0
var climb: float = 0.0
var tilt: float = 0.0
## The ground is asked for once a short run, not once a frame: where the run began, where it ends, what is left of it.
var run_left: float = 0.0
var run_way := Vector2.ZERO
var ground_from: float = 0.0
var ground_to: float = 0.0
var model: Node3D
var _anim: AnimationPlayer
var _clips: Dictionary = {}
var _rest: Array[StringName] = []
var _now: StringName = &""
var _parts: Array[GeometryInstance3D] = []
var _dead_for: float = 0.0
var _size: float = 1.0
var _stride_walk: float = 1.0
var _stride_run: float = 1.0


## Builds the body of `id` as data/beasts.json describes it; false when its model is not on this machine.
func setup(id: String, spec: Dictionary, seed_value: int = 0) -> bool:
	kind_id = id
	kind = spec
	max_health = float(spec.get("hp", 20.0))
	sync_health()
	collision_layer = LAYER
	add_to_group(GROUP)
	collision_mask = 0
	_size = float(spec.get("scale", 1.0))
	var stride: Array = spec.get("stride", [1.0, 3.0])
	_stride_walk = maxf(float(stride[0]), 0.05)
	_stride_run = maxf(float(stride[1]), 0.05)
	var collider := CollisionShape3D.new()
	collider.shape = _shape(id, float(spec.get("radius", 0.4)))
	collider.position.y = float(spec.get("height", 0.8)) * 0.55
	add_child(collider)
	var look: Dictionary = spec.get("look", {})
	var looks: Array = spec.get("looks", [])
	var pick: int = seed_value % looks.size() if not looks.is_empty() else -1
	if pick >= 0:
		look = looks[pick]
	model = CastLook.build(look, "beast_%s_%d" % [id, pick])
	if model == null:
		return false
	model.scale = Vector3.ONE * _size
	add_child(model)
	CastLook.parts_of(model, _parts)
	_anim = CastLook.player_of(model)
	if _anim != null:
		_read_clips(spec.get("clips", {}))
	return true


static func _shape(id: String, radius: float) -> SphereShape3D:
	if not _shapes.has(id):
		var out := SphereShape3D.new()
		out.radius = radius
		_shapes[id] = out
	return _shapes[id]


# The clips came without a loop flag (the cast's own player wraps them by hand); the ones a beast stays in get one.
func _read_clips(named: Dictionary) -> void:
	var have: Dictionary = {}
	for clip: StringName in _anim.get_animation_list():
		have[String(clip).get_slice("|", String(clip).get_slice_count("|") - 1)] = clip
	for role: String in named:
		var want: Variant = named[role]
		for name: String in (want if want is Array else [want]):
			if not have.has(name):
				continue
			var clip: StringName = have[name]
			if role != "death":
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			if role == "rest":
				_rest.append(clip)
			else:
				_clips[role] = clip


func has_clip(role: String) -> bool:
	return _clips.has(role) if role != "rest" else not _rest.is_empty()


func play(role: StringName, rate: float = 1.0, blend: float = 0.3) -> void:
	if _anim == null:
		return
	var clip: StringName = _clips.get(role, &"")
	if clip == &"":
		return
	_anim.speed_scale = rate
	if clip != _now:
		_now = clip
		_anim.play(clip, blend)


## Stands, grazes, looks about: one of the kind's rest clips, begun somewhere in its middle so a herd does not nod as one.
func idle(pick: int, seconds: float) -> void:
	state = REST
	speed = 0.0
	timer = seconds
	if _anim == null or _rest.is_empty():
		return
	var clip: StringName = _rest[pick % _rest.size()]
	_anim.speed_scale = 1.0
	if clip != _now:
		_now = clip
		_anim.play(clip, 0.4)
		_anim.seek(fmod(float(pick) * 0.37, _anim.current_animation_length), false)


## On its way at `pace` metres a second; the stride keeps step with the ground.
func go(to_state: int, pace: float, running: bool) -> void:
	state = to_state
	speed = pace
	var cap: float = float(kind.get("pace_cap", 2.2))
	if running:
		play(&"run", clampf(pace / _stride_run, 0.5, cap), 0.18)
	else:
		play(&"walk", clampf(pace / _stride_walk, 0.4, cap), 0.3)


## Carries it `delta` further; `ground` is the height under its feet. The herd has set heading and speed.
func advance(delta: float, ground: float) -> void:
	var at: Vector3 = position
	at.x += heading.x * speed * delta
	at.z += heading.y * speed * delta
	if climb != 0.0:
		air = maxf(air + climb * delta, 0.0)
		if air == 0.0:
			climb = 0.0
	at.y = ground + air
	position = at
	var turn: float = minf(TURN * delta, 1.0)
	rotation.y = lerp_angle(rotation.y, atan2(heading.x, heading.y), turn)
	rotation.x = lerpf(rotation.x, tilt, turn)


func is_moving() -> bool:
	return speed > 0.0 or climb != 0.0


func _on_died(_from: Node) -> void:
	state = DEAD
	speed = 0.0
	climb = -6.0 if air > 0.0 else 0.0
	collision_layer = 0
	if _anim != null and _clips.has("death"):
		_now = _clips["death"]
		_anim.speed_scale = 1.1
		_anim.play(_now, 0.12)


## The fallen lie a moment and go the way every body of the Vale goes; true when nothing is left.
func fade_away(delta: float) -> bool:
	var before: float = _dead_for
	_dead_for += delta
	if before < CORPSE_SEC and _dead_for >= CORPSE_SEC and is_inside_tree():
		var dust: GPUParticles3D = Dust.burst(24)
		dust.finished.connect(dust.queue_free)
		get_parent().add_child(dust)
		dust.global_position = global_position + Vector3.UP * 0.25
		dust.emitting = true
	if _dead_for >= CORPSE_SEC:
		var gone: float = clampf((_dead_for - CORPSE_SEC) / FADE_SEC, 0.0, 1.0)
		for part: GeometryInstance3D in _parts:
			if is_instance_valid(part):
				part.set_instance_shader_parameter(&"fade", gone)
	return _dead_for >= CORPSE_SEC + FADE_SEC
