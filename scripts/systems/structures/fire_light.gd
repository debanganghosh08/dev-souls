class_name FireLight
extends OmniLight3D
## The light and the flame of one lit fire: a brazier, a wall torch, a hearth, a pyre. Kit pieces describe
## their fires as data (a `lights` list on the piece dictionary, see StructureKitFire) and
## StructureKit.make_node/make_multi hands every entry to attach(), so a layout lights itself by naming a
## fire piece: nothing in a level or a site file has to know what a flame is.
##
## Three things decide the cost, because a valley full of fires is a valley full of lights:
##  - no shadows, ever: a shadow-casting omni costs several times a plain one, and a flame reads as a glow,
##  - nothing past `cull_distance` is visible at all, and the engine fades out what is nearly there,
##  - the camera, the hour and the darkness are read ONCE per frame for the whole world (statics keyed on
##    Engine.get_frames_drawn()), not once per fire.
##
##  - only the fires near the camera gutter on every frame; those further off do it every few frames, and those out of
##    sight look up now and then to see whether anybody is coming. The reach never moves: a light that changes its
##    range is paired afresh with everything it touches, and 390 of them did that sixty times a second.
##
## The flame is one upright card wearing flame.gdshader (moving noise, no texture: D-005 keeps binaries out of
## git), its scale driven by the same two beating sines as the light so flame and glow gutter together.

## Two slow sines beating against each other, as HearthSite does it, so the gutter never finds a rhythm.
const GUTTER_A_HZ := 1.9
const GUTTER_B_HZ := 0.37
## The card is larger than the 1 x 1 flame drawn on it, so a tongue can lean out or tear off above.
const CARD := Vector2(1.6, 1.4)
## Below this the flame quad is left out entirely: a light with no flame of its own, for a window glow.
const FLAME_MIN := 0.02
## Metres within which a fire is worked out every frame, and every third; frames between two looks beyond that, and
## for a fire nobody can see.
const NEAR := 14.0
const MIDDLE := 34.0
const FAR_FRAMES := 8
const UNSEEN_FRAMES := 15

@export var base_energy: float = 2.2
@export var base_range: float = 9.0
## How much of the energy the gutter swings: 0 steady, 0.9 nearly guttering out.
@export var flicker: float = 0.3
@export var cull_distance: float = 60.0
## Share of the energy a fire keeps at midday. A fire still reads in daylight, but it must not wash the
## ground out; at night it runs at the full energy, which is what the player needs it for.
@export var day_share: float = 0.5
## Flame height in metres. The quad is 0.8 as wide.
@export var flame_size: float = 0.5
## Fixed per fire, taken from where it stands, so two fires side by side never gutter in step.
@export var phase: float = 0.0

## Every fire in the scene joins this group, so the vale probe can count them without walking the tree.
const GROUP := &"fires"

## Fires near enough to be drawn. The vale probe prints it; nothing in the game reads it.
static var lit_count: int = 0

static var _frame: int = -1
static var _camera_at: Vector3 = Vector3.ZERO
static var _has_camera: bool = false
static var _darkness: float = 1.0
static var _flame_mesh: QuadMesh = null
static var _flame_material: ShaderMaterial = null

var _flame: MeshInstance3D = null
var _time: float = 0.0
var _behind: float = 0.0
var _skip: int = 0
var _counted: bool = false


## Builds one fire from a piece light spec and parents it. `placement` is the instance transform of the
## piece the fire belongs to (identity for a lone piece, the instance transform for one of a MultiMesh),
## and the spec `at` is local to that piece, exactly like the geometry around it.
static func attach(parent: Node3D, spec: Dictionary, placement: Transform3D = Transform3D.IDENTITY) -> FireLight:
	var light := FireLight.new()
	light.name = "Fire"
	light.base_energy = _f(spec, "energy", 2.2)
	light.base_range = maxf(0.5, _f(spec, "range", 9.0))
	light.flicker = clampf(_f(spec, "flicker", 0.3), 0.0, 0.9)
	light.flame_size = maxf(0.0, _f(spec, "flame", 0.5))
	light.day_share = clampf(_f(spec, "day", 0.5), 0.0, 1.0)
	light.cull_distance = maxf(4.0, _f(spec, "cull", 60.0))
	light.light_color = _colour(spec.get("color", null))
	light.transform = Transform3D(Basis.IDENTITY, placement * _vec(spec.get("at", null)))
	light.phase = fposmod(absf(light.position.x * 12.9898 + light.position.z * 78.233), TAU)
	parent.add_child(light)
	return light


## 1 in the dead of night, 0 with the sun overhead: the same arc from a 06:00 sunrise that DayNightCycle
## paints the sky by, steepened so the fires are already carrying the light at dusk, not at full dark.
static func darkness_at(hour: float) -> float:
	var elevation: float = fposmod(hour - DayNightCycle.SUNRISE_HOUR, DayNightCycle.HOURS_PER_DAY) \
			/ DayNightCycle.DAY_LENGTH_HOURS * 180.0
	if elevation <= 0.0 or elevation >= 180.0:
		return 1.0
	return clampf(1.0 - sin(deg_to_rad(elevation)) * 1.25, 0.0, 1.0)


