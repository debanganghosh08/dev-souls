class_name Heightfield
extends RefCounted
## The authoritative shape of an area's ground. Pure maths: no nodes, no singletons, no global RNG, so the
## same data/areas/*.json always yields the same land and tests can sample it without a scene. Everything
## that needs the ground (terrain meshes, collision, scatter, spawn, trees) samples this; nothing else may
## invent a height.
##
## Layers, in the order they compose (see height_at):
##   1. noise    fractal FastNoiseLite -> rolling hills, the only non-analytic term
##   2. valley   a channel along a waypoint polyline that calms and lowers the NOISE: the natural route.
##               It acts on the noise alone so it cannot lift the pond floor back up (it did, once).
##   3. basin    radial bowl pulling the ground down to the Mirror Pond floor (pond floor flattened)
##   4. ridge    boundary ring rising steeply past the player's 45 deg floor limit, a wall without a wall
##   5. plateaus village and castle sites lerped to a level height with a smoothstep skirt
## Plateaus are a blend toward a target, not additive, so they come last: a site stays level whatever
## lies beneath it and its skirt blends into the ridge foot instead of being lifted by it.
##
## W22: the sea. When the data has a `sea_level` the world does not end at the ridge: past the ridge's
## outer radius the ground is lerped down to a seabed below `sea_level` (the coast cliff), islands rise
## from that seabed as domes, and crests that lie wholly outside the ridge sculpt them (rims, stacks, a
## shelf). All of it is applied between the ridge and the crests, and all of it returns the height it was
## given for any point nearer the origin than `coast_from - |ridge wobble|` -- one squared-distance
## comparison -- so the Vale inside its ridge is byte-identical to the world without a sea.

const GradedPath := preload("res://scripts/systems/graded_path.gd")
const NORMAL_EPS := 0.5
const DEFAULT_SIZE := 1024.0
## An island reaches the seabed this many shores past its waterline: the submerged skirt. The descent to
## the seabed begins ISLAND_SHELF_FROM of the way across the shore, overlapping the dome's own fall, so the
## waterline is a slope and not a flat beach ring (a terrace at exactly sea level, which is what two
## smoothsteps meeting end to end would give).
const ISLAND_SKIRT := 0.5
const ISLAND_SHELF_FROM := 0.6
const DEFAULT_COAST_WIDTH := 90.0
const DEFAULT_SEABED_BELOW := 10.0
const DEFAULT_SEABED_RELIEF := 0.35
## Ragged crests: how far the edge of a `smooth` lane takes to become ragged, and how much of the height
## stands on each of the two edges. Two edges that wander apart are what make a ledge.
const RAGGED_FADE := 10.0
const RAGGED_LOWER := 0.55
const RAGGED_LUMPS := 0.3

