class_name TorchFlame
extends RefCounted
## The carried torch's light settings and its fuel (S1-N). Pure state: no nodes of its own, so tests build
## it from a dictionary. PlayerWeapons owns the OmniLight3D and asks this what it should be doing.
##
## Everything comes from the `light` block of the torch in data/items.json, so the owner can change his
## mind without a code change:
##   energy, range, color, flicker   the light itself
##   shadows                         false: a carried light in a forest is the expensive kind of shadow
##   flame                           height in metres of the flame drawn on the head (0 for none)
##   burn_seconds                    0 = never burns out (a tool). Above 0 the torch is a resource: it
##                                   burns for that many seconds of being held, gutters over the last
##                                   `gutter_share` of them and goes out. The item is never lost.
##   relight_radius                  a burnt or part-burnt torch is made new by standing this close to
##                                   any lit fire in the world (FireLight.GROUP).
## Fuel is not written to the save file: a loaded game starts with a full torch.

const KEY := "light"
## How often a torch that is not full looks for a fire to take a light from.
const FIRE_CHECK_SECONDS := 0.5
## A guttering torch never drops below this share of its light until it is actually out.
const GUTTER_FLOOR := 0.25
const FLAME_WIDTH := 0.8

var energy: float = 2.2
var reach: float = 9.0
var colour: Color = Color(1.0, 0.72, 0.42)
var flicker: float = 0.12
var shadows: bool = false
var flame_size: float = 0.22
var burn_seconds: float = 0.0
var gutter_share: float = 0.15
var relight_radius: float = 3.5
## Share of the fuel left, 1 full to 0 out. Stays at 1 for ever when burn_seconds is 0.
var fuel: float = 1.0

var _since_check: float = 0.0


## `spec` is the item's `light` block; anything it leaves out keeps the value already on `base`.
static func from_spec(spec: Dictionary, base: TorchFlame = null) -> TorchFlame:
	var out: TorchFlame = base if base != null else TorchFlame.new()
	out.energy = maxf(0.0, _f(spec, "energy", out.energy))
	out.reach = maxf(0.5, _f(spec, "range", out.reach))
	out.flicker = clampf(_f(spec, "flicker", out.flicker), 0.0, 0.5)
	out.flame_size = maxf(0.0, _f(spec, "flame", out.flame_size))
	out.burn_seconds = maxf(0.0, _f(spec, "burn_seconds", out.burn_seconds))
	out.gutter_share = clampf(_f(spec, "gutter_share", out.gutter_share), 0.0, 1.0)
	out.relight_radius = maxf(0.0, _f(spec, "relight_radius", out.relight_radius))
	if spec.get("shadows", null) is bool:
		out.shadows = spec["shadows"]
	var raw: Variant = spec.get("color", null)
	if raw is Array and (raw as Array).size() >= 3:
		out.colour = Color(float(raw[0]), float(raw[1]), float(raw[2]))
	elif raw is String and Color.html_is_valid(raw):
		out.colour = Color.html(raw)
	return out


## The `light` block of an item, from anything with Inventory's definition(). Fakes without it give {}.
static func spec_of(inventory: Node, id: StringName) -> Dictionary:
	if inventory == null or not inventory.has_method(&"definition"):
		return {}
	var definition: Variant = inventory.call(&"definition", id)
	if definition is Dictionary and (definition as Dictionary).get(KEY, null) is Dictionary:
		return definition[KEY]
	return {}


func burns() -> bool:
	return burn_seconds > 0.0


func is_lit() -> bool:
	return not burns() or fuel > 0.0


## Spends `delta` seconds of fuel. Does nothing for a torch that never burns out.
func burn(delta: float) -> void:
	if burns() and fuel > 0.0:
		fuel = maxf(0.0, fuel - maxf(delta, 0.0) / burn_seconds)


func refill() -> void:
	fuel = 1.0


## 1 while there is fuel to spare, falling to GUTTER_FLOOR across the last `gutter_share`, 0 once out.
func brightness() -> float:
	if not is_lit():
		return 0.0
	if not burns() or gutter_share <= 0.0 or fuel >= gutter_share:
		return 1.0
	return lerpf(GUTTER_FLOOR, 1.0, fuel / gutter_share)


## True about twice a second while the torch could use a light, so the caller only then pays for a
## walk of the fires group. A full torch, or one that never burns, never asks.
func wants_fire(delta: float) -> bool:
	if not burns() or fuel >= 1.0:
		return false
	_since_check += delta
	if _since_check < FIRE_CHECK_SECONDS:
		return false
	_since_check = 0.0
	return true


## Refills from the first burning fire within relight_radius of `at`. Returns whether one was found.
func relight_from(at: Vector3, fires: Array) -> bool:
	for fire: Variant in fires:
		var light: Light3D = fire as Light3D
		if light == null or light.light_energy <= 0.0:
			continue
		var where: Vector3 = light.global_position if light.is_inside_tree() else light.position
		if where.distance_to(at) <= relight_radius:
			refill()
			return true
	return false


## The flame drawn on the torch head: the same quad and painted texture every fire in the valley wears.
func build_flame() -> MeshInstance3D:
	if flame_size <= FireLight.FLAME_MIN:
		return null
	var flame := MeshInstance3D.new()
	flame.name = "Flame"
	flame.mesh = FireLight.flame_mesh()
	flame.material_override = FireLight.flame_material()
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape_flame(flame, 0.0)
	return flame


## Scales the quad from its base, as FireLight does. `gutter` is the flicker in [-1, 1].
func shape_flame(flame: MeshInstance3D, gutter: float) -> void:
	var h: float = flame_size * brightness() * (1.0 + flicker * gutter)
	flame.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(maxf(h * FLAME_WIDTH, 0.001), maxf(h, 0.001), 1.0)),
			Vector3(0.0, h * 0.5, 0.0))


static func _f(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if v is float or v is int else fallback
