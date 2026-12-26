extends Node
## Keeps one of the women who are seen close (W23-A, hero.gd) in step with whoever looks at her: her fine head and hair are read in the
## background once she is among the nearest TWO within NEAR metres, taken off again and forgotten beyond GONE; and while she is close she
## blinks, looks about and at the player, breathes, and smiles a little when somebody stands before her (more when the meta
## "talking" is set on her model). Hung under her model by hero.gd; in tools without a running scene she is dressed at once.

const TWO := 2
const NEAR := 24.0
const GONE := 30.0
## Closer than this her face moves; closer than GREETS she looks at the one who came and smiles.
const LIVES := 9.0
const GREETS := 4.5
const LOOK_EVERY := 0.4
## How coarse a form of clothes and figure is drawn; 1.0 is how finely Godot would choose. Beyond MIDDLE her clothes, beyond GONE all of her.
const MIDDLE := 12.0
const MIDDLE_BIAS := 0.34
const FAR_BIAS := 0.06
const HAIR_BIAS := 0.085 # her hair keeps more: cards that are thrown together make it shrink
const CURL_BIAS := 0.11 # and curls lose the top of the head sooner still
const BLINK := 0.16
## How far her eyes turn at the full value of a look, in radians (tools/build_heroes.py GAZE), and how far she cares to turn them.
const SIDE := 0.297
const UP := 0.227
const DOWN := 0.262
const MOST := 0.28
const SHAPES: Array[StringName] = [&"blink", &"smile", &"breath", &"look_up", &"look_down", &"look_left", &"look_right"]

static var _all: Array[Node] = []

var look: Dictionary = {}
var away: float = INF
var worn: bool = false
var _bias: float = 1.0
var _hero: GDScript = load("res://scripts/systems/hero.gd") # hero.gd names this file: not both by preload
var _model: Node3D
var _bones: Skeleton3D
var _bone: int = -1
var _asked: bool = false
## [part, {shape: number}] of head, lashes, mouth and eyes.
var _faces: Array[Array] = []
var _wait: float = 0.0
var _clock: float = 0.0
var _next_blink: float = 2.0
var _next_glance: float = 1.0
var _glance := Vector2.ZERO
var _gaze := Vector2.ZERO
var _smile: float = 0.0
var _moves: bool = false
var _mouth: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_model = get_parent() as Node3D
	_rng.seed = hash(str(look.get("hero", "")))
	_wait = _rng.randf() * LOOK_EVERY


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)
	if worn:
		_undress()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_mind()
		_wait = 0.1 if _asked and not worn else LOOK_EVERY # while she is being read, one file a visit
	if worn and away < LIVES:
		_live(delta)
		_moves = true
	elif _moves: # no half shut eye stays behind
		_moves = false
		_smile = 0.0
		_gaze = Vector2.ZERO
		for shape: StringName in SHAPES:
			_put(shape, 0.0)


## Whether she is one of the two, and what follows from it.
func _mind() -> void:
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null or _model == null:
		return
	away = eye.global_position.distance_to(_model.global_position)
	var before: int = 0
	for other: Node in _all:
		if other != self and float(other.get(&"away")) < away:
			before += 1
	var id: String = str(look["hero"])
	if worn:
		if away > GONE or before >= TWO:
			_undress()
	elif away < NEAR and before < TWO:
		if not _asked:
			_hero.call(&"ask", id)
			_asked = true
		elif bool(_hero.call(&"is_ready", id)):
			_hero.call(&"wear", _model, look)
			_take()
	var bias: float = 1.0 if away < MIDDLE else (MIDDLE_BIAS if worn or away < GONE + 1.0 else FAR_BIAS)
	if not is_equal_approx(bias, _bias):
		_bias = bias
		for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
			var piece := String(node.name)
			var least: float = 0.0 if piece != str(look.get("hair_piece", "")) else CURL_BIAS if piece.begins_with("Curl") else HAIR_BIAS
			(node as MeshInstance3D).lod_bias = maxf(bias, least)


## The parts that move, once she wears them.
func _take() -> void:
	worn = true
	_faces.clear()
	for name: String in ["H_Head", "H_HeadB", "H_HeadBShadow", "H_Lashes", "H_Mouth", "H_Eyes"]:
		var part: MeshInstance3D = _model.find_child(name, true, false) as MeshInstance3D
		if part == null:
			continue
		var shapes: Dictionary = {}
		for shape: StringName in SHAPES:
			var k: int = part.find_blend_shape_by_name(shape)
			if k >= 0:
				shapes[shape] = k
		_faces.append([part, shapes])
		if _bones == null:
			_bones = part.get_node_or_null(part.skeleton) as Skeleton3D
			_bone = _bones.find_bone("Head") if _bones != null else -1


