class_name TreeGen
extends RefCounted
## Procedural conifer builder (D-002/D-009, G-TREES). A tree is a SKELETON (a bent, flared trunk plus
## drooping wooden limbs, some forked, some dead and bare) drawn once from the seed, and an EMISSION of
## that skeleton at one of three detail levels:
##   0 near: limb tubes in the trunk surface, many small spray cards fanned along every limb;
##   1 mid:  thick limbs only, a third of the sprays at about twice the size;
##   2 far:  a pole, and crossed cards the length of every other limb.
## Because all levels share the skeleton, the silhouette and mass do not move when Forest switches level.
## Pure: it returns meshes and never touches the scene tree, so the maths runs in the headless test runner.
## Same params + seed => byte-identical geometry: the skeleton comes from one RandomNumberGenerator in a
## fixed order (height and base radius first, so colliders never move), the cards from a second one.
## Card vertex colour: r = shade (dark at the trunk, light at the limb tip), g = per-card random,
## b = wind weight, a = alpha gain (thickens the needles of the enlarged far cards). See twig_card.gdshader.

const MAX_LEAN_DEG := 60.0
const CARD_SALT := 0x2545F491
## Trunk rings crowd toward the ground (t = (i / rings) ^ RING_POWER) so the root flare has geometry.
const RING_POWER := 1.6
const LIMB_UV_TILE := 0.45
const EPS := 0.00001


class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var reach: float = 0.0
	var cap_segments: int = 0
	## Multiplies the card shade (vertex colour r): fewer, larger cards overlap less and would read paler.
	var shade: float = 1.0


