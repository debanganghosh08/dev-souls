extends RefCounted
## W23-B. A companion's fighting, apart from her walking: which blow she picks, its three parts (the same windup,
## active and recovery an Enemy's blow has, from the same EnemyMove), the hurt it does and the hurt she takes. The
## body (companion.gd) asks `step` what to do with her feet and `blows` what the enemies did to her.

const HARM := 0.5

var moves: Array[EnemyMove] = []
var move: EnemyMove
var part: int = EnemyBrain.Part.NONE
var clock: float = 0.0
## What her feet should do, set by `step`.
var pace: float = 0.0
var steer: Vector3 = Vector3.ZERO

var _cooldowns: PackedFloat32Array = PackedFloat32Array()
var _hit_done: bool = false
var _struck: Dictionary = {}


func setup(raw: Array) -> void:
	moves = EnemyTable.parse_moves(raw)
	_cooldowns.resize(moves.size())


func busy() -> bool:
	return part != EnemyBrain.Part.NONE


func stop() -> void:
	part = EnemyBrain.Part.NONE
	move = null


func cool(dt: float) -> void:
	for i: int in _cooldowns.size():
		_cooldowns[i] = maxf(_cooldowns[i] - dt, 0.0)


## One tick against `foe` (null or dead: finish the blow begun and stand).
func step(body: CharacterBody3D, foe: Enemy, spec: Dictionary, delta: float) -> void:
	var live: bool = foe != null and is_instance_valid(foe) and not foe.is_dead()
	if not live and part == EnemyBrain.Part.NONE:
		pace = 0.0
		return
	var to: Vector3 = (foe.global_position - body.global_position) if foe != null and is_instance_valid(foe) else -body.global_basis.z
	to.y = 0.0
	var apart: float = to.length()
	if part == EnemyBrain.Part.NONE:
		var prefer: float = float(spec.get("prefer", 2.0))
		body.call(&"turn_to", to, delta)
		var pick: int = _pick(apart)
		if pick >= 0:
			_begin(pick)
		elif apart > prefer + 0.4:
			steer = body.call(&"clear_way", to.normalized())
			pace = float(spec.get("run", 8.0)) * 0.6
		elif apart < prefer - 1.5:
			steer = body.call(&"clear_way", -to.normalized())
			pace = 2.4
		else:
			pace = 0.0
		return
	clock += delta
	match part:
		EnemyBrain.Part.WINDUP:
			body.call(&"turn_to", to, delta)
			pace = move.lunge if clock > move.windup - 0.14 and apart > 1.2 else 0.0
			steer = to.normalized()
			if clock >= move.windup:
				part = EnemyBrain.Part.ACTIVE
				clock = 0.0
				_hit_done = false
				if not move.shot.is_empty() and live:
					_loose(body, foe)
		EnemyBrain.Part.ACTIVE:
			pace = move.lunge if apart > 1.2 else 0.0
			if not _hit_done and move.shot.is_empty() and live:
				var there: Vector3 = foe.global_position
				there.y = body.global_position.y
				if Melee.in_arc(body.global_position, -body.global_basis.z, there, move.reach + foe.girth, move.arc):
					_hit_done = foe.take_damage(move.damage, body) > 0.0
			if clock >= move.active:
				part = EnemyBrain.Part.RECOVERY
				clock = 0.0
		EnemyBrain.Part.RECOVERY:
			pace = 0.0
			if clock >= move.recovery:
				var next: int = move.next_index
				part = EnemyBrain.Part.NONE
				if next >= 0 and live and apart < moves[next].reach + 0.6:
					_begin(next)


func _pick(apart: float) -> int:
	var best: int = -1
	var weight: float = 0.0
	for i: int in moves.size():
		var one: EnemyMove = moves[i]
		if one.weight > weight and _cooldowns[i] <= 0.0 and apart >= one.near and apart <= one.far:
			best = i
			weight = one.weight
	return best


func _begin(index: int) -> void:
	move = moves[index]
	_cooldowns[index] = move.cooldown + 0.6
	part = EnemyBrain.Part.WINDUP
	clock = 0.0


# An arrow for the eye, and the hurt itself when it would arrive: the bolt of the enemies knows only the player.
func _loose(body: CharacterBody3D, foe: Enemy) -> void:
	var from: Vector3 = body.global_position + Vector3.UP * 1.4 - body.global_basis.z * 0.6
	var at: Vector3 = foe.global_position + Vector3.UP * 1.0
	var bolt := EnemyProjectile.new()
	bolt.damage = 0.0
	bolt.shooter = body
	body.get_parent().add_child(bolt)
	bolt.launch(from, at, move.shot)
	var ray: PhysicsRayQueryParameters3D = bolt.get(&"_ray") as PhysicsRayQueryParameters3D
	if ray != null:
		ray.collision_mask = 1
	if not bool(body.call(&"sees", foe.global_position)):
		return
	var hurt: float = move.damage
	body.get_tree().create_timer(from.distance_to(at) / maxf(float(move.shot.get("speed", 20.0)), 1.0)).timeout.connect(func() -> void:
		if is_instance_valid(foe) and is_instance_valid(body) and not foe.is_dead():
			foe.take_damage(hurt, body))


## What the enemies' blows did to her this tick: each blow once, while its window is open and she stands in its arc.
func blows(body: Node3D, foes: Array[Enemy]) -> float:
	var hurt: float = 0.0
	for enemy: Enemy in foes:
		if not is_instance_valid(enemy) or enemy.is_dead():
			continue
		var brain: EnemyBrain = enemy.brain
		var key: int = enemy.get_instance_id()
		if brain.state != EnemyBrain.State.ATTACK or brain.part != EnemyBrain.Part.ACTIVE or brain.move == null:
			if brain.part != EnemyBrain.Part.ACTIVE:
				_struck.erase(key)
			continue
		if _struck.has(key) or not brain.move.shot.is_empty():
			continue
		var here: Vector3 = body.global_position
		here.y = enemy.global_position.y
		if Melee.in_arc(enemy.global_position, enemy.facing(), here, brain.move.reach, brain.move.arc):
			_struck[key] = true
			hurt += brain.move.damage * HARM
	return hurt
