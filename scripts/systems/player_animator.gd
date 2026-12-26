extends Node
class_name PlayerAnimator
## Translates PlayerController state into the Wick's animations. The controller never learns a clip name:
## this node reads its velocity, listens to its signals, Melee's and Game's, and drives a PlayerAnimRig.
## Every decision (locomotion blend, foot planting, which state wins) is a static function tests can pin down.

enum State { LOCOMOTION, HIT, AIR, ATTACK_LIGHT, ATTACK_HEAVY, ROLL, DEATH }

const WALK_BLEND := PlayerAnimRig.WALK_BLEND
const RUN_BLEND := PlayerAnimRig.RUN_BLEND
## Metres the swimming figure is raised so that it lies in the surface rather than under it.
const FLOAT_LIFT := 0.12
const STROKE_LIFT := 0.46
const ClimbPose := preload("res://scripts/systems/player_climb_pose.gd")
const RidingPose := preload("res://scripts/systems/riding_pose.gd")

@export var controller_path: NodePath = ^".."
@export var model_path: NodePath = ^"../Body/Model"
@export_group("Clips")
@export var idle_clip: StringName = &"CharacterArmature|Idle"
@export var walk_clip: StringName = &"CharacterArmature|Walk"
@export var run_clip: StringName = &"CharacterArmature|Run"
@export var roll_clip: StringName = &"CharacterArmature|Roll"
@export var light_clip: StringName = &"CharacterArmature|Sword_Slash"
@export var heavy_clip: StringName = &"CharacterArmature|Sword_Slash"
@export var unarmed_light_clip: StringName = &"CharacterArmature|Punch_Right"
@export var unarmed_heavy_clip: StringName = &"CharacterArmature|Kick_Right"
@export var hit_clip: StringName = &"CharacterArmature|HitRecieve"
@export var death_clip: StringName = &"CharacterArmature|Death"
## The Wick has no jump, fall or land clip (its 24 clips were listed headlessly for W8-J), so the airborne pose
## is one frame of the run cycle held still: its flight phase, where both feet are drawn up the most of any
## upright clip (measured from the bone tracks). Pick another clip or frame here if it reads wrong in play.
@export var air_clip: StringName = &"CharacterArmature|Run"
@export var air_pose_time: float = 0.833
@export_group("Airborne")
## Seconds off the floor before a walk-off or a bump reads as airborne; a jump reads so at once.
@export var air_delay: float = 0.15
## Seconds the airborne pose takes to fade in and out.
@export var air_fade: float = 0.1
@export_group("Foot planting")
## Ground speed (m/s) at which each clip's feet stay planted: the foot bone's average stance speed in the
## clip, measured headlessly, times the Body's 0.932 scale. Playback runs at speed / clip speed.
@export var walk_clip_speed: float = 0.99
@export var run_clip_speed: float = 1.67
@export var min_time_scale: float = 0.5
# Measured: the walk clip plants ~0.99 m/s and the run clip ~1.67 m/s at this model's scale, against a game
# walk of 4.2 and sprint of 7.0 — so planting the feet exactly would need ~4.2x, which reads as frantic legs.
# 3.5 halves the residual slide (30% -> ~17%) without that. The other lever is lowering walk_speed and
# sprint_speed by ~15% on PlayerController, which would remove the slide entirely; that is a feel call.
@export var max_time_scale: float = 3.5
@export_group("Captured moves")
## Plays the motion-captured library (PlayerMoves) in place of the clips above when this machine has it.
@export var captured: bool = true
## How near an enemy that is fighting has to be for the player to stand on guard.
@export var ready_range: float = 16.0
## Seconds the guard is kept after the last blow given or taken.
@export var ready_sec: float = 4.0

var _controller: PlayerController
var _melee: Melee
var _game: Node
var _rig: PlayerAnimRig
var _anim: AnimationPlayer
var _missing: Array[StringName] = []
var _dead: bool = false
var _heavy: bool = false
var _speed: float = 0.0
var _blend: float = 0.0
var _time_scale: float = 1.0
var _airborne: bool = false
var _off_floor: float = 0.0
var _air_blend: float = 0.0
var _chain: int = -1
var _since_swing: float = INF
var _wary: float = 0.0
var _ready_mix: float = 0.0
var _water_mix: float = 0.0
var _look_in: float = 0.0
var _strafe: PlayerStrafe
var _gait: float = 1.0
var _stroke: float = 0.0
var _figure: Node3D
var _climbing: SkeletonModifier3D
var _on_ladder: bool = false
var _riding: SkeletonModifier3D


