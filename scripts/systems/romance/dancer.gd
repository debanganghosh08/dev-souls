extends Node
## W33. One woman's dance, from the first step to the bow. She comes dancing toward the player, never nearer than NEAR,
## goes on a while, may ask him to dance with her (drawn_ask.gd puts the question), then bows and has a word. She is led
## by this alone while it lasts (CastNpc.led): it walks the ground under her, steps her feet and turns her. A child, a
## foe, the rain, his leaving, or the hour ends it kindly.

signal over(her: Node3D)

const Book := preload("res://scripts/systems/romance/dance_book.gd")
const Pose := preload("res://scripts/systems/romance/dance_pose.gd")
const Feet := preload("res://scripts/systems/romance/dance_feet.gd")
const Embrace := preload("res://scripts/systems/romance/embrace.gd")
const NEAR := 2.2
const LOSES := 14.0
const SECONDS := 32.0
const BOW_SEC := 2.4
const BASE := "Stand"
## Metres to a wall or a table before she stops coming that way.
const ROOM := 0.75
const TURN := 2.4

var her: Node3D
var player: Node3D
var dance: String = "candle"
var beat: float = 0.0
## Held where she is, still dancing: she has asked him something.
var waits: bool = false
var _pose: SkeletonModifier3D
var _feet: Feet = Feet.new()
var _face: float = 0.0
var _speed: float = 0.0
var _clock: float = 0.0
var _ending: float = -1.0
var _blocked: bool = false
var _look_in: float = 0.0


## Null when she has no bones to dance with.
static func begin(whom: Node3D, by: Node3D, what: String) -> Node:
	var bones: Skeleton3D = Embrace.skeleton_of(whom.call(&"model") as Node)
	var pose: SkeletonModifier3D = Pose.on(bones, whom, what)
	if pose == null:
		return null
	var made: Node = new()
	made.name = "Dancer"
	made.her = whom
	made.player = by
	made.dance = what
	made._pose = pose
	return made


func _ready() -> void:
	her.set(&"led", BASE)
	_face = _toward()
	_feet.lift = float(Book.SPECS[dance]["lift"])
	_feet.place(_ground(her.global_position, her.rotation.y))


func is_ending() -> bool:
	return _ending >= 0.0


## The bow, and then she goes back to her day. Without one when `at_once` (something is wrong here).
func finish(at_once: bool = false) -> void:
	if _ending < 0.0:
		_ending = 0.0 if not at_once else BOW_SEC


## The two of them go on together from here (dance_two.gd): her figure is given back as it stands, still led.
func hand_over() -> void:
	if is_instance_valid(_pose):
		_pose.set(&"wanted", 0.0)
	set_process(false)
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_pose):
		_pose.set(&"wanted", 0.0)


static func _ground(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), at)


func _toward() -> float:
	var to: Vector3 = player.global_position - her.global_position
	return atan2(-to.x, -to.z)


func _gap() -> float:
	return Vector2(player.global_position.x - her.global_position.x, player.global_position.z - her.global_position.z).length()


func _process(delta: float) -> void:
	if not is_instance_valid(her) or not is_instance_valid(player) or not is_instance_valid(_pose) or bool(her.get(&"gone")):
		_give_back()
		return
	var spec: Dictionary = Book.SPECS[dance]
	_clock += delta
	if _ending >= 0.0:
		_ending += delta
		_pose.set(&"bow", smoothstep(0.0, 0.5, _ending) * (1.0 - smoothstep(BOW_SEC - 0.7, BOW_SEC, _ending)))
		if _ending >= BOW_SEC:
			_give_back()
			return
	elif _gap() > LOSES or (_clock > SECONDS and not waits and absf(wrapf(Book.turn(dance, beat), -PI, PI)) < 0.4):
		finish()
	var slow: float = 1.0 if _ending < 0.0 else 1.0 - smoothstep(0.0, 0.6, _ending)
	beat += delta / float(spec["beat"]) * slow
	_face = rotate_toward(_face, _toward(), TURN * delta)
	# at the bow she comes round to face him, by the short way
	var turned: float = Book.turn(dance, beat) if _ending < 0.0 else wrapf(Book.turn(dance, beat), -PI, PI) * slow
	her.rotation.y = _face + turned
	_walk(delta, float(spec["pace"]))
	var soon: float = beat + Feet.AIR * 0.6
	var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, _face) * _speed * float(spec["beat"]) * 0.5
	var here: Transform3D = _ground(her.global_position, her.rotation.y)
	var then: Transform3D = _ground(her.global_position + ahead, _face + Book.turn(dance, soon) if _ending < 0.0 else her.rotation.y)
	_pose.set(&"beat", beat)
	_pose.set(&"away", wrapf(_toward() - her.rotation.y, -PI, PI))
	_pose.set(&"feet", _feet.step(beat, here, then))


# Toward him while there is way to go and nothing in it.
func _walk(delta: float, pace: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.3
		var from: Vector3 = her.global_position + Vector3.UP * 0.8
		var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.FORWARD.rotated(Vector3.UP, _face) * ROOM, 1, Embrace.bodies_of(player, her))
		_blocked = not her.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	var want: float = pace if _gap() > NEAR and not _blocked and not waits and _ending < 0.0 else 0.0
	_speed = move_toward(_speed, want, 0.6 * delta)
	if _speed > 0.001:
		her.global_position += Vector3.FORWARD.rotated(Vector3.UP, _face) * _speed * delta
		her.call(&"_drop_to_ground", 1.0, 0.3)


func _give_back() -> void:
	set_process(false)
	if is_instance_valid(her):
		her.set(&"led", "")
	over.emit(her)
	queue_free()
