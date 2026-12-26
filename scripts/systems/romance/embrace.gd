extends Node3D
## W24-R. A hand taken, a hug or a short kiss, played out between the player and one of the women: the player steps
## up to her, both take their half of the pose (poses.gd), a calm camera stands off to one side at a few metres, and
## after less than three seconds both are as they were and the game goes on. Refused (false) where there is no room:
## a wall or a table too near either of them. Everything it took (the game's state, the player's legs and blade, her
## lantern, the camera) is given back in _exit_tree, whatever ends it.

signal ended()

const Poses := preload("res://scripts/systems/romance/poses.gd")
const BareHead := preload("res://scripts/systems/bare_head.gd")
const STEP_IN := 0.35
const STEP_OUT := 0.25
const APART_AFTER := 0.85
const CAM_AWAY := 2.9
const CAM_FOV := 36.0
const CAM_IN := 0.5
const FEELERS := 8
const STEP := 0.3
## W27-A: whoever has to end a moment early (a child coming by) finds it here and calls part().
const GROUP := &"embraces"

var kind: String = "hug"
var _player: Node3D
var _who: Node3D
var _game: Node
var _mine: SkeletonModifier3D
var _hers: SkeletonModifier3D
var _cam: Camera3D
var _back_to: Camera3D
var _cam_from: Transform3D
var _cam_goal: Transform3D
var _cam_from_fov: float = 70.0
var _clock: float = 0.0
var _from: Vector3
var _to: Vector3
var _out: Vector3
var _hold: float = 1.2
var _held_state: bool = false
var _hidden: Array[Node3D] = []
var _torch_up: bool = false
var _line: String = ""
var _said: bool = false
var _over: bool = false


## Where the lead stands for `what` beside somebody at `her`, coming from `me`: on the line between them, a little
## to the lead's own right for a hug so that the heads pass.
static func stand_at(me: Vector3, her: Vector3, what: String) -> Vector3:
	var spec: Dictionary = Poses.SPECS.get(what, Poses.SPECS["hug"])
	var away: Vector3 = me - her
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.0001 else Vector3.BACK
	var right: Vector3 = (-away).cross(Vector3.UP)
	var at: Vector3 = her + away * float(spec["gap"]) + right * float(spec["side"])
	at.y = me.y
	return at


## The least free distance to anything solid round `at` (chest height), up to `far`; `skip` are the two themselves.
static func clearance(space: PhysicsDirectSpaceState3D, at: Vector3, far: float, skip: Array[RID]) -> float:
	var least: float = far
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	ray.exclude = skip
	ray.from = at + Vector3.UP * 1.0
	for i: int in FEELERS:
		ray.to = ray.from + Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / float(FEELERS)) * far
		var hit: Dictionary = space.intersect_ray(ray)
		if not hit.is_empty():
			least = minf(least, ray.from.distance_to(hit["position"]))
	return least


