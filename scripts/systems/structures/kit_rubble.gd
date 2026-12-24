extends RefCounted
## What time has done to a wall (G-KIT): torn ends and crests, footings laid bare, and what fell lying at the foot.
## Fallen stones reach SPILL from the face, or TIGHT where a stair or a doorway is near.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const KitRound := preload("res://scripts/systems/structures/kit_skin_round.gd")
const SPILL := 0.28
const TIGHT := 0.1


## A torn end: every other course still holds a stone that used to reach into the next stretch of wall.
static func toothing(s: KitSkin, x: float, side: float, top: float, hz: float) -> void:
	var y: float = 0.0
	while y < top - 0.15:
		var tall: float = s.rng.randf_range(0.2, 0.34)
		for face: float in [-1.0, 1.0]:
			if s.rng.randf() < 0.72:
				var deep: float = s.rng.randf_range(0.3, 0.5)
				var wide: float = minf(hz * s.rng.randf_range(0.7, 1.05), 0.55)
				s.stone(turned(s, 0.08), Vector3(x + side * (s.rng.randf_range(-0.05, 0.08) - deep * 0.5), y + tall * 0.5,
						face * (hz + s.rng.randf_range(-0.03, 0.025) - wide * 0.5)), Vector3(deep, tall, wide))
		y += tall


## Rough foundation stones showing along the foot, half in the ground.
static func footing(s: KitSkin, hx: float, hz: float, door: Rect2, base_out: float) -> void:
	for face: float in [-1.0, 1.0]:
		var x: float = -hx
		while x < hx - 0.1:
			var wide: float = minf(s.rng.randf_range(0.3, 0.8), hx - x)
			var clear: bool = door.size.x <= 0.0 or door.position.y > 0.3 or x > door.end.x or x + wide < door.position.x
			if clear and s.rng.randf() < 0.6:
				var show: float = s.rng.randf_range(0.06, 0.24)
				var out: float = minf(base_out + s.rng.randf_range(0.02, 0.07), 0.15)
				s.stone(Basis(Vector3.UP, s.rng.randf_range(-0.06, 0.06)), Vector3(x + wide * 0.5, show - 0.2, face * (hz + out - 0.14)),
						Vector3(wide, 0.4, 0.28), -1.0, 0.2)
			x += wide


## What came down lies at the foot, on both sides, thickest under the lowest part of the crest.
static func fallen(s: KitSkin, hx: float, hz: float, reach: float) -> void:
	for _i: int in mini(34, roundi(hx * 2.0 * 1.7)):
		var x: float = lerpf(-hx, hx, sqrt(s.rng.randf()))
		var size: Vector3 = lump(s, 0.12, 0.42) if reach > 0.2 else lump(s, 0.08, 0.16)
		var half: float = maxf(size.x, size.z) * 0.6
		var z: float = hz + reach - half - s.rng.randf_range(0.0, 0.08)
		s.stone(turned(s, 0.7), Vector3(x, size.y * s.rng.randf_range(0.12, 0.45), z * (1.0 if s.rng.randf() < 0.5 else -1.0)), size, -1.0, s.rng.randf_range(0.0, 0.4))


static func crest_at(tops: PackedFloat32Array, f: float) -> float:
	var at: float = f * float(tops.size()) - 0.5
	var i: int = clampi(floori(at), 0, tops.size() - 1)
	var j: int = mini(i + 1, tops.size() - 1)
	return lerpf(tops[i], tops[j], clampf(at - float(i), 0.0, 1.0))


