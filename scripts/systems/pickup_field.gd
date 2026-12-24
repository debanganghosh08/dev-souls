extends Node3D
## The things lying about in an area (I-ITEMS), read from data/pickups/<area>.json and stood up only near the
## player. More of them is a data change and nothing else. One entry:
##   {"id": "...", "item": "slate_ring", "amount": 1, "site": "watchtower_north", "at": [x, y, z], "yaw": 0}
##   {"id": "...", "chest": {"red_tincture": 2}, "needs": "wardens_key", "site": "...", "at": [x, y, z]}
## `site` names an entry of data/sites and `at` is in that site's space (y above its floor); with two numbers
## in `at` the thing lies on the open ground there. Without `site`, `at` is [x, z] in the world. `pose` is
## "lay", "stand" or "stuck" (upright, point in the earth); weapons lie and everything else stands.
## Taken things are the Pickup's and the Chest's own flags (picked_<id>, opened_<id>), so the save is as it was.

const Models := preload("res://scripts/systems/item_models.gd")
const CHEST := "res://scenes/props/chest.tscn"
const PROMPT_KEY := "pickup_prompt"
const LAID_TOOLS := ["sword", "hammer", "spear", "torch", "shepherd_crook", "rust_sickle"]
## Story things that would fall over if they were stood up (item_models_story.gd).
const LAID_FORMS := ["spade", "collar", "mirror", "hook", "horn", "ribbon", "token", "coil", "wheel", "tongs"]
## Nothing on the ground looks smaller than this, or a ring would be invisible in grass.
const LEAST_SIZE := 0.16
const RESCAN_SECONDS := 0.3
const GLINT_HEIGHT := 0.32
const GLINT_SIZE := 0.62
const GLINT_RANGE := 42.0

@export var area: String = "vale"
@export var build_radius: float = 70.0
@export var free_radius: float = 90.0
## Pickups stood up per scan at most: a model's first load is the only cost here.
@export var per_scan: int = 2

static var _glint_material: StandardMaterial3D = null

var _hf: Heightfield = null
var _player: Node3D = null
var _entries: Array[Dictionary] = []
var _sites: Dictionary = {}
var _floors: Dictionary = {}
var _standing: Dictionary = {}
var _glints: Dictionary = {}
var _wait: float = 0.0
var _clock: float = 0.0
var _inventory: Node = null
var _flags: Node = null
var _save: Node = null


func _ready() -> void:
	if _inventory == null:
		_inject(get_node_or_null(^"/root/Flags"), get_node_or_null(^"/root/Inventory"), get_node_or_null(^"/root/SaveGame"))
	if _save != null and not _save.is_connected(&"loaded", clear):
		_save.connect(&"loaded", clear)


func _inject(flags: Node, inventory: Node, save: Node) -> void:
	_flags = flags
	_inventory = inventory
	_save = save


func prepare(hf: Heightfield) -> void:
	clear()
	_hf = hf
	_entries = load_entries(area)
	_sites = sites_by_id(area)
	_floors.clear()


func track(player: Node3D) -> void:
	_player = player


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_clock += delta
	for id: String in _glints:
		var glint: MeshInstance3D = _glints[id]
		glint.scale = Vector3.ONE * (0.82 + 0.18 * sin(_clock * 1.7 + float(hash(id) % 100)))
	_wait -= delta
	if _wait <= 0.0:
		_wait = RESCAN_SECONDS
		update(_player.global_position, per_scan)


## One pass: frees what is far, stands up what is near, no more than `most` of them (0 = all).
func update(centre: Vector3, most: int = 0) -> void:
	var built: int = 0
	for entry: Dictionary in _entries:
		var id: String = str(entry["id"])
		var flat: Vector2 = ground_of(entry, _sites)
		var d: float = flat.distance_to(Vector2(centre.x, centre.z))
		if _standing.has(id):
			if d > free_radius:
				_free(id)
		elif d <= build_radius and (most <= 0 or built < most):
			_build(entry)
			built += 1


## Everything put away; the next pass stands it up again as the flags now say.
func clear() -> void:
	for id: String in _standing.keys():
		_free(id)
	_wait = 0.0


func standing() -> Dictionary:
	return _standing


func _free(id: String) -> void:
	var node: Node = _standing[id]
	_standing.erase(id)
	_glints.erase(id)
	if not is_instance_valid(node):
		return
	if is_inside_tree():
		node.queue_free()
	else:
		node.free()


func _build(entry: Dictionary) -> void:
	var id: String = str(entry["id"])
	var node: Interactable = make(entry, _inventory)
	if node == null:
		return
	node.transform = place(entry, _sites, _hf, _floors)
	if _flags != null:
		node._inject(_flags, _inventory, _save)
	_standing[id] = node
	add_child(node)
	if node is Pickup and not node.is_spent():
		var spark: MeshInstance3D = glint()
		node.add_child(spark)
		_glints[id] = spark
		node.interacted.connect(func(_who: Node) -> void: _glints.erase(id))


# --- the pure half, which the test reads too --------------------------------------------------------------

