extends RefCounted
## What a level needs whoever plays it and wherever they stand, made on one thread of its own while the title is on the
## screen: the files of everything that stands or lies about are read, and every house, shrine and cellar is built
## once and thrown away, which leaves its meshes with StructureBuilder for the level to find. Ten seconds that used to
## be spent behind the loading screen. Whoever starts the game early waits for the piece in hand and no longer.
## One worker only, and nobody else builds while it runs: the kits keep what they are working on in static variables.
## Preloaded, not a class_name.

const SITES := "vale"
const GROUND := "res://data/areas/vale.json"
const DRESSING := "res://data/dressing/vale.json"
const CHILDREN := "res://assets/models/children/"

static var _once: bool = false

var _thread: Thread
var _stop: bool = false
## Held so that nothing read here is let go of before the level asks for it.
var _held: Array[Resource] = []
var _made: int = 0
var _ms: int = 0


## Starts the work, the first time only: what is made stays made for as long as the game runs.
func begin() -> void:
	if _once or _thread != null:
		return
	_once = true
	_thread = Thread.new()
	_thread.start(_work, Thread.PRIORITY_LOW)


## Asked every frame before a level is entered: tells the worker to put down its tools, and is true once it has. Never
## wait for the thread itself: what it asks of the renderer is answered between two frames of the main one.
func finish() -> bool:
	if _thread == null:
		return true
	_stop = true
	if _thread.is_alive():
		return false
	_thread.wait_to_finish()
	_thread = null
	print("TITLE files=%d sites=%d ms=%d" % [_held.size(), _made, _ms])
	return true


## Every file worth reading early, the ones the area's sites and its scattered stones name.
static func files(sites: Array[Dictionary]) -> PackedStringArray:
	var out: Dictionary = {}
	for set: Variant in LevelDressing.load_data(DRESSING).get("sets", []):
		if set is Dictionary:
			out[str((set as Dictionary).get("model", ""))] = true
	for site: Dictionary in sites:
		for prop: Variant in site.get("props", []):
			if prop is Dictionary:
				out[str((prop as Dictionary).get("scene", ""))] = true
	for file: String in ResourceLoader.list_directory(CHILDREN):
		if file.ends_with(".glb"):
			out[CHILDREN + file] = true
	out.erase("")
	return PackedStringArray(out.keys())


## The sites in the order the level will want them: those by the first step before those across the water.
static func nearest_first(sites: Array[Dictionary], from: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = sites.duplicate()
	var far: Callable = func(site: Dictionary) -> float:
		return SiteRegistry.site_transform(site, 0.0).origin.distance_squared_to(Vector3(from.x, 0.0, from.z))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return far.call(a) < far.call(b))
	return out


func _work() -> void:
	var began: int = Time.get_ticks_msec()
	var hf: Heightfield = Heightfield.from_dict(Terrain.load_data(GROUND))
	var sites: Array[Dictionary] = []
	for site: Dictionary in SiteRegistry.load_area(SITES):
		sites.append(site)
	sites = nearest_first(sites, hf.spawn_point())
	for path: String in files(sites):
		if _stop:
			break
		if ResourceLoader.exists(path):
			_held.append(load(path))
	for site: Dictionary in sites:
		if _stop:
			break
		if not bool(site.get("fixed", false)):
			Settlements.builder_for(site, hf, Settlements.ground_height(site, hf)).free()
			_made += 1
	_ms = Time.get_ticks_msec() - began
