extends CharacterBody3D
class_name Boat
## A moored skiff (W22-D): the safe, fast way over deep water. The player boards it on E (a Mount child,
## an Interactable like a chest's), steers it with the ordinary move input and steps off on E again. It is
## a CharacterBody3D in floating mode on the world layer: the hull collides with banks and the player
## walking past bumps into it rather than through it, but it is never a platform -- the rider is pinned to
## the seat by PlayerController, which is what makes "no sliding off, no falling through" true by
## construction rather than by physics.
##
## It floats: every frame the keel seeks `draft` under the Water's surface here (plus a slow bob), so a
## river's slope and the sea's one level are the same code. It refuses land: before it moves, a ray at the
## bow finds the ground and the hull only advances while the water ahead is at least `min_depth` deep, a
## number inside the wade band -- so the boat always stops where the rider can step out and wade ashore,
## and never climbs a beach. Stepping off looks for a shore within `dismount_reach` of the four sides and
## takes the shallowest; with deep water all round the rider goes into the water alongside, swimming, which
## is a choice the game lets them make.
##
## Tuning is data/boat.json over DEFAULTS (PlayerSwim.load_tuning). Where the skiff is moored is a site,
## not a number here: Wave 2 places it on the Vale's south shore.

signal boarded(who: Node)
signal left(who: Node)
## The bow met water too shallow to go on: the hull has stopped against a shore.
signal grounded()

const PATH := "res://data/boat.json"
const GROUP := &"boat"
const WORLD_LAYER := 1
## How hard the keel is pulled to its float line, and the most it may move up or down in a second doing it.
const FLOAT_SPEED_CAP := 3.0
## Only these keys are read from the file, so a `_comment` can never become configuration.
const DEFAULTS := {
	"max_speed": 6.0,
	"reverse_speed": 2.0,
	"acceleration": 3.0,
	"drag": 3.0,
	"turn_rate": 1.5,
	"draft": 0.3,
	"min_depth": 0.7,
	"probe_ahead": 2.0,
	"probe_depth": 12.0,
	"buoyancy_gain": 4.0,
	"bob_amplitude": 0.05,
	"bob_hz": 0.3,
	"hull": [1.5, 0.7, 3.6],
	"seat": [0.0, 0.45, 0.3],
	"dismount_reach": 1.6,
	"prompt": "Board the skiff",
}
## A shore the rider may step up onto from the seat: higher than this is a cliff, not a landing.
const MAX_LANDING_RISE := 1.2

@export_file("*.json") var tuning_path: String = PATH

var max_speed: float = DEFAULTS["max_speed"]
var reverse_speed: float = DEFAULTS["reverse_speed"]
var acceleration: float = DEFAULTS["acceleration"]
var drag: float = DEFAULTS["drag"]
var turn_rate: float = DEFAULTS["turn_rate"]
var draft: float = DEFAULTS["draft"]
var min_depth: float = DEFAULTS["min_depth"]
var probe_ahead: float = DEFAULTS["probe_ahead"]
var probe_depth: float = DEFAULTS["probe_depth"]
var buoyancy_gain: float = DEFAULTS["buoyancy_gain"]
var bob_amplitude: float = DEFAULTS["bob_amplitude"]
var bob_hz: float = DEFAULTS["bob_hz"]
## Beam (x), height (y) and length (z): the hull runs along its own Z, bow toward -Z like the player.
var hull: Vector3 = Vector3(1.5, 0.7, 3.6)
var seat: Vector3 = Vector3(0.0, 0.45, 0.3)
var dismount_reach: float = DEFAULTS["dismount_reach"]
var prompt: String = DEFAULTS["prompt"]

var _water: Water = null
var _rider: Node = null
var _speed: float = 0.0
var _bob_t: float = 0.0
var _aground: bool = false
var _probe: RayCast3D = null
var _mount: Mount = null


## The E target. Boarding is the whole interaction; the base class handles focus, prompt and refusal.
class Mount extends Interactable:
	func _on_interact(who: Node) -> void:
		var boat: Boat = get_parent() as Boat
		if boat != null:
			boat.board(who)


