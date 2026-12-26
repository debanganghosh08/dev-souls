extends CharacterBody3D
## A horse to ride (W23-E). To PlayerController it is a mount like the Boat: `board`, `drive`, `leave`,
## `seat_position`, `world_yaw`; on top of those `rein` (gallop, jump, walk) and `saddle` (where the rider's feet
## and hands go). It runs on one number, its speed along its own heading: slow to gather, slower to turn the faster
## it goes, and the legs are played at the rate that speed needs, so the hooves do not slide. Before it moves it
## looks ahead by its own braking distance: a drop or deep water it refuses, a low fence or a narrow gap it jumps.
## Left alone it grazes; whistled for it trots to the player; a wild one runs from anybody in a hurry and has to be
## calmed first. Tuning is "ride" in data/horses.json over DEFAULTS. Not a class_name: preload it.

signal boarded(who: Node)
signal left(who: Node)
signal calmed()

enum Mode { LOOSE, RIDDEN, COMING, FLEEING }

const Look := preload("res://scripts/systems/horse_look.gd")
const Stride := preload("res://scripts/systems/horse_stride.gd")
const GROUP := &"horse"
const ANIMAL_LAYER := 16
const WORLD_LAYER := 1
const DEFAULTS := {
	"walk": 1.7, "trot": 4.2, "canter": 8.0, "gallop": 13.0,
	"accel": 3.4, "brake": 8.0, "drag": 4.5,
	"turn_slow": 2.7, "turn_fast": 0.95,
	"stamina": 100.0, "gallop_drain": 9.0, "stamina_regen": 14.0, "winded_until": 30.0,
	"jump_height": 1.45, "jump_min_speed": 5.5, "gap": 4.0,
	"cliff_drop": 2.0, "deep_water": 1.05, "wade": 0.3,
	"walk_mps": 0.9, "gallop_mps": 5.6, "rate_min": 0.55, "rate_max": 1.75,
	"seat": [0.0, 0.5, 0.22], "stirrup": [0.3, 0.12, -0.25], "hands": [0.11, 1.06, -0.44],
	"calm_presses": 3, "shy": 16.0,
}
const GRAVITY := 22.0

var id: String = ""
var coat: Dictionary = {}
var wear: Dictionary = {"Tack": true}
var wild: bool = false
var home: Vector3 = Vector3.ZERO
var mode: Mode = Mode.LOOSE
var tune: Dictionary = DEFAULTS.duplicate()

var _speed: float = 0.0
var _stamina: float = 100.0
var _winded: bool = false
var _gallop: bool = false
var _jump: bool = false
var _slow: bool = false
var _turning: float = 0.0
var _air: bool = false
var _refusing: bool = false
var _rider: Node = null
var _friend: Node3D = null
var _body: Node3D = null
var _anim: AnimationPlayer = null
var _mane: MeshInstance3D = null
var _mount: Interactable = null
var _reach: CollisionShape3D = null
var _ray: RayCast3D = null
var _water: Water = null
var _clip: StringName = &""
var _rush: float = -1.0
var _idle_left: float = 0.0
var _stuck: float = 0.0
var _calm: int = 0
var _dodge: Vector3 = Vector3.ZERO
var _dodge_left: float = 0.0
var _calm_wait: float = 0.0
var _seat: Vector3 = Vector3(0.0, 0.6, -0.08)
var _phase: float = 0.0
var _step: Stride = null


## The E target: ride it, or calm it first.
class Mount extends Interactable:
	func _on_interact(who: Node) -> void:
		get_parent().call(&"use", who)


