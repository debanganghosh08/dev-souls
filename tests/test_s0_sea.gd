extends "res://tests/test_case.gd"
## The sea and the land it does not cover (S0-W2). The Vale got its sea row in S0-W, and a sea that answered
## "water here" at every (x, z) put 4.4 m of it in the Hearth chamber: the one room the player must reach,
## dug under the Mirror Pond with its floor at -16.4, under a sea at -12. The rule since is that the sea is
## only where the GROUND is below it, so a room under dry land is dry however deep it is dug.
##
## That rule leans on one number nobody chose: the pond floor clears the sea by 0.39 m. Deepen the basin
## or raise the sea by that much and the Hearth floods again with every other test green. So this file
## pins the clearance, pins the Hearth dry through the path the level builds by, and keeps a control
## beside each that shows it can fail. Pure maths on the real data; nothing here is rendered.

const AREA := "res://data/areas/vale.json"
const LAYOUT := "res://data/structures/hearth_chamber.json"
## Metres the lowest ground inside the ridge must stay above the sea. The Vale stands at 0.39, so this
## leaves 0.14 to spend before anyone is told, and tells them while the ground is still a quarter of a
## metre dry -- 0.75 m before a wade (Water.WADE_DEPTH), not after the Hearth is under water.
const SEA_CLEARANCE := 0.25
const GRID := 2.0
const FINE := 0.25
## World y of the basin floor the chamber is placed on (scenes/levels/vale.tscn; test_hearth_mouth.gd pins it).
const CHAMBER_Y := -11.375
## The pieces a player's feet can be on, on the way down and in the room.
const WALKED: Array[String] = ["hearth_stairs", "chamber_floor"]

var _area: Dictionary = {}
var _hf: Heightfield
var _nodes: Array[Node] = []


func setup() -> void:
	_area = JSON.parse_string(FileAccess.get_file_as_string(AREA))
	_hf = Heightfield.from_dict(_area)


func teardown() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _water() -> Water:
	var water := Water.new()
	_nodes.append(water)
	return water


## The radius inside which the sea layer leaves the Vale untouched: the coast's start less the ridge's wobble.
func _inside() -> float:
	return float((_area["seabed"] as Dictionary)["coast_from"]) - float((_area["ridge"] as Dictionary)["wobble"])


## The lowest ground within `radius` of the origin as Vector3(x, height, z): a GRID sweep, then a FINE one
## around its minimum, so a dip between two coarse samples is not what the answer hangs on.
func _lowest_ground(hf: Heightfield, radius: float) -> Vector3:
	var best := Vector3(0.0, INF, 0.0)
	var x: float = -radius
	while x <= radius:
		var z: float = -radius
		while z <= radius:
			if x * x + z * z <= radius * radius:
				var h: float = hf.height_at(x, z)
				if h < best.y:
					best = Vector3(x, h, z)
			z += GRID
		x += GRID
	var centre: Vector3 = best
	x = centre.x - GRID * 2.0
	while x <= centre.x + GRID * 2.0:
		var z: float = centre.z - GRID * 2.0
		while z <= centre.z + GRID * 2.0:
			var h: float = hf.height_at(x, z)
			if h < best.y:
				best = Vector3(x, h, z)
			z += FINE
		x += FINE
	return best


## World-space footprint of a walked piece of the chamber as [Rect2 over x/z, lowest y a foot stands at].
func _footprint(name: String) -> Array:
	for raw: Variant in (JSON.parse_string(FileAccess.get_file_as_string(LAYOUT)) as Dictionary).get("pieces", []):
		var piece: Dictionary = raw
		if str(piece.get("name", "")) != name:
			continue
		var at: Array = piece["at"]
		var params: Dictionary = piece["params"]
		var w: float = float(params["w"])
		if str(piece["kind"]) == "stairs":
			# A flight starts at `at` and climbs `rise` over rise / riser treads; this one runs toward +z (yaw 180).
			var run: float = float(params["rise"]) / float(params["riser"]) * float(params["tread"])
			return [Rect2(float(at[0]) - w * 0.5, float(at[2]), w, run), CHAMBER_Y + float(at[1])]
		var d: float = float(params["d"])
		return [Rect2(float(at[0]) - w * 0.5, float(at[2]) - d * 0.5, w, d), CHAMBER_Y + float(at[1]) + float(params["t"])]
	return []


