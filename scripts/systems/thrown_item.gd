extends Node3D
## A thrown knife or fire pot in flight (I-ITEMS). No physics body: it steps its own arc and casts a ray along
## each step, so it cannot tunnel through a wolf and costs nothing when it is gone. It leads its throw toward
## a target near the line it was thrown on; without one it flies where the camera looks.

const Models := preload("res://scripts/systems/item_models.gd")
const GRAVITY := 11.0
const LIFETIME := 5.0
const HIT_MASK := 1 | 24  # world | enemy | animal
const AIM_RANGE := 22.0
const AIM_DEG := 24.0
const DEFAULT_LOB_DEG := 9.0
const BURST_SECONDS := 0.9

var _use: Dictionary = {}
var _thrower: Node3D = null
var _velocity: Vector3 = Vector3.ZERO
var _left: float = LIFETIME
var _model: Node3D = null
var _spent: bool = false


func setup(id: StringName, definition: Dictionary, thrower: Node3D) -> void:
	name = "Thrown"
	_use = definition.get("use", {})
	_thrower = thrower
	_model = Models.build(id, definition)
	add_child(_model)


func launch(from: Vector3, ahead: Vector3, speed: float) -> void:
	global_position = from
	var aim: Vector3 = Vector3(ahead.x, 0.0, ahead.z).normalized()
	aim = (aim + Vector3.UP * tan(deg_to_rad(DEFAULT_LOB_DEG))).normalized()
	var target: Node3D = _nearest_target(from, ahead)
	_velocity = aim * speed
	if target != null:
		_velocity = velocity_to(from, target.global_position + Vector3.UP * 0.6, speed)


## The flat-ish of the two throws at `speed` that pass through `to`; straight at it when it is out of range.
static func velocity_to(from: Vector3, to: Vector3, speed: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var x: float = flat.length()
	if x < 0.01:
		return (to - from).normalized() * speed
	var y: float = to.y - from.y
	var v2: float = speed * speed
	var root: float = v2 * v2 - GRAVITY * (GRAVITY * x * x + 2.0 * y * v2)
	if root < 0.0:
		return (to - from).normalized() * speed
	var angle: float = atan2(v2 - sqrt(root), GRAVITY * x)
	return flat / x * (cos(angle) * speed) + Vector3.UP * (sin(angle) * speed)


## Damage at `distance` from a burst: full inside a third of the radius, a third of it at the rim, then none.
static func burst_damage(damage: float, radius: float, distance: float) -> float:
	if radius <= 0.0 or distance > radius:
		return 0.0
	return damage * lerpf(1.0, 1.0 / 3.0, clampf((distance - radius / 3.0) / (radius * 2.0 / 3.0), 0.0, 1.0))


func _physics_process(delta: float) -> void:
	if _spent:
		return
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	_velocity.y -= GRAVITY * delta
	var from: Vector3 = global_position
	var to: Vector3 = from + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to, HIT_MASK)
	if _thrower is CollisionObject3D:
		query.exclude = [(_thrower as CollisionObject3D).get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit["position"]
		strike(hit["collider"])
		return
	global_position = to
	if _velocity.length_squared() > 0.01 and absf(_velocity.normalized().y) < 0.99:
		look_at(to + _velocity, Vector3.UP)
	_model.rotate_object_local(Vector3.RIGHT, -delta * (18.0 if float(_use.get("radius", 0.0)) <= 0.0 else 6.0))


## Ends the flight on `body` (which may be a wall). Public so a test can land one without a physics world.
func strike(body: Object) -> int:
	_spent = true
	var hits: int = 0
	var radius: float = float(_use.get("radius", 0.0))
	if radius <= 0.0:
		hits = _hurt(body, float(_use.get("damage", 0.0)))
	elif is_inside_tree():
		for found: Object in _around(radius):
			var at: float = (found as Node3D).global_position.distance_to(global_position)
			hits += _hurt(found, float(_use["damage"]) if found == body else burst_damage(float(_use["damage"]), radius, at))
	else:
		hits = _hurt(body, float(_use.get("damage", 0.0)))
	if bool(_use.get("fire", false)) and is_inside_tree():
		_burst(radius)
	else:
		queue_free()
	return hits


func _hurt(body: Object, amount: float) -> int:
	var target: Damageable = body as Damageable
	if target == null or target.is_dead() or amount <= 0.0:
		return 0
	target.take_damage(amount, _thrower)
	if target.has_method(&"stagger"):
		target.call(&"stagger", float(_use.get("stagger", 0.0)))
	return 1


func _around(radius: float) -> Array[Object]:
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = 24
	var out: Array[Object] = []
	for result: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 16):
		if not out.has(result["collider"]):
			out.append(result["collider"])
	return out


func _nearest_target(from: Vector3, ahead: Vector3) -> Node3D:
	var best: Node3D = null
	var nearest: float = AIM_RANGE
	var shape := SphereShape3D.new()
	shape.radius = AIM_RANGE
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.collision_mask = 24
	for result: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var body: Damageable = result["collider"] as Damageable
		if body == null or body.is_dead():
			continue
		var to: Vector3 = body.global_position - from
		var flat := Vector2(to.x, to.z)
		if flat.length() < nearest and rad_to_deg(absf(flat.angle_to(Vector2(ahead.x, ahead.z)))) <= AIM_DEG:
			nearest = flat.length()
			best = body
	return best


# A pot of pitch going up: one puff of the torch's own flame, a light that dies with it, and nothing left.
func _burst(radius: float) -> void:
	_model.visible = false
	var fire: GPUParticles3D = Models.burst_particles(radius)
	add_child(fire)
	fire.global_rotation = Vector3.ZERO
	fire.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.omni_range = radius * 4.0
	light.light_energy = 7.0
	light.light_volumetric_fog_energy = 2.0
	light.position.y = 0.4
	add_child(light)
	var tween: Tween = create_tween()
	tween.tween_property(light, ^"light_energy", 0.0, BURST_SECONDS).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_interval(0.5)
	tween.tween_callback(queue_free)
