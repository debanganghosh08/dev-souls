extends RefCounted
## W33. A small dare of a playful woman, watched from frame to frame: stand quite still, jump three times, walk once
## round her, or turn your back and do not peep. step() answers "" while it goes on, then "won" or "lost". Plain places in
## the world: him at `at`, her at `her`, and which way he faces.

const GRACE := 1.2
const STILL_SEC := 5.0
const BACK_SEC := 5.0
const MOVED := 0.35
const LEFT := 6.5
const SECONDS: Dictionary = {"still": 9.0, "jump": 14.0, "round": 24.0, "back": 16.0}
const JUMPS := 3
const ONCE_ROUND := 5.6 ## radians: near enough to a whole ring

var kind: String
var _clock: float = 0.0
var _from: Vector3
var _jumps: int = 0
var _turned: float = 0.0
var _bearing: float = 0.0
var _away_sec: float = 0.0


func _init(what: String, at: Vector3, her: Vector3) -> void:
	kind = what
	_from = at
	_bearing = _angle(at, her)


## He jumped (the player's own signal).
func hop() -> void:
	_jumps += 1


static func _angle(at: Vector3, her: Vector3) -> float:
	return atan2(at.x - her.x, at.z - her.z)


func step(delta: float, at: Vector3, her: Vector3, faces: Vector3) -> String:
	_clock += delta
	var to := Vector2(her.x - at.x, her.z - at.z)
	if to.length() > LEFT or _clock > float(SECONDS[kind]):
		return "lost"
	match kind:
		"still":
			if _clock < GRACE:
				_from = at
			elif at.distance_to(_from) > MOVED:
				return "lost"
			elif _clock > GRACE + STILL_SEC:
				return "won"
		"jump":
			return "won" if _jumps >= JUMPS else ""
		"round":
			var now: float = _angle(at, her)
			_turned += wrapf(now - _bearing, -PI, PI)
			_bearing = now
			return "won" if absf(_turned) > ONCE_ROUND else ""
		"back":
			var facing := Vector2(faces.x, faces.z).normalized()
			var toward: float = facing.dot(to.normalized())
			if toward < -0.35:
				_away_sec += delta
				return "won" if _away_sec > BACK_SEC else ""
			if toward > 0.35 and _away_sec > 0.6:
				return "lost"
	return ""