func setup(horse_id: String, coat_row: Dictionary, worn: Dictionary, tuning: Dictionary, is_wild: bool = false) -> void:
	id = horse_id
	coat = coat_row
	wear = worn
	wild = is_wild
	for key: String in DEFAULTS:
		if tuning.has(key):
			tune[key] = tuning[key]
	_seat = _vec(tune["seat"])
	_stamina = float(tune["stamina"])


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = ANIMAL_LAYER
	collision_mask = WORLD_LAYER
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(52.0)
	home = position
	var trunk := CollisionShape3D.new()
	var barrel := CapsuleShape3D.new()
	barrel.radius = 0.42
	barrel.height = 1.5
	trunk.shape = barrel
	trunk.position = Vector3(0.0, 0.76, 0.2)
	add_child(trunk)
	var chest := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.4
	chest.shape = ball
	chest.position = Vector3(0.0, 0.95, -0.65)
	add_child(chest)
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	if ResourceLoader.exists(Look.MODEL):
		var model: Node3D = (load(Look.MODEL) as PackedScene).instantiate()
		model.name = "Model"
		model.scale = Vector3.ONE * Look.SIZE
		model.rotation.y = PI
		_body.add_child(model)
		_mane = Look.dress(model, coat, str(coat.get("name", "bay")), wear)
		var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			_anim = players[0] as AnimationPlayer
			for clip: StringName in [&"Idle", &"Idle_2", &"Idle_Headlow", &"Walk", &"Gallop", &"Eating"]:
				if _anim.has_animation(clip):
					_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		var bones: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
		if not bones.is_empty():
			_step = Stride.new()
			_step.name = "Stride"
			bones[0].add_child(_step)
			_step.bind(bones[0] as Skeleton3D, _body)
	_ray = RayCast3D.new()
	_ray.enabled = false
	_ray.collision_mask = WORLD_LAYER
	add_child(_ray)
	_mount = Mount.new()
	_mount.name = "Mount"
	_reach = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.2, 3.4)
	_reach.shape = box
	_reach.position = Vector3(0.0, 1.0, -0.1)
	_mount.add_child(_reach)
	add_child(_mount)
	_prompt()
	_play(&"Idle", 1.0)


func _prompt() -> void:
	if _mount != null:
		_mount.prompt = "" if _rider != null else ("Calm the horse" if wild else "Ride")


## E on the horse: a wild one is calmed a touch at a time, a tame one is mounted.
func use(who: Node) -> void:
	if not wild:
		board(who)
		return
	if _calm_wait > 0.0 or mode == Mode.FLEEING:
		return
	_calm += 1
	_calm_wait = 1.2
	_play(&"Idle_2", 1.0)
	if _calm >= int(tune["calm_presses"]):
		wild = false
		_prompt()
		calmed.emit()


func board(who: Node) -> bool:
	if who == null or _rider != null or wild:
		return false
	if who.has_method(&"board") and not who.board(self):
		return false
	_rider = who
	mode = Mode.RIDDEN
	if who is PhysicsBody3D:
		add_collision_exception_with(who)
	if _reach != null:
		_reach.set_deferred(&"disabled", true)
	_prompt()
	boarded.emit(who)
	return true


## Puts the rider down beside the horse and says where: the near side if there is ground, else the off side.
func leave() -> Vector3:
	var who: Node = _rider
	_rider = null
	mode = Mode.LOOSE
	_gallop = false
	if _reach != null:
		_reach.set_deferred(&"disabled", false)
	_prompt()
	var at: Vector3 = _origin()
	var side: Vector3 = heading().cross(Vector3.UP)
	var landing: Vector3 = at - side * 1.15
	for way: float in [-1.15, 1.15]:
		var spot: Vector3 = at + side * way
		var ground: float = ground_at(spot, at.y + 1.6, 3.2)
		if ground != -INF:
			landing = Vector3(spot.x, ground + 0.05, spot.z)
			break
	if who is PhysicsBody3D:
		remove_collision_exception_with(who as PhysicsBody3D)
	if who != null:
		left.emit(who)
	return landing


func rider() -> Node:
	return _rider


func speed() -> float:
	return _speed


func stamina_fraction() -> float:
	return _stamina / maxf(float(tune["stamina"]), 1.0)


func is_refusing() -> bool:
	return _refusing


## What the rider asks beyond a direction: a gallop while held, a jump now, a walk while held.
func rein(gallop: bool, jump: bool, slow: bool) -> void:
	_gallop = gallop
	_jump = jump or _jump
	_slow = slow


## Where the rider's feet stand (their origin), in the world: the seat carried by the body's tilt, with the gait in it.
func seat_position() -> Vector3:
	var bob: float = sin(_phase * TAU * 2.0) * 0.035 * clampf(_speed / 4.0, 0.0, 1.0)
	var local: Vector3 = _seat + Vector3(0.0, bob, 0.0)
	if not is_inside_tree():
		return transform * local
	return _body.global_transform * local


## For the rider's pose, in the rider's own frame: {"stirrup": Vector3 (x is a half width), "hands": Vector3}.
func saddle() -> Dictionary:
	return {"stirrup": _vec(tune["stirrup"]), "hands": _vec(tune["hands"]), "bare": not bool(wear.get("Tack", false))}


## 0..1 through the stride, and how hard the horse is going (0 standing, 1 flat out): the rider moves with both.
func stride() -> Vector2:
	return Vector2(_phase, clampf(_speed / float(tune["gallop"]), 0.0, 1.0))


func world_yaw() -> float:
	return (global_transform if is_inside_tree() else transform).basis.get_euler().y


