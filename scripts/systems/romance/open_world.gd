extends Node
## W27-A. What stands round the player and a beloved, read for open_rules.gd: children, living enemies, a roof, how
## many people are looking on, who of them has a word to say after, and the one line of prompt on the HUD.

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Rules := preload("res://scripts/systems/romance/open_rules.gd")
const Places := preload("res://scripts/systems/romance/heart_places.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const WomanDay := preload("res://scripts/systems/people/woman_day.gd")
const Embrace := preload("res://scripts/systems/romance/embrace.gd")
const DATA := "res://data/heart_open.json"
const REMARK_NEAR := 12.0
const REMARK_AFTER := 1.4

static var _data: Dictionary = {}

var _label: Label


static func data() -> Dictionary:
	if _data.is_empty():
		_data = EnemyTable.read(DATA)
	return _data


static func said(part: String, key: String) -> String:
	return str((data().get(part, {}) as Dictionary).get(key, ""))


## One of her lines for `key` by her temper; the plain ones when her temper has none of its own.
static func line(id: String, key: String, turn: int) -> String:
	var own: Array = ((data().get("lines", {}) as Dictionary).get(Heart.temper(id), {}) as Dictionary).get(key, [])
	if own.is_empty():
		own = (data().get("plain", {}) as Dictionary).get(key, [])
	return str(own[posmod(turn, own.size())]) if not own.is_empty() else ""


## Whoever is beloved and saw the player with another has a word to say first: that other's id, or "".
static func rival_of(flags: Node, id: String) -> String:
	var prefix: String = "heart/rival/%s/" % id
	for flag: StringName in flags.all_flags() if flags != null else []:
		if String(flag).begins_with(prefix):
			return String(flag).trim_prefix(prefix)
	return ""


static func far(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


static func _is(player: Node, what: StringName) -> bool:
	return player.has_method(what) and bool(player.call(what))


## Where all of a group stand (the children, the couples).
static func where(tree: SceneTree, group: StringName) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for node: Node in tree.get_nodes_in_group(group):
		if node is Node3D and node.is_inside_tree() and (node as Node3D).visible:
			out.append((node as Node3D).global_position)
	return out


## Every living enemy that has a body: awake or not, it is a reason to wait.
static func foes(tree: SceneTree, unaware: bool = true) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for node: Node in tree.get_nodes_in_group(Enemy.GROUP):
		if node is Enemy and node.is_inside_tree() and not (node as Enemy).is_dead() and (unaware or not at_rest(node as Enemy)):
			out.append((node as Enemy).global_position)
	return out


static func at_rest(foe: Enemy) -> bool:
	return foe.brain != null and foe.brain.state in [EnemyBrain.State.IDLE, EnemyBrain.State.PATROL, EnemyBrain.State.RETURN]


## Metres to the nearest enemy as the heart counts them: one who has noticed nobody counts as twice as far away, or the
## women who live beside an enemy's post would never speak.
static func danger(tree: SceneTree, a: Vector3, b: Vector3) -> float:
	return minf(Rules.nearest(foes(tree, false), a, b), Rules.nearest(foes(tree), a, b) * 2.0)


func facts(player: Node3D, who: Node3D, flags: Node, game: Node, since: float, allowed: bool) -> Dictionary:
	var id: String = str(who.get(&"id"))
	var at: Vector3 = player.global_position
	var person: Dictionary = who.get(&"person")
	var hour: float = float(game.time_of_day) if game != null else 12.0
	return {"level": Heart.level(flags, id), "playing": game != null and game.state == game.State.PLAYING, "since": since, "allowed": allowed,
			"child": Rules.nearest(where(get_tree(), &"children"), at, who.global_position), "foe": danger(get_tree(), at, who.global_position),
			"riding": _is(player, &"is_riding"), "aboard": _is(player, &"is_aboard"), "swimming": _is(player, &"is_swimming") or _is(player, &"is_afloat"),
			"health": float(player.call(&"health_fraction")) if player.has_method(&"health_fraction") else 1.0,
			"hers": float(who.call(&"health_fraction")) if who.has_method(&"health_fraction") else 1.0,
			"asleep": who is CastNpc and Women.asleep(person, hour), "swimwear": Rules.in_swimwear(person.get("look", {})),
			"public": Places.is_public(Vector2(at.x, at.z)), "asked": Heart.did_today(flags, "offer", id),
			"hurt_by": rival_of(flags, id) != "", "rain": WomanDay.rain_now(self), "indoors": _roofed(player)}


func _roofed(player: Node3D) -> bool:
	var from: Vector3 = player.global_position + Vector3.UP * 2.1
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 7.0, 1)
	return not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func sees(who: Node3D, player: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(who.global_position + Vector3.UP * 1.5, player.global_position + Vector3.UP * 1.4, 1, Embrace.bodies_of(player, who))
	return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Everybody of the cast who has a body now: CastNpc, and whoever travels with the player.
func people() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var life: Node = get_tree().get_first_node_in_group(&"people_life")
	var cast: Node = life.get_parent() if life != null else null
	for node: Node in cast.get_children() if cast != null else []:
		if node is CastNpc:
			out.append(node as Node3D)
	for node: Node in get_tree().get_nodes_in_group(&"companion"):
		if node is Node3D and node.has_method(&"model"):
			out.append(node as Node3D)
	return out


## Grown people near enough to look on, she herself left out.
func crowd(at: Vector3, her: Node3D) -> int:
	var count: int = 0
	for who: Node3D in people():
		if who != her and who.visible and not who.is_in_group(&"children") and who.global_position.distance_to(at) < Rules.CROWD_NEAR:
			count += 1
	return count


## After a moment in public somebody grown who stood by may say what they think of it.
func remark(kind: String, her: Node3D, player: Node3D, flags: Node, turn: int) -> void:
	var by: Node3D = null
	for who: Node3D in people():
		if who == her or not who is CastNpc or not who.visible or who.is_in_group(&"children") or (who as CastNpc).talk == null \
				or Heart.level(flags, str(who.get(&"id"))) >= Heart.FOND or far(who, player) > REMARK_NEAR:
			continue
		if by == null or far(who, player) < far(by, player):
			by = who
	var lines: Array = (data().get("village", {}) as Dictionary).get(kind, [])
	if by == null or lines.is_empty():
		return
	get_tree().create_timer(REMARK_AFTER).timeout.connect(_say_it.bind(weakref(by), str(lines[posmod(turn, lines.size())])))


func _say_it(by: WeakRef, text: String) -> void:
	var who: CastNpc = by.get_ref() as CastNpc
	if who == null or not is_inside_tree() or not where(get_tree(), &"children").is_empty() and Rules.nearest(where(get_tree(), &"children"), who.global_position, who.global_position) < Rules.CHILD_FAR:
		return
	who.speak()
	for hud: Node in get_tree().get_nodes_in_group(&"hud"):
		hud.call(&"say", str(who.person.get("name", "")), text)


## The line of prompt under the HUD's own; "" takes it away.
func prompt(text: String) -> void:
	if _label == null or not is_instance_valid(_label):
		var hud: Node = get_tree().get_first_node_in_group(&"hud")
		var over: Node = hud.get_node_or_null(^"%Overlay") if hud != null and text != "" else null
		if over == null:
			return
		_label = Label.new()
		_label.name = "HeartPrompt"
		_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_label.offset_left = -360.0
		_label.offset_right = 360.0
		_label.offset_top = -70.0
		_label.offset_bottom = -42.0
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override(&"font_size", 18)
		_label.add_theme_color_override(&"font_color", Color(0.9, 0.74, 0.62))
		HudPrompt._outline(_label)
		over.add_child(_label)
	_label.text = text


func prompted() -> bool:
	return _label != null and is_instance_valid(_label) and _label.text != ""


## The first time the two of them stand in one of the places of the heart, at its hour, it becomes theirs.
func make_ours(player: Node3D, her: Node3D, life: Node, turn: int) -> void:
	var key: String = Places.near(Vector2(player.global_position.x, player.global_position.z))
	var id: String = str(her.get(&"id"))
	if key == "" or life.get(&"_busy") or not Places.is_time(key, float(get_node(^"/root/Game").get(&"time_of_day")), WomanDay.rain_now(self)) \
			or not bool(life.call(&"allows", id, "kiss")) or not Places.make_ours(get_node(^"/root/Flags"), key, id):
		return
	var name_of: String = str(Women.of(id).get("name", ""))
	life.call(&"_say", "", str((Places.data()["notes"] as Dictionary)["ours"]) % [str(Places.spot(key)["name"]), name_of])
	get_tree().create_timer(4.5).timeout.connect(func() -> void: life.call(&"_say", name_of, Places.line(key, turn)))
