class_name Water
extends Node3D
## Rivers, standing water and the sea (W14, W22). There was no water anywhere in this game until W14 -- the
## Mirror Pond is a hole in the ground with a name. This builds a surface from a polyline: a ribbon of quads
## at a fixed height, wearing a shader that moves; a disc for a pool; and for `kind:"sea"` one plane at
## `level` that follows the player, because the sea is everywhere below sea level and a mesh the size of the
## world is not.
##
## W22-D: the rule under the scenery changed. Until now a kill volume reached from WADE_DEPTH under every
## surface to the bed, and anything of the player in it took 90 damage a second: knee-deep water killed in
## 1.6 s, which was the owner's rule for a river you were not allowed to cross. A sea between islands cannot
## work that way, so the volumes are gone and the water answers one question instead -- `surface_level_at`,
## the height of the highest water over a point, or -INF where there is none. The player measures its own
## depth from that and PlayerSwim turns the depth into walk, wade, swim or drowning (docs/PLAN_W22.md
## section 3). Nothing here hurts anyone any more.
##
## Shapes come from data (data/areas/*.json "waters"), so a new river is a row in a file and the channel it
## runs in is a cut in the same file. Nothing here knows where any particular river is.
##
## A water is {name, points: [[x, z, level], ...], half_width, spread, depth} (W21). `half_width` is the
## channel: the part dug to full depth, the width the map draws. `spread` is how much further the SHEET runs
## out on either side, into the bank, the way the Mirror Pond's disc runs under its shore. The bank is a
## long slope, so the ground meets the surface somewhere out in it; a sheet only as wide as the channel left
## ten to twenty metres of bare bed between its edge and the real waterline, and the owner filmed "the water
## is not rendering". A reach that shares its points with a longer water (the Wide Water) is folded into it,
## so the river is one sheet with a width at every point, and two sheets never fight over the same pixels.

const WATER_LAYER := 8
const GROUP := &"water"
const PLAYER_GROUP := &"player"
## The depth bands of docs/PLAN_W22.md section 3, metres of water over the feet. PlayerSwim holds the same
## two numbers; placement filters may read either. Below WADE_DEPTH the water is scenery you walk through.
const WADE_DEPTH := 0.5
const SWIM_DEPTH := 1.4
## Metres under the ground at which a body is in a room below it and no longer in the water on top of it.
const BURIED := 1.5
## Two points closer than this are the same point, which is how a reach is known to belong to a river.
const SAME_POINT := 1.0
## Side of the plane the sea is drawn with. It follows the player, so it only has to reach the horizon.
## The far ground (Terrain) shows the other islands from any shore, so the sea has to lie under them too.
const SEA_PLANE_SIZE := 4000.0
## Frames between looks for a player to follow when none is known yet.
const TRACK_RETRY_FRAMES := 30

## Metres between the points the ribbon is built from. Smaller follows a bend more closely and costs more.
@export var segment: float = 6.0
## Built by the level, which knows the area file; empty means this node does nothing.
@export var auto_build: bool = false
@export_file("*.json") var area_path: String = "res://data/areas/vale.json"

var _surfaces: int = 0
var _bodies: Array[Body] = []
var _sea: MeshInstance3D = null
var _sea_level: float = -INF
## The ground the sea lies on (S0-W2). The sea is only where the land is below it; see Body.surface_at.
var _ground: Heightfield = null
var _tracked: Node3D = null
var _track_wait: int = 0
var _material: Material = null
## The sea's own material (S0-W3): the same shader as every other water, plus the dry disc it is cut by.
var _sea_material: ShaderMaterial = null


