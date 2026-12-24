extends RefCounted
## The carved stone a LoreStone is read from: a round-headed slab with a sunk panel, standing in a rough foot, and the
## lines cut into it. The lines are the scene's %Glow, so what lights as the player comes near is the writing itself.
## Built once, shared by every stone.

const HALF := 0.33 ## half the slab's width
const SHOULDER := 0.86 ## where the round head starts
const FOOT := 0.1 ## the foot's height; the slab stands in it
const THICK := 0.075 ## half the slab's thickness
const MARGIN := 0.055 ## the frame left standing round the sunk panel
const SUNK := 0.014
const PANEL := Vector2(0.5, 0.72)
const PANEL_Y := 0.58
const PIXELS := Vector2i(256, 368)
const VARIANTS := 4
const ROCK := "res://assets/textures/shared/rock_face_03/rock_face_03_%s_2k.jpg"
const STONE := Color(0.56, 0.66, 0.82)

static var _mesh: ArrayMesh
static var _stone: StandardMaterial3D
static var _lines: Array = []


static func mesh() -> ArrayMesh:
	if _mesh == null:
		_mesh = _build()
	return _mesh


static func stone() -> StandardMaterial3D:
	if _stone == null:
		_stone = StandardMaterial3D.new()
		_stone.albedo_color = STONE
		_stone.albedo_texture = load(ROCK % "diff") as Texture2D
		_stone.normal_enabled = true
		_stone.normal_texture = load(ROCK % "nor_gl") as Texture2D
		_stone.normal_scale = 0.7
		_stone.roughness_texture = load(ROCK % "rough") as Texture2D
		_stone.metallic_specular = 0.35
	return _stone


## The writing as a flat sheet just proud of the panel.
static func sheet() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = PANEL
	return q


static func sheet_at() -> Vector3:
	return Vector3(0.0, PANEL_Y, THICK - SUNK + 0.0045)


## [mask, normal] for one of a few hands of writing; the same key always reads the same.
static func writing(key: String) -> Array:
	if _lines.is_empty():
		_lines.resize(VARIANTS)
	var k: int = posmod(key.hash(), VARIANTS)
	if _lines[k] == null:
		_lines[k] = _write(k)
	return _lines[k]


static func _width(y: float) -> float:
	if y <= SHOULDER:
		return HALF
	var up: float = clampf((y - SHOULDER) / HALF, 0.0, 1.0)
	return HALF * sqrt(maxf(1.0 - up * up, 0.0))


static func _build() -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 71
	noise.frequency = 2.4
	noise.fractal_octaves = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 40
	var rows: int = 60
	var top: float = SHOULDER + HALF * 0.995
	for face: float in [1.0, -1.0]:
		var at: Callable = func(i: int, j: int) -> Vector3:
			var v: float = float(j) / rows
			var y: float = lerpf(0.0, top, 1.0 - pow(1.0 - v, 1.5))
			var u: float = float(i) / cols * 2.0 - 1.0
			u = signf(u) * (1.0 - pow(1.0 - absf(u), 1.35))
			var x: float = u * _width(y)
			var edge: float = _edge(x, y)
			var z: float = THICK - 0.016 * pow(1.0 - clampf(edge / 0.022, 0.0, 1.0), 2.0)
			var rough: float = noise.get_noise_3d(x * 2.0, y * 2.0, face * 3.0)
			if face > 0.0:
				var sunk: float = smoothstep(MARGIN - 0.008, MARGIN + 0.006, edge) * smoothstep(FOOT + 0.07, FOOT + 0.085, y)
				z += rough * lerpf(0.012, 0.002, sunk) - SUNK * sunk
			else:
				z += rough * 0.03
			# The rim is worn, and one shoulder has lost a flake.
			var wear: float = clampf(1.0 - edge / 0.05, 0.0, 1.0)
			var chip: float = maxf(0.0, 0.09 - Vector2(x - 0.27, y - 1.03).length()) * 1.1
			x -= signf(x) * wear * absf(noise.get_noise_2d(y * 5.0, 9.0 * signf(x))) * 0.03
			z -= chip * (1.0 if face > 0.0 else 0.2)
			return Vector3(x - chip * 0.5, y - chip * 0.5, z * face)
		_grid(st, cols, rows, at, face > 0.0)
	# The rim between the two faces.
	for side: int in [0, cols]:
		var rim: Callable = func(i: int, j: int) -> Vector3:
			var v: float = float(j) / rows
			var y: float = lerpf(0.0, top, 1.0 - pow(1.0 - v, 1.5))
			var x: float = _width(y) * (-1.0 if side == 0 else 1.0)
			var bulge: float = sin(float(i) / 4.0 * PI) * 0.007
			var a := Vector3(x, y, 0.0)
			x -= signf(x) * absf(noise.get_noise_2d(y * 5.0, 9.0 * signf(x))) * 0.03
			var chip: float = maxf(0.0, 0.09 - Vector2(a.x - 0.27, a.y - 1.03).length()) * 1.1
			var front: float = THICK - 0.016 + noise.get_noise_3d(a.x * 2.0, y * 2.0, 3.0) * 0.012 - chip
			var back: float = -(THICK - 0.016 + noise.get_noise_3d(a.x * 2.0, y * 2.0, -3.0) * 0.03 - chip * 0.2)
			return Vector3(x - chip * 0.5 + signf(x) * bulge, y - chip * 0.5, lerpf(front, back, float(i) / 4.0))
		_grid(st, 4, rows, rim, side != 0)
	# The foot: a squat boulder-dressed block, buried a little so a slope shows no gap.
	var foot: Callable = func(i: int, j: int) -> Vector3:
		var a: float = float(i) / 40.0 * TAU
		var t: float = float(j) / 10.0
		var c := Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.35), signf(sin(a)) * pow(absf(sin(a)), 0.35))
		var shrink: float = 1.0 if t < 0.72 else lerpf(1.0, 0.0, pow((t - 0.72) / 0.28, 1.6))
		var y: float = lerpf(-0.22, FOOT, minf(t / 0.72, 1.0)) + (0.0 if t < 0.72 else 0.018 * (t - 0.72) / 0.28)
		var p := Vector3(c.x * 0.41 * shrink, y, c.y * 0.17 * shrink)
		return p + p.normalized() * noise.get_noise_3dv(p * 3.0) * 0.05 * shrink
	_grid(st, 40, 10, foot, false)
	st.index()
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


