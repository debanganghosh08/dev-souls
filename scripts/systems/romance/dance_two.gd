extends Node
## W33. The two dance together: one hand held, one on a back and on an arm, small steps, and slowly round. It lasts about
## a dozen seconds, or until he lets go (N), somebody small comes by, or he is hurt. The camera stays the player's own
## and the game goes on; only his legs and his blade rest. Everything taken is given back in _exit_tree.

signal over(whole: bool)

const Book := preload("res://scripts/systems/romance/dance_book.gd")
const Pose := preload("res://scripts/systems/romance/dance_pose.gd")
const Feet := preload("res://scripts/systems/romance/dance_feet.gd")
const Embrace := preload("res://scripts/systems/romance/embrace.gd")
const BareHead := preload("res://scripts/systems/bare_head.gd")
const GROUP := &"dances"
const DANCE := "two"
const GAP := 0.56
const SECONDS := 13.0
const COME := 0.9
const ROUND := 0.42 ## radians a second, the pair about its middle
const APART := 0.95
const ROOM := 0.8

var her: Node3D
var player: Node3D
var _poses: Array[SkeletonModifier3D] = []
var _feet: Array[Feet] = [Feet.new(), Feet.new()]
var _mid: Vector3
var _angle: float = 0.0
var _clock: float = 0.0
var _until: float = SECONDS
var _from: Array[Vector3] = []
var _beat: float = 0.0
var _torch: bool = false
var _strikes: bool = true
var _whole: bool = true
var _put_down: Array[Node3D] = [] ## her lantern or basket, while her hand is in his
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


static func begin(whom: Node3D, by: Node3D) -> Node:
	var mid: Vector3 = _floor(whom, by)
	if mid == Vector3.INF:
		return null
	var hers: SkeletonModifier3D = Pose.on(Embrace.skeleton_of(whom.call(&"model") as Node), whom, DANCE)
	var his: SkeletonModifier3D = Pose.on(Embrace.skeleton_of(by.get_node_or_null(^"Body/Model")), by, DANCE)
	if hers == null or his == null:
		for one: SkeletonModifier3D in [hers, his]:
			if one != null:
				one.queue_free()
		return null
	hers.other = his
	his.other = hers
	his.lead = true
	var made: Node = new()
	made.name = "DanceTwo"
	made.her = whom
	made.player = by
	made._poses = [hers, his] as Array[SkeletonModifier3D]
	made._mid = mid
	return made


## A free place for two between them or a step aside from it; INF where there is none.
static func _floor(whom: Node3D, by: Node3D) -> Vector3:
	var mid: Vector3 = (whom.global_position + by.global_position) * 0.5
	var along: Vector3 = by.global_position - whom.global_position
	along.y = 0.0
	along = along.normalized()
	var across: Vector3 = along.cross(Vector3.UP)
	var space: PhysicsDirectSpaceState3D = whom.get_world_3d().direct_space_state
	var skip: Array[RID] = Embrace.bodies_of(by, whom)
	for aside: Vector3 in [Vector3.ZERO, along * 0.9, across * 0.9, -across * 0.9, -along * 0.9, along * 1.7, across * 1.6, -across * 1.6]:
		if Embrace.clearance(space, mid + aside, ROOM, skip) >= ROOM:
			var way := PhysicsRayQueryParameters3D.create(mid + Vector3.UP, mid + aside + Vector3.UP, 1, skip)
			if aside == Vector3.ZERO or space.intersect_ray(way).is_empty():
				return mid + aside
	return Vector3.INF


func _ready() -> void:
	add_to_group(GROUP)
	_ray.collision_mask = 1
	_ray.exclude = Embrace.bodies_of(player, her)
	_from = [her.global_position, player.global_position]
	var axis: Vector3 = her.global_position - player.global_position
	_angle = atan2(axis.x, axis.z)
	her.set(&"led", "Stand")
	player.set_physics_process(false)
	player.set(&"velocity", Vector3.ZERO)
	for child: Node in Embrace.skeleton_of(her.call(&"model") as Node).get_children():
		var seat: BoneAttachment3D = child as BoneAttachment3D
		if seat != null and seat.visible and seat.bone_name.begins_with("Middle1"):
			seat.visible = false
			_put_down.append(seat)
	_blade(false)
	BareHead.bare_head(player.get_node_or_null(^"Body/Model") as Node3D, true)
	if player.has_signal(&"damaged"):
		player.connect(&"damaged", _on_hurt)
	for i: int in 2:
		_feet[i].lift = float(Book.SPECS[DANCE]["lift"])
		_feet[i].place(_where(i, 0.0))


