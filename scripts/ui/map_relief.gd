class_name MapRelief
extends RefCounted
## The land under the map (W21-C): a hillshaded, contoured picture of the Vale sampled from the SAME
## Heightfield the terrain is built from, so the map's hills are the world's hills and not a second set of
## blobs. Since S1-M that is the whole world: the coast, the sea and the islands standing in it. It is
## built once per area into an Image, turned into one ImageTexture, and then drawn with a
## single draw_texture_rect by both the corner map and the full one.
##
## Building it means tens of thousands of height_at calls, which is too much for one frame on the laptop,
## so a worker thread does it: MapPanel calls follow() each frame while playing, and build_all() waits for the rest if
## the full map is opened before that. It used to be cut into slices of 3 ms a frame, which was a fifth of every frame of
## the first minute. step() is the same work on the caller's own time. Nothing here runs per frame once `is_ready()`.

## Pixels per side of the relief image. One constant: raise it for crisper contours at more build cost.
## 480 over the 2,048 m world is 4.27 m a pixel, which is what 256 over the Vale's 1,100 m was (4.30): the
## corner map draws this same texture close in, and must not go soft because the full map grew.
const DEFAULT_PX := 480
## Metres between contour lines, and how many lines apart the heavy ones are.
const CONTOUR_M := 8.0
const BOLD_EVERY := 5
## Heights that map to the darkest and the palest land. The ridge top (95 m) saturates to the palest.
const LOW_M := -8.0
const HIGH_M := 64.0
## Beyond the boundary ridge the land fades toward the panel's shade over this many metres, so the Vale
## reads as one landmass and the eye is not asked to read noise nobody can walk to. Only where the area
## has no sea: with one, what lies past the ridge is the coast and the islands, and it is drawn solid.
const FADE_M := 40.0
const FADE_TO := 0.15
## Light from the north-west, as every drawn relief has had since the eighteenth century: it is the
## direction the eye reads as "lit from above", and the opposite one makes hills look like hollows.
const LIGHT := Vector3(-0.5, 0.7, -0.5)

const LOW := Color(0.18, 0.19, 0.16)
const MID := Color(0.27, 0.27, 0.23)
const HIGH := Color(0.44, 0.41, 0.36)
const WATER := Color(0.16, 0.27, 0.33)
const DEEP := Color(0.09, 0.16, 0.21)
const INK := Color(0.08, 0.07, 0.06)
## The sea (S1-M). Bluer and darker than the river and the pond, which are a green steel-blue, so salt
## water and fresh read apart; SEA_SHOAL is the water over a shore or a drowned shelf and SEA the open
## water. COAST is the line drawn where land meets the sea, as MapView rims the pond.
const SEA := Color(0.05, 0.09, 0.24)
const SEA_SHOAL := Color(0.13, 0.19, 0.37)
const COAST := Color(0.46, 0.60, 0.64)
## Metres of water over which SEA_SHOAL deepens to SEA. The sea floor is never within 7 m of the surface
## (the `seabed` block of the area file), so open water is one colour and only shores and shelves pale.
const SEA_RAMP_M := 6.0
## What `_wet` holds for a pixel: dry land, the pond, the river, the sea.
const DRY := 0
const POND := 1
const RIVER := 2
const SALT := 3

## How many reliefs have finished building since the game started. A test reads this to prove that
## opening the map or rebinding the level does not build a second one.
static var builds: int = 0

## What this relief was built for; MapPanel reuses it while the area name matches.
var key: String = ""
var px: int = DEFAULT_PX
var span: float = 1100.0
var centre: Vector2 = Vector2.ZERO
var image: Image
var texture: ImageTexture

const Job := preload("res://scripts/systems/side_job.gd")
var _job: Job = null
var _stop: bool = false

var _hf: Heightfield
var _heights := PackedFloat32Array()
var _wet := PackedByteArray()
var _row: int = 0
var _paint_row: int = 0
var _done: bool = false
var _water_level: float = 0.0
var _pond_centre := Vector2.ZERO
var _pond_reach: float = 0.0
var _ridge_outer: float = 0.0
var _river_reach: float = 0.0
var _has_sea: bool = false
var _sea_level: float = -INF
var _seabed: float = 0.0
## Squared distances from the origin: nothing nearer than the first is the sea, and everything past the
## second is sea floor unless one of `_sea_rocks` stands there.
var _sea_from2: float = INF
var _open_sea2: float = INF
## The boxes of everything the Heightfield can stand on the sea floor: islands, sea crests, plateaus.
var _sea_rocks: Array[Rect2] = []
## Scratch for _sample: the x extents of the `_sea_rocks` that cross the row being sampled.
var _row_rocks := PackedFloat32Array()


