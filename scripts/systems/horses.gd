extends Node3D
## Where the horses of the Vale stand (W23-E): the tethered one near where a journey begins, the stables, and a wild
## herd. A post is a row of "posts" in data/horses.json; its horse is built when the player comes within `near` and
## freed beyond `far`, like a mooring's boat (Moorings), unless it is the player's own, is ridden or is on its way.
## The player's own horse is the one last ridden: it is the one a whistle calls, and where it stands is kept in the
## save as flags (`horse/mine/<id>`, `horse/at/<id>/<x>,<z>,<yaw>`, `horse/tame/<id>`), so the save needs no new
## field and a new journey, which clears the flags, puts every horse back on its post.
## PlayerController adds this node to the level (it finds Terrain itself); it does nothing without one.

const Horse := preload("res://scripts/systems/horse.gd")
const Look := preload("res://scripts/systems/horse_look.gd")
const PATH := "res://data/horses.json"
const GROUP := &"horses"
const SCAN_SEC := 0.5

var near: float = 120.0
var far: float = 160.0

var _data: Dictionary = {}
var _posts: Array[Dictionary] = []
var _live: Dictionary = {}
var _where: Dictionary = {}
var _mine: String = ""
var _terrain: Node = null
var _player: Node3D = null
var _flags: Node = null
var _scan: float = 0.0
var _wood: StandardMaterial3D = null


func _ready() -> void:
	add_to_group(GROUP)
	_data = read(PATH)
	for row: Variant in _data.get("posts", []):
		if row is Dictionary and (row as Dictionary).has("id"):
			_posts.append(row)
	_terrain = get_parent().get_node_or_null(^"Terrain") if get_parent() != null else null
	_flags = get_node_or_null(^"/root/Flags")
	var save: Node = get_node_or_null(^"/root/SaveGame")
	if save != null and save.has_signal(&"loaded"):
		save.connect(&"loaded", _recall)
	_recall()
	set_process(_terrain != null)


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## What a save's flags say about the horses: {"mine": id, "at": {id: [x, z, yaw_deg]}, "tame": [ids]}. Pure.
static func from_flags(flags: Array) -> Dictionary:
	var out: Dictionary = {"mine": "", "at": {}, "tame": []}
	for raw: Variant in flags:
		var parts: PackedStringArray = String(raw).split("/")
		if parts.size() < 3 or parts[0] != "horse":
			continue
		if parts[1] == "mine":
			out["mine"] = parts[2]
		elif parts[1] == "tame":
			(out["tame"] as Array).append(parts[2])
		elif parts[1] == "at" and parts.size() == 4:
			var n: PackedStringArray = parts[3].split(",")
			if n.size() == 3:
				out["at"][parts[2]] = [n[0].to_float(), n[1].to_float(), n[2].to_float()]
	return out


static func at_flag(id: String, at: Vector3, yaw: float) -> StringName:
	return StringName("horse/at/%s/%.1f,%.1f,%d" % [id, at.x, at.z, roundi(rad_to_deg(yaw))])


## Whether a post's horse should be standing: the two radii with their hysteresis. Pure.
static func wanted(away: float, built: bool, near_m: float, far_m: float) -> bool:
	return away < (far_m if built else near_m)


func posts() -> Array[Dictionary]:
	return _posts


func mine() -> Node3D:
	return _live.get(_mine) as Node3D


func horse(id: String) -> Node3D:
	return _live.get(id) as Node3D


## H: the player's own horse comes. False when they have none yet.
func whistle(who: Node3D) -> bool:
	if _mine == "" or who == null:
		return false
	var own: Node3D = _live.get(_mine) as Node3D
	if own == null:
		for post: Dictionary in _posts:
			if str(post["id"]) == _mine:
				own = _build(post)
	if own == null:
		return false
	own.call(&"come", who)
	return true


func _process(delta: float) -> void:
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = SCAN_SEC
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	settle(_player.global_position)
	# A ridden horse is remembered as it goes, so a save made from the saddle finds it where it was.
	var own: Node3D = _live.get(_mine) as Node3D
	if own != null and own.call(&"rider") != null:
		var w: Array = _where.get(_mine, [INF, INF, 0.0])
		if absf(float(w[0]) - own.global_position.x) + absf(float(w[1]) - own.global_position.z) > 3.0:
			_remember(_mine, own.global_position, own.rotation.y)


## Builds and frees for a player standing at `centre`. One horse a call at most: a horse is a model to put up.
func settle(centre: Vector3) -> void:
	for post: Dictionary in _posts:
		var id: String = str(post["id"])
		var live: Node3D = _live.get(id) as Node3D
		var at: Vector3 = live.global_position if live != null else _place(post)
		var away: float = Vector2(at.x - centre.x, at.z - centre.z).length()
		var want: bool = wanted(away, live != null, near, far)
		if want and live == null:
			_build(post)
			return
		if not want and live != null and id != _mine and live.call(&"rider") == null:
			_live.erase(id)
			live.queue_free()


func _place(post: Dictionary) -> Vector3:
	var id: String = str(post["id"])
	if _where.has(id):
		var w: Array = _where[id]
		return Vector3(w[0], 0.0, w[1])
	var at: Array = post.get("at", [0.0, 0.0])
	return Vector3(float(at[0]), 0.0, float(at[1]))


