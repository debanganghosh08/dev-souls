extends Node3D
## W24-F. A child of the player's House at home, in the home's own space (it is a child node of the built site): it
## keeps the day of data/family.json (table, play, a hand in the kitchen, the hearth), goes from room to room through
## the doors, and runs to the door when the player comes home. It is family and nothing else: it has no talk, no
## prompt, no gift and no touch; all it ever does toward the player is wave and call a line in passing.
## It never leaves the house, so its feet are on the floor's own height and nothing is looked for under them.

const Book := preload("res://scripts/systems/family/family_book.gd")
const GROUP := &"children"
const WALK := 0.95
const RUN := 2.7
const TURN := 7.0
const FLOOR := 0.12
const GREET_SEC := 7.0
const FAR := 60.0

signal called(who: String, line: String)

var record: Dictionary = {}
## Where this one stands among its brothers and sisters: nobody shares a spot.
var index: int = 0
var anim: CastAnim
var asleep: bool = false

var _model: Node3D
var _rooms: Dictionary = {}
var _day: Array = []
var _slot: int = -1
var _stops: Array = []
var _stop: int = 0
var _wait: float = 0.0
var _path: Array[Vector2] = []
var _room: String = "living"
var _clip: String = "Idle"
var _face: Vector2 = Vector2.ZERO
var _greet: float = 0.0
var _was_at_door: bool = true
var _fast: bool = false
var _size: float = 1.0


func setup(child: Dictionary, among: int) -> void:
	record = child
	index = among
	name = "Child_%d" % int(child.get("n", 0))
	_size = float(child.get("size", 1.0))


func _ready() -> void:
	add_to_group(GROUP)
	var book: Dictionary = Book.data()
	_rooms = book.get("rooms", {})
	_day = book.get("day", [])
	var look: Dictionary = record.get("look", {})
	var path: String = CastLook.MODELS + str(look.get("model", ""))
	if str(look.get("model", "")) != "" and ResourceLoader.exists(path): # never an adult's body in a child's place
		_model = CastLook.build(look, "child_%s_%d" % [record.get("mother", ""), int(record.get("n", 0))])
	if _model != null:
		_model.scale = Vector3.ONE * _size
		_model.rotation.y = PI
		add_child(_model)
		anim = CastAnim.of(_model, "children/kid.glb") # its own clips, solved for its own legs: no library
		for node: Node in _model.find_children("*", "GeometryInstance3D", true, false):
			var part: GeometryInstance3D = node as GeometryInstance3D
			if part.visibility_range_end <= 0.0:
				part.visibility_range_end = FAR
	position.y = FLOOR
	_play("Idle")
	if anim != null:
		anim.advance(randf() * 2.0)


## Put where the hour has it, at once: for the moment it is made, when nobody saw it come.
func place_now(hour: float) -> void:
	_take_slot(hour)
	if _stops.is_empty():
		return
	var stop: Array = _stops[_stop]
	_room = str(stop[0])
	var at: Vector2 = _own_spot(Vector2(float(stop[1]), float(stop[2])), _room)
	position = Vector3(at.x, FLOOR, at.y)
	_path.clear()
	_arrive()


## Called twice a second by the House: the hour, and where the player is in the home's own space.
func keep(hour: float, player: Vector2, awake: bool) -> void:
	if not awake:
		asleep = true
		return
	asleep = false
	var door: Dictionary = Book.data().get("door", {})
	var at_door: Array = door.get("at", [0.0, 0.0])
	var near: bool = player.distance_to(Vector2(float(at_door[0]), float(at_door[1]))) < float(door.get("reach", 3.5))
	if near and not _was_at_door and _greet <= 0.0:
		_run_to_greet(player)
	_was_at_door = near
	if _greet <= 0.0 and _slot_at(hour) != _slot and not _stops.is_empty():
		_take_slot(hour)
		_go_to_stop()
	if _greet > 0.0:
		_face = player


