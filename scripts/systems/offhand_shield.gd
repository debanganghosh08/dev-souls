extends Node3D
## The shield on the left arm (I-ITEMS, C-ARMS). It is strapped to the forearm, which hangs at the side or comes up
## across the chest while the player guards, and is slung across the back while that hand holds the torch. Drawn only:
## what a guard stops is PlayerGear and GearStats. A child of the unscaled player, placed each frame from the arm's
## bones in the player's own frame, for the same reason the torch is. It never eases toward the arm, only from one
## pose to the next, so it cannot trail behind a running player's elbow.

const Models := preload("res://scripts/systems/item_models.gd")
const ArmModifier := preload("res://scripts/systems/offhand_arm.gd")
const EASE_PER_SEC := 5.0
## Which way the face looks: outward and a little ahead on the lowered arm, ahead behind a guard.
const FACE_DOWN := Vector3(-1.0, 0.0, -0.25)
const FACE_GUARD := Vector3(-0.12, 0.05, -1.0)
## The straps of tools/arms/catalogue.py run from the grip to the elbow at this angle from the shield's +X, and the
## grip is this far from its middle toward the hand. Only a round shield turns with the arm: it has no top.
const STRAP_TURN := -0.6
const GRIP_OFF := 0.02
const FIST_AHEAD := 0.085
## From the middle of the board to the middle of the fist behind it.
const DEPTH := {"barrel_lid": 0.060, "round_shield": 0.040, "sluice_door": 0.068, "keel_kite": 0.060,
		"wayfarer_shield": 0.012, "scallop_shield": 0.008, "morrow_sunshield": 0.006, "saints_mirror": 0.022}
## A lowered arm is drawn by the weight of the shield to the outer side of its straps.
const SAG := 0.02
## A raised shield stands this much farther off an arm in gauntlets: elbow wings and cuffs would come through its face.
const PLATED := 0.036
## Slung: centre between the shoulder blades, face to the rear, tipped as a strap would tip it.
const SLUNG := Vector3(0.02, 1.13, 0.2)
const SLUNG_TIP_DEG := 24.0

@export var skeleton_path: NodePath = ^"../Body/Model/RootNode/CharacterArmature/Skeleton3D"

var _torch: Node = null
var _player: Node = null
var _skeleton: Skeleton3D = null
var _elbow: int = -1
var _wrist: int = -1
var _chest: int = -1
var _shown: StringName = &""
var _model: Node3D = null
var _round: bool = false
var _depth: float = 0.06
var _guard: float = 0.0
var _plated: float = 0.0
var _slung: float = 0.0


func _ready() -> void:
	_player = get_parent()
	_torch = get_node_or_null(^"../OffhandTorch")
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if _skeleton != null:
		_elbow = ArmModifier.find_bone(_skeleton, "LowerArm")
		_wrist = ArmModifier.find_bone(_skeleton, "Wrist")
		_chest = _skeleton.find_bone("Chest")
	set_process(false)


func shown() -> StringName:
	return _shown


func show_item(id: StringName, definition: Dictionary) -> void:
	if id == _shown:
		return
	_shown = id
	if _model != null:
		_model.queue_free()
		_model = null
	if id != &"":
		_model = Models.build(id, definition)
		_round = str((definition.get("look", {}) as Dictionary).get("shape", "")) == "round_shield"
		_depth = float(DEPTH.get(String(id), 0.06))
		add_child(_model)
	set_process(id != &"")