static func create(area: Dictionary, area_key: String, size_px: int = DEFAULT_PX, metres: float = 1100.0,
		mid: Vector2 = Vector2.ZERO) -> MapRelief:
	var r := MapRelief.new()
	r.key = area_key
	r.px = maxi(2, size_px)
	r.span = maxf(1.0, metres)
	r.centre = mid
	r._hf = Heightfield.from_dict(area)
	r._water_level = r._hf.water_level()
	r._pond_centre = r._hf.pond_centre()
	r._pond_reach = r._hf.pond_falloff()
	r._ridge_outer = float((area.get("ridge", {}) as Dictionary).get("outer_radius", 0.0))
	r._river_reach = r._hf.reach_of_cuts()
	r._read_sea()
	r._heights.resize(r.px * r.px)
	r._wet.resize(r.px * r.px)
	r.image = Image.create_empty(r.px, r.px, false, Image.FORMAT_RGBA8)
	return r


## The sea, as the Heightfield describes it. Past coast_reach() the ground is promised to be sea floor
## except where an island, a sea crest or a plateau stands, so those boxes are kept (grown by two pixels,
## so a shore's neighbours are real samples too) and every other pixel out there is open water without
## asking: that is half the samples of a map of the whole world, and what makes it affordable.
##
## NOT in the list: crests the Heightfield keeps in the Vale's own list (crests() less sea_crests(): those
## whose box comes within the coast's skip radius of the middle). One running from the Vale out past coast_reach()
## would have its far end drawn as open sea. None does; tests/test_s1_map.gd fails the day one is added,
## and the cure is to append their boxes here as the sea crests' are.
func _read_sea() -> void:
	_has_sea = _hf.has_sea()
	if not _has_sea:
		return
	_sea_level = _hf.sea_level()
	_seabed = minf(_hf.seabed_depth(), _sea_level - SEA_RAMP_M)
	_sea_from2 = _hf.ridge_inner_radius() * _hf.ridge_inner_radius()
	_open_sea2 = _hf.coast_reach() * _hf.coast_reach()
	var grow: float = metres_per_pixel() * 2.0
	for island: Dictionary in _hf.islands():
		_sea_rocks.append((island["box"] as Rect2).grow(grow))
	for crest: Dictionary in _hf.sea_crests():
		_sea_rocks.append((crest["box"] as Rect2).grow(grow))
	for site: Dictionary in _hf.plateaus():
		var reach: float = float(site["radius"]) + float(site["blend"]) + grow
		_sea_rocks.append(Rect2((site["centre"] as Vector2) - Vector2(reach, reach), Vector2(reach, reach) * 2.0))


func is_ready() -> bool:
	return _done


## 0 at nothing done, 1 when the texture exists.
func progress() -> float:
	return float(_row + _paint_row) / float(2 * px)


## The world square the image covers, for draw_texture_rect.
func world_rect() -> Rect2:
	return Rect2(centre - Vector2(span, span) * 0.5, Vector2(span, span))


func metres_per_pixel() -> float:
	return span / float(px)


## The image pixel a world point falls in. Row 0 is north, as on the map.
func pixel_of(world: Vector2) -> Vector2i:
	var m: float = metres_per_pixel()
	return Vector2i(floori((world.x - centre.x + span * 0.5) / m), floori((world.y - centre.y + span * 0.5) / m))


## The colour the relief gives a world point, or transparent black outside the image or before it is built.
func colour_at(world: Vector2) -> Color:
	var p: Vector2i = pixel_of(world)
	if image == null or p.x < 0 or p.y < 0 or p.x >= px or p.y >= px:
		return Color(0.0, 0.0, 0.0, 0.0)
	return image.get_pixelv(p)


## Does up to `budget_usec` of building and returns true once the texture exists. A zero budget still does
## one row, so progress is always made.
func step(budget_usec: int) -> bool:
	var started: int = Time.get_ticks_usec()
	while not _done:
		if _row < px:
			_sample(_row)
			_row += 1
		elif _paint_row < px:
			_paint(_paint_row)
			_paint_row += 1
		else:
			_finish()
		if Time.get_ticks_usec() - started >= budget_usec:
			break
	return _done


## Starts the work on a worker thread the first time, and is true once the texture exists. While it runs nothing else may
## read the picture, and whoever lets go of the relief calls stop() first.
func follow() -> bool:
	if _done:
		return true
	if _job == null:
		_job = Job.begin(_all_rows)
	elif _job.done():
		build_all()
	return _done


func stop() -> void:
	_stop = true
	if _job != null:
		_job.take()
		_job = null


func _all_rows() -> void:
	while _row < px and not _stop:
		_sample(_row)
		_row += 1
	while _paint_row < px and not _stop:
		_paint(_paint_row)
		_paint_row += 1


func build_all() -> void:
	if _job != null:
		_job.take()
		_job = null
	while not _done:
		step(1 << 30)


