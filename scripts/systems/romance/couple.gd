extends Node3D
## W27-A. Two grown people of the Vale who love each other, for couples.gd: walking hand in hand along a lane and
## back, sitting side by side, dancing round, or saying good night at a gate with a hug or a short kiss. The pair is
## one thing with a middle, an axis from the one to the other and a gap; the poses are poses.gd's, as for the player.
## With a child near, or something dangerous, they let go of one another and stand apart until it has passed.

const Poses := preload("res://scripts/systems/romance/poses.gd")
const Embrace := preload("res://scripts/systems/romance/embrace.gd")
const STOOL := "res://assets/models/props/wooden_stool_01/wooden_stool_01_1k.gltf"
const PACE := 0.8
const SIDE := 0.66
const FACE := 0.68
const APART := 1.35
const PAUSE := 7.0
const ROUND := 1.25
const DANCE_WALK := 9.0
const DANCE_FACE := 5.0
## At the gate: seconds between two fond moments, and how long the hold of one lasts (under three in all).
const FOND_EVERY := 24.0
const FOND_HOLD := 1.5
const LISTENS := 2.4

var id: String = ""
var row: Dictionary = {}
var together: bool = true
var _who: Array[Node3D] = []
var _anim: Array[CastAnim] = []
var _pose: Array[SkeletonModifier3D] = []
var _path: PackedVector2Array = []
var _length: float = 0.0
var _s: float = 0.0
var _way: float = 1.0
var _clock: float = 0.0
var _rest: float = 0.0
var _mid: Vector2 = Vector2.ZERO
var _axis: Vector2 = Vector2.RIGHT
var _gap: float = SIDE
var _fond: String = "kiss"
var _ray: PhysicsRayQueryParameters3D


func setup(key: String, entry: Dictionary) -> void:
	id = key
	row = entry
	name = "Couple_" + key
	for p: Array in entry.get("path", []):
		_path.append(Vector2(float(p[0]), float(p[1])))
	for i: int in range(1, _path.size()):
		_length += _path[i - 1].distance_to(_path[i])
	var at: Array = entry.get("at", [0.0, 0.0])
	_mid = _path[0] if not _path.is_empty() else Vector2(float(at[0]), float(at[1]))
	_axis = _right(_ahead())


func _ready() -> void:
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 1


func middle() -> Vector3:
	return Vector3(_mid.x, _who[0].global_position.y if not _who.is_empty() else 0.0, _mid.y)


func whole() -> bool:
	return _who.size() == 2


## Makes the next of the two; couples.gd asks for one a frame.
func add_one(ground: float) -> void:
	if whole():
		return
	var said: Dictionary = (row["two"] as Array)[_who.size()]
	var look: Dictionary = said["look"]
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = Vector3(_mid.x, ground, _mid.y)
	var model: Node3D = CastLook.build(look, "couple_%s_%d" % [id, _who.size()], EnemyTable.gear())
	_who.append(holder)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.26
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	body.add_child(shape)
	holder.add_child(body)
	var skip: Array[RID] = _ray.exclude
	skip.append(body.get_rid())
	_ray.exclude = skip
	if model != null:
		model.scale = Vector3.ONE * float(look.get("scale", 1.0))
		model.rotation.y = PI
		holder.add_child(model)
		_anim.append(CastAnim.of(model, str(look.get("model", ""))))
	else:
		_anim.append(null)
	if str(row["kind"]) == "bench" and ResourceLoader.exists(STOOL):
		holder.add_child((load(STOOL) as PackedScene).instantiate())
	_make_talk(holder, said)
	if whole():
		var one: Skeleton3D = Embrace.skeleton_of(_who[0])
		var other: Skeleton3D = Embrace.skeleton_of(_who[1])
		if one != null and other != null:
			_pose = [Poses.on(one, other, "hand", true), Poses.on(other, one, "hand", false)]
		_place(1.0, _ahead(), false)
		for hud: Node in get_tree().get_nodes_in_group(Hud.GROUP):
			hud.call(&"bind_level", self)