## One body of water as the depth query sees it: where it is and how high its surface stands. Built once
## per entry, read every physics frame by the player and the boat, so it is typed fields, not a Dictionary.
class Body extends RefCounted:
	var name: String = ""
	## "river" (a ribbon), "pool" (a disc) or "sea" (everywhere).
	var kind: String = "river"
	var points: PackedVector2Array = PackedVector2Array()
	## Surface height at each authored point (the entry's level where a point carries none).
	var levels: PackedFloat32Array = PackedFloat32Array()
	## Sheet half width at each authored point.
	var halves: PackedFloat32Array = PackedFloat32Array()
	var level: float = 0.0
	var radius: float = 0.0
	## A pool's dry circles (W-GATES), each (x, z, radius): ground that stands up through the pool, with
	## rooms dug under it. The sheet has no surface there and the depth query answers "no water".
	var dry: PackedVector3Array = PackedVector3Array()
	var drains_with: String = ""
	var active: bool = true
	## A sea's ground (S0-W2); null when nobody has said what the sea lies on, and then it is everywhere.
	var ground: Heightfield = null

	## The surface height over (x, z), or -INF when this body is not there (or has been drained).
	func surface_at(x: float, z: float) -> float:
		if not active:
			return -INF
		if kind == "sea":
			# The sea is only where the land is below it (S0-W2). It used to answer `level` at every
			# (x, z), which put 4.4 m of water in the Hearth chamber: the chamber is dug under the Mirror
			# Pond, whose floor stands above the sea, and a room under dry land is a dry room. The same
			# rule keeps a cellar under an island's dome dry and a lagoon sunk below sea level wet,
			# with no coast radius to keep in step with the islands.
			return level if ground == null or ground.height_at(x, z) < level else -INF
		if kind == "pool":
			for hole: Vector3 in dry:
				if Vector2(x - hole.x, z - hole.y).length_squared() <= hole.z * hole.z:
					return -INF
			return level if points.size() > 0 and Vector2(x, z).distance_squared_to(points[0]) <= radius * radius else -INF
		var p := Vector2(x, z)
		var best: float = INF
		var out: float = -INF
		for i: int in range(points.size() - 1):
			var a: Vector2 = points[i]
			var ab: Vector2 = points[i + 1] - a
			var span: float = ab.length_squared()
			var f: float = 0.0 if span < 0.000001 else clampf((p - a).dot(ab) / span, 0.0, 1.0)
			var d: float = p.distance_squared_to(a + ab * f)
			if d < best:
				best = d
				var half: float = lerpf(halves[i], halves[i + 1], f) if i + 1 < halves.size() else 0.0
				out = lerpf(levels[i], levels[i + 1], f) if d <= half * half and i + 1 < levels.size() else -INF
		return out


func _ready() -> void:
	add_to_group(GROUP)
	if auto_build:
		build_area(area_path)


## The one Water in the tree, or null. The player and the boat look it up this way instead of being handed
## it, so a level needs no wiring and a test can hand in its own with `set_water`.
static func find(from: Node) -> Water:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().get_first_node_in_group(GROUP) as Water


