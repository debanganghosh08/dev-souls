class_name WaygateTravel
extends CanvasLayer
## One journey through a waygate (W-GATES): the screen goes dark, the world is made ready at the far end, the
## traveller is put there, the screen comes back. A node of its own, added under the root for the length of
## the journey, so neither the gate that was left (its site is freed when the streams settle elsewhere) nor
## the level has to own a half-finished fade.
##
## The order inside place() is the whole point and tests/test_w_gates.gd pins it:
##   1. Terrain.update_streaming(dest)  the ground within collision range is built NOW, synchronously
##   2. level._settle_streams(dest)     sites, trees and dressing are brought fully up to date, once
##   3. player.warp(dest, yaw)          only then does the body move
## Asking the budgeted streams to catch up over frames instead (or waiting on Terrain.build_finished) is the
## hang the lead warned of: the body would hang in the air over ground that is not there yet.

const FADE_SEC := 0.45
const HOLD_FRAMES := 3
## Then the dark lasts until the renderer has met the new land: this many frames without a new program, at most so long.
const QUIET_FRAMES := 5
const LONGEST_MS := 1500
const WarmUp := preload("res://scripts/systems/warm_up.gd")
const LAYER := 90

static var _active: WaygateTravel = null

var _player: Node3D
var _to: Transform3D
var _shade: ColorRect


static func busy() -> bool:
	return _active != null and is_instance_valid(_active)


## Starts a journey. False when one is already under way or there is no tree to run it in.
static func begin(player: Node3D, to: Transform3D) -> bool:
	if busy() or player == null or not player.is_inside_tree():
		return false
	var travel := WaygateTravel.new()
	travel._player = player
	travel._to = to
	_active = travel
	player.get_tree().root.add_child(travel)
	return true


## The move itself, with no fade: makes the far end solid, then puts `player` there. Needs no tree.
static func place(player: Node3D, to: Transform3D) -> void:
	if player == null:
		return
	make_ready(player, to.origin)
	if player.has_method(&"warp"):
		player.call(&"warp", to.origin, Waygates.yaw_of(to))
	elif player.is_inside_tree():
		player.global_position = to.origin
	else:
		player.position = to.origin


## Builds the world round `at`, ground first, in the level `player` stands in: whoever moves the player a long
## way calls this before showing the new place.
static func make_ready(player: Node3D, at: Vector3) -> void:
	var level: Node = _level_of(player)
	if level == null:
		return
	var terrain: Node = level.get_node_or_null(^"%Terrain")
	if terrain != null and terrain.has_method(&"update_streaming"):
		terrain.call(&"update_streaming", at)
	level.call(&"_settle_streams", at)
	if level.has_method(&"settle_grass"):
		level.call(&"settle_grass", at)


# The level is whichever ancestor can settle its streams (scenes/levels/vale.gd).
static func _level_of(node: Node) -> Node:
	var at: Node = node.get_parent()
	while at != null:
		if at.has_method(&"_settle_streams"):
			return at
		at = at.get_parent()
	return null


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade = ColorRect.new()
	_shade.color = Color(0.0, 0.0, 0.0, 0.0)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_run()


func _run() -> void:
	var out: Tween = create_tween()
	out.tween_property(_shade, ^"color:a", 1.0, FADE_SEC)
	await out.finished
	if is_instance_valid(_player):
		place(_player, _to)
	for _i: int in HOLD_FRAMES:
		await get_tree().process_frame
	var since: int = Time.get_ticks_msec()
	var quiet: int = 0
	var pipes: int = -1
	while quiet < QUIET_FRAMES and Time.get_ticks_msec() - since < LONGEST_MS:
		await get_tree().process_frame
		var now: int = WarmUp.pipelines()
		quiet = quiet + 1 if now == pipes else 0
		pipes = now
	var back: Tween = create_tween()
	back.tween_property(_shade, ^"color:a", 0.0, FADE_SEC)
	await back.finished
	_active = null
	queue_free()


func _exit_tree() -> void:
	if _active == self:
		_active = null
