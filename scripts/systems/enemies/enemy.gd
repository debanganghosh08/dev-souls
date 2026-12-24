class_name Enemy
extends Damageable
## The body of every hostile kind in data/enemies.json: senses for an EnemyBrain, walks where the brain wants
## without a navmesh (feeler rays, a look over the ledge, a look at the water), dresses itself with CastLook
## and plays its clips with CastAnim. Lives on the enemy layer, so the player's Melee finds it like any wolf.
##
## Cost: beyond NEAR metres the body thinks, moves and animates every third physics frame, beyond MIDDLE every
## eighth, beyond ASLEEP not at all (the terrain has no collision that far from the player anyway).

signal engaged(enemy: Enemy)
signal disengaged(enemy: Enemy)
signal phase_changed(enemy: Enemy)

const GROUP := &"enemies"
const LAYER := 8
const MASK := 3
const NEAR := 26.0
const MIDDLE := 50.0
const ASLEEP := 95.0
const MAX_ATTACKERS := 2
const THINK_SEC := 0.16
const GRAVITY := 22.0
const STEP_DOWN := 2.1
const CORPSE_SEC := 2.2
const FADE_SEC := 1.6
const CALL_RANGE := 9.0
## Straight on, then every way round on the side it leans to, and only then the other side.
const FEELERS: Array[float] = [0.0, 35.0, 70.0, 110.0, -35.0, -70.0, -110.0]
const HIT_HEIGHT := 2.0
const STUCK_SEC := 6.0
const Trail := preload("res://scripts/systems/enemies/enemy_trail.gd")
## How long it keeps to the track after a wall has turned it.
const DETOUR_SEC := 2.5
const PHASE_HEAT := 0.55

@export var kind_id: String = "ruined_soldier"
## Metres round its post that it wanders while nothing is wrong. 0 stands guard.
@export var patrol: float = 5.0
## A boss wakes when the player stands within this many metres of its post, and lets go outside it.
@export var arena: float = 0.0

var brain: EnemyBrain = EnemyBrain.new()
var kind: Dictionary = {}
var anim: CastAnim
var model: Node3D

static var _shapes: Dictionary = {}
static var _attackers: Dictionary = {}
static var _motes: Array = []

var _home: Vector3 = Vector3.ZERO
var _home_yaw: float = 0.0
var _goal: Vector3 = Vector3.ZERO
var _player: Node3D
var _game: Node
var _water: Water
var _ray: PhysicsRayQueryParameters3D
var _parts: Array[GeometryInstance3D] = []
var _collider: CollisionShape3D
var _radius: float = 0.4
var _tall: float = 1.8
var _fly: float = 0.0
var _wade: float = 0.9
var _turn: float = 5.0
var _size: float = 1.0
var _behind: float = 0.0
var _skip: int = 0
var _think: float = 0.0
var _steer: Vector3 = Vector3.ZERO
var _lean: float = 1.0
var _landed: bool = false
var _hit_done: bool = false
var _hurt: float = 0.0
var _heat: float = 0.0
var _recoil: float = 0.0
var _seen: bool = false
var _stuck: float = 0.0
var _blocked: bool = false
var _detour: float = 0.0
var _path: Trail = Trail.new()
var _was: EnemyBrain.State = EnemyBrain.State.IDLE
var _dead_for: float = 0.0
var _engaged: bool = false
var _drop_loot: bool = true
var _clips: Dictionary = {}


func _init() -> void:
	collision_layer = LAYER
	collision_mask = MASK
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)


