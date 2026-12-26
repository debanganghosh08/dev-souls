extends SceneTree
## Adds the dances (dance_book.gd) to tools/humans/modern_poses.json (W28): every bone at each half beat of candle, reel and
## tide, and of the turn arm in arm, as poses.gd writes the clips. A garment is fitted and judged in these too.
##   run.ps1 -Extra --script tools/look/dance_shots.gd -- --look <look.json> --out <file> [--from <what poses.gd wrote>]
const Wear := preload("res://scripts/systems/modern_wear.gd")
const Book := preload("res://scripts/systems/romance/dance_book.gd")
const Pose := preload("res://scripts/systems/romance/dance_pose.gd")
const Feet := preload("res://scripts/systems/romance/dance_feet.gd")
const STEP := 1.0 / 30.0
var _sk: Skeleton3D
var _model: Node3D
var _got: Dictionary = {}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--look") + 1]))
	var path: String = args[args.find("--out") + 1]
	var out: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[args.find("--from") + 1] if args.has("--from") else "res://tools/humans/modern_poses.json"))
	var who := Node3D.new()
	root.add_child(who)
	_model = Wear.build(look, "dances", {})
	_model.rotation.y = PI
	who.add_child(_model)
	_sk = _model.find_children("*", "Skeleton3D", true, false)[0]
	var anim: CastAnim = CastAnim.of(_model, str(look["model"]))
	anim.restart("Stand", 1.0, 0.0)
	anim._loops = true
	anim.advance(0.3)
	for dance: String in Book.SPECS:
		var pose: SkeletonModifier3D = Pose.on(_sk, who, dance)
		pose.weight = 1.0
		(_sk.get_node(^"NeatLegs") as SkeletonModifier3D).modification_processed.connect(_read)
		var feet: Feet = Feet.new()
		feet.lift = float(Book.SPECS[dance]["lift"])
		who.rotation.y = Book.turn(dance, 0.0)
		feet.place(who.global_transform)
		var beat: float = 0.0
		var next: float = 0.25
		while beat < float(Book.SPECS[dance]["beats"]):
			beat += STEP / float(Book.SPECS[dance]["beat"])
			who.rotation.y = Book.turn(dance, beat)
			pose.beat = beat
			pose.away = wrapf(-who.rotation.y, -PI, PI)
			pose.feet = feet.step(beat, who.global_transform, Transform3D(Basis(Vector3.UP, Book.turn(dance, beat + Feet.AIR * 0.6)), who.position))
			anim.advance(STEP)
			await process_frame
			await process_frame
			if beat >= next:
				out["Dance_%s %.1f" % [dance, next]] = _got.duplicate()
				next += 0.5
		(_sk.get_node(^"NeatLegs") as SkeletonModifier3D).modification_processed.disconnect(_read)
		pose.free()
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(out))
	print("dances done ", out.size())
	quit(0)


func _read() -> void:
	var to: Transform3D = _model.global_transform.affine_inverse() * _sk.global_transform
	var skin: Skin = (_model.find_child("Skin", true, false) as MeshInstance3D).skin
	for k: int in skin.get_bind_count():
		var b: int = _sk.find_bone(skin.get_bind_name(k)) if skin.get_bind_name(k) != &"" else skin.get_bind_bone(k)
		var m: Transform3D = to * _sk.get_bone_global_pose(b) * skin.get_bind_pose(k) * to.affine_inverse()
		_got[_sk.get_bone_name(b)] = [m.basis.x.x, m.basis.y.x, m.basis.z.x, m.origin.x, m.basis.x.y, m.basis.y.y, m.basis.z.y, m.origin.y, m.basis.x.z, m.basis.y.z, m.basis.z.z, m.origin.z]
