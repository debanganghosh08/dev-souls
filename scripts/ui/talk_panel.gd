extends Control
## W23-B. The conversation panel: who is speaking and what she is, her line, and two to four answers taken by the
## number keys, the arrows and Enter, or the mouse. Opening it takes the screen as the other overlays do (Game.state
## PAUSED, mouse freed), but the tree is not paused: she turns to the player and talks, the village goes on behind her,
## and the camera comes round over the player's shoulder (TalkStage). Esc leaves a list of answers, then the talk.

signal opened()
signal closed()

const Talk := preload("res://scripts/systems/people/talk.gd")
const Stage := preload("res://scripts/systems/people/talk_stage.gd")
const People := preload("res://scripts/systems/people/people.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const HeartActs := preload("res://scripts/systems/romance/heart_acts.gd")
const THEME := preload("res://scenes/ui/souls_theme.tres")
const WIDTH := 760.0
const MAX_CHOICES := 4
const INNER := WIDTH - 110.0
const FOOT := 34.0
const VEIL := 340.0

var _game: Node
var _flags: Node
var _inventory: Node
var _open: bool = false
var _who: Node3D
var _talk: Talk
var _stage: Stage
var _choices: Array = []
var _selected: int = 0
var _since: float = 0.0
var _after: Callable = Callable()
var _tween: Tween
var _box: PanelContainer
var _veil: TextureRect
var _name: Label
var _role: Label
var _pips: Label
var _line: Label
var _note: Label
var _hint: Label
var _buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_game = get_node_or_null(^"/root/Game")
	_flags = get_node_or_null(^"/root/Flags")
	_inventory = get_node_or_null(^"/root/Inventory")
	_build()
	_stage = Stage.new()
	add_child(_stage)
	visible = false
	modulate.a = 0.0


func is_open() -> bool:
	return _open


func speaker() -> Node3D:
	return _who


## Opens on `who`: a CastNpc or a Companion (anything with `id`, `person`, attend(), speak(), face_height()).
func open(who: Node3D) -> void:
	if _open or who == null or (_game != null and _game.state != _game.State.PLAYING):
		return
	_who = who
	_open = true
	_since = 0.0
	_after = Callable()
	var life: People = _life()
	_talk = Talk.new()
	_talk.setup(str(who.get(&"id")), who.get(&"person"), _flags, _inventory, life.world(who.global_position) if life != null else {})
	if life != null and life.travelling_with() == _talk.id:
		_talk.travelling = true
		_talk.waiting = life.companion() != null and life.companion().mode == life.companion().Mode.WAIT
	if _game != null:
		_game.state = _game.State.PAUSED
	UiUtil.set_mouse_captured(false)
	who.call(&"attend", true)
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player != null and not UiUtil.is_headless():
		_stage.begin(player, who, float(who.call(&"face_height")))
	var person: Dictionary = _talk.person
	var full: String = str(person.get("name", ""))
	_name.text = full
	_role.text = "%s  ·  %s" % [str(person["role"]), str(person.get("place", ""))] if person.has("role") else ""
	_note.text = ""
	_show(_talk.begin())
	visible = true
	_fade(1.0, 0.25)
	opened.emit()


func close() -> void:
	if not _open:
		return
	_open = false
	if _who != null and is_instance_valid(_who):
		_who.call(&"attend", false)
	_stage.end()
	if _game != null and _game.state == _game.State.PAUSED:
		_game.state = _game.State.PLAYING
	UiUtil.set_mouse_captured(true)
	_fade(0.0, 0.18)
	closed.emit()
	if _after.is_valid():
		_after.call()
	_after = Callable()


## Takes the answer at `index` of the ones shown.
func choose(index: int) -> void:
	if not _open or index < 0 or index >= _choices.size():
		return
	_show(_talk.choose(str((_choices[index] as Dictionary)["id"])))


func choice_ids() -> Array:
	return _choices.map(func(c: Dictionary) -> String: return str(c["id"]))


func line() -> String:
	return _line.text


func _show(said: Dictionary) -> void:
	if str(said.get("line", "")) != "":
		_line.text = str(said["line"])
		if _who != null and is_instance_valid(_who):
			_who.call(&"speak")
	_apply(said.get("does", []))
	_pips.text = _pip_text(_talk.trust()) + HeartActs.pips(_flags, _talk.id) if _talk.is_woman() else ""
	if bool(said.get("done", false)):
		_choices = []
		_lay_out()
		# her last word is read, then the panel goes
		var leave: SceneTreeTimer = get_tree().create_timer(1.1 if _line.text != "" and not _after.is_valid() else 0.05, true, false, true)
		leave.timeout.connect(close)
		return
	_choices = (said.get("choices", []) as Array).slice(0, MAX_CHOICES)
	_selected = 0
	_lay_out()


## What the conversation changed in the world.
func _apply(does: Array) -> void:
	var life: People = _life()
	var notes: PackedStringArray = PackedStringArray()
	for act: Dictionary in does:
		# W24-R: what courtship asks is answered by its own module
		var warm: Dictionary = HeartActs.apply(self, _who, act)
		if not warm.is_empty():
			if str(warm.get("note", "")) != "":
				notes.append(str(warm["note"]))
			if warm.has("after"):
				_after = warm["after"]
		elif act.has("gave"):
			notes.append(UiText.text("talk_received") % _item_name(str(act["gave"])))
		elif act.has("took"):
			notes.append(UiText.text("talk_given") % _item_name(str(act["took"])))
		elif act.has("mark"):
			notes.append(UiText.text("talk_marked") % str(act["mark"]))
		elif act.has("trust"):
			notes.append(UiText.text("talk_trust"))
		elif act.has("travel") and life != null:
			life.take(str(act["travel"]))
			notes.append(UiText.text("talk_travels") % _name.text)
		elif act.has("send_home") and life != null:
			life.send_home()
		elif act.has("wait") and life != null and life.companion() != null:
			life.companion().wait_here(bool(act["wait"]))
		elif act.has("sleep") and life != null:
			_after = life.sleep.bind(str(act["sleep"]))
	_note.text = "   ".join(notes)


func _life() -> People:
	return get_tree().get_first_node_in_group(People.GROUP) as People


func _item_name(item: String) -> String:
	var definition: Dictionary = _inventory.definition(StringName(item)) if _inventory != null else {}
	return str(definition.get("name", item))


static func _pip_text(level: int) -> String:
	return "●".repeat(level) + "○".repeat(Trust.MAX - level)


# --- input

func _process(delta: float) -> void:
	if _open:
		_since += delta


func _input(event: InputEvent) -> void:
	if not _open or _since < 0.15:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		var number: int = key.keycode - KEY_1 if key.keycode >= KEY_1 and key.keycode <= KEY_9 else key.keycode - KEY_KP_1 if key.keycode >= KEY_KP_1 and key.keycode <= KEY_KP_9 else -1
		if number >= 0:
			get_viewport().set_input_as_handled()
			choose(number)
			return
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		var ids: Array = choice_ids()
		if ids.has("back"):
			choose(ids.find("back"))
		else:
			close()
	elif event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_back"):
		get_viewport().set_input_as_handled()
		_select(_selected + 2 if _selected + 2 < _choices.size() else _selected % 2)
	elif event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_forward"):
		get_viewport().set_input_as_handled()
		_select(_selected - 2 if _selected >= 2 else _selected)
	elif event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_right"):
		get_viewport().set_input_as_handled()
		_select(_selected + 1)
	elif event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_left"):
		get_viewport().set_input_as_handled()
		_select(_selected - 1)
	elif event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interact"):
		get_viewport().set_input_as_handled()
		choose(_selected)


func _select(index: int) -> void:
	if _choices.is_empty():
		return
	_selected = posmod(index, _choices.size())
	for i: int in _buttons.size():
		_buttons[i].add_theme_color_override(&"font_color", UiUtil.GOLD if i == _selected else UiUtil.BONE)


# --- the panel itself

func _build() -> void:
	theme = THEME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fall := GradientTexture2D.new()
	fall.gradient = Gradient.new()
	fall.gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.0))
	fall.gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.7))
	fall.fill_from = Vector2(0.0, 0.0)
	fall.fill_to = Vector2(0.0, 1.0)
	var veil := TextureRect.new()
	veil.texture = fall
	veil.stretch_mode = TextureRect.STRETCH_SCALE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	_veil = veil
	_box = PanelContainer.new()
	_box.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(_box)
	get_viewport().size_changed.connect(_place)
	# a wrapped line knows its height only once it has its width: placed again when that is known
	_box.minimum_size_changed.connect(_place, CONNECT_DEFERRED)
	var pad := MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right"]:
		pad.add_theme_constant_override(side, 22)
	pad.add_theme_constant_override(&"margin_top", 12)
	pad.add_theme_constant_override(&"margin_bottom", 12)
	_box.add_child(pad)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 8)
	pad.add_child(rows)
	var head := HBoxContainer.new()
	rows.add_child(head)
	_name = _label(22, UiUtil.GOLD)
	_name.add_theme_font_override(&"font", UiUtil.spaced_font(2))
	head.add_child(_name)
	_role = _label(14, UiUtil.ASH)
	_role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_role)
	head.add_theme_constant_override(&"separation", 16)
	_pips = _label(14, UiUtil.GOLD)
	_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_pips)
	rows.add_child(HSeparator.new())
	_line = _label(19, UiUtil.BONE)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(INNER, 84.0)
	_line.add_theme_constant_override(&"line_spacing", 5)
	rows.add_child(_line)
	_note = _label(14, UiUtil.GOLD)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(INNER, 0.0)
	rows.add_child(_note)
	# two by two: four answers under one another hid her from the waist down
	var answers := GridContainer.new()
	answers.columns = 2
	answers.add_theme_constant_override(&"h_separation", 12)
	answers.add_theme_constant_override(&"v_separation", 0)
	rows.add_child(answers)
	for i: int in MAX_CHOICES:
		var button := Button.new()
		button.flat = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2((INNER - 12.0) * 0.5, 0.0)
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.add_theme_font_size_override(&"font_size", 17)
		button.pressed.connect(choose.bind(i))
		button.mouse_entered.connect(_select.bind(i))
		answers.add_child(button)
		_buttons.append(button)
	_hint = _label(13, UiUtil.ASH)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.text = UiText.text("talk_hint") % UiUtil.action_key_label(&"pause", "Esc")
	rows.add_child(_hint)


func _label(size: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", colour)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _lay_out() -> void:
	for i: int in _buttons.size():
		var shown: bool = i < _choices.size()
		_buttons[i].visible = shown
		if shown:
			_buttons[i].text = "%d    %s" % [i + 1, str((_choices[i] as Dictionary)["text"])]
	_note.visible = _note.text != ""
	_hint.visible = not _choices.is_empty()
	_select(_selected)
	_place()


## Placed by arithmetic, like the map: the box sits on the bottom edge whatever it holds, the veil behind it.
func _place() -> void:
	var view: Vector2 = get_viewport_rect().size
	position = Vector2.ZERO
	size = view
	var need: Vector2 = _box.get_combined_minimum_size()
	var wide: float = maxf(WIDTH, need.x)
	_box.size = Vector2(wide, need.y)
	_box.position = Vector2((view.x - wide) * 0.5, view.y - need.y - FOOT)
	_veil.position = Vector2(0.0, view.y - VEIL)
	_veil.size = Vector2(view.x, VEIL)


func _fade(alpha: float, seconds: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, ^"modulate:a", alpha, seconds)
	if alpha <= 0.0:
		_tween.tween_callback(hide)
