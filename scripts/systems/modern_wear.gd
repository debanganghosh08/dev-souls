extends RefCounted
## The modern wardrobe of the women of the Vale (W25-M): mini skirts, shorts, jeans, tops, jackets, dresses, socks,
## shoes and swimwear, worn in place of a dress of data/dresses.json. The pieces of each body lie on that body's own
## bones in assets/models/modern/<body>.glb (tools/build_modern.py); an outfit of data/dresses_modern.json names the
## ones it is made of, and data/women_modern.json says who wears which. A look reads
##   {"model", "skin", "hair", "hair_piece", "modern": outfit id, "dye": "#hex", "accent": "#hex"}
## and build() stands in for CastLook.build: the body keeps its skin, face and hair, and the outfit is hung under the
## same skeleton. A woman whose outfit or file is missing keeps the dress she had: nobody is ever undressed.
## Swimwear is worn only where may_swim() allows (data/women_modern.json "swim"); never at night, never indoors, and
## never in the scenes of W24-R: say `swims = false` there. No class_name.

const BOOK := "res://data/dresses_modern.json"
const WHO := "res://data/women_modern.json"
const MODELS := "res://assets/models/"
const NEW := "folk_w_"
const DressPaint := preload("res://scripts/systems/dress_paint.gd")
const DressBook := preload("res://scripts/systems/dress_book.gd")
## How much of the Vale's ash the new clothes carry at most.
const YOUNG: Array[String] = ["kid", "child", "babe", "girl", "boy", "young", "youth", "teen"]
const GROWN_SCALE := 0.9
const GRIME := 0.10
const INSIDE_BACK := 0.28
## Bottoms and dresses that end over the knee: in these she sits with her knees together.
const NEAT: Array[String] = ["M_Rufflebow", "M_Pleated", "M_Denimmini", "M_Skater", "M_Minidress", "M_Sundress", "M_Shirtdress", "M_Knitdress", "M_Kneeskirt", "M_Gymshorts",
	"M_Runshorts", "M_Jerseyshorts", "M_Denimshorts", "M_Swim_one", "M_Swim_bottom", "M_Bikini_bottom", "M_Wrapskirt", "D_Ruffle", "D_Brief", "D_Wrap", "D_Twotier", "D_Runshorts", "D_Jerseyshorts"]
## What a hand that hangs beside her must stay clear of: half the width of the piece where hands hang, over all standing and
## walking poses, and how far it reaches before and behind her; metres on a figure whose hips are NeatLegs.HIP_GAP apart
## (measured on the draped nets: brief 0.221, shorts 0.222, wrap 0.244, skirts 0.248; the rest is room for the palm).
const HANDS_OFF: Dictionary = {"D_Ruffle": Vector2(0.256, 0.34), "D_Twotier": Vector2(0.256, 0.34), "D_Wrap": Vector2(0.252, 0.32),
	"D_Brief": Vector2(0.230, 0.22), "D_Runshorts": Vector2(0.230, 0.24), "D_Jerseyshorts": Vector2(0.230, 0.24)}
## Metres from the bone of her thigh to its top, half way to the knee, where her hands lie when she sits (NeatLegs; measured
## on each body with its hands on it, on the scale of NeatLegs.HIP_GAP). Cloth over the thigh lifts them.
const THIGH: Dictionary = {"aurora": 0.101, "elder": 0.103, "hourglass": 0.107, "hunter": 0.102, "matron": 0.111, "middle": 0.108, "petite": 0.097,
	"round": 0.111, "slim": 0.102, "smith": 0.107, "tall": 0.111}
const CLOTH := 0.012
const LAP: Dictionary = {"M_Kneeskirt": 0.036, "M_Knitdress": 0.036, "M_Shirtdress": 0.030, "M_Sundress": 0.022, "M_Wide": 0.021} ## what spans the lap higher than that
## The long skirts lie over each figure's lap at a height of their own: metres, measured seated under her laid hand.
const LAPS: Dictionary = {
	"M_Kneeskirt": {"elder": 0.060, "hourglass": 0.062, "hunter": 0.058, "matron": 0.084, "middle": 0.071, "petite": 0.053, "round": 0.081, "slim": 0.053, "smith": 0.059, "tall": 0.053},
	"M_Knitdress": {"elder": 0.002, "hourglass": 0.028, "hunter": 0.002, "matron": 0.029, "middle": 0.013, "petite": 0.017, "round": 0.018, "slim": 0.011, "smith": 0.000, "tall": 0.000},
	"M_Shirtdress": {"elder": 0.016, "hourglass": 0.035, "hunter": 0.011, "matron": 0.036, "middle": 0.024, "petite": 0.024, "round": 0.033, "slim": 0.015, "smith": 0.007, "tall": 0.005},
}
const BARE: Array[String] = ["D_Brief", "M_Swim_one", "M_Swim_bottom", "M_Bikini_bottom", "M_Minidress", "M_Gymshorts", "M_Runshorts",
	"M_Jerseyshorts", "M_Denimshorts", "D_Runshorts", "D_Jerseyshorts"]