func heading() -> Vector3:
	var f: Vector3 = -(global_transform if is_inside_tree() else transform).basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


func stand_at(at: Vector3, yaw: float) -> void:
	if is_inside_tree():
		global_position = at
	else:
		position = at
	rotation.y = yaw
	velocity = Vector3.ZERO
	_speed = 0.0


## Whistled for: it comes to `who` and stands.
func come(who: Node3D) -> void:
	if _rider != null or wild or who == null:
		return
	_friend = who
	mode = Mode.COMING
	_stuck = 0.0


## The turn a horse can make in a second at `at_speed`: wide at a gallop, tight at a walk. Pure.
static func turn_rate(at_speed: float, slow: float, fast: float, top: float) -> float:
	return lerpf(slow, fast, clampf(at_speed / maxf(top, 0.01), 0.0, 1.0))


## The clip and its playback rate for a ground speed, so that the hooves keep their ground. Pure.
## Returns [clip, rate]; the walk carries the trot at a quicker beat, the gallop clip the canter at a slower one.
static func gait(at_speed: float, t: Dictionary) -> Array:
	return [gait_clip(at_speed, t), gait_rate(at_speed, t)]


## The same in two halves that make nothing: these are asked every tick.
static func gait_clip(at_speed: float, t: Dictionary) -> StringName:
	if at_speed < 0.12:
		return &"Idle"
	return &"Walk" if at_speed < float(t["trot"]) + 0.6 else &"Gallop"


static func gait_rate(at_speed: float, t: Dictionary) -> float:
	if at_speed < 0.12:
		return 1.0
	if at_speed < float(t["trot"]) + 0.6:
		return clampf(at_speed / float(t["walk_mps"]), float(t["rate_min"]), float(t["rate_max"]) * 1.6)
	return clampf(at_speed / float(t["gallop_mps"]), float(t["rate_min"]), float(t["rate_max"]) * 1.2)


## The speed asked for. Pure: `agree` is how far the wish points along the heading (-1..1).
static func wanted_speed(has_wish: bool, agree: float, gallop: bool, slow: bool, wading: bool, t: Dictionary) -> float:
	if not has_wish:
		return 0.0
	var top: float = float(t["walk"]) if slow else (float(t["gallop"]) if gallop else float(t["canter"]))
	if wading:
		top = minf(top, float(t["trot"]))
	if agree < -0.25:
		return minf(top, float(t["walk"]))
	return top * clampf(0.4 + 0.6 * agree, 0.3, 1.0)


## Metres needed to stop from `at_speed`.
static func braking(at_speed: float, brake: float) -> float:
	return at_speed * at_speed / (2.0 * maxf(brake, 0.1))


## One frame under a world-space wish. The rider's controller calls it; a horse on its own calls it for itself.
func drive(wish: Vector3, delta: float) -> void:
	var has: bool = PlayerMotion.has_input(wish)
	var forward: Vector3 = heading()
	var flat: Vector3 = Vector3(wish.x, 0.0, wish.z).normalized() if has else Vector3.ZERO
	_turning = 0.0
	_dodge_left = maxf(_dodge_left - delta, 0.0)
	if has and _dodge_left > 0.0:
		flat = _dodge
	if has:
		var rate: float = turn_rate(_speed, float(tune["turn_slow"]), float(tune["turn_fast"]), float(tune["gallop"]))
		var diff: float = wrapf(PlayerMotion.facing_yaw(flat) - world_yaw(), -PI, PI)
		var step: float = clampf(diff, -rate * delta, rate * delta)
		rotation.y += step
		_turning = step / maxf(delta, 0.0001)
		forward = heading()
	var at: Vector3 = _origin()
	var depth: float = _depth_at(at, at.y)
	var gallop: bool = _gallop and not _winded
	var target: float = wanted_speed(has, forward.dot(flat), gallop, _slow, depth > float(tune["wade"]), tune)
	_breathe(target, delta)
	var grounded: bool = is_on_floor()
	_refusing = false
	if grounded and (_speed > 0.3 or target > 0.0):
		target = _look_ahead(at, forward, target)
	var pull: float = float(tune["accel"]) if target > _speed else (float(tune["brake"]) if (has or _refusing) else float(tune["drag"]))
	if grounded or target < _speed:
		_speed = move_toward(_speed, target, pull * delta * (1.0 if grounded else 0.2))
	if _jump and grounded and _speed >= 2.5:
		_leap()
	_jump = false
	velocity.x = forward.x * _speed
	velocity.z = forward.z * _speed
	if grounded and velocity.y <= 0.0:
		velocity.y = 0.0
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -50.0)
	move_and_slide()
	if is_on_floor():
		_air = false
	# a wall takes the speed away: the legs do not run on against it
	var real: float = Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if is_on_wall() and real < _speed - 1.0:
		_speed = maxf(real, 0.0)
		# and it does not stand and push: for a moment it goes along what is in its way
		var wall: Vector3 = get_wall_normal()
		var along: Vector3 = forward - wall * forward.dot(wall)
		along.y = 0.0
		if has and along.length() > 0.02:
			_dodge = along.normalized()
			_dodge_left = 0.7
	_show(delta)


