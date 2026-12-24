extends RefCounted
## What each piece of a layout stands beside (G-KIT), worked out once per layout so a wall knows which of its ends
## are real corners and which are only the joint to the next module, whether its top is bare, whether it stands on
## the ground, and whether a stair or a doorway is close enough that nothing may lie at its foot. Drawing only:
## collision never reads it.
##
## {base: how high the piece stands above the site's floor, deep: it belongs to a buried room,
## l, r: that end stands free, top: nothing rests on it, ground: it starts at the floor, tight: keep the foot clear,
## corner_l, corner_r: that end meets another wall's end at a right angle and this wall lays the corner stones, as
## Vector3(how far past this end the other wall's outer face lies, its half thickness, the side it runs to)}

const WALLS: Array[String] = ["wall", "broken_wall", "arch", "lean_wall"]
const SOLID: Array[String] = ["wall", "broken_wall", "arch", "lean_wall", "block", "pillar", "gable", "buttress",
	"floor_slab", "pitched_roof", "collapsed_roof", "lean_roof", "timber_frame", "stairs"]
## What asks: the rest is drawn the same wherever it stands.
const ASKS: Array[String] = ["wall", "broken_wall", "arch", "lean_wall", "block", "pillar", "buttress", "stairs"]
const NEAR := 0.07
## Whatever starts lower than this is under the ground.
const BURIED := -2.0
const CLEAR := 1.6


## `indoors`: the whole layout is the inside of something (`"indoors": true` in the file) and grows no moss.
static func of(entries: Array, indoors: bool = false) -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	var mine: Array[Dictionary] = []
	var flat := PackedVector2Array()
	var reach := PackedFloat32Array()
	for entry: Variant in entries:
		var first: Dictionary = {}
		if entry is Dictionary and SOLID.has(str((entry as Dictionary).get("kind", ""))):
			var small: bool = false
			for at: Transform3D in StructureBuilder.placements_of(entry):
				var box: Dictionary = _box(entry, at)
				if first.is_empty():
					first = box
					# Merlons and the like bear on nothing that should change for them.
					small = str(box["kind"]) == "block" and float(box["reach"]) < 0.9
				if small:
					break
				box["index"] = boxes.size()
				boxes.append(box)
				flat.append(_flat((box["at"] as Transform3D).origin))
				reach.append(box["reach"])
		mine.append(first if not first.is_empty() and ASKS.has(str(first["kind"])) else {})
	var out: Array[Dictionary] = []
	var rooms: bool = entries.any(func(e: Variant) -> bool: return _kind(e) == "floor_slab" and _base(e) < BURIED)
	for e: int in mine.size():
		var box: Dictionary = mine[e]
		if box.is_empty():
			out.append({"base": _base(entries[e]), "deep": indoors or _deep(entries[e], rooms)})
			continue
		var here: Vector2 = _flat((box["at"] as Transform3D).origin)
		var far: float = float(box["reach"]) + (CLEAR if WALLS.has(str(box["kind"])) else NEAR * 2.0)
		var around: Array[Dictionary] = []
		for i: int in flat.size():
			if here.distance_to(flat[i]) < reach[i] + far:
				around.append(boxes[i])
		var found: Dictionary = _look_around(box, around)
		found["base"] = _base(entries[e])
		found["deep"] = indoors or _deep(entries[e], rooms)
		out.append(found)
	return out


static func _kind(entry: Variant) -> String:
	return str((entry as Dictionary).get("kind", "")) if entry is Dictionary else ""


## Bridges and houses stand on blocks that go down into the ground; a lone block is a footing, not a room.
static func _deep(entry: Variant, rooms: bool) -> bool:
	return _base(entry) < BURIED and (rooms or _kind(entry) != "block")


