class_name StructureMaterials
extends RefCounted
## One StandardMaterial3D per surface type, cached for the whole run so every wall, slab and roof in both
## structures shares the same handful of materials (same idea as TreeMaterials). Textures live in the
## git-ignored assets/ tree (D-005); when a map is missing the material falls back to a flat colour so
## headless runs and a fresh checkout still build. File names carry the 2k suffix: verified by listing
## assets/textures/shared/<folder>/ (castle_wall_slates_diff_2k.jpg etc.), never guessed.
##
## How each texture is scaled and shaded is tuning, not code: data/structures/materials.json gives every
## kind its metres_per_tile (how many metres of wall one copy of the image covers), normal_scale,
## roughness and ao_light_affect, merged over DEFAULTS field by field the way WeaponTable does it. The
## kit asks metres_per_tile() when it builds a piece, so a 2 m image stops repeating every metre.

const TEX_ROOT := "res://assets/textures/shared/"
const SUFFIX := "_2k.jpg"
const PATH := "res://data/structures/materials.json"

## Surface type -> Poly Haven texture folder. Anything not listed here is a flat untextured material.
const FOLDERS: Dictionary = {
	"castle_wall": "castle_wall_slates",
	"blocks": "medieval_blocks_03",
	"stone": "stone_wall_04",
	"roof": "roof_slates_02",
	"planks": "weathered_planks",
	"plaster": "rough_plaster_broken",
}

const FALLBACKS: Dictionary = {
	"castle_wall": Color(0.42, 0.40, 0.37),
	"blocks": Color(0.55, 0.50, 0.44),
	"stone": Color(0.48, 0.47, 0.45),
	"roof": Color(0.26, 0.27, 0.30),
	"planks": Color(0.40, 0.32, 0.24),
	"plaster": Color(0.72, 0.68, 0.60),
	"bronze": Color(0.36, 0.28, 0.16),
	"timber": Color(0.30, 0.22, 0.15),
	# The lit kit (W9-F). No texture exists for any of them, so they are honest flat colours: dark iron for
	# braziers and brackets, charcoal for burnt wood, dull rag, dry bone, and `ember` which is the only
	# material in the kit that gives off light of its own (see _build).
	"iron": Color(0.17, 0.16, 0.16),
	"char": Color(0.09, 0.085, 0.08),
	"cloth": Color(0.40, 0.36, 0.31),
	"bone": Color(0.78, 0.75, 0.67),
	"ember": Color(0.95, 0.33, 0.09),
	# Living rock (W12): greyer and colder than the cut stone of a wall.
	"rock": Color(0.35, 0.34, 0.33),
	# The kitchen gardens (W9-G): turned earth and what is coming up in it.
	"soil": Color(0.19, 0.145, 0.105),
	"sprout": Color(0.22, 0.31, 0.14),
}

## What a kind gets when neither DEFAULTS nor the file names it: the pre-W6-02 behaviour (one tile per
## metre, the old hard-coded normal and AO strengths).
const BASE: Dictionary = {"metres_per_tile": 1.0, "normal_scale": 0.8, "roughness": 1.0, "ao_light_affect": 0.3}

## Built-in tuning, used when the file is missing or broken. The metres_per_tile values are an estimate of
## how much masonry each Poly Haven image depicts, from the courses counted in it (G-KIT): 15 rubble courses in
## castle_wall_slates, 5 ashlar courses in medieval_blocks_03, 24 shingle rows in roof_slates_02, 7 boards in
## old_planks_02. The owner tunes the real numbers in the JSON, not here.
const DEFAULTS: Dictionary = {
	"castle_wall": {"metres_per_tile": 3.0, "normal_scale": 1.0, "roughness": 1.0, "ao_light_affect": 0.3},
	"blocks": {"metres_per_tile": 1.9, "normal_scale": 1.0, "roughness": 1.0, "ao_light_affect": 0.3},
	"stone": {"metres_per_tile": 3.0, "normal_scale": 1.0, "roughness": 1.0, "ao_light_affect": 0.3},
	"roof": {"metres_per_tile": 3.4, "normal_scale": 0.8, "roughness": 1.0, "ao_light_affect": 0.3},
	"planks": {"metres_per_tile": 1.5, "normal_scale": 0.8, "roughness": 1.0, "ao_light_affect": 0.3},
	"plaster": {"metres_per_tile": 2.5, "normal_scale": 0.6, "roughness": 1.0, "ao_light_affect": 0.3},
}