## The "waters" list of an area file, or nothing when it names none.
static func waters_of(path: String) -> Array:
	if path == "" or not FileAccess.file_exists(path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return []
	var waters: Variant = (data as Dictionary).get("waters", [])
	return waters if waters is Array else []


## Everything an area file says about its water: the `waters` list, and the ground itself, which is what
## bounds the sea. The level builds through here (`auto_build`), so in the game a sea always knows its
## ground; the heightfield is made from the same file the terrain reads, so they are the same numbers.
func build_area(path: String) -> void:
	_ground = null
	if path != "" and FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			_ground = Heightfield.from_dict(data as Dictionary)
	rebuild(waters_of(path))


## The ground the sea lies on, for a caller that already has the heightfield. Null puts the sea
## everywhere again, which is only right where there is no land at all (a test of the pure rule).
func set_ground(ground: Heightfield) -> void:
	_ground = ground
	for body: Body in _bodies:
		if body.kind == "sea":
			body.ground = ground
	_cut_dry_disc()


## Radius of the disc about the origin the sea plane is not drawn in (S0-W3): the heightfield's own line
## between the Vale and the sea's business, `coast_from` less the ridge's wobble (526 m in the Vale), inside
## which the sea layer never touches the ground. 0 when there is no ground or it has no sea: no disc.
static func dry_radius_of(ground: Heightfield) -> float:
	if ground == null or not ground.has_sea():
		return 0.0
	var ridge: Variant = ground.config().get("ridge", {})
	var wobble: float = absf(float((ridge as Dictionary).get("wobble", 0.0))) if ridge is Dictionary else 0.0
	return maxf(0.0, ground.coast_from() - wobble)


func dry_radius() -> float:
	return dry_radius_of(_ground)


## One mesh and one query body per water, reaches folded into the water that owns their points; everything
## is rebuilt from scratch, so calling this twice is safe.
##
## WARNING, for whoever builds the next level: this takes the waters and nothing else, so a sea built by a
## bare `rebuild([...])` on a Water that was never told its ground is a sea EVERYWHERE -- under dry land
## too, in every cellar and stair dug below its level, and drawn across them. That is what put 4.4 m of
## water in the Hearth chamber (S0-W). There are two ways not to do it: `build_area(path)`, which reads the
## ground from the same area file (what `auto_build` does, so a level that sets `auto_build` is safe), or
## `set_ground(heightfield)` before or after this call. Only a test of the pure rule should do neither.
func rebuild(waters: Array) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_surfaces = 0
	_bodies.clear()
	_sea = null
	_sea_level = -INF
	_sea_material = null
	for entry: Dictionary in fold_reaches(waters):
		_build_one(entry)
	set_physics_process(_sea != null)


## Empties every pool that was waiting on this flag: the surface goes and so does the water the depth
## query reports there. The Mirror Pond is the one that matters -- the player drains it to reach the
## Hearth, and water still lying over the stair afterwards would be a lie.
func drain(flag: StringName) -> int:
	var emptied: int = 0
	for child: Node in get_children():
		if str(child.get_meta(&"drains_with", "")) != String(flag):
			continue
		if child is Node3D:
			(child as Node3D).visible = false
		emptied += 1
	for body: Body in _bodies:
		if body.drains_with == String(flag):
			body.active = false
	return emptied


## The highest water surface over (x, z), or -INF when nothing wet is there. Where a river runs over the
## sea the river wins, so a channel keeps its own level down to the coast. The sea is not there at all
## where the ground stands at or above it, however deep under that ground the asker is.
func surface_level_at(x: float, z: float) -> float:
	var out: float = -INF
	for body: Body in _bodies:
		# A sea under a higher surface cannot win, so its ground is not looked up (once a frame, per caller).
		if body.kind == "sea" and out >= body.level:
			continue
		out = maxf(out, body.surface_at(x, z))
	return out


## The same for somebody standing at height `y`: who is well under the ground is in a cellar or a catacomb,
## and the marsh, the pond or the river lying on top of that ground is over the ceiling, not over them.
func surface_over(x: float, y: float, z: float) -> float:
	var surface: float = surface_level_at(x, z)
	if surface > y and _ground != null and y < _ground.height_at(x, z) - BURIED:
		return -INF
	return surface


## Metres of water over a point at height `y` (the player's feet, a boat's keel); -INF when there is no
## water here at all, negative when the point stands above the surface.
func depth_at(x: float, y: float, z: float) -> float:
	var surface: float = surface_over(x, y, z)
	return -INF if surface == -INF else surface - y


func sea_level() -> float:
	return _sea_level


## Hand the sea a body to follow (the level's player). Found by group when not set.
func track(target: Node3D) -> void:
	_tracked = target


## `volumes` is the number of bodies of water the depth query knows: one per built entry, reaches folded.
func stats() -> Dictionary:
	return {"surfaces": _surfaces, "volumes": _bodies.size(), "sea": _sea != null}


func bodies() -> Array[Body]:
	return _bodies


static func points_of(entry: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for raw: Variant in entry.get("points", []):
		if raw is Array and (raw as Array).size() >= 2:
			out.append(Vector2(float((raw as Array)[0]), float((raw as Array)[1])))
	return out


## The level each point carries, NAN where it carries none.
static func levels_of(entry: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for raw: Variant in entry.get("points", []):
		if raw is Array and (raw as Array).size() >= 2:
			out.append(float((raw as Array)[2]) if (raw as Array).size() >= 3 else NAN)
	return out


## How far the sheet reaches from the line: the channel plus the spread over the bank.
static func sheet_half(entry: Dictionary) -> float:
	return maxf(0.5, float(entry.get("half_width", 8.0))) + maxf(0.0, float(entry.get("spread", 0.0)))


## Every water with its sheet half width at every point under "_halves" (and its points under "_points").
## A reach -- a water whose every point is a point of a longer one -- is folded into that water: its width
## wins at the points it shares and so does its depth, and it builds nothing of its own.
static func fold_reaches(waters: Array) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for raw: Variant in waters:
		if raw is Dictionary:
			var entry: Dictionary = (raw as Dictionary).duplicate()
			entry["_points"] = points_of(entry)
			var halves := PackedFloat32Array()
			halves.resize((entry["_points"] as PackedVector2Array).size())
			halves.fill(sheet_half(entry))
			entry["_halves"] = halves
			all.append(entry)
	var out: Array[Dictionary] = []
	for entry: Dictionary in all:
		var spine: Dictionary = _spine_of(entry, all)
		if spine.is_empty():
			out.append(entry)
			continue
		var spine_points: PackedVector2Array = spine["_points"]
		var halves: PackedFloat32Array = (spine["_halves"] as PackedFloat32Array).duplicate()
		for p: Vector2 in (entry["_points"] as PackedVector2Array):
			for i: int in spine_points.size():
				if p.distance_to(spine_points[i]) < SAME_POINT:
					halves[i] = maxf(halves[i], sheet_half(entry))
		spine["_halves"] = halves
		spine["depth"] = maxf(float(spine.get("depth", 6.0)), float(entry.get("depth", 6.0)))
	return out


## The longest other water that has every one of this one's points, or nothing.
static func _spine_of(entry: Dictionary, all: Array[Dictionary]) -> Dictionary:
	var mine: PackedVector2Array = entry["_points"]
	var best: Dictionary = {}
	if mine.size() < 2:
		return best
	for other: Dictionary in all:
		var theirs: PackedVector2Array = other["_points"]
		if is_same(other, entry) or theirs.size() <= mine.size():
			continue
		if not best.is_empty() and theirs.size() <= (best["_points"] as PackedVector2Array).size():
			continue
		var covered: bool = true
		for p: Vector2 in mine:
			var found: bool = false
			for q: Vector2 in theirs:
				found = found or p.distance_to(q) < SAME_POINT
			covered = covered and found
		if covered:
			best = other
	return best


## Points every `segment` metres along the polyline, so a ribbon follows a bend instead of cutting it.
static func walk(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if points.size() < 2:
		return out
	out.append(points[0])
	for i: int in range(points.size() - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var length: float = a.distance_to(b)
		var n: int = maxi(1, int(length / maxf(0.5, step)))
		for k: int in range(1, n + 1):
			out.append(a.lerp(b, float(k) / float(n)))
	return out


## A round pool: a fan of triangles about a centre. Used for the Mirror Pond, which a ribbon cannot be.
static func disc(centre: Vector2, radius: float, level: float, sides: int = 48) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if radius <= 0.0:
		return mesh
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.append(Vector3(centre.x, level, centre.y))
	normals.append(Vector3.UP)
	uvs.append(Vector2(0.5, 0.5))
	for i: int in range(sides + 1):
		var a: float = TAU * float(i) / float(sides)
		verts.append(Vector3(centre.x + cos(a) * radius, level, centre.y + sin(a) * radius))
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5))
		if i > 0:
			indices.append_array(PackedInt32Array([0, i, i + 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A round pool with dry circles left out of it (W-GATES, the Sallow's mire round its one hill): rings of
## quads about the centre, and a quad is dropped when its middle lies inside a dry circle. Same UVs as disc.
## The dry circles must lie where the ground is over the pool's level, so the sheet's inner edge is buried.
static func disc_with_dry(centre: Vector2, radius: float, level: float, dry: PackedVector3Array, sides: int = 64, rings: int = 16) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if radius <= 0.0:
		return mesh
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for r: int in rings + 1:
		for i: int in sides + 1:
			var a: float = TAU * float(i) / float(sides)
			var k: float = float(r) / float(rings)
			verts.append(Vector3(centre.x + cos(a) * radius * k, level, centre.y + sin(a) * radius * k))
			normals.append(Vector3.UP)
			uvs.append(Vector2(0.5 + cos(a) * 0.5 * k, 0.5 + sin(a) * 0.5 * k))
	var row: int = sides + 1
	for r: int in rings:
		for i: int in sides:
			var a: float = TAU * (float(i) + 0.5) / float(sides)
			var mid: Vector2 = centre + Vector2(cos(a), sin(a)) * radius * (float(r) + 0.5) / float(rings)
			var skip: bool = false
			for hole: Vector3 in dry:
				skip = skip or Vector2(mid.x - hole.x, mid.y - hole.y).length_squared() <= hole.z * hole.z
			if skip:
				continue
			var v: int = r * row + i
			indices.append_array(PackedInt32Array([v, v + row, v + row + 1, v, v + row + 1, v + 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The `dry` circles of a pool entry, junk dropped: [[x, z, radius], ...].
static func dry_of(entry: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var raw: Variant = entry.get("dry", [])
	if raw is Array:
		for item: Variant in raw:
			if item is Array and (item as Array).size() >= 3 and float(item[2]) > 0.0:
				out.append(Vector3(float(item[0]), float(item[1]), float(item[2])))
	return out


## A per-point value (the level, the sheet's half width) at each walked point: the authored values of the
## nearest segment, blended by how far along it the point lies -- the same arithmetic as
## Heightfield._nearest_on, so the sheet and the bed it was cut for are the same numbers to the millimetre.
## (Blending between the two authored neighbours of the nearest POINT, as this once did, put a small step in
## the surface wherever the nearest point changed.) NAN values fall back to `fallback`.
static func _levels_along(authored: PackedVector2Array, levels: PackedFloat32Array,
		walked: PackedVector2Array, fallback: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var usable: bool = false
	for v: float in levels:
		usable = usable or not is_nan(v)
	for w: Vector2 in walked:
		if not usable or authored.is_empty() or levels.size() < authored.size():
			out.append(fallback)
			continue
		var value: float = levels[0] if not is_nan(levels[0]) else fallback
		var best: float = INF
		for i: int in range(authored.size() - 1):
			var ab: Vector2 = authored[i + 1] - authored[i]
			var span: float = ab.length_squared()
			var f: float = 0.0 if span < 0.000001 else clampf((w - authored[i]).dot(ab) / span, 0.0, 1.0)
			var d: float = w.distance_squared_to(authored[i] + ab * f)
			if d < best:
				best = d
				var la: float = levels[i] if not is_nan(levels[i]) else fallback
				var lb: float = levels[i + 1] if not is_nan(levels[i + 1]) else fallback
				value = lerpf(la, lb, f)
		out.append(value)
	return out


## The ribbon itself: two vertices per point, offset either side of the line by `half` (or by that point's
## own entry in `halves`, for a river that widens).
static func ribbon(points: PackedVector2Array, half: float, level: float,
		levels: PackedFloat32Array = PackedFloat32Array(), halves: PackedFloat32Array = PackedFloat32Array()) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if points.size() < 2:
		return mesh
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var run: float = 0.0
	for i: int in range(points.size()):
		var here: Vector2 = points[i]
		var ahead: Vector2 = points[mini(i + 1, points.size() - 1)]
		var behind: Vector2 = points[maxi(i - 1, 0)]
		var dir: Vector2 = (ahead - behind)
		if dir.length_squared() < 0.0001:
			dir = Vector2.RIGHT
		var side: Vector2 = dir.normalized().orthogonal() * (halves[i] if i < halves.size() else half)
		if i > 0:
			run += here.distance_to(behind)
		var y: float = levels[i] if i < levels.size() else level
		verts.append(Vector3(here.x - side.x, y, here.y - side.y))
		verts.append(Vector3(here.x + side.x, y, here.y + side.y))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(0.0, run * 0.08))
		uvs.append(Vector2(1.0, run * 0.08))
		if i < points.size() - 1:
			var a: int = i * 2
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## `entry` is a water as fold_reaches hands it out, "_points" and "_halves" filled in.
func _build_one(entry: Dictionary) -> void:
	if str(entry.get("kind", "")) == "sea":
		_build_sea(entry)
		return
	var points: PackedVector2Array = entry.get("_points", points_of(entry))
	var levels: PackedFloat32Array = levels_of(entry)
	var radius: float = float(entry.get("radius", 0.0))
	# A pool is one centre and a radius; a river is a line. Requiring two points refused every pool.
	if points.is_empty() or (points.size() < 2 and radius <= 0.0):
		return
	var half: float = sheet_half(entry)
	var halves: PackedFloat32Array = entry.get("_halves", PackedFloat32Array())
	var level: float = float(entry.get("level", 0.0))
	var walked: PackedVector2Array = walk(points, segment)
	var surface := MeshInstance3D.new()
	surface.name = "Water_" + str(entry.get("name", _surfaces))
	var walked_levels: PackedFloat32Array = _levels_along(points, levels, walked, level)
	var walked_halves: PackedFloat32Array = _levels_along(points, halves, walked, half)
	var dry: PackedVector3Array = dry_of(entry) if radius > 0.0 else PackedVector3Array()
	if radius > 0.0:
		surface.mesh = disc(points[0], radius, level) if dry.is_empty() else disc_with_dry(points[0], radius, level, dry)
	else:
		surface.mesh = ribbon(walked, half, level, walked_levels, walked_halves)
	surface.material_override = _water_material()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drains: String = str(entry.get("drains_with", ""))
	if drains != "":
		surface.set_meta(&"drains_with", drains)
	add_child(surface)
	_surfaces += 1
	# The body the depth query reads: the authored line with its levels and sheet widths, nothing walked.
	var body := Body.new()
	body.name = str(entry.get("name", _bodies.size()))
	body.kind = "pool" if radius > 0.0 else "river"
	body.points = points
	body.radius = radius
	body.dry = dry
	body.level = level
	body.drains_with = drains
	var resolved := PackedFloat32Array()
	for i: int in points.size():
		var v: float = levels[i] if i < levels.size() else NAN
		resolved.append(level if is_nan(v) else v)
	body.levels = resolved
	if halves.size() == points.size():
		body.halves = halves
	else:
		# Built locally then assigned: a packed array reached through a property is a copy-on-write view.
		var filled := PackedFloat32Array()
		filled.resize(points.size())
		filled.fill(half)
		body.halves = filled
	_bodies.append(body)


## The sea: one square of water at `level` that follows whoever is in the player group, and a body that
## says "water here" wherever the ground is below it. Shores are where the ground rises through it. Only
## one sea is kept.
func _build_sea(entry: Dictionary) -> void:
	var level: float = float(entry.get("level", 0.0))
	var surface := MeshInstance3D.new()
	surface.name = "Water_" + str(entry.get("name", "sea"))
	var plane := PlaneMesh.new()
	plane.size = Vector2(SEA_PLANE_SIZE, SEA_PLANE_SIZE)
	surface.mesh = plane
	# Its own instance of the water material, because the dry disc is the sea's alone: the river runs
	# inside it, and a shared material would cut the river out of the world with the sea.
	var shared: ShaderMaterial = _water_material() as ShaderMaterial
	if shared != null:
		_sea_material = ShaderMaterial.new()
		_sea_material.shader = shared.shader
		surface.material_override = _sea_material
	else:
		surface.material_override = _water_material()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.position = Vector3(0.0, level, 0.0)
	add_child(surface)
	_surfaces += 1
	_sea = surface
	_sea_level = level
	var body := Body.new()
	body.name = str(entry.get("name", "sea"))
	body.kind = "sea"
	body.level = level
	body.ground = _ground
	_bodies.append(body)
	_cut_dry_disc()


## The sea plane lies at sea level under the whole Vale, and the Vale is not solid: where the terrain has a
## hole (the Hearth's stairwell, 0.6 m over the plane) the sheet showed through it, from above and below,
## with no water behind it since the sea became bounded by its ground. So the plane is not drawn at all
## inside `dry_radius` of the origin -- a discard in the shader, because the sheet has to be absent from
## the world and not from one viewpoint. Nothing real goes: the ground stays above the sea well past that
## line. (The StandardMaterial3D fallback cannot discard; it is only used if the shader fails to load.)
func _cut_dry_disc() -> void:
	if _sea_material == null:
		return
	_sea_material.set_shader_parameter(&"dry_centre", Vector2.ZERO)
	_sea_material.set_shader_parameter(&"dry_radius", dry_radius())


func _physics_process(_delta: float) -> void:
	if _sea == null:
		return
	if _tracked == null or not is_instance_valid(_tracked):
		_track_wait -= 1
		if _track_wait > 0:
			return
		_track_wait = TRACK_RETRY_FRAMES
		_tracked = get_tree().get_first_node_in_group(PLAYER_GROUP) as Node3D
		if _tracked == null:
			return
	var at: Vector3 = _tracked.global_position
	_sea.global_position = Vector3(at.x, _sea_level, at.z)


## Deep green glass that moves. No texture: the ripple is two scrolling noise fields in the shader, which
## costs nothing to ship and cannot be a missing asset (D-005).
func _water_material() -> Material:
	if _material != null:
		return _material
	var shader: Shader = load("res://scripts/systems/water.gdshader") as Shader
	if shader == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color(0.16, 0.27, 0.29, 0.82)
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback.roughness = 0.12
		fallback.metallic = 0.25
		_material = fallback
		return _material
	var m := ShaderMaterial.new()
	m.shader = shader
	_material = m
	return _material