func _ready() -> void:
	apply(load_tuning(tuning_path))
	motion_mode = MOTION_MODE_FLOATING
	collision_layer = WORLD_LAYER
	collision_mask = WORLD_LAYER
	add_to_group(GROUP)
	if get_node_or_null(^"Hull") == null:
		_build_hull()
	_probe = RayCast3D.new()
	_probe.name = "Probe"
	_probe.enabled = false
	_probe.collision_mask = WORLD_LAYER
	_probe.exclude_parent = true
	_probe.target_position = Vector3(0.0, -probe_depth, 0.0)
	add_child(_probe)
	_mount = Mount.new()
	_mount.name = "Mount"
	_mount.prompt = prompt
	var reach := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = hull + Vector3(1.2, 1.4, 1.2)
	reach.shape = box
	reach.position = Vector3(0.0, hull.y * 0.5, 0.0)
	_mount.add_child(reach)
	add_child(_mount)


static func load_tuning(path: String = PATH, report_errors: bool = true) -> Dictionary:
	return PlayerSwim.load_tuning(path, DEFAULTS, "Boat", report_errors)


func apply(tuning: Dictionary) -> void:
	max_speed = float(tuning.get("max_speed", max_speed))
	reverse_speed = float(tuning.get("reverse_speed", reverse_speed))
	acceleration = float(tuning.get("acceleration", acceleration))
	drag = float(tuning.get("drag", drag))
	turn_rate = float(tuning.get("turn_rate", turn_rate))
	draft = float(tuning.get("draft", draft))
	min_depth = float(tuning.get("min_depth", min_depth))
	probe_ahead = float(tuning.get("probe_ahead", probe_ahead))
	probe_depth = float(tuning.get("probe_depth", probe_depth))
	buoyancy_gain = float(tuning.get("buoyancy_gain", buoyancy_gain))
	bob_amplitude = float(tuning.get("bob_amplitude", bob_amplitude))
	bob_hz = float(tuning.get("bob_hz", bob_hz))
	hull = _vec3(tuning.get("hull", null), hull)
	seat = _vec3(tuning.get("seat", null), seat)
	dismount_reach = float(tuning.get("dismount_reach", dismount_reach))
	prompt = str(tuning.get("prompt", prompt))


static func _vec3(raw: Variant, fallback: Vector3) -> Vector3:
	if raw is Array and (raw as Array).size() == 3:
		return Vector3(float((raw as Array)[0]), float((raw as Array)[1]), float((raw as Array)[2]))
	return fallback


func set_water(water: Water) -> void:
	_water = water


func rider() -> Node:
	return _rider


func is_ridden() -> bool:
	return _rider != null


func speed() -> float:
	return _speed


## Where the rider stands, in the world: the seat carried by the hull's transform.
func seat_position() -> Vector3:
	return seat_of(_hull_transform(), seat)


# The hull in the world. The runner has no tree, where a global transform cannot be read, so there the
# parents' transforms are multiplied by hand: a boat with no parent is its own world, and a boat under a
# turned parent (a prop under its site's root, S0-R) is turned with it.
func _hull_transform() -> Transform3D:
	return global_transform if is_inside_tree() else _parent_transform() * transform


func _parent_transform() -> Transform3D:
	var parent: Node3D = get_parent() as Node3D
	if parent == null:
		return Transform3D.IDENTITY
	if is_inside_tree():
		return parent.global_transform
	var out: Transform3D = Transform3D.IDENTITY
	while parent != null:
		out = parent.transform * out
		parent = parent.get_parent() as Node3D
	return out


## The hull's yaw in the WORLD, which is the frame the rider's wish and the heading are in. Not rotation.y:
## that is relative to the parent, and a moored skiff's parent is its site, which is turned to face its
## river (S0-R: under the hanging bridge's 165.8 degrees the hull settled 120 degrees off the helm).
func world_yaw() -> float:
	return _hull_transform().basis.get_euler().y


## One frame of turning toward a world-space wish. The ease is done on the world yaw; what is written back
## is that yaw less the parent's, which is what rotation.y means.
func turn(wish: Vector3, delta: float) -> void:
	var yaw: float = PlayerMotion.turn_toward(world_yaw(), wish, turn_rate, delta)
	rotation.y = yaw - _parent_transform().basis.get_euler().y


static func seat_of(hull_transform: Transform3D, seat_local: Vector3) -> Vector3:
	return hull_transform * seat_local


## Take a rider aboard. The rider's own `board` may refuse (mid-roll, dead); then nothing changes.
func board(who: Node) -> bool:
	if who == null or _rider != null:
		return false
	if who.has_method(&"board") and not who.board(self):
		return false
	_rider = who
	_speed = 0.0
	if _mount != null:
		_mount.prompt = ""
	boarded.emit(who)
	return true