## What the drawn skins wear (G-KIT): one ShaderMaterial of masonry.gdshader per surface. `main` and `dressed` are
## texture folders in order of preference, the first one that exists on disk is used, so a better image takes
## over the day it is fetched. `dressed` is the second set in the same material: single cut stones on a rubble
## wall, timbers on a plaster one, rafters under a roof, all without a second draw call. `boards` = [centre of
## the first board, pitch], in texture widths, per plank folder. metres per tile come from the tuning file.
const SHADER := "res://scripts/systems/structures/masonry.gdshader"
const STONES: Array[String] = ["res://assets/textures/wood/mossy_rock/mossy_rock"]
const WOODS: Array[String] = ["old_planks_02", "weathered_planks"]
const BOARDS: Dictionary = {"weathered_planks": [0.117, 0.111, 1.9], "old_planks_02": [0.093, 0.1425, 1.5]}
const SURFACES: Dictionary = {
	"castle_wall": {"main": ["castle_wall_slates"], "dressed": STONES, "tint": Color(0.98, 1.0, 1.05),
		"saturation": 0.32, "dressed_tint": Color(1.12, 1.11, 1.13), "dressed_saturation": 0.22},
	"blocks": {"main": ["medieval_blocks_03"], "dressed": STONES, "tint": Color(1.18, 1.21, 1.27),
		"saturation": 0.26, "dressed_tint": Color(1.24, 1.22, 1.22), "dressed_saturation": 0.2, "moss": 0.5},
	"stone": {"main": ["medieval_wall_02", "castle_wall_slates"], "dressed": STONES, "tint": Color(1.18, 1.20, 1.24),
		"saturation": 0.26, "dressed_tint": Color(0.92, 0.91, 0.92), "dressed_saturation": 0.22, "normal": 1.3},
	"paving": {"main": ["stone_wall_04"], "dressed": STONES, "tint": Color(0.78, 0.78, 0.80), "saturation": 0.6,
		"dressed_tint": Color(0.85, 0.84, 0.84), "dressed_saturation": 0.2, "moss": 0.55, "tile": 2.8},
	"rock": {"main": ["res://assets/textures/wood/mossy_rock/mossy_rock"], "dressed": STONES,
		"tint": Color(0.80, 0.80, 0.82), "saturation": 0.4, "dressed_tint": Color(0.8, 0.8, 0.82),
		"dressed_saturation": 0.4, "moss": 0.6, "tile": 3.2, "normal": 1.3, "streaks": 0.3},
	"burnt_rock": {"main": ["res://assets/textures/wood/mossy_rock/mossy_rock"], "dressed": STONES,
		"tint": Color(0.38, 0.355, 0.35), "saturation": 0.08, "dressed_tint": Color(0.38, 0.355, 0.35),
		"dressed_saturation": 0.08, "moss": 0.0, "tile": 3.2, "normal": 1.5, "streaks": 0.3},
	"plaster": {"main": ["rough_plaster_broken"], "dressed": WOODS, "tint": Color(0.92, 0.95, 1.02), "saturation": 0.42,
		"dressed_tint": Color(0.62, 0.58, 0.55), "dressed_saturation": 0.6, "moss": 0.3, "macro": 0.22},
	"roof": {"main": ["roof_slates_02"], "dressed": WOODS, "tint": Color(0.50, 0.51, 0.54), "saturation": 0.55,
		"dressed_tint": Color(0.60, 0.56, 0.53), "dressed_saturation": 0.6, "moss": 0.62, "damp": 0.0, "macro": 0.4},
	"planks": {"main": WOODS, "dressed": WOODS, "tint": Color(0.95, 0.93, 0.92), "saturation": 0.7,
		"dressed_tint": Color(0.95, 0.93, 0.92), "dressed_saturation": 0.7, "moss": 0.35, "wear": 0.65},
	"timber": {"main": WOODS, "dressed": WOODS, "tint": Color(0.62, 0.57, 0.53), "saturation": 0.6,
		"dressed_tint": Color(0.62, 0.57, 0.53), "dressed_saturation": 0.6, "moss": 0.35, "wear": 0.65},
}

static var _surfaces: Dictionary = {}
static var _noise: ImageTexture
static var _cache: Dictionary = {}
static var _tuning: Dictionary = {}


static func get_material(kind: String) -> StandardMaterial3D:
	if not _cache.has(kind):
		_cache[kind] = _build(kind)
	return _cache[kind]


static func kinds() -> Array:
	return FALLBACKS.keys()


## Drops the built materials and the loaded tuning, so the next request re-reads the file.
static func clear_cache() -> void:
	_cache = {}
	_surfaces = {}
	_tuning = {}


## The merged tuning for one kind; the file is read on first use.
static func tuning(kind: String) -> Dictionary:
	if _tuning.is_empty():
		_tuning = load_from()
	return _tuning.get(kind, BASE)