var _config: Dictionary = {}
var _half: float = DEFAULT_SIZE * 0.5
var _noise: FastNoiseLite
var _wobble: FastNoiseLite
var _rag: FastNoiseLite
var _amplitude: float = 0.0
var _water: float = 0.0
var _pond_centre := Vector2.ZERO
var _pond_radius: float = 0.0
var _pond_falloff: float = 0.0
var _pond_depth: float = 0.0
var _pond_flatten: float = 0.75
var _valley: PackedVector2Array = PackedVector2Array()
var _valley_width: float = 0.0
var _valley_blend: float = 0.0
var _valley_depth: float = 0.0
var _valley_flatten: float = 0.0
# The box the old road fits in, grown by its width and blend. See _channel.
var _valley_box: Rect2 = Rect2()
var _plateaus: Array[Dictionary] = []
## Lines of raised ground (W12). Each is {points, height, half_width, blend}: within half_width of the
## polyline the ground stands `height` above whatever was there, falling to nothing over `blend`. A closed
## ring walls in a valley; a gap left in the ring is the only way into it. Applied BEFORE plateaus, so the
## village and castle sites still flatten whatever a crest did underneath them.
var _crests: Array[Dictionary] = []
## Ledges and levelled floors (graded_path.gd): applied after the crests they are cut into.
var _graded := GradedPath.new()
## River beds (W20). A crest with a negative height digs a fixed depth below WHATEVER THE GROUND DOES, and
## that is not what a river is: the owner filmed one that was dry for 22 of its 31 steps, because the land
## along it rises to +11 m and the channel rose with it while the water stayed at -2.3. A cut is absolute
## instead. Each is {points (x, z, surface_y), half_width, bank, depth}: the bed is carved to
## surface_y - depth within half_width of the line and slopes back up to the original ground over `bank`,
## and the ground is only ever LOWERED. So the water surface is a single descending line from source to
## mouth, the bed is always below it, and where the land is high the river runs in a gorge.
var _cuts: Array[Dictionary] = []
# The union of every cut's box. height_at runs millions of times while the terrain builds and most
# of the Vale is nowhere near a river; this is the one comparison that says so before anything else.
var _cuts_box: Rect2 = Rect2()
# World-space rectangles where the terrain is omitted entirely — mesh and collision — so built structures can
# descend below the surface (the castle crypt, later the Wood's drowned shrine and the Barrens' caves).
# Whatever is built there must enclose the opening itself; the terrain simply stops.
var _holes: Array[Rect2] = []
var _ridge_inner: float = 0.0
var _ridge_outer: float = 0.0
var _ridge_height: float = 0.0
var _ridge_wobble: float = 0.0
## The sea (W22). Present only when the data has a `sea_level`; the Vale had none for twenty-one weeks
## and every area without one behaves exactly as before.
var _has_sea: bool = false
var _sea_level: float = -INF
var _seabed_depth: float = 0.0
var _seabed_relief: float = 0.0
# The coast: at wobbled distance `_coast_from` the ridge top starts down and at `_coast_from +
# _coast_width` it has reached the seabed. The wobble is the ridge's own, so the coastline follows the
# ridge's shape. Nothing in the sea layer touches a point nearer than `_coast_skip` (= coast_from less the
# wobble's reach), which is the one comparison that keeps the Vale untouched and uncosted.
var _coast_from: float = 0.0
var _coast_width: float = 0.0
var _coast_skip2: float = 0.0
## Islands: {name, centre, radius, shore, height, noise, reach, box}. Domes on the seabed: full `height`
## within `radius`, down through `sea_level` across `shore`, down to the seabed over the skirt. Boxed each,
## and all of them in one box, for the same reason as the cuts.
var _islands: Array[Dictionary] = []
var _islands_box: Rect2 = Rect2()
## Crests whose box lies wholly outside the coast skip radius. They cannot touch the Vale, so they are
## taken out of _crests -- which runs on every sample in the Vale and would pay a box test per crest for
## them -- and applied in the sea layer instead, after the islands they sculpt.
var _sea_crests: Array[Dictionary] = []
var _sea_crests_box: Rect2 = Rect2()


