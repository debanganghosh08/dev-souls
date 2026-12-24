extends RefCounted
## The story's keepsakes and tools as things of their own (item_models.gd, shape "story"): a gravekeeper's spade, a
## dog's collar, a watchman's horn, a coat folded over its belt. Metres, in the frame item_models.gd describes.

const Tube := preload("res://scripts/systems/structures/kit_form_tube.gd")


## `mats` are item_models.gd's own materials by name; `cloth` and `leather` are callables that take a colour.
static func build(root: Node3D, form: String, colour: Color, mats: Dictionary) -> void:
	var wood := Tube.new()
	var iron := Tube.new()
	var soft := Tube.new()
	var brass := Tube.new()
	var dye: Material = (mats["cloth"] as Callable).call(colour)
	match form:
		"spade":
			_rod(wood, Vector3(0, 0.55, 0), Vector3(0, -0.36, 0), 0.016, 0.018)
			_rod(wood, Vector3(-0.07, 0.56, 0), Vector3(0.07, 0.56, 0), 0.015, 0.015)
			_rod(iron, Vector3(0, -0.24, 0), Vector3(0, -0.4, 0), 0.021, 0.024)
			iron.tube(PackedVector3Array([Vector3(0, -0.36, 0), Vector3(0, -0.4, 0), Vector3(0, -0.6, 0.012), Vector3(0, -0.69, 0.006)]),
					PackedVector2Array([Vector2(0.03, 0.014), Vector2(0.095, 0.008), Vector2(0.09, 0.006), Vector2(0.03, 0.002)]), 14, Color.WHITE)
		"collar":
			_hoop(soft, 0.075, 0.017, 0.0035, 0.35)
			_rod(iron, Vector3(0.07, 0.0, -0.016), Vector3(0.07, 0.0, 0.016), 0.012, 0.012)
			_loop(brass, Vector3(-0.088, -0.02, 0), 0.017, 0.0028)
			brass.ball(Vector3(-0.096, -0.045, 0), Vector3(0.004, 0.016, 0.016), 12, 6, Color.WHITE)
			dye = (mats["leather"] as Callable).call(Color(0.24, 0.15, 0.09))
		"mirror":
			iron.ball(Vector3(0, 0.09, 0.004), Vector3(0.062, 0.078, 0.003), 24, 8, Color.WHITE)
			_loop(brass, Vector3(0, 0.09, 0), 0.07, 0.008, 1.22)
			brass.tube(PackedVector3Array([Vector3(0, 0.01, 0), Vector3(0, -0.03, 0), Vector3(0, -0.09, 0), Vector3(0, -0.13, 0), Vector3(0, -0.145, 0)]),
					PackedVector2Array([Vector2(0.014, 0.007), Vector2(0.009, 0.007), Vector2(0.013, 0.009), Vector2(0.015, 0.009), Vector2(0.004, 0.004)]), 10, Color.WHITE)
		"hook": # for pruning: a bill on a short haft
			_rod(wood, Vector3(0, 0.12, 0), Vector3(0, -0.22, 0), 0.015, 0.018)
			_rod(iron, Vector3(0, -0.17, 0), Vector3(0, -0.24, 0), 0.021, 0.019)
			iron.tube(PackedVector3Array([Vector3(0, -0.22, 0), Vector3(-0.004, -0.31, 0), Vector3(0.012, -0.39, 0), Vector3(0.055, -0.43, 0), Vector3(0.1, -0.41, 0), Vector3(0.115, -0.375, 0)]),
					PackedVector2Array([Vector2(0.018, 0.005), Vector2(0.024, 0.004), Vector2(0.025, 0.004), Vector2(0.021, 0.003), Vector2(0.012, 0.0025), Vector2(0.002, 0.001)]), 10, Color.WHITE)
		"horn":
			var path := PackedVector3Array()
			var radii := PackedVector2Array()
			for k: int in 15:
				var t: float = float(k) / 14.0
				var a: float = lerpf(-0.35, 1.75, t)
				path.append(Vector3(cos(a) * 0.17 - 0.08, sin(a) * 0.17 - 0.08, 0.02 * t))
				radii.append(Vector2.ONE * lerpf(0.043, 0.009, pow(t, 0.8)))
			var body := Tube.new()
			body.tube(path, radii, 16, Color.WHITE)
			_put(root, body, mats["horn"])
			for t: int in [0, 6, 12]:
				var along: Vector3 = (path[t + 1] - path[t]).normalized() * 0.008
				_rod(brass, path[t] - along, path[t] + along, radii[t].x + 0.003, radii[t].x + 0.0025)
			soft.tube(PackedVector3Array([path[1], Vector3(0.12, -0.24, 0.03), Vector3(-0.03, -0.27, 0.03), Vector3(-0.13, -0.14, 0.03), path[12]]), _even(5, 0.004), 6, Color.WHITE)
		"ribbon":
			for side: float in [-1.0, 1.0]:
				soft.sheet(14, 2, Vector2(0.3, 0.03), func(u: float, v: float) -> Vector3:
					return Vector3(side * (0.008 + u * 0.075) + 0.012 * sin(u * 9.0), 0.05 - u * 0.2, (v - 0.5) * 0.028 + 0.014 * sin(u * 11.0 + side)), func(_u: float, _v: float) -> Color: return Color.WHITE)
				_loop(soft, Vector3(side * 0.034, 0.062, 0), 0.026, 0.006, 0.7)
			soft.ball(Vector3(0, 0.055, 0), Vector3(0.013, 0.012, 0.012), 10, 6, Color.WHITE)
			dye.cull_mode = BaseMaterial3D.CULL_DISABLED
		"wedge":
			iron.tube(PackedVector3Array([Vector3(0, 0.075, 0), Vector3(0, 0.068, 0), Vector3(0, -0.05, 0), Vector3(0, -0.085, 0)]),
					PackedVector2Array([Vector2(0.033, 0.024), Vector2(0.03, 0.022), Vector2(0.034, 0.008), Vector2(0.035, 0.0015)]), 8, Color.WHITE)
		"token":
			brass.ball(Vector3.ZERO, Vector3(0.034, 0.034, 0.0045), 24, 8, Color.WHITE)
			_loop(brass, Vector3.ZERO, 0.031, 0.0035)
			_loop(brass, Vector3(0, 0.041, 0), 0.007, 0.002)
			for a: float in [0.0, PI * 0.5]:
				_rod(brass, Vector3(cos(a), sin(a), 0.2) * 0.02, Vector3(-cos(a), -sin(a), 0.2) * 0.02, 0.003, 0.003)
			soft.tube(PackedVector3Array([Vector3(0, 0.045, 0), Vector3(0.05, 0.1, 0.0), Vector3(0.09, 0.05, 0), Vector3(0.06, -0.03, 0)]), _even(4, 0.0025), 5, Color.WHITE)
		"coil":
			for k: int in 5:
				_loop(soft, Vector3(0.008 * sin(k * 2.1), 0.006 * cos(k * 1.7), (float(k) - 2.0) * 0.017), 0.13 + 0.006 * sin(k * 3.3), 0.0105)
			_rod(soft, Vector3(0.1, 0.09, -0.05), Vector3(0.1, 0.09, 0.05), 0.024, 0.024)
			soft.tube(PackedVector3Array([Vector3(0.1, 0.09, 0.05), Vector3(0.17, 0.05, 0.05), Vector3(0.2, -0.06, 0.03), Vector3(0.19, -0.14, 0.0)]), _even(4, 0.0105), 7, Color.WHITE)
		"wheel":
			_loop(iron, Vector3.ZERO, 0.21, 0.016)
			_rod(iron, Vector3(0, 0, -0.045), Vector3(0, 0, 0.045), 0.036, 0.036)
			for k: int in 5:
				var out := Vector3(cos(TAU * k / 5.0), sin(TAU * k / 5.0), 0.0)
				_rod(iron, out * 0.03, out * 0.21, 0.014, 0.011)
			_rod(wood, Vector3(0.15, 0.147, 0.01), Vector3(0.15, 0.147, 0.12), 0.015, 0.018)
		"tongs":
			for side: float in [-1.0, 1.0]:
				iron.tube(PackedVector3Array([Vector3(side * 0.045, 0.2, side * 0.004), Vector3(side * 0.034, 0.0, side * 0.004), Vector3(0, -0.12, side * 0.004), Vector3(-side * 0.04, -0.19, side * 0.004), Vector3(-side * 0.034, -0.25, 0), Vector3(-side * 0.006, -0.29, 0)]),
						_even(6, 0.0075), 7, Color.WHITE)
			_rod(iron, Vector3(0, -0.12, -0.016), Vector3(0, -0.12, 0.016), 0.015, 0.015)
		"measure":
			wood.tube(PackedVector3Array([Vector3(0, -0.065, 0), Vector3(0, 0.065, 0), Vector3(0, 0.064, 0), Vector3(0, -0.05, 0)]), PackedVector2Array([Vector2.ONE * 0.07, Vector2.ONE * 0.068, Vector2.ONE * 0.06, Vector2.ONE * 0.06]), 20, Color.WHITE)
			for y: float in [-0.045, 0.045]:
				_rod(iron, Vector3(0, y - 0.007, 0), Vector3(0, y + 0.007, 0), 0.072, 0.0715)
			_rod(wood, Vector3(0.06, 0.045, 0), Vector3(0.19, 0.055, 0), 0.012, 0.014)
		"wick":
			_rod(wood, Vector3(0, -0.055, 0), Vector3(0, 0.055, 0), 0.013, 0.013)
			for y: float in [-0.055, 0.055]:
				_rod(wood, Vector3(0, y - 0.005, 0), Vector3(0, y + 0.005, 0), 0.034, 0.034)
			for k: int in 8:
				_loop(soft, Vector3(0, -0.04 + 0.0114 * k, 0), 0.02, 0.0062, 1.0, true)
			soft.tube(PackedVector3Array([Vector3(0.022, 0.03, 0), Vector3(0.05, 0.0, 0.01), Vector3(0.055, -0.045, 0.02), Vector3(0.09, -0.058, 0.03)]), _even(4, 0.004), 6, Color.WHITE)
		"yoke":
			wood.tube(PackedVector3Array([Vector3(-0.42, 0.02, 0), Vector3(-0.3, 0.07, 0), Vector3(-0.17, 0.02, 0), Vector3(0, 0.05, 0), Vector3(0.17, 0.02, 0), Vector3(0.3, 0.07, 0), Vector3(0.42, 0.02, 0)]),
					PackedVector2Array([Vector2(0.026, 0.026), Vector2(0.042, 0.04), Vector2(0.044, 0.038), Vector2(0.05, 0.05), Vector2(0.044, 0.038), Vector2(0.042, 0.04), Vector2(0.026, 0.026)]), 12, Color.WHITE)
			for side: float in [-1.0, 1.0]:
				var bow := PackedVector3Array()
				for k: int in 11:
					var a: float = PI * float(k) / 10.0
					bow.append(Vector3(side * 0.24 + cos(a) * 0.085, 0.05 - sin(a) * 0.26, 0))
				wood.tube(bow, _even(11, 0.012), 8, Color.WHITE)
			_loop(iron, Vector3(0, -0.03, 0), 0.032, 0.007)
		_: # a garment folded over twice, its belt round it
			for k: int in 3:
				var y: float = -0.04 + 0.036 * float(k)
				var half := Vector2(0.15 - 0.008 * float(k), 0.105 - 0.005 * float(k))
				var off: float = float(k) * 2.3
				soft.sheet(26, 14, Vector2(0.4, 0.3), func(u: float, v: float) -> Vector3:
					var a: float = u * TAU
					var b: float = (v - 0.5) * PI
					var flat: float = pow(maxf(cos(b), 0.0), 0.28)
					var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.36), signf(sin(a)) * pow(absf(sin(a)), 0.36))
					var ruck: float = 0.004 * sin(c.x * 7.0 + off) * sin(c.y * 5.0 + off)
					return Vector3(c.x * half.x * flat, y + sin(b) * 0.019 + ruck, c.y * half.y * flat), func(_u: float, _v: float) -> Color: return Color.WHITE)
			var strap := Tube.new()
			strap.tube(PackedVector3Array([Vector3(0.03, 0.058, -0.1), Vector3(0.028, 0.061, 0.0), Vector3(0.03, 0.056, 0.098), Vector3(0.03, 0.0, 0.112), Vector3(0.03, -0.05, 0.1)]),
					PackedVector2Array([Vector2(0.015, 0.003), Vector2(0.015, 0.003), Vector2(0.015, 0.003), Vector2(0.015, 0.003), Vector2(0.015, 0.003)]), 8, Color.WHITE)
			_put(root, strap, (mats["leather"] as Callable).call(Color(0.2, 0.13, 0.085)))
			_rod(brass, Vector3(0.012, 0.064, 0.03), Vector3(0.048, 0.064, 0.03), 0.005, 0.005)
	_put(root, wood, mats["wood"])
	_put(root, iron, mats["iron"])
	_put(root, brass, mats["brass"])
	_put(root, soft, dye)


