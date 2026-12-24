class_name TerrainMaterial
extends RefCounted
## Builds and caches the one ShaderMaterial every terrain chunk shares. One shader instead of four
## materials because the four surfaces (grass, mud, gravel, rock) have to blend INSIDE a triangle by
## slope and height: with separate materials a vertex would have to belong to exactly one surface and
## every transition would be a hard edge along a mesh seam. The shader maps textures in world space, so
## a single material also serves every chunk and LOD without per-chunk UV bookkeeping. Thresholds come
## from data/areas/*.json "material"; albedo is left neutral because the day/night cycle grades colour.

const SHADER_PATH := "res://scripts/systems/terrain.gdshader"
const TEX_ROOT := "res://assets/textures/vale/"
const LAYERS := {
	"grass": "aerial_grass_rock", "mud": "brown_mud_03", "gravel": "brown_mud_rocks_01", "rock": "coast_land_rocks_01",
}
const MAPS := {"albedo": "diff", "normal": "nor_gl", "rough": "rough"}
const FALLBACK := {"albedo": Color(0.45, 0.45, 0.43), "normal": Color(0.5, 0.5, 1.0), "rough": Color(0.9, 0.9, 0.9)}
## Texels a side of the noise the shader samples; terrain.gdshader divides by the same number.
const NOISE_SIZE := 256
## The ground is the dearest surface there is and most of it is hidden behind grass and walls, so it is drawn after
## every other solid thing. Drawn first, as it was, the hidden part was shaded too: 6 ms of a 24 ms frame at 1080p.
const DRAW_ORDER := 1
## Matches the array in terrain.gdshader.
const MAX_ROAD_SEGMENTS := 8
## Matches the biome arrays in terrain.gdshader (W-GATES).
const MAX_BIOMES := 6
## W21-E defaults, baked here so an area file that says nothing about them still gets unbroken tiles and a
## mottled field. Scales are metres. Keys of the same name in the area's "material" block override them.
## tile_break_metres: size of one rotation region of the planar textures. A few tiles, not one (every tile
## would flip and the blend zone would cover everything) and not thirty (the stripes return inside a region).
const TILE_BREAK_METRES := 9.0
## macro_metres: the slow brightness mottle; the shader adds a second octave at 0.27x of it.
const MACRO_METRES := 61.0
## macro_variation: +- fraction of albedo the mottle may move. Clamped to [0, MACRO_VARIATION_MAX].
const MACRO_VARIATION := 0.12
const MACRO_VARIATION_MAX := 0.5
## tint_metres: size of a dry or lush patch of grass.
const TINT_METRES := 31.0
## grass_tint_dry / grass_tint_lush: multipliers swung between by the tint noise, both near luminance 1 so
## they move hue (warm and yellow against cool and green), not brightness, which is the macro's job.
const GRASS_TINT_DRY := Vector3(1.08, 0.99, 0.84)
const GRASS_TINT_LUSH := Vector3(0.92, 1.02, 1.06)

static var _cached: ShaderMaterial
static var _missing: int = 0


static func get_material(settings: Dictionary, water_level: float) -> ShaderMaterial:
	if _cached != null:
		return _cached
	var shader: Shader = load(SHADER_PATH) as Shader
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = DRAW_ORDER
	for layer: String in LAYERS:
		for map: String in MAPS:
			material.set_shader_parameter("%s_%s" % [layer, map], _texture(LAYERS[layer], MAPS[map], map))
	material.set_shader_parameter("noise_tex", noise_texture())
	var tile: float = maxf(0.01, float(settings.get("uv_metres_per_tile", 2.0)))
	material.set_shader_parameter("uv_scale", 1.0 / tile)
	material.set_shader_parameter("grass_slope_deg", float(settings.get("grass_slope_deg", 20.0)))
	material.set_shader_parameter("gravel_slope_deg", float(settings.get("gravel_slope_deg", 28.0)))
	material.set_shader_parameter("rock_slope_deg", float(settings.get("rock_slope_deg", 36.0)))
	material.set_shader_parameter("mud_height", water_level + float(settings.get("mud_height", 1.5)))
	material.set_shader_parameter("mud_blend", maxf(0.01, float(settings.get("mud_blend", 2.0))))
	material.set_shader_parameter("normal_strength", float(settings.get("normal_strength", 0.8)))
	material.set_shader_parameter("grass_tint", _colour(settings.get("grass_tint", null)))
	_set_variation(material, settings)
	_set_road(material, settings)
	_set_biomes(material, settings)
	_cached = material
	return material


## Paths worn by feet, from footpaths.gd; without any the shader leaves the ground as it is.
static func set_paths(material: ShaderMaterial, paths: RefCounted) -> void:
	if material == null or paths == null:
		return
	material.set_shader_parameter("trod_map", paths.call(&"texture"))
	material.set_shader_parameter("trod_size", float(paths.get("size")))


## The white noise the shader's vnoise() reads: NOISE_SIZE texels a side, one a lattice point, wrapping. Half
## floats, because eight bits show as terraces once a slope is taken of them (gully()).
static func noise_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717
	var values := PackedFloat32Array()
	values.resize(NOISE_SIZE * NOISE_SIZE)
	for i: int in values.size():
		values[i] = rng.randf()
	var image: Image = Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_RF, values.to_byte_array())
	image.convert(Image.FORMAT_RH)
	return ImageTexture.create_from_image(image)


