extends VBoxContainer
## W24-F. The House page of the inventory panel: the House's name and banner, the family tree (the player, whoever
## shares the hearth, the children, kin), and the days to what is waited for. A page of its own: `attach(panel, flags)`
## puts a "House" button in the panel's header and this page beside its rows, and touches nothing else of the panel.
## The player gives the House a name and a banner by choosing among those of data/family.json (a save holds flags).

const Book := preload("res://scripts/systems/family/family_book.gd")
const Things := preload("res://scripts/systems/family/house_things.gd")
const BODY := ^"Root/Panel/VBox/Body"
const HEADER := ^"Root/Panel/VBox/Header"

var _flags: Node
var _body: Control
var _tab: Button
var _title: Label
var _day: Label
var _rows: VBoxContainer
var _next: VBoxContainer
var _cloth: Control
var _rename: Button
var _banner: Button
var _shown: Dictionary = {}


## -> the page, or null when the panel is not laid out as this page expects it.
static func attach(panel: Node, flags: Node) -> Node:
	var body: Control = panel.get_node_or_null(BODY) as Control
	var header: Control = panel.get_node_or_null(HEADER) as Control
	if body == null or header == null:
		return null
	var page: VBoxContainer = (load("res://scripts/systems/family/house_page.gd") as GDScript).new()
	page.call(&"setup", flags, body)
	body.get_parent().add_child(page)
	body.get_parent().move_child(page, body.get_index() + 1)
	var tab := Button.new()
	tab.name = "HouseTab"
	tab.text = Book.text("tab")
	tab.focus_mode = Control.FOCUS_NONE
	tab.pressed.connect(page.toggle)
	header.add_child(tab)
	page.set(&"_tab", tab)
	if panel.has_signal(&"opened"):
		panel.connect(&"opened", page.show_page.bind(false))
	return page


func setup(flags: Node, body: Control) -> void:
	_flags = flags
	_body = body
	name = "HousePage"
	visible = false
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 28)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(top)
	_cloth = Control.new()
	_cloth.custom_minimum_size = Vector2(150, 300)
	_cloth.draw.connect(_draw_banner)
	top.add_child(_cloth)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 6)
	top.add_child(right)
	_title = _label("", 30, UiUtil.GOLD)
	right.add_child(_title)
	_day = _label("", 15, UiUtil.ASH)
	right.add_child(_day)
	right.add_child(HSeparator.new())
	_rows = VBoxContainer.new()
	right.add_child(_rows)
	right.add_child(_label(Book.text("next"), 14, UiUtil.ASH))
	_next = VBoxContainer.new()
	right.add_child(_next)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 12)
	add_child(buttons)
	_rename = Button.new()
	_rename.text = Book.text("rename")
	_rename.pressed.connect(func() -> void:
		Book.rename(_flags)
		refresh())
	buttons.add_child(_rename)
	_banner = Button.new()
	_banner.text = Book.text("banner")
	_banner.pressed.connect(func() -> void:
		Book.next_banner(_flags)
		refresh())
	buttons.add_child(_banner)


func toggle() -> void:
	show_page(not visible)


func show_page(on: bool) -> void:
	visible = on
	if _body != null:
		_body.visible = not on
	if _tab != null:
		_tab.text = Book.text("back" if on else "tab")
	if on:
		refresh()


func is_shown() -> bool:
	return visible


## What the page says now, for a test or a reader: the tree of family_book.gd.
func shown() -> Dictionary:
	return _shown


func refresh() -> void:
	_shown = Book.tree(_flags)
	_title.text = str(_shown["title"])
	_day.text = str(_shown["day"])
	_fill(_rows, _shown["rows"])
	var lines: Array = []
	for line: String in _shown["next"]:
		lines.append(["", line])
	_fill(_next, lines)
	var founded: bool = bool(_shown.get("founded", false))
	_rename.visible = founded
	_banner.visible = founded
	_cloth.visible = founded
	_cloth.queue_redraw()


func _fill(box: VBoxContainer, rows: Array) -> void:
	for old: Node in box.get_children():
		box.remove_child(old)
		old.free()
	for row: Array in rows:
		if str(row[0]) != "":
			box.add_child(_label(str(row[0]), 14, UiUtil.ASH))
		if str(row[1]) != "":
			box.add_child(_label("    " + str(row[1]) if str(row[0]) == "" else str(row[1]), 19, UiUtil.BONE))


static func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


# The banner as it hangs by the door: the field, a border, the sign.
func _draw_banner() -> void:
	var banner: Dictionary = _shown.get("banner", {})
	if banner.is_empty():
		return
	var field := Color(str(banner.get("field", "#5a2a1e")))
	var device := Color(str(banner.get("device", "#d9a441")))
	var sign: String = str(banner.get("sign", ""))
	var w: float = 130.0
	var h: float = 272.0
	var at := Vector2(10, 14)
	_cloth.draw_rect(Rect2(at - Vector2(8, 8), Vector2(w + 16, 6)), Color(0.24, 0.17, 0.11))
	var cells := Vector2i(44, 92)
	var cell := Vector2(w / float(cells.x), h / float(cells.y))
	for y: int in cells.y:
		for x: int in cells.x:
			var u: float = (float(x) + 0.5) / float(cells.x)
			var v: float = (float(y) + 0.5) / float(cells.y)
			if v > 1.0 - 0.22 * (1.0 - absf(u - 0.5) * 2.0): # the swallow-tail
				continue
			var p := Vector2((u - 0.5) * 0.62, (v - 0.42) * 1.3)
			var rim: bool = u < 0.07 or u > 0.93 or v < 0.035
			_cloth.draw_rect(Rect2(at + Vector2(float(x), float(y)) * cell, cell + Vector2(0.6, 0.6)), device if rim or Things._in_sign(sign, p) else field)
