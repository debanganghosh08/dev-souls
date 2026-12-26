extends "res://tests/test_case.gd"
## The women walk upright (W35): the leg that carries her is nearly straight, her ankles are at her shins, the foot she stands
## on neither slides nor sinks, and her arms swing past her thighs. The clips of everybody else are what they were.

const BODIES: Array[String] = ["elder", "hourglass", "hunter", "matron", "middle", "petite", "round", "slim", "smith", "tall"]
const WALKS: Array[String] = ["Walk_Slow", "Walk_Formal", "Carry_Walk"]
const SOLE: Array[Vector2] = [Vector2(-0.080, 0.003), Vector2(-0.065, 0.0), Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.10, 0.0), Vector2(0.14, 0.001), Vector2(0.17, 0.003), Vector2(0.20, 0.006)] ## as in tools/ual_walk.py: before the ankle, over the ground
const ANKLE := 0.0888 ## how high the ankle of that foot is
const LEAVES := 4 ## frames before her foot is furthest behind, in which it is already on its way
## The libraries of all who are not women of the Vale, every key of every clip (see _print_of).
const OTHERS: Dictionary = {
	"a": "2dc1b363caea20268d645eb02c091e6d", "b": "0f65596ca0caa580124877d68d29349c",
	"c": "0f65596ca0caa580124877d68d29349c", "folk_bones": "57378ac9a3879de0ba26bcd130640a93",
	"folk_broad": "fad0f66e5efd49c0b5862770b74b6919", "folk_crone": "8b19ddf5456fb8193b225de944e7b1e7",
	"folk_dead": "8cbf2c984ffc15b23b24eecf4ce58bbd", "folk_elder": "e3967738736a089f4084e3804ee8def8",
	"folk_lad": "3cfabc42220601263ad46d9bb52a4e71", "folk_man": "a60eb8bbfba8a66dd9bd59e65fbb6d92",
	"folk_unlaid": "75b10dd96853845d0f702cb071e0512f", "folk_woman": "f6ef207a703dc2aa253aeb16edb72096",
	"folk_youth": "f5058a158408f1b8b93671309d43a8a2", "wanderer": "59fd0f38e5a158052042b0005f987cde"}


func test_the_women_walk_upright() -> void:
	for body: String in BODIES:
		var path: String = "characters/folk_w_%s.glb" % body
		var model: Node3D = (load("res://assets/models/" + path) as PackedScene).instantiate()
		var anim: CastAnim = CastAnim.of(model, path)
		for clip: String in WALKS:
			var seen: Dictionary = _walk(model, anim, clip)
			var who: String = "%s, %s" % [body, clip]
			assert_true(seen["knee"] < 20.0, "%s: the standing knee is bent %.0f degrees at mid-stance" % [who, seen["knee"]])
			assert_true(seen["gap"] < 0.01, "%s: an ankle is %.1f cm off the shin" % [who, seen["gap"] * 100.0])
			assert_true(seen["slip"] < 0.08, "%s: her feet slide %.0f %%" % [who, seen["slip"] * 100.0])
			assert_true(seen["low"] > -0.004, "%s: a sole goes %.1f cm into the ground" % [who, -seen["low"] * 100.0])
			if clip != "Carry_Walk":
				assert_true(seen["back"] < -0.04 and seen["fore"] > 0.04, "%s: her hands swing from %.0f to %.0f cm before the shoulder" % [who, seen["back"] * 100.0, seen["fore"] * 100.0])
		model.free()


func test_everybody_else_moves_as_before() -> void:
	for group: String in OTHERS:
		var path: String = CastAnim.LIBRARY % group
		assert_true(ResourceLoader.exists(path), group + " has clips")
		assert_eq(_print_of(load(path) as AnimationLibrary), OTHERS[group], group + " has the clips it had")


static func _print_of(library: AnimationLibrary) -> String:
	var out := HashingContext.new()
	out.start(HashingContext.HASH_MD5)
	var names: Array = Array(library.get_animation_list()).map(func(n: StringName) -> String: return String(n))
	names.sort()
	for name: String in names:
		var clip: Animation = library.get_animation(name)
		out.update(("%s %.4f %d" % [name, clip.length, clip.get_track_count()]).to_utf8_buffer())
		for track: int in clip.get_track_count():
			out.update(String(clip.track_get_path(track)).to_utf8_buffer())
			for key: int in clip.track_get_key_count(track):
				out.update(var_to_bytes([clip.track_get_key_time(track, key), clip.track_get_key_value(track, key)]))
	return out.finish().hex_encode()