## How far a point of the face lies inside the outline.
static func _edge(x: float, y: float) -> float:
	if y <= SHOULDER:
		return HALF - absf(x)
	return HALF - Vector2(x, y - SHOULDER).length()


static func _grid(st: SurfaceTool, cols: int, rows: int, at: Callable, flip: bool) -> void:
	st.set_smooth_group(0)
	for j: int in rows:
		for i: int in cols:
			var a: Vector3 = at.call(i, j)
			var b: Vector3 = at.call(i + 1, j)
			var c: Vector3 = at.call(i + 1, j + 1)
			var d: Vector3 = at.call(i, j + 1)
			for p: Vector3 in ([a, c, b, a, d, c] if flip else [a, b, c, a, c, d]):
				st.set_uv(Vector2(p.x + p.z, -p.y) * 0.8)
				st.add_vertex(p)


## Rows of cut signs, a rule between, and the ends of the lines worn away.
static func _write(variant: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4400 + variant
	var img := Image.create_empty(PIXELS.x, PIXELS.y, false, Image.FORMAT_L8)
	var rows: int = 8 + variant % 2
	var pitch: float = float(PIXELS.y - 70) / rows
	for r: int in rows:
		var y: float = 52.0 + r * pitch
		var h: float = pitch * 0.62
		var x: float = 16.0 + rng.randf_range(0.0, 8.0)
		var end: float = PIXELS.x - 16.0 - (rng.randf_range(20.0, 110.0) if r == rows - 1 else rng.randf_range(0.0, 14.0))
		while x < end - 10.0:
			var w: float = h * rng.randf_range(0.38, 0.72)
			_sign(img, rng, Vector2(x, y), Vector2(w, h))
			x += w + h * (0.3 if rng.randf() > 0.2 else 0.75)
	# A closed eye over the first line: the mark every inscription in the Vale is headed with.
	var mid := Vector2(PIXELS.x * 0.5, 24.0)
	for k: int in 16:
		var a: float = float(k) / 16.0
		var b: float = float(k + 1) / 16.0
		_cut(img, mid + Vector2((a - 0.5) * 76.0, 11.0 * sin(a * PI)), mid + Vector2((b - 0.5) * 76.0, 11.0 * sin(b * PI)), 1.9)
	for k: int in 5:
		var lash: float = (k - 2) * 13.0
		_cut(img, mid + Vector2(lash, 14.0 - absf(lash) * 0.12), mid + Vector2(lash * 1.25, 21.0 - absf(lash) * 0.16), 1.5)
	var bump := Image.create_empty(PIXELS.x, PIXELS.y, false, Image.FORMAT_RGBA8)
	var mask := Image.create_empty(PIXELS.x, PIXELS.y, false, Image.FORMAT_RGBA8)
	for y: int in PIXELS.y:
		for x: int in PIXELS.x:
			var v: float = img.get_pixel(x, y).r
			bump.set_pixel(x, y, Color(1.0 - v, 1.0 - v, 1.0 - v))
			mask.set_pixel(x, y, Color(1.0, 1.0, 1.0, v))
	bump.bump_map_to_normal_map(5.0)
	bump.generate_mipmaps()
	mask.generate_mipmaps()
	return [ImageTexture.create_from_image(mask), ImageTexture.create_from_image(bump)]


static func _sign(img: Image, rng: RandomNumberGenerator, at: Vector2, size: Vector2) -> void:
	var spots: Array[Vector2] = [Vector2(0, 0), Vector2(0, 0.5), Vector2(0, 1), Vector2(1, 0), Vector2(1, 0.5), Vector2(1, 1), Vector2(0.5, 0), Vector2(0.5, 1)]
	var stem: float = [0.0, 0.5, 1.0][rng.randi() % 3]
	_cut(img, at + Vector2(stem, 0.0) * size, at + Vector2(stem, 1.0) * size, 1.8)
	for k: int in rng.randi_range(1, 3):
		var a: Vector2 = spots[rng.randi() % spots.size()]
		var b: Vector2 = Vector2(stem, [0.0, 0.33, 0.5, 0.75, 1.0][rng.randi() % 5])
		if a.distance_to(b) > 0.3:
			_cut(img, at + a * size, at + b * size, 1.6)


## One chisel stroke, soft at its edge.
static func _cut(img: Image, a: Vector2, b: Vector2, r: float) -> void:
	var low: Vector2 = (a.min(b) - Vector2.ONE * (r + 1.0)).floor().max(Vector2.ZERO)
	var high: Vector2 = (a.max(b) + Vector2.ONE * (r + 1.0)).ceil().min(Vector2(PIXELS - Vector2i.ONE))
	for y: int in range(int(low.y), int(high.y) + 1):
		for x: int in range(int(low.x), int(high.x) + 1):
			var p := Vector2(x, y)
			var v: float = clampf(r + 0.5 - p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)), 0.0, 1.0)
			if v > img.get_pixel(x, y).r:
				img.set_pixel(x, y, Color(v, v, v))
