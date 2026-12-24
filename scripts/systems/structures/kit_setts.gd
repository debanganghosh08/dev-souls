extends RefCounted
## A round court of setts, for a village fire: rings of small stones on a bed of trodden earth, worn hollow
## where people walk and giving out raggedly at the rim, where the grass takes over. Same contract as
## kit_burial.gd; the chain goes on to kit_home.gd and ends there.

const KitSkin := preload("res://scripts/systems/structures/kit_skin.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Home := preload("res://scripts/systems/structures/kit_home.gd")
const PITCH := 0.33
const DEEP := 0.16


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	if kind != "setts":
		return Home.make(kind, p, name)
	return setts(Forms.f(p, "radius", 4.0), Forms.f(p, "foot", 2.0), int(p.get("seed", 1)), name)


## `foot` metres of footing go down under it, for ground that falls away. The top is y = 0, give or take a finger.
static func setts(radius: float, foot: float, seed: int, name: String) -> Dictionary:
	var b := StructureKit.builder("stone", name)
	# Two boxes a quarter turn apart make the eight-sided floor that is walked on.
	var side: float = radius * 1.84
	for k: int in 2:
		b.add_box(Transform3D(Basis(Vector3.UP, PI * 0.25 * float(k)), Vector3(0.0, -foot * 0.5, 0.0)), Vector3(side * (1.0 if k == 0 else 0.98), foot, side))
	var stones: KitSkin = Forms.skin("setts%s%d" % [name, seed])
	var earth: KitSkin = Forms.skin("settsbed" + name)
	Forms.Round.lathe(earth, Transform3D.IDENTITY, PackedVector2Array([Vector2(radius * 0.99, -foot), Vector2(radius * 0.99, -0.13),
			Vector2(radius * 0.93, -0.035)]), 28, KitSkin.DRESSED, 1.0)
	var rng: RandomNumberGenerator = stones.rng
	var rings: int = int((radius + PITCH * 0.6) / PITCH)
	for i: int in rings:
		var r: float = PITCH * (float(i) + 0.5)
		var n: int = maxi(3, roundi(TAU * r / (PITCH * 1.18)))
		var turn: float = rng.randf() * TAU
		var rim: float = smoothstep(radius - PITCH * 3.2, radius + PITCH * 0.4, r)
		for k: int in n:
			if rng.randf() < rim * 0.72:
				continue
			var a: float = turn + TAU * (float(k) + rng.randf_range(-0.09, 0.09)) / float(n)
			var out: float = r + rng.randf_range(-0.025, 0.025) + rim * rng.randf_range(-0.05, 0.12)
			# Trodden hollow halfway out, heaved and sunk at the rim.
			var top: float = rng.randf_range(-0.012, 0.014) - 0.02 * sin(PI * clampf(r / radius, 0.0, 1.0)) - rim * rng.randf_range(0.0, 0.07)
			var lean: float = 0.035 + rim * 0.09
			var size := Vector3((PITCH - 0.03) * rng.randf_range(0.88, 1.0), DEEP, (TAU * r / float(n) - 0.03) * rng.randf_range(0.86, 1.0))
			var turned := Basis(Vector3.UP, -a) * Basis.from_euler(Vector3(rng.randf_range(-lean, lean), 0.0, rng.randf_range(-lean, lean)))
			stones.stone(turned, Vector3(cos(a) * out, top - DEEP * 0.5, sin(a) * out), size, rng.randf_range(0.3, 0.66), rim * rng.randf_range(0.1, 0.7))
	return Forms.piece("setts", b, [[stones, "paving"], [earth, "soil"]])