## Builds one tree. Returns {"trunk": ArrayMesh (trunk + limbs, bark), "cards": ArrayMesh (0 surfaces when
## no cards), "height": float, "radius": float (crown reach), "collider_radius": float (trunk base radius)}.
static func build(params: Dictionary, seed_value: int) -> Dictionary:
	var p: Dictionary = TreeParams.merge_over_base(params)
	var sk: Dictionary = p["skeleton"] if p.get("skeleton") is Dictionary else p
	var lod: int = clampi(int(p.get("lod", 0)), 0, 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var height: float = maxf(0.01, _pick(p["height"], rng))
	var base_r: float = maxf(0.01, absf(_pick(p["base_radius"], rng)))
	var spine: Dictionary = _spine(p, rng, height, base_r)
	var limbs: Array[Dictionary] = _skeleton(p, sk, rng, spine)
	var bark := Buf.new()
	var apex_ring: int = _trunk(p, spine, lod, bark)
	_limb_meshes(bark, limbs, lod, base_r)
	_trunk_cap(p, spine, bark, apex_ring)
	var cards := Buf.new()
	cards.shade = [1.0, float(p["lod1_shade"]), float(p["lod2_shade"])][lod]
	var crng := RandomNumberGenerator.new()
	crng.seed = seed_value ^ CARD_SALT
	var cells: Array[Dictionary] = _atlas_cells(p)
	if not cells.is_empty() and int(sk["whorls"]) > 0 and int(sk["branches_per_whorl"]) > 0:
		if lod >= 2:
			_far_cards(p, crng, cards, limbs, cells, spine)
		else:
			_spray_cards(p, crng, cards, limbs, cells, spine, lod)
	var card_mesh: ArrayMesh = ArrayMesh.new() if cards.v.is_empty() else _mesh(cards, true)
	return {
		"trunk": _mesh(bark, false), "cards": card_mesh, "height": height,
		"radius": maxf(base_r, cards.reach), "collider_radius": base_r,
	}


static func params_for(archetype: String) -> Dictionary:
	return TreeParams.params_for(archetype)


static func archetypes() -> PackedStringArray:
	return TreeParams.archetypes()


## Params for a cheaper emission of the SAME tree: level 1 mid, level 2 far, level 0 unchanged. The reduced
## whorls / larger card_length describe the emission (fewer, larger cards); the skeleton keeps reading the
## original values from "skeleton", which is why the three levels share one silhouette.
static func lod_params(params: Dictionary, level: int) -> Dictionary:
	var p: Dictionary = TreeParams.merge_over_base(params)
	if level <= 0:
		return p
	if not (p.get("skeleton") is Dictionary):
		p["skeleton"] = {"whorls": p["whorls"], "branches_per_whorl": p["branches_per_whorl"], "card_length": p["card_length"]}
	p["lod"] = mini(level, 2)
	p["whorls"] = int(ceil(float(p["whorls"]) * float(p["lod1_whorl_scale"])))
	p["branches_per_whorl"] = int(ceil(float(p["branches_per_whorl"]) * float(p["lod1_branch_scale"])))
	p["card_length"] = float(p["card_length"]) * float(p["lod1_card_scale"])
	return p


## The trunk as a curve: a straight lean plus a quadratic bend, radius easing from base to tip by
## taper_power, per-ring "gnarl" radius noise and centre wobble for old trunks, and a root flare.
static func _spine(p: Dictionary, rng: RandomNumberGenerator, height: float, base_r: float) -> Dictionary:
	var rings: int = maxi(1, int(p["rings"]))
	var lean: float = deg_to_rad(clampf(rng.randf_range(0.0, absf(float(p["lean_deg"]))), 0.0, MAX_LEAN_DEG))
	var lean_dir: Vector2 = Vector2.from_angle(rng.randf_range(0.0, TAU))
	var bend_dir: Vector2 = Vector2.from_angle(rng.randf_range(0.0, TAU))
	var gnarl: float = clampf(float(p["gnarl"]), 0.0, 0.9)
	var gn := PackedFloat32Array()
	var wob := PackedVector2Array()
	for i: int in rings + 1:
		var g: float = rng.randf_range(-1.0, 1.0)
		var w := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		gn.append(1.0 + g * gnarl)
		wob.append(w * gnarl * base_r * (0.0 if i == 0 else 0.5))
	return {
		"height": height, "base_r": base_r, "tip_r": maxf(0.005, base_r * absf(float(p["tip_ratio"]))),
		"taper": maxf(0.05, float(p["taper_power"])), "lean": lean_dir * tan(lean) * height,
		"bend": bend_dir * float(p["bend"]) * height, "gn": gn, "wob": wob, "rings": rings,
		"flare": clampf(float(p["flare"]), 0.0, 1.5), "flare_h": maxf(0.05, float(p["flare_height"])),
		"lobe": clampf(float(p["flare_lobe"]), 0.0, 1.0), "lobes": maxi(0, int(p["flare_lobes"])),
		"lobe_phase": rng.randf_range(0.0, TAU),
	}


static func _axis(sp: Dictionary, t: float) -> Vector3:
	var rings: int = sp["rings"]
	var f: float = clampf(t, 0.0, 1.0) * float(rings)
	var i: int = mini(int(f), rings - 1)
	var wob: PackedVector2Array = sp["wob"]
	var off: Vector2 = (sp["lean"] as Vector2) * t + (sp["bend"] as Vector2) * t * t + wob[i].lerp(wob[i + 1], f - float(i))
	return Vector3(off.x, t * float(sp["height"]), off.y)


## Trunk radius at t, lobes excluded. The flare widens the foot and thins the bole a little, so the mean
## stays near base_r and the collider (base_r) is neither a ghost wall nor far inside the roots.
static func _radius(sp: Dictionary, t: float) -> float:
	var rings: int = sp["rings"]
	var tc: float = clampf(t, 0.0, 1.0)
	var f: float = tc * float(rings)
	var i: int = mini(int(f), rings - 1)
	var gn: PackedFloat32Array = sp["gn"]
	var flare: float = sp["flare"]
	var r: float = lerpf(float(sp["base_r"]), float(sp["tip_r"]), pow(tc, float(sp["taper"])))
	return r * lerpf(gn[i], gn[i + 1], f - float(i)) * (1.0 - 0.5 * flare * (1.0 - tc) + flare * exp(-tc * float(sp["height"]) / float(sp["flare_h"])))


## Trunk grid into `out`: (segments + 1) x (rings + 1) vertices, ring 0 first, so UV u wraps exactly once.
## Normals come from the built surface (flare lobes and gnarl included). Godot front faces wind clockwise,
## so quads are emitted (a,b,c),(b,d,c). Returns the index of the top ring's first vertex for _trunk_cap.
static func _trunk(p: Dictionary, sp: Dictionary, lod: int, out: Buf) -> int:
	var segments: int = maxi(3, int(p["segments"]))
	var rings: int = sp["rings"]
	if lod == 1:
		segments = maxi(3, mini(segments, maxi(5, int(ceil(float(segments) * 0.6)))))
		rings = maxi(1, mini(rings, int(ceil(float(rings) * 0.5))))
	elif lod >= 2:
		segments = mini(segments, 4)
		rings = mini(rings, 3)
	var tile: float = float(p["bark_tile_m"])
	if tile <= 0.0:
		tile = 1.0
	var lobes: int = sp["lobes"] if segments >= 6 else 0
	var lobe: float = sp["lobe"]
	var phase: float = sp["lobe_phase"]
	var height: float = sp["height"]
	var stride: int = segments + 1
	for i: int in rings + 1:
		var t: float = pow(float(i) / float(rings), RING_POWER)
		var centre: Vector3 = _axis(sp, t)
		var r: float = _radius(sp, t)
		var foot: float = exp(-t * height / (float(sp["flare_h"]) * 0.7))
		# The lowest ring sinks into the ground so the roots stay buried on a slope.
		var sink: float = float(sp["base_r"]) * 0.7 if i == 0 else 0.0
		for s: int in stride:
			var a: float = TAU * float(s % segments) / float(segments)
			var bulge: float = 1.0
			if lobes > 0:
				var c: float = 0.5 + 0.5 * cos(float(lobes) * a + phase)
				bulge += lobe * foot * c * c * (0.7 + 0.3 * cos(a * 2.0 + phase * 1.7))
			out.v.append(centre + Vector3(cos(a), 0.0, sin(a)) * r * bulge - Vector3(0.0, sink, 0.0))
			out.uv.append(Vector2(float(s) / float(segments), t * height / tile))
	for i: int in rings + 1:
		var lo: int = maxi(0, i - 1) * stride
		var hi: int = mini(rings, i + 1) * stride
		for s: int in stride:
			var sm: int = s % segments
			var up: Vector3 = out.v[hi + sm] - out.v[lo + sm]
			var around: Vector3 = out.v[i * stride + (sm + 1) % segments] - out.v[i * stride + (sm + segments - 1) % segments]
			var a: float = TAU * float(sm) / float(segments)
			var radial := Vector3(cos(a), 0.0, sin(a))
			var n: Vector3 = up.cross(around)
			if n.length_squared() < EPS * EPS:
				n = radial
			elif n.dot(radial) < 0.0:
				n = -n
			out.n.append(n.normalized())
	for i: int in rings:
		for s: int in segments:
			var a: int = i * stride + s
			out.idx.append_array(PackedInt32Array([a, a + 1, a + stride, a + 1, a + stride + 1, a + stride]))
	out.cap_segments = segments
	return rings * stride


## The apex goes LAST in the trunk surface (after the limbs), so the final vertex is always the tree top.
static func _trunk_cap(p: Dictionary, sp: Dictionary, out: Buf, top_ring: int) -> void:
	var tile: float = float(p["bark_tile_m"])
	if tile <= 0.0:
		tile = 1.0
	var top: Vector3 = _axis(sp, 1.0)
	var r: float = _radius(sp, 1.0)
	var apex: int = out.v.size()
	var segments: int = out.cap_segments
	out.v.append(top + Vector3.UP * r * 1.5)
	out.n.append(Vector3.UP)
	out.uv.append(Vector2(0.5, (top.y + r * 1.5) / tile))
	for s: int in segments:
		out.idx.append_array(PackedInt32Array([top_ring + s, top_ring + s + 1, apex]))


## Every limb of the tree, drawn in a fixed order whatever the detail level. A limb is a curve from the
## trunk: {o, flat, side, len, sp, cp, droop, upturn, curl, kink, kph, r0, roll, reach, root, u, live, child}.
static func _skeleton(p: Dictionary, sk: Dictionary, rng: RandomNumberGenerator, sp: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var whorls: int = maxi(0, int(sk["whorls"]))
	var per: int = maxi(0, int(sk["branches_per_whorl"]))
	var crown_start: float = clampf(float(p["crown_start"]), 0.0, 0.98)
	var card_len: float = maxf(0.01, float(sk["card_length"]))
	var tip_scale: float = clampf(float(p["tip_scale"]), 0.05, 1.0)
	var pitch0: float = deg_to_rad(float(p["pitch_deg"]))
	var pitch1: float = deg_to_rad(float(p["pitch_top_deg"]))
	var pitch_j: float = deg_to_rad(float(p["pitch_jitter_deg"]))
	var roll_j: float = deg_to_rad(float(p["roll_jitter_deg"]))
	var yaw_j: float = deg_to_rad(float(p["yaw_jitter_deg"]))
	var len_j: float = clampf(float(p["length_jitter"]), 0.0, 0.9)
	var crown_power: float = maxf(0.05, float(p["crown_power"]))
	var gaps: float = clampf(float(p["gaps"]), 0.0, 0.9)
	var lop: float = clampf(float(p["lopsided"]), 0.0, 0.6)
	var fork: float = float(p["fork"])
	var fork_min: float = float(p["fork_min"])
	var lop_phase: float = rng.randf_range(0.0, TAU)
	# Two ragged holes in the crown: every limb near (hole height, hole yaw) is dropped.
	var holes: Array[Vector2] = [Vector2(rng.randf(), rng.randf_range(0.0, TAU)), Vector2(rng.randf(), rng.randf_range(0.0, TAU))]
	for w: int in whorls:
		var offset: float = rng.randf()
		for b: int in per:
			var yaw: float = TAU * (float(b) + offset) / float(per) + rng.randf_range(-yaw_j, yaw_j)
			var u: float = clampf((float(w) + 0.5 + rng.randf_range(-0.45, 0.45)) / float(whorls), 0.0, 1.0)
			var pitch: float = lerpf(pitch0, pitch1, pow(u, 1.4)) + rng.randf_range(-pitch_j, pitch_j)
			var length: float = card_len * lerpf(1.0, tip_scale, pow(u, crown_power)) * (1.0 + rng.randf_range(-len_j, len_j))
			length *= (1.0 + lop * cos(yaw - lop_phase)) * lerpf(0.72, 1.0, minf(1.0, u / 0.1))
			var roll: float = rng.randf_range(-roll_j, roll_j)
			var curl: float = rng.randf_range(-0.12, 0.12)
			var keep: float = rng.randf()
			var fork_roll: float = rng.randf()
			var fork_at: float = rng.randf_range(0.3, 0.5)
			var fork_ang: float = rng.randf_range(0.5, 0.85)
			var kph: float = rng.randf_range(0.0, TAU)
			var holed: bool = false
			for h: Vector2 in holes:
				if absf(u - h.x) < 0.09 and absf(angle_difference(yaw, h.y)) < 0.75:
					holed = true
			if keep < gaps or holed:
				continue
			var t: float = minf(0.985, crown_start + (1.0 - crown_start) * u)
			var limb: Dictionary = _limb(p, sp, t, yaw, pitch, length, roll, curl, kph, u, true)
			out.append(limb)
			if length >= fork_min and fork_roll < fork:
				for sgn: float in [-1.0, 1.0]:
					out.append(_child(limb, fork_at + 0.12 * sgn * (fork_roll - 0.5), sgn * fork_ang, 0.62))
	var bare: int = maxi(0, int(p["bare_limbs"]))
	var t0: float = clampf(float(p["bare_from"]), 0.0, 0.98)
	var t1: float = clampf(float(p["bare_to"]), t0, 0.98)
	var bare_fork: float = float(p["bare_fork"])
	for i: int in bare:
		var t: float = lerpf(t0, t1, (float(i) + rng.randf()) / float(bare))
		var yaw: float = rng.randf_range(0.0, TAU)
		var length: float = maxf(0.01, _pick(p["bare_length"], rng)) * lerpf(1.0, 0.45, t)
		var pitch: float = deg_to_rad(_pick(p["bare_pitch_deg"], rng))
		var curl: float = rng.randf_range(-0.25, 0.25)
		var fork_roll: float = rng.randf()
		var fork_at: float = rng.randf_range(0.3, 0.6)
		var fork_ang: float = rng.randf_range(0.5, 1.0)
		var kph: float = rng.randf_range(0.0, TAU)
		var limb: Dictionary = _limb(p, sp, t, yaw, pitch, length, 0.0, curl, kph, 0.0, false)
		limb["droop"] = float(limb["droop"]) * 0.4
		out.append(limb)
		if fork_roll < bare_fork:
			out.append(_child(limb, fork_at, fork_ang if fork_roll < bare_fork * 0.5 else -fork_ang, 0.7))
			if fork_roll < bare_fork * 0.4:
				out.append(_child(limb, fork_at + 0.25, -fork_ang * 0.8, 0.6))
	return out


static func _limb(p: Dictionary, sp: Dictionary, t: float, yaw: float, pitch: float, length: float, roll: float,
		curl: float, kph: float, u: float, live: bool) -> Dictionary:
	var flat := Vector3(cos(yaw), 0.0, sin(yaw))
	var root: Vector3 = _axis(sp, t)
	var r_trunk: float = _radius(sp, t)
	return {
		"o": root + flat * r_trunk * 0.5, "flat": flat, "side": Vector3.UP.cross(flat), "len": length,
		"sp": sin(pitch), "cp": cos(pitch), "droop": float(p["droop"]) * (1.0 - 0.6 * u), "upturn": float(p["upturn"]),
		"curl": curl, "kink": float(p["limb_gnarl"]), "kph": kph,
		# A dead limb keeps the girth it grew; a live one is as thin as its length allows.
		"r0": clampf(maxf(length * float(p["limb_ratio"]), 0.0 if live else r_trunk * 0.3 * minf(1.0, length / 1.6)), 0.006, maxf(0.006, r_trunk * 0.5)),
		"roll": roll, "reach": length * cos(pitch) + r_trunk, "root": root, "u": u, "live": live, "child": false,
	}


## A secondary limb leaving `parent` at s, swung `ang` radians sideways: the fan of a fir bough, the fork
## of a dead one. It keeps the parent's root and reach so shading treats the whole bough as one.
static func _child(parent: Dictionary, s: float, ang: float, scale: float) -> Dictionary:
	var c: Dictionary = parent.duplicate()
	var sc: float = clampf(s, 0.1, 0.9)
	var tangent: Vector3 = _limb_tangent(parent, sc)
	var flat: Vector3 = Vector3(tangent.x, 0.0, tangent.z).rotated(Vector3.UP, ang)
	if flat.length_squared() < EPS:
		flat = parent["flat"]
	flat = flat.normalized()
	c["o"] = _limb_point(parent, sc)
	c["flat"] = flat
	c["side"] = Vector3.UP.cross(flat)
	c["len"] = float(parent["len"]) * (1.0 - sc) * scale + 0.05
	c["sp"] = clampf(tangent.y, -0.8, 0.8)
	c["cp"] = sqrt(1.0 - float(c["sp"]) * float(c["sp"]))
	c["droop"] = float(parent["droop"]) * 0.5
	c["curl"] = -float(parent["curl"])
	c["r0"] = maxf(0.004, float(parent["r0"]) * (1.0 - 0.8 * sc) * 0.75)
	c["child"] = true
	return c


static func _limb_point(lb: Dictionary, s: float) -> Vector3:
	var length: float = lb["len"]
	var rise: float = float(lb["sp"]) * s - float(lb["droop"]) * s * s + float(lb["upturn"]) * s * s * s
	var sway: float = float(lb["curl"]) * s * s + float(lb["kink"]) * sin(s * 9.0 + float(lb["kph"])) * s
	return (lb["o"] as Vector3) + (lb["flat"] as Vector3) * (float(lb["cp"]) * length * s) \
			+ Vector3.UP * (length * rise + float(lb["kink"]) * length * 0.6 * sin(s * 7.0 + float(lb["kph"]) * 1.3) * s) \
			+ (lb["side"] as Vector3) * (length * sway)


static func _limb_tangent(lb: Dictionary, s: float) -> Vector3:
	var d: Vector3 = _limb_point(lb, minf(1.0, s + 0.03)) - _limb_point(lb, maxf(0.0, s - 0.03))
	if d.length_squared() < EPS * EPS:
		return lb["flat"]
	return d.normalized()


## Limb tubes into the trunk surface. Near: every limb, 3-4 sided. Mid: only limbs thick enough to see at
## 45 m. Far: only the heaviest, as 3-sided cones (a dead tree's forks are its whole silhouette).
static func _limb_meshes(out: Buf, limbs: Array[Dictionary], lod: int, base_r: float) -> void:
	# Live limbs hide in their own foliage, so only the heavy ones are drawn past the near level; a bare
	# limb is all silhouette and survives while it is a pixel wide.
	var live_min: float = [0.0, maxf(0.06, base_r * 0.12), INF][lod]
	var bare_min: float = [0.0, 0.02, 0.035][lod]
	for lb: Dictionary in limbs:
		var r0: float = lb["r0"]
		var length: float = lb["len"]
		if length < 0.02 or r0 < (live_min if lb["live"] else bare_min) or (lod > 0 and lb["child"] and (lb["live"] or r0 < 0.03 * float(lod))):
			continue
		if lb["live"] and lb["child"] and r0 < 0.011:
			continue
		var sides: int = 4 if (r0 > 0.11 and lod == 0) else 3
		var segs: int = clampi(int(length / 1.1), 2, 4 if float(lb["kink"]) > 0.0 else 3)
		if lb["child"]:
			segs = 1 if (lb["live"] or length < 0.9) else 2
		if lod == 1:
			segs = mini(segs, 2)
		elif lod >= 2:
			segs = 1
		# A live limb runs out to a twig; a dead one ends where it broke.
		var tip_cut: float = 0.9 if (lb["live"] or lb["child"]) else 0.62
		var first: int = out.v.size()
		var stride: int = sides + 1
		for k: int in segs + 1:
			var s: float = float(k) / float(segs)
			var c: Vector3 = _limb_point(lb, s)
			var tangent: Vector3 = _limb_tangent(lb, s)
			var side: Vector3 = Vector3.UP.cross(tangent)
			side = lb["side"] if side.length_squared() < EPS else side.normalized()
			var up: Vector3 = tangent.cross(side)
			var r: float = r0 * (1.0 - tip_cut * pow(s, 1.3))
			for j: int in stride:
				var a: float = TAU * float(j % sides) / float(sides)
				var radial: Vector3 = side * cos(a) - up * sin(a)
				out.v.append(c + radial * r)
				out.n.append(radial)
				out.uv.append(Vector2(float(j) / float(sides), s * length / LIMB_UV_TILE))
		for k: int in segs:
			for j: int in sides:
				var a: int = first + k * stride + j
				out.idx.append_array(PackedInt32Array([a, a + 1, a + stride, a + 1, a + stride + 1, a + stride]))


## Near and mid crown: spray cards in a fan along every live limb (pairs swept forward, some hanging in a
## vertical plane so the bough has depth seen edge-on), one at the tip, and a tuft round the leader. Mid
## spaces them `lod_spray_gap` times wider and draws them `lod_spray_scale` times larger.
static func _spray_cards(p: Dictionary, rng: RandomNumberGenerator, out: Buf, limbs: Array[Dictionary],
		cells: Array[Dictionary], sp: Dictionary, lod: int) -> void:
	var scale: float = 1.0 if lod == 0 else maxf(1.0, float(p["lod_spray_scale"]))
	var gap: float = maxf(0.05, float(p["spray_gap"])) * (1.0 if lod == 0 else maxf(1.0, float(p["lod_spray_gap"])))
	var px_m: float = maxf(0.0001, float(p["px_m"])) * scale
	var gain: float = 0.0 if lod == 0 else clampf(float(p["lod1_alpha_gain"]), 0.0, 1.0)
	var angle: float = deg_to_rad(float(p["spray_angle_deg"]))
	var roll: float = deg_to_rad(float(p["spray_roll_deg"]))
	var inner: float = clampf(float(p["bare_inner"]), 0.0, 0.9)
	var flat_fan: float = clampf(float(p["fan_flat"]), 0.0, 1.0)
	var hang: float = float(p["hang"])
	var big: Array[Dictionary] = _big_cells(cells)
	for lb: Dictionary in limbs:
		if not lb["live"]:
			continue
		var length: float = lb["len"]
		var s0: float = 0.25 if lb["child"] else inner
		var nodes: int = maxi(1, int(round((1.0 - s0) * length / gap)))
		for k: int in nodes:
			var s: float = s0 + (1.0 - s0) * (float(k) + rng.randf_range(0.2, 0.8)) / float(nodes) * 0.94
			var at: Vector3 = _limb_point(lb, s)
			var tangent: Vector3 = _limb_tangent(lb, s)
			var side: Vector3 = Vector3.UP.cross(tangent)
			side = lb["side"] if side.length_squared() < EPS else side.normalized()
			var fan_n: Vector3 = tangent.cross(side).normalized().rotated(tangent, float(lb["roll"]) + rng.randf_range(-PI, PI) * (1.0 - flat_fan))
			var size: float = lerpf(1.0, 0.62, s) * rng.randf_range(0.82, 1.1)
			for sgn: float in [-1.0, 1.0]:
				var dir: Vector3 = tangent.rotated(fan_n, sgn * angle * rng.randf_range(0.7, 1.25))
				dir = (dir + Vector3.UP * rng.randf_range(-0.32, 0.06)).normalized()
				var cell: Dictionary = cells[rng.randi_range(0, cells.size() - 1)] if rng.randf() < 0.3 else big[rng.randi_range(0, big.size() - 1)]
				_card(out, at, dir, fan_n.rotated(dir, rng.randf_range(-roll, roll)), float(cell["len_px"]) * px_m * size,
						0.0, cell, rng.randf() < 0.5, lb, rng.randf(), gain)
			if rng.randf() < hang:
				var cell: Dictionary = big[rng.randi_range(0, big.size() - 1)]
				var dir: Vector3 = (tangent + Vector3.UP * rng.randf_range(-0.55, -0.1)).normalized()
				_card(out, at, dir, side.rotated(dir, rng.randf_range(-0.5, 0.5)), float(cell["len_px"]) * px_m * size,
						0.0, cell, rng.randf() < 0.5, lb, rng.randf(), gain)
		var tip_cell: Dictionary = big[rng.randi_range(0, big.size() - 1)]
		var tip_dir: Vector3 = _limb_tangent(lb, 1.0)
		var tip_len: float = float(tip_cell["len_px"]) * px_m * rng.randf_range(0.7, 0.95)
		var tip_side: Vector3 = Vector3.UP.cross(tip_dir)
		tip_side = lb["side"] if tip_side.length_squared() < EPS else tip_side.normalized()
		_card(out, _limb_point(lb, 1.0) - tip_dir * tip_len * 0.45, tip_dir, tip_dir.cross(tip_side).rotated(tip_dir, rng.randf_range(-roll, roll)),
				tip_len, 0.0, tip_cell, rng.randf() < 0.5, lb, rng.randf(), gain)
	_leader(p, rng, out, cells, sp, 5 if lod == 0 else 3, px_m, gain)


## The top of the tree: upswept sprays round the last metre of trunk, so the crown ends in a point.
static func _leader(p: Dictionary, rng: RandomNumberGenerator, out: Buf, cells: Array[Dictionary], sp: Dictionary,
		count: int, px_m: float, gain: float) -> void:
	var top: Dictionary = {"root": _axis(sp, 0.9), "reach": maxf(0.3, float(p["card_length"]) * float(p["tip_scale"])), "u": 1.0}
	for i: int in count:
		var yaw: float = TAU * (float(i) + rng.randf()) / float(count)
		var pitch: float = deg_to_rad(rng.randf_range(48.0, 78.0))
		var dir := Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch))
		var cell: Dictionary = cells[rng.randi_range(0, cells.size() - 1)]
		var at: Vector3 = _axis(sp, rng.randf_range(0.955, 0.995))
		_card(out, at, dir, Vector3(-sin(yaw), 0.0, cos(yaw)).rotated(dir, rng.randf_range(-1.2, 1.2)),
				float(cell["len_px"]) * px_m * rng.randf_range(0.65, 0.9), 0.0, cell, rng.randf() < 0.5, top, rng.randf(), gain)