static func _put(root: Node3D, t: Tube, material: Material) -> void:
	if t.triangles() == 0:
		return
	var mesh := ArrayMesh.new()
	t.commit(material, mesh)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	root.add_child(part)


static func _rod(t: Tube, a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	t.rod(a, b, r0, r1, 12, Color.WHITE)


static func _even(n: int, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	out.fill(Vector2(r, r))
	return out


## A closed ring of wire round Z (round Y with `level`), `tall` times as high as it is wide.
static func _loop(t: Tube, at: Vector3, r: float, thick: float, tall: float = 1.0, level: bool = false) -> void:
	var path := PackedVector3Array()
	for k: int in 25:
		var a: float = TAU * float(k) / 24.0
		path.append(at + (Vector3(cos(a) * r, 0.0, sin(a) * r) if level else Vector3(cos(a) * r, sin(a) * r * tall, 0.0)))
	t.tube(path, _even(25, thick), 7, Color.WHITE)


## A strap standing in a circle, open by `gap` radians.
static func _hoop(t: Tube, r: float, half: float, thick: float, gap: float) -> void:
	var path := PackedVector3Array()
	var radii := PackedVector2Array()
	for k: int in 25:
		var a: float = lerpf(gap * 0.5, TAU - gap * 0.5, float(k) / 24.0)
		path.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
		radii.append(Vector2(half, thick))
	t.tube(path, radii, 8, Color.WHITE)
