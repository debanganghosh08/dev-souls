extends RefCounted
## W33. A kiss on the cheek, for poses.gd: one hand of hers on the breast of his coat and one on his arm, up on tiptoe
## to a taller man and down at the knee to a shorter one; her mouth finds his left cheek. He stands upright and turns his
## face aside for it. `p` is that pose.

## From the head's bone to the cheek (aside, ahead, down), and from hers to her lips, metres of a grown head.
const CHEEK := Vector3(0.068, 0.058, 0.004)
const LIPS := 0.128
const LOW := 0.026
## How far she bends at the waist at most, how little he does, and how far his face goes round, radians.
const LEAN := 0.34
const BENDS := 0.03
const TURNS := 0.72


static func play(p: SkeletonModifier3D, bones: Skeleton3D, mine: Transform3D, theirs: Transform3D, fwd: Vector3, right: Vector3, w: float) -> void:
	var higher: float = (p._their(theirs, "Head") as Vector3).y - (p._my(bones, mine, "Head") as Vector3).y
	if p.lead:
		p._turn(bones, mine, "Torso", Basis(right, -BENDS * w))
		p._dip(bones, mine, fwd, clampf(-higher - p.TIPTOE - 0.03, 0.0, p.DIP) * w)
		# his left cheek to her: the face goes round to his right
		p._turn(bones, mine, "Neck", Basis(Vector3.UP, -TURNS * 0.35 * w))
		p._turn(bones, mine, "Head", Basis(Vector3.UP, -TURNS * 0.65 * w) * Basis(fwd, 0.06 * w))
		return
	p._tiptoe(bones, mine, right, clampf(higher, 0.0, p.TIPTOE) * w)
	var side: Vector3 = right # his left is her right
	var turned := Basis(Vector3.UP, -TURNS)
	var out: Vector3 = turned * (side * 0.8 - fwd * 0.6)
	var look: Vector3 = -out
	var spot: Vector3 = p._seen(theirs, "Head") + turned * (side * CHEEK.x - fwd * CHEEK.y) + Vector3.DOWN * CHEEK.z
	var goal: Vector3 = spot + out * LIPS + Vector3.UP * LOW
	for again: int in 3: # what is left of the way, by bending at the waist, and at the knee when she is the taller
		var left: Vector3 = goal - p._my(bones, mine, "Head")
		var ahead: float = clampf(left.dot(fwd) / p.BOW, -0.2, LEAN if again == 0 else 0.12)
		var aside: float = clampf(left.dot(side) / p.BOW, -0.25, 0.25)
		p._turn(bones, mine, "Torso", Basis(right, -ahead * w) * Basis(fwd, aside * w))
		if again == 0:
			p._dip(bones, mine, fwd, clampf((p._my(bones, mine, "Head") as Vector3).y - goal.y, 0.0, p.DIP) * w)
	var face: Vector3 = p._face(bones, mine)
	var level: Vector3 = Vector3(face.x, 0.0, face.z).normalized()
	p._turn(bones, mine, "Head", Basis(Vector3.UP, clampf(level.signed_angle_to(look, Vector3.UP), -0.9, 0.9) * w))
	face = p._face(bones, mine)
	p._turn(bones, mine, "Head", Basis(look.cross(Vector3.UP).normalized(), clampf(-asin(clampf(face.y, -1.0, 1.0)), -0.6, 0.6) * w) * Basis(look, -0.12 * w))
	# her left hand on his coat, her right about his arm
	var chest: Vector3 = p._seen(theirs, "Chest")
	var coat: Vector3 = chest - fwd * p.COAT_FRONT - right * 0.07 + Vector3.UP * 0.05
	p._reach(bones, mine, "L", coat, -right * 0.7 + Vector3.DOWN, w)
	p._lay(bones, mine, "L", Vector3.UP - right * 0.3 + fwd * 0.35, fwd, w)
	var arm: Vector3 = (p._seen(theirs, "UpperArmL") as Vector3).lerp(p._seen(theirs, "LowerArmL"), 0.45)
	p._reach(bones, mine, "R", arm + right * 0.07 - fwd * 0.07, right * 0.8 + Vector3.DOWN, w)
	p._lay(bones, mine, "R", fwd + Vector3.UP * 0.5, -right, w)