## The draped pieces (W28, tools/build_drape.py) bring their folds in sheets of their own and are painted by a shader of their own.
## Metres from which each level of a draped piece is drawn (tools/humans/drape_write.py: SHARES), as her hair does it (hero.gd).
const FROM: Array[float] = [0.0, 4.0, 12.0, 30.0]
const SHOD: Array[String] = ["D_Socks", "M_Anklesocks", "M_Tights", "M_Ankleboots", "M_Chunky"]
const GARMENT := preload("res://scripts/systems/garment.gdshader")
const TRESS := preload("res://scripts/systems/hero_hair.gdshader")
const THICK: Array[String] = ["M_Hoodie", "M_Jumper", "M_Cardigan", "M_Leatherjacket"]
const OVER_THICK := 0.062
const SHEETS := "res://assets/textures/modern/"
const WEAVE := {"jersey": 0.05, "rib": 0.05, "cotton": 0.05, "leather": 0.06, "swim": 0.04}

static var _book: Dictionary = {}
static var _who: Dictionary = {}
static var _files: Dictionary = {}
static var _cloths: Dictionary = {}


static func book() -> Dictionary:
	if _book.is_empty() and FileAccess.file_exists(BOOK):
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	return _book


static func who() -> Dictionary:
	if _who.is_empty() and FileAccess.file_exists(WHO):
		_who = JSON.parse_string(FileAccess.get_file_as_string(WHO))
	return _who


## The look of the woman `id` as she is dressed now: her modern outfit laid over the look of data/women/*.json.
## `swims`: she is at the water by day in fair weather (may_swim) and this is no scene of W24-R. The main women have several
## outfits of their own (`named` of data/women_modern.json) and change them with the `day`.
static func look_of(id: String, look: Dictionary, swims: bool = false, day: int = 0) -> Dictionary:
	var said: Dictionary = who().get("women", {}).get(id, {})
	var own: Array = who().get("named", {}).get(id, [])
	if not own.is_empty():
		said = (own[posmod(day, own.size())] as Dictionary).merged({"swim": said.get("swim", {})})
	if said.is_empty():
		return look
	var out: Dictionary = look.duplicate()
	var swim: Dictionary = said.get("swim", {})
	var worn: Dictionary = swim if swims and not swim.is_empty() else said
	out["modern"] = str(worn.get("outfit", ""))
	for key: String in ["dye", "accent"]:
		if worn.has(key):
			out[key] = worn[key]
		else:
			out.erase(key)
	return out if is_modern(out) else look


## Swimwear is for the shore: a place of the list, by day, in fair weather, and only for a woman who has some and
## whose suit the reviewer has passed (tools/spread_modern.py: SWIM_PASSED). `place` is where she is: the name of a place
## of the list, or (W34) the Vector2 [x, z] she stands on, which has to lie within one of the rule's `shores`.
static func may_swim(id: String, place: Variant, hour: float, weather: String, indoors: bool = false) -> bool:
	var rule: Dictionary = who().get("swim", {})
	var said: Dictionary = who().get("women", {}).get(id, {})
	if not (rule.get("passed", []) as Array).has(id) or indoors or not said.has("swim"):
		return false
	if place is Vector2:
		var shores: Dictionary = rule.get("shores", {})
		if not shores.values().any(func(s: Array) -> bool: return (place as Vector2).distance_to(Vector2(float(s[0]), float(s[1]))) <= float(s[2])):
			return false
	elif not (rule.get("places", []) as Array).has(str(place)):
		return false
	var hours: Array = rule.get("hours", [9.0, 17.5])
	return hour >= float(hours[0]) and hour <= float(hours[1]) and (rule.get("weather", ["clear"]) as Array).has(weather)


static func body_of(look: Dictionary) -> String:
	return str(look.get("model", "")).get_file().get_basename().trim_prefix(NEW)


static func path_of(look: Dictionary) -> String:
	var own: String = MODELS + "modern/hero_%s.glb" % str(look.get("hero", ""))
	if look.has("hero") and ResourceLoader.exists(own): # a heroine has her own figure and her outfits are cut on it
		return own
	return MODELS + str(book().get("model", "modern/%s.glb")) % body_of(look)


