class_name NeatLegs
extends SkeletonModifier3D
## A woman in a short skirt or in swimwear sits with her knees together, turned a little to one side, whatever the
## clip does (W28, asked for by the reviewer). ModernWear.wear() hangs it under her skeleton; standing and walking it
## leaves alone. It also tells the garments how far she sits or strides: a skirt carries the shapes "Sit", "StepL" and
## "StepR", draped in Blender over her in those poses (tools/humans/drape_skirts.py), and they are mixed in here.

const SIT_FROM := 0.62 ## height share of the thigh's fall under which she begins to sit (cosine to straight down)
const SIT_FULL := 0.30
const ASIDE := 0.24 ## radians the knees turn to her left
const KNEE_GAP := 0.112 ## metres between the middles of the knees of a figure whose hips are HIP_GAP apart
const FOOT_GAP := 0.092
const HIP_GAP := 0.200
const LIFT := 0.14 ## metres one foot is over the other when "HalfL" or "HalfR" is whole (tools/humans/drape_ease.py)
const RUN := Vector2(0.85, 1.35) ## radians between the thighs: from a step's shape to a run's
const EARLY := 0.35 ## a step's shape comes in late (drape_ease.py)
const LIFT_FROM := 0.85 ## radians a thigh swings ahead from which on a woman in a short skirt lifts it less: she jogs with short steps
const LIFT_LESS := 0.25 ## of what is over that
const TURN_FROM := 0.40 ## radians her upper chest bends and turns against her waist from which on it does so less: she jogs upright
const TURN_LESS := 0.25 ## of what is over that
const HAND: Array[String] = ["Wrist", "Thumb3", "Index4", "Middle4", "Ring4", "Pinky4"]
const FINGER := 0.012 ## half a finger
## Seated, her hands lie on her thighs, in the shape they have at rest (tried out on the figure itself, W28).
const LAID_AT := 0.54 ## of the way from the hip joint to the knee: the wrist
const LAID_OUT := 0.012 ## metres to the outer side of the thigh
const LAID_OVER := 0.042 ## metres the wrist lies over the skin of the thigh
const LAID_DOWN := 0.32 ## radians the palm slopes from there to the fingertips
const LAID_ROLL := 0.24 ## radians it leans to the outer side, as the thigh is round
const LAID_NEAR := 0.222 ## metres the clip has the hand from there at most; further off she talks with it, and it is left alone
const LAID_SPEED := 3.5 ## how much of the way between the two it goes in a second
const LAID_IN := 0.10 ## radians the fingers turn to the middle
const OPENED := 0.40 ## of the curl of the fingers that is taken out
const THUMB := 1.15 ## the thumb hangs under the palm: it is lifted beside it
const FINGERS: Dictionary = {"Index": 4, "Middle": 4, "Ring": 4, "Pinky": 4, "Thumb": 3}
const STRIDE := 0.60 ## radians between the thighs at which a step's shape is whole

var garments: Array[MeshInstance3D] = []
var skin: Skin ## of the body: the shape it was bound in, in which her feet point ahead
var clear: float = 0.0 ## metres a skirt or brief stands out to either side: hands that hang into it are held off it
var deep: float = 0.34 ## metres before and behind her middle within which it can meet a hand
var thigh: float = 0.0 ## metres from the bone to the top of her thigh, seated, where the hand lies; 0: her hands stay as the clip has them
var cloth: float = 0.0 ## how much of that is a skirt over her lap: it spans from thigh to thigh, and the hand lies flatter on it
var knees: bool = true ## false: only the shapes of the garments are driven
var sits: float = 0.0

var _bones: Dictionary = {}
var _arms: Dictionary = {}
var _hands: Dictionary = {} ## the bones of each hand that must stay off a skirt: the wrist and the curled ends of the fingers
var _laid: Dictionary = {} ## how far each hand lies
var _up := Vector3.UP
var _shapes: Array = []
var _skirted: bool = false
var _shin: Dictionary = {} ## where the ankle lies, as the bone of the shin sees it


