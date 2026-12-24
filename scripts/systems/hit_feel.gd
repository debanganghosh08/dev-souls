extends Node3D
## What a blow that lands feels like: sparks where it met the body, a held breath of a few hundredths of a second and a
## knock of the camera. main.gd gives it the player; it listens to Melee and changes nothing about the fight itself.
## Preloaded, not a class_name.

const Dust := preload("res://scripts/systems/dust.gd")
const POOL := 4
## Seconds of near-standstill, real time: a light blow, a heavy one, the one that kills.
const HOLD: Array[float] = [0.045, 0.085, 0.13]
const HOLD_PACE := 0.06
const SHAKE: Array[float] = [0.035, 0.075, 0.1]

static var _spray: ParticleProcessMaterial

var _player: Node3D
var _melee: Melee
var _bursts: Array[GPUParticles3D] = []
var _next: int = 0
var _until: int = 0


# A pause that falls into the held breath must not keep it.
func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func bind(player: Node) -> void:
	_player = player as Node3D
	_melee = player.call(&"get_melee") as Melee if player != null and player.has_method(&"get_melee") else null
	if _melee != null and not _melee.hit_landed.is_connected(_on_hit):
		_melee.hit_landed.connect(_on_hit)
	if _bursts.is_empty():
		for _i: int in POOL:
			var burst: GPUParticles3D = sparks()
			burst.emitting = false
			add_child(burst)
			_bursts.append(burst)


## A handful of sparks thrown along the blow (local -Z), gone in half a second. Also drawn once by WarmUp.
static func sparks() -> GPUParticles3D:
	if _spray == null:
		_spray = Dust.process().duplicate() as ParticleProcessMaterial
		_spray.emission_sphere_radius = 0.08
		_spray.direction = Vector3(0.0, 0.35, -1.0)
		_spray.spread = 48.0
		_spray.initial_velocity_min = 1.4
		_spray.initial_velocity_max = 5.2
		_spray.gravity = Vector3(0.0, -7.5, 0.0)
		_spray.turbulence_enabled = false
	var out := GPUParticles3D.new()
	out.amount = 26
	out.lifetime = 0.55
	out.one_shot = true
	out.explosiveness = 0.97
	out.process_material = _spray
	out.draw_pass_1 = Dust.mesh()
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


func _on_hit(target: Node, _amount: float) -> void:
	var body: Node3D = target as Node3D
	if body == null or not is_inside_tree():
		return
	var strength: int = 1 if _melee.is_heavy_swing() else 0
	if target is Damageable and (target as Damageable).is_dead():
		strength = 2
	var from: Vector3 = _player.global_position
	var to: Vector3 = body.global_position - from
	to.y = 0.0
	var way: Vector3 = to.normalized() if to.length() > 0.05 else -_player.global_basis.z
	var low: float = 0.35 if target is Enemy and float((target as Enemy).kind.get("height", 1.8)) < 1.0 else 1.15
	var burst: GPUParticles3D = _bursts[_next]
	_next = (_next + 1) % _bursts.size()
	burst.global_position = body.global_position - way * 0.28 + Vector3.UP * low
	burst.look_at(burst.global_position + way, Vector3.UP)
	burst.restart()
	if _player.has_method(&"get_camera_rig") and _player.call(&"get_camera_rig") != null:
		(_player.call(&"get_camera_rig") as CameraRig).add_shake(SHAKE[strength], 0.16)
	_hold(HOLD[strength])


func _hold(seconds: float) -> void:
	_until = maxi(_until, Time.get_ticks_msec() + int(seconds * 1000.0))
	Engine.time_scale = HOLD_PACE


func _process(_delta: float) -> void:
	if _until > 0 and (Time.get_ticks_msec() >= _until or get_tree().paused):
		_release()


func _exit_tree() -> void:
	if _until > 0:
		_release()


func _release() -> void:
	_until = 0
	Engine.time_scale = 1.0