func _blade(back: bool) -> void:
	var melee: Node = player.get_node_or_null(^"Melee")
	if melee != null:
		if not back:
			_strikes = melee.is_processing()
		melee.set_process(back and _strikes)
	var weapons: Node = player.get_node_or_null(^"Weapons")
	if weapons != null and weapons.has_method(&"stow"):
		weapons.call(&"stow", not back)
	var torch: Node = player.get_node_or_null(^"OffhandTorch")
	if torch != null and torch.has_method(&"is_raised"):
		if not back and bool(torch.call(&"is_raised")):
			_torch = true
			torch.call(&"set_raised", false)
		elif back and _torch:
			torch.call(&"set_raised", true)


## They let go; `whole` when the dance was danced to its end.
func part(whole: bool = false) -> void:
	_whole = _whole and whole
	_until = minf(_until, _clock)


func _on_hurt(_amount: float, _by: Node) -> void:
	part()


# Where each of the two stands `later` seconds from now: across a middle that they go slowly round.
func _where(i: int, later: float) -> Transform3D:
	var t: float = _clock + later
	var angle: float = _angle + ROUND * maxf(t - COME, 0.0)
	var axis := Vector3(sin(angle), 0.0, cos(angle)) * (1.0 if i == 0 else -1.0)
	var apart: float = lerpf(GAP, APART, smoothstep(0.0, 0.7, t - _until))
	var at: Vector3 = _from[i].lerp(_mid + axis * apart * 0.5, smoothstep(0.0, COME, t))
	at.y = _from[i].y
	return Transform3D(Basis(Vector3.UP, atan2(axis.x, axis.z)), at)


func _process(delta: float) -> void:
	if not is_instance_valid(her) or not is_instance_valid(player) or bool(her.get(&"gone")) or not _poses.all(func(p: Variant) -> bool: return is_instance_valid(p)):
		_whole = _whole and _clock > _until # the poses go of themselves once they have faded
		queue_free()
		return
	_clock += delta
	_beat += delta / float(Book.SPECS[DANCE]["beat"])
	if _clock > _until:
		for pose: SkeletonModifier3D in _poses:
			pose.wanted = 0.0
		if _clock > _until + Pose.EASE:
			queue_free()
			return
	for i: int in 2:
		var body: Node3D = her if i == 0 else player
		var at: Transform3D = _where(i, 0.0)
		body.global_position = _grounded(Vector3(at.origin.x, body.global_position.y, at.origin.z), body.global_position.y)
		body.rotation.y = at.basis.get_euler().y if _clock > COME else lerp_angle(body.rotation.y, at.basis.get_euler().y, minf(delta * 6.0, 1.0))
		at = Transform3D(Basis(Vector3.UP, body.rotation.y), body.global_position)
		var soon: Transform3D = _where(i, Feet.AIR * float(Book.SPECS[DANCE]["beat"]) * 0.6)
		soon.origin.y = at.origin.y
		var beat: float = _beat + (0.0 if i == 0 else 1.0) # he begins with the other foot
		_poses[i].beat = beat
		_poses[i].feet = _feet[i].step(beat, at, soon)
		_poses[i].away = 0.0


# `at` on the ground beneath it, softly; what is a step higher or lower is not the ground they dance on.
func _grounded(at: Vector3, y: float) -> Vector3:
	_ray.from = at + Vector3.UP * 0.8
	_ray.to = at + Vector3.DOWN * 0.8
	var hit: Dictionary = her.get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty() and absf(float(hit["position"].y) - y) < 0.3:
		at.y = lerpf(y, float(hit["position"].y), 0.2)
	return at


func _exit_tree() -> void:
	for pose: Variant in _poses:
		if is_instance_valid(pose):
			(pose as SkeletonModifier3D).set(&"wanted", 0.0)
	for seat: Variant in _put_down:
		if is_instance_valid(seat):
			(seat as Node3D).visible = true
	if is_instance_valid(her):
		her.set(&"led", "")
	if is_instance_valid(player):
		if player.is_connected(&"damaged", _on_hurt):
			player.disconnect(&"damaged", _on_hurt)
		player.set_physics_process(true)
		_blade(true)
		BareHead.bare_head(player.get_node_or_null(^"Body/Model") as Node3D, false)
	over.emit(_whole)
