extends CharacterBody3D
class_name PlayerController
## Souls-like locomotion: camera-relative walk/sprint, dodge roll, jump, gravity, fall tracking, plus the player's
## Health and the Melee child. Hard landings deal scaled damage; a lethal one or empty health asks Game to kill.
## The player does not extend Damageable (no multiple inheritance) but offers the same take_damage shape.
##
## W22-D adds the water verbs and the boat. Every physics frame the body asks the level's Water how high the
## water stands over it and PlayerSwim turns that into a band: wading slows the walk, swimming holds the body
## at the surface under buoyancy instead of gravity and drains stamina, and a swimmer with no stamina left is
## drowning -- damage a second until the floor takes them back. Aboard a Boat the body is pinned to the seat
## and the move input steers the hull; E steps off onto the nearest shore the boat can find.

signal took_fall_damage(drop: float)
signal landed(drop: float)
signal jumped()
signal dodged()
signal health_changed(fraction: float)
signal damaged(amount: float, from: Node)
## PlayerSwim.Band, on every change: walk, wade or swim.
signal water_state_changed(band: int)
signal drowning_changed(drowning: bool)
signal boarded(boat: Node)
signal disembarked()

## Frames between looks for a Water node when the level has none yet (or none at all).
const WATER_RETRY_FRAMES := 60
const Climb := preload("res://scripts/systems/player_climb.gd")
const PlayerGear := preload("res://scripts/systems/player_gear.gd")

@export_group("Movement")
@export var walk_speed: float = 4.2
@export var sprint_speed: float = 7.0
@export var acceleration: float = 12.0
@export var friction: float = 16.0
@export var rotation_speed: float = 10.0
## A swing is a commitment: the share of the walking pace left while one is under way, and how fast the body
## turns to face whoever it is meant for.
@export var swing_pace: float = 0.35
@export var swing_turn: float = 22.0
## The step into a blow: as far as it takes to reach the target, never faster than this, or this far with nobody there.
@export var lunge_speed_max: float = 5.0
@export var lunge_free: float = 0.35
@export var lunge_most: float = 1.8
@export_group("Gravity")
@export var gravity: float = 22.0
@export var terminal_velocity: float = 55.0
@export_group("Dodge")
@export var dodge_speed: float = 9.5
@export var dodge_duration: float = 0.45
@export var dodge_cost: float = 25.0
@export var dodge_invulnerable_fraction: float = 0.6
@export_group("Jump")
## Apex above the take-off point. The launch speed is derived from it and `gravity` (v = sqrt(2 g h)), so
## retuning gravity keeps the height. 1.1 m hops onto a 0.9 m block at walk speed and never onto a 2 m ledge.
@export var jump_height: float = 1.1
@export var jump_cost: float = 12.0
## Grace after walking off an edge in which a press still jumps.
@export var coyote_time: float = 0.12
## How long a press made just before landing waits for the floor.
@export var jump_buffer_time: float = 0.12
## Fraction of the ground acceleration and friction that applies in the air: enough to adjust a hop, not steer it.
@export var air_control: float = 0.3
@export_group("Stamina")
## Off switch for the whole stamina economy (see Stamina.unlimited). On since the owner asked for it:
## running, jumping, dodging and swinging cost nothing and the gauge sits full. Swimming is the one
## exception (W22-D): the sea is meant to be a risk, so the gauge drains while swimming even with this on,
## and fills back the moment the swimmer has a floor again.
@export var unlimited_stamina: bool = true
@export var stamina_max: float = 100.0
@export var stamina_regen_per_sec: float = 30.0
@export var stamina_regen_delay_sec: float = 0.6
@export var sprint_drain_per_sec: float = 18.0
@export_group("Health")
@export var max_health: float = 100.0
@export_group("Falling")
@export var fall_damage_height: float = 8.0
@export var killing_fall_height: float = 16.0
@export var fall_damage_per_metre: float = 12.0
@export_group("Steps")
@export var step_up_enabled: bool = true
@export var max_step_height: float = 0.4
@export var step_probe_distance: float = 0.3
@export_group("Water")
@export_file("*.json") var swim_tuning_path: String = PlayerSwim.PATH

## Metres between the two bodies at which a lunge has gone far enough.
const LUNGE_STOP := 1.35
## Metres kept between the middle of the player and the middle of a creature of a man's size.
const BODY_ROOM := 1.05