## Never zero or negative: a bad value would put the whole mesh's UVs at infinity, so it falls back to 1.
static func metres_per_tile(kind: String) -> float:
	var v: float = float(tuning(kind).get("metres_per_tile", 1.0))
	return v if v > 0.001 else 1.0


## Entries in the file overlay DEFAULTS field by field, so a partial entry keeps sane values. Only numbers
## are taken: a string or list where a number belongs is reported and skipped rather than crashing a build.
static func load_from(path: String = PATH, report_errors: bool = true) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		if report_errors:
			push_error("StructureMaterials: cannot open %s (%s); using built-in material defaults" % [path, error_string(FileAccess.get_open_error())])
		return out
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK or not (json.data is Dictionary):
		if report_errors:
			push_error("StructureMaterials: bad JSON in %s line %d: %s; using built-in material defaults" % [path, json.get_error_line(), json.get_error_message()])
		return out
	for key: Variant in (json.data as Dictionary).keys():
		var entry: Variant = json.data[key]
		if not (entry is Dictionary):
			continue
		var kind: String = str(key)
		var merged: Dictionary = out.get(kind, BASE).duplicate()
		for field: Variant in entry.keys():
			var v: Variant = entry[field]
			if v is float or v is int:
				merged[str(field)] = float(v)
			elif report_errors:
				push_error("StructureMaterials: %s.%s in %s is not a number; keeping %s" % [kind, field, path, str(merged.get(str(field), "default"))])
		out[kind] = merged
	return out


## The material a drawn skin wears. Kinds with no entry in SURFACES (iron, bone, cloth, embers), and any surface
## whose image is not on disk, get the flat or plain material from get_material.
static func surface_material(kind: String) -> Material:
	if not _surfaces.has(kind):
		_surfaces[kind] = _build_surface(kind)
	return _surfaces[kind]


## [centre of the first board, pitch between boards, metres per tile] of the plank image in use.
static func boards() -> Array:
	return BOARDS.get(_first(WOODS).get_file(), [0.117, 0.111, 1.9])


static func surface_tile(kind: String) -> float:
	var s: Dictionary = SURFACES.get(kind, {})
	return float(s["tile"]) if s.has("tile") else metres_per_tile(kind)


static func _first(folders: Array) -> String:
	for folder: String in folders:
		var base: String = folder if folder.begins_with("res://") else TEX_ROOT + folder + "/" + folder
		if ResourceLoader.exists(base + "_diff" + SUFFIX):
			return base
	return ""


static func _build_surface(kind: String) -> Material:
	var s: Dictionary = SURFACES.get(kind, {})
	var main: String = _first(s.get("main", []))
	if kind == "ember":
		var coals := ShaderMaterial.new()
		coals.shader = preload("res://scripts/systems/structures/ember.gdshader")
		return coals
	if main.is_empty():
		return get_material("stone" if kind == "paving" else kind)
	var second: String = _first(s["dressed"])
	var m := ShaderMaterial.new()
	m.shader = load(SHADER) as Shader
	m.set_shader_parameter(&"albedo_tex", _tex(main + "_diff" + SUFFIX))
	m.set_shader_parameter(&"normal_tex", _tex(main + "_nor_gl" + SUFFIX))
	m.set_shader_parameter(&"ao_tex", _tex(main + "_ao" + SUFFIX))
	if not second.is_empty():
		m.set_shader_parameter(&"dressed_albedo", _tex(second + "_diff" + SUFFIX))
		m.set_shader_parameter(&"dressed_normal", _tex(second + "_nor_gl" + SUFFIX))
	m.set_shader_parameter(&"noise_tex", _noise_texture())
	var t: Dictionary = tuning(kind)
	m.set_shader_parameter(&"tile", surface_tile(kind))
	m.set_shader_parameter(&"dressed_tile", float(boards()[2]) if s["dressed"] == WOODS else 1.7)
	m.set_shader_parameter(&"normal_strength", float(s.get("normal", 1.0)) * float(t.get("normal_scale", 1.0)))
	m.set_shader_parameter(&"tint", s["tint"])
	m.set_shader_parameter(&"dressed_tint", s["dressed_tint"])
	m.set_shader_parameter(&"rough", 0.92 * float(t.get("roughness", 1.0)))
	for key: String in ["saturation", "dressed_saturation", "moss", "damp", "streaks", "wear", "macro"]:
		if s.has(key):
			m.set_shader_parameter(StringName(key), float(s[key]))
	return m


