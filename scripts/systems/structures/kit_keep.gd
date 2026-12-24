extends RefCounted
## The hollow shell of a great keep (kit_gothic.gd's `keep` with a `door`): the lowest stage with a way in, its porch,
## the roof round its hatch, and what all of it collides with. It draws only what is seen from outside. The rooms are a
## second layout (data/structures/castle_morrow_keep.json, pieces of kit_keep_rooms.gd) that stops drawing a few steps
## away, so the tower on the skyline costs what it cost when it was solid.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const DRESSED := KitSkin.DRESSED
## Half the clear width of every room.
const ROOM := 6.6
## Height under the point of the doorway, and how far the porch reaches out from the keep's middle.
const DOOR_H := 3.5
const PORCH := 10.35
const PORCH_W := 4.4
const PORCH_H := 5.2
## Where the last flight comes out on the roof: x, z, w, d.
const HATCH := Rect2(-0.4, 4.75, 4.3, 1.35)


## The lowest stage with a way in through its +Z face: everything Forms.frustum would draw, less the porch.
static func lower_stage(s: KitSkin, half: float, y1: float) -> void:
	var foot: float = half + 1.1
	var up: float = half + 0.5
	var cut: float = PORCH_W * 0.5 - 0.1
	for turn: int in [1, 2, 3]:
		var x := Transform3D(Basis(Vector3.UP, PI * 0.5 * float(turn)), Vector3.ZERO)
		s.quad(x * Vector3(-foot, 0.0, foot), x * Vector3(foot, 0.0, foot), x * Vector3(up, 2.8, up), x * Vector3(-up, 2.8, up))
		s.quad(x * Vector3(-up, 2.8, up), x * Vector3(up, 2.8, up), x * Vector3(up, y1, up), x * Vector3(-up, y1, up))
	var high: float = PORCH_H - 0.2
	s.quad(Vector3(-foot, 0.0, foot), Vector3(-cut, 0.0, foot), Vector3(-cut, 2.8, up), Vector3(-up, 2.8, up))
	s.quad(Vector3(cut, 0.0, foot), Vector3(foot, 0.0, foot), Vector3(up, 2.8, up), Vector3(cut, 2.8, up))
	s.quad(Vector3(-up, 2.8, up), Vector3(-cut, 2.8, up), Vector3(-cut, high, up), Vector3(-up, high, up))
	s.quad(Vector3(cut, 2.8, up), Vector3(up, 2.8, up), Vector3(up, high, up), Vector3(cut, high, up))
	s.quad(Vector3(-up, high, up), Vector3(up, high, up), Vector3(up, y1, up), Vector3(-up, y1, up))


## The porch: one thickness of masonry from the rooms to the curtain wall with a pointed passage through it.
static func porch(s: KitSkin, door: float) -> void:
	var tops := PackedFloat32Array()
	var n: int = 110 # narrow strips: the arch is seen from under it
	for i: int in n:
		var x: float = -PORCH_W * 0.5 + PORCH_W * (float(i) + 0.5) / float(n)
		tops.append(PORCH_H - 1.0 + 1.6 * (1.0 - absf(x) / (PORCH_W * 0.5)))
	var z0: float = ROOM + 0.02
	Forms.screen(s, Forms.at(0.0, 0.0, (z0 + PORCH) * 0.5), PORCH_W, PORCH - z0, 0.0, tops, [[0.0, DOOR_H * 0.5, door, DOOR_H, Forms.LANCET]])
	for side: float in [-1.0, 1.0]:
		var rake: float = atan2(1.6, PORCH_W * 0.5)
		Forms.cbox(s, Transform3D(Basis(Vector3.BACK, side * rake), Vector3(-side * PORCH_W * 0.26, PORCH_H - 0.13, 9.3)),
				Vector3(2.95, 0.16, 2.3), DRESSED, 0.62, true)


## One stage of a corner buttress, [half below, half above, y0, y1], standing on the corner `k` quarter turns round from
## (+x, +z): its two outer faces and as much of its cheeks as the wall does not hide. Nothing of it is in the rooms.
static func corner(s: KitSkin, k: int, half: float, g: Array, mode: float, tone: float) -> void:
	var x := Transform3D(Basis(Vector3.UP, -PI * 0.5 * float(k)), Vector3.ZERO)
	var y0: float = g[2]
	var y1: float = g[3]
	var a0: float = half - float(g[0])
	var a1: float = half - float(g[1])
	var b0: float = half + float(g[0])
	var b1: float = half + float(g[1])
	var c: float = ROOM + 0.4
	s.quad(x * Vector3(a0, y0, b0), x * Vector3(b0, y0, b0), x * Vector3(b1, y1, b1), x * Vector3(a1, y1, b1), mode, tone)
	s.quad(x * Vector3(b0, y0, b0), x * Vector3(b0, y0, a0), x * Vector3(b1, y1, a1), x * Vector3(b1, y1, b1), mode, tone)
	s.quad(x * Vector3(a0, y0, c), x * Vector3(a0, y0, b0), x * Vector3(a1, y1, b1), x * Vector3(a1, y1, c), mode, tone)
	s.quad(x * Vector3(b0, y0, a0), x * Vector3(c, y0, a0), x * Vector3(c, y1, a1), x * Vector3(b1, y1, a1), mode, tone)