func _ready() -> void:
	_controller = get_node_or_null(controller_path) as PlayerController
	var model: Node = get_node_or_null(model_path)
	_anim = _find_player(model)
	captured = captured and PlayerMoves.attach(_anim)
	if captured:
		for slot: StringName in PlayerMoves.SWAP:
			set(slot, PlayerMoves.clip(PlayerMoves.SWAP[slot]))
	var available: PackedStringArray = _anim.get_animation_list() if _anim != null else PackedStringArray()
	_missing = PlayerAnimRig.missing_clips(available, required_clips())
	if _anim != null and _missing.is_empty():
		# The glb imports every clip as play-once; the .import file that could fix that is git-ignored (D-005),
		# so looping the gait clips here is the only setting that survives rebuilding assets/.
		for clip: StringName in [idle_clip, walk_clip, run_clip]:
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_anim.stop()
		_rig = PlayerAnimRig.build(_anim, idle_clip, walk_clip, run_clip, hit_clip, roll_clip, death_clip, air_clip, _attack_clips(), captured)
		_rig.attach(model)
		if captured:
			_figure = model as Node3D
			var skeletons: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
			var bones: Skeleton3D = skeletons[0] as Skeleton3D if not skeletons.is_empty() else null
			_strafe = PlayerStrafe.on(bones, model as Node3D)
			_climbing = ClimbPose.on(bones, _controller)
			_riding = RidingPose.on(bones, _controller)
	if _controller != null:
		_controller.dodged.connect(_on_dodged)
		_controller.damaged.connect(_on_damaged)
		_controller.jumped.connect(_on_jumped)
		# Children ready before parents: the controller's own @onready Melee ref is still null here.
		_melee = _controller.get_node_or_null(^"Melee") as Melee
	if _melee != null:
		_melee.swing_started.connect(_on_swing_started)
	_inject(get_node_or_null(^"/root/Game"))


func _inject(game: Node) -> void:
	_game = game
	if _game == null:
		return
	if not _game.is_connected(&"player_died", _on_player_died):
		_game.connect(&"player_died", _on_player_died)
	if not _game.is_connected(&"respawned", _on_respawned):
		_game.connect(&"respawned", _on_respawned)


func _physics_process(delta: float) -> void:
	if _controller == null or _rig == null:
		return
	_speed = Vector2(_controller.velocity.x, _controller.velocity.z).length()
	_blend = locomotion_blend(_speed, _controller.walk_speed, _controller.sprint_speed)
	_time_scale = PlayerMoves.gait_rate(_speed, _blend, min_time_scale, max_time_scale) if captured \
			else PlayerAnimRig.playback_scale(_speed, _blend, walk_clip_speed, run_clip_speed, min_time_scale, max_time_scale)
	_step_round(delta)
	_rig.set_locomotion(_blend, _time_scale * _gait)
	# The controller (this node's parent) has already moved this frame, so is_on_floor() is current. A
	# swimmer or a boat's rider has no floor either, but the water or the hull holds them: not a fall (W22-D).
	# On a ladder there is none either; with a pose for that (ClimbPose) it is no fall.
	var climbs: bool = _controller.get_climb().active
	var on_floor: bool = _climbing != null if climbs else (_controller.is_on_floor() or _controller.is_afloat())
	_off_floor = 0.0 if on_floor else _off_floor + delta
	_set_airborne(airborne_now(_airborne, on_floor, _off_floor, air_delay))
	_air_blend = move_toward(_air_blend, 1.0 if _airborne else 0.0, delta / maxf(air_fade, 0.001))
	_rig.set_airborne(_air_blend)
	_rig.tick(delta)
	if captured:
		_carry_on(delta)


# With an eye on an enemy the hips follow the feet and the chest the enemy.
func _step_round(delta: float) -> void:
	if _strafe == null:
		return
	var how: Array = [0.0, 1.0]
	if _controller.is_facing_foe() and (_melee == null or _melee.state_name() == "IDLE"):
		how = PlayerStrafe.stance(-_controller.global_basis.z, _controller.velocity)
	_gait = how[1]
	_strafe.aim(how[0], delta)


