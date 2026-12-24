class_name EnemyBrain
extends RefCounted
## What an enemy means to do. No nodes, no physics: the body writes what it senses, calls step(delta), and
## reads back a state, a wished motion and the events of that step, so a whole fight can be played in a unit
## test. IDLE <-> PATROL -> NOTICE -> CHASE <-> CIRCLE -> ATTACK (WINDUP, ACTIVE, RECOVERY), with GUARD and
## EVADE as answers to the player's swing, STAGGER when poise breaks, RETURN when the target is lost, ROAR
## when a boss changes phase.

enum State { IDLE, PATROL, NOTICE, CHASE, CIRCLE, ATTACK, GUARD, EVADE, STAGGER, RETURN, ROAR, DEAD }
enum Part { NONE, WINDUP, ACTIVE, RECOVERY }
enum Go { STAY, TO_TARGET, STRAFE, BACK, TO_POINT, FORWARD }

const EV_NOTICE := 1
const EV_WINDUP := 2
const EV_STRIKE := 4
const EV_RECOVER := 8
const EV_LOST := 16
const EV_HOME := 32
const EV_PHASE := 64
const EV_BROKEN := 128
const EV_EVADE := 256

## The blow is aimed until this long before it lands; from then on it goes where it was aimed.
const LOCK_BEFORE := 0.14
## How fast it loses heart while it still has a track to follow.
const TRACKING := 0.3
const NOTICE_SEC := 0.55
const EVADE_SEC := 0.42
const EVADE_SAFE := 0.24
const EVADE_REST := 2.6
const GUARD_SEC := 0.8
const STAGGER_SEC := 0.75
const BROKEN_SEC := 1.5
const LOSE_SEC := 5.0
const PRESS_SEC := 3.0
const POISE_REST := 2.8
const CHAIN_PAUSE := 0.24

var state: State = State.IDLE
var part: Part = Part.NONE
var move: EnemyMove = null
## Seconds in the current state, or in the current part of an attack.
var clock: float = 0.0
## Boss phase, 1 or 2.
var phase: int = 1

# What the body senses, written before step().
var distance: float = INF
var from_home: float = 0.0
var sees: bool = false
## Out of sight but on its track: it gives up later.
var tracks: bool = false
var target_up: bool = false
## Another attacker already has the turn when false.
var may_attack: bool = true
## Cosine between facing and the target.
var aim: float = 1.0

# What the body should do, read after step().
var go: Go = Go.STAY
var speed: float = 0.0
var side: float = 1.0

var poise: float = 20.0
var _poise_max: float = 20.0
var _poise_rest: float = 0.0
var _hold: float = 1.0
var _pause: float = 1.0
var _pressing: float = 0.0
var _unseen: float = 0.0
var _evade_rest: float = 0.0
var _chain: bool = false
var _cooldowns: PackedFloat32Array = PackedFloat32Array()
var _moves: Array[EnemyMove] = []
var _pool: PackedInt32Array = PackedInt32Array()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _walk: float = 1.0
var _chase: float = 3.0
var _strafe: float = 1.0
var _prefer: float = 2.4
var _keep_off: float = 0.0
var _aggression: float = 0.6
var _block: float = 0.0
var _dodge: float = 0.0
var _leash: float = 30.0
var _sight: float = 12.0
var _tempo: float = 1.0
var _boss: bool = false
var _boss_speed: float = 1.15
var _roar: float = 1.5


func setup(kind: Dictionary, list: Array[EnemyMove], seed_value: int) -> void:
	_rng.seed = seed_value
	_moves = list
	_cooldowns.resize(list.size())
	_cooldowns.fill(0.0)
	_poise_max = float(kind.get("poise", 20.0))
	poise = _poise_max
	_walk = float(kind.get("walk", 1.0))
	_chase = float(kind.get("chase", 3.0))
	_strafe = float(kind.get("strafe", 1.0))
	_prefer = float(kind.get("prefer", 2.4))
	_keep_off = float(kind.get("keep_off", 0.0))
	_aggression = clampf(float(kind.get("aggression", 0.6)), 0.0, 1.0)
	_block = float(kind.get("block", 0.0))
	_dodge = float(kind.get("dodge", 0.0))
	_leash = float(kind.get("leash", 30.0))
	_sight = float(kind.get("sight", 12.0))
	_boss = kind.has("boss")
	if _boss:
		_boss_speed = float(kind["boss"].get("speed_up", 1.15))
		_roar = float(kind["boss"].get("roar", 1.5))
	side = 1.0 if _rng.randf() < 0.5 else -1.0
	_hold = _rng.randf_range(1.5, 5.0)


func reset() -> void:
	phase = 1
	_tempo = 1.0
	poise = _poise_max
	_cooldowns.fill(0.0)
	_unseen = 0.0
	_enter(State.IDLE)