## What a body meets of it: the angle outside the walls.
static func corner_body(b: StructureMeshBuilder, k: int, half: float, y1: float) -> void:
	var x := Transform3D(Basis(Vector3.UP, -PI * 0.5 * float(k)), Vector3.ZERO)
	var wall: float = half + 0.8
	var out: float = half + 1.9
	b.add_box(x * Forms.at(half, y1 * 0.5, (wall + out) * 0.5), Vector3(3.8, y1, out - wall))
	b.add_box(x * Forms.at((wall + out) * 0.5, y1 * 0.5, half - 0.55), Vector3(out - wall, y1, 2.7))


## What the hollow keep collides with: four walls a stage, the porch, the roof round its hatch.
static func shell(b: StructureMeshBuilder, half: float, y1: float, y3: float, door: float) -> void:
	for stage: Array in [[0.0, y1, half + 0.8], [y1, y3, half + 0.2]]:
		var lo: float = stage[0]
		var tall: float = float(stage[1]) - lo
		var out: float = stage[2]
		var t: float = out - ROOM
		var mid: float = (out + ROOM) * 0.5
		b.add_box(Forms.at(0.0, lo + tall * 0.5, -mid), Vector3(out * 2.0, tall, t))
		for side: float in [-1.0, 1.0]:
			b.add_box(Forms.at(side * mid, lo + tall * 0.5, 0.0), Vector3(t, tall, ROOM * 2.0))
		if lo > 0.0:
			b.add_box(Forms.at(0.0, lo + tall * 0.5, mid), Vector3(out * 2.0, tall, t))
			continue
		var jamb: float = out - door * 0.5
		for side: float in [-1.0, 1.0]:
			b.add_box(Forms.at(side * (door * 0.5 + jamb * 0.5), tall * 0.5, mid), Vector3(jamb, tall, t))
			var pier: float = (PORCH_W - door) * 0.5
			b.add_box(Forms.at(side * (door + pier) * 0.5, PORCH_H * 0.5, (out + PORCH) * 0.5), Vector3(pier, PORCH_H, PORCH - out))
		b.add_box(Forms.at(0.0, (DOOR_H + tall) * 0.5, mid), Vector3(door, tall - DOOR_H, t))
		b.add_box(Forms.at(0.0, (DOOR_H + PORCH_H) * 0.5, (out + PORCH) * 0.5), Vector3(door, PORCH_H - DOOR_H, PORCH - out))
	for r: Rect2 in roof_rects(half + 0.2):
		b.add_box(Forms.at(r.get_center().x, y3 - 0.2, r.get_center().y), Vector3(r.size.x, 0.4, r.size.y))


## The roof as four rectangles round the hatch.
static func roof_rects(half: float) -> Array[Rect2]:
	return [Rect2(-half, -half, half * 2.0, half + HATCH.position.y), Rect2(-half, HATCH.end.y, half * 2.0, half - HATCH.end.y),
			Rect2(-half, HATCH.position.y, half + HATCH.position.x, HATCH.size.y),
			Rect2(HATCH.end.x, HATCH.position.y, half - HATCH.end.x, HATCH.size.y)]


## The roof as it is walked on, and the kerb of the hatch.
static func roof(s: KitSkin, half: float, y3: float) -> void:
	for r: Rect2 in roof_rects(half):
		Forms.cap(s, Forms.at(r.get_center().x, 0.0, r.get_center().y), r.size * 0.5, y3, KitSkin.MASONRY, 0.25)


## One face of the crown as a run of boxes: a body that leans on the parapet meets what it sees.
static func parapet(b: StructureMeshBuilder, turn: Transform3D, w: float, y3: float, tops: PackedFloat32Array) -> void:
	var sw: float = w / float(tops.size())
	var i: int = 0
	while i < tops.size():
		var n: int = mini(3, tops.size() - i)
		var top: float = INF
		for k: int in n:
			top = minf(top, tops[i + k])
		b.add_box(turn * Forms.at(-w * 0.5 + sw * (float(i) + float(n) * 0.5), (y3 + top) * 0.5, w * 0.5 - 0.65), Vector3(sw * float(n), top - y3, 1.3))
		i += n