func _physics_process(delta: float) -> void:
	_calm_wait = maxf(_calm_wait - delta, 0.0)
	match mode:
		Mode.RIDDEN:
			return
		Mode.COMING:
			_come_on(delta)
		Mode.FLEEING:
			_run_off(delta)
		_:
			if _speed > 0.05 or not is_on_floor() and _air:
				drive(Vector3.ZERO, delta)
			else:
				_stand(delta)


func _stand(delta: float) -> void:
	_idle_left -= delta
	if _idle_left > 0.0:
		return
	_idle_left = 1.0
	if _anim != null and not _anim.is_playing() or _clip == &"Walk" or _clip == &"Gallop" or _clip == &"Gallop_Jump":
		_play(&"Idle", 1.0)
	if _body.rotation.length_squared() > 0.0001 and not is_on_floor():
		_body.rotation = Vector3.ZERO
	if wild and _someone_rushing():
		mode = Mode.FLEEING
		_stuck = 4.0
		_calm = 0
		return
	if randf() < 0.12:
		var pick: StringName = [&"Eating", &"Eating", &"Idle_2", &"Idle_Headlow", &"Idle"][randi() % 5]
		_play(pick, 1.0)
		_idle_left = 6.0 if pick == &"Eating" else 3.3


func _someone_rushing() -> bool:
	var who: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if who == null:
		return false
	_friend = who
	var away: float = who.global_position.distance_to(global_position)
	var fast: bool = who.has_method(&"is_sprinting") and who.call(&"is_sprinting") or who.has_method(&"is_aboard") and who.call(&"is_aboard")
	return away < float(tune["shy"]) and fast


func _run_off(delta: float) -> void:
	_stuck -= delta
	var off: Vector3 = global_position - (_friend.global_position if is_instance_valid(_friend) else home)
	_gallop = true
	drive(Vector3(off.x, 0.0, off.z).normalized(), delta)
	if _stuck <= 0.0:
		_gallop = false
		mode = Mode.LOOSE


func _come_on(delta: float) -> void:
	if not is_instance_valid(_friend):
		mode = Mode.LOOSE
		return
	var to: Vector3 = _friend.global_position - global_position
	to.y = 0.0
	var away: float = to.length()
	if away < 2.6:
		_gallop = false
		mode = Mode.LOOSE
		return
	_gallop = away > 30.0
	_slow = away < 5.0
	_stuck = _stuck + delta if _speed < 0.4 else 0.0
	if away > 75.0 or _stuck > 2.5:
		# too far to run in good time, or shut in: it comes from just out of sight
		var from: Vector3 = _friend.global_position - to.normalized() * 38.0 if _stuck <= 2.5 else _friend.global_position + _friend.global_basis.z * 9.0
		var ground: float = ground_at(from, _friend.global_position.y + 30.0, 80.0)
		stand_at(Vector3(from.x, (ground if ground != -INF else _friend.global_position.y) + 0.1, from.z), PlayerMotion.facing_yaw(to))
		_stuck = 0.0
		return
	drive(to / away, delta)
	_slow = false


# Gallop spends breath; it comes back at anything slower.
func _breathe(target: float, delta: float) -> void:
	if target > float(tune["canter"]) + 0.5 and _speed > float(tune["canter"]):
		_stamina = maxf(_stamina - float(tune["gallop_drain"]) * delta, 0.0)
		if _stamina <= 0.0:
			_winded = true
	else:
		_stamina = minf(_stamina + float(tune["stamina_regen"]) * delta, float(tune["stamina"]))
		if _stamina >= float(tune["winded_until"]):
			_winded = false