func _ready() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	for name: String in ["UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R", "Foot.L", "Foot.R", "Head"]:
		_bones[name] = _find(sk, name)
	for name: String in ["UpperArm.L", "UpperArm.R", "Wrist.L", "Wrist.R"]:
		_arms[name] = _find(sk, name)
	for side: String in ["L", "R"]:
		_hands[side] = HAND.map(func(n: String) -> int: return _find(sk, n + "." + side)).filter(func(b: int) -> bool: return b >= 0)
	if not (_bones.values() as Array).has(-1):
		var feet: Vector3 = (sk.get_bone_global_rest(_bones["Foot.L"]).origin + sk.get_bone_global_rest(_bones["Foot.R"]).origin) * 0.5
		_up = _axis(sk.get_bone_global_rest(_bones["Head"]).origin - feet)
		for side: String in ["L", "R"]:
			_shin[side] = _bound(sk, _bones["LowerLeg." + side]).affine_inverse() * _bound(sk, _bones["Foot." + side]).origin
	for part: MeshInstance3D in garments:
		var own: Array = [part]
		for name: StringName in [&"Sit", &"StepL", &"StepR", &"HalfL", &"HalfR", &"RunL", &"RunR", &"Both", &"HighL", &"HighR"]:
			own.append(part.find_blend_shape_by_name(name))
		_skirted = _skirted or int(own[6]) >= 0
		_shapes.append(own)