func _make_talk(holder: Node3D, said: Dictionary) -> void:
	var talk := NpcTalk.new()
	talk.name = "Talk"
	talk.speaker = str(said["name"])
	talk.lines = said.get("lines", [])
	talk.prompt = "Listen"
	var reach := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.5
	reach.shape = ball
	reach.position.y = 1.1
	talk.add_child(reach)
	holder.add_child(talk)


static func _right(dir: Vector2) -> Vector2:
	return Vector2(-dir.y, dir.x)


## Which way the two look: along the lane, or toward `face`.
func _ahead() -> Vector2:
	if _path.size() > 1:
		return (_at(_s + 0.4) - _at(_s - 0.4)).normalized() * _way
	var face: Array = row.get("face", [_mid.x, _mid.y - 1.0])
	return (Vector2(float(face[0]), float(face[1])) - _mid).normalized()


func _at(s: float) -> Vector2:
	var left: float = clampf(s, 0.0, _length)
	for i: int in range(1, _path.size()):
		var leg: float = _path[i - 1].distance_to(_path[i])
		if left <= leg or i == _path.size() - 1:
			return _path[i - 1].lerp(_path[i], clampf(left / maxf(leg, 0.01), 0.0, 1.0))
		left -= leg
	return _path[0]


func _process(delta: float) -> void:
	if not whole():
		return
	_clock += delta
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var listens: bool = player != null and Vector2(player.global_position.x, player.global_position.z).distance_to(_mid) < LISTENS
	if not together:
		_let_go()
		_gap = move_toward(_gap, APART, delta * 0.6)
		_show("Stand")
		_place(delta, _ahead(), true)
	else:
		match str(row["kind"]):
			"walk":
				_walk(delta, listens)
			"bench":
				_gap = SIDE
				_axis = _right(_ahead())
				_hold("hand")
				_show("Sit_Talk", "Sit")
				_place(delta, _ahead(), false)
			"view":
				_gap = SIDE
				_axis = _right(_ahead())
				_hold("hand")
				_show("Talk", "Stand")
				_place(delta, _ahead(), false)
			"dance":
				_dance(delta)
			_:
				_gate(delta)
	for anim: CastAnim in _anim:
		if anim != null:
			anim.advance(delta)


func _walk(delta: float, listens: bool) -> void:
	_gap = move_toward(_gap, SIDE, delta * 0.5)
	if _rest > 0.0:
		# at the end of the lane: a word face to face, turning about one another, and back the way they came
		_rest -= delta
		if _rest < PAUSE - 2.0:
			var goal: Vector2 = _right(_ahead())
			_axis = _axis.rotated(clampf(_axis.angle_to(goal), -delta * 1.6, delta * 1.6)).normalized()
		_hold("hand")
		_show("Talk", "Nod")
		_place(delta, _ahead(), true)
		return
	_hold("hand")
	if listens:
		_show("Stand")
		_place(delta, _ahead(), false)
		return
	_s += _way * PACE * delta
	_mid = _at(_s)
	var dir: Vector2 = _ahead()
	_axis = _axis.slerp(_right(dir), clampf(delta * 4.0, 0.0, 1.0)).normalized() if _axis.dot(_right(dir)) > -0.95 else _right(dir)
	_show("Walk_Slow", "", PACE)
	_place(delta, dir, false)
	if (_way > 0.0 and _s >= _length) or (_way < 0.0 and _s <= 0.0):
		_way = -_way
		_rest = PAUSE


## A round dance for two: hand in hand along a small circle, then face to face, turning, and round again.
func _dance(delta: float) -> void:
	var at: Array = row["at"]
	var centre := Vector2(float(at[0]), float(at[1]))
	var part: float = fposmod(_clock, DANCE_WALK + DANCE_FACE)
	_hold("hand")
	if part < DANCE_WALK:
		_s += PACE * 1.15 * delta / ROUND
		var out: Vector2 = Vector2.RIGHT.rotated(_s)
		_mid = _mid.lerp(centre + out * ROUND, clampf(delta * 3.0, 0.0, 1.0))
		var dir: Vector2 = _right(out)
		var goal: Vector2 = _right(dir)
		_axis = _axis.rotated(clampf(_axis.angle_to(goal), -delta * 2.6, delta * 2.6)).normalized()
		_gap = move_toward(_gap, SIDE, delta * 0.5)
		_show("Walk_Formal", "", PACE * 1.15)
		_place(delta, dir, false)
		return
	_gap = move_toward(_gap, FACE, delta * 0.5)
	_axis = _axis.rotated(delta * 0.9)
	_show("Stand")
	_place(delta, _axis, true)