static func load_entries(area_name: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path: String = "res://data/pickups/%s.json" % area_name
	if not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		for entry: Variant in (data as Dictionary).get("pickups", []):
			if entry is Dictionary and (entry as Dictionary).has("id") and (entry as Dictionary).has("at"):
				out.append(entry)
	return out


static func sites_by_id(area_name: String) -> Dictionary:
	var out: Dictionary = {}
	for site: Dictionary in SiteRegistry.load_area(area_name):
		out[str(site.get("id", ""))] = site
	return out


## Where the entry is on the map, without asking the ground (cheap enough to do for all of them every scan).
static func ground_of(entry: Dictionary, sites: Dictionary) -> Vector2:
	var a: Array = entry["at"]
	var local := Vector3(float(a[0]), 0.0, float(a[a.size() - 1]))
	var site: Dictionary = sites.get(str(entry.get("site", "")), {})
	if not site.is_empty():
		local = SiteRegistry.site_transform(site, 0.0) * local
	return Vector2(local.x, local.z)


## Its world transform: on the site's floor, or on the open ground.
static func place(entry: Dictionary, sites: Dictionary, hf: Heightfield, floors: Dictionary = {}) -> Transform3D:
	var a: Array = entry["at"]
	var flat: Vector2 = ground_of(entry, sites)
	var turn: float = deg_to_rad(float(entry.get("yaw", 0.0)))
	var y: float = 0.0
	var site: Dictionary = sites.get(str(entry.get("site", "")), {})
	if not site.is_empty():
		turn += deg_to_rad(SiteRegistry.yaw_of(site))
	if a.size() >= 3 and not site.is_empty():
		var key: String = str(entry["site"])
		if not floors.has(key):
			floors[key] = Settlements.ground_height(site, hf)
		y = float(floors[key]) + float(a[1])
	else:
		y = float(entry["y"]) if entry.has("y") else hf.height_at(flat.x, flat.y)
	return Transform3D(Basis(Vector3.UP, turn), Vector3(flat.x, y, flat.y))


## The thing itself, at the origin: a Chest from its scene, or a Pickup made of the item's own model.
static func make(entry: Dictionary, inventory: Node) -> Interactable:
	if entry.has("chest"):
		if not ResourceLoader.exists(CHEST):
			return null
		var chest: Chest = (load(CHEST) as PackedScene).instantiate() as Chest
		chest.id = StringName(str(entry["id"]))
		chest.once_flag = StringName("opened_" + str(entry["id"]))
		chest.contents = (entry["chest"] as Dictionary).duplicate()
		chest.required_item = StringName(str(entry.get("needs", "")))
		return chest
	var item := StringName(str(entry.get("item", "")))
	var definition: Dictionary = inventory.definition(item) if inventory != null else {}
	if definition.is_empty():
		push_error("PickupField: %s holds unknown item '%s'" % [entry["id"], item])
		return null
	var pickup := Pickup.new()
	pickup.name = str(entry["id"]).to_pascal_case()
	pickup.id = StringName(str(entry["id"]))
	pickup.once_flag = StringName("picked_" + str(entry["id"]))
	pickup.item = item
	pickup.amount = maxi(int(entry.get("amount", 1)), 1)
	pickup.glow_range = 0.0
	pickup.prompt = UiText.text(PROMPT_KEY) % str(definition.get("name", item))
	if pickup.amount > 1:
		pickup.prompt += " (%d)" % pickup.amount
	var shape := SphereShape3D.new()
	shape.radius = 0.45
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.3
	pickup.add_child(collider)
	pickup.add_child(lying(item, definition, str(entry.get("pose", ""))))
	return pickup


## The model as it lies: its lowest point on the ground, whatever way up it is.
static func lying(item: StringName, definition: Dictionary, pose: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var model: Node3D = Models.build(item, definition)
	root.add_child(model)
	var kind: String = str(definition.get("kind", ""))
	if pose == "":
		pose = "lay" if kind == "weapon" or String(item) in LAID_TOOLS or str(Models.look_of(item, definition).get("form", "")) in LAID_FORMS else "stand"
	match pose:
		"lay":
			model.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		"stuck":
			model.rotation = Vector3(0.12, 0.0, 0.09)
	var box: AABB = Models.bounds(model)
	var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest > 0.001 and longest < LEAST_SIZE:
		root.scale = Vector3.ONE * (LEAST_SIZE / longest)
	model.position -= Vector3(box.get_center().x, box.position.y, box.get_center().z)
	if pose == "stuck":
		model.position.y -= box.size.y * 0.16
	else:
		model.position.y += 0.01
	return root


static func glint() -> MeshInstance3D:
	if _glint_material == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.1, 0.35, 1.0])
		gradient.colors = PackedColorArray([Color(1.0, 0.97, 0.88, 0.9), Color(1.0, 0.9, 0.7, 0.42), Color(0.9, 0.78, 0.6, 0.1), Color(0, 0, 0, 0)])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 64
		_glint_material = StandardMaterial3D.new()
		_glint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glint_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glint_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_glint_material.billboard_keep_scale = true
		_glint_material.albedo_texture = texture
		_glint_material.albedo_color = Color(1, 1, 1, 0.8)
		_glint_material.disable_receive_shadows = true
		# a blade standing in the earth would cut the glow in two
		_glint_material.proximity_fade_enabled = true
		_glint_material.proximity_fade_distance = 0.12
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * GLINT_SIZE
	quad.material = _glint_material
	var out := MeshInstance3D.new()
	out.name = "Glint"
	out.mesh = quad
	out.position.y = GLINT_HEIGHT
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visibility_range_end = GLINT_RANGE
	out.visibility_range_end_margin = 6.0
	out.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return out