## The clothes hung on a heroine's own figure (tools/build_drape.py). The six main women share one figure from the feet to
## the collarbones ("figure" of the book), and so one file; their colours are their own.
static func draped_of(look: Dictionary) -> String:
	var hero: String = str(look.get("hero", ""))
	return MODELS + "modern/drape_%s.glb" % str((book().get("figure", {}) as Dictionary).get(hero, hero))


## An outfit the book knows, for one of the ten grown women's bodies whose pieces are built on this machine.
static func is_modern(look: Dictionary) -> bool:
	var id: String = str(look.get("modern", ""))
	return id != "" and (book().get("dresses", {}) as Dictionary).has(id) and is_grown(look) \
			and ResourceLoader.exists(path_of(look)) and ResourceLoader.exists(MODELS + str(look["model"]))


## No child or youth ever takes a piece of this wardrobe: only the ten grown bodies named in the book do, at full size,
## and nothing that calls itself a child, in its file's name or in its look.
static func is_grown(look: Dictionary) -> bool:
	var file: String = str(look.get("model", "")).get_file()
	if not file.begins_with(NEW) or not (book().get("bodies", []) as Array).has(body_of(look)):
		return false
	for word: String in YOUNG:
		if file.contains(word) or look.has(word):
			return false
	if str(look.get("stage", "")) != "" or float(look.get("scale", 1.0)) < GROWN_SCALE:
		return false
	return not CastNpc.is_child(look)


## In place of CastLook.build(look, key, gear).
static func build(look: Dictionary, key: String, gear: Dictionary = {}) -> Node3D:
	if not is_modern(look):
		return CastLook.build(look, key, gear)
	var model: Node3D = CastLook.build(body_only(look), key, gear)
	if model != null and not wear(model, look):
		model.free()
		return CastLook.build(look, key, gear)
	return model


## The same woman with nothing of data/dresses.json on: skin, face and her hair. Only ever built to be dressed by wear().
static func body_only(look: Dictionary) -> Dictionary:
	var out: Dictionary = look.duplicate()
	out.erase("dress")
	out.erase("modern")
	var parts: Dictionary = {}
	var hair: String = str(look.get("hair_piece", "Bob"))
	parts[hair if hair != "" else "Bob"] = ""
	# what the outfit leaves free is skin the body brings itself: Legs, Waist, Arms. Breast and lap are no such piece.
	for band: String in book()["dresses"][str(look["modern"])].get("bare", []):
		parts[str(book()["skin"][band])] = ""
	for jewel: String in look.get("jewels", []): # DressBook lays these on only with a dress; she keeps them in modern clothes
		if jewel == "Anklet" and (book()["dresses"][str(look["modern"])]["parts"] as Dictionary).keys().any(func(n: String) -> bool: return SHOD.has(n)):
			continue # it would hang over sock or shaft
		parts[jewel] = {"tint": DressBook.BINDI if jewel == "Bindi" else str(look.get("jewel", DressBook.GOLD))}
	out["parts"] = parts
	return out


## Every piece of the outfit, unfolded: {piece: {surface: {"sheet", "tint", "under", ...}}}.
static func unfold(look: Dictionary) -> Dictionary:
	var spec: Dictionary = book()["dresses"][str(look["modern"])]
	var dye := Color(str(look.get("dye", spec.get("dye", "#6a6048"))))
	var accent := Color(str(look.get("accent", spec.get("accent", "#b5aa92"))))
	var under: Dictionary = book().get("under", {})
	var out: Dictionary = {}
	for piece: String in spec["parts"]:
		var said: Dictionary = spec["parts"][piece]
		var surfaces: Dictionary = {"": _coloured(said, dye, accent, float(under.get(piece, 0.0)))}
		if (book().get("inside", []) as Array).has(piece):
			surfaces[""]["inside_back"] = INSIDE_BACK
			if surfaces[""].has("trim"):
				surfaces[""]["trim_wide"] = float(DressPaint.TRIM_WIDE.get(surfaces[""]["trim"], 0.04)) * DressPaint.HEM_WIDE
		for name: String in book().get("surfaces", {}):
			var own: Dictionary = said.get(name, book()["surfaces"][name])
			surfaces[name] = _coloured(own, dye, accent, float(under.get(name, under.get(piece, 0.0))))
		out[piece] = surfaces
	return out