static func from_dict(data: Dictionary) -> Heightfield:
	var hf := Heightfield.new()
	hf._config = data.duplicate(true)
	hf._half = maxf(0.5, float(data.get("size", DEFAULT_SIZE)) * 0.5)
	var seed_v: int = int(data.get("seed", 1))
	var noise: Dictionary = data.get("noise", {})
	hf._noise = FastNoiseLite.new()
	hf._noise.seed = seed_v
	hf._noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hf._noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	hf._noise.fractal_octaves = clampi(int(noise.get("octaves", 4)), 1, 9)
	hf._noise.frequency = maxf(0.0, float(noise.get("frequency", 0.003)))
	hf._noise.fractal_lacunarity = float(noise.get("lacunarity", 2.0))
	hf._noise.fractal_gain = float(noise.get("gain", 0.5))
	hf._amplitude = float(noise.get("amplitude", 10.0)) if int(noise.get("octaves", 4)) > 0 else 0.0
	for raw: Variant in data.get("holes", []):
		if raw is Array and (raw as Array).size() == 4:
			var r: Array = raw
			var w: float = absf(float(r[2]))
			var h: float = absf(float(r[3]))
			if w > 0.0 and h > 0.0:
				hf._holes.append(Rect2(float(r[0]), float(r[1]), w, h))
	hf._water = float(data.get("water_level", 0.0))
	var pond: Dictionary = data.get("pond", {})
	hf._pond_centre = _vec2(pond.get("centre", [0, 0]))
	hf._pond_radius = maxf(0.0, float(pond.get("radius", 0.0)))
	hf._pond_falloff = maxf(hf._pond_radius, float(pond.get("falloff", 0.0)))
	hf._pond_depth = float(pond.get("depth", 0.0))
	var valley: Dictionary = data.get("valley", {})
	for wp: Variant in valley.get("waypoints", []):
		hf._valley.append(_vec2(wp))
	hf._valley_width = maxf(0.0, float(valley.get("width", 0.0)))
	hf._valley_blend = maxf(0.0, float(valley.get("blend", 0.0)))
	hf._valley_depth = float(valley.get("depth", 0.0))
	hf._valley_flatten = clampf(float(valley.get("flatten", 0.0)), 0.0, 1.0)
	if hf._valley.size() >= 2:
		hf._valley_box = Rect2(hf._valley[0], Vector2.ZERO)
		for q: Vector2 in hf._valley:
			hf._valley_box = hf._valley_box.expand(q)
		hf._valley_box = hf._valley_box.grow(hf._valley_width + hf._valley_blend + 1.0)
	hf._rag = FastNoiseLite.new()
	hf._rag.seed = seed_v + 2
	hf._rag.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hf._rag.fractal_type = FastNoiseLite.FRACTAL_FBM
	hf._rag.fractal_octaves = 3
	hf._rag.frequency = 0.045
	for raw: Variant in data.get("crests", []):
		if not raw is Dictionary:
			continue
		var crest: Dictionary = raw
		var ragged: float = maxf(0.0, float(crest.get("ragged", 0.0)))
		var pts := PackedVector2Array()
		for point: Variant in crest.get("points", []):
			pts.append(_vec2(point))
		if pts.size() >= 2:
			# A box round each crest, for the same reason the cuts have one: _crest runs on every height
			# sample in the game and the hidden valley's wall is thirteen segments long, so without this
			# every sample anywhere in the Vale walked all thirteen of them.
			var span: float = maxf(0.5, float(crest.get("half_width", 8.0))) + maxf(1.0, float(crest.get("blend", 30.0))) + ragged
			var crest_box := Rect2(pts[0], Vector2.ZERO)
			for q: Vector2 in pts:
				crest_box = crest_box.expand(q)
			hf._crests.append({"name": str(crest.get("name", "")), "points": pts,
				"height": float(crest.get("height", 0.0)),
				"half_width": maxf(0.5, float(crest.get("half_width", 8.0))),
				"blend": maxf(1.0, float(crest.get("blend", 30.0))),
				"ragged": ragged, "smooth": crest.get("smooth", []),
				"box": crest_box.grow(span + 1.0)})
	for raw: Variant in data.get("cuts", []):
		if not raw is Dictionary:
			continue
		var cut: Dictionary = raw
		var line := PackedVector3Array()
		for q: Variant in cut.get("points", []):
			if q is Array and (q as Array).size() >= 3:
				var row: Array = q
				line.append(Vector3(float(row[0]), float(row[2]), float(row[1])))
		if line.size() >= 2:
			# Most of the Vale is nowhere near a river. This box is what lets _cut say so in two
			# comparisons: it runs on EVERY height sample in the game -- the terrain mesh, every grass
			# cell's height grid, every normal -- and walking twelve segments for all of them cost the
			# grass fill its budget the day the river went in.
			var reach: float = maxf(0.5, float(cut.get("half_width", 9.0))) + maxf(1.0, float(cut.get("bank", 18.0)))
			var box := Rect2(Vector2(line[0].x, line[0].z), Vector2.ZERO)
			for q: Vector3 in line:
				box = box.expand(Vector2(q.x, q.z))
			# One box per segment as well, so a point inside the river's overall box still only does real
			# arithmetic for the one or two segments that could actually reach it.
			var segment_boxes: Array = []
			for k: int in line.size() - 1:
				var seg := Rect2(Vector2(line[k].x, line[k].z), Vector2.ZERO)
				seg = seg.expand(Vector2(line[k + 1].x, line[k + 1].z))
				segment_boxes.append(seg.grow(reach + 1.0))
			hf._cuts.append({"name": str(cut.get("name", "")), "points": line,
				"half_width": maxf(0.5, float(cut.get("half_width", 9.0))),
				"bank": maxf(1.0, float(cut.get("bank", 18.0))),
				"depth": maxf(0.1, float(cut.get("depth", 2.2))),
				"box": box.grow(reach + 1.0), "segment_boxes": segment_boxes})
			var added: Rect2 = hf._cuts[hf._cuts.size() - 1]["box"]
			hf._cuts_box = added if hf._cuts.size() == 1 else hf._cuts_box.merge(added)
	hf._graded.read(data.get("graded", []))
	for p: Variant in data.get("plateaus", []):
		if p is Dictionary:
			hf._plateaus.append({"centre": _vec2(p.get("centre", [0, 0])), "radius": maxf(0.0, float(p.get("radius", 0.0))),
				"height": float(p.get("height", 0.0)), "blend": maxf(0.0, float(p.get("blend", 0.0))), "name": str(p.get("name", ""))})
	var ridge: Dictionary = data.get("ridge", {})
	hf._ridge_inner = maxf(0.0, float(ridge.get("inner_radius", 0.0)))
	hf._ridge_outer = maxf(hf._ridge_inner, float(ridge.get("outer_radius", 0.0)))
	hf._ridge_height = float(ridge.get("height", 0.0))
	hf._ridge_wobble = float(ridge.get("wobble", 0.0))
	hf._wobble = FastNoiseLite.new()
	hf._wobble.seed = seed_v + 1
	hf._wobble.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hf._wobble.frequency = maxf(0.0, float(ridge.get("wobble_frequency", 0.004)))
	_read_sea(hf, data)
	return hf


