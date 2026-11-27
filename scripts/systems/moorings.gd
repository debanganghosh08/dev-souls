class_name Moorings
extends Node3D
## Where the skiffs live (S1-C). A berth is a row of `moorings` in data/boat.json: an id, a place on the
## water and a heading. Each berth owns at most one Boat, built as a child of this node when the stream
## centre (the player) comes within `build_radius` of the berth and freed once it is farther than
## `free_radius` -- the same two radii and the same hysteresis the sites stream by (Settlements).
##
## The difference from a site prop, and the reason this exists: a boat that is RIDDEN, or that has been
## left more than LOOSE_METRES from its berth, is never freed and never moved by the stream. It stays where
## it was left for as long as the level lives, so the skiff can be sailed out of the Vale and found again
## where it was beached. A berth whose boat is loose builds no second one.
##
## No soft-lock: the save file does not hold boats, and a boat left at sea by a rider who then drowned
## would be out of reach for good. So on Game.respawned and on SaveGame.loaded every boat goes home
## (`reset`): put back on its berth, and then streamed like any boat at home -- kept if the berth is in range
## of where the player now stands, freed otherwise and rebuilt when they walk back.
##
## This node must stay unrotated at the origin: berths are world coordinates and boats are its direct
## children, never reparented (PlayerController puts a rider overboard if the hull leaves the tree).

const PATH := "res://data/boat.json"
const SCENE := "res://scenes/props/boat.tscn"
## A boat this far (XZ) from its berth has been moved by someone. The hull bobs and seeks its float line in
## Y and an unridden hull has no horizontal drive, so only a rider puts it this far out.
const LOOSE_METRES := 1.5
const FAR := Vector3(INF, INF, INF)

@export_file("*.json") var data_path: String = PATH
## Wire the Game, the SaveGame and the player up from the tree in _ready. Off in tests, which inject.
@export var auto_bind: bool = true
@export var build_radius: float = 370.0
@export var free_radius: float = 450.0
## How far the centre moves before the berths are checked again.
@export var stream_step: float = 8.0
## A second list in the same file, same shape as `moorings`: the berths off the islands (S2-K2). Empty reads
## none, so a Moorings made in code holds the Vale's two berths and nothing else, which is what
## tests/test_s1c_berths.gd and test_s1c_moorings.gd pin; the level's node sets it (scenes/levels/vale.tscn).
@export var island_key: String = ""
## Further lists of the same shape, read after island_key (S2-F1: `farrow_moorings`). A list of their own
## because tests/test_s2k_landing.gd pins `island_moorings` to the Keel's one berth.
@export var more_keys: PackedStringArray = PackedStringArray()

## (x, z) -> the water surface there, -INF for none. Unset, the level's Water is found by group.
var surface_at: Callable = Callable()

var _berths: Array[Dictionary] = []
var _boats: Dictionary = {}
var _draft: float = 0.3
var _builds: int = 0
var _frees: int = 0
var _last_centre: Vector3 = FAR
var _tracked: Node3D = null
var _game: Node = null
var _water: Water = null


func _ready() -> void:
	prepare()
	if auto_bind:
		bind(get_node_or_null(^"/root/Game"), get_node_or_null(^"/root/SaveGame"))


func _process(_delta: float) -> void:
	if _tracked == null or not is_instance_valid(_tracked):
		if not auto_bind:
			return
		_tracked = get_tree().get_first_node_in_group(Water.PLAYER_GROUP) as Node3D
		if _tracked == null:
			return
	update(_tracked.global_position)


## The berths of a boat file: [{"id": String, "at": Vector2 (x, z), "yaw": radians}]. Rows without an id
## or a two-number `at`, and a second row with an id already taken, are dropped.
static func load_berths(path: String = PATH, key: String = "moorings") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not (data as Dictionary).get(key, null) is Array:
		return out
	var seen: Dictionary = {}
	for raw: Variant in (data as Dictionary)[key]:
		if not raw is Dictionary:
			continue
		var id: String = str((raw as Dictionary).get("id", ""))
		var at: Variant = (raw as Dictionary).get("at", null)
		if id == "" or seen.has(id) or not at is Array or (at as Array).size() != 2:
			continue
		seen[id] = true
		out.append({"id": id, "at": Vector2(float((at as Array)[0]), float((at as Array)[1])),
				"yaw": deg_to_rad(float((raw as Dictionary).get("yaw", 0.0)))})
	return out


## Reads the berths and frees every boat built before. Builds nothing: settle() or update() do.
func prepare() -> void:
	for id: String in _boats.keys():
		_free_boat(id)
	_boats.clear()
	_berths = load_berths(data_path)
	var keys := PackedStringArray([island_key])
	keys.append_array(more_keys)
	for key: String in keys:
		if key == "":
			continue
		for berth: Dictionary in load_berths(data_path, key):
			if not _berths.any(func(b: Dictionary) -> bool: return b["id"] == berth["id"]):
				_berths.append(berth)
	_draft = float(Boat.load_tuning(data_path, false).get("draft", _draft))
	_last_centre = FAR


## Game.respawned and SaveGame.loaded both send every boat home. Either may be null.
func bind(game: Node, save: Node) -> void:
	_game = game
	if game != null and game.has_signal(&"respawned") and not game.is_connected(&"respawned", _on_world_reset):
		game.connect(&"respawned", _on_world_reset)
	if save != null and save.has_signal(&"loaded") and not save.is_connected(&"loaded", _on_world_reset):
		save.connect(&"loaded", _on_world_reset)


