extends RefCounted
## The women who are seen close (W23-A, tools/build_heroes.py): a look with "hero": "<id>" gets, once somebody is near, the fine head,
## skin, eyes and hair of assets/models/heroes/<id>.glb under the same skeleton, in place of the plain ones; the dress stays.
##   hero     the file; face: {"skin", "flush", "blush", "lips", "lid_much", "brow", "brows": "arched", "iris", "iris_inner",
##            "freckles", ...} are the numbers of hero_skin.gdshader and hero_eye.gdshader, from data/heroes.json
##   "own_face": n   her face is measured from her picture (tools/build_hero_faces.py): sheets FACE_SHEETS, brows of row n
## Meshes are loaded once and shared. A hero whose file is missing keeps the plain head. No class_name.

const BOOK := "res://data/heroes.json"
const MODELS := "res://assets/models/heroes/%s.glb"
const SHEETS := "res://assets/textures/heroes/Hero_%s.png"
const SKIN := preload("res://scripts/systems/hero_skin.gdshader")
const EYE := preload("res://scripts/systems/hero_eye.gdshader")
const MOUTH := preload("res://scripts/systems/hero_mouth.gdshader")
const BROW := preload("res://scripts/systems/human_brow.gdshader")
const TRESS := preload("res://scripts/systems/hero_hair.gdshader")
const WomenLook := preload("res://scripts/systems/women_look.gd")
const Reading := preload("res://scripts/systems/reading.gd")
const BROWS: Array[String] = ["soft", "arched", "straight", "full"]
## Which plain piece each fine one stands for: a sleeve or a stocking that hides the one hides the other.
const FOR := {"H_Head": "Skin", "H_Skin": "Skin", "H_Eyes": "Face", "H_Lashes": "Face", "H_Mouth": "Face", "H_Rings": "Skin", "H_Dot": "Skin", "H_Arms": "Arms", "H_Legs": "Legs", "H_Waist": "Waist"}
const UNDER := 0.05
## Metres at which her second and third level begin (H_Head, H_HeadB, H_HeadC ...): hair goes over grain by grain, skin at one stroke.
## The plain parts stay out of sight as long as she wears the fine ones.
const NEAR := 4.0
const MIDDLE := 12.0
const FADE := 0.6
const FAR_FADE := 1.5 # hero_hair.gdshader needs a sixth of the way for it
const LIFE := "res://scripts/systems/hero_life.gd"
const SHEETS_ALL: Array[String] = ["head_paint", "head_form", "head_normal", "body_paint", "body_form", "body_normal", "micro_normal", "brows", "lashes", "hair"]
## The five with a face of their own wear these on the head, in place of head_paint, head_form and brows.
const FACE_SHEETS: Array[String] = ["face_paint", "face_form", "brows_own"]
const FACE_BROWS := 5.0
## All parts are measured from one place, so that no two of them ever show different levels.
const WHOLE := AABB(Vector3(-1.2, -0.2, -1.2), Vector3(2.4, 2.4, 2.4))
const EARRINGS: Array[String] = ["Hoops", "Drops", "Jhumkas"]

static var _book: Dictionary = {}
static var _files: Dictionary = {}
static var _paints: Dictionary = {}
## What was read in the background, by path, kept until nobody needs it.
static var _held: Dictionary = {}


static func book() -> Dictionary:
	if _book.is_empty() and FileAccess.file_exists(BOOK):
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	return _book


static func is_hero(look: Dictionary) -> bool:
	var id: String = str(look.get("hero", ""))
	return id != "" and (book().get("women", {}) as Dictionary).has(id) and ResourceLoader.exists(MODELS % id)


## From FolkLook: in a running game hero_life.gd minds her (the nearest two only, read in the background); a tool dresses her at once.
static func meet(model: Node3D, look: Dictionary) -> void:
	if not is_hero(look) or model.has_node(^"HeroLife"):
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		wear(model, look)
		return
	var life: Node = (load(LIFE) as GDScript).new()
	life.name = "HeroLife"
	life.set(&"look", look)
	model.add_child(life)


