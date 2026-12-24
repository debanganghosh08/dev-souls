class_name VillagerLook
extends Node3D
## The `Body` of scenes/creatures/villager.tscn (C-BODY): gives the villager the look data/villagers.json has for the
## line they speak (Talk/lore_key), or one of `anyone` by where they stand, and walks them in step with their mover.

const BOOK := "res://data/villagers.json"
const FAR := 110.0
const NEAR := 24.0
const MIDDLE := 55.0
const WALK := "Walk_Slow"

static var _book: Dictionary = {}

var anim: CastAnim
var _idle: String = "Stand"
var _scale: float = 1.0
var _behind: float = 0.0
var _skip: int = 0
var _was: Vector3


func _ready() -> void:
	if _book.is_empty() and FileAccess.file_exists(BOOK):
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	var talk: Node = get_node_or_null(^"../Talk")
	var entry: Dictionary = entry_for(_book, str(talk.get(&"lore_key")) if talk != null else "", global_position)
	if entry.is_empty():
		return
	var look: Dictionary = entry["look"]
	var model: Node3D = CastLook.build(look, "villager", EnemyTable.gear())
	if model == null:
		return
	_idle = str(entry.get("idle", "Stand"))
	_scale = float(look.get("scale", 1.0))
	model.scale = Vector3.ONE * _scale
	add_child(model)
	anim = CastAnim.of(model, str(look["model"]))
	var parts: Array[GeometryInstance3D] = []
	CastLook.parts_of(model, parts)
	for part: GeometryInstance3D in parts:
		if part.visibility_range_end <= 0.0:
			part.visibility_range_end = FAR
	_was = global_position
	if anim != null:
		anim.play(_idle)
		anim.advance(randf() * 3.0)


static func entry_for(book: Dictionary, line: String, at: Vector3) -> Dictionary:
	var known: Dictionary = book.get("people", {})
	if known.has(line):
		return known[line]
	var anyone: Array = book.get("anyone", [])
	return known.get(anyone[absi(roundi(at.x * 3.0) + roundi(at.z) * 7) % anyone.size()], {}) if not anyone.is_empty() else {}


func _process(delta: float) -> void:
	_behind += delta
	_skip -= 1
	if _skip > 0 or anim == null:
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	var away: float = camera.global_position.distance_to(global_position) if camera != null else 0.0
	_skip = 1 if away < NEAR else (3 if away < MIDDLE else 9)
	if away > FAR:
		_behind = 0.0
		return
	var moved: Vector3 = global_position - _was
	_was = global_position
	var pace: float = Vector2(moved.x, moved.z).length() / maxf(_behind, 0.001)
	if pace > 0.15 and pace < 8.0:
		anim.play(WALK, anim.stride_rate(WALK, pace, _scale))
	else:
		anim.play(_idle)
	anim.advance(_behind)
	_behind = 0.0