## One course at a time: stones still bedded along the torn edge, a gap where one is gone, sometimes a second
## stone left standing on the first. Their outer faces stay in the wall's plane; that is what reads as masonry.
static func crest_stones(s: KitSkin, crest: PackedFloat32Array, hx: float, hz: float, face: float) -> void:
	var x: float = -hx
	var deep_max: float = minf(2.0 * hz * 1.02, 0.5) if hz > 0.15 else 2.0 * hz * 1.05
	while x < hx - 0.08:
		var wide: float = minf(s.rng.randf_range(0.2, 0.56), hx - x)
		if s.rng.randf() < 0.84:
			var y: float = minf(along(crest, (x + hx) / (2.0 * hx)), along(crest, (x + wide + hx) / (2.0 * hx)))
			var tall: float = s.rng.randf_range(0.11, 0.24)
			var deep: float = deep_max * s.rng.randf_range(0.7, 1.0)
			var z: float = face * (hz + s.rng.randf_range(-0.03, 0.025) - deep * 0.5)
			var bed: float = y + tall * s.rng.randf_range(0.1, 0.42)
			s.stone(turned(s, 0.05 if s.rng.randf() < 0.8 else 0.2), Vector3(x + wide * 0.5, bed, z), Vector3(wide, tall, deep), -1.0, 0.12)
			if s.rng.randf() < 0.36 and y > 0.6:
				var up: float = s.rng.randf_range(0.1, 0.22)
				s.stone(turned(s, 0.16), Vector3(x + wide * 0.5, bed + (tall + up) * 0.48, z),
						Vector3(wide * s.rng.randf_range(0.55, 0.9), up, deep * 0.85), -1.0, 0.2)
		x += wide


## The rubble core of a thick wall, showing between its two faces.
static func crest_heart(s: KitSkin, crest: PackedFloat32Array, hx: float, hz: float) -> void:
	var inner: float = hz - 0.2
	for _i: int in mini(44, roundi(4.0 * hx * inner * 1.3)):
		var x: float = s.rng.randf_range(-hx + 0.15, hx - 0.15)
		s.stone(turned(s, 0.8), Vector3(x, along(crest, (x + hx) / (2.0 * hx)) + s.rng.randf_range(-0.04, 0.05), s.rng.randf_range(-inner, inner)),
				lump(s, 0.18, 0.42), -1.0, 0.3)


static func along(crest: PackedFloat32Array, f: float) -> float:
	var at: float = clampf(f, 0.0, 1.0) * float(crest.size() - 1)
	var i: int = mini(floori(at), crest.size() - 2)
	return lerpf(crest[i], crest[i + 1], at - float(i))


static func turned(s: KitSkin, most: float) -> Basis:
	return Basis.from_euler(Vector3(s.rng.randf_range(-most, most), s.rng.randf_range(-most, most) * (1.0 if most < 0.3 else 4.0), s.rng.randf_range(-most, most)))


static func lump(s: KitSkin, lo: float, hi: float) -> Vector3:
	var a: float = s.rng.randf_range(lo, hi)
	return Vector3(a, a * s.rng.randf_range(0.5, 0.8), a * s.rng.randf_range(0.65, 1.0))


## A bed of live coals raked into a low uneven heap `r` metres across its middle, thinning to single coals at the rim.
static func coals(r: float, count: int, seed: int, name: String) -> Dictionary:
	var forms: GDScript = load("res://scripts/systems/structures/kit_forms.gd")
	var b := StructureKit.builder("stone", name)
	var s: KitSkin = forms.skin("coals%s%d" % [name, seed])
	var tall: float = r * 0.16
	KitRound.lathe(s, Transform3D.IDENTITY, PackedVector2Array([Vector2(r * 0.82, -0.05), Vector2(r * 0.55, tall * 0.55), Vector2(0.02, tall)]), 11,
			KitSkin.MASONRY_UV, 1.0)
	for _i: int in count:
		var a: float = s.rng.randf() * TAU
		var out: float = pow(s.rng.randf(), 0.62)
		var bed: float = tall * maxf(0.0, 1.0 - out * 1.15)
		var size: Vector3 = lump(s, 0.09, 0.27) * (1.0 - out * 0.35)
		s.stone(turned(s, 0.9), Vector3(cos(a) * out * r, bed + size.y * s.rng.randf_range(0.05, 0.4), sin(a) * out * r), size)
	b.add_box(Transform3D(Basis.IDENTITY, Vector3(0.0, tall * 0.4, 0.0)), Vector3(r * 1.3, tall * 0.8, r * 1.3))
	return forms.piece("coals", b, [[s, "ember"]], [{"at": [0.0, tall + 0.3, 0.0], "energy": 1.6 + r, "range": 3.0 + r * 3.0,
			"flame": 0.0, "flicker": 0.12, "day": 0.5, "cull": 70.0}])