# The ground a braking distance ahead: a drop or deep water there and it pulls up; a gap with ground beyond, or a
# low fence with air over it, and it jumps when it gets there. Returns the speed it may still ask for.
func _look_ahead(at: Vector3, forward: Vector3, target: float) -> float:
	var far: float = 1.3 + braking(_speed, float(tune["brake"]))
	var spot: Vector3 = at + forward * far
	var ground: float = ground_at(spot, at.y + 2.2, 2.2 + float(tune["cliff_drop"]))
	var bad: bool = ground == -INF or _depth_at(spot, ground) > float(tune["deep_water"])
	if bad and ground == -INF and _speed >= float(tune["jump_min_speed"]):
		var over: Vector3 = spot + forward * float(tune["gap"])
		var beyond: float = ground_at(over, at.y + 1.5, 3.0)
		if beyond != -INF and _depth_at(over, beyond) < float(tune["wade"]):
			if ground_at(at + forward * 1.5, at.y + 2.2, 2.2 + float(tune["cliff_drop"])) == -INF:
				_leap()
			return target
	if bad:
		_refusing = true
		return 0.0
	# a fence: something knee high ahead with nothing at the height of the head
	if _speed >= float(tune["jump_min_speed"]):
		var reach: float = 0.9 + _speed * 0.36
		if _blocked(at + Vector3.UP * 0.5, forward, reach) and not _blocked(at + Vector3.UP * 1.7, forward, reach + 2.0):
			_leap()
	return target


func _leap() -> void:
	if _air:
		return
	_air = true
	velocity.y = sqrt(2.0 * GRAVITY * float(tune["jump_height"]))
	_play(&"Gallop_Jump", 1.25, 0.08)


func _blocked(from: Vector3, way: Vector3, length: float) -> bool:
	if not is_inside_tree():
		return false
	_ray.global_position = from
	_ray.target_position = _ray.global_basis.inverse() * (way * length)
	_ray.force_raycast_update()
	return _ray.is_colliding() and absf(_ray.get_collision_normal().y) < 0.5


## The ground under a point, by a ray from `from_y` down `reach` metres; -INF when there is none.
func ground_at(spot: Vector3, from_y: float, reach: float) -> float:
	if not is_inside_tree():
		return -INF
	_ray.global_position = Vector3(spot.x, from_y, spot.z)
	_ray.target_position = _ray.global_basis.inverse() * Vector3(0.0, -reach, 0.0)
	_ray.force_raycast_update()
	return _ray.get_collision_point().y if _ray.is_colliding() else -INF


func _depth_at(spot: Vector3, ground: float) -> float:
	if _water == null or not is_instance_valid(_water):
		_water = Water.find(self) if is_inside_tree() else null
		if _water == null:
			return -INF
	var surface: float = _water.surface_level_at(spot.x, spot.z)
	return -INF if surface == -INF else surface - ground


func _origin() -> Vector3:
	return global_position if is_inside_tree() else position


# What is seen: the legs at the rate the speed needs, the body laid to the slope and into the turn, the mane streaming.
func _show(delta: float) -> void:
	if not _air:
		var clip: StringName = gait_clip(_speed, tune)
		var rate: float = gait_rate(_speed, tune)
		if clip != _clip and not (clip == &"Idle" and (_clip == &"Eating" or _clip == &"Idle_2" or _clip == &"Idle_Headlow")):
			_play(clip, rate)
		elif _anim != null and clip != &"Idle":
			_anim.speed_scale = rate
	if _step != null:
		_step.go(_clip, _speed, _anim.speed_scale if _anim != null else 1.0, delta)
	if _anim != null and _anim.current_animation_length > 0.0:
		_phase = _anim.current_animation_position / _anim.current_animation_length
	var pitch: float = 0.0
	var roll: float = clampf(_turning * _speed * 0.012, -0.2, 0.2)
	if is_on_floor():
		var n: Vector3 = global_basis.inverse() * get_floor_normal()
		pitch = atan2(n.z, n.y)
		roll -= atan2(n.x, n.y) * 0.6
	else:
		pitch = clampf(velocity.y * 0.03, -0.25, 0.3)
	_body.rotation.x = lerp_angle(_body.rotation.x, pitch, minf(delta * 6.0, 1.0))
	_body.rotation.z = lerp_angle(_body.rotation.z, roll, minf(delta * 5.0, 1.0))
	var rush: float = snappedf(clampf(_speed / float(tune["gallop"]), 0.0, 1.0), 0.05)
	if _mane != null and rush != _rush:
		_rush = rush
		_mane.set_instance_shader_parameter(&"rush", rush)


func _play(clip: StringName, rate: float, blend: float = 0.3) -> void:
	_clip = clip
	if _anim == null or not _anim.has_animation(clip):
		return
	# the rate goes in one place: given to play() as well it would count twice
	_anim.speed_scale = rate
	_anim.play(clip, blend)


static func _vec(raw: Variant) -> Vector3:
	var a: Array = raw as Array
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a != null and a.size() == 3 else Vector3.ZERO