## Drops the shared flame mesh and material, so the next fire builds them again.
static func clear_shared() -> void:
	_flame_mesh = null
	_flame_material = null


func _ready() -> void:
	add_to_group(GROUP)
	_skip = randi() % UNSEEN_FRAMES
	shadow_enabled = false
	light_bake_mode = Light3D.BAKE_DISABLED
	light_specular = 0.4
	omni_range = base_range
	omni_attenuation = 1.4
	light_energy = base_energy * _night_scale()
	# Two different distances, and the difference is the point of a beacon: `cull_distance` is how far away
	# the FLAME can still be seen (a watchfire reads from across the valley, which is what makes it worth
	# walking towards), while the light itself is faded out a little past where it actually reaches, so a
	# fire visible at 200 m costs the renderer two triangles rather than a live light.
	var reach: float = minf(cull_distance, base_range * 2.2)
	distance_fade_enabled = true
	distance_fade_begin = reach * 0.7
	distance_fade_length = reach * 0.3
	distance_fade_shadow = reach
	if flame_size > FLAME_MIN:
		_flame = MeshInstance3D.new()
		_flame.name = "Flame"
		_flame.mesh = flame_mesh()
		_flame.material_override = flame_material()
		_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame.visibility_range_end = cull_distance
		_flame.visibility_range_end_margin = cull_distance * 0.15
		_flame.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(_flame)
		_shape_flame(1.0)


func _process(delta: float) -> void:
	_behind += delta
	_skip -= 1
	if _skip > 0:
		return
	_time += _behind
	_behind = 0.0
	_refresh_world()
	var away: float = global_position.distance_to(_camera_at) if _has_camera else 0.0
	if away > cull_distance:
		_skip = UNSEEN_FRAMES
		visible = false
		_count(false)
		return
	_skip = 1 if away < NEAR else (3 if away < MIDDLE else FAR_FRAMES)
	visible = true
	_count(true)
	var gutter: float = 1.0 + flicker * (0.62 * sin(TAU * GUTTER_A_HZ * _time + phase)
			+ 0.38 * sin(TAU * GUTTER_B_HZ * _time + phase * 1.7))
	if away < distance_fade_begin + distance_fade_length:
		light_energy = maxf(0.0, base_energy * _night_scale() * gutter)
	if _flame != null:
		_shape_flame(gutter)


func _exit_tree() -> void:
	_count(false)


func _count(lit: bool) -> void:
	if lit != _counted:
		_counted = lit
		lit_count += 1 if lit else -1


## The flame on the card is 1 x 1 with its centre at the origin, so scaling the basis and lifting the origin by half a
## height together is what makes the flame grow from its base instead of from its middle.
func _shape_flame(gutter: float) -> void:
	var h: float = flame_size * clampf(0.82 + 0.18 * gutter, 0.5, 1.4)
	var w: float = flame_size * 0.8 * clampf(1.06 - 0.1 * gutter, 0.5, 1.4)
	var lean: float = 0.03 * flame_size * sin(TAU * GUTTER_B_HZ * 1.3 * _time + phase)
	_flame.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(w, h, 1.0)), Vector3(lean, h * 0.5, 0.0))


func _night_scale() -> float:
	return lerpf(day_share, 1.0, _darkness)


## Once per drawn frame for every fire in the world: whichever fire processes first does the work and the
## rest read the statics. With no Game (the test runner has no autoloads) it counts as night, which is the
## case the fires exist for.
func _refresh_world() -> void:
	# Process frames, not drawn frames: a headless run draws nothing, and get_frames_drawn() stays put there.
	var frame: int = Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	_has_camera = camera != null
	if _has_camera:
		_camera_at = camera.global_position
	var game: Node = get_node_or_null(^"/root/Game")
	_darkness = darkness_at(float(game.time_of_day)) if game != null else 1.0


static func flame_mesh() -> QuadMesh:
	if _flame_mesh == null:
		_flame_mesh = QuadMesh.new()
		_flame_mesh.size = CARD
		_flame_mesh.center_offset = Vector3(0.0, (CARD.y - 1.0) * 0.5, 0.0)
	return _flame_mesh


## The moving flame every fire wears (flame.gdshader): it faces the player but stays upright, and tells one
## fire from the next by where it stands.
static func flame_material() -> ShaderMaterial:
	if _flame_material == null:
		_flame_material = ShaderMaterial.new()
		_flame_material.shader = preload("res://scripts/systems/structures/flame.gdshader")
	return _flame_material


static func _colour(value: Variant) -> Color:
	if value is Array and (value as Array).size() >= 3:
		var a: Array = value
		return Color(float(a[0]), float(a[1]), float(a[2]))
	if value is String:
		return Color(str(value))
	return Color(1.0, 0.63, 0.31)


static func _vec(value: Variant) -> Vector3:
	if value is Array and (value as Array).size() >= 3:
		var a: Array = value
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


static func _f(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key, fallback)
	return float(v) if v is float or v is int else fallback