## Every half metre of the walked pieces: how many points `water` calls wet, and the deepest band it gives
## feet standing on the piece's lowest step.
func _hearth_census(water: Water) -> Dictionary:
	var out: Dictionary = {"points": 0, "wet": 0, "deepest": -INF, "worst_band": PlayerSwim.Band.WALK}
	for name: String in WALKED:
		var foot: Array = _footprint(name)
		if foot.is_empty():
			continue
		var rect: Rect2 = foot[0]
		var feet: float = foot[1]
		var x: float = rect.position.x
		while x <= rect.end.x:
			var z: float = rect.position.y
			while z <= rect.end.y:
				out["points"] = int(out["points"]) + 1
				var depth: float = water.depth_at(x, feet, z)
				if water.surface_level_at(x, z) != -INF:
					out["wet"] = int(out["wet"]) + 1
				out["deepest"] = maxf(float(out["deepest"]), depth)
				out["worst_band"] = maxi(int(out["worst_band"]), int(PlayerSwim.band_for(depth, true, false)))
				z += 0.5
			x += 0.5
	return out


func test_the_lowest_ground_inside_the_ridge_stands_clear_of_the_sea() -> void:
	assert_true(_hf.has_sea(), "the Vale has a sea to stand clear of")
	# Two numbers call themselves the sea: `sea_level`, which the heightfield sinks the seabed under, and
	# the `waters` row's `level`, which is the one the depth query compares the ground against. The
	# clearance is measured against the row's, as the level builds it, and the two are pinned equal.
	var built: Water = _water()
	built.build_area(AREA)
	var sea: float = built.sea_level()
	assert_true(is_equal_approx(sea, _hf.sea_level()), "the sea row's level (%.2f) is the heightfield's sea_level (%.2f): one sea, not two" % [sea, _hf.sea_level()])
	var low: Vector3 = _lowest_ground(_hf, _inside())
	var clear: float = low.y - sea
	assert_true(clear >= SEA_CLEARANCE,
			"the lowest ground inside the ridge, %.2f at (%.1f, %.1f), stands %.2f m over the sea at %.1f: at least %.2f, or the Hearth under it is one edit from flooding" % [low.y, low.x, low.z, clear, sea, SEA_CLEARANCE])
	var pond: Dictionary = _area["pond"]
	assert_true(Vector2(low.x, low.z).length() < float(pond["radius"]) + float(pond["falloff"]),
			"and it is in the Mirror Pond's basin, the ground the Hearth is dug under (%.0f m from the pond's centre)" % Vector2(low.x, low.z).length())
	# The controls: the two edits this guards against, each made to a copy of the real data and each seen
	# to bring the ground inside the margin. Without them a sweep that missed the basin would pass for ever.
	var deeper: Dictionary = _area.duplicate(true)
	(deeper["pond"] as Dictionary)["depth"] = float((_area["pond"] as Dictionary)["depth"]) + 0.3
	var dug: Vector3 = _lowest_ground(Heightfield.from_dict(deeper), _inside())
	assert_true(dug.y < low.y - 0.1, "a basin dug 0.3 m deeper is seen as deeper (%.2f against %.2f)" % [dug.y, low.y])
	assert_true(dug.y - sea < SEA_CLEARANCE, "and is caught: %.2f m of clearance is under the margin" % (dug.y - sea))
	var risen: Dictionary = _area.duplicate(true)
	risen["sea_level"] = sea + 0.2
	var tide: Heightfield = Heightfield.from_dict(risen)
	var tide_clear: float = _lowest_ground(tide, _inside()).y - tide.sea_level()
	assert_true(tide_clear < SEA_CLEARANCE, "a sea_level raised 0.2 m is caught too (%.2f m of clearance)" % tide_clear)
	# And the edit that touches neither the ground nor sea_level: the row's own level, raised 0.2 m.
	var rows: Array = Water.waters_of(AREA).duplicate(true)
	for raw: Variant in rows:
		if str((raw as Dictionary).get("kind", "")) == "sea":
			(raw as Dictionary)["level"] = float((raw as Dictionary)["level"]) + 0.2
	var swollen: Water = _water()
	swollen.set_ground(_hf)
	swollen.rebuild(rows)
	assert_false(is_equal_approx(swollen.sea_level(), _hf.sea_level()), "a sea row raised 0.2 m is seen to have left sea_level behind")
	assert_true(low.y - swollen.sea_level() < SEA_CLEARANCE, "and is caught by the margin (%.2f m of clearance)" % (low.y - swollen.sea_level()))


