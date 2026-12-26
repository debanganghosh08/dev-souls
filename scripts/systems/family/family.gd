extends Node3D
## W24-F. The player's House, alive: it turns the House's day when the clock passes dawn, lets a hoped-for child be born
## (a fade, a card with her name and the child's), keeps the home's things in step with the family (house_things.gd),
## and has the children of the House at home when the player is near: nobody is built from further off, one figure a
## look, none while they sleep. Everything it knows is a flag (family_book.gd); it is told nothing and asks nothing of
## the romance code but the flags `partner/<id>` and `family/wanted`. One line adds it to a level:
##     add_child(preload("res://scripts/systems/family/family.gd").new())
## A child is family only. For whoever must keep other things away from them: `children_near(tree, at, radius)`.

const Book := preload("res://scripts/systems/family/family_book.gd")
const Things := preload("res://scripts/systems/family/house_things.gd")
const Child := preload("res://scripts/systems/family/child.gd")
const HousePage := preload("res://scripts/systems/family/house_page.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const GROUP := &"family_life"
const EVERY := 0.5
const TO_BED_MSEC := 9000
const PASSING_EVERY := 45.0

signal born(child: Dictionary)

var _flags: Node
var _game: Node
var _save: Node
var _hours: float = -1.0
var _wait: float = 0.0
var _sites: Node
var _site: Node3D
var _inside: Node3D
var _outside: Node3D
var _state: String = ""
var _figures: Dictionary = {}
var _family: Array[Dictionary] = []
var _stale: bool = true
var _card: Dictionary = {}
var _card_stage: int = 0
var _card_wait: float = 0.0
var _lantern: OmniLight3D
var _bed_at: int = 0
var _slept: bool = false
var _passing: float = 20.0
var _page: Node
var _panel_wait: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if _flags == null:
		_inject(get_node_or_null(^"/root/Flags"), get_node_or_null(^"/root/Game"), get_node_or_null(^"/root/SaveGame"))


func _inject(flags: Node, game: Node, save: Node) -> void:
	_flags = flags
	_game = game
	_save = save
	if _flags != null:
		_flags.flag_set.connect(_on_flag)
		_flags.flag_cleared.connect(_on_flag)
	if _game != null:
		_game.time_changed.connect(on_time_changed)
		_hours = float(_game.time_of_day)
	if _save != null:
		_save.loaded.connect(_on_loaded)


## Whether a child of the House (a babe in the cradle too) is within `radius` of `at`.
static func children_near(tree: SceneTree, at: Vector3, radius: float = 9.0) -> bool:
	if tree == null:
		return false
	for node: Node in tree.get_nodes_in_group(Child.GROUP):
		if node is Node3D and (node as Node3D).is_inside_tree() and (node as Node3D).global_position.distance_to(at) < radius:
			return true
	return false


func family() -> Array[Dictionary]:
	if _stale:
		_family = Book.children(_flags)
		_stale = false
	return _family


func figures() -> Array:
	return _figures.values()


func home_site() -> Node3D:
	return _site if _site != null and is_instance_valid(_site) else null


# A flag of the House changed: the wish, the partner, a name, a banner. A load changes them all without a word.
func _on_flag(id: StringName) -> void:
	var said: String = String(id)
	if said == "family/wanted" or said.begins_with("partner/"):
		Book.plan(_flags)
	if said.begins_with("family/") or said.begins_with("child/") or said.begins_with("partner/") or said.begins_with("house/") or said.begins_with("kin/"):
		_stale = true


func _on_loaded() -> void:
	_stale = true
	_state = ""
	_hours = float(_game.time_of_day) if _game != null else -1.0
	_card = {}
	_card_stage = 0
	for id: int in _figures:
		if is_instance_valid(_figures[id]):
			(_figures[id] as Node).queue_free()
	_figures.clear()


func on_time_changed(hours: float) -> void:
	var before: float = _hours
	_hours = hours
	if not Book.crossed_dawn(before, hours):
		return
	var came: Dictionary = Book.dawn(_flags)
	_stale = true
	if came.has("born"):
		_card = came["born"]
		_card_stage = 1
		born.emit(_card)
		if _save != null:
			_save.request_autosave()
	elif came.has("grown"):
		_say("", Book.text("grown") % str((came["grown"] as Array)[0]["name"]))


func _process(delta: float) -> void:
	_wait -= delta
	_card_wait -= delta
	_passing -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	_show_card()
	_find_panel()
	_keep_home()


# --- the home

func _keep_home() -> void:
	if _sites == null or not is_instance_valid(_sites):
		_sites = get_tree().root.find_child("Settlements", true, false)
		if _sites == null:
			return
	var site: Node3D = _sites.call(&"site_node", str(Book.data().get("home", ""))) as Node3D if _sites.has_method(&"site_node") else null
	if site != _site or (site != null and not is_instance_valid(site)):
		_site = site if site != null and is_instance_valid(site) else null
		_state = ""
		_inside = null
		_outside = null
		_lantern = null
		_figures.clear() # they went with the site they stood in
	if _site == null:
		return
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	var local: Vector3 = _site.to_local(player.global_position)
	var away: float = Vector2(local.x, local.z).length()
	var hour: float = float(_game.time_of_day) if _game != null else 12.0
	var span: Array = Book.data().get("asleep", [20.5, 6.5])
	var night: bool = Women.in_span(hour, float(span[0]), float(span[1]))
	var all: Array[Dictionary] = family()
	var young: Array = all.filter(func(c: Dictionary) -> bool: return c["stage"] == "child")
	# bedtime seen: they go to the hearth first, and only then are they quilts
	if not night:
		_slept = false
		_bed_at = 0
	elif not _slept:
		if _figures.is_empty() or (_bed_at > 0 and Time.get_ticks_msec() >= _bed_at):
			_slept = true
		elif _bed_at == 0:
			_bed_at = Time.get_ticks_msec() + TO_BED_MSEC
			for id: int in _figures:
				(_figures[id] as Child).go_to_bed(Vector2(-2.4 + 0.5 * float(id % 3), 1.4))
	var abed: bool = night and _slept
	_things(all, young, abed)
	if _lantern != null and is_instance_valid(_lantern):
		_lantern.visible = Women.is_night(hour)
	var wanted: bool = away < Book.rule("near") and not abed
	for child: Dictionary in young:
		var id: int = int(child["n"])
		var has: bool = _figures.has(id) and is_instance_valid(_figures[id])
		if has and (away > Book.rule("far") or abed):
			(_figures[id] as Node).queue_free()
			_figures.erase(id)
		elif not has and wanted:
			_make(child, young.find(child), hour)
			break # one body a look
	for id: int in _figures:
		(_figures[id] as Child).keep(hour, Vector2(local.x, local.z), true)
	if _passing <= 0.0 and away < 4.5 and not _figures.is_empty():
		_passing = PASSING_EVERY
		var lines: Array = Book.data().get("passing", [])
		var who: Child = _figures.values()[randi() % _figures.size()]
		if not lines.is_empty():
			_say(str(who.record.get("name", "")), str(lines[randi() % lines.size()]))


func _make(child: Dictionary, among: int, hour: float) -> void:
	var figure := Child.new()
	figure.setup(child, among)
	figure.called.connect(_say)
	_site.add_child(figure)
	figure.place_now(hour)
	_figures[int(child["n"])] = figure


func _things(all: Array[Dictionary], young: Array, abed: bool) -> void:
	var founded: bool = Book.founded(_flags)
	var babes: Array = all.filter(func(c: Dictionary) -> bool: return c["stage"] == "babe")
	var state: String = "%s|%d|%d|%s|%s|%d" % [founded, babes.size(), young.size(), abed, Book.banner(_flags).get("name", ""), all.size()]
	if state == _state:
		return
	_state = state
	for old: Node3D in [_inside, _outside]:
		if old != null and is_instance_valid(old):
			old.queue_free()
	_lantern = null
	var made: Array[Node3D] = Things.build(Book.data().get("things", []), {"babes": babes, "children": young, "night": abed, "banner": Book.banner(_flags),
			"founded": founded, "house": Book.data().get("house", {})})
	_inside = made[0]
	_outside = made[1]
	for node: Node3D in made:
		if node != null:
			_site.add_child(node)
	# The babe in the cradle and the sleepers under their quilts are no figures, yet each has a place in the group
	# of children, so that others keep their distance (W24-R offers nothing of courtship within earshot of it).
	var marks: Dictionary = {"cradle": "Babe" if not babes.is_empty() else "", "pallets": "Sleepers" if abed and not young.is_empty() and Book.rule("asleep_counts") > 0.5 else ""}
	for thing: Dictionary in Book.data().get("things", []):
		var called: String = str(marks.get(str(thing.get("k", "")), ""))
		if _inside == null or called == "":
			continue
		var mark := Node3D.new()
		mark.name = called
		mark.position = Vector3(float(thing["at"][0]), float(thing["at"][1]) + 0.3, float(thing["at"][2]))
		mark.add_to_group(Child.GROUP)
		_inside.add_child(mark)
	if _outside != null and founded:
		for thing: Dictionary in Book.data().get("things", []):
			if str(thing.get("k", "")) == "night_light":
				_lantern = OmniLight3D.new()
				_lantern.name = "DoorLantern"
				_lantern.position = Vector3(float(thing["at"][0]), float(thing["at"][1]) - 0.14, float(thing["at"][2]))
				_lantern.light_color = Color(1.0, 0.66, 0.36)
				_lantern.light_energy = 1.5
				_lantern.omni_range = 7.0
				_lantern.omni_attenuation = 1.3
				_lantern.light_bake_mode = Light3D.BAKE_DISABLED
				_lantern.distance_fade_enabled = true
				_lantern.distance_fade_begin = 40.0
				_lantern.distance_fade_length = 12.0
				_outside.add_child(_lantern)


# --- words

func _hud() -> Node:
	return get_tree().get_first_node_in_group(Hud.GROUP)


func _say(who: String, line: String) -> void:
	var hud: Node = _hud()
	if hud != null and line != "":
		hud.call(&"say", who, line)


# A birth: the screen goes dark and comes back, and then the card. Never over another overlay or a night's own dark.
func _show_card() -> void:
	if _card_stage == 0 or _game == null or _game.state != _game.State.PLAYING or _card_wait > 0.0:
		return
	var hud: Node = _hud()
	if hud == null:
		return
	if _card_stage == 1:
		_card_stage = 2
		_card_wait = 2.2
		hud.call(&"through_dark", func() -> void: pass)
		return
	_card_stage = 0
	var mother: String = Book.person_name(str(_card.get("mother", "")))
	var girl: bool = bool(_card.get("girl", true))
	(hud.call(&"lore_card") as LoreCard).open(Book.text("born_title_girl" if girl else "born_title_boy"), Book.text("born_body") % [
			mother, str(_card.get("name", "")), "a daughter" if girl else "a son", Book.house_name(_flags), int(_card.get("born", 1))])


# --- the House page

func _find_panel() -> void:
	if _page != null and is_instance_valid(_page):
		return
	_panel_wait -= EVERY
	if _panel_wait > 0.0:
		return
	_panel_wait = 3.0
	var panels: Array[Node] = get_tree().root.find_children("*", "InventoryPanel", true, false)
	if not panels.is_empty():
		_page = HousePage.attach(panels[0], _flags)