## What a round of `clip` shows, in metres and degrees; the worse of her two sides.
func _walk(model: Node3D, anim: CastAnim, clip: String) -> Dictionary:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var legs := NeatLegs.new()
	legs.skin = (model.find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return (m as MeshInstance3D).skin != null)[0] as MeshInstance3D).skin
	var home := Transform3D.IDENTITY # the skeleton counts in centimetres and lies on its back
	var node: Node = sk
	while node is Node3D:
		home = (node as Node3D).transform * home
		node = node.get_parent()
	var played: Animation = anim.player.get_animation(anim.resolve(clip))
	var count: int = roundi(played.length * 30.0)
	var mps: float = 1.0 / anim.stride_rate(clip, 1.0, 1.0) # what the game takes her feet to go
	var out: Dictionary = {"knee": 0.0, "gap": 0.0, "slip": 0.0, "low": INF, "back": -INF, "fore": INF}
	var frames: Array[Dictionary] = []
	for k: int in count:
		frames.append(_pose(sk, played, float(k) / count))
	for side: String in ["L", "R"]:
		var bound: Array = ["UpperLeg.", "LowerLeg.", "Foot."].map(func(b: String) -> Transform3D: return legs._bound(sk, sk.find_bone(b + side)))
		var shin: Vector3 = (bound[1] as Transform3D).affine_inverse() * (bound[2] as Transform3D).origin
		var a: float = (home * (bound[0] as Transform3D).origin).distance_to(home * (bound[1] as Transform3D).origin)
		var b: float = (home * (bound[1] as Transform3D).origin).distance_to(home * (bound[2] as Transform3D).origin)
		var high: float = (home * (bound[2] as Transform3D).origin).y
		var ahead: Array[float] = []
		var knees: Array[float] = []
		var soles: Array = []
		var back := INF
		var fore := -INF
		for frame: Dictionary in frames:
			var hip: Vector3 = home * (frame["UpperLeg." + side] as Transform3D).origin
			var foot: Transform3D = home * (frame["Foot." + side] as Transform3D)
			out["gap"] = maxf(out["gap"], foot.origin.distance_to(home * ((frame["LowerLeg." + side] as Transform3D) * shin)))
			# NeatLegs lays the shin on the ankle: this is the bend that takes
			var d: float = clampf(hip.distance_to(foot.origin), absf(a - b), a + b)
			knees.append(rad_to_deg(acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))))
			ahead.append(foot.origin.z - (home * (frame["UpperLeg.L"] as Transform3D).origin + home * (frame["UpperLeg.R"] as Transform3D).origin).z * 0.5)
			var turn: Basis = foot.basis.orthonormalized() * (home * (bound[2] as Transform3D)).basis.orthonormalized().inverse()
			soles.append(SOLE.map(func(p: Vector2) -> Vector3: return foot.origin + turn * (Vector3(0.0, p.y, p.x) * high / ANKLE - Vector3(0.0, high, 0.0))))
			var hand: float = (home * (frame["Wrist." + side] as Transform3D).origin - home * (frame["UpperArm." + side] as Transform3D).origin).z
			back = minf(back, hand)
			fore = maxf(fore, hand)
			for point: Vector3 in soles[-1]:
				out["low"] = minf(out["low"], point.y)
		out["back"] = maxf(out["back"], back)
		out["fore"] = minf(out["fore"], fore)
		var down: int = ahead.find(ahead.max())
		var stand: int = posmod(ahead.find(ahead.min()) - down, count) - LEAVES
		var middle: int = down
		var went: float = 0.0
		for k: int in stand:
			var i: int = (down + k) % count
			var j: int = (i + 1) % count
			middle = i if absf(ahead[i]) < absf(ahead[middle]) else middle
			var point: int = 0 # the one on the ground between the two frames
			for p: int in SOLE.size():
				if soles[i][p].y + soles[j][p].y < soles[i][point].y + soles[j][point].y:
					point = p
			went += soles[i][point].z - soles[j][point].z
		out["knee"] = maxf(out["knee"], knees[middle])
		out["slip"] = maxf(out["slip"], absf(went / (stand * played.length / count) / mps - 1.0))
	legs.free()
	return out


## Where each bone lies at `share` of the clip, by its own chain: an AnimationPlayer moves nothing before the tree runs.
func _pose(sk: Skeleton3D, clip: Animation, share: float) -> Dictionary:
	sk.reset_bone_poses()
	for track: int in clip.get_track_count():
		var bone: int = sk.find_bone(clip.track_get_path(track).get_concatenated_subnames())
		if bone < 0:
			continue
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, clip.length * share))
		elif clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
			sk.set_bone_pose_position(bone, clip.position_track_interpolate(track, clip.length * share))
	var out: Dictionary = {}
	for side: String in ["L", "R"]:
		for name: String in ["UpperLeg.", "LowerLeg.", "Foot.", "UpperArm.", "Wrist."]:
			var bone: int = sk.find_bone(name + side)
			var at := Transform3D.IDENTITY
			while bone >= 0:
				at = sk.get_bone_pose(bone) * at
				bone = sk.get_bone_parent(bone)
			out[name + side] = at
	return out
