extends "res://tests/test_case.gd"
## A woman in swimwear keeps to a walk, is asked to no dance, and has her everyday outfit on when she follows the player
## away from the water (W28): the swimwear is cut for standing, sitting and walking, and a run would open it.

const Wear := preload("res://scripts/systems/modern_wear.gd")
const Worn := preload("res://scripts/systems/people/worn.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Book := preload("res://scripts/systems/romance/drawn_book.gd")
const BOTTOMS: Dictionary = {"aurora_bikini": "D_Brief", "aurora_gym_run": "D_Runshorts"} ## what fits so closely that a hand would sink into her
const FLESH: Dictionary = {"Wrist": 0.018, "Index4": 0.008, "Middle4": 0.008, "Ring4": 0.008, "Pinky4": 0.008} ## metres from the bone to the skin on it


func _swimmers() -> Array[String]:
	var out: Array[String] = []
	var said: Dictionary = Wear.who().get("women", {})
	for id: String in said:
		if said[id].has("swim"):
			out.append(id)
	return out


func _is_swim(look: Dictionary) -> bool:
	return bool(Wear.book().get("dresses", {}).get(str(look.get("modern", "")), {}).get("swim", false))


func test_in_swimwear_she_walks() -> void:
	assert_true(_swimmers().size() >= 3, "somebody has swimwear")
	for id: String in _swimmers():
		var gait: String = str(Women.of(id).get("walk", "Walk_Slow")) # as cast_npc.gd asks for it
		assert_true(gait.begins_with("Walk"), "%s keeps to a walk, not %s" % [id, gait])


func test_who_follows_the_player_is_in_her_everyday_outfit() -> void:
	for id: String in _swimmers():
		var look: Dictionary = Worn.look(id, Women.of(id)) # as companion.gd asks for it
		assert_false(_is_swim(look), id + " changes before she comes along")
		assert_false(look.is_empty(), id + " is dressed")


func test_in_swimwear_nobody_dances() -> void:
	# drawn_life.gd sets `swimwear` from what she wears; with everything else as it should be that alone says no
	var fine: Dictionary = {"level": 0, "playing": true, "child": INF, "foe": INF, "health": 1.0, "hers": 1.0, "since": 400.0, "rain": 0.0}
	assert_eq(Book.why_not(fine), "", "in her everyday outfit she may be asked")
	fine["swimwear"] = true
	assert_eq(Book.why_not(fine), "swimwear", "in swimwear she is not asked")
	assert_eq(Book.why_no_visit(fine), "swimwear", "nor does she come over for it")


## Standing and through the walk her hands hang beside the hip and not in it. What they must stay out of is measured here
## on the mesh itself: half the width of the bottom, as deep before and behind her hip joints as it is.
func test_hands_hang_beside_the_hip() -> void:
	for outfit: String in BOTTOMS:
		var look: Dictionary = {"model": "characters/folk_w_hourglass.glb", "body": "hourglass", "hero": "aurora", "age": 27, "modern": outfit}
		var model: Node3D = Wear.build(look, "w28_hands")
		assert_true(model != null, outfit + " is built")
		if model == null:
			continue
		var found: Array[Node] = model.find_children("*", "SkeletonModifier3D", true, false).filter(func(n: Node) -> bool: return n is NeatLegs)
		var anim: CastAnim = CastAnim.of(model, look["model"])
		assert_true(not found.is_empty() and anim != null, outfit + " has NeatLegs and clips")
		if not found.is_empty() and anim != null:
			var legs: NeatLegs = found[0] as NeatLegs
			var held: float = _worst(legs, anim, BOTTOMS[outfit])
			assert_true(held <= 0.0, "%s: a hand hangs %.1f mm inside the hip" % [outfit, held * 1000.0])
			legs.clear = 0.0
			var loose: float = _worst(legs, anim, BOTTOMS[outfit])
			assert_true(loose > 0.003, "%s: with nothing to hold them off they hang in it (%.1f mm), so this test sees the fault" % [outfit, loose * 1000.0])
		model.free()


## Metres the deepest wrist or fingertip, with the flesh on it, lies inside the oval of the bottom `piece`, standing and walking.
func _worst(legs: NeatLegs, anim: CastAnim, piece: String) -> float:
	var sk: Skeleton3D = legs.get_parent() as Skeleton3D
	var bottom: MeshInstance3D = null
	for part: MeshInstance3D in legs.garments:
		bottom = part if part.name == piece else bottom
	assert_true(bottom != null, piece + " is worn")
	if bottom == null:
		return INF
	var home := Transform3D.IDENTITY # the skeleton counts in centimetres and lies on its back: from there to metres, upright
	var node: Node = sk
	while node is Node3D:
		home = (node as Node3D).transform * home
		node = node.get_parent()
	var points: PackedVector3Array = bottom.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] # (its AABB counts the shapes for sitting and striding too)
	var box := AABB(home * points[0], Vector3.ZERO)
	for point: Vector3 in points:
		box = box.expand(home * point)
	var sewn: Vector3 = home * legs._bound(sk, sk.find_bone("UpperLeg.L")).origin # her hip joints where the mesh has them
	var other: Vector3 = home * legs._bound(sk, sk.find_bone("UpperLeg.R")).origin
	var middle: Vector3 = (sewn + other) * 0.5
	assert_true(sewn.distance_to(other) > 0.1 and box.has_point(middle), "the mesh and her hips are measured alike")
	var worst: float = -1.0
	var most: float = 0.0
	for clip: String in ["Stand", "Walk", "Walk_Slow"]:
		assert_true(anim.has_clip(clip), "she can " + clip)
		for k: int in 12:
			_pose(sk, anim.player.get_animation(anim.resolve(clip)), k / 12.0)
			var left: Vector3 = home * _at(sk, "UpperLeg.L")
			var right: Vector3 = home * _at(sk, "UpperLeg.R")
			var hip: Vector3 = (left + right) * 0.5
			var side: Vector3 = (left - right).slide(Vector3.UP).normalized()
			var way: Vector3 = side.cross(Vector3.UP)
			for hand: String in ["L", "R"]:
				var out: Vector3 = side * (1.0 if hand == "L" else -1.0)
				var shoulder: Vector3 = home * _at(sk, "UpperArm." + hand)
				var points_: Array = FLESH.keys().map(func(bone: String) -> Vector3: return home * _at(sk, bone + "." + hand))
				var turn: float = NeatLegs.swing(points_, shoulder, hip, out, way, Vector3.UP, Vector2(legs.clear, legs.deep), left.distance_to(right) / NeatLegs.HIP_GAP) if legs.clear > 0.0 else 0.0
				most = maxf(most, turn)
				for k_: int in points_.size():
					var at: Vector3 = shoulder + Quaternion(way, turn * (1.0 if hand == "L" else -1.0)) * (points_[k_] - shoulder) - hip
					if at.y > box.end.y - middle.y or at.y < box.position.y - middle.y:
						continue
					var ahead: float = at.dot(way)
					var along: float = ahead / (box.end.z - middle.z if ahead > 0.0 else middle.z - box.position.z)
					if absf(along) < 1.0:
						worst = maxf(worst, FLESH[FLESH.keys()[k_]] + box.size.x * 0.5 * sqrt(1.0 - along * along) - at.dot(out))
	if legs.clear > 0.0:
		assert_true(most < 0.16, "%s: her arms still hang, they are not held out (%.0f degrees)" % [piece, rad_to_deg(most)])
	return worst