## Reads the kind. Called by _ready, and by tests that never enter a tree.
func setup(id: String, seed_value: int = 0) -> bool:
	kind_id = id
	kind = EnemyTable.kind(id)
	if kind.is_empty():
		push_warning("Enemy: no kind '%s' in %s" % [id, EnemyTable.PATH])
		return false
	max_health = float(kind.get("hp", 50.0))
	sync_health()
	brain.setup(kind, EnemyTable.moves(id), seed_value if seed_value != 0 else randi())
	_radius = float(kind.get("radius", 0.4))
	girth = maxf(_radius - 0.45, 0.0)
	_tall = float(kind.get("height", 1.8))
	_fly = float(kind.get("fly", 0.0))
	_wade = float(kind.get("wade", 0.7))
	_turn = float(kind.get("turn", 5.0))
	_clips = kind.get("clips", {})
	_size = float((kind.get("look", {}) as Dictionary).get("scale", 1.0))
	return true


func _ready() -> void:
	if kind.is_empty() and not setup(kind_id):
		queue_free()
		return
	add_to_group(GROUP)
	_game = get_node_or_null(^"/root/Game")
	_home = global_position
	_home_yaw = rotation.y
	_goal = _home
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 1
	_collider = CollisionShape3D.new()
	_collider.shape = _shape_of(kind_id, _radius, _tall)
	_collider.position.y = (_collider.shape as CapsuleShape3D).height * 0.5
	add_child(_collider)
	_dress()
	_skip = randi() % 4
	_lean = 1.0 if randf() < 0.5 else -1.0


func _exit_tree() -> void:
	_attackers.erase(get_instance_id())


## Puts the post somewhere else, for a body placed after it entered the tree.
func post(at: Vector3, yaw: float) -> void:
	_home = at
	_home_yaw = yaw
	_goal = at
	global_position = at
	rotation.y = yaw


func home() -> Vector3:
	return _home


func title() -> String:
	return str(kind.get("name", kind_id))


func is_boss() -> bool:
	return kind.has("boss")


func is_engaged() -> bool:
	return _engaged


## No loot and no flag: for the small ones a boss calls up.
func forget_loot() -> void:
	_drop_loot = false


func _dress() -> void:
	var look: Dictionary = kind.get("look", {})
	model = CastLook.build(look, kind_id, EnemyTable.gear())
	if model == null:
		return
	model.scale = Vector3.ONE * _size
	# the models look along +Z, a body faces -Z
	model.rotation.y = PI
	add_child(model)
	anim = CastAnim.of(model, str(look.get("model", "")))
	CastLook.parts_of(model, _parts)
	for part: GeometryInstance3D in _parts:
		if part.visibility_range_end <= 0.0: # a face or a buckle knows its own
			part.visibility_range_end = 130.0
	if anim != null:
		anim.play(str(_clips.get("idle", "")), 1.0, 0.0)
		anim.advance(randf() * 2.0)


static func _shape_of(id: String, radius: float, tall: float) -> CapsuleShape3D:
	if not _shapes.has(id):
		var shape := CapsuleShape3D.new()
		shape.radius = radius
		shape.height = maxf(tall, radius * 2.0)
		_shapes[id] = shape
	return _shapes[id]


func _physics_process(delta: float) -> void:
	_behind += delta
	_skip -= 1
	if _skip > 0:
		return
	var dt: float = _behind
	_behind = 0.0
	if is_dead():
		_fade_away(dt)
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
		var melee: Node = _player.get_node_or_null(^"Melee")
		if melee != null and melee.has_signal(&"swing_started"):
			melee.connect(&"swing_started", _on_player_swing)
	var away: float = global_position.distance_to(_player.global_position)
	if away > ASLEEP:
		_skip = 20
		return
	_skip = 1 if away < NEAR or _engaged and away < MIDDLE else (3 if away < MIDDLE else 8)
	if not _landed and not _find_ground():
		return
	_sense(away, dt)
	_react(brain.step(dt))
	_move(dt, away)
	_animate(dt)


