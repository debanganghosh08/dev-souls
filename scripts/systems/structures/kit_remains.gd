extends RefCounted
## People's bones: skulls with eyes, cheekbones and a jaw, long bones with knuckled ends, and ribs, dealt out into
## heaps. One skull, one bone and one rib are modelled once; a heap is copies of them, turned and yellowed.
##
## Preloaded, not a class_name: a new global class is unknown to a --script run until an editor has scanned.

const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")
const BONE := Color(1.0, 0.97, 0.88)
const WORN := Color(0.82, 0.76, 0.64)
const HOLLOW := Color(0.03, 0.026, 0.022)
const DIRT := Color(0.30, 0.27, 0.23)
## From this many pieces up they lie on one another, not on the floor.
const PILE := 14

static var _skulls: Array[Tube] = []
static var _bone: Tube
static var _rib: Tube


## Fills `t` with `count` skulls and rather more bones within `radius`, heaped in the middle if there are enough.
static func heap(t: Tube, count: int, radius: float, rng: RandomNumberGenerator) -> void:
	_prepare()
	var high: float = radius * 0.3 if count >= PILE and radius < 1.1 else 0.0
	if high > 0.0:
		t.ball(Vector3(0.0, -0.03, 0.0), Vector3(radius * 0.72, high, radius * 0.72), 12, 6, DIRT)
	for i: int in count * (4 if high > 0.0 else 3):
		var out: float = pow(rng.randf(), 0.62)
		var a: float = rng.randf() * TAU
		var at := Vector3(cos(a) * out * radius, 0.0, sin(a) * out * radius)
		at.y = high * sqrt(maxf(0.0, 1.0 - pow(out / 0.72, 2.0)))
		var tone: Color = Color.WHITE.lerp(Color(0.70, 0.64, 0.55), rng.randf())
		if i % (4 if high > 0.0 else 3) == 0 or rng.randf() < 0.12:
			var tip := Vector3(rng.randf_range(-0.45, 0.25), a + PI * 0.5 + rng.randf_range(-1.3, 1.3), rng.randf_range(-0.4, 0.4))
			if rng.randf() < 0.18: # one in a few has rolled right over
				tip.x += PI * 0.62
				at.y += 0.05
			_copy(t, _skulls[rng.randi() % 2], Transform3D(Basis.from_euler(tip).scaled(Vector3.ONE * rng.randf_range(1.0, 1.18)), at), tone)
		else:
			var slope: float = high / radius * out * 1.2
			var lie := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12) - slope * 0.3)
			var long: float = rng.randf_range(0.62, 1.05)
			_copy(t, _rib if rng.randf() < 0.3 else _bone, Transform3D(lie.scaled(Vector3(long, long, long)), at + Vector3(0.0, 0.018, 0.0)), tone)


static func heap_mesh(count: int, radius: float, seed_from: String) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_from.hash()
	var t := Tube.new()
	heap(t, count, radius, rng)
	var mesh := ArrayMesh.new()
	t.commit(preload("res://scripts/systems/structures/kit_bones.gd").material(), mesh)
	return mesh


static func _copy(into: Tube, from: Tube, x: Transform3D, tone: Color) -> void:
	var base: int = into._v.size()
	into._v.append_array(x * from._v)
	into._n.append_array(Transform3D(x.basis.orthonormalized(), Vector3.ZERO) * from._n)
	into._u.append_array(from._u)
	for c: Color in from._c:
		into._c.append(c * tone)
	for i: int in from._i:
		into._i.append(base + i)


static func _prepare() -> void:
	if _bone != null:
		return
	for jawed: bool in [true, false]:
		_skulls.append(_skull(jawed))
	_bone = Tube.new()
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in 5:
		var u: float = float(k) / 4.0
		path.append(Vector3(lerpf(-0.21, 0.21, u), 0.006 * sin(u * PI), 0.012 * sin(u * PI)))
		radii.append(Vector2.ONE * (0.0125 + 0.007 * pow(absf(u - 0.5) * 2.0, 4.0)))
	_bone.tube(path, radii, 5, BONE, WORN)
	for end: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			_bone.ball(Vector3(end * 0.215, 0.0, side * 0.013), Vector3(0.019, 0.017, 0.017), 5, 3, WORN)
	_rib = Tube.new()
	path = PackedVector3Array()
	radii = PackedVector2Array()
	for k: int in 7:
		var a: float = lerpf(0.15, PI * 0.92, float(k) / 6.0)
		path.append(Vector3(cos(a) * 0.12, 0.0, sin(a) * 0.10 - 0.05))
		radii.append(Vector2(0.0045, 0.009))
	_rib.tube(path, radii, 4, BONE, WORN)


## Facing +Z, standing on its jaw or its teeth, about life size.
static func _skull(jawed: bool) -> Tube:
	var t := Tube.new()
	var up: float = 0.018 if jawed else 0.0
	t.ball(Vector3(0.0, 0.100 + up, -0.022), Vector3(0.071, 0.070, 0.092), 10, 6, BONE)
	t.tube(PackedVector3Array([Vector3(0.0, 0.112 + up, 0.050), Vector3(0.0, 0.092 + up, 0.056), Vector3(0.0, 0.066 + up, 0.058), Vector3(0.0, 0.036 + up, 0.056), Vector3(0.0, 0.010 + up, 0.050)]),
			PackedVector2Array([Vector2(0.050, 0.020), Vector2(0.053, 0.024), Vector2(0.044, 0.025), Vector2(0.031, 0.026), Vector2(0.025, 0.021)]), 8, BONE, WORN)
	t.ball(Vector3(0.0, 0.056 + up, 0.082), Vector3(0.008, 0.014, 0.008), 4, 3, HOLLOW)
	# The teeth, as the one pale band they are from any distance.
	t.tube(PackedVector3Array([Vector3(-0.024, 0.008 + up, 0.056), Vector3(-0.013, 0.007 + up, 0.070), Vector3(0.013, 0.007 + up, 0.070), Vector3(0.024, 0.008 + up, 0.056)]),
			PackedVector2Array([Vector2(0.004, 0.007), Vector2(0.004, 0.009), Vector2(0.004, 0.009), Vector2(0.004, 0.007)]), 4, Color(1.15, 1.12, 1.0))
	for side: float in [-1.0, 1.0]:
		t.ball(Vector3(side * 0.025, 0.083 + up, 0.072), Vector3(0.0175, 0.016, 0.014), 6, 4, HOLLOW)
		t.tube(PackedVector3Array([Vector3(side * 0.040, 0.060 + up, 0.066), Vector3(side * 0.062, 0.064 + up, 0.036), Vector3(side * 0.067, 0.070 + up, -0.008)]),
				PackedVector2Array([Vector2(0.007, 0.009), Vector2(0.005, 0.008), Vector2(0.004, 0.005)]), 4, BONE)
	if jawed:
		t.tube(PackedVector3Array([Vector3(-0.060, 0.066, -0.004), Vector3(-0.055, 0.026, 0.008), Vector3(-0.034, 0.010, 0.046), Vector3(0.0, 0.009, 0.068),
				Vector3(0.034, 0.010, 0.046), Vector3(0.055, 0.026, 0.008), Vector3(0.060, 0.066, -0.004)]),
				PackedVector2Array([Vector2(0.004, 0.011), Vector2(0.005, 0.012), Vector2(0.006, 0.011), Vector2(0.008, 0.012), Vector2(0.006, 0.011), Vector2(0.005, 0.012), Vector2(0.004, 0.011)]), 4, WORN)
	return t
