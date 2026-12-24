class_name PlayerLock
extends Node3D
## Keeps the eye on one enemy (X or the middle mouse button). The camera turns to hold both in the picture, the
## player keeps facing it and steps round it, and a sharp flick of the mouse passes the eye to the next one that way.
## When it falls the eye goes to the nearest still fighting, or lets go.

signal changed(target: Node3D)

const ACTION := &"lock_on"
@export var find_range: float = 18.0
@export var lose_range: float = 26.0
## Half the angle either side of the camera's middle in which an enemy may be picked.
@export var half_angle_deg: float = 55.0
## Seconds a wall may stand between before the eye lets go.
@export var blind_sec: float = 2.0
## Pixels of mouse travel inside FLICK_SEC that pass the eye on.
@export var flick_px: float = 170.0

const FLICK_SEC := 0.16

var target: Damageable = null
var _player: PlayerController
var _blind: float = 0.0
var _look_in: float = 0.0
var _flick: float = 0.0
var _rest: float = 0.0
var _mark: MeshInstance3D


func _ready() -> void:
	_player = get_parent() as PlayerController
	_mark = _make_mark()
	add_child(_mark)


func locked() -> bool:
	return target != null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION):
		if locked():
			let_go()
		else:
			take(best(0.0))
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null or not locked() or _rest > 0.0:
		return
	_flick += motion.relative.x
	if absf(_flick) >= flick_px:
		var next: Damageable = best(signf(_flick))
		_flick = 0.0
		_rest = 0.35
		if next != null:
			take(next)


func _physics_process(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	_flick = move_toward(_flick, 0.0, flick_px * delta / FLICK_SEC)
	if target == null:
		return
	if not is_instance_valid(target) or target.is_dead():
		take(_next_fighter())
		return
	if target.global_position.distance_to(_player.global_position) > lose_range:
		let_go()
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.25
		_blind = 0.0 if _sees(target) else _blind + 0.25
		if _blind > blind_sec:
			let_go()


func _process(_delta: float) -> void:
	_mark.visible = target != null and is_instance_valid(target)
	if _mark.visible:
		_mark.global_position = target.global_position + Vector3.UP * heart_of(target)


func take(next: Damageable) -> void:
	if next == target and next != null:
		return
	target = next
	_blind = 0.0
	var rig: CameraRig = _player.get_camera_rig() as CameraRig if _player != null else null
	if rig != null:
		rig.hold(target, heart_of(target) if target != null else 0.0)
	changed.emit(target)


func let_go() -> void:
	take(null)


## The enemy to look at: the one nearest the middle of the picture, distance weighing less. `side` -1 or 1 asks for
## the next one to that side of the present target instead.
func best(side: float) -> Damageable:
	if _player == null or _player.get_melee() == null:
		return null
	var yaw: float = (_player.get_camera_rig() as CameraRig).get_yaw()
	var ahead: Vector3 = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, yaw)
	var found: Damageable = null
	var least: float = INF
	for body: Variant in _player.get_melee().bodies_within(find_range):
		var one: Damageable = body as Damageable
		if one == null or one.is_dead() or one == target:
			continue
		var cost: float = cost_of(one.global_position - _player.global_position, ahead, side, half_angle_deg)
		if cost < least and _sees(one):
			least = cost
			found = one
	return found


## How far out of the way something at `to` is; INF when it is outside the picture or on the wrong side.
static func cost_of(to: Vector3, ahead: Vector3, side: float, half_deg: float) -> float:
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() < 0.05:
		return 0.0
	var angle: float = rad_to_deg(ahead.signed_angle_to(flat, Vector3.UP))
	if absf(angle) > half_deg * (1.0 if side == 0.0 else 1.6):
		return INF
	# a positive angle is to the left, a positive side to the right
	if side != 0.0 and angle * side >= 0.0:
		return INF
	return absf(angle) / 20.0 + flat.length() / 8.0


## Height of the middle of the chest of `body` over its feet.
static func heart_of(body: Node) -> float:
	if body != null:
		for child: Node in body.get_children():
			var shape: CollisionShape3D = child as CollisionShape3D
			if shape != null and shape.shape is CapsuleShape3D:
				return shape.position.y + (shape.shape as CapsuleShape3D).height * 0.16
	return 1.1


func _next_fighter() -> Damageable:
	var found: Damageable = null
	var least: float = 12.0
	for node: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var foe: Enemy = node as Enemy
		if foe == null or foe.is_dead() or not foe.is_engaged():
			continue
		var away: float = foe.global_position.distance_to(_player.global_position)
		if away < least and _sees(foe):
			least = away
			found = foe
	return found


func _sees(body: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.6,
			body.global_position + Vector3.UP * heart_of(body), 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _make_mark() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.fixed_size = false
	paint.no_depth_test = true
	paint.render_priority = 20
	paint.disable_fog = true
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.34, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.96, 0.86, 0.95), Color(1.0, 0.9, 0.7, 0.9), Color(0.9, 0.7, 0.4, 0.18), Color(0.9, 0.7, 0.4, 0.0)])
	var dot := GradientTexture2D.new()
	dot.gradient = ramp
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 64
	dot.height = 64
	paint.albedo_texture = dot
	quad.material = paint
	var mark := MeshInstance3D.new()
	mark.name = "Mark"
	mark.mesh = quad
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.top_level = true
	mark.visible = false
	return mark
