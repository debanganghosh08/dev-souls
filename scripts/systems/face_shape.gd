extends RefCounted
## A face of one's own for everybody who shares one of the few heads of tools/build_folk.py. A person's id always
## draws the same face; the many of one enemy kind take turns through a handful. The shape itself is made by
## face.gdshaderinc, so it costs no model and no texture: only these numbers.

## The tip of the nose of each resting body: height and depth in metres, read off the files.
const NOSES := {
	"folk_broad": Vector2(1.711, 0.194), "folk_crone": Vector2(1.724, 0.255), "folk_dead": Vector2(1.708, 0.190),
	"folk_elder": Vector2(1.692, 0.197), "folk_lad": Vector2(1.714, 0.185), "folk_man": Vector2(1.713, 0.187),
	"folk_woman": Vector2(1.719, 0.216), "folk_youth": Vector2(1.721, 0.211),
}
## How many faces the fighters of one kind have between them.
const CROWD := 5
## Women and children keep a softer jaw and brow.
const SOFT: Array[String] = ["folk_woman", "folk_youth", "folk_crone"]


## -> {} for a body without a face of its own, else what FolkLook.paint hands to the shaders.
static func of(model_path: String, key: String, turn: int = 0) -> Dictionary:
	var body: String = model_path.get_file().get_basename()
	if not NOSES.has(body):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [key, turn % CROWD])
	var soft: float = 0.55 if SOFT.has(body) else 1.0
	return {
		"nose_at": NOSES[body],
		"face_nose": Vector3(_draw(rng), _draw(rng), _draw(rng)),
		"face_side": Vector4(_draw(rng), _draw(rng), _draw(rng) * soft, _draw(rng) * soft),
		"face_brow": _draw(rng) * soft,
	}


## How dark or pale the skin is over its sheet.
static func tone(key: String, turn: int = 0) -> float:
	return 0.86 + 0.26 * (absi(hash("tone/%s/%d" % [key, turn % CROWD])) % 1000) / 1000.0


# Rarely near nothing: a face half way between two others is nobody's.
static func _draw(rng: RandomNumberGenerator) -> float:
	var x: float = rng.randf_range(-1.0, 1.0)
	return signf(x) * pow(absf(x), 0.6)