## Height of an entry's first copy above the site's floor.
static func _base(entry: Variant) -> float:
	if not entry is Dictionary:
		return 0.0
	var at: Variant = (entry as Dictionary).get("at", null)
	var copies: Variant = (entry as Dictionary).get("repeat", null)
	if copies is Array and not (copies as Array).is_empty():
		at = copies[0]
	return float(at[1]) if at is Array and (at as Array).size() > 2 else 0.0


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func _box(entry: Dictionary, at: Transform3D) -> Dictionary:
	var p: Dictionary = entry.get("params", {})
	var kind: String = str(entry["kind"])
	var hx: float = float(p.get("w", 2.0 * float(p.get("radius", 0.5)))) * 0.5
	var hz: float = float(p.get("t", 0.5)) * 0.5
	var h: float = float(p.get("h", 3.0))
	var centre: Vector3 = at.origin
	match kind:
		"block", "timber_frame":
			hz = float(p.get("d", 1.0)) * 0.5
		"floor_slab":
			hz = float(p.get("d", 4.0)) * 0.5
			h = float(p.get("t", 0.3))
		"pitched_roof", "collapsed_roof", "lean_roof":
			hz = float(p.get("d", 4.0)) * 0.5
			h = float(p.get("rise", p.get("drop", 1.0)))
			if kind == "lean_roof":
				centre.y -= h
		"pillar":
			hz = hx
		"gable":
			h = float(p.get("rise", 2.0))
		"buttress":
			hz = float(p.get("depth", 1.2)) * 0.5
			centre += at.basis.z * hz
		"stairs":
			h = float(p.get("rise", 2.0))
			hz = h / float(p.get("riser", 0.25)) * float(p.get("tread", 0.35)) * 0.5
			centre -= at.basis.z * hz
	var door: bool = kind == "arch" or (p.get("opening", null) is Dictionary and float((p["opening"] as Dictionary).get("sill", 0.0)) < 0.3)
	return {"kind": kind, "at": Transform3D(at.basis, centre), "inv": Transform3D(at.basis, centre).affine_inverse(),
			"hx": hx, "hz": hz, "h": h, "reach": Vector2(hx, hz).length(), "passage": kind == "stairs" or door, "index": 0}


static func _look_around(box: Dictionary, boxes: Array[Dictionary]) -> Dictionary:
	var at: Transform3D = box["at"]
	var hx: float = box["hx"]
	var hz: float = box["hz"]
	var h: float = box["h"]
	var out: Dictionary = {"l": false, "r": false, "top": true, "ground": at.origin.y < 0.31 and at.origin.y > -0.6, "tight": false}
	var wall: bool = WALLS.has(str(box["kind"]))
	var left: Vector3 = at * Vector3(-hx - NEAR, h * 0.3, 0.0)
	var right: Vector3 = at * Vector3(hx + NEAR, h * 0.3, 0.0)
	var tops: Array[Vector3] = [at * Vector3(0.0, h + NEAR, 0.0), at * Vector3(-hx * 0.7, h + NEAR, 0.0), at * Vector3(hx * 0.7, h + NEAR, 0.0)]
	out["l"] = wall
	out["r"] = wall
	for other: Dictionary in boxes:
		if is_same(other, box):
			continue
		var to: Vector3 = (other["at"] as Transform3D).origin - at.origin
		var apart: float = Vector2(to.x, to.z).length() - float(other["reach"]) - float(box["reach"])
		if apart > CLEAR:
			continue
		if wall and other["passage"] and absf(to.y) < h:
			out["tight"] = true
		if apart > NEAR * 2.0:
			continue
		if wall:
			for side: float in [-1.0, 1.0]:
				var end: String = "l" if side < 0.0 else "r"
				if not _holds(other, left if side < 0.0 else right):
					continue
				out[end] = false
				if WALLS.has(str(other["kind"])):
					var corner: Vector3 = _corner(box, other, side)
					if corner != Vector3.ZERO:
						out["corner_" + end] = corner
		if out["top"]:
			for q: Vector3 in tops:
				if _holds(other, q):
					out["top"] = false
					break
	return out


## Two walls that both stop on each other's centre line leave a square notch at the outer corner of the massing.
## ZERO when there is none, or when the other wall is the one to fill it.
static func _corner(box: Dictionary, other: Dictionary, side: float) -> Vector3:
	var at: Transform3D = box["at"]
	var to: Transform3D = other["at"]
	if absf(at.basis.x.dot(to.basis.x)) > 0.1:
		return Vector3.ZERO
	var mine_first: bool = int(box["index"]) < int(other["index"])
	var broken: bool = str(box["kind"]) == "broken_wall"
	if broken != (str(other["kind"]) == "broken_wall"):
		mine_first = not broken
	if not mine_first:
		return Vector3.ZERO
	var end: Vector3 = (other["inv"] as Transform3D) * (at * Vector3(side * float(box["hx"]), 0.0, 0.0))
	var past: float = float(other["hx"]) - absf(end.x)
	if past < -0.02 or past > float(box["hz"]) - 0.03:
		return Vector3.ZERO
	var out: float = float(other["hz"]) - end.z * signf((at.basis.x * side).dot(to.basis.z))
	if out < 0.03:
		return Vector3.ZERO
	return Vector3(out, other["hz"], signf((to.origin - at.origin).dot(at.basis.z)))


static func _holds(box: Dictionary, q: Vector3) -> bool:
	var p: Vector3 = (box["inv"] as Transform3D) * q
	return absf(p.x) <= float(box["hx"]) + 0.01 and absf(p.z) <= float(box["hz"]) + 0.01 and p.y > -0.02 and p.y < float(box["h"]) + 0.02