## The terrain grows its collision round the player; until it is here, wait, and then stand on it.
func _find_ground() -> bool:
	_ray.from = global_position + Vector3.UP * 1.6
	_ray.to = global_position + Vector3.DOWN * 6.0
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return false
	_landed = true
	_water = Water.find(self)
	if _fly <= 0.0:
		global_position.y = float(hit["position"].y) + 0.02
	else:
		global_position.y = maxf(global_position.y, float(hit["position"].y) + _fly)
	_home.y = global_position.y
	# a post under a sheet of water (the catacomb below the Sallow's mire) is a dry room, not a drowned one
	if _water != null and _water.depth_at(_home.x, _home.y, _home.z) > maxf(_wade, 1.5):
		_water = null
	return true


func _sense(away: float, dt: float) -> void:
	var to: Vector3 = _player.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	brain.distance = flat.length()
	brain.from_home = Vector2(global_position.x - _home.x, global_position.z - _home.z).length()
	brain.aim = facing().dot(flat.normalized()) if brain.distance > 0.05 else 1.0
	brain.target_up = _game == null or _game.state == _game.State.PLAYING
	brain.may_attack = is_boss() or _attackers.has(get_instance_id()) or _attackers.size() < MAX_ATTACKERS
	_think -= dt
	if _think > 0.0:
		return
	_think = THINK_SEC
	_seen = _look(to, away)
	brain.sees = _seen
	if not _player is CharacterBody3D or (_player as CharacterBody3D).is_on_floor():
		Trail.of_prey().mark(_player.global_position)
	if brain.is_fighting() and _fly <= 0.0:
		_path.mark(global_position)
	_detour = DETOUR_SEC if _blocked or not _seen else _detour - THINK_SEC
	if brain.state == EnemyBrain.State.CHASE and _blocked:
		_stuck += THINK_SEC
		if _stuck > STUCK_SEC:
			brain.sees = false
	else:
		_stuck = 0.0
	_steer = _steering(_wish_direction())


func _look(to: Vector3, away: float) -> bool:
	if arena > 0.0:
		return Vector2(_player.global_position.x - _home.x, _player.global_position.z - _home.z).length() <= arena * (1.25 if _engaged else 1.0) \
				and absf(_player.global_position.y - _home.y) < 9.0
	var fighting: bool = brain.is_fighting()
	var noise: float = float(_player.call(&"noise_factor")) if _player.has_method(&"noise_factor") else 1.0
	var range_now: float = float(kind.get("sight", 12.0)) * (1.7 if fighting else noise)
	if away > range_now or absf(to.y) > 9.0:
		return false
	if not fighting and brain.aim < -0.15 and away > float(kind.get("hear", 5.0)) * noise:
		return false
	_ray.from = global_position + Vector3.UP * maxf(_tall * 0.85, 0.5)
	_ray.to = _player.global_position + Vector3.UP * 1.4
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func facing() -> Vector3:
	return -(global_basis.z if is_inside_tree() else basis.z)


func _react(events: int) -> void:
	if brain.state == EnemyBrain.State.ATTACK:
		_attackers[get_instance_id()] = true
	else:
		_attackers.erase(get_instance_id())
	if events == 0:
		return
	if events & EnemyBrain.EV_NOTICE:
		_engage(true)
		_call_others()
	if events & EnemyBrain.EV_WINDUP:
		_engage(true)
	if events & EnemyBrain.EV_STRIKE:
		_hit_done = false
		if not brain.move.shot.is_empty():
			_let_fly(brain.move)
	if events & (EnemyBrain.EV_LOST | EnemyBrain.EV_HOME):
		_engage(false)
	if events & EnemyBrain.EV_HOME:
		make_whole()


## Back at its post, or the player fell or rested: as if nothing had happened.
func make_whole() -> void:
	if is_dead():
		return
	health.reset()
	brain.reset()
	_heat = 0.0
	_set_part(&"heat", 0.0)
	_engage(false)


func _engage(on: bool) -> void:
	if on == _engaged:
		return
	_engaged = on
	if on:
		engaged.emit(self)
	else:
		disengaged.emit(self)


