class_name CastNpc
extends Node3D
## Somebody who means no harm: one of the thirteen, or a villager with a small round of chores. The person
## comes from data/npcs.json: look, clips to idle with, lines, an optional `round` of [x, z, clip, seconds]
## stops walked in turn, `hours` [from, to] outside of which nobody is there. One of the women of data/women has a
## `day` in place of a round, and WomanDay gives her the stops of the hour, a roof in rain and a lantern at night.

const NEAR := 24.0
const MIDDLE := 55.0
## Frames between two looks at somebody the camera is turned away from, unless they stand next to the player.
const UNSEEN := 6
const ARMS_REACH := 4.0
const LOOK_RANGE := 5.0
const TALK_SEC := 4.5
const PACE := 1.05
## Seconds in which one of the women comes to her full pace, as her clip goes over from standing to walking.
const GATHER := 0.3
const TURN := 2.6
const REACH := 1.5
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const Worn := preload("res://scripts/systems/people/worn.gd")
## Seconds between two looks at the clock and the sky by a woman who swims; metres from which nobody sees her come, go or
## change with the camera turned away, and with it turned to her.
const CHANGE_EVERY := 2.0
const BEHIND := 14.0
const TOO_FAR := 60.0
const FEELERS: Array[float] = [0.0, 40.0, -40.0, 80.0, -80.0]
const NOD_REST := 45.0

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
var _day: WomanDay
var _attending: bool = false
## W27-A: she is walking up to the player herself, so being near them does not stop her (romance/heart_open.gd).
var coming: bool = false
## W33: somebody else moves and turns her while this names the clip she keeps (romance/dancer.gd).
var led: String = ""
var _nod_rest: float = 0.0
var _nod_left: float = 0.0
var _was_near: bool = false
var _stuck: float = 0.0
## How much of her pace she has gathered.
var _going: float = 0.0
## She has gone in for the night: the director lets the body go.
var gone: bool = false
var _swims: bool = false
var _change_in: float = 0.0
var _plain: Dictionary = {}


func setup(who: String, entry: Dictionary) -> void:
	id = who
	person = entry
	name = "Npc_" + who
	_round = entry.get("round", [])
	_walks = _round.size() > 1
	# whoever sits or kneels turns nobody a shoulder
	_still = bool(entry.get("still", false))
	if entry.has("day"):
		_day = WomanDay.new()
		_walks = true


## `fixed`: the height was given in the data (a bridge, a courtyard), so the ground is not looked for.
func stand(at: Vector3, yaw_deg: float, fixed: bool) -> void:
	position = at
	_yaw = deg_to_rad(yaw_deg)
	rotation.y = _yaw
	_fixed = fixed


func _ready() -> void:
	_game = get_node_or_null(^"/root/Game")
	_plain = person
	_swims = Worn.swims(id, person, self)
	person = person.duplicate()
	person["look"] = Worn.look(id, _plain, _swims)
	var look: Dictionary = person.get("look", {})
	_scale = float(look.get("scale", 1.0))
	# The boys and girls of the village: romance/heart_life.gd offers nothing of courtship with one of them near.
	if is_child(look):
		add_to_group(&"children")
	_make_model(look)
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


func _make_model(look: Dictionary) -> void:
	_model = Worn.build("npc_", id, look)
	if _model == null:
		return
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


## Into her swimwear at the shore on a clear day and out of it when that is over or she leaves (Worn.swims), only while
## the player does not see her.
func _change(dt: float, away: float) -> void:
	_change_in -= dt
	if _change_in > 0.0 or not (_swims or _plain.has("water")):
		return
	_change_in = CHANGE_EVERY
	if busy() or not unseen(away) or Worn.swims(id, _plain, self) == _swims:
		return
	_swims = not _swims
	person["look"] = Worn.look(id, _plain, _swims)
	if _model != null:
		_model.queue_free()
	_make_model(person["look"])
	_next_clip()


func _exit_tree() -> void:
	if _body != null and _body.get_parent() == null:
		_body.queue_free()


func _make_talk() -> void:
	var lines: Array = person.get("lines", [])
	if lines.is_empty() and not person.has("say"):
		return
	talk = NpcTalk.new()
	talk.name = "Talk"
	talk.speaker = str(person.get("name", ""))
	talk.lines = lines
	talk.after = person.get("after", {})
	talk.prompt = str(person.get("prompt", "Speak" if person.has("say") else "Listen"))
	talk.who = self
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = REACH
	shape.shape = ball
	shape.position.y = 1.1
	talk.add_child(shape)
	add_child(talk)
	talk.spoke.connect(_on_spoke)
	# the HUD listens to every inscription under the level it was given; this one came later
	for hud: Node in get_tree().get_nodes_in_group(Hud.GROUP):
		hud.call(&"bind_level", self)


func _on_spoke() -> void:
	_talk_left = TALK_SEC
	if _model != null:
		_model.set_meta(&"speaks", TALK_SEC)


## The stops kept from now on (WomanDay); `at_once` when nobody is near enough to see her get there.
func take_round(stops: Array, at_once: bool) -> void:
	_round = stops
	_stop = 0
	_wait = 0.0
	_stuck = 0.0
	if at_once and not stops.is_empty():
		global_position = Vector3(float(stops[0][0]), global_position.y, float(stops[0][1]))
		_landed = false


