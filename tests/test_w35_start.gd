extends "res://tests/test_case.gd"
## The women's walk begins where one foot passes the other, not at its widest step, and she gathers speed as she does (W35);
## two who walk hand in hand keep step.

const NEEDS_TREE := true ## see run_tests.gd: bodies walk, and an AnimationPlayer mixes two clips, only in a running tree
const Couple := preload("res://scripts/systems/romance/couple.gd")
const BODIES: Array[String] = ["elder", "hourglass", "hunter", "matron", "middle", "petite", "round", "slim", "smith", "tall"]
const SOLE: Array[Vector2] = [Vector2(-0.080, 0.003), Vector2(-0.065, 0.0), Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.10, 0.0), Vector2(0.14, 0.001), Vector2(0.17, 0.003), Vector2(0.20, 0.006)] ## as in tools/ual_walk.py
const ANKLE := 0.0888
const DT := 1.0 / 30.0 ## near the player cast_npc.gd looks at her every second frame
const PAIRS: Array = [["folk_w_petite", "folk_w_tall", "walk"], ["folk_man", "folk_w_round", "walk"], ["folk_w_elder", "folk_w_matron", "walk"],
		["folk_broad", "folk_w_matron", "dance"], ["folk_man", "folk_w_middle", "dance"]]


## 13 to 15 cm it is once both her feet stand sound; the 7 to 9 of some bodies came of a foot that stood across.
func test_she_begins_to_walk_without_sliding() -> void:
	for body: String in BODIES:
		var npc: CastNpc = _npc("folk_w_" + body)
		var slid: float = _begin_to_walk(npc)
		assert_true(npc.anim.current() == "Walk_Slow", body + " walks")
		assert_true(npc.global_position.z < -0.3, "%s gets on (%.2f m)" % [body, -npc.global_position.z])
		assert_true(slid < 0.16, "%s: her feet slide %.0f cm as she begins to walk" % [body, slid * 100.0])
		npc.free()


## Five metres at her pace, and no more than a moment over.
func test_she_still_reaches_her_stop_in_time() -> void:
	var npc: CastNpc = _npc("folk_w_hourglass")
	var time: float = 0.0
	while npc._wait <= 0.0 and time < 12.0:
		npc._live(DT, Vector3(100.0, 0.0, 0.0), 100.0)
		npc.anim.advance(DT)
		time += DT
	var due: float = (5.0 - 0.35) / CastNpc.PACE
	assert_true(time < due + 0.35, "she is at her stop after %.2f s, at an even pace it were %.2f" % [time, due])
	npc.free()


func test_a_man_begins_as_ever() -> void:
	var npc: CastNpc = _npc("folk_man")
	npc.anim.restart("Stand", 1.0, 0.0)
	npc.anim.play("Walk_Slow", 1.0, 0.3)
	assert_eq(npc.anim._pos, 0.0, "his walk begins at its first frame")
	npc._live(DT, Vector3(100.0, 0.0, 0.0), 100.0)
	assert_true(absf(npc.global_position.z + CastNpc.PACE * DT) < 0.0001, "and at his full pace")
	npc.free()


func test_two_hand_in_hand_keep_step() -> void:
	for pair: Array in PAIRS:
		var two: Array = [0, 1].map(func(i: int) -> Dictionary: return {"name": "", "look": {"model": "characters/%s.glb" % pair[i], "scale": 1.0}})
		var row: Dictionary = {"kind": pair[2], "two": two, "at": [0.0, 0.0]}
		if pair[2] == "walk":
			row["path"] = [[0.0, 0.0], [0.0, -60.0]]
		var couple: Node3D = Couple.new()
		couple.call(&"setup", "w35", row)
		_root().add_child(couple)
		couple.set_process(false)
		for i: int in 2:
			couple.call(&"add_one", 0.0)
		var worst: float = 0.0
		for i: int in 900:
			couple.call(&"_process", DT)
			var anims: Array = couple.get(&"_anim")
			var one: CastAnim = anims[0]
			var other: CastAnim = anims[1]
			if one.current().begins_with("Walk"):
				var off: float = absf(one._pos / one._length - other._pos / other._length)
				worst = maxf(worst, minf(off, 1.0 - off))
		var walked: String = (couple.get(&"_anim")[0] as CastAnim).current()
		assert_true(walked.begins_with("Walk"), "%s and %s still walk after 30 s (%s)" % [pair[0], pair[1], walked])
		assert_true(worst < 0.02, "%s and %s are %.0f %% of a round out of step within 30 s" % [pair[0], pair[1], worst * 100.0])
		couple.free()


static func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


## Somebody who stands at the middle and has a stop five metres straight ahead.
func _npc(model: String) -> CastNpc:
	var npc := CastNpc.new()
	npc.setup("w35_" + model, {"look": {"model": "characters/%s.glb" % model, "scale": 1.0}, "idle": ["Stand"], "round": [[0.0, -5.0, "Stand", 5.0], [0.0, 5.0, "Stand", 5.0]]})
	_root().add_child(npc)
	npc.set_process(false)
	npc.stand(Vector3.ZERO, 0.0, true)
	npc.anim.restart("Stand", 1.0, 0.0)
	npc.anim.advance(0.5)
	return npc


## Metres the point she stands on goes over the ground in the first 0.6 s.
func _begin_to_walk(npc: CastNpc) -> float:
	var sk: Skeleton3D = npc.model().find_children("*", "Skeleton3D", true, false)[0]
	var skin: Skin = (npc.model().find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return (m as MeshInstance3D).skin != null)[0] as MeshInstance3D).skin
	var legs := NeatLegs.new() # it knows how the body was bound
	legs.skin = skin
	var upright: Transform3D = sk.global_transform
	var bound: Array = ["Foot.L", "Foot.R"].map(func(b: String) -> Transform3D: return upright * legs._bound(sk, _find(sk, b)))
	var was: Array = [_sole(sk, "Foot.L", bound[0]), _sole(sk, "Foot.R", bound[1])]
	var slid: float = 0.0
	for i: int in 18:
		npc._live(DT, Vector3(100.0, 0.0, 0.0), 100.0)
		npc.anim.advance(DT)
		var now: Array = [_sole(sk, "Foot.L", bound[0]), _sole(sk, "Foot.R", bound[1])]
		var low: float = INF
		var went: float = 0.0
		for f: int in 2:
			for p: int in SOLE.size():
				var a: Vector3 = was[f][p]
				var b: Vector3 = now[f][p]
				if maxf(a.y, b.y) < low:
					low = maxf(a.y, b.y)
					went = Vector2(b.x - a.x, b.z - a.z).length()
		slid += went
		was = now
	legs.free()
	return slid


static func _find(sk: Skeleton3D, bone: String) -> int:
	return maxi(sk.find_bone(bone), sk.find_bone(bone.replace(".", "_")))


## The points of a sole in the world. `bound`: the foot as the body was made, where she stood first, looking down -Z.
func _sole(sk: Skeleton3D, foot: String, bound: Transform3D) -> Array:
	var now: Transform3D = sk.global_transform * sk.get_bone_global_pose(_find(sk, foot))
	var turn: Basis = now.basis.orthonormalized() * bound.basis.orthonormalized().inverse()
	var high: float = bound.origin.y
	return SOLE.map(func(p: Vector2) -> Vector3: return now.origin + turn * (Vector3(0.0, p.y, -p.x) * high / ANKLE - Vector3(0.0, high, 0.0)))
