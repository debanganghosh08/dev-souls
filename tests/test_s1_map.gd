extends "res://tests/test_case.gd"
## The map of the whole world (S1-M). The owner played the build with the sea and the islands in it and
## said the new areas "are not showing on the map". They could not: the full map was 1,100 m across and the
## islands' waterlines begin 741 m from its middle. The claims here are that the full map now spans the
## world, that what lies below `sea_level` past the ridge is painted as sea and nothing else is, that the
## sea is not the colour of the river or the pond, that the open water the relief does not sample is water
## the Heightfield would have called water too, and that the corner map is no coarser than it was. The
## fade past the ridge and the names of the islands are claimed in test_w21_map.gd, beside the old claims
## they replaced.
##
## Nothing here can see the map. These are claims about the picture's pixels, not about how it looks.

const FULL := Rect2(Vector2(0.0, 0.0), Vector2(1840.0, 960.0))
## A small relief for the raster checks: 16 m a pixel over the whole world, built in a blink.
const SMALL_PX := 128
const OLD_SPAN := 1100.0
const OLD_PX := 256
## Two 8-bit steps: the image is RGBA8, so a colour comes back rounded.
const TOL := 1.6 / 255.0

var _world: Dictionary = {}
var _area: Dictionary = {}
var _hf: Heightfield
var _span: float = 0.0
var _relief: MapRelief


func setup() -> void:
	_world = MapPanel.gather("vale")
	_area = _world["area"]
	_hf = Heightfield.from_dict(_area)
	var panel := MapPanel.new()
	_span = panel.full_span
	panel.free()
	_relief = MapRelief.create(_area, "vale", SMALL_PX, _span)
	_relief.build_all()


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < TOL and absf(a.g - b.g) < TOL and absf(a.b - b.b) < TOL


## The colour the relief gives sea over ground at height `h`.
func _sea_colour(h: float) -> Color:
	return MapRelief.SEA_SHOAL.lerp(MapRelief.SEA, clampf((_hf.sea_level() - h) / MapRelief.SEA_RAMP_M, 0.0, 1.0))


## True for any colour on the sea's ramp, whatever the depth.
func _is_sea_coloured(c: Color) -> bool:
	for step: int in 25:
		if _near(c, MapRelief.SEA_SHOAL.lerp(MapRelief.SEA, float(step) / 24.0)):
			return true
	return false


func test_the_full_map_spans_the_whole_world_and_every_island() -> void:
	assert_true(_span >= _hf.size(), "the full map is as wide as the world (%.0f m against %.0f)" % [_span, _hf.size()])
	assert_eq((_hf.islands() as Array).size(), 3, "there are three islands to show")
	var world_rect: Rect2 = _relief.world_rect()
	for island: Dictionary in _hf.islands():
		var centre: Vector2 = island["centre"]
		var reach: float = island["reach"]
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var edge: Vector2 = centre + dir * reach
			assert_true(world_rect.has_point(edge), "%s's skirt at %s is inside the relief" % [island["name"], edge])
			assert_true(FULL.has_point(MapDraw.to_panel(edge, Vector2.ZERO, _span, FULL)),
					"and inside the full map on a 1080p screen")
		# Negative control: this is the fault the owner reported. At the old span not one waterline fits.
		var shore: float = float(island["radius"]) + float(island["shore"])
		assert_true(centre.length() - shore > OLD_SPAN * 0.5,
				"at the old 1,100 m %s lay wholly off the map (waterline %.0f m out)" % [island["name"], centre.length() - shore])
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/map_panel.gd")
	assert_true(source.contains("MapRelief.create(_world[\"area\"], area, MapRelief.DEFAULT_PX, full_span)"),
			"and the relief is built at the span the full map is drawn at")