func _call_others() -> void:
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var other: Enemy = node as Enemy
		if other != null and other != self and other.kind_id == kind_id and other.global_position.distance_to(global_position) < CALL_RANGE:
			other.alarm()


## Told by another that something is wrong.
func alarm() -> void:
	if brain.state == EnemyBrain.State.IDLE or brain.state == EnemyBrain.State.PATROL:
		brain.state = EnemyBrain.State.NOTICE
		brain.clock = -randf() * 0.5
		_engage(true)


func _on_player_swing(_heavy: bool) -> void:
	if is_dead() or brain.distance > 3.6 + _radius or brain.aim < 0.3:
		return
	brain.see_swing()


# --- motion

func _wish_direction() -> Vector3:
	var here: Vector3 = global_position
	var to: Vector3 = _player.global_position - here
	to.y = 0.0
	to = to.normalized()
	match brain.go:
		EnemyBrain.Go.TO_TARGET:
			brain.tracks = false
			if _detour <= 0.0 or _fly > 0.0 or arena > 0.0:
				return to
			var crumb: Vector3 = Trail.of_prey().freshest(_clear_to, here)
			brain.tracks = crumb != here
			var on := Vector3(crumb.x - here.x, 0.0, crumb.z - here.z)
			return on.normalized() if on.length() > 0.3 else to
		EnemyBrain.Go.BACK:
			return -to
		EnemyBrain.Go.STRAFE:
			return Vector3(to.z, 0.0, -to.x) * brain.side
		EnemyBrain.Go.TO_POINT:
			if brain.state == EnemyBrain.State.RETURN:
				_goal = _path.oldest(_clear_to, _home)
				if not _path.points.is_empty() and here.distance_squared_to(_path.points[0]) < 1.4:
					_path.clear()
					_goal = _home
			elif here.distance_squared_to(_goal) < 1.2 or _blocked:
				var a: float = randf() * TAU
				_goal = _home + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.3, 1.0) * patrol
			var way := Vector3(_goal.x - here.x, 0.0, _goal.z - here.z)
			return way.normalized() if way.length() > 0.6 else Vector3.ZERO
	return Vector3.ZERO


## The nearest direction to `wish` that a body can walk: no wall within a stride, ground under the next step,
## no deep water. Zero when every way is shut, and the body waits at the edge.
func _steering(wish: Vector3) -> Vector3:
	_blocked = false
	if wish == Vector3.ZERO:
		return wish
	# it keeps to one side until that side is shut: trying both in turn had it dither before a wall it stood
	# square to, because whichever way it went the other one opened first
	for angle: float in FEELERS:
		var way: Vector3 = wish.rotated(Vector3.UP, deg_to_rad(angle * _lean))
		if _open(way, _radius + 0.9 if brain.go == EnemyBrain.Go.TO_TARGET else _radius + 0.6):
			if brain.go == EnemyBrain.Go.STRAFE and absf(angle) >= 70.0:
				brain.side = -brain.side
			_blocked = absf(angle) > 100.0
			if angle < 0.0:
				_lean = -_lean
			return way
	_blocked = true
	return Vector3.ZERO


## Nothing solid between its knees and that spot, and the spot is not up a cliff.
func _clear_to(spot: Vector3) -> bool:
	if absf(spot.y - global_position.y) > 3.5:
		return false
	_ray.from = global_position + Vector3.UP * 0.75
	_ray.to = spot + Vector3.UP * 0.75
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func _open(way: Vector3, reach: float) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var knee: Vector3 = global_position + Vector3.UP * (0.75 if _fly <= 0.0 else 0.2)
	_ray.from = knee
	_ray.to = knee + way * reach
	var wall: Dictionary = space.intersect_ray(_ray)
	# a slope the body can climb is no wall
	if not wall.is_empty() and (wall["normal"] as Vector3).y < 0.55:
		return false
	return _footing(space, global_position + way * reach)