var is_invulnerable: bool = false
var is_dodging: bool = false

@onready var _rig: CameraRig = %CameraRig
@onready var _melee: Melee = get_node_or_null(^"Melee") as Melee
@onready var _detector: InteractionDetector = get_node_or_null(^"InteractionDetector") as InteractionDetector

var _stamina: Stamina = Stamina.new()
var _health: Health = Health.new()
## What is worn, drunk and held in the left hand (I-ITEMS); null in tests that build a bare player.
var _gear: PlayerGear = null
var _lock: PlayerLock = null
var _fall: PlayerFallTracker = PlayerFallTracker.new()
var _dodge: PlayerDodge = PlayerDodge.new()
var _jump: PlayerJump = PlayerJump.new()
var _swim: PlayerSwim = PlayerSwim.new()
var _climb: Climb = Climb.new()
var _water: Water = null
var _water_wait: int = 0
var _boat: Node3D = null
# True from board() to the step off. Kept beside _boat because a freed hull compares equal to null, so
# _boat alone cannot tell "never aboard" from "the hull was freed under me" (S0-R).
var _aboard: bool = false
var _game: Node
var _inventory: Node
var _state_playing: int = -1
var _sprinting: bool = false
var _wish_dir: Vector3 = Vector3.ZERO
var _swing_yaw: float = 0.0
var _meant: Node3D = null
var _lunge: Vector3 = Vector3.ZERO
var _lunge_left: float = 0.0
var _reported_band: int = PlayerSwim.Band.WALK


func _ready() -> void:
	_swim.apply(PlayerSwim.load_tuning(swim_tuning_path, PlayerSwim.DEFAULTS, "PlayerSwim"))
	_sync_stamina_tuning()
	_stamina.reset()
	_health.set_max(max_health, false)
	_health.reset()
	_gear = get_node_or_null(^"Gear") as PlayerGear
	_lock = get_node_or_null(^"Lock") as PlayerLock
	if _melee != null:
		_melee.swing_started.connect(_on_swing_started)
	if _game == null:
		_inject(get_node_or_null(^"/root/Game"), get_node_or_null(^"/root/Inventory"))
	_auto_equip()
	_bring_life.call_deferred()


# W23-E: the horses and the beasts of the level are directors of their own, and the level's scene is not theirs to
# edit, so the player brings them in: only into a real level (one with a Terrain), and only when it has none yet.
func _bring_life() -> void:
	var level: Node = get_parent()
	if level == null or not is_inside_tree() or level.get_node_or_null(^"Terrain") == null:
		return
	for pair: Array in [["Horses", "res://scripts/systems/horses.gd"], ["Beasts", "res://scripts/systems/beasts.gd"]]:
		if level.get_node_or_null(NodePath(pair[0])) == null and ResourceLoader.exists(pair[1]):
			var life := Node3D.new()
			life.name = pair[0]
			life.set_script(load(pair[1]))
			level.add_child(life)


# The Game autoload is looked up by path instead of the `Game` global so tests can hand in an instance
# before autoloads exist (same idiom as Game._inject for SaveGame).
func _inject(game: Node, inventory: Node = null) -> void:
	_game = game
	if inventory != null and inventory != _inventory:
		_inventory = inventory
		if not _inventory.is_connected(&"item_added", _on_item_added):
			_inventory.connect(&"item_added", _on_item_added)
	if _game == null:
		return
	_state_playing = _game.State.PLAYING
	if not _game.is_connected(&"respawned", _on_respawned):
		_game.connect(&"respawned", _on_respawned)


## The Water the depth is read from. Found by group when not set, so a level needs no wiring.
func set_water(water: Water) -> void:
	_water = water