## Far crown: for every other bough a crossed pair of cards as long as the bough -- one lying along it,
## one standing -- so the cone keeps its mass from any side at a few hundred triangles.
static func _far_cards(p: Dictionary, rng: RandomNumberGenerator, out: Buf, limbs: Array[Dictionary],
		cells: Array[Dictionary], sp: Dictionary) -> void:
	# atlas_cells_far, when given, are the cells worth stretching over a whole bough (a pine's tuft without
	# its bare stem); otherwise the compound sprays.
	var far_p: Dictionary = p.duplicate()
	far_p["atlas_cells"] = p["atlas_cells_far"]
	var big: Array[Dictionary] = _atlas_cells(far_p) if (p["atlas_cells_far"] is Array and not (p["atlas_cells_far"] as Array).is_empty()) else _big_cells(cells)
	var gain: float = clampf(float(p["lod2_alpha_gain"]), 0.0, 1.0)
	var widen: float = float(p["lod2_card_scale"])
	var tufted: bool = float(p["fan_flat"]) < 0.5
	var inner: float = clampf(float(p["bare_inner"]), 0.0, 0.9) * (1.0 if tufted else 0.6)
	var mains: int = 0
	for lb: Dictionary in limbs:
		if lb["live"] and not lb["child"]:
			mains += 1
	# A crossed pair on every `step`-th bough: about 45 pairs whatever the whorl count.
	var step: int = maxi(1, int(round(float(mains) / 45.0)))
	var pick: int = 0
	for lb: Dictionary in limbs:
		if not lb["live"] or lb["child"]:
			continue
		pick += 1
		if pick % step != 0:
			continue
		var a: Vector3 = _limb_point(lb, inner)
		var chord: Vector3 = _limb_point(lb, 1.0) - a
		var length: float = chord.length() * widen + float(p["px_m"]) * 160.0
		if length < 0.05:
			continue
		var dir: Vector3 = (chord.normalized() + Vector3.UP * -0.06).normalized()
		var side: Vector3 = lb["side"]
		var cell: Dictionary = big[rng.randi_range(0, big.size() - 1)]
		var width: float = maxf(length * (0.85 if tufted else float(cell["aspect"])), 1.1 * widen) * (1.0 if step > 1 else 0.8)
		_card(out, a, dir, dir.cross(side).rotated(dir, rng.randf_range(-0.5, 0.5)), length, width, cell, rng.randf() < 0.5, lb, rng.randf(), gain)
		cell = big[rng.randi_range(0, big.size() - 1)]
		_card(out, a, dir, side.rotated(dir, rng.randf_range(-0.4, 0.4)), length, width * 0.65, cell, rng.randf() < 0.5, lb, rng.randf(), gain)
	var top: Dictionary = {"root": _axis(sp, 0.85), "reach": maxf(0.3, float(p["card_length"]) * float(p["tip_scale"])), "u": 1.0}
	var tip_len: float = float(sp["height"]) * 0.1 + 0.55
	for k: int in 2:
		var n: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, float(k) * PI * 0.5 + rng.randf())
		_card(out, _axis(sp, 0.9), Vector3.UP, n, tip_len, tip_len * 0.5, big[rng.randi_range(0, big.size() - 1)], false, top, rng.randf(), gain)