func _footing(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	if _fly > 0.0:
		return true
	_ray.from = at + Vector3.UP * 1.3
	_ray.to = at + Vector3.DOWN * STEP_DOWN
	var ground: Dictionary = space.intersect_ray(_ray)
	if ground.is_empty():
		return false
	return _water == null or _water.depth_at(at.x, float(ground["position"].y), at.z) < _wade


func _move(dt: float, _away: float) -> void:
	var pace: float = brain.speed
	var way: Vector3 = _steer
	var state: EnemyBrain.State = brain.state
	if brain.is_lunging():
		way = facing()
		# a lunge ends at the target's chest and at the edge of the ground
		if brain.distance < _radius + 0.75 or not _footing(get_world_3d().direct_space_state, global_position + way * (_radius + 0.5)):
			pace = 0.0
	elif brain.go == EnemyBrain.Go.FORWARD or brain.go == EnemyBrain.Go.STAY:
		pace = 0.0
	if state == EnemyBrain.State.IDLE and patrol <= 0.0 or state == EnemyBrain.State.PATROL and patrol <= 0.0:
		pace = 0.0
		rotation.y = rotate_toward(rotation.y, _home_yaw, _turn * 0.3 * dt)
	var ease_in: float = 1.0 - exp(-(24.0 if brain.is_lunging() or state == EnemyBrain.State.EVADE else 7.0) * dt)
	velocity.x = lerpf(velocity.x, way.x * pace, ease_in)
	velocity.z = lerpf(velocity.z, way.z * pace, ease_in)
	if brain.may_turn():
		_face(way, pace, dt)
	if _fly > 0.0:
		var level: float = _home.y if not brain.is_fighting() else _player.global_position.y + _fly
		if brain.is_lunging():
			level = _player.global_position.y + 0.9
		velocity.y = clampf((level + sin(float(Time.get_ticks_msec()) * 0.002 + float(get_instance_id() % 7)) * 0.2 - global_position.y) * 4.0, -5.0, 4.0)
	else:
		velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * dt
	# a body stepped every third or eighth frame covers the frames it slept through
	var step: float = get_physics_process_delta_time()
	var catch_up: float = dt / step if step > 0.0 else 1.0
	if catch_up > 1.5:
		if velocity.length_squared() < 0.0004 and is_on_floor():
			return
		var kept: Vector3 = velocity
		velocity = Vector3(kept.x * catch_up, kept.y, kept.z * catch_up)
		move_and_slide()
		velocity = Vector3(kept.x, velocity.y, kept.z)
	else:
		move_and_slide()
	if brain.state == EnemyBrain.State.ATTACK and brain.part == EnemyBrain.Part.ACTIVE and not _hit_done and brain.move.shot.is_empty():
		_hit_done = strike_at(_player)


func _face(way: Vector3, pace: float, dt: float) -> void:
	var to: Vector3 = way
	var quick: float = _turn
	if brain.is_fighting() and brain.sees:
		to = _player.global_position - global_position
		if brain.state == EnemyBrain.State.ATTACK:
			quick *= 0.7
	elif pace <= 0.05:
		return
	to.y = 0.0
	if to.length_squared() > 0.0025:
		rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), quick * dt)


# --- blows

## The hit test of the running move against `target`; true once it has landed.
func strike_at(target: Node3D) -> bool:
	var move: EnemyMove = brain.move
	if move == null or target == null:
		return false
	var here: Vector3 = global_position if is_inside_tree() else position
	var there: Vector3 = target.global_position if target.is_inside_tree() else target.position
	if absf(there.y - here.y) > HIT_HEIGHT + _tall * 0.25:
		return false
	# a slam runs along the ground: whoever is in the air when it lands is not on it
	if move.slam and target.has_method(&"is_on_floor") and not bool(target.call(&"is_on_floor")) and there.y > here.y + 0.35:
		return false
	there.y = here.y
	if not Melee.in_arc(here, facing(), there, move.reach, move.arc):
		return false
	if not target.has_method(&"take_damage"):
		return false
	return float(target.call(&"take_damage", move.damage, self)) > 0.0