## The skeleton as the clip has it at `share` of its length (an AnimationPlayer moves nothing before the tree runs).
func _pose(sk: Skeleton3D, clip: Animation, share: float) -> void:
	sk.reset_bone_poses()
	for track: int in clip.get_track_count():
		var bone: int = sk.find_bone(clip.track_get_path(track).get_concatenated_subnames())
		if bone < 0:
			continue
		match clip.track_get_type(track):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, clip.length * share))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bone, clip.position_track_interpolate(track, clip.length * share))
			Animation.TYPE_SCALE_3D:
				sk.set_bone_pose_scale(bone, clip.scale_track_interpolate(track, clip.length * share))


## Where a bone lies in the skeleton, by its own chain (its global pose is not brought up to date before the tree runs).
func _at(sk: Skeleton3D, bone: String) -> Vector3:
	var k: int = sk.find_bone(bone)
	var at := Vector3.ZERO
	while k >= 0:
		at = sk.get_bone_pose(k) * at
		k = sk.get_bone_parent(k)
	return at


## Until the reviewer has passed the everyday outfits seated, no woman of data/women_modern.json takes a seat in the game
## (W28). Take this test out when they have.
func test_nobody_in_modern_clothes_takes_a_seat() -> void:
	var grown: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/women_modern.json")) as Dictionary)["women"]
	var sits := RegEx.create_from_string("\"(ual/)?Sit(_\\w+)?\"") # the clips, not a line somebody says
	var seen: int = 0
	for file: String in DirAccess.get_files_at("res://data/women"):
		if file.ends_with(".json"):
			seen += 1
			assert_true(sits.search(FileAccess.get_file_as_string("res://data/women/" + file)) == null, file + " seats nobody")
	assert_true(seen > 0, "there are women to ask")
	var people: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs.json"))
	for group: Variant in people.values():
		if group is Dictionary:
			for id: String in group:
				if grown.has(id):
					assert_true(sits.search(JSON.stringify(group[id])) == null, id + " does not sit")
	assert_false(FileAccess.get_file_as_string("res://data/couples.json").replace(" ", "").contains("\"kind\":\"bench\""), "no couple sits")


## Seated, her hands lie on her thighs and not in them: that needs the height of the thigh of every body that is dressed here.
func test_every_body_knows_where_seated_hands_lie() -> void:
	var looks: Array = [{"model": "characters/folk_w_hourglass.glb", "body": "hourglass", "hero": "aurora", "age": 27, "modern": "aurora_bikini"}]
	for body: String in Wear.book()["bodies"]:
		looks.append({"model": "characters/folk_w_%s.glb" % body, "body": body, "age": 30, "modern": "minidress"})
	for look: Dictionary in looks:
		var model: Node3D = Wear.build(look, "w28_laid")
		var found: Array[Node] = model.find_children("*", "SkeletonModifier3D", true, false).filter(func(n: Node) -> bool: return n is NeatLegs) if model != null else []
		assert_false(found.is_empty(), "%s has NeatLegs" % look["body"])
		if not found.is_empty():
			var over: float = (found[0] as NeatLegs).thigh
			assert_true(over > 0.09 and over < 0.13, "%s: the top of the thigh is known (%.3f m)" % [look["body"], over])
		if model != null:
			model.free()
