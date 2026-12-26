extends Node
## W27-A. The couples of the Vale (data/couples.json): grown villagers, never one of the women the player may court.
## At most two pairs have bodies at a time, only within forty metres of the player and only at their hours, made one
## body a frame like everything else, and only while the cast itself leaves room. A child within fourteen metres of
## a pair, or a living enemy within thirty, and they stand apart (couple.gd).

const Couple := preload("res://scripts/systems/romance/couple.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const World := preload("res://scripts/systems/romance/open_world.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const Turn := preload("res://scripts/systems/frame_turn.gd")
const DATA := "res://data/couples.json"
const MOST := 2
const NEAR := 40.0
const FAR := 52.0
## Nobody appears out of the air in front of the player: nearer than this only behind the camera's back.
const OPEN := 26.0
const EVERY := 0.5
const WET := 0.45
## CastDirector.MAX_PEOPLE and MAX_OLD_CAST together (the test holds it to them): the pairs take of it, not on top.
const CAST_ROOM := 30

static var _data: Dictionary = {}

var _game: Node
var _live: Array[Couple] = []
var _tick: float = 1.0


static func pairs() -> Dictionary:
	if _data.is_empty():
		_data = EnemyTable.read(DATA)
	return _data.get("pairs", {})


static func at_of(row: Dictionary) -> Vector2:
	var at: Array = (row["path"] as Array)[0] if row.has("path") else row["at"]
	return Vector2(float(at[0]), float(at[1]))


static func is_out(row: Dictionary, hour: float) -> bool:
	for span: Array in row.get("hours", []):
		if hour >= float(span[0]) and hour < float(span[1]):
			return true
	return false


## Which pairs may be about for a player at `at`, the nearest first: at their hour, near, no child and no enemy by.
static func choose(rows: Dictionary, at: Vector2, hour: float, rain: float, children: Array[Vector3], foes: Array[Vector3]) -> Array[String]:
	var out: Array[String] = []
	if rain > WET:
		return out
	for key: String in rows:
		var spot: Vector2 = at_of(rows[key])
		var here := Vector3(spot.x, 0.0, spot.y)
		if spot.distance_to(at) <= NEAR and is_out(rows[key], hour) and Rules.nearest(children, here, here) >= Rules.CHILD_FAR \
				and Rules.nearest(foes, here, here) >= Rules.FOE_FAR:
			out.append(key)
	out.sort_custom(func(a: String, b: String) -> bool: return at_of(rows[a]).distance_to(at) < at_of(rows[b]).distance_to(at))
	return out.slice(0, MOST)


func _ready() -> void:
	name = "Couples"
	_game = get_node_or_null(^"/root/Game")


func _process(delta: float) -> void:
	_tick -= delta
	if _live.any(func(pair: Couple) -> bool: return not pair.whole()) and Turn.take():
		for pair: Couple in _live:
			if not pair.whole():
				pair.add_one(_ground(pair.middle()))
				break
	if _tick > 0.0:
		return
	_tick = EVERY
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or _game == null or _game.state != _game.State.PLAYING:
		return
	var hour: float = float(_game.time_of_day)
	var rain: float = WomanDay.rain_now(self)
	var children: Array[Vector3] = World.where(get_tree(), &"children")
	var foes: Array[Vector3] = World.foes(get_tree())
	for i: int in range(_live.size() - 1, -1, -1):
		var pair: Couple = _live[i]
		var mid: Vector3 = pair.middle()
		var away: float = Vector2(mid.x - player.global_position.x, mid.z - player.global_position.z).length()
		pair.together = Rules.nearest(children, mid, mid) >= Rules.CHILD_FAR and Rules.nearest(foes, mid, mid) >= Rules.FOE_FAR
		if away > FAR or ((not is_out(pair.row, hour) or rain > WET) and _unseen(mid, away)):
			pair.queue_free()
			_live.remove_at(i)
	if _live.size() >= MOST or not _room():
		return
	for key: String in choose(pairs(), Vector2(player.global_position.x, player.global_position.z), hour, rain, children, foes):
		if _live.any(func(pair: Couple) -> bool: return pair.id == key):
			continue
		var spot: Vector2 = at_of(pairs()[key])
		if not _unseen(Vector3(spot.x, player.global_position.y, spot.y), spot.distance_to(Vector2(player.global_position.x, player.global_position.z))):
			continue
		var made := Couple.new()
		made.setup(key, pairs()[key])
		add_child(made)
		_live.append(made)
		return


func live() -> Array[Couple]:
	return _live


## The village is not to be fuller for them than the director lets it be of itself.
func _room() -> bool:
	var life: Node = get_tree().get_first_node_in_group(&"people_life")
	var folk: int = 0
	for node: Node in life.get_parent().get_children() if life != null else []:
		folk += 1 if node is CastNpc else 0
	return folk + (_live.size() + 1) * 2 <= CAST_ROOM


func _unseen(at: Vector3, away: float) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if away > OPEN or camera == null:
		return true
	return (at - camera.global_position).dot(-camera.global_basis.z) < 0.0


func _ground(at: Vector3) -> float:
	var life: Node = get_tree().get_first_node_in_group(&"people_life")
	var level: Node = life.get_parent().get_parent() if life != null else null
	var ground: Node = level.get_node_or_null(^"Terrain") if level != null else null
	return float(ground.call(&"height_at", at.x, at.z)) + 0.1 if ground != null and ground.has_method(&"height_at") else at.y