## Good night at the gate: hands held, and now and then arms round one another, or a short kiss.
func _gate(delta: float) -> void:
	_axis = _right(_ahead())
	var part: float = fposmod(_clock, FOND_EVERY)
	var fond: bool = part > FOND_EVERY - FOND_HOLD - Poses.EASE * 2.0
	var kind: String = _fond if fond else "hand"
	if fond and part > FOND_EVERY - Poses.EASE:
		_let_go()
	else:
		_hold(kind)
	if not fond and part < delta * 1.5:
		_fond = "hug" if _fond == "kiss" else "kiss"
	_gap = move_toward(_gap, float((Poses.SPECS[kind] as Dictionary)["gap"]), delta * 0.7)
	_show("Stand" if fond else "Talk", "Nod" if not fond else "")
	_place(delta, _axis, true)


## The arms find each other in `kind`; a pose of another kind is let go first.
func _hold(kind: String) -> void:
	for pose: SkeletonModifier3D in _pose:
		if str(pose.get(&"kind")) != kind:
			pose.set(&"wanted", 0.0)
			if float(pose.get(&"weight")) <= 0.01:
				pose.set(&"kind", kind)
		else:
			pose.set(&"wanted", 1.0)


func _let_go() -> void:
	for pose: SkeletonModifier3D in _pose:
		pose.set(&"wanted", 0.0)


## Both in `clip`, or the second in `other` turn about, so that one speaks and one listens. With a `pace` they walk.
func _show(clip: String, other: String = "", pace: float = 0.0) -> void:
	if pace > 0.0:
		_walk_as_one(clip, pace)
		return
	var turn: int = int(_clock / 6.0) % 2
	for i: int in _anim.size():
		if _anim[i] == null:
			continue
		var said: String = clip if other == "" or i == turn else other
		_anim[i].play(said, 1.0, 0.35)


## Both take steps of one length and set down the same foot together, however long their legs are (W35). The length is the
## mean of what was measured on their clips. A man's clip carries no number of its own, and he goes by hers.
func _walk_as_one(clip: String, pace: float) -> void:
	var sum: float = 0.0
	var known: Array[CastAnim] = []
	var walking: Array[CastAnim] = []
	for anim: CastAnim in _anim:
		if anim != null:
			walking.append(anim)
			if anim.own_pace(clip) > 0.0:
				known.append(anim)
				sum += anim.own_pace(clip)
	for anim: CastAnim in walking:
		anim.play(clip, pace * known.size() / sum if sum > 0.0 else anim.stride_rate(clip, pace, 1.0), 0.35)
	if walking.size() == 2:
		var first: CastAnim = known[0] if not known.is_empty() else walking[0]
		(walking[1] if first == walking[0] else walking[0]).keep_step(first)


## Puts the two at their ends of the axis, on the ground, looking along `dir` or at one another.
func _place(delta: float, dir: Vector2, face: bool) -> void:
	for i: int in 2:
		var end: float = -1.0 if i == 0 else 1.0
		var to: Vector2 = _mid + _axis * _gap * 0.5 * end
		var look: Vector2 = -_axis * end if face else dir
		var who: Node3D = _who[i]
		who.global_position = Vector3(to.x, who.global_position.y, to.y)
		who.rotation.y = rotate_toward(who.rotation.y, atan2(-look.x, -look.y), 3.2 * delta) if delta < 0.9 else atan2(-look.x, -look.y)
		_ray.from = who.global_position + Vector3.UP * 1.4
		_ray.to = who.global_position + Vector3.DOWN * 5.0
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
		if not hit.is_empty():
			who.global_position.y = lerpf(who.global_position.y, float(hit["position"].y), 0.35)
