class_name CastAnim
extends RefCounted
## Plays the clips of one dressed figure. The clock is ours, not the AnimationPlayer's: the body calls
## advance() as often as its distance deserves, and an attack is laid over the clip so that the raised arm
## fills the wind-up and the blow lands exactly when the hit window opens.
##
## The humanoids carry a second library, "ual", retargeted from the Universal Animation Library
## (tools/retarget_ual.py, tools/build_anim.gd). A machine without it plays the models' own clips instead.

const LIBRARY := "res://assets/anim/ual_%s.res"
## Which retargeted library fits which model: the two families rest differently.
const GROUPS: Dictionary = {"wick": "a", "woman_ranger": "a", "woman_dress": "a", "woman_tunic": "a", "traveller_pack": "c",
		"knight_crowned": "b", "farmer": "b", "man_tunic": "b", "man_barechest": "b", "youth_hood": "b"}
## The last moment of a wind-up, in which the arm comes down.
const SWING_SEC := 0.13
## The share of a round at which the women's walks (tools/ual_walk.py) begin: one foot stands, the other has just
## passed it. A round itself starts at the widest step, and from standing still both feet slid into that.
const WALK_FROM := 7.0 / 24.0

static var _libraries: Dictionary = {}

var player: AnimationPlayer
var _names: Dictionary = {}
var _clip: StringName = &""
var _asked: String = ""
var _pos: float = 0.0
var _rate: float = 1.0
var _length: float = 1.0
var _loops: bool = true
var _native: bool = false


## Wraps the AnimationPlayer of `model` (built by CastLook from `model_path`); null when it has none.
static func of(model: Node3D, model_path: String) -> CastAnim:
	var found: AnimationPlayer = CastLook.player_of(model) if model != null else null
	if found == null:
		return null
	var out := CastAnim.new()
	out.player = found
	found.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var base: String = model_path.get_file().get_basename()
	# the textured people have a library each: their legs are of different lengths
	var group: String = str(GROUPS.get(base, base if FolkLook.is_folk(model_path) else ""))
	if group.begins_with("folk_w_") and not ResourceLoader.exists(LIBRARY % group):
		group = "folk_woman" # a woman of the Vale whose own clips are not built yet
	var library: String = LIBRARY % group
	if group != "" and ResourceLoader.exists(library) and not found.has_animation_library(&"ual"):
		if not _libraries.has(library):
			_libraries[library] = load(library)
		found.add_animation_library(&"ual", _libraries[library] as AnimationLibrary)
	for name: StringName in found.get_animation_list():
		out._names[String(name).get_slice("/", 1) if String(name).contains("/") else String(name).get_slice("|", String(name).get_slice_count("|") - 1)] = name
	return out


func has_clip(name: String) -> bool:
	return _names.has(name)


## The clip that will really play for `name`: itself, its native stand-in, or nothing.
func resolve(name: String) -> StringName:
	if _names.has(name):
		return _names[name]
	return _names.get(str(EnemyTable.clip(name).get("native", "")), &"")


func current() -> String:
	return _asked


func length_of(name: String) -> float:
	var clip: StringName = resolve(name)
	return player.get_animation(clip).length if clip != &"" else 0.0


## Keeps `name` playing at `rate`; a clip already playing only changes its pace.
func play(name: String, rate: float = 1.0, blend: float = 0.22, loop: bool = true) -> bool:
	_rate = rate
	if name == _asked:
		return _clip != &""
	return _start(name, blend, loop, length_of(name) * WALK_FROM if own_pace(name) > 0.0 and own_pace(_asked) <= 0.0 else 0.0)


## A clip begun again from its first frame even when it is already the current one.
func restart(name: String, rate: float = 1.0, blend: float = 0.1) -> bool:
	_rate = rate
	return _start(name, blend, false, 0.0)


func advance(delta: float) -> void:
	if _clip == &"":
		return
	_pos += delta * _rate
	_pos = fposmod(_pos, _length) if _loops else clampf(_pos, 0.0, _length - 0.002)
	_show(delta)


## Metres a second at which the feet of the clip stand still, where it was measured as the clip was made: the walks of the
## women. 0 for every other.
func own_pace(name: String) -> float:
	return float(player.get_animation(_names[name]).get_meta(&"mps", 0.0)) if _names.has(name) else 0.0


## Goes on from the place in its clip at which `other` is in its own.
func keep_step(other: CastAnim) -> void:
	_pos = other._pos / other._length * _length


## Pace that keeps feet from sliding: metres a second over what the clip strides at this size. A walk of the women
## carries its own speed, measured on each body when it was made (tools/ual_walk.py); all others are in data/enemies.json.
func stride_rate(name: String, ground_speed: float, size: float) -> float:
	var spec: Dictionary = EnemyTable.clip(name)
	if not _names.has(name):
		spec = EnemyTable.clip(str(spec.get("native", "")))
	var mps: float = float(spec.get("mps", 1.2))
	mps = own_pace(name) if own_pace(name) > 0.0 else mps
	return clampf(ground_speed / maxf(mps * size, 0.05), 0.35, 2.4)


## Lays the clip of `move` over its parts. `part` as in EnemyBrain.Part, `t` seconds into it.
func strike(move: EnemyMove, part: int, t: float, windup: float, recovery: float, delta: float) -> void:
	if _asked != move.clip + "!" + move.id:
		_start(move.clip, 0.14, false, 0.0)
		_asked = move.clip + "!" + move.id
	if _clip == &"":
		return
	var hold: float = move.hold
	var hit: float = move.hit
	if _native:
		var spec: Dictionary = EnemyTable.clip(str(EnemyTable.clip(move.clip).get("native", "")))
		hold = float(spec.get("hold", 0.22))
		hit = float(spec.get("hit", 0.4))
	var span: float = _length
	match part:
		EnemyBrain.Part.WINDUP:
			var raise: float = maxf(windup - SWING_SEC, 0.05)
			if t < raise:
				var u: float = clampf(t / (raise * 0.72), 0.0, 1.0)
				# a held weapon still creeps back, so the pose never freezes
				_pos = span * hold * (1.0 - (1.0 - u) * (1.0 - u)) * lerpf(0.94, 1.0, clampf(t / raise, 0.0, 1.0))
			else:
				var s: float = clampf((t - raise) / SWING_SEC, 0.0, 1.0)
				_pos = span * lerpf(hold, hit, s * s)
		EnemyBrain.Part.ACTIVE:
			_pos = minf(span * hit + t, span - 0.002)
		EnemyBrain.Part.RECOVERY:
			var rest: float = span * (1.0 - hit) - move.active
			_pos = minf(span * hit + move.active + t * maxf(rest / maxf(recovery, 0.1), 0.6), span - 0.002)
	_show(delta)


func _start(name: String, blend: float, loop: bool, at: float) -> bool:
	_asked = name
	_clip = resolve(name)
	_native = _clip != &"" and not _names.has(name)
	if _clip == &"":
		return false
	_length = maxf(player.get_animation(_clip).length, 0.05)
	_loops = loop
	_pos = at
	player.play(_clip, blend, 0.0)
	return true


func _show(delta: float) -> void:
	player.seek(clampf(_pos, 0.0, _length - 0.001), false)
	player.advance(delta)