static func _wanted(id: String) -> PackedStringArray:
	var out: PackedStringArray = [MODELS % id, MODELS % (id + "_hair")]
	var own: bool = ((book().get("women", {}) as Dictionary).get(id, {}) as Dictionary).has("own_face")
	for name: String in SHEETS_ALL + (FACE_SHEETS if own else ([] as Array[String])):
		if not own or not ["head_paint", "head_form", "brows"].has(name):
			out.append(SHEETS % name)
	return out


## Begins to read what she needs, off the main thread.
static func ask(id: String) -> void:
	for path: String in _wanted(id):
		if not _held.has(path) and ResourceLoader.exists(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			Reading.request(path)


## For warm_up.gd: one of them with every part and level in sight at once, so that the renderer cuts all their programs behind the cover
## (0.7 s otherwise, when the first of them is met). To be drawn a few frames, then put_away().
static func show_all(id: String = "diya") -> Node3D:
	var women: Dictionary = book().get("women", {})
	if not women.has(id) or not ResourceLoader.exists(MODELS % id):
		return null
	var whole := Node3D.new()
	whole.name = "HeroShown"
	for file: String in [id, id + "_hair"]:
		if not ResourceLoader.exists(MODELS % file):
			continue
		var figure: Node = (load(MODELS % file) as PackedScene).instantiate()
		whole.add_child(figure)
		for node: Node in figure.find_children("H_*", "MeshInstance3D", true, false):
			var part: MeshInstance3D = node as MeshInstance3D
			for s: int in part.mesh.get_surface_count():
				part.set_surface_override_material(s, _paint(part.mesh.surface_get_material(s).resource_name, id, women[id], String(part.name)))
	return whole


static func put_away(shown: Node3D, id: String = "diya") -> void:
	if shown != null:
		shown.queue_free()
	forget(id)


## One file a visit: what is heavy is taken over piece by piece.
static func is_ready(id: String) -> bool:
	for path: String in _wanted(id):
		if _held.has(path) or not ResourceLoader.exists(path):
			continue
		match ResourceLoader.load_threaded_get_status(path):
			ResourceLoader.THREAD_LOAD_LOADED:
				_held[path] = ResourceLoader.load_threaded_get(path)
			ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				Reading.request(path)
		return false
	return true


## Off with the fine parts, back to the plain ones.
static func strip(model: Node3D) -> void:
	for node: Node in model.find_children("H_*", "MeshInstance3D", true, false):
		node.get_parent().remove_child(node)
		node.queue_free()
	for was: Array in model.get_meta(&"hero_hid", []):
		if is_instance_valid(was[0]):
			var part: GeometryInstance3D = was[0]
			part.visible = was[1]
			_between(part, was[2], was[3])
			part.visibility_range_fade_mode = was[4]
	model.remove_meta(&"hero_hid")
	model.remove_meta(&"hero")


## Nobody wears her any more: her meshes and paints go, and the common sheets with the last of them.
static func forget(id: String) -> void:
	_files.erase(id)
	for key: String in _paints.keys():
		if key.contains(id):
			_paints.erase(key)
	for file: String in [id, id + "_hair"]:
		_held.erase(MODELS % file)
	if _files.is_empty():
		_held.clear()


static func _remember(model: Node3D, part: GeometryInstance3D) -> void:
	var all: Array = model.get_meta(&"hero_hid", [])
	for was: Array in all:
		if was[0] == part:
			return
	all.append([part, part.visible, part.visibility_range_begin, part.visibility_range_end, part.visibility_range_fade_mode])
	model.set_meta(&"hero_hid", all)


## Hangs her fine parts under the skeleton of a dressed figure and puts the plain ones out of sight.
static func wear(model: Node3D, look: Dictionary) -> void:
	var body: MeshInstance3D = model.find_child("Skin", true, false) as MeshInstance3D
	if body == null or not is_hero(look):
		return
	var id: String = str(look["hero"])
	var said: Dictionary = (book()["women"] as Dictionary)[id]
	var worn: Array[String] = []
	for node: Node in body.get_parent().get_children():
		if node is MeshInstance3D:
			worn.append(String(node.name))
	var hair: String = str(look.get("hair_piece", ""))
	var place := Transform3D.IDENTITY # of the skeleton in the figure
	var up: Node = body.get_parent()
	while up != null and up != model:
		if up is Node3D:
			place = (up as Node3D).transform * place
		up = up.get_parent()
	var caped: bool = WomenLook.CAPES.any(func(cape: String) -> bool: return worn.has(cape))
	for piece: Dictionary in _pieces(id):
		var name: String = piece["name"]
		var level: String = name.right(1) if name.right(1) in ["B", "C"] else ""
		var stands_for: String = str(FOR.get(name.trim_suffix(level), hair))
		if not worn.has(stands_for):
			continue
		var part := MeshInstance3D.new()
		part.name = piece["name"]
		part.mesh = piece["mesh"]
		part.skin = piece["skin"]
		part.transform = piece["seat"]
		part.skeleton = body.skeleton
		part.custom_aabb = (place * part.transform).affine_inverse() * WHOLE
		body.get_parent().add_child(part)
		for s: int in part.mesh.get_surface_count():
			part.set_surface_override_material(s, _paint(part.mesh.surface_get_material(s).resource_name, id, said, str(piece["name"]), caped))
		if piece["name"] in ["H_Eyes", "H_Lashes", "H_Mouth", "H_Hair", "H_HairB", "H_HairC"]:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var plain: GeometryInstance3D = body.get_parent().get_node_or_null(NodePath(stands_for)) as GeometryInstance3D
		match name:
			"H_HairIn": # it is never swapped, and its shadow stands for all of them: they would only blacken each other
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			"H_Hair":
				_between(part, 0.0, NEAR + FADE)
			"H_HairB":
				_between(part, NEAR - FADE, MIDDLE + FAR_FADE)
			"H_HairC":
				_between(part, MIDDLE - FAR_FADE, 0.0)
			"H_Rings", "H_Dot", "H_Eyes":
				_between(part, 0.0, MIDDLE)
			"H_Lashes", "H_Mouth":
				_between(part, 0.0, MIDDLE - 3.0)
			"H_EyesC":
				_between(part, MIDDLE, 0.0)
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_ when level == "B":
				_between(part, NEAR, MIDDLE)
				var shadow: MeshInstance3D = part.duplicate(0) as MeshInstance3D # and from near it is this one that throws the shadow
				shadow.name = name + "Shadow"
				shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				body.get_parent().add_child(shadow)
				_between(shadow, 0.0, NEAR)
			_ when level == "C":
				_between(part, MIDDLE, 0.0)
			_:
				_between(part, 0.0, NEAR)
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if plain != null:
			_remember(model, plain)
			plain.visible = false
		if piece["name"] == "H_Rings": # her own in place of any the look gives her
			for ring: String in EARRINGS:
				if worn.has(ring):
					_remember(model, body.get_parent().get_node(NodePath(ring)) as GeometryInstance3D)
					(body.get_parent().get_node(NodePath(ring)) as Node3D).visible = false
		if piece["name"] == "H_Dot" and worn.has("Bindi"):
			_remember(model, body.get_parent().get_node(^"Bindi") as GeometryInstance3D)
			(body.get_parent().get_node(^"Bindi") as Node3D).visible = false
	model.set_meta(&"hero", id)


## Drawn from here to there, and never half seen through: a body that fades leaves the solid pass and what lies behind comes before it.
static func _between(part: GeometryInstance3D, from: float, to: float) -> void:
	part.visibility_range_begin = from
	part.visibility_range_end = to
	part.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


static func _pieces(id: String) -> Array:
	if _files.has(id):
		return _files[id]
	var out: Array = []
	for file: String in [id, id + "_hair"]:
		var packed: PackedScene = load(MODELS % file) as PackedScene if ResourceLoader.exists(MODELS % file) else null
		if packed == null:
			continue
		var whole: Node = packed.instantiate()
		for node: Node in whole.find_children("H_*", "MeshInstance3D", true, false):
			var part: MeshInstance3D = node as MeshInstance3D
			out.append({"name": String(part.name), "mesh": part.mesh, "skin": part.skin, "seat": part.transform})
		whole.free()
	_files[id] = out
	return out


static func _paint(kind: String, id: String, said: Dictionary, piece: String, caped: bool = false) -> Material:
	var key: String = kind + id + (piece + ("cape" if caped else "") if piece.begins_with("H_Hair") else "")
	if _paints.has(key):
		return _paints[key]
	var made := ShaderMaterial.new()
	var sheets: Dictionary = {}
	var hair := Color(str(said.get("hair", "#8a3a16")))
	match kind:
		"Hero_head", "Hero_body":
			made.shader = SKIN
			var sheet: String = kind.trim_prefix("Hero_")
			sheets = {"paint_map": sheet + "_paint", "form_map": sheet + "_form", "normal_map": sheet + "_normal", "micro_map": "micro_normal"}
			made.set_shader_parameter(&"under", UNDER)
			if sheet == "head":
				sheets["brow_map"] = "brows"
				made.set_shader_parameter(&"brow_row", float(maxi(BROWS.find(str(said.get("brows", "soft"))), 0)))
				if said.has("own_face"):
					sheets.merge({"paint_map": "face_paint", "form_map": "face_form", "brow_map": "brows_own"}, true)
					made.set_shader_parameter(&"brow_rows", FACE_BROWS)
					made.set_shader_parameter(&"brow_row", float(said["own_face"]))
			else:
				made.set_shader_parameter(&"micro_tiles", 20.0)
			made.set_shader_parameter(&"hair", hair)
		"Hero_gold":
			var gold := StandardMaterial3D.new()
			gold.albedo_color = Color(str(said.get("gold", "#e2b15c")))
			gold.metallic = 1.0
			gold.roughness = 0.24
			_paints[key] = gold
			return gold
		"Hero_dot":
			var dot := StandardMaterial3D.new()
			dot.albedo_color = Color(str(said.get("dot", "#4a0f14")))
			dot.roughness = 0.45
			_paints[key] = dot
			return dot
		"Hero_mouth":
			made.shader = MOUTH
		"Hero_eye":
			made.shader = EYE
		"Hero_lash":
			made.shader = BROW
			sheets = {"albedo_map": "lashes"}
			made.set_shader_parameter(&"tint", Color(str(said.get("lash", "#1a0f0b"))))
			made.set_shader_parameter(&"nearer", 0.001)
			made.set_shader_parameter(&"dense", 2.3)
			if said.has("own_face"): # two rows of them: a light from behind turned them grey
				made.set_shader_parameter(&"shine", 0.0)
				made.set_shader_parameter(&"glint", 0.0)
		_:
			made.shader = TRESS
			sheets = {"albedo_map": "hair"}
			if caped:
				made.set_shader_parameter(&"cape", WomenLook.NECKLINE)
				made.set_shader_parameter(&"over_cloth", 0.0)
			made.set_shader_parameter(&"tint", hair)
			made.set_shader_parameter(&"comes", {"H_HairB": NEAR, "H_HairC": MIDDLE}.get(piece, 0.0))
			made.set_shader_parameter(&"goes", {"H_Hair": NEAR, "H_HairB": MIDDLE}.get(piece, 0.0))
			made.set_shader_parameter(&"pale", Color(str(said.get("hair_pale", hair.lightened(0.25)))))
	for map: String in sheets:
		if ResourceLoader.exists(SHEETS % sheets[map]):
			made.set_shader_parameter(StringName(map), load(SHEETS % sheets[map]))
	var own: Dictionary = said.get("hair_paint" if made.shader == TRESS else "paint", {})
	for number: Dictionary in made.shader.get_shader_uniform_list():
		var name: String = str(number["name"])
		if own.has(name):
			var value: Variant = own[name]
			made.set_shader_parameter(StringName(name), Color(str(value)) if value is String else float(value) * (0.65 if name == "gloss" and kind == "Hero_body" else 1.0)) # no wet streak down an arm
	_paints[key] = made
	return made