# What only the captured moves can show: the guard of someone in a fight, swimming, and a follow-through that
# gives way as soon as the player walks on.
func _carry_on(delta: float) -> void:
	var swinging: bool = _melee != null and _melee.state_name() != "IDLE"
	_since_swing = 0.0 if swinging else _since_swing + delta
	if not swinging and _speed > 1.0:
		_rig.end_attack()
	_wary = maxf(_wary - delta, 0.0)
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.3
		if _foe_near():
			_wary = maxf(_wary, 1.0)
	var armed: bool = _melee != null and _melee.equipped() != WeaponTable.UNARMED
	var guard: float = 1.0 if _wary > 0.0 and armed and not _airborne and not _controller.get_climb().active else 0.0
	_ready_mix = move_toward(_ready_mix, guard * (1.0 - clampf(_blend / 0.35, 0.0, 1.0)), delta * 5.0)
	_rig.set_ready(_ready_mix)
	var swimming: bool = _controller.is_swimming()
	_water_mix = move_toward(_water_mix, 1.0 if swimming else 0.0, delta * 3.0)
	var stroke: float = clampf(_speed / 1.2, 0.0, 1.0)
	_stroke = move_toward(_stroke, stroke, delta * 2.5)
	_rig.set_water(_water_mix, _stroke)
	# the clips swim at the height of the hips, the controller floats by the chin
	if _figure != null:
		_figure.position.y = _water_mix * lerpf(FLOAT_LIFT, STROKE_LIFT, _stroke)
	if _climbing != null:
		_climbing.follow(_controller.get_climb(), delta)
		if _on_ladder != _controller.get_climb().active:
			_on_ladder = not _on_ladder
			var weapons: Node = _controller.get_node_or_null(^"Weapons")
			if weapons != null:
				weapons.stow(_on_ladder)
		_figure.position.z = -_climbing.lean()
	if _riding != null:
		_riding.follow(_controller.current_boat(), swinging, delta)
		if _figure != null and (_riding.weight > 0.0 or _figure.rotation.x != 0.0):
			_figure.rotation.x = _riding.lean()
			_figure.position.y += _riding.rise()


func _foe_near() -> bool:
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var foe: Enemy = node as Enemy
		if foe != null and foe.is_engaged() and foe.global_position.distance_to(_controller.global_position) < ready_range:
			return true
	return false


func current_state() -> State:
	if _rig == null:
		return State.DEATH if _dead else State.LOCOMOTION
	return resolve(_dead, _rolling(), _rig.is_active(PlayerAnimRig.SHOT_ATTACK), _heavy, _rig.is_active(PlayerAnimRig.SHOT_HIT), false, _airborne)


func is_airborne() -> bool:
	return _airborne


func air_blend() -> float:
	return _air_blend


func state_name() -> String:
	return str(State.keys()[current_state()])


func is_busy() -> bool:
	return current_state() != State.LOCOMOTION


func is_rigged() -> bool:
	return _rig != null


func missing() -> Array[StringName]:
	return _missing


func has_clip(clip: StringName) -> bool:
	return _anim != null and _anim.has_animation(clip)


func clip_count() -> int:
	return _anim.get_animation_list().size() if _anim != null else 0


func required_clips() -> Array[StringName]:
	return [idle_clip, walk_clip, run_clip, roll_clip, light_clip, heavy_clip, hit_clip, death_clip, air_clip]


func blend_value() -> float:
	return _blend


func time_scale() -> float:
	return _time_scale


func speed() -> float:
	return _speed


# 0 = idle, 1 = walk clip, 2 = run clip; linear between, clamped beyond. Rest, reverse and NaN read as idle.
static func locomotion_blend(speed_mps: float, walk_speed: float, sprint_speed: float) -> float:
	if is_nan(speed_mps) or is_nan(walk_speed) or is_nan(sprint_speed) or speed_mps <= 0.0 or walk_speed <= 0.0:
		return 0.0
	if speed_mps <= walk_speed:
		return speed_mps / walk_speed * WALK_BLEND
	if sprint_speed <= walk_speed:
		return WALK_BLEND
	var run_mix: float = clampf((speed_mps - walk_speed) / (sprint_speed - walk_speed), 0.0, 1.0)
	return WALK_BLEND + run_mix * (RUN_BLEND - WALK_BLEND)


# Which animation wins when several are wanted at once. Death is absolute. A roll overrides a swing because
# the controller lets the player dodge mid-swing. Melee never cancels a swing, so the swing keeps showing over
# a hit (the blow it lands is real) and over the airborne pose (Melee does not check the floor). Being
# airborne hides a hit reaction: a flinch in mid-air reads as a glitch. A hit reaction never shows during
# i-frames or a roll.
static func resolve(dead: bool, rolling: bool, attacking: bool, heavy: bool, hit: bool, invulnerable: bool, airborne: bool = false) -> State:
	if dead:
		return State.DEATH
	if rolling:
		return State.ROLL
	if attacking:
		return State.ATTACK_HEAVY if heavy else State.ATTACK_LIGHT
	if airborne:
		return State.AIR
	if hit and not invulnerable:
		return State.HIT
	return State.LOCOMOTION


