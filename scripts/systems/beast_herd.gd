extends RefCounted
## One post of data/spawns/vale_beasts.json and the beasts that live at it. A herd grazes inside the open ground
## round its post (`open`: how far that ground reaches in sixteen directions, measured by tools/place_beasts.gd), so
## nobody has to ask the world about water, cliffs or walls while they run. Fear is the herd's: what one sees all flee.

const Body := preload("res://scripts/systems/beast_body.gd")

const SECTORS := 16
## Metres from the edge of the open ground at which a running beast begins to turn along it.
const EDGE := 4.0
const CALM_SEC := 1.6

var id: String = ""
var kind_id: String = ""
var kind: Dictionary = {}
var at := Vector3.ZERO
var count: int = 1
var spread: float = 5.0
var open := PackedFloat32Array()
var bodies: Array[Body] = []
## How many of them the player has killed since the last rest.
var fallen: int = 0
var alarmed: bool = false
var threat := Vector2.ZERO
## Seconds since it last looked round (the director counts).
var waited: float = 0.0
var _calm: float = 0.0
var _rng := RandomNumberGenerator.new()
var _centre := Vector2.ZERO


static func from_dict(entry: Dictionary, kinds: Dictionary) -> RefCounted:
	var kind_name: String = str(entry.get("kind", ""))
	if not kinds.has(kind_name):
		return null
	var out = new()
	out.kind_id = kind_name
	out.kind = kinds[kind_name]
	out.id = str(entry.get("id", kind_name))
	out.at = Vector3(float(entry.get("x", 0.0)), 0.0, float(entry.get("z", 0.0)))
	out.count = int(entry.get("n", 1))
	out.spread = float(entry.get("spread", 5.0))
	for reach: Variant in entry.get("open", []):
		out.open.append(float(reach))
	out._rng.seed = hash(out.id)
	return out


## Whether a post's bodies should exist: built inside `near`, kept until `far`.
static func wanted(live: bool, away: float, near: float, far: float) -> bool:
	return away < far if live else away < near


## Fear with a memory: it begins inside `fear` and lasts until the threat is beyond `calm`.
static func afraid(was: bool, away: float, fear: float, calm: float) -> bool:
	return away < calm if was else away < fear


## How far the open ground reaches from the post toward `offset` (metres); everything when nothing was measured.
static func reach(open_ground: PackedFloat32Array, offset: Vector2) -> float:
	var n: int = open_ground.size()
	if n == 0:
		return INF
	var turn: float = fposmod(atan2(offset.y, offset.x), TAU) / TAU * float(n)
	var low: int = int(turn) % n
	return lerpf(open_ground[low], open_ground[(low + 1) % n], turn - floorf(turn))


## Which way a frightened beast runs: from the threat, a little toward its herd, apart from its neighbour, and along
## the edge of its ground rather than over it. `offset` is where it stands from the post, `room` what reach() says.
static func flight(offset: Vector2, from_threat: Vector2, to_centre: Vector2, from_neighbour: Vector2, apart: float, room: float) -> Vector2:
	var away: Vector2 = from_threat.normalized() if from_threat.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var way: Vector2 = away
	if to_centre.length_squared() > 16.0:
		way += to_centre.normalized() * 0.35
	var gap: float = from_neighbour.length()
	if gap < apart and gap > 0.001:
		way += from_neighbour / gap * (1.0 - gap / apart) * 1.2
	var out: float = offset.length()
	if out > room - EDGE and out > 0.01:
		var radial: Vector2 = offset / out
		var along := Vector2(-radial.y, radial.x)
		if along.dot(away) < 0.0:
			along = -along
		var press: float = clampf((out - (room - EDGE)) / EDGE, 0.0, 1.5)
		way -= radial * maxf(way.dot(radial), 0.0)
		way = way.lerp(along, minf(press, 1.0)) - radial * press
	return way.normalized() if way.length_squared() > 0.0001 else away


## The stride rate that keeps feet from sliding: ground speed over what the clip covers at this size.
static func stride_rate(pace: float, clip_mps: float, cap: float) -> float:
	return clampf(pace / maxf(clip_mps, 0.05), 0.4, cap)


func is_live() -> bool:
	return not bodies.is_empty()


func missing() -> int:
	return count - fallen - bodies.size()


## Where the next body of this herd is put down: its own corner of the post, inside the open ground.
func place(index: int) -> Vector2:
	var turn: float = float(index) * 2.399963 + _rng.randf() * 0.6
	var out: float = spread * sqrt((float(index) + 0.5) / float(maxi(count, 1)))
	var off := Vector2(cos(turn), sin(turn)) * out
	var room: float = reach(open, off)
	if out > room - 1.5:
		off = off.normalized() * maxf(room - 1.5, 0.0)
	return Vector2(at.x, at.z) + off


func add(body: Body) -> void:
	bodies.append(body)
	body.heading = Vector2.from_angle(_rng.randf() * TAU)
	body.rotation.y = atan2(body.heading.x, body.heading.y)
	body.idle(_rng.randi(), _rng.randf_range(2.0, 12.0))


## Something hurt one of them, or came too near: all of them know within half a second.
func alarm(from: Vector2) -> void:
	threat = from
	_calm = 0.0
	if alarmed:
		return
	alarmed = true
	for body: Body in bodies:
		body.slow = _rng.randf() * 0.5