## Put the rider off and say where: the shallowest shore within reach, or the water alongside, or (with no
## water under the hull at all) the seat itself, where they stand on the deck as an ordinary body.
func leave() -> Vector3:
	var who: Node = _rider
	_rider = null
	_speed = 0.0
	if _mount != null:
		_mount.prompt = prompt
	var landing: Vector3 = _landing()
	if who != null:
		left.emit(who)
	return landing


## One frame of steering under the rider's camera-relative wish. Forward of the hull is -Z, as the player's
## is. The hull turns toward the wish and runs ahead by how far the wish agrees with its heading; a wish
## mostly astern backs it up instead of spinning it round. Then the land rule, the float and the move.
func drive(wish: Vector3, delta: float) -> void:
	var forward: Vector3 = heading()
	var throttle: float = throttle_for(forward, wish)
	if PlayerMotion.has_input(wish) and throttle > -0.5:
		turn(wish, delta)
		forward = heading()
	_speed = next_speed(_speed, throttle, max_speed, reverse_speed, acceleration, drag, delta)
	_apply_land_rule(forward)
	_move(forward, delta)


func _physics_process(delta: float) -> void:
	if _rider != null:
		return
	_speed = next_speed(_speed, 0.0, max_speed, reverse_speed, acceleration, drag, delta)
	_move(heading(), delta)


func heading() -> Vector3:
	var f: Vector3 = -_hull_transform().basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


## How much of the wish points along the heading: 1 straight ahead, -1 straight astern, 0 abeam or idle.
static func throttle_for(forward: Vector3, wish: Vector3) -> float:
	if not PlayerMotion.has_input(wish):
		return 0.0
	var flat := Vector3(wish.x, 0.0, wish.z).normalized()
	return clampf(Vector3(forward.x, 0.0, forward.z).normalized().dot(flat), -1.0, 1.0)


## The hull's speed next frame: toward throttle * max (or * reverse astern) at `accel`, toward rest at
## `drag` when there is no throttle. Reverse is capped at the reverse speed however hard it is asked for.
static func next_speed(current: float, throttle: float, max_ahead: float, max_astern: float, accel: float, slow: float, delta: float) -> float:
	var target: float = throttle * (max_ahead if throttle > 0.0 else max_astern)
	var rate: float = accel if absf(throttle) > 0.001 else slow
	return move_toward(current, target, rate * delta)


## The land rule: the bow may advance only over water at least `min_depth` deep. No water at all (-INF)
## is land; a bottomless reading (INF, the ray found no bed) is open sea.
static func may_advance(depth_ahead: float, minimum: float) -> bool:
	return depth_ahead >= minimum


## The shore to step onto from a set of probed points, each {"at": Vector3 on the ground, "depth": water
## over it (-INF for dry ground), "rise": how far that ground stands above the hull}: the shallowest that
## is not swimming water and not a cliff. Empty when every side is deep or too high.
static func pick_landing(spots: Array[Dictionary], swim_depth: float, max_rise: float) -> Dictionary:
	var best: Dictionary = {}
	for spot: Dictionary in spots:
		var depth: float = float(spot.get("depth", INF))
		if depth > swim_depth or float(spot.get("rise", 0.0)) > max_rise:
			continue
		if best.is_empty() or depth < float(best["depth"]):
			best = spot
	return best


func _apply_land_rule(forward: Vector3) -> void:
	if is_zero_approx(_speed):
		_aground = false
		return
	var ahead: Vector3 = global_position + forward * signf(_speed) * (hull.z * 0.5 + probe_ahead)
	if may_advance(depth_at(ahead.x, ahead.z), min_depth):
		_aground = false
		return
	_speed = 0.0
	if not _aground:
		_aground = true
		grounded.emit()


func _move(forward: Vector3, delta: float) -> void:
	var at: Vector3 = global_position
	var surface: float = surface_at(at.x, at.z)
	var target_y: float
	if surface == -INF:
		var ground: float = ground_at(at.x, at.z, at.y + 2.0)
		target_y = at.y if ground == -INF else ground + 0.05
	else:
		_bob_t += delta
		target_y = surface - draft + sin(_bob_t * TAU * bob_hz) * bob_amplitude
	velocity.y = clampf((target_y - at.y) * buoyancy_gain, -FLOAT_SPEED_CAP, FLOAT_SPEED_CAP)
	velocity.x = forward.x * _speed
	velocity.z = forward.z * _speed
	move_and_slide()