static func bodies_of(player: Node3D, who: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	for node: Node3D in [player, who]:
		if node is CollisionObject3D:
			out.append((node as CollisionObject3D).get_rid())
		for child: Node in node.get_children():
			if child is CollisionObject3D and not child is Area3D:
				out.append((child as CollisionObject3D).get_rid())
	return out


static func has_room(player: Node3D, who: Node3D, what: String) -> bool:
	var space: PhysicsDirectSpaceState3D = who.get_world_3d().direct_space_state
	var skip: Array[RID] = bodies_of(player, who)
	var need: float = Poses.room_needed(what)
	var at: Vector3 = stand_at(player.global_position, who.global_position, what)
	return clearance(space, at, need, skip) >= need and clearance(space, who.global_position, need, skip) >= need


static func skeleton_of(figure: Node) -> Skeleton3D:
	if figure == null:
		return null
	var found: Array[Node] = figure.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


## Begins `what` between the two, or returns null where it cannot be: no room, or a figure without the bones.
static func begin(player: Node3D, who: Node3D, what: String, line: String = "") -> Node3D:
	if player == null or who == null or not is_instance_valid(who) or not who.is_inside_tree() or not Poses.SPECS.has(what):
		return null
	var his: Skeleton3D = skeleton_of(player.get_node_or_null(^"Body/Model"))
	var hers: Skeleton3D = skeleton_of(who.call(&"model") as Node if who.has_method(&"model") else who)
	if his == null or hers == null or not has_room(player, who, what):
		return null
	var made: Node3D = new()
	made.name = "Embrace"
	made.kind = what
	made._player = player
	made._who = who
	made._line = line
	made._mine = Poses.on(his, hers, what, true)
	made._hers = Poses.on(hers, his, what, false)
	who.get_parent().add_child(made)
	return made


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	_game = get_node_or_null(^"/root/Game")
	_hold = float((Poses.SPECS[kind] as Dictionary)["hold"])
	_from = _player.global_position
	_to = _grounded(stand_at(_from, _who.global_position, kind))
	var away: Vector3 = _from - _who.global_position
	away.y = 0.0
	_out = _who.global_position + away.normalized() * APART_AFTER
	_out.y = _from.y
	_out = _grounded(_out)
	_take()
	_who.tree_exiting.connect(_finish)
	_player.tree_exiting.connect(_finish)


## `at` on the ground beneath it: on a slope the ground beside her is not as high as where he came from. Never up on a log or a
## crate, nor down a ledge: what is far from the height of her feet is not ground.
func _grounded(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 1.2, 1, bodies_of(_player, _who))
	var hit: Dictionary = _who.get_world_3d().direct_space_state.intersect_ray(ray)
	return at if hit.is_empty() or absf(float(hit["position"].y) - _who.global_position.y) > STEP else hit["position"] as Vector3


func length() -> float:
	return STEP_IN + Poses.EASE * 2.0 + _hold + STEP_OUT


## Both step apart now, gently, whatever was left of it.
func part() -> void:
	_clock = maxf(_clock, STEP_IN + Poses.EASE + _hold)


func _take() -> void:
	if _game != null and _game.state == _game.State.PLAYING:
		_game.state = _game.State.PAUSED
		_held_state = true
	_player.set_physics_process(false)
	_player.set(&"velocity", Vector3.ZERO)
	var weapons: Node = _player.get_node_or_null(^"Weapons")
	if weapons != null and weapons.has_method(&"stow"):
		weapons.call(&"stow", true)
	var torch: Node = _player.get_node_or_null(^"OffhandTorch")
	if torch != null and torch.has_method(&"is_raised") and bool(torch.call(&"is_raised")):
		_torch_up = true
		torch.call(&"set_raised", false)
	BareHead.bare_head(_player.get_node_or_null(^"Body/Model") as Node3D, true)
	if _who.has_method(&"attend"):
		_who.call(&"attend", true)
	# what she carries (a lantern, a basket, a staff) is put down for the moment
	var bones: Skeleton3D = _hers.get_skeleton()
	if bones != null:
		for child: Node in bones.get_children():
			var seat: BoneAttachment3D = child as BoneAttachment3D
			if seat != null and seat.bone_name.begins_with("Middle1") and seat.visible:
				seat.visible = false
				_hidden.append(seat)
	_camera()


func _camera() -> void:
	var now: Camera3D = get_viewport().get_camera_3d()
	if now == null or DisplayServer.get_name() == "headless":
		return
	_cam = Camera3D.new()
	_cam.top_level = true
	_cam.near = now.near
	_cam.far = now.far
	add_child(_cam)
	_cam_from = now.global_transform
	_cam_from_fov = now.fov
	var rig: Node = _player.call(&"get_camera_rig") as Node if _player.has_method(&"get_camera_rig") else null
	var eyes: Array[Node] = rig.find_children("*", "Camera3D", true, false) if rig != null else []
	_back_to = eyes[0] as Camera3D if not eyes.is_empty() else now
	var mid: Vector3 = (_to + _who.global_position) * 0.5 + Vector3.UP * 1.38
	var along: Vector3 = (_who.global_position - _to)
	along.y = 0.0
	along = along.normalized()
	var side: Vector3 = along.cross(Vector3.UP)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var best: Vector3 = mid + side * CAM_AWAY
	var most: float = -1.0
	# the side the current camera is already on first, so the cut is short; then the other; nearer if both are walled
	var first: float = 1.0 if (_cam_from.origin - mid).dot(side) >= 0.0 else -1.0
	for way: float in [first, -first]:
		for away: float in [CAM_AWAY, CAM_AWAY * 0.7, CAM_AWAY * 0.5]:
			var eye: Vector3 = mid + side * way * away - along * 0.35 + Vector3.UP * 0.2
			var ray := PhysicsRayQueryParameters3D.create(mid, eye, 1, bodies_of(_player, _who))
			if space.intersect_ray(ray).is_empty() and not _crowded(mid, eye) and away > most:
				most = away
				best = eye
				break
		if most >= CAM_AWAY:
			break
	_cam_goal = Transform3D(Basis.looking_at(mid - best, Vector3.UP), best)
	_cam.global_transform = _cam_from
	_cam.fov = _cam_from_fov
	_cam.make_current()


# Somebody standing in the picture's way: at the eye, or between it and the two.
func _crowded(mid: Vector3, eye: Vector3) -> bool:
	var line := Vector2(eye.x - mid.x, eye.z - mid.z)
	for other: Node in _who.get_parent().get_children():
		var body: Node3D = other as Node3D
		if body == null or body == _who or body == _player or body == self or not body.visible:
			continue
		var at := Vector2(body.global_position.x - mid.x, body.global_position.z - mid.z)
		var t: float = clampf(at.dot(line) / maxf(line.length_squared(), 0.01), 0.25, 1.15)
		if (line * t).distance_to(at) < 0.75:
			return true
	return false


func _process(delta: float) -> void:
	if _over:
		return
	if not is_instance_valid(_who) or not is_instance_valid(_player):
		_finish()
		return
	_clock += delta
	var pose_at: float = STEP_IN
	var leave_at: float = STEP_IN + Poses.EASE + _hold
	var out_at: float = leave_at + Poses.EASE
	if _clock < pose_at:
		_place(_from.lerp(_to, smoothstep(0.0, 1.0, _clock / STEP_IN)))
	elif _clock < leave_at:
		_place(_to)
		_mine.wanted = 1.0
		_hers.wanted = 1.0
		if not _said and _clock > pose_at + Poses.EASE * 0.6:
			_said = true
			_say()
	elif _clock < out_at:
		_mine.wanted = 0.0
		_hers.wanted = 0.0
	elif _clock < out_at + STEP_OUT:
		_place(_to.lerp(_out, smoothstep(0.0, 1.0, (_clock - out_at) / STEP_OUT)))
	else:
		_finish()
		return
	_aim(out_at)
	var figure: Node = _figure()
	if figure != null and kind != "hand":
		figure.set_meta(&"shut", _hers.weight)


## Her model, whose face hero_life.gd moves.
func _figure() -> Node:
	return _who.call(&"model") as Node if is_instance_valid(_who) and _who.has_method(&"model") else null


func _place(at: Vector3) -> void:
	_player.global_position = at
	var to: Vector3 = _who.global_position - at
	if Vector2(to.x, to.z).length_squared() > 0.0025:
		_player.rotation.y = lerp_angle(_player.rotation.y, atan2(-to.x, -to.z), 0.35)


# The camera eases out to the side, stays, and eases home; the talk's own camera lets go half a second after the
# panel closes and would take the picture back, so this one is made current again every frame.
func _aim(out_at: float) -> void:
	if _cam == null:
		return
	if not _cam.current:
		_cam.make_current()
	if _clock < out_at:
		var k: float = smoothstep(0.0, 1.0, _clock / CAM_IN)
		_cam.global_transform = _cam_from.interpolate_with(_cam_goal, k)
		_cam.fov = lerpf(_cam_from_fov, CAM_FOV, k)
	elif is_instance_valid(_back_to):
		var back: float = smoothstep(0.0, 1.0, (_clock - out_at) / STEP_OUT)
		_cam.global_transform = _cam_goal.interpolate_with(_back_to.global_transform, back)
		_cam.fov = lerpf(CAM_FOV, _back_to.fov, back)


func _say() -> void:
	if _line == "":
		return
	var speaker: String = str((_who.get(&"person") as Dictionary).get("name", "")) if _who.get(&"person") is Dictionary else ""
	for hud: Node in get_tree().get_nodes_in_group(&"hud"):
		hud.call(&"say", speaker, _line)


func _finish() -> void:
	if _over:
		return
	_over = true
	ended.emit()
	queue_free()


func _exit_tree() -> void:
	_over = true
	var figure: Node = _figure()
	if figure != null:
		figure.remove_meta(&"shut")
	for pose: SkeletonModifier3D in [_mine, _hers]:
		if pose != null and is_instance_valid(pose):
			pose.queue_free()
	for seat: Node3D in _hidden:
		if is_instance_valid(seat):
			seat.visible = true
	_hidden.clear()
	if is_instance_valid(_who) and _who.has_method(&"attend"):
		_who.call(&"attend", false)
	if is_instance_valid(_player):
		_player.set_physics_process(true)
		var weapons: Node = _player.get_node_or_null(^"Weapons")
		if weapons != null and weapons.has_method(&"stow"):
			weapons.call(&"stow", false)
		var torch: Node = _player.get_node_or_null(^"OffhandTorch")
		if _torch_up and torch != null:
			torch.call(&"set_raised", true)
		BareHead.bare_head(_player.get_node_or_null(^"Body/Model") as Node3D, false)
	if _cam != null and _cam.current and is_instance_valid(_back_to) and _back_to.is_inside_tree():
		_back_to.make_current()
	if _held_state and _game != null and _game.state == _game.State.PAUSED:
		_game.state = _game.State.PLAYING
