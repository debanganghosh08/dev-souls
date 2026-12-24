extends RefCounted
## Ground worn by feet: the paths tools/lay_paths.gd found from every door to the road (data/areas/<area>_paths.json),
## drawn once into a map of the whole area at half a metre a texel. The terrain shader reads the map as a texture and
## the grass asks it blade by blade, so the earth and the gap in the grass are the same path.

const FOLDER := "res://data/areas/"
const CELL := 0.5
## Metres over which a path fades into the grass beside it.
const FEATHER := 1.0

static var _areas: Dictionary = {}

var size: float = 0.0
var length: float = 0.0
var _side: int = 0
var _wear := PackedByteArray()
var _texture: ImageTexture


## The worn ground of `area`, or null where nobody has walked. Read once and kept.
static func of(area: String) -> RefCounted:
	if not _areas.has(area):
		var path: String = FOLDER + area + "_paths.json"
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_areas[area] = null
		if data is Dictionary:
			var made: RefCounted = (load("res://scripts/systems/footpaths.gd") as GDScript).new()
			made.call(&"draw", data)
			_areas[area] = made
	return _areas[area]


## `data`: {size, paths: [{half, wear, points: [x, z, x, z, ...]}], yards: [[x, z, radius, wear], ...]}.
func draw(data: Dictionary) -> void:
	size = maxf(1.0, float(data.get("size", 2048.0)))
	_side = int(size / CELL)
	_wear.resize(_side * _side)
	for raw: Variant in data.get("paths", []):
		var row: Dictionary = raw
		var points: Array = row.get("points", [])
		var half: float = float(row.get("half", 0.7))
		var wear: float = float(row.get("wear", 0.9))
		for i: int in range(0, points.size() - 3, 2):
			var a := Vector2(float(points[i]), float(points[i + 1]))
			var b := Vector2(float(points[i + 2]), float(points[i + 3]))
			length += a.distance_to(b)
			_stroke(a, b, half, FEATHER, wear)
	for raw: Variant in data.get("yards", []):
		var yard: Array = raw
		var at := Vector2(float(yard[0]), float(yard[1]))
		var radius: float = float(yard[2])
		_stroke(at, at, radius * 0.45, radius * 0.55, float(yard[3]))


## How bare the ground is at (x, z): 0 untrodden, 1 beaten earth.
func at(x: float, z: float) -> float:
	var i: int = int((x + size * 0.5) / CELL)
	var j: int = int((z + size * 0.5) / CELL)
	if i < 0 or j < 0 or i >= _side or j >= _side:
		return 0.0
	return float(_wear[j * _side + i]) / 255.0


func texture() -> ImageTexture:
	if _texture == null and _side > 0:
		_texture = ImageTexture.create_from_image(Image.create_from_data(_side, _side, false, Image.FORMAT_R8, _wear))
	return _texture


func _stroke(a: Vector2, b: Vector2, half: float, feather: float, wear: float) -> void:
	var reach: float = half + feather
	var shift: float = size * 0.5
	var low: Vector2 = (a.min(b) - Vector2.ONE * reach + Vector2.ONE * shift) / CELL
	var high: Vector2 = (a.max(b) + Vector2.ONE * reach + Vector2.ONE * shift) / CELL
	var ab: Vector2 = b - a
	var long2: float = maxf(ab.length_squared(), 0.000001)
	for j: int in range(maxi(0, int(low.y)), mini(_side - 1, int(high.y)) + 1):
		var z: float = (float(j) + 0.5) * CELL - shift
		for i: int in range(maxi(0, int(low.x)), mini(_side - 1, int(high.x)) + 1):
			var p := Vector2((float(i) + 0.5) * CELL - shift, z)
			var off: float = p.distance_to(a + ab * clampf((p - a).dot(ab) / long2, 0.0, 1.0))
			if off >= reach:
				continue
			var v: int = int(255.0 * wear * (1.0 - smoothstep(half, reach, off)))
			var k: int = j * _side + i
			if v > _wear[k]:
				_wear[k] = v
