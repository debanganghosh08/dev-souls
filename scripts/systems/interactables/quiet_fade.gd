extends CanvasLayer
## The dark that sleeping and bathing happen behind: out, the work done unseen, a breath, and back. The player stands
## still until it lifts. Without a tree (tests) the work is simply done. Preload it; call over().

const FADE_SEC := 0.5
const LAYER := 90

static var _active: CanvasLayer = null

var _work: Callable
var _who: Node
var _hold: float = 0.7


static func busy() -> bool:
	return _active != null and is_instance_valid(_active)


## False when another dark is still up.
static func over(who: Node, work: Callable, hold: float = 0.7) -> bool:
	if busy():
		return false
	if who == null or not who.is_inside_tree():
		work.call()
		return true
	var fade: CanvasLayer = new()
	fade._work = work
	fade._who = who
	fade._hold = hold
	_active = fade
	who.get_tree().root.add_child(fade)
	return true


func _ready() -> void:
	layer = LAYER
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	if _who.has_method(&"get_camera_rig"):
		_who.set(&"velocity", Vector3.ZERO)
		_who.set_physics_process(false)
	var t: Tween = create_tween()
	t.tween_property(shade, ^"color:a", 1.0, FADE_SEC)
	t.tween_callback(_do_work)
	t.tween_interval(_hold)
	t.tween_property(shade, ^"color:a", 0.0, FADE_SEC)
	t.tween_callback(queue_free)


func _do_work() -> void:
	if is_instance_valid(_who) and _work.is_valid():
		_work.call()


func _exit_tree() -> void:
	if _active == self:
		_active = null
	if is_instance_valid(_who) and _who.has_method(&"get_camera_rig"):
		_who.set_physics_process(true)