func _process_modification_with_delta(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null or _bones.is_empty() or (_bones.values() as Array).has(-1):
		return
	_join_ankles(sk)
	_upright(sk)
	if _skirted:
		_lift_less(sk)
	var hip: Array[Vector3] = [_at(sk, "UpperLeg.L"), _at(sk, "UpperLeg.R")]
	var knee: Array[Vector3] = [_at(sk, "LowerLeg.L"), _at(sk, "LowerLeg.R")]
	var foot: Array[Vector3] = [_at(sk, "Foot.L"), _at(sk, "Foot.R")]
	var left: Vector3 = (hip[0] - hip[1]).slide(_up).normalized()
	var ahead: Vector3 = left.cross(_up).normalized()
	var falls: Array[float] = []
	var swings: Array[float] = []
	for k: int in 2:
		var thigh: Vector3 = (knee[k] - hip[k]).normalized()
		falls.append(-thigh.dot(_up))
		swings.append(atan2(thigh.dot(ahead), -thigh.dot(_up)))
	var lift: Array[float] = _lifts(sk)
	sits = smoothstep(SIT_FROM, SIT_FULL, maxf(falls[0], falls[1])) # both thighs must be up: a high step is no seat
	var step: float = clampf((swings[0] - swings[1]) / STRIDE, -1.0, 1.0)
	step *= pow(absf(step), EARLY) * (1.0 - sits)
	for g: Array in _shapes:
		var l: float = maxf(step, 0.0)
		var r: float = maxf(-step, 0.0)
		var ways: Array = [[g[1], sits], [g[2], l], [g[3], r]]
		if int(g[4]) >= 0 and int(g[5]) >= 0: # swimwear goes over a shape of its own while the legs pass each other
			var over: float = clampf((foot[0] - foot[1]).dot(_up) / (LIFT * hip[0].distance_to(hip[1]) / HIP_GAP), -1.0, 1.0) * clampf((0.75 - absf(step)) / 0.4, 0.0, 1.0) * (1.0 - sits)
			ways = [[g[1], sits], [g[2], l * (1.0 - absf(over))], [g[3], r * (1.0 - absf(over))], [g[4], maxf(over, 0.0)], [g[5], maxf(-over, 0.0)]]
		if int(g[6]) >= 0 and int(g[7]) >= 0: # a skirt has shapes for a run too
			var run_: float = smoothstep(RUN.x, RUN.y, absf(swings[0] - swings[1]))
			ways.append([g[6], float(ways[1][1]) * run_])
			ways.append([g[7], float(ways[2][1]) * run_])
			ways[1][1] = float(ways[1][1]) * (1.0 - run_)
			ways[2][1] = float(ways[2][1]) * (1.0 - run_)
		if int(g[8]) >= 0: # what closes the lap by itself has shapes for lifted thighs too (drape_ease.py: lifted)
			var lead: float = maxf(lift[0], lift[1])
			var trail: float = minf(lift[0], lift[1])
			var both: float = clampf(minf(1.8 * trail, 0.52 + 0.48 * trail), 0.0, 1.0) * smoothstep(0.60, 0.90, lead)
			var high: float = (1.0 - both) * smoothstep(0.86, 1.00, lead) * smoothstep(-0.40, -0.05, trail)
			for k: int in range(1, ways.size()):
				ways[k][1] = float(ways[k][1]) * (1.0 - (both + high) * (1.0 - sits))
			ways.append([g[8], both * (1.0 - sits)])
			ways.append([g[9 if lift[0] > lift[1] else 10], high * (1.0 - sits)])
			ways.append([g[10 if lift[0] > lift[1] else 9], 0.0])
		for pair: Array in ways:
			if int(pair[0]) >= 0:
				(g[0] as MeshInstance3D).set_blend_shape_value(int(pair[0]), float(pair[1]))
	if clear > 0.0 and sits < 0.999 and not (_arms.values() as Array).has(-1):
		_hold_off(sk, (hip[0] + hip[1]) * 0.5, left, ahead, hip[0].distance_to(hip[1]) / HIP_GAP)
	if not knees or sits < 0.001:
		if sits >= 0.001:
			_lay_hands(sk, delta)
		return
	var size: float = hip[0].distance_to(hip[1]) / HIP_GAP
	var middle: Vector3 = (hip[0] + hip[1]) * 0.5
	var way: Vector3 = ahead.rotated(_up, ASIDE)
	var across: Vector3 = _up.cross(way).normalized()
	var fall: float = ((knee[0] - hip[0]).dot(_up) + (knee[1] - hip[1]).dot(_up)) * 0.5
	var low: float = minf(foot[0].dot(_up), foot[1].dot(_up))
	for k: int in 2:
		var s: float = 1.0 if k == 0 else -1.0
		var side: String = "L" if k == 0 else "R"
		var long: float = hip[k].distance_to(knee[k])
		# the knee lies on the sphere of the thigh, at the clip's own height, beside the other one
		var beside: Vector3 = middle.slide(_up) + across * (s * KNEE_GAP * 0.5 * size)
		var off: Vector3 = beside - hip[k].slide(_up)
		var sideways: float = off.dot(across)
		var run: float = sqrt(maxf(long * long - fall * fall - sideways * sideways, 0.0))
		var to: Vector3 = across * sideways + way * run + _up * fall
		var upper := Quaternion((knee[k] - hip[k]).normalized(), to.normalized())
		upper = Quaternion.IDENTITY.slerp(upper, sits)
		_turn(sk, "UpperLeg." + side, upper)
		var now: Vector3 = _at(sk, "LowerLeg." + side)
		var shin: float = knee[k].distance_to(foot[k])
		var drop: float = clampf(now.dot(_up) - low, 0.0, shin * 0.999)
		var out: Vector3 = across * (s * (FOOT_GAP - KNEE_GAP) * 0.5 * size) - across * 0.10 * size * drop / maxf(shin, 0.001) * (shin / size) / 0.45
		var reach: float = sqrt(maxf(shin * shin - drop * drop - out.length_squared(), 0.0))
		var bent: float = signf((foot[k] - knee[k]).dot(ahead))
		var ankle: Vector3 = now + out + way * reach * bent - _up * drop
		var from: Vector3 = now + upper * (foot[k] - knee[k])
		var lower := Quaternion((from - now).normalized(), (ankle - now).normalized())
		_turn(sk, "LowerLeg." + side, Quaternion.IDENTITY.slerp(lower, sits))
		var b: int = _bones["Foot." + side]
		var t: Transform3D = sk.get_bone_global_pose(b)
		var toe: Vector3 = _toe(t, sk, b)
		var yaw: float = toe.slide(_up).normalized().signed_angle_to(way, _up) * sits
		t.basis = Basis(_up, yaw) * t.basis
		t.origin = foot[k].lerp(ankle, sits)
		sk.set_bone_global_pose(b, t)
	_lay_hands(sk, delta)


## The clips for sitting hold the hands clawed and up to three centimetres in the thigh. Seated, each hand lies on its own
## thigh: the arm bends to bring the wrist there, the palm looks down, the fingers are those of a hand at rest.
func _lay_hands(sk: Skeleton3D, delta: float) -> void:
	if thigh <= 0.0 or (_arms.values() as Array).has(-1):
		return
	var hips: Vector3 = (_at(sk, "UpperLeg.L") + _at(sk, "UpperLeg.R")) * 0.5
	var size: float = _at(sk, "UpperLeg.L").distance_to(_at(sk, "UpperLeg.R")) / HIP_GAP
	var spans: float = smoothstep(0.012, 0.040, cloth)
	var roll: float = LAID_ROLL * (1.0 - spans)
	var down: float = LAID_DOWN * (1.0 - 0.45 * spans)
	for side: String in ["L", "R"]:
		var elbow_bone: int = _find(sk, "LowerArm." + side)
		var bones: Dictionary = {}
		for finger: String in FINGERS:
			for k: int in range(1, int(FINGERS[finger]) + 1):
				bones[finger + str(k)] = _find(sk, "%s%d.%s" % [finger, k, side])
		if elbow_bone < 0 or bones.values().has(-1):
			return
		var hip: Vector3 = _at(sk, "UpperLeg." + side)
		var along: Vector3 = _at(sk, "LowerLeg." + side) - hip
		var u: Vector3 = along.normalized()
		var n: Vector3 = _up.slide(u).normalized()
		var out: Vector3 = n.cross(u)
		out = out if out.dot(hip - hips) > 0.0 else -out
		var shoulder: Vector3 = sk.get_bone_global_pose(_arms["UpperArm." + side]).origin
		var elbow: Vector3 = sk.get_bone_global_pose(elbow_bone).origin
		var wrist: Vector3 = sk.get_bone_global_pose(_arms["Wrist." + side]).origin
		var place: Vector3 = hip + along * LAID_AT + n * (thigh + LAID_OVER) * size + out * LAID_OUT * size
		var lies: float = 1.0 if wrist.distance_to(place - n * cloth * size) < LAID_NEAR * size else 0.0
		_laid[side] = move_toward(float(_laid.get(side, lies)), lies, delta * LAID_SPEED)
		var laid: float = sits * smoothstep(0.0, 1.0, float(_laid[side]))
		if laid < 0.001:
			continue
		var to: Vector3 = wrist.lerp(place, laid)
		var a: float = shoulder.distance_to(elbow)
		var c: float = elbow.distance_to(wrist)
		var d: Vector3 = (to - shoulder).normalized()
		var far: float = minf(shoulder.distance_to(to), (a + c) * 0.995)
		var pole: Vector3 = ((elbow - shoulder).slide(d).normalized() + out * 0.35 * laid).slide(d).normalized()
		var on: float = (a * a - c * c + far * far) / (2.0 * far)
		var bent: Vector3 = shoulder + d * on + pole * sqrt(maxf(a * a - on * on, 0.0))
		_by(sk, _arms["UpperArm." + side], Quaternion((elbow - shoulder).normalized(), (bent - shoulder).normalized()))
		elbow = sk.get_bone_global_pose(elbow_bone).origin
		wrist = sk.get_bone_global_pose(_arms["Wrist." + side]).origin
		_by(sk, elbow_bone, Quaternion((wrist - elbow).normalized(), (shoulder + d * far - elbow).normalized()))
		# the hand as it was made, turned as a whole: back of the hand up, fingers to the knee
		var made: Vector3 = _bound(sk, _arms["Wrist." + side]).origin
		var f: Vector3 = (_bound(sk, bones["Middle2"]).origin - made).normalized()
		var back: Vector3 = (_bound(sk, bones["Index2"]).origin - made).cross(_bound(sk, bones["Pinky2"]).origin - made) * (1.0 if side == "L" else -1.0)
		back = back.slide(f).normalized()
		var f_to: Vector3 = u * cos(LAID_IN) - out * sin(LAID_IN)
		f_to = (f_to * cos(down) - n * sin(down)).normalized()
		var n_to: Vector3 = (n * cos(roll) + out * sin(roll)).slide(f_to).normalized()
		var turn: Basis = Basis(f_to, n_to, f_to.cross(n_to)) * Basis(f, back, f.cross(back)).inverse()
		_as_made(sk, _arms["Wrist." + side], turn, laid)
		for finger: String in FINGERS:
			var last: int = FINGERS[finger]
			for k: int in range(1, last + 1):
				_as_made(sk, bones[finger + str(k)], turn, laid)
			for k: int in range(last - 2, last):
				var from: Vector3 = sk.get_bone_global_pose(bones[finger + str(k)]).origin
				var v: Vector3 = (sk.get_bone_global_pose(bones[finger + str(k + 1)]).origin - from).normalized()
				var flat: Vector3 = (v - n_to * v.dot(n_to) * (THUMB if finger == "Thumb" else OPENED)).normalized()
				_by(sk, bones[finger + str(k)], Quaternion.IDENTITY.slerp(Quaternion(v, flat), laid))


## A bone turned as the body was bound, and then by `turn`; as far as `laid` says.
func _as_made(sk: Skeleton3D, bone: int, turn: Basis, laid: float) -> void:
	var now: Basis = sk.get_bone_global_pose(bone).basis.orthonormalized()
	var want: Basis = turn * _bound(sk, bone).basis.orthonormalized()
	_by(sk, bone, Quaternion.IDENTITY.slerp(Quaternion((want * now.inverse()).orthonormalized()), laid))


func _by(sk: Skeleton3D, bone: int, by: Quaternion) -> void:
	var t: Transform3D = sk.get_bone_global_pose(bone)
	t.basis = Basis(by) * t.basis
	sk.set_bone_global_pose(bone, t)


## The walk of the clips lets the foot trail behind its shin (up to 14 cm at the step of the right foot), and the ankle is
## drawn out between them. The foot goes to the end of the shin, at the height the clip gives it, and the knee makes up for that.
func _join_ankles(sk: Skeleton3D) -> void:
	var size: float = _at(sk, "UpperLeg.L").distance_to(_at(sk, "UpperLeg.R")) / HIP_GAP # the skeleton has units of its own
	for side: String in ["L", "R"]:
		var hip: Vector3 = _at(sk, "UpperLeg." + side)
		var knee: Vector3 = _at(sk, "LowerLeg." + side)
		var f: Transform3D = sk.get_bone_global_pose(_bones["Foot." + side])
		var end: Vector3 = sk.get_bone_global_pose(_bones["LowerLeg." + side]) * (_shin[side] as Vector3)
		if end.distance_to(f.origin) < 0.002 * size:
			continue
		var a: float = hip.distance_to(knee)
		var b: float = knee.distance_to(end)
		var to: Vector3 = end.slide(_up) + _up * f.origin.dot(_up) - hip
		var far: float = clampf(to.length(), absf(a - b) * 1.01, (a + b) * 0.999)
		to = to.normalized()
		var bend: Vector3 = (knee - hip).slide(to)
		if bend.length() < 0.0005 * size:
			continue
		var along: float = (a * a - b * b + far * far) / (2.0 * far)
		var new_knee: Vector3 = hip + to * along + bend.normalized() * sqrt(maxf(a * a - along * along, 0.0))
		var ankle: Vector3 = hip + to * far
		var upper := Quaternion((knee - hip).normalized(), (new_knee - hip).normalized())
		_turn(sk, "UpperLeg." + side, upper)
		new_knee = _at(sk, "LowerLeg." + side)
		_turn(sk, "LowerLeg." + side, Quaternion((upper * (end - knee)).normalized(), (ankle - new_knee).normalized()))
		f.origin = sk.get_bone_global_pose(_bones["LowerLeg." + side]) * (_shin[side] as Vector3)
		sk.set_bone_global_pose(_bones["Foot." + side], f)


## The jog of the clips wrings the trunk by up to 46 degrees over one joint; no fitted top lies smooth over that. What goes
## beyond an easy bend is mostly left out; the arms go along, the head keeps looking where it looked.
func _upright(sk: Skeleton3D) -> void:
	var waist: int = _find(sk, "Torso")
	var chest: int = _find(sk, "Chest")
	var neck: int = _find(sk, "Neck")
	if waist < 0 or chest < 0 or neck < 0:
		return
	var turned := func(b: int) -> Basis: return sk.get_bone_global_pose(b).basis.orthonormalized() * _bound(sk, b).basis.orthonormalized().inverse()
	var under: Basis = turned.call(waist)
	var by := Quaternion((under.inverse() * (turned.call(chest) as Basis)).orthonormalized())
	var angle: float = by.get_angle()
	if angle > PI:
		by = -by
		angle = by.get_angle()
	if angle <= TURN_FROM or angle > 2.0:
		return
	var axis: Vector3 = (under * by.get_axis()).normalized()
	var back := Basis(axis, (TURN_FROM - angle) * (1.0 - TURN_LESS))
	var head: Basis = sk.get_bone_global_pose(neck).basis
	var t: Transform3D = sk.get_bone_global_pose(chest)
	t.basis = back * t.basis
	sk.set_bone_global_pose(chest, t)
	var n: Transform3D = sk.get_bone_global_pose(neck)
	n.basis = head
	sk.set_bone_global_pose(neck, n)


## How far each thigh is lifted, in radians, as her hips see it: in a sprint they lean ahead, and what she wears with them.
func _lifts(sk: Skeleton3D) -> Array[float]:
	var up: Vector3 = _hip_up(sk)
	var left: Vector3 = (_at(sk, "UpperLeg.L") - _at(sk, "UpperLeg.R")).slide(up).normalized()
	var ahead: Vector3 = left.cross(up).normalized()
	var out: Array[float] = []
	for side: String in ["L", "R"]:
		var thigh: Vector3 = _at(sk, "LowerLeg." + side) - _at(sk, "UpperLeg." + side)
		out.append(atan2(thigh.dot(ahead), -thigh.dot(up)))
	return out


func _hip_up(sk: Skeleton3D) -> Vector3:
	var hips: int = _find(sk, "Hips")
	return _up if hips < 0 else sk.get_bone_global_pose(hips).basis.orthonormalized() * (_bound(sk, hips).basis.orthonormalized().inverse() * _up)


## In a short skirt nobody runs with the knee at the height of the hip: the whole leg comes down about its hip joint.
func _lift_less(sk: Skeleton3D) -> void:
	var up: Vector3 = _hip_up(sk)
	var left: Vector3 = (_at(sk, "UpperLeg.L") - _at(sk, "UpperLeg.R")).slide(up).normalized()
	var both: Array[float] = _lifts(sk)
	for k: int in 2:
		var over: float = maxf(both[k] - LIFT_FROM, 0.0) * (1.0 - LIFT_LESS) * smoothstep(1.35, 1.05, both[1 - k]) # with both thighs up she sits
		if over < 0.001:
			continue
		var side: String = "L" if k == 0 else "R"
		var by := Quaternion(left, over)
		var hip: Vector3 = _at(sk, "UpperLeg." + side)
		var foot: Transform3D = sk.get_bone_global_pose(_bones["Foot." + side])
		var shin: Transform3D = sk.get_bone_global_pose(_bones["LowerLeg." + side])
		_turn(sk, "UpperLeg." + side, by)
		sk.set_bone_global_pose(_bones["LowerLeg." + side], Transform3D(Basis(by) * shin.basis, hip + by * (shin.origin - hip)))
		sk.set_bone_global_pose(_bones["Foot." + side], Transform3D(Basis(by) * foot.basis, hip + by * (foot.origin - hip)))


## An arm that hangs into the skirt is swung out from the shoulder until wrist and fingers lie beside the cloth, which
## from above is an oval: as wide as `clear`, `deep` to the front and to the back.
func _hold_off(sk: Skeleton3D, middle: Vector3, left: Vector3, ahead: Vector3, size: float) -> void:
	for side: String in ["L", "R"]:
		var s: float = 1.0 if side == "L" else -1.0
		var shoulder: Vector3 = sk.get_bone_global_pose(_arms["UpperArm." + side]).origin
		var hand: Array = _hands[side].map(func(bone: int) -> Vector3: return sk.get_bone_global_pose(bone).origin)
		var turn: float = swing(hand, shoulder, middle, left * s, ahead, _up, Vector2(clear, deep), size)
		if turn <= 0.0:
			continue
		var t: Transform3D = sk.get_bone_global_pose(_arms["UpperArm." + side])
		t.basis = Basis(ahead, s * turn * (1.0 - sits)) * t.basis
		sk.set_bone_global_pose(_arms["UpperArm." + side], t)


## Radians the arm swings out so that every point of the `hand` lies beside the oval `room` (half its width, its depth);
## `out` is the way to this side, `size` how much larger she is than the measures.
static func swing(hand: Array, shoulder: Vector3, middle: Vector3, out: Vector3, ahead: Vector3, up: Vector3, room: Vector2, size: float) -> float:
	var turn: float = 0.0
	for at: Vector3 in hand:
		var from: Vector3 = (at - middle) / size
		var along: float = from.dot(ahead) / room.y
		var fall: float = (shoulder - at).dot(up)
		if absf(along) >= 1.0 or fall <= 0.0:
			continue
		# a hand lifted over the skirt is clear of it already
		var lack: float = maxf(room.x * sqrt(1.0 - along * along) + FINGER - from.dot(out), 0.0) * size
		turn = maxf(turn, lack / fall * smoothstep(0.20, 0.10, from.dot(up)))
	return minf(turn, 0.34)


## Which way a foot points now: at rest every foot points where the figure looks.
func _toe(t: Transform3D, sk: Skeleton3D, b: int) -> Vector3:
	var rest: Transform3D = _bound(sk, b)
	var left: Vector3 = (_bound(sk, _bones["UpperLeg.L"]).origin - _bound(sk, _bones["UpperLeg.R"]).origin).normalized()
	return t.basis.orthonormalized() * (rest.basis.orthonormalized().inverse() * left.cross(_up).normalized())


func _bound(sk: Skeleton3D, b: int) -> Transform3D:
	if skin != null:
		for k: int in skin.get_bind_count():
			if skin.get_bind_bone(k) == b or skin.get_bind_name(k) == StringName(sk.get_bone_name(b)):
				return skin.get_bind_pose(k).affine_inverse()
	return sk.get_bone_global_rest(b)


func _turn(sk: Skeleton3D, bone: String, by: Quaternion) -> void:
	var t: Transform3D = sk.get_bone_global_pose(_bones[bone])
	t.basis = Basis(by) * t.basis
	sk.set_bone_global_pose(_bones[bone], t)


func _at(sk: Skeleton3D, bone: String) -> Vector3:
	return sk.get_bone_global_pose(_bones[bone]).origin


static func _axis(v: Vector3) -> Vector3:
	var a: Vector3 = v.abs()
	if a.x > a.y and a.x > a.z:
		return Vector3(signf(v.x), 0, 0)
	return Vector3(0, signf(v.y), 0) if a.y > a.z else Vector3(0, 0, signf(v.z))


## Godot writes the dots of bone names as underscores in some imports.
static func _find(sk: Skeleton3D, name: String) -> int:
	var b: int = sk.find_bone(name)
	return b if b >= 0 else sk.find_bone(name.replace(".", "_"))