## The sea layer's data (W22): `sea_level`, the optional `seabed` block and the `islands` list. Read after
## the ridge because the coast defaults hang off the ridge's outer radius and wobble.
static func _read_sea(hf: Heightfield, data: Dictionary) -> void:
	if not data.has("sea_level"):
		return
	hf._has_sea = true
	hf._sea_level = float(data.get("sea_level", 0.0))
	var seabed_raw: Variant = data.get("seabed", {})
	var seabed: Dictionary = seabed_raw if seabed_raw is Dictionary else {}
	hf._seabed_depth = float(seabed.get("depth", hf._sea_level - DEFAULT_SEABED_BELOW))
	hf._seabed_relief = maxf(0.0, float(seabed.get("relief", DEFAULT_SEABED_RELIEF)))
	var wobble_reach: float = absf(hf._ridge_wobble)
	hf._coast_from = maxf(0.0, float(seabed.get("coast_from", hf._ridge_outer + wobble_reach)))
	hf._coast_width = maxf(1.0, float(seabed.get("coast_width", DEFAULT_COAST_WIDTH)))
	var skip: float = maxf(0.0, hf._coast_from - wobble_reach)
	hf._coast_skip2 = skip * skip
	for raw: Variant in data.get("islands", []):
		if not raw is Dictionary:
			continue
		var island: Dictionary = raw
		var radius: float = maxf(0.0, float(island.get("radius", 0.0)))
		var shore: float = maxf(0.0, float(island.get("shore", 0.0)))
		if radius + shore <= 0.0:
			continue
		var centre: Vector2 = _vec2(island.get("centre", [0, 0]))
		var reach: float = radius + shore * (1.0 + ISLAND_SKIRT)
		var box := Rect2(centre - Vector2(reach, reach), Vector2(reach, reach) * 2.0).grow(1.0)
		hf._islands.append({"name": str(island.get("name", "")), "centre": centre, "radius": radius,
			"shore": shore, "height": float(island.get("height", 0.0)),
			"noise": maxf(0.0, float(island.get("noise", 0.0))), "reach": reach, "box": box})
		hf._islands_box = box if hf._islands.size() == 1 else hf._islands_box.merge(box)
	# Crests that cannot reach the Vale move to the sea layer. The test is on the crest's own box, which
	# already includes its half width and blend: if the box's nearest point to the origin is outside the
	# skip radius, no sample the sea layer skips could ever have been inside it.
	var kept: Array[Dictionary] = []
	for crest: Dictionary in hf._crests:
		var box: Rect2 = crest["box"]
		var nearest := Vector2(clampf(0.0, box.position.x, box.end.x), clampf(0.0, box.position.y, box.end.y))
		if nearest.length_squared() > hf._coast_skip2:
			hf._sea_crests.append(crest)
			hf._sea_crests_box = box if hf._sea_crests.size() == 1 else hf._sea_crests_box.merge(box)
		else:
			kept.append(crest)
	hf._crests = kept


static func _vec2(v: Variant) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO


## Division-free smoothstep: a degenerate edge pair becomes a hard step, never NaN.
static func _smooth(edge0: float, edge1: float, x: float) -> float:
	if edge1 - edge0 <= 0.000001:
		return 0.0 if x < edge1 else 1.0
	var t: float = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func config() -> Dictionary:
	return _config