## One card: a quad from `base` along `dir`, lying in the plane whose normal is `plane_n`. width 0 keeps the
## cell's own proportions. The stored normal is not the quad's: it points from the bough's root on the trunk
## outward and up, so the whole crown shades as one soft mass (the shader undoes the back-face flip).
static func _card(out: Buf, base: Vector3, dir: Vector3, plane_n: Vector3, length: float, width: float, cell: Dictionary,
		mirror: bool, lb: Dictionary, shade: float, gain: float) -> void:
	var across: Vector3 = plane_n.cross(dir)
	if across.length_squared() < EPS:
		across = dir.cross(Vector3.UP)
		if across.length_squared() < EPS:
			across = Vector3.RIGHT
	across = across.normalized() * (width if width > 0.0 else length * float(cell["aspect"])) * 0.5
	var tip: Vector3 = base + dir * length
	var root: Vector3 = lb["root"]
	var reach: float = maxf(0.05, float(lb["reach"]))
	var lift: float = 0.45 + 0.45 * float(lb["u"])
	var first: int = out.v.size()
	var k: int = 0
	for v: Vector3 in [base - across, base + across, tip + across, tip - across]:
		var d := Vector3(v.x - root.x, 0.0, v.z - root.z)
		var dist: float = d.length()
		var q: float = clampf(dist / reach, 0.0, 1.0)
		out.v.append(v)
		out.n.append(((d / dist if dist > EPS else Vector3.ZERO) * 0.85 + Vector3.UP * lift).normalized())
		out.col.append(Color((0.22 + 0.78 * q * q) * out.shade, shade, clampf(dist * 0.22, 0.0, 1.0) * (0.55 if k < 2 else 1.0), gain))
		out.reach = maxf(out.reach, Vector2(v.x, v.z).length())
		k += 1
	out.uv.append_array(_cell_uvs(cell, mirror))
	out.idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))