## Hangs the outfit under the skeleton of a body built by body_only(). False if a piece of it is not in the file.
static func wear(model: Node3D, look: Dictionary) -> bool:
	var body: MeshInstance3D = model.find_child("Skin", true, false) as MeshInstance3D
	if body == null:
		body = model.find_child("H_Skin", true, false) as MeshInstance3D
	var pieces: Dictionary = _pieces(path_of(look))
	if look.has("hero") and ResourceLoader.exists(draped_of(look)):
		pieces = pieces.merged(_pieces(draped_of(look)))
	var worn: Dictionary = unfold(look)
	if body == null or worn.keys().any(func(n: String) -> bool: return not pieces.has(n)):
		return false
	var skin: Material = body.get_surface_override_material(0)
	var said: Dictionary = look.duplicate()
	said["grime"] = minf(float(look.get("grime", 0.0)), GRIME)
	var nets: Array[Array] = [] # [name in the file, piece, level]: a draped piece brings lighter nets for further off
	for piece: String in worn:
		nets.append([piece, piece, 0 if pieces.has(piece + "_L1") else -1])
		for level: int in range(1, FROM.size()):
			if pieces.has("%s_L%d" % [piece, level]):
				nets.append(["%s_L%d" % [piece, level], piece, level])
	for net: Array in nets:
		var piece: String = net[1]
		var from: Dictionary = pieces[net[0]]
		var part := MeshInstance3D.new()
		part.name = net[0]
		if int(net[2]) >= 0:
			part.visibility_range_begin = FROM[net[2]]
			part.visibility_range_end = FROM[int(net[2]) + 1] if int(net[2]) + 1 < FROM.size() else 0.0
		part.mesh = from["mesh"]
		part.skin = from["skin"]
		part.transform = from["seat"]
		part.skeleton = body.skeleton # a new MeshInstance3D names no skeleton: it would stand in its resting pose
		body.get_parent().add_child(part)
		for s: int in part.mesh.get_surface_count():
			var surface: String = part.mesh.surface_get_material(s).resource_name
			if surface == "Skin":
				part.set_surface_override_material(s, skin)
				continue
			var own: Dictionary = (worn[piece] as Dictionary).get(surface, worn[piece][""])
			if surface.begins_with("Drape_"):
				part.set_surface_override_material(s, _garment(surface.trim_prefix("Drape_"), own, said))
				continue
			var cloth: ShaderMaterial = DressPaint.cloth(str(own.get("sheet", surface)), FolkLook.sheets(), said, own, FolkLook._over)
			if own.has("fine"): # jersey and satin are woven far finer than the linen of the village
				cloth.set_shader_parameter(&"grain", float(cloth.get_shader_parameter(&"grain")) * float(own["fine"]))
			part.set_surface_override_material(s, cloth)
	_neat(model, body, worn, str((book().get("figure", {}) as Dictionary).get(str(look.get("hero", "")), body_of(look))))
	if worn.keys().any(func(n: String) -> bool: return THICK.has(n)):
		_hair_over(body)
	model.set_meta(&"modern", str(look["modern"]))
	return true


## Long hair lies on a thick knit or a jacket, not in it: the same hair, drawn further before what is under it.
static func _hair_over(body: MeshInstance3D) -> void:
	for node: Node in body.get_parent().get_children():
		var part: MeshInstance3D = node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		for s: int in part.mesh.get_surface_count():
			var hair: ShaderMaterial = part.get_surface_override_material(s) as ShaderMaterial
			if hair == null or hair.shader != TRESS:
				continue
			if not _cloths.has(hair):
				var made: ShaderMaterial = hair.duplicate() as ShaderMaterial
				made.set_shader_parameter(&"over_cloth", OVER_THICK)
				_cloths[hair] = made
			part.set_surface_override_material(s, _cloths[hair])


## The material of a draped piece: its sheet of folds and seams, a weave by the metre, the outfit's colours.
static func _garment(sheet: String, own: Dictionary, look: Dictionary) -> ShaderMaterial:
	var key: String = sheet + JSON.stringify(own) + "%s|%s|%s" % [look.get("grime", 0.0), look.get("damp", 0.0), look.get("mud_line", 0.22)]
	if _cloths.has(key):
		return _cloths[key]
	var made := ShaderMaterial.new()
	made.shader = GARMENT
	made.set_shader_parameter(&"normal_map", load(SHEETS + sheet + "_normal.png"))
	made.set_shader_parameter(&"mask_map", load(SHEETS + sheet + "_mask.png"))
	var weave: String = str(own.get("weave", "cotton"))
	made.set_shader_parameter(&"weave_map", load(SHEETS + "weave_%s.png" % weave))
	made.set_shader_parameter(&"weave_tile", float(WEAVE.get(weave, 0.05)))
	made.set_shader_parameter(&"weave", float(own.get("woven", 0.5)))
	made.set_shader_parameter(&"tint", Color(str(own.get("tint", "#8a8070"))))
	made.set_shader_parameter(&"second", Color(str(own.get("second", own.get("tint", "#8a8070")))))
	if own.has("printed"):
		made.set_shader_parameter(&"printed", int(own["printed"]))
		made.set_shader_parameter(&"print_tint", Color(str(own.get("print_tint", "#f3f0ea"))))
	if own.has("lining"):
		made.set_shader_parameter(&"lining", Color(str(own["lining"])))
	made.set_shader_parameter(&"grime", float(look.get("grime", 0.0)))
	made.set_shader_parameter(&"damp", float(look.get("damp", 0.0)))
	made.set_shader_parameter(&"mud_line", float(look.get("mud_line", 0.22)))
	for number: String in ["rough", "second_rough", "gloss", "fuzz", "bump", "shade", "under"]:
		if own.has(number):
			made.set_shader_parameter(StringName(number), float(own[number]))
	_cloths[key] = made
	return made


