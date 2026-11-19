extends RefCounted
class_name PlayerSwim
## The water verbs (W22-D): which depth band the player is in, what it costs and what it does to a fall.
## Pure state like PlayerJump and PlayerDodge: no node access, so every rule is unit-testable. The bands are
## the contract in docs/PLAN_W22.md section 3 and are constants here, never data: another builder's placement
## filters are coded against the same two numbers, and a tuning file that moved them would move only ours.
##
##   depth at feet < WADE_DEPTH      walk  -- dry rules
##   WADE_DEPTH .. SWIM_DEPTH        wade  -- slower, no stamina cost
##   > SWIM_DEPTH                    swim  -- held at the surface, slower, stamina drains every second
##   swimming at 0 stamina           drowning -- damage over time; stops the moment the floor takes you back
##
## "Depth at feet" is the water surface minus the body's own position, so it needs no ground probe: a body
## standing on a bank measures the water over its boots, and a body held at the surface by `float_speed`
## measures how deep it hangs. A swimmer stays a swimmer until the floor takes them (hysteresis), so a body
## bobbing or clambering through the 1.4 m line does not flicker between states.

enum Band { WALK, WADE, SWIM }

## The depth-band contract (metres of water over the feet). Water.WADE_DEPTH is the same number.
const WADE_DEPTH := 0.5
const SWIM_DEPTH := 1.4

const PATH := "res://data/swim.json"
## Only these keys are read from the file, so a `_comment` can never become configuration.
const DEFAULTS := {
	"float_depth": 1.4,            # metres the feet hang under the surface while swimming
	"wade_speed": 2.8,
	"swim_speed": 2.4,
	"exhausted_speed": 1.5,        # swim speed once drowning: still moving, barely
	"swim_acceleration": 6.0,
	"swim_friction": 4.0,
	"stamina_drain_per_sec": 2.5,
	"drown_damage_per_sec": 10.0,
	"buoyancy_gain": 3.0,          # vertical m/s per metre off the float line
	"rise_speed": 2.5,
	"sink_speed": 1.5,
	"plunge_speed": 4.0,           # the fastest a body may still be falling the frame it starts to swim
	"water_drag": 12.0,            # m/s^2 at which vertical speed bends toward the buoyancy target
	"climb_out_height": 2.4,       # highest lip a swimmer can haul out onto (float depth + a jump)
	"fall_cushion_per_metre": 6.0, # metres of drop forgiven per metre of water landed in
	"swim_pitch_max_deg": -10.0,   # camera may not look up past this while swimming (keeps it above the water)
}

var float_depth: float = DEFAULTS["float_depth"]
var wade_speed: float = DEFAULTS["wade_speed"]
var swim_speed: float = DEFAULTS["swim_speed"]
var exhausted_speed: float = DEFAULTS["exhausted_speed"]
var swim_acceleration: float = DEFAULTS["swim_acceleration"]
var swim_friction: float = DEFAULTS["swim_friction"]
var stamina_drain_per_sec: float = DEFAULTS["stamina_drain_per_sec"]
var drown_damage_per_sec: float = DEFAULTS["drown_damage_per_sec"]
var buoyancy_gain: float = DEFAULTS["buoyancy_gain"]
var rise_speed: float = DEFAULTS["rise_speed"]
var sink_speed: float = DEFAULTS["sink_speed"]
var plunge_speed: float = DEFAULTS["plunge_speed"]
var water_drag: float = DEFAULTS["water_drag"]
var climb_out_height: float = DEFAULTS["climb_out_height"]
var fall_cushion_per_metre: float = DEFAULTS["fall_cushion_per_metre"]
var swim_pitch_max_deg: float = DEFAULTS["swim_pitch_max_deg"]

var band: Band = Band.WALK
## Water over the feet this frame; -INF when there is no water here at all.
var depth: float = -INF
## The surface's height this frame; -INF when there is no water here.
var surface: float = -INF
var drowning: bool = false


## Tuning from a JSON file over `defaults`, key by key, each value coerced to the type of its default
## (float, [float, ...] or String). A missing or malformed file reports and yields the defaults, so bad
## tuning data can never take the swim or the boat out of the game (same contract as Hearth.load_from).
static func load_tuning(path: String, defaults: Dictionary, label: String, report_errors: bool = true) -> Dictionary:
	var out: Dictionary = defaults.duplicate(true)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		if report_errors:
			push_error("%s: cannot open %s (%s); using built-in defaults" % [label, path, error_string(FileAccess.get_open_error())])
		return out
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not (json.data is Dictionary):
		if report_errors:
			push_error("%s: bad JSON in %s line %d: %s; using built-in defaults" % [label, path, json.get_error_line(), json.get_error_message()])
		return out
	var data: Dictionary = json.data
	for key: Variant in data.keys():
		var name: String = str(key)
		if not defaults.has(name):
			continue
		var fallback: Variant = defaults[name]
		var raw: Variant = data[key]
		if fallback is float or fallback is int:
			if raw is float or raw is int:
				out[name] = float(raw)
		elif fallback is Array:
			if raw is Array and (raw as Array).size() == (fallback as Array).size():
				var row: Array = []
				var ok: bool = true
				for v: Variant in (raw as Array):
					ok = ok and (v is float or v is int)
					row.append(float(v) if (v is float or v is int) else 0.0)
				if ok:
					out[name] = row
		elif fallback is String:
			out[name] = str(raw)
	return out