## The compound sprays (the longest cells of the atlas): the ones worth drawing large.
static func _big_cells(cells: Array[Dictionary]) -> Array[Dictionary]:
	var longest: float = 0.0
	for c: Dictionary in cells:
		longest = maxf(longest, float(c["len_px"]))
	var out: Array[Dictionary] = []
	for c: Dictionary in cells:
		if float(c["len_px"]) >= longest * 0.7:
			out.append(c)
	return out


## UV corners for (base-left, base-right, tip-right, tip-left) so the spray's stem sits at the limb end.
static func _cell_uvs(cell: Dictionary, mirror: bool) -> PackedVector2Array:
	var base: Vector2 = cell["base"]
	var along: Vector2 = cell["along"]
	var across: Vector2 = cell["across"]
	if mirror:
		across = -across
	return PackedVector2Array([
		base - across * 0.5, base + across * 0.5, base + along + across * 0.5, base + along - across * 0.5,
	])


## Converts atlas_cells (pixel rects + stem edge) to UV frames; falls back to a uniform atlas_grid.
static func _atlas_cells(p: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var size: Array = p["atlas_size"] if p["atlas_size"] is Array and (p["atlas_size"] as Array).size() == 2 else [1024, 1024]
	var sw: float = maxf(1.0, float(size[0]))
	var sh: float = maxf(1.0, float(size[1]))
	var cells: Array = p["atlas_cells"] if p["atlas_cells"] is Array else []
	for c: Variant in cells:
		if c is Dictionary and (c as Dictionary).get("px", []) is Array and ((c as Dictionary)["px"] as Array).size() == 4:
			var px: Array = (c as Dictionary)["px"]
			var rect := Rect2(float(px[0]) / sw, float(px[1]) / sh, float(px[2] - px[0]) / sw, float(px[3] - px[1]) / sh)
			out.append(_cell_frame(rect, str((c as Dictionary).get("stem", "bottom")), sw, sh))
	if out.is_empty():
		var grid: Array = p["atlas_grid"] if p["atlas_grid"] is Array and (p["atlas_grid"] as Array).size() == 2 else [1, 1]
		var cols: int = maxi(1, int(grid[0]))
		var rows: int = maxi(1, int(grid[1]))
		for y: int in rows:
			for x: int in cols:
				out.append(_cell_frame(Rect2(float(x) / cols, float(y) / rows, 1.0 / cols, 1.0 / rows), "bottom", sw, sh))
	return out


## A cell frame: UV point where the stem attaches, the UV vector along the spray and across it, the
## pixel-true width/length ratio so the quad never stretches the spray, and the spray's length in pixels
## (times px_m = metres, so every cell of an atlas shows needles of one size). UV v runs downward in Godot.
static func _cell_frame(r: Rect2, stem: String, sw: float, sh: float) -> Dictionary:
	var c: Vector2 = r.get_center()
	var w: float = maxf(r.size.x * sw, 0.0001)
	var h: float = maxf(r.size.y * sh, 0.0001)
	match stem:
		"top":
			return {"base": Vector2(c.x, r.position.y), "along": Vector2(0.0, r.size.y), "across": Vector2(-r.size.x, 0.0), "aspect": w / h, "len_px": h}
		"left":
			return {"base": Vector2(r.position.x, c.y), "along": Vector2(r.size.x, 0.0), "across": Vector2(0.0, -r.size.y), "aspect": h / w, "len_px": w}
		"right":
			return {"base": Vector2(r.end.x, c.y), "along": Vector2(-r.size.x, 0.0), "across": Vector2(0.0, r.size.y), "aspect": h / w, "len_px": w}
		_:
			return {"base": Vector2(c.x, r.end.y), "along": Vector2(0.0, -r.size.y), "across": Vector2(r.size.x, 0.0), "aspect": w / h, "len_px": h}


static func _mesh(b: Buf, with_colour: bool) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b.v
	arrays[Mesh.ARRAY_NORMAL] = b.n
	arrays[Mesh.ARRAY_TEX_UV] = b.uv
	if with_colour:
		arrays[Mesh.ARRAY_COLOR] = b.col
	arrays[Mesh.ARRAY_INDEX] = b.idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _pick(range_v: Variant, rng: RandomNumberGenerator) -> float:
	if range_v is Array and (range_v as Array).size() >= 2:
		var lo: float = float((range_v as Array)[0])
		var hi: float = float((range_v as Array)[1])
		return rng.randf_range(minf(lo, hi), maxf(lo, hi))
	rng.randf()
	return float(range_v)