# Whether the body counts as airborne this frame: never on the floor; once airborne, until the floor; otherwise
# only after `delay` seconds off it, so a slope bump or a step-up blip never flashes the airborne pose.
static func airborne_now(was_airborne: bool, on_floor: bool, off_floor_for: float, delay: float) -> bool:
	if on_floor:
		return false
	return was_airborne or off_floor_for >= delay


func _attack_clips() -> Array[StringName]:
	var out: Array[StringName] = [light_clip]
	var others: Array[StringName] = [heavy_clip, unarmed_light_clip, unarmed_heavy_clip]
	if captured:
		for name: String in PlayerMoves.CHAIN:
			others.append(PlayerMoves.clip(name))
	for clip: StringName in others:
		if has_clip(clip) and not out.has(clip):
			out.append(clip)
	return out


# Unarmed swings fall back to the weapon clips when the model has no punch or kick.
func _attack_clip(heavy: bool, armed: bool) -> StringName:
	if armed:
		return heavy_clip if heavy else light_clip
	var unarmed: StringName = unarmed_heavy_clip if heavy else unarmed_light_clip
	return unarmed if has_clip(unarmed) else (heavy_clip if heavy else light_clip)


func _rolling() -> bool:
	return (_controller != null and _controller.is_dodging) or _rig.is_active(PlayerAnimRig.SHOT_ROLL)


func _on_dodged() -> void:
	if _rig == null or resolve(_dead, true, false, false, false, true) != State.ROLL:
		return
	_rig.fire_roll(PlayerAnimRig.fit_scale(_rig.clip_length(roll_clip), _controller.dodge_duration))


# A jump is airborne from its first frame; a walk-off waits out air_delay in _physics_process.
func _on_jumped() -> void:
	if _rig == null or _dead:
		return
	_set_airborne(true)


func _set_airborne(airborne: bool) -> void:
	if airborne and not _airborne and _rig != null:
		_rig.hold_air_pose(air_pose_time)
	_airborne = airborne


func _on_swing_started(heavy: bool) -> void:
	if _rig == null:
		return
	var wanted: State = resolve(_dead, _rolling(), true, heavy, false, _controller.is_invulnerable)
	if wanted != State.ATTACK_LIGHT and wanted != State.ATTACK_HEAVY:
		return
	_heavy = heavy
	_wary = ready_sec
	var armed: bool = _melee.equipped() != WeaponTable.UNARMED
	var clip: StringName = _attack_clip(heavy, armed)
	if captured:
		_chain = PlayerMoves.chain(_chain, _since_swing) if armed and not heavy else -1
		if _chain >= 0:
			clip = PlayerMoves.clip(PlayerMoves.CHAIN[_chain])
		var how: Dictionary = PlayerMoves.fit(PlayerMoves.short(clip), _rig.clip_length(clip), _melee.windup_time(heavy),
				_melee.active_time, _melee.recovery_time(heavy))
		_rig.fire_attack(clip, how["rise"], how["last"], _melee.windup_time(heavy), how["fall"])
		return
	var duration: float = PlayerAnimRig.swing_duration(
		_melee.windup_time(heavy),
		_melee.active_time,
		_melee.recovery_time(heavy),
	)
	_rig.fire_attack(clip, PlayerAnimRig.fit_scale(_rig.clip_length(clip), duration), duration)


func _on_damaged(_amount: float, _from: Node) -> void:
	_wary = ready_sec
	if _rig == null:
		return
	var attacking: bool = _rig.is_active(PlayerAnimRig.SHOT_ATTACK)
	if resolve(_dead, _rolling(), attacking, _heavy, true, _controller.is_invulnerable, _airborne) != State.HIT:
		return
	_rig.fire_hit()


func _on_player_died() -> void:
	_dead = true
	if _rig != null:
		_rig.abort_shots()
		_rig.set_dead(true)


func _on_respawned() -> void:
	_dead = false
	_airborne = false
	_off_floor = 0.0
	_air_blend = 0.0
	if _rig != null:
		_rig.set_dead(false)
		_rig.set_airborne(0.0)
		_rig.end_attack()


static func _find_player(node: Node) -> AnimationPlayer:
	if node == null:
		return null
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_player(child)
		if found != null:
			return found
	return null