func _physics_process(delta: float) -> void:
	_check_boat()
	if _boat != null:
		_update_mounted(delta)
		return
	if _climb.active:
		_climb.drive(self, delta)
		return
	var playing: bool = _is_playing()
	_update_water(_water_depth(), is_on_floor(), delta, playing)
	var launch: bool = false
	if playing:
		if InputMap.has_action(&"whistle") and Input.is_action_just_pressed(&"whistle"):
			whistle()
		_sync_stamina_tuning()
		_stamina.tick(delta)
		if is_dodging:
			_update_dodge(delta)
		elif _swim.swimming():
			_update_swimming(delta)
		else:
			launch = _update_locomotion(delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		_sprinting = false
		_wish_dir = Vector3.ZERO
	# Buoyancy replaces gravity for a swimmer. Otherwise the launch replaces the floor's zeroing for one
	# frame; move_and_slide skips its floor snap for a body moving up, so the take-off is not pulled back down.
	if _swim.swimming():
		velocity.y = _swim.float_speed_for(velocity.y, global_position.y, delta)
	elif launch:
		velocity.y = jump_velocity()
	elif is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y = maxf(velocity.y - gravity * delta, -terminal_velocity)
	if playing and not is_dodging:
		_keep_apart()
	move_and_slide()
	if playing and step_up_enabled:
		if _swim.swimming():
			PlayerStepUp.try_climb_out(self, _wish_dir, _swim.climb_out_height, max_step_height, step_probe_distance)
		else:
			_try_step_up()
	_update_fall_tracking(is_on_floor(), global_position.y)
	if playing:
		_face_velocity(delta)
	if _rig != null:
		_rig.pitch_ceiling_deg = _swim.swim_pitch_max_deg if _swim.swimming() else INF
	if _game != null:
		_game.player_position = global_position


func stamina_fraction() -> float:
	return _stamina.fraction()


func health_fraction() -> float:
	return _health.fraction()


func get_stamina() -> Stamina:
	return _stamina


func get_health() -> Health:
	return _health


func get_melee() -> Melee:
	return _melee


func get_gear() -> PlayerGear:
	return _gear


## Behind a raised shield (I-ITEMS).
func is_guarding() -> bool:
	return _gear != null and _gear.is_guarding()


## How well creatures notice this player; Creature multiplies its sight by it.
func noise_factor() -> float:
	return _gear.noise_factor() if _gear != null else 1.0


## Returns the health actually restored.
func heal(amount: float) -> float:
	if _health.is_dead():
		return 0.0
	var restored: float = _health.heal(amount)
	if restored > 0.0:
		health_changed.emit(_health.fraction())
	return restored


## A ring can raise the pool; the share of it that is full stays what it was.
func set_max_health(value: float) -> void:
	if value <= 0.0 or is_equal_approx(value, _health.max_value):
		return
	max_health = value
	_health.set_max(value, true)
	health_changed.emit(_health.fraction())


func get_swim() -> PlayerSwim:
	return _swim


## The ladder state (S2-A); `active` while on one.
func get_lock() -> PlayerLock:
	return _lock


func is_locked() -> bool:
	return _lock != null and _lock.locked() and is_instance_valid(_lock.target)


## True while the body keeps to the enemy it has its eye on whichever way it walks: not in a sprint, a roll or water.
func is_facing_foe() -> bool:
	return is_locked() and not _sprinting and not is_dodging and not _swim.swimming()


func get_climb() -> Climb:
	return _climb


## PlayerSwim.Band this frame.
func water_band() -> int:
	return _swim.band


func is_swimming() -> bool:
	return _swim.swimming()


func is_drowning() -> bool:
	return _swim.drowning


## Held up by something that is not a floor: the water, or a boat's seat.
func is_afloat() -> bool:
	return _boat != null or _swim.swimming()


func is_aboard() -> bool:
	return _boat != null


func current_boat() -> Node3D:
	return _boat


## In the saddle of a horse (anything boarded that has a `saddle`), not in a boat.
func is_riding() -> bool:
	return _boat != null and _boat.has_method(&"saddle")


## Calls the player's own horse (W23-E). False when there is none to call.
func whistle() -> bool:
	var stables: Node = get_tree().get_first_node_in_group(&"horses") if is_inside_tree() else null
	return stables != null and bool(stables.call(&"whistle", self))


# Dodge i-frames and any non-PLAYING state (dead, paused, menu) swallow damage outright.
func take_damage(amount: float, from: Node) -> float:
	if is_invulnerable or not _is_playing():
		return 0.0
	if _gear != null:
		amount = _gear.incoming(amount, from)
	var applied: float = _health.damage(amount)
	if applied <= 0.0:
		return 0.0
	damaged.emit(applied, from)
	health_changed.emit(_health.fraction())
	if _health.is_dead():
		_game.kill_player()
	elif is_riding() and thrown_by(applied, _health.fraction(), max_health):
		disembark()
	return applied


## A rider keeps the saddle through a scratch; a heavy blow, or any blow when badly hurt, puts them on the ground.
static func thrown_by(blow: float, health_left: float, health_max: float) -> bool:
	return health_left < 0.3 or blow >= health_max * 0.25


func is_sprinting() -> bool:
	return _sprinting


func jump_velocity() -> float:
	return PlayerJump.launch_speed(gravity, jump_height)


func get_camera_rig() -> Node3D:
	return _rig


func _is_playing() -> bool:
	return _game != null and _game.state == _state_playing


func _sync_stamina_tuning() -> void:
	_stamina.unlimited = unlimited_stamina and not _swim.swimming()
	_stamina.max_value = stamina_max
	_stamina.regen_per_sec = stamina_regen_per_sec
	_stamina.regen_delay_sec = stamina_regen_delay_sec


# Water over the feet this frame, -INF when there is none; also leaves the surface height on _swim.
func _water_depth() -> float:
	if _water == null or not is_instance_valid(_water):
		_water_wait -= 1
		if _water_wait > 0:
			return -INF
		_water_wait = WATER_RETRY_FRAMES
		_water = Water.find(self)
		if _water == null:
			return -INF
	var at: Vector3 = global_position
	_swim.surface = _water.surface_over(at.x, at.y, at.z)
	return -INF if _swim.surface == -INF else _swim.surface - at.y


# The water rule, once per frame and before the stamina ticks: pick the band, cap the plunge on the frame a
# body starts to swim (and forget the fall it arrived by), then charge the swim -- a drain while there is
# stamina, drowning damage once there is none. `spend(0)` holds the regen delay so a swimmer never
# recovers in the water; the moment the floor takes them, the ordinary delay-then-regen rule is back.
func _update_water(depth: float, on_floor: bool, delta: float, playing: bool) -> void:
	var was_drowning: bool = _swim.drowning
	if _swim.update(depth, on_floor):
		velocity.y = maxf(velocity.y, -_swim.plunge_speed)
		_fall.reset()
		_jump.reset()
	if _swim.band != _reported_band:
		_reported_band = _swim.band
		water_state_changed.emit(_reported_band)
	if _swim.swimming() and playing:
		_stamina.unlimited = false
		if _stamina.drain(_swim.stamina_drain_per_sec * _gear_stat("swim_drain"), delta):
			_swim.drowning = false
		else:
			_swim.drowning = true
			take_damage(_swim.drown_damage_per_sec * delta, self)
		_stamina.spend(0.0)
	if _swim.drowning != was_drowning:
		drowning_changed.emit(_swim.drowning)


# Returns true on the frame a jump launches; _physics_process applies the vertical speed.
func _update_locomotion(delta: float) -> bool:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var yaw: float = _rig.get_yaw() if _rig != null else 0.0
	var wish_dir: Vector3 = PlayerMotion.wish_direction(input, yaw)
	var has_input: bool = PlayerMotion.has_input(wish_dir)
	var grounded: bool = is_on_floor()
	if Input.is_action_just_pressed(&"dodge") and grounded and _stamina.spend(dodge_cost):
		_start_dodge(wish_dir.normalized() if has_input else -global_basis.z)
		return false
	# A jump needs a floor (or its coyote grace), no swing in progress (a press mid-swing is dropped, as Melee
	# drops presses outside IDLE) and the stamina, paid up front and refused outright when short, like a dodge.
	_jump.update(grounded, Input.is_action_just_pressed(&"jump"), delta, coyote_time, jump_buffer_time)
	var launch: bool = _jump.take() and _swing_idle() and _stamina.spend(jump_cost)
	# Wading is its own pace: slower than a walk, no sprint, and it costs nothing (the band's rule).
	var wading: bool = _swim.in_water()
	_sprinting = has_input and not wading and Input.is_action_pressed(&"sprint") and _stamina.drain(sprint_drain_per_sec, delta)
	_wish_dir = wish_dir
	var swinging: bool = not _swing_idle()
	if is_guarding() or swinging:
		_sprinting = false
	var target_speed: float = _swim.speed() if wading else (sprint_speed if _sprinting else walk_speed)
	if _gear != null:
		target_speed *= _gear.pace()
	if swinging:
		target_speed *= swing_pace
	var control: float = 1.0 if grounded else air_control
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	horizontal = PlayerMotion.steer(horizontal, wish_dir, target_speed, acceleration * control, friction * control, delta)
	if _lunge_left > 0.0:
		_lunge_left -= delta
		horizontal = _lunge
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if launch:
		jumped.emit()
	return launch


# Swimming: camera-relative like the walk, at the swim pace (or the exhausted crawl once drowning), through
# water's own slow acceleration and drag. No dodge and no jump: neither has a floor to push from.
func _update_swimming(delta: float) -> void:
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var yaw: float = _rig.get_yaw() if _rig != null else 0.0
	var wish_dir: Vector3 = PlayerMotion.wish_direction(input, yaw)
	_wish_dir = wish_dir
	_sprinting = false
	_jump.update(false, false, delta, coyote_time, jump_buffer_time)
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	horizontal = PlayerMotion.steer(horizontal, wish_dir, _swim.speed() * _gear_stat("swim_speed"), _swim.swim_acceleration, _swim.swim_friction, delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _swing_idle() -> bool:
	return _melee == null or _melee.state_name() == "IDLE"


func _start_dodge(direction: Vector3) -> void:
	_dodge.start(direction, dodge_duration)
	_lunge_left = 0.0
	_jump.reset()
	is_dodging = true
	is_invulnerable = true
	_sprinting = false
	dodged.emit()


func _update_dodge(delta: float) -> void:
	_wish_dir = _dodge.direction
	is_invulnerable = _dodge.tick(delta, dodge_duration, dodge_invulnerable_fraction)
	velocity.x = _dodge.direction.x * dodge_speed
	velocity.z = _dodge.direction.z * dodge_speed
	if not _dodge.active():
		is_dodging = false
		is_invulnerable = false


func _try_step_up() -> void:
	PlayerStepUp.try_step_up(self, _wish_dir, max_step_height, step_probe_distance)


# Two bodies are not one: nobody is walked into, and whoever leans on the player shoves them back a little. The
# creatures are no part of the player's collision mask, so a crowd can never wedge them against a wall.
func _keep_apart() -> void:
	if _melee == null:
		return
	for body: Variant in _melee.bodies_within(BODY_ROOM + 0.6):
		var other: Damageable = body as Damageable
		if other == null or other.is_dead():
			continue
		velocity = PlayerMotion.apart(velocity, global_position - other.global_position, BODY_ROOM + other.girth)


# A swing has been let go: the body turns to whoever it is meant for, or where the player is pushing.
func _on_swing_started(heavy: bool) -> void:
	var look: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _rig.get_yaw()) if _rig != null else -global_basis.z
	if is_riding():
		_aim_from_saddle(look)
		return
	var way: Vector3 = _wish_dir if PlayerMotion.has_input(_wish_dir) else look
	var foe: Node3D = PlayerAim.meant(global_position, _wish_dir, look, _melee.effective_reach(), _melee.bodies_within(_melee.effective_reach() + PlayerAim.SPARE + 1.0))
	if is_locked():
		foe = _lock.target
	if foe != null:
		way = foe.global_position - global_position
	_meant = foe
	_melee.aim = Vector3(way.x, 0.0, way.z)
	_swing_yaw = PlayerMotion.facing_yaw(way)
	_lunge_left = _melee.windup_time(heavy) + _melee.active_time
	var stand_off: float = LUNGE_STOP + ((foe as Damageable).girth if foe != null else 0.0)
	var gap: float = minf(Vector2(way.x, way.z).length() - stand_off, lunge_most) if foe != null else lunge_free
	_lunge = Vector3(way.x, 0.0, way.z).normalized() * clampf(gap / _lunge_left, 0.0, lunge_speed_max)


# From horseback a blow goes to one side: at whoever is in reach there, else to the side the rider looks.
func _aim_from_saddle(look: Vector3) -> void:
	var right: Vector3 = global_basis.x
	var side: Vector3 = right if look.dot(right) >= 0.0 else -right
	var foe: Node3D = PlayerAim.pick(global_position, look, _melee.effective_reach(), _melee.bodies_within(_melee.effective_reach() + PlayerAim.SPARE), 120.0)
	if foe != null:
		side = foe.global_position - global_position
	_meant = foe
	_lunge_left = 0.0
	_melee.aim = Vector3(side.x, 0.0, side.z)


func _face_velocity(delta: float) -> void:
	if not _swing_idle():
		_follow_meant()
		rotation.y = lerp_angle(rotation.y, _swing_yaw, minf(swing_turn * delta, 1.0))
		return
	if is_facing_foe():
		var to: Vector3 = _lock.target.global_position - global_position
		rotation.y = PlayerMotion.turn_toward(rotation.y, Vector3(to.x, 0.0, to.z), rotation_speed, delta)
		return
	# only a body that is going somewhere turns: one shoved back by an enemy keeps its eyes on them
	if PlayerMotion.has_input(_wish_dir):
		rotation.y = PlayerMotion.turn_toward(rotation.y, Vector3(velocity.x, 0.0, velocity.z), rotation_speed, delta)


# Until the blow falls it follows whoever it is for: they are on the move too.
func _follow_meant() -> void:
	if _melee.state_name() != "WINDUP" or _meant == null or not is_instance_valid(_meant) or not _meant.is_inside_tree():
		return
	var way: Vector3 = _meant.global_position - global_position
	_melee.aim = Vector3(way.x, 0.0, way.z)
	_swing_yaw = PlayerMotion.facing_yaw(way)


# The tracker measures from the arc's highest point, so a jump on the flat lands as a drop of its own apex
# (far under fall_damage_height) and a jump off a ledge as the ledge plus the apex. A swimmer has no
# landing: the water took the fall (the tracker was reset the frame the swim began). A landing in the
# shallows is cushioned by the water over the feet (PlayerSwim.cushioned_drop); dry ground forgives nothing.
func _update_fall_tracking(on_floor: bool, y: float) -> void:
	if _swim.swimming():
		_fall.reset()
		return
	var drop: float = _fall.update(on_floor, y)
	if drop <= PlayerFallTracker.NO_LANDING:
		return
	drop = PlayerSwim.cushioned_drop(drop, _swim.depth, _swim.fall_cushion_per_metre)
	landed.emit(drop)
	if drop <= fall_damage_height:
		return
	took_fall_damage.emit(drop)
	if drop > killing_fall_height:
		if _game != null:
			_game.kill_player()
		return
	take_damage(fall_damage_for(drop), null)


func fall_damage_for(drop: float) -> float:
	return PlayerFallTracker.damage_for(drop, fall_damage_height, fall_damage_per_metre) * _gear_stat("fall_damage")


# A factor from worn gear; 1 with nothing worn or no gear node.
func _gear_stat(key: String) -> float:
	return _gear.stat(key) if _gear != null else 1.0


## Step aboard: the boat calls this from its mount. Refused mid-roll, dead, paused or already aboard. Aboard,
## the body is pinned to the seat each frame and the move input steers the hull (see _update_mounted).
func board(boat: Node3D) -> bool:
	if boat == null or _boat != null or is_dodging or _climb.active or not _is_playing():
		return false
	_boat = boat
	_aboard = true
	velocity = Vector3.ZERO
	_sprinting = false
	_wish_dir = Vector3.ZERO
	is_invulnerable = false
	_fall.reset()
	_jump.reset()
	_swim.reset()
	if _reported_band != PlayerSwim.Band.WALK:
		_reported_band = PlayerSwim.Band.WALK
		water_state_changed.emit(_reported_band)
	_seat_melee(true)
	boarded.emit(boat)
	return true


## Step off onto the landing the boat picks (a shore within reach, or the water alongside when there is
## none). The body is a free body again from this frame: velocity cleared, no fall remembered.
func disembark() -> bool:
	if _boat == null:
		return false
	var landing: Vector3 = _boat.leave() if _boat.has_method(&"leave") else global_position
	_unboard(landing)
	return true


## The hull can vanish under its rider: a moored skiff is a prop of its site, and Settlements frees a site
## with everything on it once the player is far enough from it (S0-R). Pinning to a freed hull is a dead
## reference; so the rider is put overboard where they are, as a free body -- over water that is a fall of
## a hand's breadth and then a swim, which is a state the game already knows how to get them out of.
## Returns true on the frame that happens. "Gone" is freed, queued to be freed, or out of the tree while
## the rider is still in it.
func _check_boat() -> bool:
	if not _aboard:
		return false
	if is_instance_valid(_boat) and not _boat.is_queued_for_deletion() 			and (_boat.is_inside_tree() or not is_inside_tree()):
		return false
	_unboard(global_position if is_inside_tree() else position)
	return true


func _unboard(landing: Vector3) -> void:
	_boat = null
	_aboard = false
	_seat_melee(false)
	_teleport(landing)
	velocity = Vector3.ZERO
	_wish_dir = Vector3.ZERO
	_fall.reset()
	_jump.reset()
	disembarked.emit()


# From a saddle a blow falls from the height of the horse's back and never on the horse; the camera stands back.
func _seat_melee(up: bool) -> void:
	var riding: bool = up and is_riding()
	if _melee != null:
		_melee.mount = _boat if riding else null
		_melee.mounted_drop = 0.55 if riding else 0.0
	if _rig != null:
		_rig.riding = riding


# Aboard: steer the hull with the move input (the boat moves itself inside drive, so the pin below sees this
# frame's seat), step off on E when nothing else wants the press, and sit at the seat with no motion of our
# own. Stamina regenerates aboard: the boat is the rest between swims.
func _update_mounted(delta: float) -> void:
	var playing: bool = _is_playing()
	if playing:
		_sync_stamina_tuning()
		_stamina.tick(delta)
		var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		var yaw: float = _rig.get_yaw() if _rig != null else 0.0
		if _boat.has_method(&"rein"):
			_boat.rein(Input.is_action_pressed(&"sprint"), Input.is_action_just_pressed(&"jump"), Input.is_action_pressed(&"guard"))
		if _boat.has_method(&"drive"):
			_boat.drive(PlayerMotion.wish_direction(input, yaw), delta)
		if Input.is_action_just_pressed(&"interact") and (_detector == null or _detector.current_target() == null):
			disembark()
	if _boat != null:
		velocity = Vector3.ZERO
		_wish_dir = Vector3.ZERO
		_sprinting = false
		if _boat.has_method(&"seat_position"):
			global_position = _boat.seat_position()
		# The hull's WORLD yaw: its own rotation.y is relative to its site (S0-R).
		rotation.y = _boat.world_yaw() if _boat.has_method(&"world_yaw") else _boat.rotation.y
	_fall.reset()
	if _rig != null:
		_rig.pitch_ceiling_deg = INF
	if _game != null:
		_game.player_position = global_position


# Moves the body outright. The test runner has no tree, where a global transform cannot be set.
func _teleport(to: Vector3) -> void:
	if is_inside_tree():
		global_position = to
	else:
		position = to


## W-GATES: arrives somewhere else outright (a waygate). Unlike a respawn nothing is healed; unlike _teleport
## the fall, jump, swim and climb states are dropped, so stepping from a stack 70 m up to a beach is not a fall.
## `yaw` turns the body and the camera to face away from whatever was stepped out of.
func warp(to: Vector3, yaw: float) -> void:
	_teleport(to)
	rotation.y = yaw
	velocity = Vector3.ZERO
	is_dodging = false
	_sprinting = false
	_fall.reset()
	_jump.reset()
	_swim.reset()
	_climb.reset()
	_reported_band = PlayerSwim.Band.WALK
	if _rig != null:
		_rig.rotation.y = yaw
		_rig.snap_to_target()
	if _game != null:
		_game.player_position = to


func _on_item_added(id: StringName, _amount: int) -> void:
	if _melee == null or _inventory == null 			or PlayerLoadout.should_reequip(id, _melee.equipped(), _inventory.has(_melee.equipped())):
		_auto_equip()


## Empty hands take up the best weapon there is in the bag; hands that hold something keep it, unless `anew`: a first
## sword was just put in the bag of someone who had been getting by with a torch.
func take_up_arms(anew: bool = false) -> void:
	if _melee != null and (anew or _melee.equipped() == WeaponTable.UNARMED):
		_auto_equip()


func _auto_equip() -> void:
	if _melee == null or _inventory == null:
		return
	var best: StringName = PlayerLoadout.best_weapon(_inventory)
	if best == WeaponTable.UNARMED:
		_melee.unequip()
	else:
		_melee.equip(best)


func _on_respawned() -> void:
	if _boat != null and _boat.has_method(&"leave"):
		_boat.leave()
	_boat = null
	_aboard = false
	_seat_melee(false)
	if _game != null:
		global_position = _game.respawn_point
	velocity = Vector3.ZERO
	is_dodging = false
	is_invulnerable = false
	_sprinting = false
	_fall.reset()
	_jump.reset()
	_swim.reset()
	_climb.reset()
	_reported_band = PlayerSwim.Band.WALK
	_stamina.reset()
	_health.reset()
	health_changed.emit(_health.fraction())
	if _rig != null:
		_rig.snap_to_target()
		_rig.pitch_ceiling_deg = INF