func _build(post: Dictionary) -> Node3D:
	var id: String = str(post["id"])
	var coats: Dictionary = _data.get("coats", {})
	var made: CharacterBody3D = Horse.new()
	var tame: bool = _flags != null and _flags.has(StringName("horse/tame/" + id))
	made.setup(id, coats.get(str(post.get("coat", "bay")), {}), post.get("wear", {"Tack": true}), _data.get("ride", {}), bool(post.get("wild", false)) and not tame)
	var at: Vector3 = _place(post)
	at.y = _ground(at) + 0.08
	made.position = at
	made.rotation.y = deg_to_rad(float(_where[id][2]) if _where.has(id) else float(post.get("yaw", 0.0)))
	made.name = "Horse_" + id
	add_child(made)
	_live[id] = made
	made.connect(&"boarded", _on_boarded.bind(id))
	made.connect(&"left", _on_left.bind(id))
	made.connect(&"calmed", _on_calmed.bind(id))
	if str(post.get("stand", "")) != "" and not has_node(NodePath("Stand_" + id)):
		_stand(post)
	return made


func _ground(at: Vector3) -> float:
	return float(_terrain.call(&"height_at", at.x, at.z)) if _terrain != null and _terrain.has_method(&"height_at") else at.y


func _on_boarded(_who: Node, id: String) -> void:
	if _flags == null or id == _mine:
		_mine = id
		return
	if _mine != "":
		_flags.clear_flag(StringName("horse/mine/" + _mine))
	_mine = id
	_flags.set_flag(StringName("horse/mine/" + id))


func _on_left(_who: Node, id: String) -> void:
	var live: Node3D = _live.get(id) as Node3D
	if live != null:
		_remember(id, live.global_position, live.rotation.y)


func _on_calmed(id: String) -> void:
	if _flags != null:
		_flags.set_flag(StringName("horse/tame/" + id))


func _remember(id: String, at: Vector3, yaw: float) -> void:
	if _flags != null and _where.has(id):
		var w: Array = _where[id]
		_flags.clear_flag(at_flag(id, Vector3(w[0], 0.0, w[1]), deg_to_rad(w[2])))
	_where[id] = [snappedf(at.x, 0.1), snappedf(at.z, 0.1), float(roundi(rad_to_deg(yaw)))]
	if _flags != null:
		_flags.set_flag(at_flag(id, at, yaw))


# Reads the flags of the journey that was just loaded (or begun): whose horse, and where each was left.
func _recall() -> void:
	if _flags == null:
		return
	var said: Dictionary = from_flags(_flags.all_flags())
	_mine = said["mine"]
	_where = said["at"]
	for id: String in _live:
		if _where.has(id):
			var w: Array = _where[id]
			var at := Vector3(w[0], 0.0, w[1])
			at.y = _ground(at) + 0.08
			(_live[id] as Node3D).call(&"stand_at", at, deg_to_rad(w[2]))


# What a horse is tied to: a rail and a trough, and for a stable a roof on four posts with a back wall.
func _stand(post: Dictionary) -> void:
	if _wood == null:
		_wood = StandardMaterial3D.new()
		_wood.albedo_color = Color(0.2, 0.15, 0.1)
		_wood.roughness = 0.9
	var root := StaticBody3D.new()
	root.name = "Stand_" + str(post["id"])
	var at: Vector3 = _place({"id": "", "at": post["at"]})
	var yaw: float = deg_to_rad(float(post.get("yaw", 0.0)))
	var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var spot: Vector3 = at + ahead * 2.1
	root.position = Vector3(spot.x, _ground(spot), spot.z)
	root.rotation.y = yaw
	add_child(root)
	var boxes: Array = [[Vector3(0, 1.05, 0), Vector3(2.4, 0.09, 0.09)], [Vector3(-1.1, 0.5, 0), Vector3(0.12, 1.3, 0.12)], [Vector3(1.1, 0.5, 0), Vector3(0.12, 1.3, 0.12)],
			[Vector3(0, 0.28, -0.7), Vector3(1.5, 0.36, 0.5)]]
	if str(post["stand"]) == "stable":
		for x: float in [-1.9, 1.9]:
			boxes.append([Vector3(x, 1.25, 0.6), Vector3(0.16, 2.9, 0.16)])
			boxes.append([Vector3(x, 1.55, 4.6), Vector3(0.16, 3.5, 0.16)])
		boxes.append([Vector3(0, 2.95, 2.6), Vector3(4.6, 0.1, 5.0), 0.15])
		boxes.append([Vector3(-1.95, 1.3, 2.6), Vector3(0.07, 2.0, 4.0)])
	for b: Array in boxes:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = b[1]
		mesh.mesh = box
		mesh.material_override = _wood
		mesh.position = b[0]
		if b.size() > 2:
			mesh.rotation.x = b[2]
		root.add_child(mesh)
		if (b[1] as Vector3).y > 1.0:
			var shape := CollisionShape3D.new()
			var solid := BoxShape3D.new()
			solid.size = b[1]
			shape.shape = solid
			shape.position = b[0]
			root.add_child(shape)