func size() -> float:
	return _half * 2.0


func water_level() -> float:
	return _water


## True when the area has a sea (W22). Without one sea_level() is -INF, so "below the sea" is never true.
func has_sea() -> bool:
	return _has_sea


func sea_level() -> float:
	return _sea_level


## The mean sea floor; the relief runs above and below it by the terrain noise times `seabed.relief`.
func seabed_depth() -> float:
	return _seabed_depth


## Wobbled distance from the origin at which the ridge top begins its fall to the sea.
func coast_from() -> float:
	return _coast_from


## Distance from the origin beyond which the ground is guaranteed to be the sea floor (plus any island or
## sea crest standing on it): the coast's far edge pushed out by the wobble's whole reach.
func coast_reach() -> float:
	return _coast_from + _coast_width + absf(_ridge_wobble)


func islands() -> Array[Dictionary]:
	return _islands


## The box every island fits inside, for anything that wants to skip them in one comparison.
func islands_box() -> Rect2:
	return _islands_box


func pond_centre() -> Vector2:
	return _pond_centre


func pond_falloff() -> float:
	return _pond_falloff


func plateaus() -> Array[Dictionary]:
	return _plateaus


func ridge_inner_radius() -> float:
	return _ridge_inner


func height_at(x: float, z: float) -> float:
	var px: float = clampf(x, -_half, _half)
	var pz: float = clampf(z, -_half, _half)
	# The one noise sample, kept so the sea layer can reuse it for the seabed's relief and the islands'.
	var n: float = _noise.get_noise_2d(px, pz)
	var h: float = _channel(px, pz, n * _amplitude)
	h = _basin(px, pz, h)
	h += _ridge(px, pz)
	# The sea layer's gate, inline: inside the coast skip radius the Vale pays one comparison, no call.
	if _has_sea and px * px + pz * pz >= _coast_skip2:
		h = _sea(px, pz, h, n)
	if not _crests.is_empty():
		h = _crest(_crests, Vector2(px, pz), h)
	if not _graded.is_empty() and _graded.box.has_point(Vector2(px, pz)):
		h = _graded.apply(px, pz, h)
	h = _plateau(px, pz, h)
	# Last, and only ever downwards: a river is the lowest thing in the landscape it runs through, and
	# anything that could raise ground back over the water has already had its say by now.
	h = _cut(px, pz, h)
	return 0.0 if is_nan(h) or is_inf(h) else h


func _basin(px: float, pz: float, h: float) -> float:
	var d: float = Vector2(px, pz).distance_to(_pond_centre)
	var t: float = 1.0 - _smooth(_pond_radius, _pond_falloff, d)
	return lerpf(h, h * (1.0 - _pond_flatten) - _pond_depth, t)


func _ridge(px: float, pz: float) -> float:
	var d: float = Vector2(px, pz).length() + _wobble.get_noise_2d(px, pz) * _ridge_wobble
	return _smooth(_ridge_inner, _ridge_outer, d) * _ridge_height


func _channel(px: float, pz: float, h: float) -> float:
	# The old road runs through the middle of the Vale and nowhere else, so most samples can say so
	# in one comparison instead of walking its four segments. height_at runs millions of times
	# while the terrain builds and this is the cheapest half-second in the whole load.
	if _valley.size() < 2 or not _valley_box.has_point(Vector2(px, pz)):
		return h
	var p := Vector2(px, pz)
	var best: float = INF
	for i: int in _valley.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, _valley[i], _valley[i + 1])))
	var w: float = 1.0 - _smooth(_valley_width, _valley_width + _valley_blend, best)
	return lerpf(h, h * (1.0 - _valley_flatten) - _valley_depth, w)


## The sea (W22): the coast cliff, the seabed, the islands and the crests that stand on them. `n` is the
## raw terrain noise at this point, already sampled by height_at.
##
## height_at calls this only past the coast skip radius (coast_from less the ridge wobble's reach), so
## nothing here can touch the Vale and the Vale pays nothing for it beyond that one comparison. The ridge
## top is lerped down to the sea floor across the coast, then each island's lift is added (the tallest
## wins, as with crests), then the sea crests sculpt the result.
func _sea(px: float, pz: float, h: float, n: float) -> float:
	var p := Vector2(px, pz)
	var floor_h: float = _seabed_depth + n * _amplitude * _seabed_relief
	var d: float = p.length() + _wobble.get_noise_2d(px, pz) * _ridge_wobble
	var w: float = _smooth(_coast_from, _coast_from + _coast_width, d)
	if w > 0.0:
		h = lerpf(h, floor_h, w)
	if not _islands.is_empty() and _islands_box.has_point(p):
		h += _island_lift(p, floor_h, n)
	if not _sea_crests.is_empty() and _sea_crests_box.has_point(p):
		h = _crest(_sea_crests, p, h)
	return h