func is_fighting() -> bool:
	return state >= State.NOTICE and state <= State.STAGGER or state == State.ROAR


func tempo() -> float:
	return _tempo


## True while the target may still be followed with the eyes; false once a blow is on its way.
func may_turn() -> bool:
	match state:
		State.ATTACK:
			return part == Part.WINDUP and clock < windup_time() - LOCK_BEFORE
		State.STAGGER, State.DEAD, State.EVADE:
			return false
	return true


func windup_time() -> float:
	return move.windup / _tempo if move != null else 0.0


func recovery_time() -> float:
	if move == null:
		return 0.0
	return minf(CHAIN_PAUSE, move.recovery) if _chain else move.recovery / _tempo


## The moment a lunge carries the body: the last instant of the wind-up and the blow itself.
func is_lunging() -> bool:
	return state == State.ATTACK and move != null and move.lunge > 0.0 \
			and (part == Part.ACTIVE or part == Part.WINDUP and clock >= windup_time() - LOCK_BEFORE)


func is_guarding() -> bool:
	return state == State.GUARD


func is_untouchable() -> bool:
	return state == State.EVADE and clock < EVADE_SAFE


func step(delta: float) -> int:
	if state == State.DEAD:
		return 0
	clock += delta
	for i: int in _cooldowns.size():
		_cooldowns[i] = maxf(_cooldowns[i] - delta, 0.0)
	_evade_rest = maxf(_evade_rest - delta, 0.0)
	_poise_rest = maxf(_poise_rest - delta, 0.0)
	if _poise_rest <= 0.0 and state != State.STAGGER:
		poise = minf(poise + _poise_max * 0.5 * delta, _poise_max)
	_unseen = 0.0 if sees and target_up else _unseen + delta * (TRACKING if tracks else 1.0)
	match state:
		State.IDLE, State.PATROL:
			return _at_ease()
		State.NOTICE:
			_wish(Go.STAY, 0.0)
			if clock >= NOTICE_SEC:
				_pause = 0.2
				_enter(State.CHASE)
		State.CHASE:
			if _lost():
				return _give_up()
			return _chasing(delta)
		State.CIRCLE:
			if _lost():
				return _give_up()
			return _circling(delta)
		State.ATTACK:
			return _attacking()
		State.GUARD:
			_wish(Go.STRAFE, _strafe * 0.5)
			if clock >= GUARD_SEC:
				_pause = 0.15
				_enter(State.CIRCLE)
		State.EVADE:
			_wish(Go.BACK, 6.4 * (1.0 - clock / EVADE_SEC * 0.7))
			if clock >= EVADE_SEC:
				_pause = 0.25
				_enter(State.CIRCLE)
		State.STAGGER:
			_wish(Go.STAY, 0.0)
			if clock >= _hold:
				poise = _poise_max
				_pause = 0.35
				_enter(State.CIRCLE)
		State.RETURN:
			_wish(Go.TO_POINT, lerpf(_walk, _chase, 0.4))
			if _notices() and distance < _sight * 0.5 and from_home < _leash * 0.6:
				_enter(State.CHASE)
			elif from_home < 1.6 or clock > 45.0:
				_enter(State.IDLE)
				return EV_HOME
		State.ROAR:
			_wish(Go.STAY, 0.0)
			if clock >= _roar:
				_pause = 0.1
				_enter(State.CHASE)
	return 0


## The player began a swing within reach: raise the shield, step back, or be too slow.
func see_swing() -> int:
	if state != State.CHASE and state != State.CIRCLE and state != State.GUARD:
		return 0
	var roll: float = _rng.randf()
	if state != State.GUARD and roll < _dodge and _evade_rest <= 0.0:
		_evade_rest = EVADE_REST
		_enter(State.EVADE)
		return EV_EVADE
	if roll < _dodge + _block:
		_enter(State.GUARD)
	return 0


## A blow of `force` shook it. Answers EV_BROKEN when it lost its footing.
func shake(force: float) -> int:
	if state == State.DEAD or state == State.ROAR:
		return 0
	if state == State.IDLE or state == State.PATROL or state == State.RETURN:
		_unseen = 0.0
		_pause = 0.4
		_enter(State.CHASE)
	_poise_rest = POISE_REST
	# a heavy wind-up or blow already under way takes more to stop
	poise -= force * (0.5 if state == State.ATTACK and move != null and move.heavy else 1.0)
	if poise > 0.0:
		return 0
	var broken: bool = state == State.GUARD or _boss
	poise = _poise_max
	_enter(State.STAGGER)
	_hold = BROKEN_SEC if broken else STAGGER_SEC
	return EV_BROKEN