## W21-E anti-tiling and colour variation. Every value has a baked default (the constants above), so the
## area file needs no new key; a zero or negative tile_break_metres is allowed and turns the breaking off.
static func _set_variation(material: ShaderMaterial, settings: Dictionary) -> void:
	material.set_shader_parameter("tile_break_metres", maxf(0.0, float(settings.get("tile_break_metres", TILE_BREAK_METRES))))
	material.set_shader_parameter("macro_metres", maxf(1.0, float(settings.get("macro_metres", MACRO_METRES))))
	material.set_shader_parameter("macro_variation", clampf(float(settings.get("macro_variation", MACRO_VARIATION)), 0.0, MACRO_VARIATION_MAX))
	material.set_shader_parameter("tint_metres", maxf(1.0, float(settings.get("tint_metres", TINT_METRES))))
	material.set_shader_parameter("grass_tint_dry", _colour(settings.get("grass_tint_dry", null), GRASS_TINT_DRY))
	material.set_shader_parameter("grass_tint_lush", _colour(settings.get("grass_tint_lush", null), GRASS_TINT_LUSH))


## The worn track, from the same valley polyline the grass zones and the placement rules already use, so
## there is one road in the world and not two that drift apart. `road` in the area file's material block
## gives its half width and feather; MAX_ROAD_SEGMENTS is the shader array's size.
static func _set_road(material: ShaderMaterial, settings: Dictionary) -> void:
	var road: Dictionary = settings.get("road", {}) if settings.get("road", {}) is Dictionary else {}
	var points: Array = road.get("waypoints", [])
	var segments: Array[Plane] = []
	for i: int in range(points.size() - 1):
		if segments.size() >= MAX_ROAD_SEGMENTS:
			break
		var a: Array = points[i]
		var b: Array = points[i + 1]
		if a.size() < 2 or b.size() < 2:
			continue
		segments.append(Plane(float(a[0]), float(a[1]), float(b[0]), float(b[1])))
	while segments.size() < MAX_ROAD_SEGMENTS:
		segments.append(Plane(0.0, 0.0, 0.0, 0.0))
	material.set_shader_parameter("road_segments", segments)
	material.set_shader_parameter("road_count", mini(maxi(points.size() - 1, 0), MAX_ROAD_SEGMENTS))
	material.set_shader_parameter("road_half", maxf(0.0, float(road.get("half_width", 2.5))))
	material.set_shader_parameter("road_feather", maxf(0.01, float(road.get("feather", 4.0))))


## W-GATES: ground with a look of its own, as circles. `biomes` in the area file's material block is a list of
## {name, centre [x, z], radius, feather, tint [r, g, b], strength, rock_tint [r, g, b], ember, snow, wet};
## the first MAX_BIOMES are sent to the shader, and an area with none looks exactly as it did. `grass` in a
## row is not the shader's: the level reads it to let grass grow outside the ridge (see biomes()).
static func _set_biomes(material: ShaderMaterial, settings: Dictionary) -> void:
	var circles: Array[Plane] = []
	var tints: Array[Plane] = []
	var rocks: Array[Plane] = []
	var fx: Array[Plane] = []
	for row: Dictionary in biomes(settings):
		if circles.size() >= MAX_BIOMES:
			break
		var centre: Array = row.get("centre", [0.0, 0.0])
		var radius: float = maxf(0.0, float(row.get("radius", 0.0)))
		if centre.size() < 2 or radius <= 0.0:
			continue
		var tint: Vector3 = _colour(row.get("tint", null))
		var rock: Vector3 = _colour(row.get("rock_tint", null))
		circles.append(Plane(float(centre[0]), float(centre[1]), radius, clampf(float(row.get("feather", 20.0)), 0.01, radius)))
		tints.append(Plane(tint.x, tint.y, tint.z, clampf(float(row.get("strength", 0.8)), 0.0, 1.0)))
		rocks.append(Plane(rock.x, rock.y, rock.z, clampf(float(row.get("rock_grey", 0.0)), 0.0, 1.0)))
		fx.append(Plane(clampf(float(row.get("ember", 0.0)), 0.0, 1.0), clampf(float(row.get("snow", 0.0)), 0.0, 1.0),
				clampf(float(row.get("wet", 0.0)), 0.0, 1.0), 0.0))
	material.set_shader_parameter("biome_count", circles.size())
	for list: Array[Plane] in [circles, tints, rocks, fx]:
		while list.size() < MAX_BIOMES:
			list.append(Plane(0.0, 0.0, 0.0, 0.0))
	material.set_shader_parameter("biome_circle", circles)
	material.set_shader_parameter("biome_tint", tints)
	material.set_shader_parameter("biome_rock", rocks)
	material.set_shader_parameter("biome_fx", fx)


## The biome rows of an area's material block, junk dropped. Pure, so the level and the tests can ask too.
static func biomes(settings: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw: Variant = settings.get("biomes", [])
	if raw is Array:
		for row: Variant in raw:
			if row is Dictionary:
				out.append(row)
	return out


## [r, g, b] from the area file, `fallback` (white unless said otherwise) when absent, so an area that says
## nothing looks as it always did.
static func _colour(value: Variant, fallback: Vector3 = Vector3.ONE) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		var a: Array = value
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return fallback


static func clear_cache() -> void:
	_cached = null
	_missing = 0


## Number of texture files that were missing and replaced by flat colours in the cached material.
static func missing_textures() -> int:
	return _missing


# Textures carry a resolution suffix (…_2k.jpg); find whichever is imported rather than hard-coding one.
static func _texture(folder: String, suffix: String, map: String) -> Texture2D:
	var dir: String = TEX_ROOT + folder + "/"
	for res: String in ["2k", "1k", "4k"]:
		var path: String = "%s%s_%s_%s.jpg" % [dir, folder, suffix, res]
		if ResourceLoader.exists(path):
			var tex: Texture2D = load(path) as Texture2D
			if tex != null:
				return tex
	_missing += 1
	var image: Image = Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.fill(FALLBACK[map])
	return ImageTexture.create_from_image(image)
