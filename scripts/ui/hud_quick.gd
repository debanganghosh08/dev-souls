extends VBoxContainer
## The quick slot on the HUD (I-ITEMS), under the weapon's name: the key, what it will use and how many are
## left, dimmed while a use is still settling, with whatever is running (a resin, a ward) counting down above.
## Built in code and added by hud.gd, so hud.tscn keeps its shape.

const FONT_SIZE := 17
const SMALL := 14

var _gear: Node = null
var _line: Label
var _running: Label
var _next_look: float = 0.0


func _init() -> void:
	name = "QuickSlot"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -420.0
	offset_right = -36.0
	offset_top = -66.0
	offset_bottom = -18.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END
	add_theme_constant_override(&"separation", 0)
	_line = _label(FONT_SIZE, UiUtil.BONE)
	_running = _label(SMALL, UiUtil.ASH)


func bind(gear: Node) -> void:
	if _gear != null and is_instance_valid(_gear) and _gear.is_connected(&"quick_changed", refresh):
		_gear.disconnect(&"quick_changed", refresh)
	_gear = gear
	if _gear != null:
		_gear.connect(&"quick_changed", refresh)
	refresh()


func text() -> String:
	return _line.text


func refresh() -> void:
	var inventory: Node = get_node_or_null(^"/root/Inventory") if is_inside_tree() else null
	if _gear == null or not is_instance_valid(_gear) or _gear.quick() == &"" or inventory == null:
		_line.text = ""
		return
	_line.text = line_for(UiUtil.action_key_label(&"use_quick", "Q"), str(inventory.definition(_gear.quick()).get("name", "")), _gear.quick_count())


static func line_for(key: String, item: String, count: int) -> String:
	return UiText.text("quick_line") % [key, item, count]


func _process(delta: float) -> void:
	if _gear == null or not is_instance_valid(_gear):
		return
	_line.modulate.a = 1.0 - 0.6 * _gear.quick_cooldown()
	_next_look -= delta
	if _next_look > 0.0:
		return
	_next_look = 0.25
	var parts := PackedStringArray()
	for entry: Dictionary in _gear.running_list():
		parts.append(UiText.text("running_line") % [entry["name"], ceili(entry["left"])])
	_running.text = "   ".join(parts)


func _label(size: int, colour: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", colour)
	label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.7))
	add_child(label)
	return label
