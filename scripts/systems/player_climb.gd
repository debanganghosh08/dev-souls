class_name PlayerClimb
extends RefCounted
## The climb verb (S2-A): what the player is while on a ladder. Like PlayerSwim it is plain state plus pure
## rules (begin, step, body_position), so every rule is unit-testable; the few functions that take the body
## (mount, drive, advance) are the hook PlayerController calls, kept here so the controller grows by a
## branch and not by a state.
##
## The path is captured in WORLD space at the moment of mounting (foot, direction, the landing to step off
## onto) and no ladder node is kept: a site can be freed under a climber and the climb still ends sanely.
##
## Rules. Mount with the interact key at the foot or at the top (Ladder), from the ground or from the water;
## the body is put on the ladder at its own height. Forward climbs, back descends; while on the ladder the
## body is pinned to it each frame (no gravity, no move_and_slide, velocity zero). Reaching the top steps
## off onto the landing, if the landing has room for the capsule; reaching the foot, or the first floor
## under the feet on the way down, lets go there (over water that is a swim). Jump or dodge lets go at once
## with a small push off the rungs, and the fall is measured from where the hands opened. Dying lets go.
##
## Stamina: climbing costs nothing and regenerates nothing -- the gauge is not ticked on a ladder -- so a
## swimmer who reaches a ladder stops drowning but rests only once they stand at the top.
##
## Saves: while climbing, Game.player_position is the place the climber mounted from, never the rung they
## hang on, so a save taken mid-ladder loads onto the ground (or into the water) and not into the air.

enum Exit { NONE, TOP, BOTTOM, LET_GO }

const PATH := "res://data/climb.json"
## Only these keys are read from the file (PlayerSwim.load_tuning).
const DEFAULTS := {
	"climb_speed": 1.6,      # m/s up the ladder
	"descend_speed": 2.2,    # m/s down it
	"standoff": 0.5,         # metres the body's axis stands off the ladder's line (capsule radius 0.35)
	"top_start": 0.9,        # a climber mounting at the top starts this far below it
	"input_lock": 0.25,      # seconds after mounting in which the move keys are ignored
	"let_go_push": 1.2,      # m/s away from the ladder on a jump or dodge
	"exit_lift": 0.25,       # metres above the landing the capsule is tried at before it settles
	"floor_normal_y": 0.7,   # a surface at least this upright under a descending climber is a floor
}

var climb_speed: float = DEFAULTS["climb_speed"]
var descend_speed: float = DEFAULTS["descend_speed"]
var standoff: float = DEFAULTS["standoff"]
var top_start: float = DEFAULTS["top_start"]
var input_lock: float = DEFAULTS["input_lock"]
var let_go_push: float = DEFAULTS["let_go_push"]
var exit_lift: float = DEFAULTS["exit_lift"]
var floor_normal_y: float = DEFAULTS["floor_normal_y"]

var active: bool = false
## Metres along the ladder from its foot to the climber's feet.
var t: float = 0.0
var length: float = 0.0
var foot: Vector3 = Vector3.ZERO
var direction: Vector3 = Vector3.UP
## Unit normal of the ladder's face, toward the climber.
var normal: Vector3 = Vector3.BACK
var landing: Vector3 = Vector3.ZERO
var yaw: float = 0.0
## Where the climber mounted from: what a save sees while they climb.
var safe: Vector3 = Vector3.ZERO
## Instance id of the Ladder being climbed (0 when none), so that ladder can hide its prompt.
var ladder_id: int = 0
var _lock: float = 0.0
var _loaded: bool = false


func apply(tuning: Dictionary) -> void:
	climb_speed = float(tuning.get("climb_speed", climb_speed))
	descend_speed = float(tuning.get("descend_speed", descend_speed))
	standoff = float(tuning.get("standoff", standoff))
	top_start = float(tuning.get("top_start", top_start))
	input_lock = float(tuning.get("input_lock", input_lock))
	let_go_push = float(tuning.get("let_go_push", let_go_push))
	exit_lift = float(tuning.get("exit_lift", exit_lift))
	floor_normal_y = float(tuning.get("floor_normal_y", floor_normal_y))
	_loaded = true


## The world-space path of a ladder standing at `xform` (origin at the foot, -Z toward the wall): rise
## `height`, top `lean` metres toward the wall, landing `landing_depth` metres beyond the top.
static func path_from(xform: Transform3D, height: float, lean: float, landing_depth: float) -> Dictionary:
	var up: Vector3 = xform.basis.y.normalized()
	var back: Vector3 = -xform.basis.z.normalized()
	var top: Vector3 = xform.origin + up * height + back * lean
	var run: float = maxf(Vector2(height, lean).length(), 0.001)
	return {
		"foot": xform.origin, "length": run, "direction": (top - xform.origin) / run,
		"normal": (-back * height + up * lean) / run, "landing": top + back * landing_depth,
		"yaw": atan2(-back.x, -back.z),
	}


## Take the ladder. From the top the climber starts `top_start` below it; from anywhere else at their own
## height, clamped to the ladder, which is what lets a swimmer or someone on a ledge beside it take hold.
func begin(path: Dictionary, from_top: bool, body_y: float, id: int = 0) -> void:
	foot = path["foot"]
	length = float(path["length"])
	direction = path["direction"]
	normal = path["normal"]
	landing = path["landing"]
	yaw = float(path["yaw"])
	var highest: float = maxf(length - top_start, 0.0)
	t = highest if from_top else clampf((body_y - foot.y) / maxf(direction.y, 0.001), 0.0, highest)
	ladder_id = id
	_lock = input_lock
	active = true


