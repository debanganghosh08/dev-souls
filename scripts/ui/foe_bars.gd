extends Control
## The thin bar over whoever the player has just hurt, with the damage done beside it. A pale strip lags behind the
## health so each blow can be read; bosses have the long bar at the foot of the screen (BossBar) instead. Drawn, not
## built of nodes: a fight has a handful of them at most. Preloaded, not a class_name.

const SIZE := Vector2(74.0, 5.0)
const SHOW_SEC := 6.0
const DEAD_SEC := 1.1
const SUM_SEC := 1.6
const LAG_WAIT := 0.35
const LAG_PACE := 0.8
const FAR := 26.0
const BACK := Color(0.03, 0.028, 0.025, 0.82)
const FILL := Color(0.52, 0.095, 0.07)
const LAG := Color(0.78, 0.68, 0.48)

class Mark extends RefCounted:
	var foe: Damageable
	var left: float = SHOW_SEC
	var trail: float = 1.0
	var wait: float = 0.0
	var sum: float = 0.0
	var sum_left: float = 0.0
	var head: float = 2.1
	var boss: bool = false

var _marks: Dictionary = {}
var _melee: Melee


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(melee: Melee) -> void:
	if _melee != null and is_instance_valid(_melee) and _melee.hit_landed.is_connected(note):
		_melee.hit_landed.disconnect(note)
	_melee = melee
	_marks.clear()
	if _melee != null:
		_melee.hit_landed.connect(note)


## A blow has landed on `target` for `amount`.
func note(target: Node, amount: float) -> void:
	var foe: Damageable = target as Damageable
	if foe == null:
		return
	var id: int = foe.get_instance_id()
	var mark: Mark = _marks.get(id)
	if mark == null:
		mark = Mark.new()
		mark.foe = foe
		if foe.max_health > 0.0:
			mark.trail = clampf(foe.health_fraction() + amount / foe.max_health, 0.0, 1.0)
		if foe is Enemy:
			mark.head = float((foe as Enemy).kind.get("height", 1.8)) + 0.32
			mark.boss = (foe as Enemy).is_boss()
		_marks[id] = mark
	mark.left = DEAD_SEC if foe.is_dead() else SHOW_SEC
	mark.wait = LAG_WAIT
	mark.sum = amount + (mark.sum if mark.sum_left > 0.0 else 0.0)
	mark.sum_left = SUM_SEC


func shown() -> int:
	return _marks.size()


func sum_on(target: Node) -> float:
	var mark: Mark = _marks.get(target.get_instance_id())
	return mark.sum if mark != null else 0.0


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if _marks.is_empty():
		return
	for id: int in _marks.keys():
		var mark: Mark = _marks[id]
		mark.left -= delta
		mark.sum_left -= delta
		mark.wait -= delta
		if not is_instance_valid(mark.foe) or mark.left <= 0.0:
			_marks.erase(id)
			continue
		if mark.wait <= 0.0:
			mark.trail = move_toward(mark.trail, mark.foe.health_fraction(), delta * LAG_PACE)
	queue_redraw()


func _draw() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var font: Font = get_theme_default_font()
	for mark: Mark in _marks.values():
		if not is_instance_valid(mark.foe) or not mark.foe.is_inside_tree():
			continue
		var top: Vector3 = mark.foe.global_position + Vector3.UP * mark.head
		if cam.is_position_behind(top) or cam.global_position.distance_to(top) > FAR:
			continue
		var fade: float = clampf(mark.left * 2.0, 0.0, 1.0)
		var at: Vector2 = cam.unproject_position(top) - Vector2(SIZE.x * 0.5, SIZE.y)
		if not mark.boss:
			draw_rect(Rect2(at - Vector2.ONE * 1.5, SIZE + Vector2.ONE * 3.0), _faded(BACK, fade))
			draw_rect(Rect2(at, Vector2(SIZE.x * mark.trail, SIZE.y)), _faded(LAG, fade))
			draw_rect(Rect2(at, Vector2(SIZE.x * mark.foe.health_fraction(), SIZE.y)), _faded(FILL, fade))
		if mark.sum_left > 0.0:
			var text: String = str(roundi(mark.sum))
			var spot: Vector2 = at + Vector2(SIZE.x + 7.0, SIZE.y + 3.0)
			var tone: float = fade * clampf(mark.sum_left * 2.5, 0.0, 1.0)
			draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, 4, Color(0.02, 0.02, 0.02, 0.8 * tone))
			draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, _faded(UiUtil.BONE, tone))


static func _faded(colour: Color, share: float) -> Color:
	return Color(colour, colour.a * share)
