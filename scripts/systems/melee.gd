extends Node3D
class_name Melee
## The player's attack system, a child of the player body. IDLE -> WINDUP -> ACTIVE -> RECOVERY -> IDLE.
## Weapon multipliers come from WeaponTable (data/weapons.json). The hit test is the pure static in_arc().

signal swing_started(heavy: bool)
signal hit_landed(target: Node, amount: float)
signal swing_finished()
## The held weapon changed (PlayerWeapons shows it); UNARMED when the hands empty.
signal weapon_changed(item_id: StringName)

enum State { IDLE, WINDUP, ACTIVE, RECOVERY }

const UNARMED := WeaponTable.UNARMED
const TARGET_MASK := 24  # physics layers 4 (enemy) | 5 (animal)
const MAX_TARGETS := 16
const HIT_HEIGHT := 0.9
const MIN_REACH := 0.5
const HEAVY_STAGGER := 1.8
const LEVEL := 1.2
# float32 Vector3 maths vs 64-bit GDScript floats: a target placed exactly at the reach or arc boundary
# lands a hair outside without this slack, so boundaries are inclusive within EPSILON.
const EPSILON := 0.0001

@export_group("Damage")
@export var light_damage: float = 18.0
@export var heavy_damage: float = 34.0
@export_group("Stamina")
@export var light_stamina: float = 14.0
@export var heavy_stamina: float = 26.0
@export_group("Timing")
@export var light_windup: float = 0.14
@export var heavy_windup: float = 0.34
@export var active_time: float = 0.12
@export var light_recovery: float = 0.26
@export var heavy_recovery: float = 0.52
@export_group("Hit volume")
@export var reach: float = 2.2
@export var arc_degrees: float = 110.0

## PlayerGear, when the player has one: rings and resin change a blow (I-ITEMS). Null changes nothing.
var gear: Node = null
## Which way the blow under way is meant (PlayerController): the body is still turning when it falls. Zero reads the body.
var aim: Vector3 = Vector3.ZERO
## W23-E, in the saddle: the horse under the rider, which no blow of theirs falls on, and how far under the rider's
## feet the blow is measured from (the rider sits half a metre over the ground a foe stands on). Only light blows.
var mount: Node = null
var mounted_drop: float = 0.0
var _state: State = State.IDLE
var _heavy: bool = false
var _time_left: float = 0.0
var _equipped: StringName = UNARMED
var _weapons: Dictionary = {}
# One swing hits each body at most once, however many frames or query results overlap it.
var _hit_this_swing: Array[Node] = []
var _game: Node
var _state_playing: int = -1
var _inventory: Node
var _stamina: Stamina
var _body: Node3D
var _query: PhysicsShapeQueryParameters3D
var _query_shape: SphereShape3D


func _ready() -> void:
	if _weapons.is_empty():
		_weapons = WeaponTable.load_from()
	if _body == null:
		var player: PlayerController = get_parent() as PlayerController
		_inject(
			get_node_or_null(^"/root/Game"),
			get_node_or_null(^"/root/Inventory"),
			player.get_stamina() if player != null else null,
			player,
		)
	_query_shape = SphereShape3D.new()
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _query_shape
	_query.collision_mask = TARGET_MASK
	_query.collide_with_areas = false
	_query.collide_with_bodies = true


# Same idiom as PlayerController._inject: tests hand in fakes before any autoload exists.
func _inject(game: Node, inventory: Node, stamina: Stamina, body: Node3D) -> void:
	_game = game
	_inventory = inventory
	_stamina = stamina
	_body = body
	if _game != null:
		_state_playing = _game.State.PLAYING
	if _weapons.is_empty():
		_weapons = WeaponTable.DEFAULTS.duplicate(true)


func _physics_process(delta: float) -> void:
	if _state == State.IDLE and _is_playing():
		if Input.is_action_just_pressed(&"attack_heavy"):
			try_attack(true)
		elif Input.is_action_just_pressed(&"attack_light"):
			try_attack(false)
	step(delta)


# No combo buffering and no input queue: a press outside IDLE is dropped on purpose, so every swing is a
# commitment the player chose while able to choose (the Souls feel). Stamina is paid up front for the same reason.
func try_attack(heavy: bool) -> bool:
	if not can_attack() or (heavy and mount != null):
		return false
	if _stamina == null or not _stamina.spend(stamina_cost(heavy)):
		return false
	_heavy = heavy
	_hit_this_swing.clear()
	_enter(State.WINDUP)
	swing_started.emit(heavy)
	return true


func can_attack() -> bool:
	return _state == State.IDLE and _is_playing() and not _body_is_dodging() and not _body_is_swimming() and not (gear != null and gear.is_guarding())


func step(delta: float) -> void:
	if _state == State.IDLE:
		return
	_time_left -= delta
	if _time_left > 0.0:
		return
	match _state:
		State.WINDUP:
			_enter(State.ACTIVE)
		State.ACTIVE:
			_enter(State.RECOVERY)
		State.RECOVERY:
			_state = State.IDLE
			aim = Vector3.ZERO
			swing_finished.emit()


func equip(item_id: StringName) -> bool:
	if item_id == UNARMED:
		unequip()
		return true
	if not _weapons.has(item_id):
		return false
	if _inventory == null or not _inventory.has(item_id):
		return false
	_set_equipped(item_id)
	return true


func unequip() -> void:
	_set_equipped(UNARMED)


func equipped() -> StringName:
	return _equipped


func state_name() -> String:
	return str(State.keys()[_state])


func is_heavy_swing() -> bool:
	return _heavy