func _run_to_greet(player: Vector2) -> void:
	var spots: Array = Book.data().get("spots", [[0.0, 0.0]])
	var spot: Array = spots[index % spots.size()]
	_greet = GREET_SEC
	_fast = true
	_route_to("living", Vector2(float(spot[0]), float(spot[1])))
	_face = player
	var lines: Array = Book.data().get("greets", [])
	if index == 0 and not lines.is_empty():
		called.emit(str(record.get("name", "")), str(lines[randi() % lines.size()]))


## Bedtime: to the hearth, and no further round after it.
func go_to_bed(at: Vector2) -> void:
	_greet = 0.0
	_fast = false
	_stops = []
	_route_to("living", at)


func _slot_at(hour: float) -> int:
	var best: int = 0
	var least: float = 24.0
	for i: int in _day.size():
		var since: float = fposmod(hour - float(_day[i][0]), 24.0)
		if since < least:
			least = since
			best = i
	return best


func _take_slot(hour: float) -> void:
	_slot = _slot_at(hour)
	_stops = _day[_slot][1] if not _day.is_empty() else []
	_stop = index % maxi(_stops.size(), 1)


func _go_to_stop() -> void:
	if _stops.is_empty():
		return
	var stop: Array = _stops[_stop]
	_fast = false
	_route_to(str(stop[0]), _own_spot(Vector2(float(stop[1]), float(stop[2])), str(stop[0])))


# A little aside of the stop itself, so two children at one table are two.
func _own_spot(at: Vector2, room: String) -> Vector2:
	if index == 0:
		return at
	var a: float = float(index) * 2.4
	var to: Vector2 = at + Vector2(cos(a), sin(a)) * (0.42 + 0.08 * float(index % 3))
	var box: Array = (_rooms.get(room, {}) as Dictionary).get("box", [])
	if box.size() == 4:
		to = Vector2(clampf(to.x, float(box[0]), float(box[2])), clampf(to.y, float(box[1]), float(box[3])))
	return to


# Through the doors: every room opens on the living room.
func _route_to(room: String, to: Vector2) -> void:
	_path.clear()
	if room != _room:
		for through: String in [_room, room]:
			if through != "living":
				var door: Array = ((_rooms.get(through, {}) as Dictionary).get("doors", {}) as Dictionary).get("living", [0.0, 0.0])
				_path.append(Vector2(float(door[0]), float(door[1])))
	_path.append(to)
	_room = room


func _arrive() -> void:
	if _greet > 0.0:
		_play("Wave")
		return
	if _stops.is_empty():
		_play("Idle")
		return
	var stop: Array = _stops[_stop]
	_wait = float(stop[4]) * (0.8 + 0.4 * randf())
	_face = Vector2(float(stop[5]), float(stop[6])) if stop.size() > 6 else Vector2.ZERO
	_play(str(stop[3]))


func _play(clip: String) -> void:
	_clip = clip
	if anim != null and not anim.play(clip):
		anim.play("Idle")


func _process(delta: float) -> void:
	if asleep:
		return
	var here := Vector2(position.x, position.z)
	if not _path.is_empty():
		var to: Vector2 = _path[0]
		var way: Vector2 = to - here
		var speed: float = RUN if _fast else WALK
		if way.length() < maxf(speed * delta, 0.06):
			_path.remove_at(0)
			if _path.is_empty():
				_arrive()
		else:
			var step: Vector2 = way.normalized() * speed * delta
			position.x += step.x
			position.z += step.y
			_turn(way, delta)
			var clip: String = "Run" if _fast else "Walk"
			if anim != null and _clip != clip:
				_play(clip)
			if anim != null:
				anim.play(clip, anim.stride_rate(clip, speed, _size * 0.74))
	else:
		if _face != Vector2.ZERO and _face.distance_to(here) > 0.2:
			_turn(_face - here, delta)
		if _greet > 0.0:
			_greet -= delta
			if _greet <= 0.0:
				_go_to_stop()
		else:
			_wait -= delta
			if _wait <= 0.0 and _stops.size() > 1:
				_stop = (_stop + 1) % _stops.size()
				_go_to_stop()
	if anim != null:
		anim.advance(delta)


func _turn(way: Vector2, delta: float) -> void:
	rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.y), minf(TURN * delta, 1.0))