func _let_fly(move: EnemyMove) -> void:
	var from: Vector3 = global_position + Vector3.UP * _tall * 0.78 + facing() * (_radius + 0.35)
	var count: int = int(move.shot.get("spread", 1))
	for i: int in count:
		var bolt := EnemyProjectile.new()
		bolt.damage = move.damage
		bolt.shooter = self
		get_parent().add_child(bolt)
		var aim_at: Vector3 = _player.global_position + Vector3.UP * 1.05
		var turn: float = (float(i) - float(count - 1) * 0.5) * 0.24
		# the arrow goes where the archer looks, not where the player has moved to since
		var flat: Vector3 = facing().rotated(Vector3.UP, turn) * Vector2(aim_at.x - from.x, aim_at.z - from.z).length()
		bolt.launch(from, Vector3(from.x + flat.x, aim_at.y, from.z + flat.z), move.shot)


func take_damage(amount: float, from: Node) -> float:
	if is_dead() or brain.is_untouchable():
		return 0.0
	var source: Node3D = from as Node3D
	var front: bool = true
	if source != null and source.is_inside_tree() and is_inside_tree():
		var to: Vector3 = source.global_position - global_position
		to.y = 0.0
		front = facing().dot(to.normalized()) > 0.25
	var force: float = amount * 0.55
	if brain.state == EnemyBrain.State.ROAR:
		amount *= 0.25
	elif brain.is_guarding() and front:
		amount *= 1.0 - float(kind.get("block_cut", 0.5))
		force *= 1.4
	elif not front and not _engaged:
		amount *= 1.6
	var applied: float = super(amount, from)
	if applied <= 0.0 or is_dead():
		return applied
	_hurt = 1.0
	_recoil = 1.0
	_engage(true)
	brain.shake(force)
	var boss: Dictionary = kind.get("boss", {})
	if not boss.is_empty() and brain.phase == 1 and health_fraction() <= float(boss.get("phase_at", 0.5)):
		brain.next_phase()
		phase_changed.emit(self)
	return applied


## The weapon's own weight on top of the blow, called by Melee after a hit (I-ITEMS).
func stagger(seconds: float) -> void:
	if not is_dead() and seconds > 0.0:
		brain.shake(seconds * 22.0)


func _on_died(_from: Node) -> void:
	brain.die()
	_attackers.erase(get_instance_id())
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	if _collider != null:
		_collider.set_deferred(&"disabled", true)
	_skip = 0
	_engage(false)
	if _drop_loot:
		_give_loot()
	if anim != null:
		anim.restart(str(_clips.get("death", "")), 1.15)


## Ids that data/items.json does not know yet are passed over.
func _give_loot() -> void:
	var inventory: Node = get_node_or_null(^"/root/Inventory") if is_inside_tree() else null
	if inventory == null:
		return
	var loot: Dictionary = kind.get("loot", {})
	for id: String in loot:
		if randf() < float(loot[id]) and not (inventory.definition(StringName(id)) as Dictionary).is_empty():
			inventory.add(StringName(id), 1)


func _fade_away(dt: float) -> void:
	_skip = 1
	var before: float = _dead_for
	_dead_for += dt
	if anim != null and _dead_for < CORPSE_SEC:
		anim.advance(dt)
	if not is_on_floor() and _fly > 0.0:
		global_position.y = maxf(global_position.y - 3.0 * dt, _home.y - _fly)
	if before < CORPSE_SEC and _dead_for >= CORPSE_SEC:
		_rise_motes()
	if _dead_for >= CORPSE_SEC:
		_set_part(&"fade", clampf((_dead_for - CORPSE_SEC) / FADE_SEC, 0.0, 1.0))
	if _dead_for >= CORPSE_SEC + FADE_SEC:
		queue_free()