func apply(tuning: Dictionary) -> void:
	float_depth = float(tuning.get("float_depth", float_depth))
	wade_speed = float(tuning.get("wade_speed", wade_speed))
	swim_speed = float(tuning.get("swim_speed", swim_speed))
	exhausted_speed = float(tuning.get("exhausted_speed", exhausted_speed))
	swim_acceleration = float(tuning.get("swim_acceleration", swim_acceleration))
	swim_friction = float(tuning.get("swim_friction", swim_friction))
	stamina_drain_per_sec = float(tuning.get("stamina_drain_per_sec", stamina_drain_per_sec))
	drown_damage_per_sec = float(tuning.get("drown_damage_per_sec", drown_damage_per_sec))
	buoyancy_gain = float(tuning.get("buoyancy_gain", buoyancy_gain))
	rise_speed = float(tuning.get("rise_speed", rise_speed))
	sink_speed = float(tuning.get("sink_speed", sink_speed))
	plunge_speed = float(tuning.get("plunge_speed", plunge_speed))
	water_drag = float(tuning.get("water_drag", water_drag))
	climb_out_height = float(tuning.get("climb_out_height", climb_out_height))
	fall_cushion_per_metre = float(tuning.get("fall_cushion_per_metre", fall_cushion_per_metre))
	swim_pitch_max_deg = float(tuning.get("swim_pitch_max_deg", swim_pitch_max_deg))


## The band for a depth, given whether the floor holds the body and whether it was swimming already. The
## two thresholds are the contract: 0.5 is wading, 1.4 is still wading, anything over 1.4 swims. A swimmer
## off the floor stays swimming while any water is over the feet, so bobbing or hauling out does not flicker.
static func band_for(depth_at_feet: float, on_floor: bool, swimming: bool) -> Band:
	if depth_at_feet > SWIM_DEPTH:
		return Band.SWIM
	if swimming and not on_floor and depth_at_feet > 0.0:
		return Band.SWIM
	if depth_at_feet >= WADE_DEPTH:
		return Band.WADE
	return Band.WALK


## Once per physics frame. Returns true on the frame the body starts swimming.
func update(depth_at_feet: float, on_floor: bool) -> bool:
	var was: Band = band
	depth = depth_at_feet
	band = band_for(depth_at_feet, on_floor, was == Band.SWIM)
	if band != Band.SWIM:
		drowning = false
	return band == Band.SWIM and was != Band.SWIM


func reset() -> void:
	band = Band.WALK
	depth = -INF
	surface = -INF
	drowning = false


func in_water() -> bool:
	return band != Band.WALK


func swimming() -> bool:
	return band == Band.SWIM


## Horizontal target speed in the water: wading is slower than walking, swimming slower still, and a
## drowning swimmer barely moves -- but still moves, so a bad crossing can be turned back from.
func speed() -> float:
	match band:
		Band.WADE:
			return wade_speed
		Band.SWIM:
			return exhausted_speed if drowning else swim_speed
	return 0.0


## Vertical speed for a swimmer: a proportional pull toward the float line (feet `hang` under the
## surface), capped at rise/sink speeds, which the current vertical speed bends toward at `drag`.
## Replaces gravity while swimming, so a body that fell in rises back and one that is pushed down sinks back.
static func float_speed(vertical: float, feet_y: float, surface_y: float, hang: float, gain: float,
		rise: float, sink: float, drag: float, delta: float) -> float:
	var target_y: float = surface_y - hang
	var want: float = clampf((target_y - feet_y) * gain, -absf(sink), absf(rise))
	return move_toward(vertical, want, absf(drag) * delta)


func float_speed_for(vertical: float, feet_y: float, delta: float) -> float:
	return float_speed(vertical, feet_y, surface, float_depth, buoyancy_gain, rise_speed, sink_speed, water_drag, delta)


## A landing in water forgives `per_metre` metres of drop for every metre of water over the feet. Dry
## ground (depth <= 0, or no water at all) forgives nothing.
static func cushioned_drop(drop: float, depth_at_feet: float, per_metre: float) -> float:
	if not (depth_at_feet > 0.0):
		return drop
	return maxf(drop - depth_at_feet * per_metre, 0.0)


## How far a full gauge carries a swimmer before the drowning starts, and how far the drowning then
## carries them before the health is gone: the numbers the crossings are laid out against.
static func reach(stamina: float, drain_per_sec: float, swim: float, health: float, damage_per_sec: float, exhausted: float) -> Dictionary:
	var swim_seconds: float = INF if drain_per_sec <= 0.0 else stamina / drain_per_sec
	var drown_seconds: float = INF if damage_per_sec <= 0.0 else health / damage_per_sec
	return {
		"swim_seconds": swim_seconds,
		"swim_metres": swim_seconds * swim,
		"drown_seconds": drown_seconds,
		"drown_metres": drown_seconds * exhausted,
		"total_metres": swim_seconds * swim + drown_seconds * exhausted,
	}
