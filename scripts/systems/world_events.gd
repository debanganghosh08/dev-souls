extends Node3D
## The Vale does things by itself: somebody is set upon on the path, the dead dig themselves out at night, wolves
## pick up a scent, a village is raided at dusk, a star comes down. data/events.json says what and when. One event
## at a time, on ground that people walk, and never while the player is already fighting. Everything an event put
## into the world is taken out again when the player leaves it behind.

const Turn := preload("res://scripts/systems/frame_turn.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const StarFall := preload("res://scripts/systems/star_fall.gd")
const DATA := "res://data/events.json"
const LEFT_BEHIND := 130.0
const LOOK_SEC := 0.5
const STEEP := 28.0
## A woman is only met on the road when her own place is this far off, so that she is never in two places.
const FAR_FROM_HOME := 150.0

@export var area: String = "vale"

var _events: Array = []
var _every: Array = [100, 210]
var _spots := PackedVector2Array()
var _rested: Dictionary = {} # event id -> game hours, counted on, when it may happen again
var _wait: float = 0.0
var _look: float = 0.0
var _clock: float = 0.0
var _last_hour: float = -1.0
var _rng := RandomNumberGenerator.new()
var _player: Node3D
var _game: Node
var _flags: Node
var _inventory: Node
var _hf: Heightfield
var _places: Dictionary = {}
# the one that is going on
var _now: Dictionary = {}
var _centre: Vector3 = Vector3.ZERO
var _to_make: Array[String] = []
var _foes: Array[Enemy] = []
var _woman: String = ""
var _npc: CastNpc
var _others: Array[Node] = []


func _ready() -> void:
	_rng.randomize()
	_game = get_node_or_null(^"/root/Game")
	_flags = get_node_or_null(^"/root/Flags")
	_inventory = get_node_or_null(^"/root/Inventory")
	_places = Places.load_file()
	var data: Dictionary = EnemyTable.read(DATA)
	_events = data.get("events", [])
	_every = data.get("every", _every)
	_spots = spots_of(EnemyTable.read("res://data/areas/%s_paths.json" % area))
	_wait = _pause()
	if _game != null:
		_game.respawned.connect(clear)


func _pause() -> float:
	return _rng.randf_range(float(_every[0]), float(_every[1]))


## Where people walk: every point of every path.
static func spots_of(paths: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for row: Dictionary in paths.get("paths", []):
		var points: Array = row.get("points", [])
		for i: int in range(0, points.size() - 1, 2):
			out.append(Vector2(float(points[i]), float(points[i + 1])))
	return out


## Which way `to` lies from `from`, in words.
static func bearing(from: Vector2, to: Vector2) -> String:
	return Places.compass_long(Places.bearing_of(to - from))


## The rows that may happen at `hour`, `clock` hours into the journey, `village` metres from the nearest village.
static func possible(events: Array, hour: float, clock: float, rested: Dictionary, village: float) -> Array:
	return events.filter(func(row: Dictionary) -> bool:
		var hours: Array = row.get("hours", [0, 24])
		return Women.in_span(hour, float(hours[0]), float(hours[1])) and clock >= float(rested.get(row["id"], 0.0)) \
				and (not row.has("village") or village <= float(row["village"])))


static func pick(rows: Array, roll: float) -> Dictionary:
	var all: float = 0.0
	for row: Dictionary in rows:
		all += float(row.get("weight", 1))
	var at: float = roll * all
	for row: Dictionary in rows:
		at -= float(row.get("weight", 1))
		if at <= 0.0:
			return row
	return {}


## The kinds of enemy a row brings, one entry a head.
static func muster(row: Dictionary, rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	for kind: String in row.get("enemies", {}):
		var span: Array = row["enemies"][kind]
		for _i: int in rng.randi_range(int(span[0]), int(span[1])):
			out.append(kind)
	return out


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		return
	if _game != null and _game.state != _game.State.PLAYING:
		return
	if not _to_make.is_empty():
		if Turn.take():
			_make_foe(_to_make.pop_back())
		return
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_SEC
	if _hf == null:
		var terrain: Node = get_parent().get_node_or_null(^"Terrain")
		_hf = terrain.get(&"heightfield") as Heightfield if terrain != null else null
		return
	_count_hours()
	if not _now.is_empty():
		_watch()
		return
	_wait -= LOOK_SEC
	if _wait <= 0.0:
		_wait = _pause() if _begin_any() else 12.0


func _count_hours() -> void:
	var hour: float = _hour()
	if _last_hour >= 0.0:
		_clock += fposmod(hour - _last_hour, 24.0)
	_last_hour = hour


func _hour() -> float:
	return float(_game.time_of_day) if _game != null else 12.0


func _begin_any() -> bool:
	if _in_trouble():
		return false
	var here := Vector2(_player.global_position.x, _player.global_position.z)
	var rows: Array = possible(_events, _hour(), _clock, _rested, _village(here).get("away", INF))
	var row: Dictionary = pick(rows, _rng.randf())
	return not row.is_empty() and begin(row)


## Fighting, hurt, swimming, or somewhere that is not the open country: a hall, the catacombs.
func _in_trouble() -> bool:
	var at: Vector3 = _player.global_position
	if absf(at.y - _hf.height_at(at.x, at.z)) > 2.5 or _hf.is_underwater(at.x, at.z):
		return true
	if _player.has_method(&"health_fraction") and float(_player.call(&"health_fraction")) < 0.4:
		return true
	for foe: Node in get_tree().get_nodes_in_group(Enemy.GROUP):
		if foe is Enemy and (foe as Enemy).is_engaged():
			return true
	return false


## The nearest village: {name, away}.
func _village(here: Vector2) -> Dictionary:
	var best: Dictionary = {}
	for place: Dictionary in _places.get("places", []):
		if str(place.get("kind", "")) != "village":
			continue
		var away: float = here.distance_to(Vector2(float(place["at"][0]), float(place["at"][1])))
		if best.is_empty() or away < float(best["away"]):
			best = {"name": str(place["name"]), "away": away}
	return best


## Starts one row now, if there is ground for it. Public for tests and tools.
func begin(row: Dictionary) -> bool:
	var here := Vector2(_player.global_position.x, _player.global_position.z)
	var spot: Vector2 = _spot(here, float(row["near"]), float(row["far"]))
	if not spot.is_finite():
		return false
	_centre = _on_ground(spot)
	_woman = ""
	if str(row["kind"]) in ["rescue", "raid"]:
		_woman = _somebody(here, str(row["kind"]) == "raid")
		if _woman == "":
			return false
	_now = row
	_rested[row["id"]] = _clock + float(row.get("rest", 4))
	_to_make = muster(row, _rng)
	if row["kind"] == "rescue":
		_put_woman()
	elif row["kind"] == "star":
		_drop_star()
	_say("", _line(row.get("say", []), bearing(here, spot)))
	return true


## A place on a path between `near` and `far` metres off that is dry and level; INF when there is none.
func _spot(here: Vector2, near: float, far: float) -> Vector2:
	var found := PackedVector2Array()
	for spot: Vector2 in _spots:
		var away: float = here.distance_to(spot)
		if away >= near and away <= far:
			found.append(spot)
	for _i: int in mini(found.size(), 8):
		var spot: Vector2 = found[_rng.randi() % found.size()]
		if _fit(spot):
			return spot
	# nobody walks here: any open ground will do for what is not a person
	for _i: int in 8:
		var spot: Vector2 = here + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(near, far)
		if found.is_empty() and _fit(spot):
			return spot
	return Vector2.INF


func _fit(spot: Vector2) -> bool:
	if not _hf.sample_walkable(spot.x, spot.y, STEEP):
		return false
	var at: Vector3 = _on_ground(spot)
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.UP * 0.6, 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _on_ground(spot: Vector2) -> Vector3:
	return Vector3(spot.x, _hf.height_at(spot.x, spot.y), spot.y)


## One of the women: on the road one whose home is far off, in a raid the nearest of those who live here.
func _somebody(here: Vector2, at_home: bool) -> String:
	var known: Array[String] = []
	var nearest: float = INF
	var neighbour: String = ""
	var with: String = Trust.companion(_flags)
	for id: String in Women.all():
		if id == with:
			continue
		var home: Array = Women.of(id).get("at", [0, 0])
		var away: float = here.distance_to(Vector2(float(home[0]), float(home[1])))
		if away > FAR_FROM_HOME:
			known.append(id)
		if away < nearest:
			nearest = away
			neighbour = id
	if at_home:
		return neighbour
	return known[_rng.randi() % known.size()] if not known.is_empty() else ""


func _put_woman() -> void:
	var entry: Dictionary = Women.of(_woman).duplicate(true)
	for key: String in ["day", "asleep", "hours", "round"]:
		entry.erase(key)
	_npc = CastNpc.new()
	_npc.setup(_woman, entry)
	_npc.stand(_centre, _rng.randf() * 360.0, false)
	add_child(_npc)


func _make_foe(kind: String) -> void:
	var angle: float = _rng.randf() * TAU
	var off: Vector2 = Vector2.from_angle(angle) * _rng.randf_range(2.2, 4.5)
	var foe := Enemy.new()
	if not foe.setup(kind):
		foe.free()
		return
	foe.position = _on_ground(Vector2(_centre.x, _centre.z) + off) + Vector3.UP * 0.1
	add_child(foe)
	foe.look_at(_centre + (Vector3.UP * (foe.position.y - _centre.y)), Vector3.UP)
	_foes.append(foe)
	if bool(_now.get("rise", false)) and foe.model != null:
		var stands: float = foe.model.position.y
		foe.model.position.y = stands - 1.9
		foe.create_tween().tween_property(foe.model, ^"position:y", stands, 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	if _now.get("kind", "") != "rescue":
		foe.alarm()


func _drop_star() -> void:
	var gift: StringName = &""
	var wanted: Array = (_now.get("gifts", []) as Array).filter(func(id: String) -> bool:
		return _inventory != null and not (_inventory.definition(StringName(id)) as Dictionary).is_empty() and not _inventory.has(StringName(id)))
	if not wanted.is_empty():
		gift = StringName(str(wanted[_rng.randi() % wanted.size()]))
	var star: StarFall = StarFall.new()
	add_child(star)
	star.fall(_centre, _player.global_position, gift, _inventory)
	_others.append(star)


# Twice a second while something is going on: is it over, or left behind?
func _watch() -> void:
	if _player.global_position.distance_to(_centre) > LEFT_BEHIND:
		clear()
		return
	if _now["kind"] == "star":
		return
	for foe: Enemy in _foes:
		if is_instance_valid(foe) and not foe.is_dead():
			return
	_won()


func _won() -> void:
	var line: String = _line(_now.get("done", []), "")
	var speaker: String = ""
	if _woman != "" and _flags != null:
		Trust.add(_flags, _woman)
		_flags.set_flag(StringName("saved/" + _woman))
		if _npc != null and is_instance_valid(_npc):
			speaker = str(Women.of(_woman).get("name", ""))
			_npc.attend(true)
			_npc.speak()
	_say(speaker, line)
	# she stays, to be talked to, until the player walks on
	if _npc != null:
		_now = {"id": "after", "kind": "star"}
	else:
		_now = {}


func _line(lines: Array, way: String) -> String:
	if lines.is_empty():
		return ""
	return str(lines[_rng.randi() % lines.size()]).replace("%s", way).replace("%n", str(Women.of(_woman).get("name", "")) if _woman != "" else "")


func _say(speaker: String, line: String) -> void:
	if line == "":
		return
	for hud: Node in get_tree().get_nodes_in_group(Hud.GROUP):
		hud.call(&"say", speaker, line)


func going_on() -> String:
	return str(_now.get("id", ""))


## Takes out of the world whatever the event put into it.
func clear() -> void:
	for foe: Enemy in _foes:
		if is_instance_valid(foe):
			foe.make_whole()
			foe.queue_free()
	_foes.clear()
	for node: Node in _others:
		if is_instance_valid(node):
			node.queue_free()
	_others.clear()
	if _npc != null and is_instance_valid(_npc):
		_npc.queue_free()
	_npc = null
	_to_make.clear()
	_now = {}