func test_the_hearth_is_dry_under_a_sea_that_knows_its_ground() -> void:
	# Built the way the level builds it (auto_build calls build_area), so this is the game's own sea.
	var water: Water = _water()
	water.build_area(AREA)
	assert_true(bool(water.stats()["sea"]), "the Vale's water has a sea in it")
	var seen: Dictionary = _hearth_census(water)
	assert_true(int(seen["points"]) > 500, "the stair and the chamber floor were walked (%d points)" % int(seen["points"]))
	assert_eq(int(seen["wet"]), 0, "there is no water anywhere over the Hearth's stair or its floor")
	assert_eq(float(seen["deepest"]), -INF, "so feet on the chamber floor, 5 m under the pond, have no depth at all")
	assert_eq(int(seen["worst_band"]), int(PlayerSwim.Band.WALK), "and the whole way down is a walk")
	assert_eq(water.surface_level_at(0.0, 0.0), -INF, "the chamber's own position, the pond's centre, is dry")
	# Negative control: the old global rule, a sea that has not been told its ground. It must be SEEN to
	# flood the same room, or the census above could not have failed.
	var unbounded: Water = _water()
	unbounded.rebuild(Water.waters_of(AREA))
	var flooded: Dictionary = _hearth_census(unbounded)
	assert_eq(int(flooded["wet"]), int(seen["points"]), "a sea that is everywhere IS seen to stand over every point of the Hearth")
	assert_true(float(flooded["deepest"]) > 4.0, "and to put %.2f m of it over the chamber floor" % float(flooded["deepest"]))
	assert_eq(int(flooded["worst_band"]), int(PlayerSwim.Band.SWIM), "which is a swim, and then a drowning, in the room the game ends in")
	assert_true(is_equal_approx(unbounded.surface_level_at(0.0, 0.0), _hf.sea_level()), "the old rule reads sea level at the pond's centre")
	# The same node told its ground afterwards dries out: set_ground is the other way in.
	unbounded.set_ground(_hf)
	assert_eq(int(_hearth_census(unbounded)["wet"]), 0, "handing that sea the heightfield dries the Hearth")


func test_the_sea_is_still_the_sea_wherever_the_ground_is_below_it() -> void:
	# The other half of the rule, and the control on "dry": a bound that dried everything would pass above.
	var water: Water = _water()
	water.build_area(AREA)
	var sea: float = _hf.sea_level()
	for at: Vector2 in [Vector2(0.0, -900.0), Vector2(-1000.0, -1000.0), Vector2(640.0, 640.0)]:
		var ground: float = _hf.height_at(at.x, at.y)
		assert_true(ground < sea, "the seabed at %s is under the sea (%.1f)" % [at, ground])
		assert_true(is_equal_approx(water.surface_level_at(at.x, at.y), sea), "and the sea stands over it at %s" % at)
		assert_eq(int(PlayerSwim.band_for(water.depth_at(at.x, ground, at.y), true, false)), int(PlayerSwim.Band.SWIM), "deep enough to swim")
	# Every island: wet wherever its ground is under the sea, dry wherever it is not, point for point. The
	# Farrow's drowned lagoon is the case that matters -- land that lies inside an island and below the sea.
	var wet: int = 0
	var dry: int = 0
	var wrong: int = 0
	var lagoon: int = 0
	for island: Dictionary in _hf.islands():
		var centre: Vector2 = island["centre"]
		var radius: float = float(island["radius"])
		var x: float = centre.x - radius
		while x <= centre.x + radius:
			var z: float = centre.y - radius
			while z <= centre.y + radius:
				var ground: float = _hf.height_at(x, z)
				var surface: float = water.surface_level_at(x, z)
				if ground < sea:
					wet += 1
					wrong += 0 if is_equal_approx(surface, sea) else 1
					if str(island["name"]) == "farrow" and Vector2(x, z).distance_to(centre) < radius * 0.6:
						lagoon += 1
				else:
					dry += 1
					# The Sallow is a marsh: its own standing water (-3.9) lies over ground that is above the sea.
					wrong += 0 if surface == -INF or is_equal_approx(surface, -3.9) else 1
				z += 4.0
			x += 4.0
	assert_true(wet > 100 and dry > 100, "the islands have ground both under the sea and over it (%d under, %d over)" % [wet, dry])
	assert_eq(wrong, 0, "and the sea is over exactly the ground that is below it")
	assert_true(lagoon > 20, "the Farrow's lagoon, inside the island, is still drowned (%d points under the sea)" % lagoon)
	# A river over the sea keeps its own level whether or not the ground under it is below the sea.
	var first: Array = ((_area["waters"] as Array)[0] as Dictionary)["points"][0]
	assert_true(is_equal_approx(water.surface_level_at(float(first[0]), float(first[1])), float(first[2])), "and the river still runs at its own level")


