extends RefCounted
## What tests/test_s2f_causeway.gd and tests/test_s2f_village.gd both need to know about the Farrow (S2-F1):
## its sites, where each stands, and every piece of a layout as a box in its site's own space. Not a test
## (the runner takes test_*.gd): a helper the two files preload. Boxes are the kit's own extents read from
## the layout's params; a piece turned 90 degrees swaps its two flat extents, and nothing here is turned by
## anything else (tests/test_s2f_village.gd asserts that of the layouts it measures).

const VALE := "res://data/areas/vale.json"
const FILE := "vale_farrow.json"
const ISLAND := "farrow"
const Climb := preload("res://scripts/systems/player_climb.gd")
## The player's capsule (scenes/player/player.tscn) and CharacterBody3D's default floor_max_angle.
const BODY_RADIUS := 0.35
const MAX_WALK_DEG := 45.0
const SOLID: Array[String] = ["floor_slab", "block", "wall", "broken_wall", "arch", "pillar", "well"]

var area: Dictionary = {}
var hf: Heightfield
var water: Water
var sites: Array[Dictionary] = []
var centre: Vector2
var reach: float = 0.0


func _init() -> void:
	area = JSON.parse_string(FileAccess.get_file_as_string(VALE)) as Dictionary
	hf = Heightfield.from_dict(area)
	water = Water.new()
	water.build_area(VALE)
	for site: Dictionary in SiteRegistry.load_area("vale"):
		if str(site.get("_file", "")) == FILE:
			sites.append(site)
	for row: Dictionary in hf.islands():
		if str(row["name"]) == ISLAND:
			centre = row["centre"]
			reach = float(row["radius"]) + float(row["shore"])


func done() -> void:
	water.free()


func site(id: String) -> Dictionary:
	for s: Dictionary in sites:
		if str(s["id"]) == id:
			return s
	return {}


func xf(s: Dictionary) -> Transform3D:
	return SiteRegistry.site_transform(s, Settlements.ground_height(s, hf, 1.0))


func layout_of(s: Dictionary) -> Dictionary:
	return StructureBuilder.load_layout(str(s.get("layout", "")))


func layout_name(s: Dictionary) -> String:
	return str(s.get("layout", "")).get_file().get_basename()


func h(p: Vector3) -> float:
	return hf.height_at(p.x, p.z)


## Metres of water over the ground at a world point; negative on dry ground.
func depth(x: float, z: float) -> float:
	var level: float = water.surface_level_at(x, z)
	return -INF if level == -INF else level - hf.height_at(x, z)