## How far above the sea floor the islands lift (px, pz): zero for a point none of them reaches. An
## island is two smoothsteps on the distance `d` from its centre. The dome, k, is 1 within `radius` and
## falls to 0 at `radius + shore`; it carries the land above sea level, `height - sea_level`, and the
## island's share of the terrain noise. The shelf, m, carries the sea floor up to sea level: it is 1 until
## ISLAND_SHELF_FROM of the way across the shore and falls to 0 at the reach, so under the shore's lower
## half the two descents overlap and the ground passes through the waterline on a slope. With k and m both
## non-increasing in d, the profile is monotonic from the top to the seabed; at the top it is exactly
## `height` plus noise, whatever the seabed happens to do beneath it.
func _island_lift(p: Vector2, floor_h: float, n: float) -> float:
	var best: float = 0.0
	for island: Dictionary in _islands:
		if not (island["box"] as Rect2).has_point(p):
			continue
		var reach: float = island["reach"]
		var centre: Vector2 = island["centre"]
		var d2: float = p.distance_squared_to(centre)
		if d2 >= reach * reach:
			continue
		var d: float = sqrt(d2)
		var radius: float = island["radius"]
		var shore: float = island["shore"]
		var k: float = 1.0 - _smooth(radius, radius + shore, d)
		var m: float = 1.0 - _smooth(radius + shore * ISLAND_SHELF_FROM, reach, d)
		var above: float = float(island["height"]) - _sea_level + n * _amplitude * float(island["noise"])
		best = maxf(best, (_sea_level - floor_h) * m + above * k)
	return best


## A crest's share of its height at distance d when it is `ragged` (metres). The plain crest is one smooth
## ramp and reads as a drum or a dyke; here the foot and the brow each wander outward by their own noise, so
## the face breaks into buttresses, gullies and ledges. Only ever outward: within half_width the share is
## still exactly 1, so whatever is built on the top stands on the ground it was laid out for. `smooth` lanes
## [x0, z0, x1, z1, half] keep the plain ramp, for a stair or a gate set against the face.
func _ragged(crest: Dictionary, p: Vector2, d: float, half: float, ragged: float) -> float:
	var blend: float = crest["blend"]
	if d <= half or d >= half + blend + ragged:
		return 1.0 if d <= half else 0.0
	var rough: float = 1.0
	for lane: Variant in crest["smooth"]:
		var a := Vector2(float(lane[0]), float(lane[1]))
		var b := Vector2(float(lane[2]), float(lane[3]))
		var off: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		rough = minf(rough, _smooth(float(lane[4]), float(lane[4]) + RAGGED_FADE, off))
	var foot: float = clampf(_rag.get_noise_2d(p.x, p.y) * 1.3 + 0.5, 0.0, 1.0) * rough
	var brow: float = clampf(_rag.get_noise_2d(p.x + 517.0, p.y - 293.0) * 1.5 + 0.35, 0.0, 1.0) * rough
	var low: float = 1.0 - _smooth(half, half + blend, d - ragged * foot)
	var high: float = 1.0 - _smooth(half, half + blend * 0.8, d - ragged * minf(brow, foot))
	var t: float = RAGGED_LOWER * low + (1.0 - RAGGED_LOWER) * high
	var lump: float = _rag.get_noise_2d(p.x * 3.1, p.y * 3.1) * RAGGED_LUMPS * rough
	# Never under the plain ramp: a rim that closes a gate against a wall must still close it.
	var plain: float = 1.0 - _smooth(half, half + blend, d)
	return clampf(t + lump * 2.0 * t * (1.0 - t), plain, 1.0)


func sea_crests() -> Array[Dictionary]:
	return _sea_crests