func test_the_sea_plane_is_not_drawn_inside_the_vale() -> void:
	# S0-W3. What this can and cannot see: the runner is headless and has no renderer, so no shader is
	# compiled and no pixel is drawn here. It pins the RULE'S INPUTS -- the radius, that it reaches the sea's
	# material and no other, and that the shader's text still holds the uniforms and the discard -- and
	# nothing about what is on the screen. The drawing itself is the owner's eye, in the export.
	var water: Water = _water()
	water.build_area(AREA)
	var radius: float = water.dry_radius()
	assert_true(is_equal_approx(radius, _inside()), "the dry disc is the heightfield's own line, coast_from less the ridge wobble (%.1f against %.1f)" % [radius, _inside()])
	assert_true(is_equal_approx(radius, 526.0), "which in the Vale is the 526 m its data promises is untouched by the sea (%.1f)" % radius)
	var islands: GDScript = load("res://tests/test_w22_islands.gd")
	var ridge: float = float(islands.get_script_constant_map()["RIDGE"])
	assert_true(radius >= ridge and radius - ridge <= absf(float((_area["ridge"] as Dictionary)["wobble"])),
			"and the byte-identical Vale of test_w22_islands (r <= %.0f) lies wholly inside it, no more than the wobble short of its edge" % ridge)
	var sea_mesh: MeshInstance3D = water.get_node_or_null("Water_sea") as MeshInstance3D
	var river_mesh: MeshInstance3D = water.get_node_or_null("Water_river") as MeshInstance3D
	assert_not_null(sea_mesh, "the sea has a plane")
	assert_not_null(river_mesh, "the river has a sheet")
	if sea_mesh == null or river_mesh == null:
		return
	var sea_mat: ShaderMaterial = sea_mesh.material_override as ShaderMaterial
	var river_mat: ShaderMaterial = river_mesh.material_override as ShaderMaterial
	assert_not_null(sea_mat, "the sea plane wears the water shader, not the fallback (which cannot discard)")
	assert_not_null(river_mat, "and so does the river")
	if sea_mat == null or river_mat == null:
		return
	assert_true(is_equal_approx(float(sea_mat.get_shader_parameter(&"dry_radius")), radius), "the radius reaches the sea's material (%s)" % str(sea_mat.get_shader_parameter(&"dry_radius")))
	assert_eq(sea_mat.get_shader_parameter(&"dry_centre"), Vector2.ZERO, "centred on the Vale's origin")
	assert_true(sea_mat != river_mat, "the sea's material is its own")
	assert_eq(sea_mat.shader, river_mat.shader, "the same shader as the river")
	assert_null(river_mat.get_shader_parameter(&"dry_radius"), "and the river, which runs inside the disc, is cut by nothing")
	var code: String = sea_mat.shader.code
	assert_true(code.contains("uniform float dry_radius = 0.0;"), "the shader declares dry_radius, defaulting to no disc")
	assert_true(code.contains("uniform vec2 dry_centre"), "and dry_centre")
	assert_true(code.contains("distance(world_pos.xz, dry_centre) < dry_radius") and code.contains("discard;"), "and discards the fragments inside it, in world XZ")
	# Controls: a sea with no ground has no disc (so the number above is not a constant that is always
	# set), and telling it its ground afterwards cuts one.
	var bare: Water = _water()
	bare.rebuild(Water.waters_of(AREA))
	var bare_mat: ShaderMaterial = (bare.get_node("Water_sea") as MeshInstance3D).material_override as ShaderMaterial
	assert_true(is_zero_approx(float(bare_mat.get_shader_parameter(&"dry_radius"))), "a sea that was never told its ground cuts no disc")
	bare.set_ground(_hf)
	assert_true(is_equal_approx(float(bare_mat.get_shader_parameter(&"dry_radius")), radius), "and set_ground cuts it")
