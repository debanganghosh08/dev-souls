class_name CastNpc
extends Node3D
## Somebody who means no harm: one of the thirteen, or a villager with a small round of chores. The person
## comes from data/npcs.json: look, clips to idle with, lines, an optional `round` of [x, z, clip, seconds]
## stops walked in turn, `hours` [from, to] outside of which nobody is there.

const NEAR := 24.0
const MIDDLE := 55.0
const LOOK_RANGE := 5.0
const TALK_SEC := 4.5
const PACE := 1.05
const TURN := 2.6
const REACH := 1.5

var person: Dictionary = {}
var id: String = ""
var anim: CastAnim
var talk: NpcTalk
var _player: Node3D
var _game: Node
var _yaw: float = 0.0
var _clip_at: int = 0
var _clip_left: float = 0.0
var _talk_left: float = 0.0
var _behind: float = 0.0
var _skip: int = 0
var _round: Array = []
var _stop: int = 0
var _wait: float = 0.0
var _landed: bool = false
var _fixed: bool = false
var _walks: bool = false
var _still: bool = false
var _body: StaticBody3D
var _ray: PhysicsRayQueryParameters3D
var _scale: float = 1.0
var _model: Node3D
var _here: bool = true


func setup(who: String, entry: Dictionary) -> void:
	id = who
	person = entry
	name = "Npc_" + who
	_round = entry.get("round", [])
	_walks = _round.size() > 1
	# whoever sits or kneels turns nobody a shoulder
	_still = bool(entry.get("still", false))


## `fixed`: the height was given in the data (a bridge, a courtyard), so the ground is not looked for.
func stand(at: Vector3, yaw_deg: float, fixed: bool) -> void:
	position = at
	_yaw = deg_to_rad(yaw_deg)
	rotation.y = _yaw
	_fixed = fixed


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	var look: Dictionary = person.get("look", {})
	_scale = float(look.get("scale", 1.0))
	_model = CastLook.build(look, "npc_" + id, EnemyTable.gear())
	if _model != null:
		_model.scale = Vector3.ONE * _scale
		_model.rotation.y = PI
		_model.position.y = float(look.get("sink", 0.0))
		add_child(_model)
		anim = CastAnim.of(_model, str(look.get("model", "")))
		var parts: Array[GeometryInstance3D] = []
		CastLook.parts_of(_model, parts)
		for part: GeometryInstance3D in parts:
			if part.visibility_range_end <= 0.0: # a face or a buckle knows its own
				part.visibility_range_end = 110.0
	var seat: String = str(person.get("seat", ""))
	if seat != "" and ResourceLoader.exists(seat):
		var stool: Node3D = (load(seat) as PackedScene).instantiate() as Node3D
		var place: Array = person.get("seat_at", [0.0, 0.0, 0.0, 1.0])
		stool.position = Vector3(float(place[0]), float(place[1]), float(place[2]))
		stool.scale = Vector3.ONE * float(place[3])
		add_child(stool)
	_body = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7 * _scale
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	_body.add_child(shape)
	if not bool(look.get("ghost", false)):
		add_child(_body)
	_ray = PhysicsRayQueryParameters3D.new()
	_ray.collision_mask = 1
	_ray.exclude = [_body.get_rid()]
	_make_talk()
	_next_clip()
	if anim != null:
		anim.advance(randf() * 3.0)


func _exit_tree() -> void:
	if _body != null and _body.get_parent() == null:
		_body.queue_free()


func _make_talk() -> void:
	var lines: Array = person.get("lines", [])
	if lines.is_empty():
		return
	talk = NpcTalk.new()
	talk.name = "Talk"
	talk.speaker = str(person.get("name", ""))
	talk.lines = lines
	talk.after = person.get("after", {})
	talk.prompt = str(person.get("prompt", "Listen"))
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = REACH
	shape.shape = ball
	shape.position.y = 1.1
	talk.add_child(shape)
	add_child(talk)
	talk.spoke.connect(_on_spoke)
	# the HUD listens to every inscription under the level it was given; this one came later
	for hud: Node in get_tree().root.find_children("*", "Hud", true, false):
		hud.call(&"bind_level", self)