func damage_for(heavy: bool) -> float:
	return (heavy_damage if heavy else light_damage) * weapon_stat(&"damage_multiplier", 1.0)


func stamina_cost(heavy: bool) -> float:
	return (heavy_stamina if heavy else light_stamina) * weapon_stat(&"stamina_multiplier", 1.0)


func current_damage() -> float:
	var amount: float = damage_for(_heavy)
	if gear != null:
		amount = (amount + gear.bonus_damage()) * gear.damage_factor()
	return amount


## How fast this weapon goes through its swing: 1 is the sword. The hit window itself never changes length.
func swing_speed() -> float:
	return maxf(weapon_stat(&"speed_multiplier", 1.0) * (gear.swing_factor() if gear != null else 1.0), 0.1)


func windup_time(heavy: bool) -> float:
	return (heavy_windup if heavy else light_windup) / swing_speed()


func recovery_time(heavy: bool) -> float:
	return (heavy_recovery if heavy else light_recovery) / swing_speed()


## Seconds a creature is knocked out of what it was doing; a heavy blow holds it longer.
func stagger_time(heavy: bool) -> float:
	return weapon_stat(&"stagger", 0.0) * (HEAVY_STAGGER if heavy else 1.0)


func effective_reach() -> float:
	return maxf(reach + weapon_stat(&"reach_bonus", 0.0), MIN_REACH)


func weapon_name() -> String:
	return str(_weapon_entry().get("name", String(_equipped)))


func weapon_stat(key: StringName, fallback: float) -> float:
	return float(_weapon_entry().get(key, fallback))


func facing() -> Vector3:
	if _body == null:
		return -global_basis.z
	return -(_body.global_basis.z if _body.is_inside_tree() else _body.basis.z)


# Runs the arc test against candidate bodies and damages each new Damageable once. Public so tests can
# feed fakes; the live path collects candidates with a physics query in _sweep.
func apply_hits(candidates: Array, attacker_pos: Vector3, facing_dir: Vector3) -> int:
	var hits: int = 0
	var swing_reach: float = effective_reach()
	for candidate: Variant in candidates:
		var target: Damageable = candidate as Damageable
		if target == null or target.is_dead() or _hit_this_swing.has(target) or target == mount:
			continue
		var spot: Vector3 = _position_of(target)
		# uphill or down a step is no farther away: an arm reaches from the shoulder, not from the feet
		if absf(spot.y - attacker_pos.y) < LEVEL:
			spot.y = attacker_pos.y
		if not in_arc(attacker_pos, facing_dir, spot, swing_reach + target.girth, arc_degrees):
			continue
		_hit_this_swing.append(target)
		var amount: float = target.take_damage(current_damage(), _body)
		hits += 1
		if target.has_method(&"stagger"):
			target.call(&"stagger", stagger_time(_heavy))
		hit_landed.emit(target, amount)
	return hits


# Pure hit test: within reach (inclusive) and within arc_degrees total (half each side of facing, inclusive).
# Standing inside the target counts as a hit; a zero facing cannot aim and misses everything else.
static func in_arc(attacker_pos: Vector3, facing_dir: Vector3, target_pos: Vector3, reach_m: float, arc: float) -> bool:
	if reach_m < 0.0:
		return false
	var to_target: Vector3 = target_pos - attacker_pos
	var distance: float = to_target.length()
	if distance > reach_m + EPSILON:
		return false
	if distance <= EPSILON:
		return true
	if facing_dir.length_squared() <= EPSILON:
		return false
	var cos_half: float = cos(deg_to_rad(clampf(arc, 0.0, 360.0) * 0.5))
	var alignment: float = facing_dir.normalized().dot(to_target / distance)
	return alignment >= cos_half - EPSILON


func _set_equipped(item_id: StringName) -> void:
	if item_id == _equipped:
		return
	_equipped = item_id
	weapon_changed.emit(item_id)


func _enter(state: State) -> void:
	_state = state
	match state:
		State.WINDUP:
			_time_left = windup_time(_heavy)
		State.ACTIVE:
			_time_left = active_time
			_sweep()
		State.RECOVERY:
			_time_left = recovery_time(_heavy)


# Targets are gathered once per swing, on entering ACTIVE, never per frame: ACTIVE is a window for feel and
# animation, not a repeated hit scan.
func _sweep() -> void:
	if _body == null or not is_inside_tree() or not _is_playing():
		return
	apply_hits(bodies_within(effective_reach()), _body.global_position - Vector3.UP * mounted_drop, aim if aim.length_squared() > EPSILON else facing())


## Everything alive or solid that a blow could meet within `radius` metres of the body.
func bodies_within(radius: float) -> Array:
	var found: Array = []
	if _body == null or not is_inside_tree() or _query == null:
		return found
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return found
	_query_shape.radius = radius
	_query.transform = Transform3D(Basis.IDENTITY, _body.global_position + Vector3.UP * (HIT_HEIGHT - mounted_drop))
	for result: Dictionary in space.intersect_shape(_query, MAX_TARGETS):
		found.append(result["collider"])
	return found


func _is_playing() -> bool:
	return _game != null and _game.state == _state_playing


func _body_is_dodging() -> bool:
	return _body != null and _body.get(&"is_dodging") == true


func _body_is_swimming() -> bool:
	return _body != null and _body.has_method(&"is_swimming") and _body.call(&"is_swimming") == true


func _weapon_entry() -> Dictionary:
	return _weapons.get(_equipped, _weapons.get(UNARMED, {}))


# Fakes in unit tests never enter a tree, where global_position is an error.
static func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position
