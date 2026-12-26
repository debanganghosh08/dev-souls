extends CharacterBody3D
## W23-B. One of the women walking with the player: keeps a few steps behind, runs when they run, waits when told,
## and fights whatever has turned on them with the moves of her kind (EnemyMove, laid over the clip by CastAnim as an
## enemy's are). Nothing targets her and she stands on no layer, so the player's blows pass her by; what lands on her
## is worked out here from the blows of the enemies near her. At no health she kneels, and gets up when it is over.

const Worn := preload("res://scripts/systems/people/worn.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Trail := preload("res://scripts/systems/enemies/enemy_trail.gd")
const Arms := preload("res://scripts/systems/people/companion_arms.gd")
const GROUP := &"companion"
enum Mode { FOLLOW, WAIT, FIGHT, DOWN, LEAVE }
const NEAR := 2.3
const SLACK := 3.6
const LOST := 34.0
const FIGHT_RANGE := 16.0
const THINK := 0.16
const GRAVITY := 22.0
const FEELERS: Array[float] = [0.0, 35.0, -35.0, 70.0, -70.0, 110.0, -110.0]
const HEAL_REST := 24.0
const UP_AT := 0.6

signal said(speaker: String, line: String)

var id: String = ""
var person: Dictionary = {}
var spec: Dictionary = {}
var mode: Mode = Mode.FOLLOW
var anim: CastAnim
var talk: NpcTalk
var health: float = 100.0
var max_health: float = 100.0
var places: Dictionary = {}

var _model: Node3D
var _scale: float = 1.0
var _player: Node3D
var _game: Node
var _water: Water
var _ray: PhysicsRayQueryParameters3D
var _crumbs: Trail = Trail.new()
var _arms: Arms = Arms.new()
var _foe: Enemy
var _foes: Array[Enemy] = []
var _think: float = 0.0
var _steer: Vector3 = Vector3.ZERO
var _pace: float = 0.0
var _stuck: float = 0.0
var _calm: float = 0.0
var _heal_rest: float = 6.0
var _attending: bool = false
var _talk_left: float = 0.0
var _leave_left: float = 7.0
var _remark_in: float = 4.0
var _remarked: Dictionary = {}
var _wait_at: Vector3 = Vector3.ZERO
var _bump := KinematicCollision3D.new()
var _nearest: float = 0.0
var _no_gain: float = 0.0


func setup(who: String, woman: Dictionary) -> void:
	id = who
	person = woman
	spec = woman.get("companion", {})
	name = "Companion_" + who
	max_health = float(spec.get("hp", 100.0))
	health = max_health
	_arms.setup(spec.get("moves", []))
	collision_layer = 0
	collision_mask = 1
	floor_snap_length = 0.4


func _ready() -> void:
	add_to_group(GROUP)
	_game = get_node_or_null(^"/root/Game")
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	var look: Dictionary = Worn.look(id, person).duplicate()
	for hand: String in ["right", "left"]:
		if spec.has(hand):
			look[hand] = spec[hand]
	_scale = float(look.get("scale", 1.0))
	_model = Worn.build("with_", id, look)
	if _model != null:
		_model.scale = Vector3.ONE * _scale
		_model.rotation.y = PI
		add_child(_model)
		anim = CastAnim.of(_model, str(look.get("model", "")))
	talk = NpcTalk.new()
	talk.name = "Talk"
	talk.speaker = str(person.get("name", ""))
	talk.prompt = "Speak"
	talk.who = self
	var reach := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.5
	reach.shape = ball
	reach.position.y = 1.1
	talk.add_child(reach)
	add_child(talk)
	for hud: Node in get_tree().get_nodes_in_group(Hud.GROUP):
		hud.call(&"bind_level", self)


func model() -> Node3D:
	return _model


func face_height() -> float:
	return 1.56 * _scale


func attend(on: bool) -> void:
	_attending = on
	if _model != null:
		_model.set_meta(&"talking", on)


func speak() -> void:
	_talk_left = 3.5
	if _model != null:
		_model.set_meta(&"speaks", 3.5)


func health_fraction() -> float:
	return clampf(health / maxf(max_health, 1.0), 0.0, 1.0)


func wait_here(on: bool) -> void:
	if mode == Mode.DOWN or mode == Mode.LEAVE:
		return
	mode = Mode.WAIT if on else Mode.FOLLOW
	_wait_at = global_position


func go_home() -> void:
	mode = Mode.LEAVE
	talk.collision_layer = 0


## Beside the player again, on the ground, out of the way: after a gate, a load, or a path she could not find.
func rejoin(player: Node3D) -> void:
	_player = player
	var rig: Node3D = player.call(&"get_camera_rig") as Node3D if player.has_method(&"get_camera_rig") else null
	var back: Vector3 = (rig if rig != null else player).global_basis.z
	var at: Vector3 = player.global_position + Vector3(back.x, 0.0, back.z).normalized() * 2.2 + Vector3(back.z, 0.0, -back.x).normalized() * 0.9
	_ray.from = at + Vector3.UP * 2.0
	_ray.to = at + Vector3.DOWN * 4.0
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray) if is_inside_tree() else {}
	global_position = hit["position"] if not hit.is_empty() else player.global_position
	velocity = Vector3.ZERO
	_crumbs.clear()
	_stuck = 0.0


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
		_water = Water.find(self)
	_talk_left = maxf(_talk_left - delta, 0.0)
	var to: Vector3 = _player.global_position - global_position
	var away: float = Vector2(to.x, to.z).length()
	if _game != null and _game.state != _game.State.PLAYING:
		# the world holds its breath while somebody speaks
		if _attending:
			turn_to(to, delta)
		_show_idle(delta)
		return
	_think -= delta
	if _think <= 0.0:
		_think = THINK
		_look_about(to, away)
	_take_blows()
	match mode:
		Mode.DOWN:
			_pace = 0.0
		Mode.FIGHT:
			_fight(delta)
		Mode.LEAVE:
			_leave_left -= delta
			_steer = clear_way(-Vector3(to.x, 0.0, to.z).normalized())
			_pace = float(spec.get("walk", 1.5))
			if _leave_left <= 0.0 or away > 40.0:
				queue_free()
				return
		_:
			_follow(away)
	_walk(delta)
	_show(delta)