func test_ground_below_the_sea_is_painted_as_sea_and_nothing_else_is() -> void:
	var sea: float = _hf.sea_level()
	var inner: float = _hf.ridge_inner_radius()
	var wet: int = 0
	var dry: int = 0
	var wrong_wet: int = 0
	var wrong_dry: int = 0
	var faded: int = 0
	for j: int in SMALL_PX:
		for i: int in SMALL_PX:
			var w: Vector2 = _relief._world_of(i, j)
			var h: float = _hf.height_at(w.x, w.y)
			var c: Color = _relief.image.get_pixel(i, j)
			if c.a < 0.999:
				faded += 1
			if h < sea and w.length() >= inner:
				wet += 1
				if not _near(c, _sea_colour(h)):
					wrong_wet += 1
			else:
				dry += 1
				if _is_sea_coloured(c):
					wrong_dry += 1
	assert_true(wet > 5000 and dry > 3000, "the world is both sea and land (%d and %d pixels)" % [wet, dry])
	assert_eq(wrong_wet, 0, "every pixel whose ground is below %.0f m past the ridge is the sea's colour for its depth" % sea)
	assert_eq(wrong_dry, 0, "and no pixel whose ground is above it is")
	assert_eq(faded, 0, "the coast, the sea and the islands are drawn solid, not faded out as the far side of the ridge was")
	for island: Dictionary in _hf.islands():
		var at: Vector2 = island["centre"]
		var c: Color = _relief.colour_at(at)
		assert_true(c.r >= c.b and not _is_sea_coloured(c), "%s is land at its centre (%s)" % [island["name"], c])
	assert_true(_near(_relief.colour_at(Vector2(0.0, -900.0)), MapRelief.SEA), "open water 900 m north is the open sea's colour")
	var pond: Color = _relief.colour_at(_hf.pond_centre())
	assert_true(pond.b > pond.r and not _is_sea_coloured(pond), "and the pond is still fresh water, not sea (%s)" % pond)


func test_the_sea_is_not_the_colour_of_the_river_or_the_pond() -> void:
	# Hue, not brightness: fresh water here is a green steel-blue (blue about 1.25 times green) and the sea
	# is an indigo (blue twice green or more), so the two read apart at any depth of either.
	var fresh: Array[Color] = [MapRelief.WATER, MapRelief.DEEP, MapView.WATER]
	var salt: Array[Color] = [MapRelief.SEA, MapRelief.SEA_SHOAL, MapRelief.SEA_SHOAL.lerp(MapRelief.SEA, 0.5)]
	for f: Color in fresh:
		assert_true(f.b / f.g < 1.4, "fresh water is no bluer than 1.4 times its green (%.2f)" % (f.b / f.g))
		for s: Color in salt:
			var gap: float = Vector3(f.r - s.r, f.g - s.g, f.b - s.b).length()
			assert_true(gap > 0.08, "sea %s and fresh %s are %.2f apart" % [s, f, gap])
	for s: Color in salt:
		assert_true(s.b / s.g > 1.8, "the sea is at least 1.8 times bluer than green (%.2f)" % (s.b / s.g))
		assert_true(s.b > MapView.VOID.b + 0.12, "and is not the empty panel behind the map")
	assert_true(MapRelief.SEA.get_luminance() < MapRelief.SEA_SHOAL.get_luminance(), "deep water is darker than the shoals")