func _world_of(i: int, j: int) -> Vector2:
	var m: float = metres_per_pixel()
	return Vector2(centre.x - span * 0.5 + (float(i) + 0.5) * m, centre.y - span * 0.5 + (float(j) + 0.5) * m)


## True for a point past the coast with nothing standing on the sea floor: open water, by the
## Heightfield's own promise. `_row_rocks` must hold the row's extents (see _sample).
func _is_open_sea(w: Vector2) -> bool:
	if w.length_squared() < _open_sea2:
		return false
	for n: int in range(0, _row_rocks.size(), 2):
		if w.x >= _row_rocks[n] and w.x <= _row_rocks[n + 1]:
			return false
	return true


func _sample(j: int) -> void:
	var z: float = _world_of(0, j).y
	_row_rocks.clear()
	for box: Rect2 in _sea_rocks:
		if z >= box.position.y and z <= box.end.y:
			_row_rocks.append(box.position.x)
			_row_rocks.append(box.end.x)
	var m: float = metres_per_pixel()
	var x0: float = centre.x - span * 0.5 + 0.5 * m
	for i: int in px:
		var w := Vector2(x0 + float(i) * m, z)
		var k: int = j * px + i
		if _has_sea and _is_open_sea(w):
			_heights[k] = _seabed
			_wet[k] = SALT
			continue
		var h: float = _hf.height_at(w.x, w.y)
		_heights[k] = h
		var wet: int = DRY
		if h < _water_level and w.distance_to(_pond_centre) <= _pond_reach:
			wet = POND
		elif h < _sea_level and w.length_squared() >= _sea_from2:
			wet = SALT
		else:
			# Heightfield.in_river, with the height it would sample again already in hand.
			var surface: Vector2 = _hf.surface_at(w.x, w.y)
			if surface.y <= _river_reach and h < surface.x:
				wet = RIVER
		_wet[k] = wet


func _paint(j: int) -> void:
	var m: float = metres_per_pixel()
	var light: Vector3 = LIGHT.normalized()
	for i: int in px:
		var k: int = j * px + i
		var h: float = _heights[k]
		if _wet[k] == SALT and h <= _sea_level - SEA_RAMP_M:
			image.set_pixel(i, j, SEA)
			continue
		var left: float = _heights[k - 1] if i > 0 else h
		var right: float = _heights[k + 1] if i < px - 1 else h
		var up: float = _heights[k - px] if j > 0 else h
		var down: float = _heights[k + px] if j < px - 1 else h
		var normal := Vector3(-(right - left) / (2.0 * m), 1.0, -(down - up) / (2.0 * m)).normalized()
		var lit: float = 0.55 + 0.6 * clampf(normal.dot(light), 0.0, 1.0)
		var t: float = clampf((h - LOW_M) / (HIGH_M - LOW_M), 0.0, 1.0)
		var colour: Color = LOW.lerp(MID, minf(1.0, t * 2.0)).lerp(HIGH, maxf(0.0, t * 2.0 - 1.0))
		colour = Color(colour.r * lit, colour.g * lit, colour.b * lit, 1.0)
		var band: int = floori(h / CONTOUR_M)
		var neighbour: int = mini(floori(left / CONTOUR_M), floori(up / CONTOUR_M))
		if band != neighbour:
			var bold: bool = posmod(mini(band, neighbour), BOLD_EVERY) == 0
			colour = colour.lerp(INK, 0.42 if bold else 0.26)
		if _wet[k] == SALT:
			colour = SEA_SHOAL.lerp(SEA, clampf((_sea_level - h) / SEA_RAMP_M, 0.0, 1.0))
		elif _wet[k] != DRY:
			colour = WATER.lerp(DEEP, clampf((_water_level - h) / 8.0, 0.0, 1.0))
		elif _has_sea and _beside_sea(i, j, k):
			colour = colour.lerp(COAST, 0.5)
		if _ridge_outer > 0.0 and not _has_sea:
			var d: float = _world_of(i, j).length()
			colour.a = 1.0 - (1.0 - FADE_TO) * clampf((d - _ridge_outer) / FADE_M, 0.0, 1.0)
		image.set_pixel(i, j, colour)


## True for a dry pixel with the sea on one of its four sides: where the coast line is drawn.
func _beside_sea(i: int, j: int, k: int) -> bool:
	return (i > 0 and _wet[k - 1] == SALT) or (i < px - 1 and _wet[k + 1] == SALT) \
			or (j > 0 and _wet[k - px] == SALT) or (j < px - 1 and _wet[k + px] == SALT)


func _finish() -> void:
	texture = ImageTexture.create_from_image(image)
	_heights = PackedFloat32Array()
	_wet = PackedByteArray()
	_done = true
	builds += 1