# --- thinking

func _look_about(to: Vector3, away: float) -> void:
	if not _player is CharacterBody3D or (_player as CharacterBody3D).is_on_floor():
		_crumbs.mark(_player.global_position)
	_arms.cool(THINK)
	_heal_rest = maxf(_heal_rest - THINK, 0.0)
	_foes.clear()
	_foe = null
	var nearest: float = FIGHT_RANGE
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy: Enemy = node as Enemy
		if enemy == null or enemy.is_dead() or not enemy.is_engaged() or enemy.has_meta(&"bout"): # a bout is theirs alone (W29)
			continue
		var apart: float = enemy.global_position.distance_to(global_position)
		if apart > FIGHT_RANGE + 8.0:
			continue
		_foes.append(enemy)
		if apart < nearest and enemy.global_position.distance_to(_player.global_position) < FIGHT_RANGE:
			nearest = apart
			_foe = enemy
	_calm = 0.0 if not _foes.is_empty() else _calm + THINK
	if mode == Mode.DOWN:
		if _calm > 2.5:
			health = max_health * UP_AT
			mode = Mode.FOLLOW
			said.emit(str(person.get("name", "")), _line("up"))
		return
	if mode == Mode.LEAVE:
		return
	if _foe != null and not _arms.busy():
		mode = Mode.FIGHT
	elif _foe == null and mode == Mode.FIGHT and not _arms.busy():
		mode = Mode.FOLLOW
		_arms.stop()
	# left behind for good, wedged, or pacing a fence she cannot pass and coming no nearer
	if mode != Mode.FOLLOW or away < _nearest - 1.0 or away < 9.0:
		_nearest = away
		_no_gain = 0.0
	else:
		_no_gain += THINK
	if mode == Mode.FOLLOW and (away > LOST or (away > 9.0 and (_stuck > 5.0 or _no_gain > 3.5))):
		rejoin(_player)
		_nearest = 0.0
		_no_gain = 0.0
	_mend()
	_remark(THINK)


func _follow(away: float) -> void:
	if mode == Mode.WAIT:
		_pace = 0.0
		return
	if away < NEAR:
		_pace = 0.0
		_stuck = 0.0
		return
	var fast: bool = _player.has_method(&"is_sprinting") and bool(_player.call(&"is_sprinting"))
	var walk: float = float(spec.get("walk", 1.5))
	var run: float = float(spec.get("run", 8.2))
	# no faster than she must: at an arm's length she walks, left behind she runs the player down
	_pace = 0.0 if away < SLACK and _pace <= 0.0 else clampf((away - NEAR) * 2.4, walk, run if fast or away > 7.0 else 4.6)
	var want: Vector3 = _player.global_position
	if not sees(want):
		want = _crumbs.freshest(sees, want)
	var way := Vector3(want.x - global_position.x, 0.0, want.z - global_position.z)
	_steer = clear_way(way.normalized()) if way.length() > 0.3 else Vector3.ZERO
	_stuck = _stuck + get_physics_process_delta_time() if _steer == Vector3.ZERO or get_real_velocity().length() < 0.3 else 0.0


func sees(spot: Vector3) -> bool:
	if absf(spot.y - global_position.y) > 3.5:
		return false
	_ray.from = global_position + Vector3.UP * 0.75
	_ray.to = spot + Vector3.UP * 0.75
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## The nearest way to `wish` with no wall in it, ground under the next step and no deep water.
func clear_way(wish: Vector3) -> Vector3:
	if wish == Vector3.ZERO:
		return wish
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for angle: float in FEELERS:
		var way: Vector3 = wish.rotated(Vector3.UP, deg_to_rad(angle))
		_ray.from = global_position + Vector3.UP * 0.75
		_ray.to = _ray.from + way * 1.2
		var wall: Dictionary = space.intersect_ray(_ray)
		if not wall.is_empty() and (wall["normal"] as Vector3).y < 0.55:
			continue
		# a ray goes between the rails of a fence; her own shape does not
		if test_move(global_transform, way * 0.9 + Vector3.UP * 0.05, _bump) and _bump.get_normal().y < 0.55:
			continue
		var step: Vector3 = global_position + way * 1.2
		_ray.from = step + Vector3.UP * 1.3
		_ray.to = step + Vector3.DOWN * 2.2
		var ground: Dictionary = space.intersect_ray(_ray)
		if ground.is_empty():
			continue
		if _water != null and _water.depth_at(step.x, float(ground["position"].y), step.z) > 0.8:
			continue
		return way
	return Vector3.ZERO