func _process(delta: float) -> void:
	var guards: bool = _player != null and _player.has_method(&"is_guarding") and _player.is_guarding()
	var climbs: bool = _player != null and _player.has_method(&"get_climb") and _player.get_climb() != null and _player.get_climb().active
	var carries: bool = not guards and (climbs or (_torch != null and (_torch.is_raised() or _torch.holds_haft())))
	if guards and _guard <= 0.0:
		var clothes: Node = get_node_or_null(^"../Wardrobe")
		_plated = PLATED if clothes != null and clothes.armour_pieces().has("hands") else 0.0
	_guard = move_toward(_guard, 1.0 if guards else 0.0, delta * EASE_PER_SEC)
	_slung = move_toward(_slung, 1.0 if carries else 0.0, delta * EASE_PER_SEC)
	transform = strapped(smoothstep(0.0, 1.0, _guard)).interpolate_with(_on_back(), smoothstep(0.0, 1.0, _slung))


# Slung between the shoulder blades of the figure as it is this frame, bent, rolling or lying dead.
func _on_back() -> Transform3D:
	if _skeleton == null or _chest < 0 or not is_inside_tree():
		return slung()
	var to_body: Transform3D = (_player as Node3D).global_transform.affine_inverse() * _skeleton.global_transform
	var now: Transform3D = (to_body * _skeleton.get_bone_global_pose(_chest)).orthonormalized()
	var rest: Transform3D = (to_body * _skeleton.get_bone_global_rest(_chest)).orthonormalized()
	return now * rest.affine_inverse() * slung()


static func slung() -> Transform3D:
	return Transform3D(facing(Vector3(0.0, 0.08, 1.0), Vector3(sin(deg_to_rad(SLUNG_TIP_DEG)), cos(deg_to_rad(SLUNG_TIP_DEG)), 0.0)), SLUNG)


## On the arm as it is this frame; `guard` 0 lowered .. 1 raised.
func strapped(guard: float) -> Transform3D:
	var arm: Array[Vector3] = _forearm()
	var face: Vector3 = FACE_DOWN.lerp(FACE_GUARD, guard)
	return seat(arm[0], arm[1], face, Vector3.UP.lerp((arm[0] - arm[1]).normalized(), 1.0 - guard), _depth - SAG * (1.0 - guard) + _plated * guard, _round)


## Where a shield sits whose straps are on the forearm from `elbow` to `fist`: its board lies along that arm, facing as
## near `face` as it can. A round one turns with its straps; any other keeps its top toward `up`.
static func seat(elbow: Vector3, fist: Vector3, face: Vector3, up: Vector3, depth: float, is_round: bool) -> Transform3D:
	var along: Vector3 = (elbow - fist).normalized()
	var out: Vector3 = (face - along * face.dot(along)).normalized()
	if not is_round:
		return Transform3D(facing(out, up), fist + along * 0.09 + out * depth)
	var x: Vector3 = along.rotated(out, -STRAP_TURN)
	return Transform3D(Basis(x, out.cross(x), out), fist + along * GRIP_OFF + out * depth)


# Elbow and fist in the player's frame: from the clip, and from the arm's own solver as far as that has the arm.
func _forearm() -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3(-0.25, 1.12, 0.0), Vector3(-0.27, 0.82, -0.05)]
	if _skeleton != null and _elbow >= 0 and _wrist >= 0 and is_inside_tree():
		var to_body: Transform3D = (_player as Node3D).global_transform.affine_inverse() * _skeleton.global_transform
		out[0] = to_body * _skeleton.get_bone_global_pose(_elbow).origin
		var wrist: Vector3 = to_body * _skeleton.get_bone_global_pose(_wrist).origin
		out[1] = wrist + (wrist - out[0]).normalized() * FIST_AHEAD
	var raised: SkeletonModifier3D = _torch.arm() if _torch != null else null
	if raised != null and raised.weight > 0.001:
		out[0] = raised.elbow
		out[1] = out[1].lerp(raised.grip.origin, raised.weight)
	return out


## A basis whose +Z looks along `ahead` with +Y as near `up` as that allows.
static func facing(ahead: Vector3, up: Vector3) -> Basis:
	var z: Vector3 = ahead.normalized()
	var x: Vector3 = up.cross(z).normalized()
	return Basis(x, z.cross(x), z)