## The tallest crest wins rather than the sum of them: two ridges crossing should make a saddle, not a
## tower twice the height of either. `list` is the Vale's crests from height_at or the sea's from _sea;
## the arithmetic is the one the Vale has always had.
func _crest(list: Array[Dictionary], p: Vector2, h: float) -> float:
	var up: float = 0.0
	var down: float = 0.0
	for crest: Dictionary in list:
		if not (crest["box"] as Rect2).has_point(p):
			continue
		var line: PackedVector2Array = crest["points"]
		var d: float = INF
		for i: int in line.size() - 1:
			d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
		var half: float = crest["half_width"]
		var ragged: float = crest["ragged"]
		var t: float = 0.0
		if ragged > 0.0:
			t = _ragged(crest, p, d, half, ragged)
		else:
			t = 1.0 - _smooth(half, half + float(crest["blend"]), d)
		# A negative height cuts a channel instead of raising a ridge, which is what a river runs in.
		# The deepest cut and the tallest rise are taken separately, so a ridge beside a channel does not
		# cancel it out.
		var amount: float = float(crest["height"]) * t
		if amount >= 0.0:
			up = maxf(up, amount)
		else:
			down = minf(down, amount)
	return h + up + down


## Every crest in the data: the Vale's first, then the sea's, each group in data order.
func crests() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	all.append_array(_crests)
	all.append_array(_sea_crests)
	return all


func graded() -> GradedPath:
	return _graded


func cuts() -> Array[Dictionary]:
	return _cuts


## The box every river fits inside, for anything that wants to skip the rivers in one comparison.
func cuts_box() -> Rect2:
	return _cuts_box


## Digs the river beds. Absolute: the bed is put at the water surface less `depth`, wherever the ground
## happened to be, and the ground is only lowered -- so this cannot lift a hill or fill a hollow, and a cut
## that misses its mark leaves the land as it found it rather than building a wall across it.
##
## This runs on EVERY height sample in the game: the terrain mesh, every grass cell's height grid, every
## normal. The first version walked all twelve river segments with Geometry2D for each of them and took the
## grass lattice's prepare cost from 34 ms to 181 ms a settle. Hence the boxes -- one round the whole river
## system, one round each segment -- and the arithmetic written out rather than called.
func _cut(px: float, pz: float, h: float) -> float:
	if _cuts.is_empty() or not _cuts_box.has_point(Vector2(px, pz)):
		return h
	for cut: Dictionary in _cuts:
		if not (cut["box"] as Rect2).has_point(Vector2(px, pz)):
			continue
		var near: Vector2 = _nearest_on(cut, px, pz)
		var half: float = cut["half_width"]
		var w: float = 1.0 - _smooth(half, half + float(cut["bank"]), near.y)
		if w <= 0.0:
			continue
		h = minf(h, lerpf(h, near.x - float(cut["depth"]), w))
	return h


## The water surface of one cut nearest (px, pz), and how far away that point is: [surface_y, distance].
## Segments whose own box does not reach here are skipped without any arithmetic at all, which is most of
## them for any point that is near the river and all of them for any point that is not.
func _nearest_on(cut: Dictionary, px: float, pz: float) -> Vector2:
	var line: PackedVector3Array = cut["points"]
	var boxes: Array = cut["segment_boxes"]
	var best: float = INF
	var surface: float = 0.0
	for i: int in line.size() - 1:
		if not (boxes[i] as Rect2).has_point(Vector2(px, pz)):
			continue
		var ax: float = line[i].x
		var az: float = line[i].z
		var dx: float = line[i + 1].x - ax
		var dz: float = line[i + 1].z - az
		var span: float = dx * dx + dz * dz
		var f: float = 0.0 if span < 0.000001 else clampf(((px - ax) * dx + (pz - az) * dz) / span, 0.0, 1.0)
		var ox: float = px - (ax + dx * f)
		var oz: float = pz - (az + dz * f)
		var d: float = sqrt(ox * ox + oz * oz)
		if d < best:
			best = d
			surface = lerpf(line[i].y, line[i + 1].y, f)
	return Vector2(surface, best)


## The water surface over every river, at the point nearest (x, z): [surface_y, distance]. Everything that
## scatters asks this before it grows -- a tree standing in the river is the kind of thing a test cannot
## see and a recording shows at once.
func surface_at(x: float, z: float) -> Vector2:
	if not _cuts_box.has_point(Vector2(x, z)):
		return Vector2(-INF, INF)
	var best: float = INF
	var surface: float = -INF
	for cut: Dictionary in _cuts:
		if not (cut["box"] as Rect2).has_point(Vector2(x, z)):
			continue
		var near: Vector2 = _nearest_on(cut, x, z)
		if near.y < best:
			best = near.y
			surface = near.x
	return Vector2(surface, best)