func test_open_water_is_skipped_only_where_the_heightfield_promises_sea_floor() -> void:
	# The relief does not sample past coast_reach() outside the boxes of the islands, sea crests and
	# plateaus. Whatever stands on the sea floor must therefore be in one of those boxes: put a new island
	# and a new plateau in open water and both must come up as land without the relief being told.
	var isle := Vector2(700.0, 700.0)
	var flat := Vector2(700.0, -700.0)
	for at: Vector2 in [isle, flat]:
		assert_true(at.length() > _hf.coast_reach(), "%s is past the coast" % at)
		assert_true(_near(_relief.colour_at(at), MapRelief.SEA), "and is open sea on the real map")
	var more: Dictionary = _area.duplicate(true)
	(more["islands"] as Array).append({"name": "test_isle", "centre": [isle.x, isle.y], "radius": 60.0,
			"shore": 30.0, "height": 10.0, "noise": 0.0})
	(more["plateaus"] as Array).append({"name": "test_flat", "centre": [flat.x, flat.y], "radius": 40.0,
			"blend": 20.0, "height": 6.0})
	var grown: MapRelief = MapRelief.create(more, "more", SMALL_PX, _span)
	grown.build_all()
	for at: Vector2 in [isle, flat]:
		var c: Color = grown.colour_at(at)
		assert_true(c.r >= c.b and not _is_sea_coloured(c), "new ground at %s is on the map as land (%s)" % [at, c])
	# And the skipped pixels hold the open sea's one colour because the floor is deeper than the ramp
	# everywhere out there, not because it was assumed: the shallowest real ground among them.
	var shallowest: float = -INF
	var skipped: int = 0
	for j: int in SMALL_PX:
		for i: int in SMALL_PX:
			var w: Vector2 = _relief._world_of(i, j)
			if w.length() < _hf.coast_reach():
				continue
			var boxed: bool = false
			for box: Rect2 in _relief._sea_rocks:
				boxed = boxed or box.has_point(w)
			if not boxed:
				skipped += 1
				shallowest = maxf(shallowest, _hf.height_at(w.x, w.y))
	# The gap in that promise: a crest in the Vale's OWN list (crests() less sea_crests(): one whose box comes within
	# the coast's skip radius of the middle) is in none of the relief's boxes. If one ever runs out past coast_reach(), its
	# far end is drawn as open sea. None does today; if this goes red, add crests() to MapRelief._read_sea.
	var at_sea: Array[Dictionary] = _hf.sea_crests()
	var in_vale: int = 0
	for crest: Dictionary in _hf.crests():
		if at_sea.has(crest):
			continue
		in_vale += 1
		var box: Rect2 = crest["box"]
		var far: float = 0.0
		for corner: Vector2 in [box.position, box.end, Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.position.y)]:
			far = maxf(far, corner.length())
		assert_true(far < _hf.coast_reach(), "the Vale crest '%s' stays inside the coast (%.0f m of %.0f): MapRelief does not look for it out at sea"
				% [crest.get("name", "?"), far, _hf.coast_reach()])
	assert_true(in_vale > 0 and in_vale < _hf.crests().size(), "(%d crests are the Vale's own, the rest the sea's)" % in_vale)
	assert_true(skipped > SMALL_PX * SMALL_PX / 3, "a third of the world or more is open water (%d pixels)" % skipped)
	assert_true(shallowest <= _hf.sea_level() - MapRelief.SEA_RAMP_M,
			"and its shallowest floor (%.1f m) is under the whole of the sea's colour ramp" % shallowest)


func test_an_area_with_no_sea_has_no_sea_on_its_map() -> void:
	# The fade that such an area keeps is asserted in test_w21_map.gd, beside its opposite.
	var landlocked: Dictionary = _area.duplicate(true)
	landlocked.erase("sea_level")
	var old: MapRelief = MapRelief.create(landlocked, "landlocked", 64, OLD_SPAN)
	old.build_all()
	var salt: int = 0
	for j: int in 64:
		for i: int in 64:
			if _is_sea_coloured(old.image.get_pixel(i, j)):
				salt += 1
	assert_eq(salt, 0, "take sea_level out of the area and the map has no sea")


func test_the_corner_map_is_the_same_view_and_no_coarser() -> void:
	assert_true(is_equal_approx(MapDraw.MINI_SPAN, 320.0), "the corner map still shows 320 m")
	var panel := MapPanel.new()
	panel._build()
	assert_true(is_equal_approx(panel._mini.span, MapDraw.MINI_SPAN), "and is built at that span")
	assert_false(panel._mini.show_names, "without names")
	assert_true(is_equal_approx(panel._full.span, _span), "while the full map is built at the full span")
	panel.free()
	var shipped: float = _span / float(MapRelief.DEFAULT_PX)
	var before: float = OLD_SPAN / float(OLD_PX)
	assert_true(shipped <= before, "the shared relief is %.2f m a pixel, no coarser than the %.2f it was" % [shipped, before])
