extends RefCounted
## A hoop of worked stone standing on its edge, or a length broken out of one: wedge stones side by side, a raised rim
## inside and out, a channel between them and a diamond boss on every other stone. Drawn round its own middle in
## the XY plane; `from` and `to` are degrees anticlockwise from +X, so an open hoop is one whose ends do not meet.
## A `loose` length is set down by the middle of itself, not the middle of the hoop it came from.

const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")


static func hoop(p: Dictionary, mat: String, name: String) -> Dictionary:
	var r: float = Forms.f(p, "radius", 5.0)
	var w: float = Forms.f(p, "w", 1.2)
	var d: float = Forms.f(p, "d", 1.0)
	var from: float = deg_to_rad(Forms.f(p, "from", 0.0))
	var to: float = deg_to_rad(Forms.f(p, "to", 360.0))
	var b := StructureKit.builder(mat, name)
	var s: KitSkin = Forms.skin("hoop%s%d" % [name, int(p.get("seed", 1))])
	s.units_far = true
	var lie := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(Forms.f(p, "lean", 0.0))) * Basis(Vector3.BACK, deg_to_rad(Forms.f(p, "roll", 0.0))), Vector3.ZERO)
	if bool(p.get("loose", false)):
		var middle: float = (from + to) * 0.5
		lie = lie * Transform3D(Basis.IDENTITY, Vector3(-cos(middle) * r, -sin(middle) * r, 0.0))
	var n: int = maxi(2, roundi((to - from) * r / 1.35))
	var step: float = (to - from) / float(n)
	var whole: bool = to - from > TAU - 0.01
	for k: int in n:
		var a: float = from + step * (float(k) + 0.5)
		# The stones by a break have started to go.
		var slack: float = 0.0 if whole else maxf(0.0, 1.0 - float(mini(k, n - 1 - k)) / 1.6)
		var spin: float = a - PI * 0.5 + s.rng.randf_range(-0.012, 0.012) * (1.0 + slack * 4.0)
		var turn: Basis = lie.basis * Basis(Vector3.BACK, spin)
		var out: float = r + s.rng.randf_range(-0.02, 0.02) * (1.0 + slack * 3.0)
		var off: float = s.rng.randf_range(-0.025, 0.025) * (1.0 + slack * 2.0)
		var tone: float = s.rng.randf_range(0.3, 0.62)
		var moss: float = s.rng.randf_range(0.15, 0.6)
		var mid: Vector3 = lie * Vector3(cos(a) * out, sin(a) * out, off)
		var long: float = step * (r + w * 0.5)
		b.add_box(Transform3D(turn, mid), Vector3(step * r, w, d))
		s.stone(turn, mid, Vector3(long - 0.012, w * 0.94, d * s.rng.randf_range(0.76, 0.8)), tone, moss)
		for rim: float in [-1.0, 1.0]:
			var at: float = out + rim * (w * 0.5 - 0.13)
			var each: float = step * (at + 0.13)
			for half: float in [-0.25, 0.25]:
				if slack > 0.0 and s.rng.randf() < slack * 0.45:
					continue
				var e: float = a + step * half
				s.stone(lie.basis * Basis(Vector3.BACK, e - PI * 0.5), lie * Vector3(cos(e) * at, sin(e) * at, off),
						Vector3(each * 0.5 - 0.01, 0.27, d * s.rng.randf_range(0.98, 1.03)), clampf(tone + s.rng.randf_range(-0.08, 0.12), 0.0, 1.0), moss)
		if k % 2 == 0:
			var boss: float = minf(0.44, w * 0.36)
			s.stone(turn * Basis(Vector3.BACK, PI * 0.25), mid, Vector3(boss, boss, d * 1.02), tone + 0.1, moss * 0.5)
	return Forms.piece("hoop", b, [[s, mat]])
