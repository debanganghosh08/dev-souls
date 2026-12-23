extends RefCounted
## Materials for dressing meshes (G-SCATTER). Two jobs:
## - a surface whose base colour texture has a sibling `<name>_alpha_<res>.png` gets the plant-card shader
##   (scripts/systems/dressing_foliage.gdshader) with that cut-out wired in;
## - a set's `rock` {tint [r, g, b], saturation, moss, moss_color} draws an opaque surface through
##   scripts/systems/dressing_rock.gdshader: the warm desert scans are greyed toward this valley and their
##   upward faces take the colour of the ground they stand in.
## A one-surface mesh is left alone and the material comes back as an OVERRIDE for the MultiMeshInstance3D,
## so two sets can colour one mesh differently and nothing is copied. A mesh of several surfaces (a tree:
## bark and leaves) cannot be overridden per surface on a multimesh, so its card surfaces are swapped on
## the loaded mesh itself -- in memory only, the same swap every time, and only dressing loads these scans.

const FOLIAGE_SHADER := "res://scripts/systems/dressing_foliage.gdshader"
const ROCK_SHADER := "res://scripts/systems/dressing_rock.gdshader"

static var _cache: Dictionary = {}


## The path of the alpha map beside a base colour texture, or "" when there is none.
static func alpha_path(albedo_path: String) -> String:
	if not "_diff_" in albedo_path:
		return ""
	var path: String = albedo_path.get_basename().replace("_diff_", "_alpha_") + ".png"
	return path if ResourceLoader.exists(path) else ""


## The material a multimesh of `mesh` must be overridden with, or null when it draws right as it is.
static func prepare(mesh: Mesh, rock: Dictionary = {}) -> Material:
	var single: bool = mesh.get_surface_count() == 1
	for surface: int in mesh.get_surface_count():
		var base: BaseMaterial3D = mesh.surface_get_material(surface) as BaseMaterial3D
		if base == null:
			continue
		var alpha: String = alpha_path(base.albedo_texture.resource_path) if base.albedo_texture != null else ""
		if alpha != "":
			if single:
				return _foliage(base, alpha)
			mesh.surface_set_material(surface, _foliage(base, alpha))
		elif single and not rock.is_empty():
			return _rock(base, rock)
	return null


static func _foliage(base: BaseMaterial3D, alpha: String) -> Material:
	var key: String = "foliage::" + alpha
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(FOLIAGE_SHADER) as Shader
		m.set_shader_parameter(&"albedo_tex", base.albedo_texture)
		m.set_shader_parameter(&"alpha_tex", load(alpha))
		if base.normal_texture != null:
			m.set_shader_parameter(&"normal_tex", base.normal_texture)
		var arm: Texture2D = base.roughness_texture if base.roughness_texture != null else base.ao_texture
		if arm != null:
			m.set_shader_parameter(&"arm_tex", arm)
		_cache[key] = m
	return _cache[key]


static func _rock(base: BaseMaterial3D, rock: Dictionary) -> Material:
	var key: String = "rock::%s::%s" % [base.albedo_texture.resource_path if base.albedo_texture != null else str(base.get_instance_id()), rock]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(ROCK_SHADER) as Shader
		m.set_shader_parameter(&"albedo_tex", base.albedo_texture)
		if base.normal_texture != null:
			m.set_shader_parameter(&"normal_tex", base.normal_texture)
		var orm: Texture2D = base.roughness_texture if base.roughness_texture != null else base.ao_texture
		if orm != null:
			m.set_shader_parameter(&"orm_tex", orm)
		m.set_shader_parameter(&"ao_amount", 1.0 if base.ao_enabled else 0.0)
		m.set_shader_parameter(&"tint", _colour(rock.get("tint", null), Color.WHITE))
		m.set_shader_parameter(&"saturation", float(rock.get("saturation", 1.0)))
		m.set_shader_parameter(&"moss", float(rock.get("moss", 0.0)))
		m.set_shader_parameter(&"moss_color", _colour(rock.get("moss_color", null), Color(0.33, 0.35, 0.17)))
		_cache[key] = m
	return _cache[key]


static func _colour(v: Variant, fallback: Color) -> Color:
	if v is Array and (v as Array).size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]))
	return fallback
