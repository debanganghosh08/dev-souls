class_name EnemyProjectile
extends Node3D
## An arrow or a gob of web: flies a shallow arc, hurts the player once, sticks in whatever else it meets.

const MASK := 3
const LIFE := 5.0
const ARROW_MODEL := "items/arrow.glb"
const STUCK_LIFE := 7.0
const ARROW_SCALE := 0.7
const Arms := preload("res://scripts/systems/arms_look.gd")
## How deep a built arrow goes in: its point is this far ahead of the place that is tested for a hit.
const BITE := 0.06

var damage: float = 10.0
var shooter: Node = null
var _velocity: Vector3 = Vector3.ZERO
var _drop: float = 3.0
var _age: float = 0.0
var _stuck: bool = false
var _ray: PhysicsRayQueryParameters3D
static var _gob: SphereMesh


## Aims so that the arc passes through `at`, whatever the drop.
func launch(from: Vector3, at: Vector3, shot: Dictionary) -> void:
	var speed: float = float(shot.get("speed", 18.0))
	_drop = float(shot.get("drop", 3.0))
	_velocity = velocity_for(from, at, speed, _drop)
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = MASK
	global_position = from
	_dress(str(shot.get("model", "")))
	_point()


static func velocity_for(from: Vector3, at: Vector3, speed: float, drop: float) -> Vector3:
	var way: Vector3 = at - from
	var time: float = maxf(way.length() / maxf(speed, 0.1), 0.05)
	return way / time + Vector3.UP * drop * time * 0.5


func _dress(model: String) -> void:
	var shaft: MeshInstance3D = Arms.part(&"arrow") if model == ARROW_MODEL else null
	if shaft != null:
		shaft.rotation.x = -PI * 0.5
		shaft.position.z = shaft.mesh.get_aabb().end.y - BITE
		add_child(shaft)
		return
	if model != "" and ResourceLoader.exists(CastLook.MODELS + model):
		var arrow: Node3D = (load(CastLook.MODELS + model) as PackedScene).instantiate() as Node3D
		# the arrow model stands on its tail; lay it along -Z
		arrow.rotation.x = -PI * 0.5
		arrow.scale = Vector3.ONE * ARROW_SCALE
		CastLook.mute(arrow, "arrow", {"DarkRed": "#5b574d cloth"})
		add_child(arrow)
		return
	if _gob == null:
		_gob = SphereMesh.new()
		_gob.radius = 0.16
		_gob.height = 0.32
		_gob.radial_segments = 10
		_gob.rings = 6
		var wet := StandardMaterial3D.new()
		wet.albedo_color = Color(0.52, 0.52, 0.46)
		wet.roughness = 0.25
		_gob.material = wet
	var ball := MeshInstance3D.new()
	ball.mesh = _gob
	add_child(ball)


func _physics_process(delta: float) -> void:
	_age += delta
	if _stuck or _ray == null:
		if _age > STUCK_LIFE:
			queue_free()
		return
	if _age > LIFE:
		queue_free()
		return
	var from: Vector3 = global_position
	_velocity.y -= _drop * delta
	var to: Vector3 = from + _velocity * delta
	_ray.from = from
	_ray.to = to
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		global_position = to
		_point()
		return
	var body: Node = hit["collider"] as Node
	if body != null and body.is_in_group(&"player"):
		# a dodge lets it pass
		if body.has_method(&"take_damage") and float(body.call(&"take_damage", damage, shooter if is_instance_valid(shooter) else null)) <= 0.0:
			global_position = to
			return
		queue_free()
		return
	global_position = hit["position"]
	_stuck = true
	_age = 0.0


func _point() -> void:
	if _velocity.length_squared() > 0.01 and absf(_velocity.normalized().y) < 0.98:
		look_at(global_position + _velocity, Vector3.UP)
