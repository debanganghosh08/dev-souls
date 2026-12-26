extends RefCounted
## A face of one's own for everybody who shares one of the few heads of tools/build_folk.py. A person's id always
## draws the same face; the many of one enemy kind take turns through a handful. The shape itself is made by
## face.gdshaderinc, so it costs no model and no texture: only these numbers.

## The tip of the nose of each resting body: height and depth in metres, read off the files.
const NOSES := {
	"folk_broad": Vector2(1.711, 0.194), "folk_crone": Vector2(1.724, 0.255), "folk_dead": Vector2(1.708, 0.190),
	"folk_elder": Vector2(1.692, 0.197), "folk_lad": Vector2(1.714, 0.185), "folk_man": Vector2(1.713, 0.187),
	"folk_woman": Vector2(1.719, 0.216), "folk_youth": Vector2(1.721, 0.211),
	"folk_w_slim": Vector2(1.716, 0.214), "folk_w_hourglass": Vector2(1.724, 0.205), "folk_w_round": Vector2(1.720, 0.215),
	"folk_w_tall": Vector2(1.725, 0.195), "folk_w_petite": Vector2(1.716, 0.212), "folk_w_matron": Vector2(1.727, 0.220), "folk_w_smith": Vector2(1.719, 0.179),
	"folk_w_middle": Vector2(1.723, 0.235), "folk_w_elder": Vector2(1.727, 0.255), "folk_w_hunter": Vector2(1.714, 0.196),
}
## How many faces the fighters of one kind have between them.
const CROWD := 5
## Women and children keep a softer jaw and brow.
const SOFT: Array[String] = ["folk_woman", "folk_youth", "folk_crone"]
## The women of tools/build_women.py have bones of their own already: what is drawn over them is slight.
const NEW := "folk_w_"
const SLIGHT := 0.6
const SHAPES: Array[String] = ["heart", "almond", "long", "round", "diamond", "soft_square", "gamine", "aquiline", "full", "calm"]


## -> {} for a body without a face of its own, else what FolkLook.paint hands to the shaders.
static func of(model_path: String, key: String, turn: int = 0) -> Dictionary:
	var body: String = model_path.get_file().get_basename()
	if not NOSES.has(body):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [key, turn % CROWD])
	var soft: float = 0.55 if SOFT.has(body) else 1.0
	var much: float = SLIGHT if body.begins_with(NEW) else 1.0
	soft *= much
	var face := {
		"nose_at": NOSES[body],
		"face_nose": Vector3(_draw(rng), _draw(rng), _draw(rng)) * much,
		"face_side": Vector4(_draw(rng) * much, _draw(rng) * much, _draw(rng) * soft, _draw(rng) * soft),
		"face_brow": _draw(rng) * soft,
	}
	if body.begins_with(NEW): # a friendly face at rest: no heavy jaw, no ridge over the eyes
		var side: Vector4 = face["face_side"]
		face["face_side"] = Vector4(side.x, side.y, -absf(side.z), -absf(side.w) * 0.6)
		face["face_brow"] = -absf(float(face["face_brow"]))
		var nose: Vector3 = face["face_nose"]
		face["face_nose"] = Vector3(nose.x * 0.7, nose.y, -absf(nose.z)) # slim wings
	return face


## What a look says of its own face, `face`: {"nose": [tip, bridge, wings], "side": [cheeks, cheekbones, jaw, chin],
## "brow": x}, and in `shape` one of SHAPES or several, {"heart": 0.7, "full": 0.4}.
static func asked(face: Dictionary, look: Dictionary) -> Dictionary:
	var said: Dictionary = look.get("face", {})
	if face.is_empty() or said.is_empty():
		return face
	var out: Dictionary = face.duplicate()
	if said.has("nose"):
		out["face_nose"] = Vector3(said["nose"][0], said["nose"][1], said["nose"][2])
	if said.has("side"):
		out["face_side"] = Vector4(said["side"][0], said["side"][1], said["side"][2], said["side"][3])
	if said.has("brow"):
		out["face_brow"] = float(said["brow"])
	return out


## Gives the new women the shape of face their look names, or one that hangs on who they are. It is cut into the head
## itself (blend shapes; tools/humans/folk_faces.json), and ears and hairline stay where they are. `ways` lie over it.
static func set_shape(part: MeshInstance3D, key: String, look: Dictionary, ways: Dictionary = {}) -> void:
	if part.get_blend_shape_count() == 0:
		return
	var said: Variant = (look.get("face", {}) as Dictionary).get("shape", SHAPES[absi(hash("shape/" + key)) % SHAPES.size()])
	var shapes: Dictionary = (said as Dictionary).merged(ways) if said is Dictionary else ways.merged({str(said): 1.0})
	for name: String in shapes:
		var k: int = part.find_blend_shape_by_name(name)
		if k >= 0:
			part.set_blend_shape_value(k, clampf(float(shapes[name]), 0.0, 1.0))


## How dark or pale the skin is over its sheet.
static func tone(key: String, turn: int = 0) -> float:
	return 0.86 + 0.26 * (absi(hash("tone/%s/%d" % [key, turn % CROWD])) % 1000) / 1000.0


# Rarely near nothing: a face half way between two others is nobody's.
static func _draw(rng: RandomNumberGenerator) -> float:
	var x: float = rng.randf_range(-1.0, 1.0)
	return signf(x) * pow(absf(x), 0.6)
