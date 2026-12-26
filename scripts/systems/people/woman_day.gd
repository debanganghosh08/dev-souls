extends RefCounted
## W23-B. The day of one of the women, kept for her CastNpc: which stops belong to the hour, a roof when it rains,
## a lantern after dark, and her door when it is time to sleep. Looked at twice a second, not every frame.
## W34: on a clear day a stretch by the water (`water` in her data). Between home and shore nobody walks across country:
## once the player does not see her she is let go, and People has her made anew at the other place.

const Women := preload("res://scripts/systems/people/women.gd")
const EVERY := 0.5
## Trades that stay out in the rain: it is their work.
const HARDY: Array[String] = ["watch", "lamp", "water_edge", "grave"]
const WET := 0.45
const DRY := 0.25
const UNSEEN := 30.0

static var _weather: Weather

var night: bool = false
var sheltering: bool = false
## The stops she was last given.
var stops: Array = []
var _slot: int = -1
var _due: int = 0
var _lantern: Node3D
var _own_right: bool = false
var _shore: int = -1
var _off: bool = false


func keep(npc: CastNpc, game: Node, away: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now < _due:
		return
	_due = now + int(EVERY * 1000.0)
	var hour: float = float(game.time_of_day) if game != null else 12.0
	var person: Dictionary = npc.person
	night = Women.is_night(hour)
	if Women.asleep(person, hour):
		# seen, she walks to her door first; unseen, she is simply in
		if away > 14.0:
			npc.gone = true
		return
	var rain: float = rain_now(npc)
	if person.has("water") and _keep_shore(npc, away, Women.by_water(person, hour, rain)):
		return
	var slot: int = Women.slot_at(person, hour)
	var wet: bool = rain > (DRY if sheltering else WET) and not HARDY.has(str(person.get("trade", "")))
	if slot != _slot or wet != sheltering:
		var first: bool = _slot < 0
		_slot = slot
		sheltering = wet
		var day: Array = person.get("day", [])
		stops = day[slot][1]
		if wet:
			var door: Array = (day[day.size() - 1][1] as Array)[0]
			stops = [[door[0], door[1], "Fold_Arms", 30]]
		npc.take_round(stops, first or away > UNSEEN)
	_carry_light(npc)


# True when the water has her round, or she has been let go; false when she keeps her day at home.
func _keep_shore(npc: CastNpc, away: float, wanted: bool) -> bool:
	var at := Vector2(npc.position.x, npc.position.z)
	var first: bool = _shore < 0
	if first:
		_shore = 1 if is_shoreward(npc.person, at) else 0
	if wanted != (_shore == 1) and not npc.busy() and npc.unseen(away):
		npc.gone = true
		return true
	if _shore == 0:
		return false # at home; the player is looking, so she goes a little later
	if first or _off == wanted:
		_off = not wanted
		var way: Vector2 = Women.way_of(npc.person)
		stops = npc.person["water"]["stops"] if wanted else [[way.x, way.y, "Stand", 30.0]]
		if not npc.busy():
			npc.take_round(stops, false)
		else:
			_off = wanted # she is spoken for: again in half a second
	return true


## Whether a woman found at `at` belongs to the shore just now rather than to her home.
static func is_shoreward(woman: Dictionary, at: Vector2) -> bool:
	var home: Array = woman.get("at", [0.0, 0.0])
	return minf(at.distance_to(Women.shore_of(woman)), at.distance_to(Women.way_of(woman))) < at.distance_to(Vector2(float(home[0]), float(home[1])))


static func rain_now(from: Node) -> float:
	if _weather == null or not is_instance_valid(_weather):
		_weather = null
		if from.is_inside_tree():
			for node: Node in from.get_tree().get_nodes_in_group(&"weather"):
				_weather = node as Weather
			if _weather == null:
				_weather = from.get_tree().root.find_child("Weather", true, false) as Weather
	return _weather.rain if _weather != null else 0.0


# A lantern in the right hand from dusk to dawn, if that hand is free.
func _carry_light(npc: CastNpc) -> void:
	var model: Node3D = npc.model()
	if model == null:
		return
	if _lantern != null and not is_instance_valid(_lantern):
		_lantern = null
	var look: Dictionary = npc.person.get("look", {})
	if night and _lantern == null and not look.has("right"):
		var gear: Dictionary = EnemyTable.gear()
		if gear.has("lantern"):
			_lantern = CastLook.hold(model, "right", "lantern", gear["lantern"], null, look, "npc_" + npc.id)
	elif not night and _lantern != null:
		_lantern.queue_free()
		_lantern = null