## Looks round and decides for every beast (a few times a second). `player` and `riders` are where the threats are.
func think(delta: float, player: Vector2, riders: PackedVector2Array) -> void:
	var fear: float = float(kind.get("fear", 9.0))
	var calm: float = float(kind.get("calm", 18.0))
	var nearest: float = INF
	var worst: Vector2 = threat
	_centre = Vector2.ZERO
	for body: Body in bodies:
		var here := Vector2(body.position.x, body.position.z)
		_centre += here
		var d: float = here.distance_squared_to(player)
		if d < nearest:
			nearest = d
			worst = player
		for rider: Vector2 in riders:
			d = here.distance_squared_to(rider) * 0.36
			if d < nearest:
				nearest = d
				worst = rider
	if bodies.is_empty():
		return
	_centre /= float(bodies.size())
	nearest = sqrt(nearest)
	if fear > 0.0 and afraid(alarmed, nearest, fear, calm):
		alarm(worst)
	elif alarmed:
		_calm += delta
		if _calm > CALM_SEC:
			alarmed = false
	var flies: bool = bool(kind.get("flies", false))
	for i: int in bodies.size():
		var body: Body = bodies[i]
		if body.state == Body.DEAD:
			continue
		if flies:
			_bird(body, delta)
		elif alarmed:
			_flee(body, i, delta)
		else:
			_graze(body, delta, player)


func _flee(body: Body, index: int, delta: float) -> void:
	if body.slow > 0.0:
		body.slow -= delta
		return
	var here := Vector2(body.position.x, body.position.z)
	var post := Vector2(at.x, at.z)
	var near := Vector2(1000.0, 0.0)
	for j: int in bodies.size():
		if j != index:
			var gap: Vector2 = here - Vector2(bodies[j].position.x, bodies[j].position.z)
			if gap.length_squared() < near.length_squared():
				near = gap
	var off: Vector2 = here - post
	body.heading = flight(off, here - threat, _centre - here, near, float(kind.get("apart", 1.6)), reach(open, off))
	if body.state != Body.FLEE:
		body.go(Body.FLEE, float(kind.get("run", 4.0)) * _rng.randf_range(0.88, 1.06), true)


func _graze(body: Body, delta: float, player: Vector2) -> void:
	var here := Vector2(body.position.x, body.position.z)
	match body.state:
		Body.FLEE:
			body.idle(1 + _rng.randi() % 2, _rng.randf_range(2.0, 5.0))
		Body.STROLL:
			body.timer -= delta
			var to: Vector2 = body.goal - here
			if to.length_squared() < 0.5 or body.timer <= 0.0:
				body.idle(_rng.randi(), _rng.randf_range(4.0, 14.0))
			else:
				body.heading = to.normalized()
		_:
			body.timer -= delta
			var watch: float = float(kind.get("watch", 0.0))
			if watch > 0.0 and here.distance_squared_to(player) < watch * watch:
				# a dog looks at who comes
				body.heading = (player - here).normalized()
				body.rotation.y = lerp_angle(body.rotation.y, atan2(body.heading.x, body.heading.y), 0.35)
			elif body.timer <= 0.0:
				_stroll(body, here)


func _stroll(body: Body, here: Vector2) -> void:
	var post := Vector2(at.x, at.z)
	var to: Vector2 = here.lerp(post, 0.35) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, maxf(spread, 2.0))
	var off: Vector2 = to - post
	var room: float = reach(open, off) - 2.0
	if off.length() > room:
		to = post + off.normalized() * maxf(room, 0.0)
	if to.distance_squared_to(here) < 1.0:
		body.idle(_rng.randi(), _rng.randf_range(3.0, 9.0))
		return
	body.goal = to
	body.heading = (to - here).normalized()
	body.go(Body.STROLL, float(kind.get("walk", 0.7)), false)
	body.timer = to.distance_to(here) / maxf(body.speed, 0.1) + 1.0


# Ravens: on the ground until the herd takes fright, then up and round the post until the air is clear.
func _bird(body: Body, delta: float) -> void:
	var here := Vector2(body.position.x, body.position.z)
	var post := Vector2(at.x, at.z)
	var high: float = float(kind.get("height_air", 11.0))
	match body.state:
		Body.FLY:
			var off: Vector2 = here - post
			var ring: float = float(kind.get("ring", 14.0))
			var out: float = maxf(off.length(), 0.01)
			var round := Vector2(-off.y, off.x) / out
			body.heading = (round + off / out * clampf((ring - out) / ring, -1.0, 1.0) * 1.4).normalized()
			body.climb = clampf((high - body.air) * 0.8, -1.5, 3.2)
			body.tilt = -clampf(body.climb * 0.12, -0.3, 0.45)
			if not alarmed:
				body.timer -= delta
				if body.timer <= 0.0:
					body.state = Body.LAND
					body.goal = place(_rng.randi() % maxi(count, 1))
		Body.LAND:
			if alarmed:
				_take_off(body, here)
				return
			var to: Vector2 = body.goal - here
			var far: float = to.length()
			body.heading = to / maxf(far, 0.01)
			body.climb = -clampf(body.air / maxf(far / maxf(body.speed, 0.1), 0.4), 0.6, 4.0)
			body.tilt = 0.25
			if body.air <= 0.05 and far < 1.5:
				body.climb = 0.0
				body.air = 0.0
				body.tilt = 0.0
				body.idle(_rng.randi(), _rng.randf_range(3.0, 9.0))
			elif body.air <= 0.05:
				body.air = 0.3
		_:
			if alarmed:
				if body.slow > 0.0:
					body.slow -= delta
				else:
					_take_off(body, here)
			else:
				_graze(body, delta, here)


func _take_off(body: Body, here: Vector2) -> void:
	body.heading = (here - threat).normalized() if here.distance_squared_to(threat) > 0.01 else Vector2(0.0, 1.0)
	body.state = Body.FLY
	body.speed = float(kind.get("run", 7.0)) * _rng.randf_range(0.9, 1.1)
	body.climb = 3.0
	body.timer = _rng.randf_range(5.0, 11.0)
	body.play(&"fly", 1.0, 0.12)