## Every placement of every solid piece of a layout as a box in layout space:
## {name, kind, cx, cz, hx, hz, y0, y1, low}; `low` is the least height a broken wall can stand to (the kit's own
## floor: keep x 0.78 of its height), y1 for anything whole. Flights that reach for the ground are left out.
func boxes(layout: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in layout.get("pieces", []):
		var e: Dictionary = raw
		var kind: String = str(e.get("kind", ""))
		if not SOLID.has(kind) or e.has("reach"):
			continue
		var p: Dictionary = e.get("params", {})
		var half := Vector2(float(p.get("w", 0.0)), float(p.get("d", p.get("t", 0.5)))) * 0.5
		var tall: float = float(p.get("t", 0.3)) if kind == "floor_slab" else float(p.get("h", 1.0))
		if kind == "pillar" or kind == "well":
			half = Vector2.ONE * float(p.get("radius", 0.9))
		for t: Transform3D in StructureBuilder.placements_of(e):
			var turned: bool = absf(absf(t.basis.x.z) - 1.0) < 0.01
			out.append({"name": str(e.get("name", "")), "kind": kind, "cx": t.origin.x, "cz": t.origin.z,
					"hx": half.y if turned else half.x, "hz": half.x if turned else half.y, "y0": t.origin.y,
					"y1": t.origin.y + tall, "low": t.origin.y + (maxf(0.3, tall * float(p.get("keep", 0.4)) * 0.78) if kind == "broken_wall" else tall)})
	return out


## Flat distance from a layout-space point to a box; 0 inside it.
static func box_gap(b: Dictionary, x: float, z: float) -> float:
	return Vector2(maxf(absf(x - float(b["cx"])) - float(b["hx"]), 0.0), maxf(absf(z - float(b["cz"])) - float(b["hz"]), 0.0)).length()


## Whether some box of `list` has its top at `y` (5 cm) under the layout-space point.
static func on_top(list: Array[Dictionary], x: float, y: float, z: float) -> bool:
	for b: Dictionary in list:
		if absf(float(b["y1"]) - y) <= 0.05 and box_gap(b, x, z) <= 0.0 and str(b["kind"]) in ["floor_slab", "block"]:
			return true
	return false


## Why the player's capsule cannot stand at layout-space `p`, or "": a top under the whole of it, and nothing
## that rises through that level (a parapet, a wall) inside its radius.
func blocked(list: Array[Dictionary], p: Vector3) -> String:
	for k: int in 9:
		var rim: Vector3 = p if k == 8 else p + Vector3(cos(float(k) * TAU / 8.0), 0.0, sin(float(k) * TAU / 8.0)) * BODY_RADIUS
		if not on_top(list, rim.x, p.y, rim.z):
			return "no deck under the capsule's rim at %s" % str(rim.snapped(Vector3.ONE * 0.01))
	for b: Dictionary in list:
		if float(b["y0"]) < p.y + 1.7 and float(b["y1"]) > p.y + 0.05 and box_gap(b, p.x, p.z) < BODY_RADIUS:
			return "%s stands %.2f m from the capsule's axis" % [b["name"], box_gap(b, p.x, p.z)]
	return ""


## The site's ladder props as PlayerClimb paths in world space, each with its id, its spec and `out`, the
## flat unit vector from the rungs toward the climber.
func ladders(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: Transform3D = xf(s)
	for raw: Variant in s.get("props", []):
		if not str((raw as Dictionary).get("scene", "")).ends_with("ladder.tscn"):
			continue
		var node: Node3D = Settlements.spawn_prop(raw) as Node3D
		var spec: Dictionary = node.call(&"spec")
		var path: Dictionary = Climb.path_from(t * node.transform, float(spec["h"]), float(spec["lean"]), float(spec["landing"]))
		var n: Vector3 = path["normal"]
		path["out"] = Vector3(n.x, 0.0, n.z).normalized()
		path["spec"] = spec
		path["id"] = str(node.get(&"id"))
		out.append(path)
		node.free()
	return out


## First fault walking the ground in a straight line from `a` to `b`, or "": no steeper than a walk, and
## never lower than `floor_y`.
func ground_fault(a: Vector2, b: Vector2, floor_y: float) -> String:
	var steps: int = maxi(1, ceili(a.distance_to(b) / 0.5))
	for i: int in steps + 1:
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		if hf.height_at(p.x, p.y) < floor_y:
			return "ground %.2f at %s" % [hf.height_at(p.x, p.y), str(p)]
		if hf.slope_at(p.x, p.y) > MAX_WALK_DEG:
			return "too steep at %s (%.1f deg)" % [str(p), hf.slope_at(p.x, p.y)]
	return ""


## tests/test_s1c_berths.gd's two measures, copied as tests/test_s2k_landing.gd copies them: (keel and bow
## probe, shallowest hull corner), and the metres abeam to ground a body walks on without a swim on the way.
func hull_depths(at: Vector2, yaw: float, hull: Vector3, probe_ahead: float) -> Vector2:
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-dir.y, dir.x)
	var bow: Vector2 = at + dir * (hull.z * 0.5 + probe_ahead)
	var corner: float = INF
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var p: Vector2 = at + side * hull.x * sx + dir * hull.z * sz
			corner = minf(corner, depth(p.x, p.y))
	return Vector2(minf(depth(at.x, at.y), depth(bow.x, bow.y)), corner)


func wade_to_shore(at: Vector2, yaw: float, reach: float) -> float:
	var side := Vector2(cos(yaw), -sin(yaw))
	var best: float = INF
	for sgn: float in [-1.0, 1.0]:
		var d: float = 0.0
		while d <= reach:
			var p: Vector2 = at + side * sgn * d
			if depth(p.x, p.y) > Water.SWIM_DEPTH:
				break
			if depth(p.x, p.y) < Water.WADE_DEPTH:
				best = minf(best, d)
				break
			d += 0.25
	return best