func next_phase() -> int:
	if state == State.DEAD or phase >= 2:
		return 0
	phase = 2
	_tempo = _boss_speed
	poise = _poise_max
	_cooldowns.fill(0.0)
	_enter(State.ROAR)
	return EV_PHASE


func die() -> void:
	_enter(State.DEAD)
	_wish(Go.STAY, 0.0)


## Starts a named move now; for tests and for a boss's opening.
func force_move(id: String) -> bool:
	for i: int in _moves.size():
		if _moves[i].id == id:
			_begin(i)
			return true
	return false


## Index of a move that fits this distance, by weight, or -1.
func pick() -> int:
	_pool.clear()
	var total: float = 0.0
	for i: int in _moves.size():
		var m: EnemyMove = _moves[i]
		if m.weight > 0.0 and m.phase <= phase and _cooldowns[i] <= 0.0 and distance >= m.near and distance <= m.far:
			_pool.append(i)
			total += m.weight
	if _pool.is_empty():
		return -1
	var roll: float = _rng.randf() * total
	for i: int in _pool:
		roll -= _moves[i].weight
		if roll <= 0.0:
			return i
	return _pool[_pool.size() - 1]


func _at_ease() -> int:
	if _notices():
		_enter(State.NOTICE)
		return EV_NOTICE
	if state == State.IDLE:
		_wish(Go.STAY, 0.0)
		if clock >= _hold:
			_enter(State.PATROL)
			_hold = _rng.randf_range(3.0, 8.0)
	else:
		_wish(Go.TO_POINT, _walk)
		if clock >= _hold:
			_enter(State.IDLE)
			_hold = _rng.randf_range(2.0, 6.0)
	return 0


func _chasing(delta: float) -> int:
	_pressing = maxf(_pressing - delta, 0.0)
	_pause -= delta
	if may_attack and sees and aim > 0.8 and _pause <= 0.0:
		var choice: int = pick()
		if choice >= 0:
			_begin(choice)
			return EV_WINDUP
	if _keep_off > 0.0 and distance < _keep_off and sees:
		_enter(State.CIRCLE)
		return 0
	if sees and _pressing <= 0.0 and distance <= _prefer:
		_enter(State.CIRCLE)
		return 0
	_wish(Go.TO_TARGET, _chase * _tempo)
	return 0


func _circling(delta: float) -> int:
	_pause -= delta
	if not sees or distance > _prefer + 1.9:
		_enter(State.CHASE)
		return 0
	if clock > 2.4 and _rng.randf() < delta * 0.5:
		side = -side
	if _pause <= 0.0 and may_attack:
		var choice: int = pick() if aim > 0.8 else -1
		if choice >= 0:
			_begin(choice)
			return EV_WINDUP
		if _keep_off <= 0.0:
			_pressing = PRESS_SEC
			_enter(State.CHASE)
			return 0
	if distance < maxf(_keep_off, _prefer * 0.62):
		_wish(Go.BACK, _strafe * 1.1)
	else:
		_wish(Go.STRAFE, _strafe)
	return 0


func _attacking() -> int:
	match part:
		Part.WINDUP:
			_wish(Go.FORWARD if is_lunging() else Go.STAY, move.lunge)
			if clock >= windup_time():
				part = Part.ACTIVE
				clock = 0.0
				return EV_STRIKE
		Part.ACTIVE:
			_wish(Go.FORWARD, move.lunge)
			if clock >= move.active:
				part = Part.RECOVERY
				clock = 0.0
				_chain = false
				if move.next_index >= 0:
					var after: EnemyMove = _moves[move.next_index]
					_chain = target_up and distance <= after.reach * 1.5 and _rng.randf() < 0.45 + _aggression * 0.45
				return EV_RECOVER
		Part.RECOVERY:
			_wish(Go.STAY, 0.0)
			if clock >= recovery_time():
				if _chain:
					_begin(move.next_index)
					return EV_WINDUP
				_pause = lerpf(1.7, 0.3, _aggression) * _rng.randf_range(0.7, 1.4) / _tempo
				_enter(State.CIRCLE)
	return 0


func _begin(index: int) -> void:
	_enter(State.ATTACK)
	move = _moves[index]
	part = Part.WINDUP
	_chain = false
	_cooldowns[index] = move.cooldown
	_wish(Go.STAY, 0.0)


func _notices() -> bool:
	return target_up and sees


func _lost() -> bool:
	return not target_up or _unseen > LOSE_SEC or from_home > _leash


func _give_up() -> int:
	_enter(State.RETURN)
	return EV_LOST


func _enter(next: State) -> void:
	state = next
	clock = 0.0
	part = Part.NONE
	if next != State.ATTACK:
		move = null


func _wish(way: Go, pace: float) -> void:
	go = way
	speed = pace