## True when (x, z) is wet, or within `margin` of being wet: near enough to a river that its surface
## reaches here, and standing lower than that surface. Every scatter filter asks this before it grows,
## because a tree standing in the river is the sort of thing no test sees and a recording shows at once.
func in_river(x: float, z: float, margin: float = 0.0) -> bool:
	if _cuts.is_empty():
		return false
	if not _cuts_box.grow(margin).has_point(Vector2(x, z)):
		return false
	var level: Vector2 = surface_at(x, z)
	if level.y > reach_of_cuts() + margin:
		return false
	return height_at(x, z) < level.x + margin


## How far from a cut's centre line its bank still reaches, over all the cuts there are.
func reach_of_cuts() -> float:
	var out: float = 0.0
	for cut: Dictionary in _cuts:
		out = maxf(out, float(cut["half_width"]) + float(cut["bank"]))
	return out



func _plateau(px: float, pz: float, h: float) -> float:
	var p := Vector2(px, pz)
	for site: Dictionary in _plateaus:
		# Squared first: most samples are nowhere near most plateaus, and a square root for each of
		# them on every height sample in the game is a square root nobody needed.
		var reach: float = float(site["radius"]) + float(site["blend"])
		if p.distance_squared_to(site["centre"]) > reach * reach:
			continue
		var d: float = p.distance_to(site["centre"])
		var r: float = site["radius"]
		var w: float = 1.0 - _smooth(r, r + float(site["blend"]), d)
		h = lerpf(h, float(site["height"]), w)
	return h


## Finite-difference normal; y is always > 0 so the result can never be degenerate.
func normal_at(x: float, z: float) -> Vector3:
	var dx: float = height_at(x + NORMAL_EPS, z) - height_at(x - NORMAL_EPS, z)
	var dz: float = height_at(x, z + NORMAL_EPS) - height_at(x, z - NORMAL_EPS)
	return Vector3(-dx, 2.0 * NORMAL_EPS, -dz).normalized()


func slope_at(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(normal_at(x, z).y, -1.0, 1.0)))


## Under the pond's water or, where there is a sea, under the sea. In the Vale the sea lies below the
## pond, so a point under one is under the other and the answer is what it always was.
func is_underwater(x: float, z: float) -> bool:
	var h: float = height_at(x, z)
	return h < _water or (_has_sea and h < _sea_level)


func sample_walkable(x: float, z: float, max_slope_deg: float) -> bool:
	return not is_underwater(x, z) and slope_at(x, z) <= max_slope_deg


## Walks outward from `from` along `direction` and returns the first point that is dry by `clearance`
## and gentler than `max_slope`; the farthest candidate if none qualifies, so a spawn always exists.
func find_walkable(from: Vector2, direction: Vector2, min_distance: float, max_distance: float, step: float,
		max_slope: float, clearance: float) -> Vector3:
	var dir: Vector2 = direction.normalized() if direction.length_squared() > 0.0 else Vector2.RIGHT
	var stride: float = maxf(0.1, step)
	var d: float = maxf(0.0, min_distance)
	var last := Vector3.ZERO
	while d <= maxf(min_distance, max_distance):
		var p: Vector2 = from + dir * d
		var h: float = height_at(p.x, p.y)
		last = Vector3(p.x, h, p.y)
		if h >= _water + clearance and slope_at(p.x, p.y) <= max_slope:
			return last
		d += stride
	return last


## Spawn point described by the data file's "spawn" block.
func spawn_point() -> Vector3:
	var s: Dictionary = _config.get("spawn", {})
	return find_walkable(_vec2(s.get("from", [0, 0])), _vec2(s.get("direction", [1, 0])),
		float(s.get("min_distance", 0.0)), float(s.get("max_distance", 100.0)), float(s.get("step", 2.0)),
		float(s.get("max_slope", 25.0)), float(s.get("clearance", 1.0)))


func holes() -> Array[Rect2]:
	return _holes.duplicate()


## True when a world XZ point falls in a hole. Static so the mesh builder can use it without a Heightfield.
static func point_in_holes(hole_list: Array[Rect2], x: float, z: float) -> bool:
	for r: Rect2 in hole_list:
		if r.has_point(Vector2(x, z)):
			return true
	return false
