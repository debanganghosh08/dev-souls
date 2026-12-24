extends RefCounted
## The player's own body, when the camera is pushed up against it (a wall behind, a low passage): it thins out as the
## lens comes near and at arm's length only its shadow is left, so nobody fights looking at the inside of a hood.
## Whatever is worn or held counts; it is gathered again every so often, for armour is changed and torches are lit.

## Metres from the lens to the line of the body: solid from SOLID out, gone from GONE in.
const SOLID := 1.05
const GONE := 0.58
const GATHER_EVERY := 0.5
const FOOT := 0.25
const CROWN := 1.7

var _parts: Dictionary = {} # GeometryInstance3D -> the shadow setting it came with
var _wait: float = 0.0
var _shown: float = 1.0


## `skip` is the camera's own branch. Costs one distance a frame while the camera is where it should be.
func update(body: Node3D, eye: Vector3, delta: float, skip: Node) -> void:
	var want: float = share(eye - body.global_position)
	if want >= 1.0 and _shown >= 1.0:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = GATHER_EVERY
		_gather(body, skip)
	# Out of the picture at once, back into it gently.
	_shown = want if want < _shown else move_toward(_shown, want, delta * 5.0)
	_apply(_shown)
	if _shown >= 1.0:
		_parts.clear()
		_wait = 0.0


func shown() -> float:
	return _shown


## How solid the body is for a lens at `off` from its feet: 1 solid, 0 gone. Pure, for tests.
static func share(off: Vector3) -> float:
	var nearest := Vector3(0.0, clampf(off.y, FOOT, CROWN), 0.0)
	return smoothstep(GONE, SOLID, off.distance_to(nearest))


func _gather(node: Node, skip: Node) -> void:
	for child: Node in node.get_children():
		if child == skip:
			continue
		if child is GeometryInstance3D and not _parts.has(child):
			_parts[child] = (child as GeometryInstance3D).cast_shadow
		_gather(child, skip)


func _apply(solid: float) -> void:
	for key: Variant in _parts.keys():
		if not is_instance_valid(key):
			_parts.erase(key)
			continue
		var part: GeometryInstance3D = key
		var kept: int = _parts[key]
		part.transparency = 0.0 if solid >= 1.0 else clampf(1.0 - solid, 0.0, 0.98)
		# Hidden outright at the end: a body at 2 % still costs a full pass over the screen.
		if solid < 0.03:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if kept != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else kept
		else:
			part.cast_shadow = kept as GeometryInstance3D.ShadowCastingSetting