## NeatLegs joins her ankles as she walks; in a short skirt, shorts or swimwear she also sits with her knees together.
static func _neat(model: Node3D, body: MeshInstance3D, worn: Dictionary, figure: String) -> void:
	var skeleton: Skeleton3D = body.get_node_or_null(body.skeleton) as Skeleton3D if body.is_inside_tree() else body.get_parent() as Skeleton3D
	if skeleton == null:
		var found: Array[Node] = model.find_children("*", "Skeleton3D", true, false)
		skeleton = found[0] as Skeleton3D if not found.is_empty() else null
	var short: bool = worn.keys().any(func(n: String) -> bool: return NEAT.has(n))
	if skeleton == null:
		return
	var legs := NeatLegs.new()
	legs.name = "NeatLegs"
	legs.skin = body.skin
	legs.knees = short
	legs.thigh = float(THIGH.get(figure, 0.0))
	if legs.thigh > 0.0 and not worn.keys().any(func(n: String) -> bool: return BARE.has(n)):
		legs.cloth = worn.keys().map(func(n: String) -> float: return float((LAPS.get(n, {}) as Dictionary).get(figure, LAP.get(n, CLOTH)))).max()
		legs.thigh += legs.cloth
	for piece: String in worn:
		var room: Vector2 = HANDS_OFF.get(piece, Vector2.ZERO)
		if room.x > legs.clear:
			legs.clear = room.x
			legs.deep = room.y
	for node: Node in body.get_parent().get_children():
		var part: MeshInstance3D = node as MeshInstance3D
		if part != null and worn.has(piece_of(String(part.name))) and part.mesh is ArrayMesh and (part.mesh as ArrayMesh).get_blend_shape_count() > 0:
			legs.garments.append(part)
	skeleton.add_child(legs)


## "D_Tube" of "D_Tube_L2": the piece a level is of.
static func piece_of(net: String) -> String:
	for level: int in range(1, FROM.size()):
		net = net.trim_suffix("_L%d" % level)
	return net


## The meshes of one body's wardrobe by name. They are kept: every woman of that build shares them.
static func _pieces(path: String) -> Dictionary:
	if _files.has(path):
		return _files[path]
	var out: Dictionary = {}
	var packed: PackedScene = load(path) as PackedScene
	if packed != null:
		var whole: Node = packed.instantiate()
		for node: Node in whole.find_children("*", "MeshInstance3D", true, false):
			var part: MeshInstance3D = node as MeshInstance3D
			out[String(part.name)] = {"mesh": part.mesh, "skin": part.skin, "seat": part.transform}
		whole.free()
	_files[path] = out
	return out


static func _coloured(said: Dictionary, dye: Color, accent: Color, under: float) -> Dictionary:
	var out: Dictionary = {}
	for key: String in said:
		if not said[key] is Dictionary:
			out[key] = _word(str(said[key]), dye, accent) if key in ["tint", "second", "trim_tint", "print_tint", "lining"] else said[key]
	out["under"] = float(said.get("under", under)) # an outfit may order its own layers
	return out


static func _word(said: String, dye: Color, accent: Color) -> String:
	var colour: Color
	match said:
		"dye": colour = dye
		"dye dark": colour = Color.from_hsv(dye.h, minf(dye.s * 1.05, 1.0), dye.v * 0.68)
		"dye pale": colour = Color.from_hsv(dye.h, dye.s * 0.62, minf(dye.v * 1.35, 0.9))
		"accent": colour = accent
		"accent dark": colour = Color.from_hsv(accent.h, accent.s, accent.v * 0.68)
		_: return said
	return "#" + colour.to_html(false)