## The water surface over a point, -INF where there is none. The Water is found by group when not set.
func surface_at(x: float, z: float) -> float:
	if _water == null or not is_instance_valid(_water):
		_water = Water.find(self)
		if _water == null:
			return -INF
	return _water.surface_level_at(x, z)


## The ground under a point, found by the probe ray cast down from `from_y`; -INF when nothing is hit
## (or there is no tree to cast in).
func ground_at(x: float, z: float, from_y: float) -> float:
	if _probe == null or not is_inside_tree():
		return -INF
	_probe.global_position = Vector3(x, from_y, z)
	_probe.force_raycast_update()
	return _probe.get_collision_point().y if _probe.is_colliding() else -INF


## Metres of water over the ground at a point: -INF for no water, INF for water with no bed in reach.
func depth_at(x: float, z: float) -> float:
	var surface: float = surface_at(x, z)
	if surface == -INF:
		return -INF
	var ground: float = ground_at(x, z, surface + 1.0)
	return INF if ground == -INF else surface - ground


func _landing() -> Vector3:
	var at: Vector3 = _hull_transform().origin
	var forward: Vector3 = heading()
	var side: Vector3 = forward.cross(Vector3.UP)
	var spots: Array[Dictionary] = []
	for offset: Vector3 in [
			forward * (hull.z * 0.5 + dismount_reach), -forward * (hull.z * 0.5 + dismount_reach),
			side * (hull.x * 0.5 + dismount_reach), -side * (hull.x * 0.5 + dismount_reach)]:
		var p: Vector3 = at + offset
		var surface: float = surface_at(p.x, p.z)
		var ground: float = ground_at(p.x, p.z, (at.y if surface == -INF else surface) + MAX_LANDING_RISE + 1.0)
		if ground == -INF:
			continue
		spots.append({"at": Vector3(p.x, ground + 0.05, p.z), "depth": -INF if surface == -INF else surface - ground, "rise": ground - at.y})
	var shore: Dictionary = pick_landing(spots, Water.SWIM_DEPTH, MAX_LANDING_RISE)
	if not shore.is_empty():
		return shore["at"]
	var surface_here: float = surface_at(at.x, at.z)
	if surface_here == -INF:
		return seat_position()
	# Deep water all round: into the sea alongside, hanging at the swim line so the swim starts at once.
	var beside: Vector3 = at + side * (hull.x * 0.5 + 0.6)
	return Vector3(beside.x, surface_here - Water.SWIM_DEPTH - 0.05, beside.z)


## A plank hull from boxes, so the scene holds no binary: a bottom, two gunwales, a thwart to stand by.
func _build_hull() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.22, 0.15)
	wood.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.17, 0.12, 0.09)
	dark.roughness = 0.95
	var root := Node3D.new()
	root.name = "Hull"
	add_child(root)
	var bottom_h: float = 0.14
	_plank(root, Vector3(hull.x * 0.8, bottom_h, hull.z * 0.92), Vector3(0.0, bottom_h * 0.5, 0.0), dark)
	var wall_h: float = hull.y - bottom_h
	var wall_t: float = 0.09
	# Gunwales along the length, a transom at each end, and a thwart across the beam behind the seat.
	_plank(root, Vector3(wall_t, wall_h, hull.z), Vector3(hull.x * 0.5 - wall_t * 0.5, bottom_h + wall_h * 0.5, 0.0), wood)
	_plank(root, Vector3(wall_t, wall_h, hull.z), Vector3(-hull.x * 0.5 + wall_t * 0.5, bottom_h + wall_h * 0.5, 0.0), wood)
	_plank(root, Vector3(hull.x, wall_h, wall_t), Vector3(0.0, bottom_h + wall_h * 0.5, hull.z * 0.5 - wall_t * 0.5), wood)
	_plank(root, Vector3(hull.x, wall_h, wall_t), Vector3(0.0, bottom_h + wall_h * 0.5, -hull.z * 0.5 + wall_t * 0.5), wood)
	_plank(root, Vector3(hull.x * 0.8, 0.05, 0.3), Vector3(0.0, hull.y * 0.6, hull.z * 0.3), wood)
	var shape := CollisionShape3D.new()
	shape.name = "HullShape"
	var box := BoxShape3D.new()
	box.size = hull
	shape.shape = box
	shape.position = Vector3(0.0, hull.y * 0.5, 0.0)
	add_child(shape)


static func _plank(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	m.mesh = box
	m.material_override = material
	m.position = at
	parent.add_child(m)
