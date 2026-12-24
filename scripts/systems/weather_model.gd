class_name WeatherModel
extends RefCounted
## The weather as numbers (W-WEATHER): which state holds, what follows it and when, the eased values every
## state names, how wet the ground is and when lightning strikes. Pure: no nodes, no clock but the seconds it
## is handed, its own seeded generator. The same seed and the same steps give the same weather, so tests walk
## it by hand. The states live in data/weather.json; the Weather node turns the numbers into a sky.

const PATH := "res://data/weather.json"
## Every eased value and what it is when a state does not name it: the hour's own sky, untouched.
const DEFAULTS: Dictionary = {"cloud": 0.0, "cloud_dim": 1.0, "sun": 1.0, "moon": 1.0, "ambient": 1.0, "fog": 1.0,
		"grey": 0.0, "dim": 1.0, "wind": 1.0, "rain": 0.0, "storm": 0.0}
## No two flashes closer than this, whatever the data says: lightning is rare, never a strobe.
const MIN_FLASH_GAP := 8.0
const STORM_FROM := 0.6
const DAY := 24.0

## False holds the present state for good (headless tests, a forced look); the values still ease.
var drift: bool = true
var state: String = "clear"
var wetness: float = 0.0
## 0..1, the brightness of the flash in the sky right now.
var flash: float = 0.0
var flashes: int = 0
## Counts up with every change of state, for whoever watches.
var changes: int = 0

var _states: Dictionary = {}
var _values: Dictionary = DEFAULTS.duplicate()
var _from: Dictionary = DEFAULTS.duplicate()
var _to: Dictionary = DEFAULTS.duplicate()
var _rng := RandomNumberGenerator.new()
var _start: String = "clear"
var _ease_sec: float = 55.0
var _eased: float = 1.0
var _left: float = 0.0
var _soak_sec: float = 45.0
var _dry_sec: float = 280.0
var _gap_min: float = 11.0
var _gap_max: float = 36.0
var _rise: float = 0.07
var _fall: float = 0.6
var _bolt_in: float = 0.0
var _since_flash: float = 1000.0
var _flash_age: float = -1.0