func _on_spoke() -> void:
	_talk_left = TALK_SEC


func _process(delta: float) -> void:
	_behind += delta
	_skip -= 1
	if _skip > 0:
		return
	var dt: float = _behind
	_behind = 0.0
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	var to: Vector3 = _player.global_position - global_position
	var away: float = to.length()
	_skip = 1 if away < NEAR else (3 if away < MIDDLE else 9)
	_keep_hours()
	if not _here:
		return
	if not _landed and not _fixed:
		_landed = _drop_to_ground(3.0, 1.0)
	_live(dt, to, away)
	if anim != null:
		anim.advance(dt)


func _keep_hours() -> void:
	var hours: Array = person.get("hours", [])
	if hours.size() != 2 or _game == null:
		return
	var now: float = float(_game.get(&"time_of_day")) if _game.get(&"time_of_day") != null else 12.0
	var from: float = float(hours[0])
	var to: float = float(hours[1])
	var here: bool = now >= from and now < to if from < to else now >= from or now < to
	if here == _here:
		return
	_here = here
	visible = here
	if talk != null:
		talk.collision_layer = Interactable.INTERACTABLE_LAYER if here else 0


func _live(dt: float, to: Vector3, away: float) -> void:
	var walking: bool = false
	var want: float = _yaw
	_talk_left = maxf(_talk_left - dt, 0.0)
	var greets: bool = away < LOOK_RANGE * (1.0 if talk != null else 0.6)
	if greets and not _still:
		want = atan2(-to.x, -to.z)
	elif _walks:
		if _wait > 0.0:
			_wait -= dt
			if _wait <= 0.0:
				_stop = (_stop + 1) % _round.size()
		else:
			var goal: Array = _round[_stop]
			var way := Vector3(float(goal[0]) - global_position.x, 0.0, float(goal[1]) - global_position.z)
			if way.length() < 0.35:
				_wait = float(goal[3]) if goal.size() > 3 else 5.0
				_clip_left = 0.0
				if anim != null and goal.size() > 2:
					anim.play(str(goal[2]), 1.0, 0.35)
			else:
				walking = true
				want = atan2(-way.x, -way.z)
				global_position += way.normalized() * PACE * _scale * dt
				_drop_to_ground(1.4, 0.35)
			_yaw = want
	rotation.y = rotate_toward(rotation.y, want, TURN * dt)
	if anim == null:
		return
	if walking:
		var gait: String = str(person.get("walk", "Walk_Slow"))
		anim.play(gait, anim.stride_rate(gait, PACE, 1.0), 0.3)
		return
	if _talk_left > 0.0:
		anim.play(str(person.get("talk", "Talk")), 1.0, 0.3)
		return
	if _walks and not greets:
		return
	if _walks:
		anim.play("Stand", 1.0, 0.3)
		return
	_clip_left -= dt
	if _clip_left <= 0.0 or anim.current() == str(person.get("talk", "Talk")):
		_next_clip()


## The idle clips take turns, so nobody loops one gesture for ever.
func _next_clip() -> void:
	var clips: Array = person.get("idle", ["Stand"])
	if anim == null or clips.is_empty():
		return
	_clip_at = (_clip_at + 1) % clips.size()
	var clip: String = str(clips[_clip_at])
	anim.play(clip, 1.0, 0.4)
	_clip_left = maxf(anim.length_of(clip), 0.5) * (1.0 if clips.size() > 1 else 100.0)
	if clips.size() > 1 and _clip_at == 0:
		_clip_left *= float(randi_range(2, 4))


func _drop_to_ground(up: float, blend: float) -> bool:
	_ray.from = global_position + Vector3.UP * up
	_ray.to = global_position + Vector3.DOWN * 5.0
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return false
	global_position.y = lerpf(global_position.y, float(hit["position"].y), blend)
	return true