## Turned to whoever is speaking with her until told otherwise (TalkPanel); `speak` is a line of her own just begun.
func attend(on: bool) -> void:
	_attending = on
	if _model != null:
		_model.set_meta(&"talking", on)


func speak() -> void:
	_talk_left = TALK_SEC
	if _model != null:
		_model.set_meta(&"speaks", TALK_SEC)


static func is_child(look: Dictionary) -> bool:
	return str(look.get("model", "")).ends_with("folk_youth.glb")


func model() -> Node3D:
	return _model


func face_height() -> float:
	return 1.56 * _scale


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
	if _skip < UNSEEN and away > ARMS_REACH and not _in_sight():
		_skip = UNSEEN
	_keep_hours()
	if _day != null:
		_day.keep(self, _game, away)
	if not _here or gone:
		return
	if not _landed and not _fixed:
		_landed = _drop_to_ground(3.0, 1.0)
	_change(dt, away)
	_live(dt, to, away)
	if anim != null:
		anim.advance(dt)


## In a talk, on her way to the player or led by somebody: not to be sent anywhere.
func busy() -> bool:
	return _attending or coming or led != ""


func unseen(away: float) -> bool:
	return away > TOO_FAR or away > BEHIND and not _in_sight()


## The stops she keeps now, for whoever took her from them for a while.
func stops_now() -> Array:
	return _day.stops if _day != null and not _day.stops.is_empty() else _round


## Whether the camera is turned this way. Behind its back a walk is kept up in long strides, which nobody sees.
func _in_sight() -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return true
	var to: Vector3 = global_position + Vector3.UP - camera.global_position
	return to.dot(-camera.global_basis.z) > to.length() * 0.42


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
	var gait: String = str(person.get("walk", "Walk_Slow"))
	var going: float = _going
	_going = 0.0
	var want: float = _yaw
	_talk_left = maxf(_talk_left - dt, 0.0)
	if led != "":
		if anim != null:
			anim.play(led, 1.0, 0.4)
		return
	var greets: bool = not coming and away < LOOK_RANGE * (1.0 if talk != null else 0.6) or _attending
	_nod(dt, greets)
	if greets and not _still:
		want = atan2(-to.x, -to.z)
	elif _walks and not _round.is_empty():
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
				_stuck = 0.0
				want = atan2(-(float(goal[4]) - global_position.x), -(float(goal[5]) - global_position.z)) if goal.size() > 5 else want
				if anim != null and goal.size() > 2:
					anim.play(str(goal[2]), 1.0, 0.35)
			else:
				walking = true
				way = _way_round(way.normalized(), dt, away, goal)
				want = atan2(-way.x, -way.z) if way != Vector3.ZERO else rotation.y
				_going = minf(going + dt / GATHER, 1.0) if anim != null and anim.own_pace(gait) > 0.0 else 1.0
				global_position += way * PACE * _scale * _going * dt
				_drop_to_ground(1.4, 0.35)
			_yaw = want
	rotation.y = rotate_toward(rotation.y, want, TURN * dt)
	if anim == null:
		return
	if walking:
		anim.play(gait, anim.stride_rate(gait, PACE, 1.0) * _going, 0.3)
		return
	if _talk_left > 0.0:
		anim.play(str(person.get("talk", "Talk")), 1.0, 0.3)
		return
	if _nod_left > 0.0:
		anim.play("Nod", 1.0, 0.25)
		return
	if _walks and not greets:
		return
	if _walks:
		anim.play("Stand", 1.0, 0.3)
		return
	_clip_left -= dt
	if _clip_left <= 0.0 or anim.current() == str(person.get("talk", "Talk")):
		_next_clip()


## A nod to the player the moment they come near, by day, and not again for a while.
func _nod(dt: float, near: bool) -> void:
	_nod_rest = maxf(_nod_rest - dt, 0.0)
	_nod_left = maxf(_nod_left - dt, 0.0)
	if near and not _was_near and _nod_rest <= 0.0 and _day != null and not _attending and not _day.night:
		_nod_rest = NOD_REST
		_nod_left = maxf(anim.length_of("Nod"), 0.8) if anim != null else 0.0
	_was_near = near


## The way to the next stop that no wall stands in; a body that makes no headway while nobody looks is put there.
func _way_round(way: Vector3, dt: float, away: float, goal: Array) -> Vector3:
	if _day == null:
		return way
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for angle: float in FEELERS:
		var tried: Vector3 = way.rotated(Vector3.UP, deg_to_rad(angle))
		_ray.from = global_position + Vector3.UP * 0.7
		_ray.to = _ray.from + tried * 1.1
		if space.intersect_ray(_ray).is_empty():
			_stuck = maxf(_stuck - dt, 0.0) if angle == 0.0 else _stuck + dt
			if _stuck > 7.0 and away > 16.0:
				take_round(_round.slice(_stop) + _round.slice(0, _stop), true)
			return tried
	_stuck += dt
	if _stuck > 4.0 and away > 16.0:
		global_position = Vector3(float(goal[0]), global_position.y, float(goal[1]))
		_landed = false
	return Vector3.ZERO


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