## One small tiling noise shared by every surface: patches, ragged damp lines, moss and streaks all read it at
## different scales. Seeded, so the same wall is stained the same way in every run.
static func _noise_texture() -> ImageTexture:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.035
		n.fractal_octaves = 4
		var image: Image = n.get_seamless_image(256, 256)
		image.generate_mipmaps()
		_noise = ImageTexture.create_from_image(image)
	return _noise


static func _build(kind: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t: Dictionary = tuning(kind)
	m.albedo_color = FALLBACKS.get(kind, Color(0.5, 0.5, 0.5))
	m.roughness = float(t.get("roughness", 1.0))
	m.metallic = 0.0
	m.metallic_specular = 0.2
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if kind == "bronze":
		m.metallic = 0.85
		m.roughness = 0.45
		m.metallic_specular = 0.6
		return m
	if kind == "iron":
		# Forged and left out in the rain: the scan's scale and pits under a dark skin, rust in what it leaves bare.
		var plate: String = TEX_ROOT + "rusty_metal_04/rusty_metal_04"
		m.albedo_texture = _tex(plate + "_diff" + SUFFIX)
		m.albedo_color = Color(0.46, 0.48, 0.52) if m.albedo_texture != null else m.albedo_color
		m.normal_texture = _tex(plate + "_nor_gl" + SUFFIX)
		m.normal_enabled = m.normal_texture != null
		m.normal_scale = 1.2
		m.roughness_texture = _tex(plate + "_rough" + SUFFIX)
		m.metallic = 0.45
		m.roughness = 0.9 if m.roughness_texture != null else 0.55
		m.metallic_specular = 0.45
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.1
		return m
	# Coals in a brazier, in a hearth, in a lantern cage. Emission over the glow threshold in
	# scenes/environment/sky.tscn (1.2) so the bed of a fire blooms a little at night; it gives off no real
	# light, which is FireLight's job, so a coal bed costs nothing but its own pixels.
	if kind == "ember":
		# Dark crust with the heat showing through its cracks: one flat glow read as a lit plastic block.
		m.albedo_color = Color(0.055, 0.045, 0.04)
		m.emission_enabled = true
		m.emission = Color.BLACK
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		m.emission_texture = _coal_glow()
		m.emission_energy_multiplier = 4.5
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.6
		m.roughness = 0.95
		return m
	if kind == "char":
		# Burnt wood keeps its bark: the same relief as a live trunk, nearly black, with a dull ashen sheen.
		var bark: String = TEX_ROOT + "pine_bark/pine_bark"
		m.albedo_texture = _tex(bark + "_diff_1k.jpg")
		m.albedo_color = Color(0.34, 0.32, 0.32) if m.albedo_texture != null else m.albedo_color
		m.normal_texture = _tex(bark + "_nor_gl_1k.jpg")
		m.normal_enabled = m.normal_texture != null
		m.normal_scale = 1.6
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.3
		m.roughness = 0.82
		return m
	if kind == "soil":
		# Dug ground: the vale's own mud, darker.
		var mud: String = "res://assets/textures/vale/brown_mud_03/brown_mud_03"
		m.albedo_texture = _tex(mud + "_diff" + SUFFIX)
		m.albedo_color = Color(0.55, 0.50, 0.46) if m.albedo_texture != null else m.albedo_color
		m.normal_texture = _tex(mud + "_nor_gl" + SUFFIX)
		m.normal_enabled = m.normal_texture != null
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.8
		return m
	if not FOLDERS.has(kind):
		return m
	var folder: String = str(FOLDERS[kind])
	var base: String = TEX_ROOT + folder + "/" + folder
	var diff: Texture2D = _tex(base + "_diff" + SUFFIX)
	if diff != null:
		m.albedo_texture = diff
		m.albedo_color = Color.WHITE
	var nor: Texture2D = _tex(base + "_nor_gl" + SUFFIX)
	if nor != null:
		m.normal_enabled = true
		m.normal_texture = nor
		m.normal_scale = float(t.get("normal_scale", 0.8))
	var rough: Texture2D = _tex(base + "_rough" + SUFFIX)
	if rough != null:
		m.roughness_texture = rough
	var ao: Texture2D = _tex(base + "_ao" + SUFFIX)
	if ao != null:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_light_affect = float(t.get("ao_light_affect", 0.3))
	return m


static func _coal_glow() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.frequency = 0.035
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 18.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.16, 0.42, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.62, 0.2), Color(0.95, 0.27, 0.05), Color(0.2, 0.025, 0.0), Color(0.02, 0.0, 0.0)])
	var out := NoiseTexture2D.new()
	out.width = 256
	out.height = 256
	out.seamless = true
	out.generate_mipmaps = true
	out.noise = noise
	out.color_ramp = ramp
	return out


static func _tex(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