## The same golden dust the wolves leave.
func _rise_motes() -> void:
	if _motes.is_empty():
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.55
		process.direction = Vector3.UP
		process.spread = 70.0
		process.initial_velocity_min = 0.4
		process.initial_velocity_max = 1.2
		process.gravity = Vector3(0.0, 0.35, 0.0)
		process.damping_min = 0.4
		process.damping_max = 0.9
		process.scale_min = 0.5
		process.scale_max = 1.1
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		ramp.colors = PackedColorArray([Color(1.0, 0.86, 0.5, 1.0), Color(1.0, 0.74, 0.35, 0.8), Color(1.0, 0.6, 0.25, 0.0)])
		var strip := GradientTexture1D.new()
		strip.gradient = ramp
		process.color_ramp = strip
		var quad := QuadMesh.new()
		quad.size = Vector2(0.045, 0.045)
		var glow := StandardMaterial3D.new()
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.vertex_color_use_as_albedo = true
		glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		quad.material = glow
		_motes = [process, quad]
	var dust := GPUParticles3D.new()
	dust.amount = 28 if not is_boss() else 160
	dust.lifetime = 1.6
	dust.one_shot = true
	dust.explosiveness = 0.6
	dust.process_material = _motes[0]
	dust.draw_pass_1 = _motes[1]
	dust.position.y = 0.25
	add_child(dust)
	dust.emitting = true


# --- picture

func _animate(dt: float) -> void:
	if _hurt > 0.0:
		_hurt = maxf(_hurt - dt * 5.0, 0.0)
		_set_part(&"hurt", _hurt)
	var hot: float = PHASE_HEAT if brain.phase == 2 else 0.0
	if not is_equal_approx(_heat, hot):
		_heat = move_toward(_heat, hot, dt * 0.5)
		_set_part(&"heat", _heat)
	if model != null and _recoil > 0.0:
		_recoil = maxf(_recoil - dt * 4.0, 0.0)
		model.rotation.x = -0.16 * _recoil * _recoil / _size
	if anim == null:
		return
	var state: EnemyBrain.State = brain.state
	var fresh: bool = state != _was
	_was = state
	match state:
		EnemyBrain.State.ATTACK:
			if brain.move != null:
				anim.strike(brain.move, brain.part, brain.clock, brain.windup_time(), brain.recovery_time(), dt)
			return
		EnemyBrain.State.STAGGER:
			if fresh:
				anim.restart(str(_clips.get("stagger", "")))
		EnemyBrain.State.ROAR:
			if fresh:
				anim.restart(str(_clips.get("roar", _clips.get("stagger", ""))), 0.8)
		EnemyBrain.State.GUARD:
			anim.play(str(_clips.get("guard", _clips.get("idle", ""))), 1.0, 0.08, false)
		EnemyBrain.State.EVADE:
			anim.play(str(_clips.get("evade", "Run_Back" if anim.has_clip("Run_Back") else _clips.get("run", ""))), 1.5, 0.08)
		_:
			_stride()
	anim.advance(dt)


func _stride() -> void:
	var ground: float = Vector2(velocity.x, velocity.z).length()
	if ground < 0.18:
		anim.play(str(_clips.get("idle", "")))
		return
	var walk: float = float(kind.get("walk", 1.0))
	var gait: String = str(_clips.get("run" if ground > (walk + float(kind.get("chase", 3.0))) * 0.5 else "walk", ""))
	var back: float = -1.0 if brain.go == EnemyBrain.Go.BACK else 1.0
	anim.play(gait, anim.stride_rate(gait, ground, _size if _size > 0.9 else 1.0) * back)


func _set_part(name: StringName, value: float) -> void:
	for part: GeometryInstance3D in _parts:
		part.set_instance_shader_parameter(name, value)
