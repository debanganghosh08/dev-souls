class_name BossBar
extends CanvasLayer
## The name and the long thin bar at the foot of the screen while a boss is awake. Built in code; the
## director hands it the boss. A pale strip lags behind the health, so a blow can be read as it lands.

const WIDTH := 620.0
const HEIGHT := 7.0
const FOOT := 92.0
const FADE := 1.8
const LAG_WAIT := 0.55
const LAG_PACE := 0.32
const LINE_SEC := 5.0

var _boss: Enemy
var _root: Control
var _name: Label
var _line: Label
var _fill: ColorRect
var _lag: ColorRect
var _shown: float = 0.0
var _want: float = 0.0
var _last: float = 1.0
var _trail: float = 1.0
var _wait: float = 0.0
var _line_left: float = 0.0
var _after: float = 0.0


func _init() -> void:
	layer = 2
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0
	add_child(_root)
	_name = _label(20, UiUtil.BONE, 3)
	_name.position = Vector2(-WIDTH * 0.5, -FOOT - 34.0)
	_line = _label(14, UiUtil.ASH, 1)
	_line.position = Vector2(-WIDTH * 0.5, -FOOT + HEIGHT + 8.0)
	_bar(Vector2(-WIDTH * 0.5 - 2.0, -FOOT - 2.0), Vector2(WIDTH + 4.0, HEIGHT + 4.0), Color(0.03, 0.028, 0.025, 0.82))
	_lag = _bar(Vector2(-WIDTH * 0.5, -FOOT), Vector2(WIDTH, HEIGHT), Color(0.62, 0.55, 0.42))
	_fill = _bar(Vector2(-WIDTH * 0.5, -FOOT), Vector2(WIDTH, HEIGHT), Color(0.40, 0.085, 0.065))
	visible = false


func _label(size: int, colour: Color, spacing: int) -> Label:
	var out := Label.new()
	out.size = Vector2(WIDTH, 28.0)
	out.add_theme_font_size_override(&"font_size", size)
	out.add_theme_color_override(&"font_color", colour)
	out.add_theme_color_override(&"font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	out.add_theme_constant_override(&"shadow_offset_y", 1)
	out.add_theme_color_override(&"font_outline_color", Color(0.03, 0.03, 0.03, 0.8))
	out.add_theme_constant_override(&"outline_size", 5)
	out.add_theme_font_override(&"font", UiUtil.spaced_font(spacing))
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(out)
	return out


func _bar(at: Vector2, size: Vector2, colour: Color) -> ColorRect:
	var out := ColorRect.new()
	out.position = at
	out.size = size
	out.color = colour
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(out)
	return out


func show_boss(boss: Enemy) -> void:
	if _boss != boss:
		_trail = boss.health_fraction()
		_last = _trail
	_boss = boss
	_name.text = boss.title()
	_line.text = str((boss.kind.get("boss", {}) as Dictionary).get("line", ""))
	_line_left = LINE_SEC
	_line.modulate.a = 1.0
	_want = 1.0
	_after = 0.0
	visible = true


func hide_boss(boss: Enemy) -> void:
	if boss != _boss:
		return
	_want = 0.0
	# a dead boss leaves its empty bar on the screen for a breath
	_after = 2.4 if boss.is_dead() else 0.0


func shown_boss() -> Enemy:
	return _boss if _want > 0.0 and _boss != null and is_instance_valid(_boss) else null


func _process(delta: float) -> void:
	if not visible:
		return
	if _after > 0.0:
		_after -= delta
	else:
		_shown = move_toward(_shown, _want, delta * FADE)
	_root.modulate.a = _shown
	if _shown <= 0.0 and _want <= 0.0:
		visible = false
		_boss = null
		return
	if _boss != null and is_instance_valid(_boss):
		var now: float = _boss.health_fraction()
		if now < _last - 0.0001:
			_wait = LAG_WAIT
		_last = now
	_wait -= delta
	if _wait <= 0.0:
		_trail = move_toward(_trail, _last, delta * LAG_PACE)
	_trail = maxf(_trail, _last)
	_fill.size.x = WIDTH * _last
	_lag.size.x = WIDTH * _trail
	_line_left -= delta
	if _line_left < 1.0:
		_line.modulate.a = clampf(_line_left, 0.0, 1.0)