## One frame of climbing: `climb_input` is +1 up, -1 down. Returns how the climb ends this frame, if it
## does; the state itself is only released by release(), so a refused step-off leaves the climber on.
func step(climb_input: float, let_go: bool, delta: float) -> Exit:
	if not active:
		return Exit.NONE
	if let_go:
		return Exit.LET_GO
	if _lock > 0.0:
		_lock -= delta
		return Exit.NONE
	t += climb_input * (climb_speed if climb_input > 0.0 else descend_speed) * delta
	if t >= length:
		t = length
		return Exit.TOP if climb_input > 0.0 else Exit.NONE
	if t <= 0.0:
		t = 0.0
		return Exit.BOTTOM if climb_input < 0.0 else Exit.NONE
	return Exit.NONE


## Where the body's origin (its feet) is for the current `t`.
func body_position() -> Vector3:
	return foot + direction * t + normal * standoff


func release() -> void:
	active = false
	ladder_id = 0
	_lock = 0.0


func reset() -> void:
	release()
	t = 0.0


## The hook a Ladder calls. Refused mid-roll, aboard, dead, paused or already climbing.
func mount(body: PlayerController, path: Dictionary, from_top: bool, id: int = 0) -> bool:
	if active or body.is_dodging or body.is_aboard() or not body._is_playing():
		return false
	if not _loaded:
		apply(PlayerSwim.load_tuning(PATH, DEFAULTS, "PlayerClimb"))
	safe = body.global_position if body.is_inside_tree() else body.position
	begin(path, from_top, safe.y, id)
	var was_drowning: bool = body._swim.drowning
	body.velocity = Vector3.ZERO
	body._sprinting = false
	body._wish_dir = Vector3.ZERO
	body.is_invulnerable = false
	body._fall.reset()
	body._jump.reset()
	body._swim.reset()
	if body._reported_band != PlayerSwim.Band.WALK:
		body._reported_band = PlayerSwim.Band.WALK
		body.water_state_changed.emit(body._reported_band)
	if was_drowning:
		body.drowning_changed.emit(false)
	_pin(body)
	return true


## Once per physics frame while active, instead of the controller's own frame.
func drive(body: PlayerController, delta: float) -> void:
	if not body._is_playing():
		# Dead lets go; paused or in a menu just hangs there.
		if body._game != null and body._game.state == body._game.State.DEAD:
			_let_go(body, false)
		_report(body)
		return
	var input: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	advance(body, -input.y, Input.is_action_just_pressed(&"jump") or Input.is_action_just_pressed(&"dodge"), delta)


## The frame itself with the input passed in, so a test can climb without an Input singleton to press.
func advance(body: PlayerController, climb_input: float, let_go: bool, delta: float) -> Exit:
	var before: float = t
	var exit: Exit = step(climb_input, let_go, delta)
	match exit:
		Exit.LET_GO:
			_let_go(body, true)
		Exit.BOTTOM:
			_pin(body)
			_let_go(body, false)
		Exit.TOP:
			if not _step_off(body):
				exit = Exit.NONE
				_pin(body)
		_:
			if t < before and _floor_under(body, before - t):
				t = before
				exit = Exit.BOTTOM
				_let_go(body, false)
			else:
				_pin(body)
	_report(body)
	return exit


func _pin(body: PlayerController) -> void:
	body._teleport(body_position())
	body.rotation.y = yaw
	body.velocity = Vector3.ZERO


func _report(body: PlayerController) -> void:
	body._fall.reset()
	if body._rig != null:
		body._rig.pitch_ceiling_deg = INF
	if body._game != null:
		body._game.player_position = safe if active else (body.global_position if body.is_inside_tree() else body.position)


# A free body again, where it hangs: gravity (or the water) has it from the next frame.
func _let_go(body: PlayerController, pushed: bool) -> void:
	release()
	body.velocity = Vector3(normal.x, 0.0, normal.z).normalized() * let_go_push if pushed else Vector3.ZERO
	body._fall.reset()
	body._jump.reset()


# Onto the landing: tried a little above it, refused if the capsule does not fit there, then settled down
# onto the floor (PlayerStepUp does the same). Without a tree there is no physics to ask, so it is taken.
func _step_off(body: PlayerController) -> bool:
	if body.is_inside_tree():
		var raised := Transform3D(body.global_basis, landing + Vector3.UP * exit_lift)
		if body.test_move(raised, Vector3.ZERO, null, 0.001, true):
			return false
		body.global_transform = raised
		body.move_and_collide(Vector3.DOWN * (exit_lift + 0.3))
	else:
		body.position = landing
	release()
	body.velocity = Vector3.ZERO
	body._fall.reset()
	body._jump.reset()
	return true


# Whether a floor lies within `drop` under the pinned body, along the ladder. Never without a tree.
func _floor_under(body: PlayerController, drop: float) -> bool:
	if not body.is_inside_tree():
		return false
	var hit: KinematicCollision3D = body.move_and_collide(-direction * drop, true)
	return hit != null and hit.get_normal().y >= floor_normal_y