# --- fighting (the blows themselves are CompanionArms')

func _fight(delta: float) -> void:
	_arms.step(self, _foe, spec, delta)
	_pace = _arms.pace
	if _arms.pace > 0.0:
		_steer = _arms.steer


func _take_blows() -> void:
	if mode == Mode.DOWN or mode == Mode.LEAVE:
		return
	var hurt: float = _arms.blows(self, _foes)
	if hurt <= 0.0:
		return
	health -= hurt
	if health <= 0.0:
		health = 0.0
		mode = Mode.DOWN
		_arms.stop()
		_calm = 0.0
		said.emit(str(person.get("name", "")), _line("down"))


func _mend() -> void:
	var heals: float = float(spec.get("heals", 0.0))
	if heals <= 0.0 or _heal_rest > 0.0 or _arms.busy():
		return
	if _player.has_method(&"health_fraction") and float(_player.call(&"health_fraction")) < 0.55 \
			and _player.global_position.distance_to(global_position) < 5.0 and _player.has_method(&"heal"):
		_player.call(&"heal", heals)
		_heal_rest = HEAL_REST
		_talk_left = 2.0
		said.emit(str(person.get("name", "")), _line("heal"))


func _remark(dt: float) -> void:
	_remark_in -= dt
	if _remark_in > 0.0 or mode != Mode.FOLLOW or places.is_empty():
		return
	_remark_in = 3.0
	var at := Vector2(global_position.x, global_position.z)
	var place: Dictionary = Places.nearest_place(places, at)
	var where: String = str(place.get("name", "")) if float(place.get("distance", INF)) < 55.0 else str(Places.region_at(places, at).get("name", ""))
	if where == "" or _remarked.has(where):
		return
	_remarked[where] = true
	var own: Dictionary = spec.get("remarks", {})
	var pool: Array = (Women.common().get("remarks", {}) as Dictionary).get(where, [])
	var line: String = str(own[where]) if own.has(where) else (str(pool[absi(hash(id)) % pool.size()]) if not pool.is_empty() else "")
	if line != "":
		_talk_left = 3.0
		said.emit(str(person.get("name", "")), line)


func _line(what: String) -> String:
	var lines: Array = (Women.common().get("lines", {}) as Dictionary).get(what, [])
	return "" if lines.is_empty() else str(lines[absi(hash(id) + Time.get_ticks_msec() / 1000) % lines.size()])


# --- body

func _walk(delta: float) -> void:
	var ease_in: float = 1.0 - exp(-9.0 * delta)
	velocity.x = lerpf(velocity.x, _steer.x * _pace, ease_in)
	velocity.z = lerpf(velocity.z, _steer.z * _pace, ease_in)
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	if _pace > 0.05 and not _arms.busy():
		turn_to(_steer, delta)
	elif _pace <= 0.05 and mode != Mode.FIGHT and mode != Mode.DOWN and _player != null:
		var to: Vector3 = _player.global_position - global_position
		if _attending or Vector2(to.x, to.z).length() < 4.0:
			turn_to(to, delta * 0.5)
	move_and_slide()


func turn_to(to: Vector3, delta: float) -> void:
	if Vector2(to.x, to.z).length_squared() > 0.0025:
		rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), 7.0 * delta)


func _show_idle(delta: float) -> void:
	if anim == null:
		return
	anim.play("Talk" if _talk_left > 0.0 else str((spec.get("clips", {}) as Dictionary).get("idle", "Stand")) if mode != Mode.DOWN else "Crouch", 1.0, 0.3)
	anim.advance(delta)


func _show(delta: float) -> void:
	if anim == null:
		return
	if mode == Mode.DOWN:
		anim.play("Crouch", 1.0, 0.25)
	elif _arms.busy() and _arms.move != null:
		anim.strike(_arms.move, _arms.part, _arms.clock, _arms.move.windup, _arms.move.recovery, delta)
		return
	else:
		var ground: float = Vector2(velocity.x, velocity.z).length()
		if ground < 0.2:
			anim.play("Talk" if _talk_left > 0.0 else str((spec.get("clips", {}) as Dictionary).get("idle", "Stand")), 1.0, 0.3)
		else:
			var gait: String = "Walk_Slow" if ground < 2.4 else ("Jog" if ground < 5.6 else "Sprint")
			anim.play(gait, anim.stride_rate(gait, ground, _scale), 0.2)
	anim.advance(delta)
