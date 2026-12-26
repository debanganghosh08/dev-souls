extends Node
## W23-B. What goes on between the player and the people of the Vale, for the CastDirector it is a child of:
## where each woman's post is at this hour, the day turning over (what may happen once a day may happen again),
## the one who travels with the player, and a night under somebody's roof. Everything it remembers is a flag.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Companion := preload("res://scripts/systems/people/companion.gd")
const Talk := preload("res://scripts/systems/people/talk.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const LookAhead := preload("res://scripts/systems/people/look_ahead.gd")
const HeartLife := preload("res://scripts/systems/romance/heart_life.gd")
const Family := preload("res://scripts/systems/family/family.gd")
const GROUP := &"people_life"
const MORNING: Array[float] = [6.5]

var _flags: Node
var _game: Node
var _save: Node
var _hours: float = -1.0
var _with: String = ""
var _companion: Companion
var _places: Dictionary = {}
var _check: float = 0.5
var _sleeping: bool = false
var _ahead: LookAhead
var _read: float = 0.0
var _reading: bool = true
## W34. Who is at the water now, by id, and where she was last to be made there.
var _at_water: Dictionary = {}
var _made_at: Dictionary = {}


func _ready() -> void:
	add_to_group(GROUP)
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")
	_save = get_node_or_null(^"/root/SaveGame")
	_places = Places.load_file()
	_with = Trust.companion(_flags)
	# W24-R: courtship keeps its own days, favours and the partner's home
	add_child(HeartLife.new())
	# W24-F: the children and the House of the player, once there are any
	add_child(Family.new())
	if DisplayServer.get_name() != "headless":
		_ahead = LookAhead.new()
		_ahead.setup(Women.all())
	if _game != null:
		_game.time_changed.connect(_on_time_changed)
	if _save != null:
		_save.loaded.connect(_on_loaded)


## Where a woman's post is now, and whether there is anybody to make there.
func place(post: RefCounted, woman: Dictionary, hour: float) -> void:
	var at: Vector2 = Women.place_at(woman, hour)
	post.at = Vector3(at.x, 0.0, at.y)
	post.away = post.kind == _with or Women.asleep(woman, hour)
	if woman.has("water") and not post.away:
		var spot: Vector2 = whereabouts(post.kind, woman, at, Women.by_water(woman, hour, WomanDay.rain_now(self)), _seen)
		post.away = spot == Vector2.INF
		if not post.away:
			post.at = Vector3(spot.x, 0.0, spot.y)


## Where she is to be made, at home or at the water, so that the player never sees her appear: at the shore itself while
## nobody looks that way, else inland of it, from where she walks in. Vector2.INF: not just now.
func whereabouts(id: String, woman: Dictionary, home: Vector2, wanted: bool, seen: Callable) -> Vector2:
	var shore: Vector2 = Women.shore_of(woman)
	if not _at_water.has(id): # the level has just been entered
		_at_water[id] = wanted
		_made_at[id] = shore
	if not wanted:
		if _at_water[id] and seen.call(home):
			return Vector2.INF
		_at_water[id] = false
		return home
	var way: Vector2 = Women.way_of(woman)
	if not seen.call(shore):
		_made_at[id] = shore
	elif not _at_water[id]:
		if seen.call(way):
			return Vector2.INF
		_made_at[id] = way
	_at_water[id] = true
	return _made_at[id]


func _seen(at: Vector2) -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return false
	var to := Vector3(at.x, camera.global_position.y, at.y) - camera.global_position
	return to.length() < CastNpc.TOO_FAR and to.dot(-camera.global_basis.z) > to.length() * 0.42


func places() -> Dictionary:
	return _places


## How the world stands, for a conversation held at `at`.
func world(at: Vector3) -> Dictionary:
	return {"hour": float(_game.time_of_day) if _game != null else 12.0, "rain": WomanDay.rain_now(self), "places": _places, "at": Vector2(at.x, at.z),
			"companion_health": _companion.health_fraction() if _companion != null and is_instance_valid(_companion) else 1.0}


func companion() -> Companion:
	return _companion if _companion != null and is_instance_valid(_companion) else null


func travelling_with() -> String:
	return _with


func _on_time_changed(hours: float) -> void:
	if Trust.crossed_dawn(_hours, hours):
		Trust.new_day(_flags)
	_hours = hours


func _on_loaded() -> void:
	_with = Trust.companion(_flags)
	if _companion != null and is_instance_valid(_companion) and _companion.id != _with:
		_companion.queue_free()
		_companion = null


func _process(delta: float) -> void:
	if _ahead != null and _reading:
		_read -= delta
		if _read <= 0.0:
			_read = 0.08
			_ahead.step()
			_reading = _ahead.left() > 0
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.5
	if _companion != null and not is_instance_valid(_companion):
		_companion = null
	if _with == "" or _companion != null or _game == null or _game.state != _game.State.PLAYING:
		return
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	var woman: Dictionary = Women.of(_with)
	if player == null or not woman.has("companion"):
		return
	_companion = Companion.new()
	_companion.setup(_with, woman)
	_companion.places = _places
	_companion.said.connect(say)
	get_parent().add_child(_companion)
	_companion.rejoin(player)


# --- what a conversation asks of the world

func take(id: String) -> void:
	if _with == id:
		return
	send_home()
	Trust.set_companion(_flags, id)
	_with = id
	_check = 0.0
	if _save != null:
		_save.request_autosave()


func send_home() -> void:
	if _with == "":
		return
	Trust.set_companion(_flags, "")
	_with = ""
	if _companion != null and is_instance_valid(_companion):
		_companion.go_home()
	_companion = null


## A line said in passing, under the prompt: no panel, nobody stops.
func say(speaker: String, line: String) -> void:
	if line == "":
		return
	for hud: Node in get_tree().get_nodes_in_group(Hud.GROUP):
		hud.call(&"say", speaker, line)


## A night under `host`'s roof: the screen goes dark, the clock goes on to morning as it does at a fire, and she
## has a word for the one who wakes.
func sleep(host: String) -> void:
	if _sleeping or _game == null:
		return
	_sleeping = true
	var huds: Array[Node] = get_tree().get_nodes_in_group(Hud.GROUP)
	if huds.is_empty():
		_wake(host)
		return
	huds[0].call(&"through_dark", _wake.bind(host))


func _wake(host: String) -> void:
	_sleeping = false
	_game.advance_time(RestFire.next_stop(float(_game.time_of_day), MORNING, 0.5))
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player != null and player.has_method(&"heal"):
		player.call(&"heal", 9999.0)
	var woman: Dictionary = Women.of(host)
	if not woman.is_empty():
		say(str(woman.get("name", "")), _morning(host, woman))
	if _save != null:
		_save.request_autosave()


## A site has been built. A bed in one of its rooms (W23-C, sleep_bed.gd) does the sleeping itself and says `rested`;
## whoever keeps that home has a word for the one who wakes.
func site_built(site: Node) -> void:
	for node: Node in site.find_children("*", "Area3D", true, false):
		if node.has_signal(&"rested") and not node.is_connected(&"rested", _on_bed_rested):
			node.connect(&"rested", _on_bed_rested.bind(node))


func _on_bed_rested(_who: Variant, bed: Node) -> void:
	var home: String = str(bed.get(&"home")) if bed.get(&"home") != null else ""
	for id: String in Women.all():
		var woman: Dictionary = Women.all()[id]
		if home != "" and str(woman.get("home", "")) == home and bool(woman.get("bed", false)):
			say(str(woman.get("name", "")), _morning(id, woman))
			return


func _morning(id: String, woman: Dictionary) -> String:
	var talk := Talk.new()
	talk.setup(id, woman, _flags, null, {})
	return talk.morning_line()
