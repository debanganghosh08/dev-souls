extends SceneTree
## Writes tools/humans/modern_poses.json (W28): what every bone does to the rest shape of a woman, in her own metres,
## when she stands, at 48 moments of her walk, 12 of a stately one, of her jog and of her run, and seated with her knees together (NeatLegs), as the game plays it.
##   run.ps1 -Extra --script tools/look/poses.gd -- --out <file> [--dress <outfit>]
const Wear := preload("res://scripts/systems/modern_wear.gd")
## "Walk 0" to "Walk 7" are eighths of Walk_Slow, the clip all women walk by (cast_npc.gd); the model's own clip "Walk" no woman plays.
const SHOTS := [["Stand", "Stand", 0.3], ["Sit", "Sit", 0.5], ["Walk 0", "Walk_Slow", 0.0], ["Walk 1", "Walk_Slow", 0.125], ["Walk 2", "Walk_Slow", 0.25], ["Walk 3", "Walk_Slow", 0.375],
	["Walk 4", "Walk_Slow", 0.5], ["Walk 5", "Walk_Slow", 0.625], ["Walk 6", "Walk_Slow", 0.75], ["Walk 7", "Walk_Slow", 0.875]]
var _sk: Skeleton3D
var _model: Node3D
var _got: Dictionary = {}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--look") + 1]))
	_model = Wear.build(look, "poses", {})
	root.add_child(_model)
	_sk = _model.find_children("*", "Skeleton3D", true, false)[0]
	(_sk.get_node(^"NeatLegs") as SkeletonModifier3D).modification_processed.connect(_read)
	var anim: CastAnim = CastAnim.of(_model, str(look["model"]))
	var out: Dictionary = {}
	var shots: Array = SHOTS.duplicate()
	for k: int in 24: # between the moments below, so that nothing the film shows is missed
		shots.append(["Walk_Slow %.1f" % (k + 0.5), "Walk_Slow", (k + 0.5) / 24.0])
	for k: int in 12:
		shots.append(["Run %d" % k, "Run", k / 12.0])
	for k: int in 24: # the clip villagers walk by (cast_npc.gd, couple.gd, companion.gd)
		shots.append(["Walk_Slow %d" % k, "Walk_Slow", k / 24.0])
	for k: int in 12:
		shots.append(["Walk_Formal %d" % k, "Walk_Formal", k / 12.0])
		shots.append(["Run_Jog %d" % k, "Jog", k / 12.0])
		shots.append(["Run_Sprint %d" % k, "Sprint", k / 12.0])
	for k: int in 3:
		shots.append(["Sit_Talk %d" % k, "Sit_Talk", 0.15 + 0.3 * k])
	for shot: Array in shots:
		if anim.length_of(shot[1]) <= 0.0:
			print("poses: no clip ", shot[1])
			continue
		anim.restart(shot[1], 1.0, 0.0)
		anim._loops = true
		anim.advance(anim.length_of(shot[1]) * float(shot[2]))
		for _i: int in 3:
			await process_frame
			anim.advance(0.0)
		await process_frame
		out[shot[0]] = _got.duplicate()
	var f := FileAccess.open(args[args.find("--out") + 1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	print("poses done ", out.size(), " knees ", _model.find_children("*", "NeatLegs", true, false).size())
	quit(0)


## Called when the modifiers have had their say: only now is the pose the one that is drawn.
func _read() -> void:
	var to: Transform3D = _model.global_transform.affine_inverse() * _sk.global_transform
	var skin: Skin = (_model.find_child("Skin", true, false) as MeshInstance3D).skin
	for k: int in skin.get_bind_count(): # the shape the body was bound in; the skeleton's own rest is another one
		var b: int = _sk.find_bone(skin.get_bind_name(k)) if skin.get_bind_name(k) != &"" else skin.get_bind_bone(k)
		var m: Transform3D = to * _sk.get_bone_global_pose(b) * skin.get_bind_pose(k) * to.affine_inverse()
		_got[_sk.get_bone_name(b)] = [m.basis.x.x, m.basis.y.x, m.basis.z.x, m.origin.x, m.basis.x.y, m.basis.y.y, m.basis.z.y, m.origin.y, m.basis.x.z, m.basis.y.z, m.basis.z.z, m.origin.z]