## Follows `player` from the next frame on.
func track(player: Node3D) -> void:
	_tracked = player


## One streaming step, taken only once the centre has moved `stream_step`. True when a boat came or went.
func update(centre: Vector3) -> bool:
	if _last_centre != FAR and _last_centre.distance_squared_to(centre) < stream_step * stream_step:
		return false
	return settle(centre)


## Brings every berth up to date at `centre`: a berth with no boat anywhere builds one if it is within the
## build radius; a boat at home and unridden is freed beyond the free radius; a loose or ridden boat is
## left exactly as it is.
func settle(centre: Vector3) -> bool:
	_last_centre = centre
	var flat := Vector2(centre.x, centre.z)
	var changed: bool = false
	for berth: Dictionary in _berths:
		var id: String = berth["id"]
		var d: float = (berth["at"] as Vector2).distance_to(flat)
		var boat: Boat = boat_of(id)
		if boat == null:
			if d <= build_radius:
				_build_boat(berth)
				changed = true
		elif d > free_radius and not is_loose(id):
			_free_boat(id)
			changed = true
	return changed


## Every boat goes home (see the header): a rider is put off first and the boat is set back on its berth.
## Then the berths are settled at `centre`, which frees the ones now at home and out of range.
func reset(centre: Vector3) -> void:
	for berth: Dictionary in _berths:
		var id: String = berth["id"]
		var boat: Boat = boat_of(id)
		if boat == null:
			continue
		if boat.is_ridden():
			var who: Node = boat.rider()
			# The rider's own step off clears its state and asks the boat to leave; a rider with none is
			# simply dropped by the boat.
			if is_instance_valid(who) and who.has_method(&"disembark"):
				who.call(&"disembark")
			if boat.is_ridden():
				boat.leave()
		boat.transform = home_of(id)
		boat.velocity = Vector3.ZERO
	settle(centre)


## The live boat of a berth wherever it is, or null.
func boat_of(id: String) -> Boat:
	var boat: Variant = _boats.get(id, null)
	if boat == null or not is_instance_valid(boat) or (boat as Node).is_queued_for_deletion():
		_boats.erase(id)
		return null
	return boat as Boat


## True when the berth's boat exists and is ridden or stands more than LOOSE_METRES from the berth.
func is_loose(id: String) -> bool:
	var boat: Boat = boat_of(id)
	if boat == null:
		return false
	if boat.is_ridden():
		return true
	var home: Vector3 = home_of(id).origin
	return Vector2(boat.position.x - home.x, boat.position.z - home.z).length() > LOOSE_METRES


## Where a berth's boat is built: on the berth, turned to its yaw, the keel `draft` under the water there
## (the hull floats itself from then on). Identity for an id that is not a berth.
func home_of(id: String) -> Transform3D:
	for berth: Dictionary in _berths:
		if berth["id"] == id:
			var at: Vector2 = berth["at"]
			var surface: float = _surface(at.x, at.y)
			return Transform3D(Basis(Vector3.UP, float(berth["yaw"])),
					Vector3(at.x, 0.0 if surface == -INF else surface - _draft, at.y))
	return Transform3D.IDENTITY


func berths() -> Array[Dictionary]:
	return _berths


## Boats alive now (at home or loose), and how many were built and freed since the node was made.
func stats() -> Dictionary:
	var alive: int = 0
	var loose: int = 0
	for berth: Dictionary in _berths:
		if boat_of(berth["id"]) != null:
			alive += 1
			loose += 1 if is_loose(berth["id"]) else 0
	return {"berths": _berths.size(), "boats": alive, "loose": loose, "builds": _builds, "frees": _frees}


func _surface(x: float, z: float) -> float:
	if surface_at.is_valid():
		return float(surface_at.call(x, z))
	if _water == null or not is_instance_valid(_water):
		_water = Water.find(self)
	return -INF if _water == null else _water.surface_level_at(x, z)


func _build_boat(berth: Dictionary) -> void:
	var boat: Boat = (load(SCENE) as PackedScene).instantiate() as Boat
	if boat == null:
		push_error("Moorings: %s is not a Boat" % SCENE)
		return
	boat.name = ("Skiff_" + str(berth["id"])).validate_node_name()
	boat.tuning_path = data_path
	boat.transform = home_of(berth["id"])
	add_child(boat)
	_boats[berth["id"]] = boat
	_builds += 1


func _free_boat(id: String) -> void:
	var boat: Boat = boat_of(id)
	_boats.erase(id)
	if boat == null:
		return
	var in_tree: bool = is_inside_tree()
	remove_child(boat)
	# As Settlements frees a site: out of the tree at once, the memory at the end of the frame when there
	# is a tree and now when there is none (the test runner).
	if in_tree:
		boat.queue_free()
	else:
		boat.free()
	_frees += 1


func _on_world_reset() -> void:
	var centre: Vector3 = _last_centre
	if _game != null:
		centre = _game.get(&"player_position")
	elif _tracked != null and is_instance_valid(_tracked) and _tracked.is_inside_tree():
		centre = _tracked.global_position
	reset(Vector3.ZERO if centre == FAR else centre)