static func read(path: String = PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("WeatherModel: cannot read %s" % path)
	return {}


static func from_dict(data: Dictionary, seed_value: int) -> WeatherModel:
	var model := WeatherModel.new()
	model._states = data.get("states", {})
	model._start = str(data.get("start", "clear"))
	model._ease_sec = maxf(float(data.get("ease_sec", 55.0)), 0.01)
	var wet: Dictionary = data.get("wet", {})
	model._soak_sec = maxf(float(wet.get("soak_sec", 45.0)), 0.01)
	model._dry_sec = maxf(float(wet.get("dry_sec", 280.0)), 0.01)
	var bolt: Dictionary = data.get("lightning", {})
	model._gap_min = maxf(float(bolt.get("min_gap", 11.0)), MIN_FLASH_GAP)
	model._gap_max = maxf(float(bolt.get("max_gap", 36.0)), model._gap_min)
	model._rise = maxf(float(bolt.get("rise", 0.07)), 0.01)
	model._fall = maxf(float(bolt.get("fall", 0.6)), 0.01)
	model.reseed(seed_value)
	return model


## Back to the first state with nothing wet, as on every load: the weather is never saved.
func reseed(seed_value: int) -> void:
	_rng.seed = seed_value
	state = _start if _states.has(_start) else "clear"
	_to = _targets(state)
	_from = _to.duplicate()
	_values = _to.duplicate()
	_eased = 1.0
	_left = _hold(state)
	wetness = 0.0
	flash = 0.0
	flashes = 0
	changes = 0
	_flash_age = -1.0
	_since_flash = 1000.0
	_bolt_in = _rng.randf_range(_gap_min, _gap_max) * 0.5


func state_ids() -> Array[String]:
	var out: Array[String] = []
	for id: Variant in _states.keys():
		out.append(str(id))
	return out


func value(key: String) -> float:
	return _values[key]


func target(key: String) -> float:
	return _to[key]


func seconds_left() -> float:
	return _left


## Goes to a state now. `instant` skips the easing (a picture, a test); otherwise it eases as any change does.
func force(id: String, instant: bool = false) -> bool:
	if not _states.has(id):
		push_warning("WeatherModel: no state '%s'" % id)
		return false
	_enter(id)
	if instant:
		_eased = 1.0
		_values = _to.duplicate()
		wetness = 1.0 if float(_to["rain"]) > 0.0 else wetness
	return true


## One step of `delta` seconds at `hour` of the day.
func advance(delta: float, hour: float) -> void:
	if delta <= 0.0:
		return
	if drift:
		_left -= delta
		if _left <= 0.0 or not _allowed(state, hour):
			_enter(_choose(hour))
	if _eased < 1.0:
		_eased = minf(_eased + delta / _ease_sec, 1.0)
		var t: float = smoothstep(0.0, 1.0, _eased)
		for key: String in DEFAULTS:
			_values[key] = lerpf(_from[key], _to[key], t) if _eased < 1.0 else float(_to[key])
	var rain: float = _values["rain"]
	if rain > 0.02:
		wetness = minf(wetness + rain * delta / _soak_sec, 1.0)
	else:
		wetness = maxf(wetness - delta / _dry_sec, 0.0)
	_lightning(delta)


static func flash_shape(age: float, rise: float, fall: float) -> float:
	if age < 0.0 or age >= rise + fall:
		return 0.0
	if age < rise:
		return age / rise
	var t: float = 1.0 - (age - rise) / fall
	return t * t


func _lightning(delta: float) -> void:
	_since_flash += delta
	if _flash_age >= 0.0:
		_flash_age += delta
		flash = flash_shape(_flash_age, _rise, _fall)
		if _flash_age >= _rise + _fall:
			_flash_age = -1.0
			flash = 0.0
	if float(_values["storm"]) < STORM_FROM:
		return
	_bolt_in -= delta
	if _bolt_in <= 0.0 and _since_flash >= MIN_FLASH_GAP and _flash_age < 0.0:
		_flash_age = 0.0
		_since_flash = 0.0
		flashes += 1
		_bolt_in = _rng.randf_range(_gap_min, _gap_max)


func _enter(id: String) -> void:
	state = id
	changes += 1
	_from = _values.duplicate()
	_to = _targets(id)
	_eased = 0.0
	_left = _hold(id)


func _targets(id: String) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate()
	var row: Dictionary = _states.get(id, {})
	for key: String in DEFAULTS:
		if row.has(key):
			out[key] = float(row[key])
	return out


func _hold(id: String) -> float:
	var span: Array = (_states.get(id, {}) as Dictionary).get("seconds", [240.0, 480.0])
	return _rng.randf_range(float(span[0]), maxf(float(span[1]), float(span[0])))


func _allowed(id: String, hour: float) -> bool:
	var row: Dictionary = _states.get(id, {})
	if not row.has("hours"):
		return true
	var span: Array = row["hours"]
	var h: float = fposmod(hour, DAY)
	var from: float = float(span[0])
	var to: float = float(span[1])
	return (h >= from and h <= to) if from <= to else (h >= from or h <= to)


func _choose(hour: float) -> String:
	var next: Dictionary = (_states.get(state, {}) as Dictionary).get("next", {})
	var total: float = 0.0
	for id: Variant in next.keys():
		if _states.has(id) and _allowed(str(id), hour):
			total += maxf(float(next[id]), 0.0)
	if total <= 0.0:
		return _start if _allowed(_start, hour) else state
	var pick: float = _rng.randf() * total
	for id: Variant in next.keys():
		if not _states.has(id) or not _allowed(str(id), hour):
			continue
		pick -= maxf(float(next[id]), 0.0)
		if pick <= 0.0:
			return str(id)
	return state