func _undress() -> void:
	worn = false
	_asked = false
	_faces.clear()
	if is_instance_valid(_model) and not _model.is_queued_for_deletion():
		_hero.call(&"strip", _model)
	var id: String = str(look["hero"])
	for other: Node in _all:
		if other != self and bool(other.get(&"worn")) and str((other.get(&"look") as Dictionary)["hero"]) == id:
			return
	_hero.call(&"forget", id)


func _live(delta: float) -> void:
	_clock += delta
	var shut: float = 0.0
	if _clock > _next_blink:
		var t: float = (_clock - _next_blink) / BLINK
		shut = sin(PI * clampf(t, 0.0, 1.0))
		if t >= 1.0: # now and then twice
			_next_blink = _clock + (0.12 if _rng.randf() < 0.14 else _rng.randf_range(2.2, 5.8))
	var greets: bool = away < GREETS
	if _clock > _next_glance:
		_next_glance = _clock + _rng.randf_range(0.9, 3.4)
		_glance = Vector2(_rng.randfn(0.0, 0.10), _rng.randfn(0.0, 0.035)) * (0.35 if greets else 1.0)
	var aim: Vector2 = _glance + (_towards() if greets else Vector2.ZERO)
	_gaze = _gaze.lerp(aim, 1.0 - exp(-22.0 * delta))
	var talks: bool = _model.has_meta(&"talking") and bool(_model.get_meta(&"talking"))
	_smile = lerpf(_smile, 0.42 if talks else (0.3 if greets else 0.0), 1.0 - exp(-2.5 * delta))
	# "speaks": seconds of her line still to say (cast_npc.gd); "shut": eyes closed in a kiss (embrace.gd), 0 to 1
	var says: float = float(_model.get_meta(&"speaks", 0.0))
	if says > 0.0:
		_model.set_meta(&"speaks", says - delta)
	_mouth = lerpf(_mouth, syllable(_clock) if says > 0.0 else 0.0, 1.0 - exp(-18.0 * delta))
	shut = maxf(shut, clampf(float(_model.get_meta(&"shut", 0.0)), 0.0, 1.0))
	_put(&"talk", _mouth)
	_put(&"blink", shut)
	_put(&"smile", _smile * (1.0 - shut) * (1.0 - 0.5 * _mouth))
	_put(&"breath", 0.5 + 0.5 * sin(_clock * 1.5))
	_put(&"look_up", clampf(_gaze.y / UP, 0.0, 1.0))
	_put(&"look_down", clampf(-_gaze.y / DOWN, 0.0, 1.0) * (1.0 - shut))
	_put(&"look_left", clampf(_gaze.x / SIDE, 0.0, 1.0))
	_put(&"look_right", clampf(-_gaze.x / SIDE, 0.0, 1.0))


## How far the mouth is open while she speaks: syllables of uneven strength, and a breath between phrases.
static func syllable(at: float) -> float:
	var phrase: float = smoothstep(-0.75, -0.45, sin(at * 1.9) + 0.35 * sin(at * 3.1))
	return phrase * absf(sin(at * 8.6 + 0.9 * sin(at * 2.3))) * (0.45 + 0.3 * sin(at * 5.3))


## Where the one who looks at her stands, from her eyes: to her left and up, in radians; nothing when he is not before her.
func _towards() -> Vector2:
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null or _bone < 0:
		return Vector2.ZERO
	var pose: Transform3D = _bones.get_bone_global_pose(_bone)
	var turned: Basis = (_bones.global_transform.basis * pose.basis * _bones.get_bone_global_rest(_bone).basis.inverse()).orthonormalized()
	var there: Vector3 = turned.inverse() * (eye.global_position - _bones.global_transform * pose.origin - Vector3(0.0, 0.09, 0.0))
	there = Vector3(there.x, there.z, -there.y) # in the bones' own frame up is z and ahead is -y
	var side: float = atan2(there.x, there.z)
	if absf(side) > 1.1:
		return Vector2.ZERO
	return Vector2(clampf(side, -MOST, MOST), clampf(atan2(there.y, Vector2(there.x, there.z).length()), -DOWN, UP))


func _put(shape: StringName, value: float) -> void:
	for face: Array in _faces:
		var shapes: Dictionary = face[1]
		if shapes.has(shape):
			(face[0] as MeshInstance3D).set_blend_shape_value(int(shapes[shape]), value)
