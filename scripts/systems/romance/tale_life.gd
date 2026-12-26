extends Node
## W27-B. What the long love stories ask of the world while the player walks about, for HeartLife (a child of it):
## an errand is done when the player reaches its place at its hour, and a bond is felt. While Aurora's is whole, the
## first blow of the day that lands on the player is felt by her, and some evenings the player feels her burnt hand;
## kept to the end by choice, it gives a little of her strength, once a day, to one who is close to falling.

const Tale := preload("res://scripts/systems/romance/tale_book.gd")
const Heart := preload("res://scripts/systems/romance/heart.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const TaleRun := preload("res://scripts/systems/romance/tale_run.gd")
const EVERY := 0.7
const LOW := 0.25
const FELT_AT: Array[float] = [18.0, 21.0]
## So far from her at least before the bond has anything to say: beside her one simply sees it.
const APART := 40.0

var _flags: Node
var _game: Node
var _player: Node3D
var _tick: float = 1.0
var _run: TaleRun


func _ready() -> void:
	name = "TaleLife"
	_flags = get_node_or_null(^"/root/Flags")
	_game = get_node_or_null(^"/root/Game")
	_run = TaleRun.new()
	add_child(_run)


## Whether the bond of `id` is there to be felt.
static func bound(flags: Node, id: String) -> bool:
	var bond: Dictionary = Tale.book(id).get("bond", {})
	return not bond.is_empty() and Tale.told(flags, id) >= int(bond["from"]) and not Tale.chose(flags, id, "unbound") and Tale.ending(flags, id) != "parted"


## Whether standing at `at` at `hour` does the errand of the scene that comes next: its last place, after the others.
static func reaches(flags: Node, id: String, at: Vector2, hour: float) -> bool:
	var scene: Dictionary = Tale.coming(flags, id)
	var goal: Dictionary = scene.get("goal", {})
	if goal.is_empty() or Tale.stop(flags, id) >= 0 or flags.has(StringName("heart/tale/%s/g/%d" % [id, int(scene["n"])])):
		return false
	return _within(goal, at, hour)


## W29. The place found by standing at `at`, when the coming errand has several and this is the next; {} otherwise.
static func finds(flags: Node, id: String, at: Vector2, hour: float) -> Dictionary:
	var next: int = Tale.stop(flags, id)
	if next < 0:
		return {}
	var spot: Dictionary = (Tale.coming(flags, id)["goal"]["stops"] as Array)[next]
	return spot if _within(spot, at, hour) else {}


static func _within(spot: Dictionary, at: Vector2, hour: float) -> bool:
	var to: Array = spot["at"]
	return at.distance_to(Vector2(float(to[0]), float(to[1]))) <= float(spot.get("r", 14.0)) and Tale.in_hours(spot, hour)


func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0 or _flags == null or _game == null or _game.state != _game.State.PLAYING:
		return
	_tick = EVERY
	var player: Node3D = get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	if player != _player:
		_player = player
		if player.has_signal(&"damaged"):
			player.connect(&"damaged", _on_damaged)
	var at := Vector2(player.global_position.x, player.global_position.z)
	var hour: float = float(_game.time_of_day)
	for id: String in Tale.IDS:
		var found: Dictionary = finds(_flags, id, at, hour)
		if not found.is_empty():
			_flags.set_flag(StringName(Tale.stop_flag(id, int(Tale.coming(_flags, id)["n"]), Tale.stop(_flags, id))))
			_say("", str(found["note"]))
			return
		if reaches(_flags, id, at, hour) and _run.lets(id):
			var scene: Dictionary = Tale.coming(_flags, id)
			_flags.set_flag(StringName("heart/tale/%s/g/%d" % [id, int(scene["n"])]))
			_say("", str((scene["goal"] as Dictionary)["note"]))
			return
		if bound(_flags, id) and hour >= FELT_AT[0] and hour < FELT_AT[1] and _apart(id, at, hour) and Heart.once_today(_flags, "felt", id):
			_say("", Tale.words(id, "bond_says", "hers", Heart.beats(_flags, id) + int(hour)))
			return


static func _apart(id: String, at: Vector2, hour: float) -> bool:
	return Women.place_at(Women.of(id), hour).distance_to(at) > APART


func _on_damaged(amount: float, _from: Variant = null) -> void:
	if amount <= 0.0 or _flags == null or _player == null or not is_instance_valid(_player):
		return
	for id: String in Tale.IDS:
		if not bound(_flags, id):
			continue
		var health: float = float(_player.call(&"health_fraction")) if _player.has_method(&"health_fraction") else 1.0
		if Tale.ending(_flags, id) == "together" and health > 0.0 and health < LOW and Heart.once_today(_flags, "mend", id):
			_player.call(&"heal", float((Tale.book(id)["bond"] as Dictionary).get("mends", 0.0)))
			_say("", Tale.words(id, "bond_says", "mends", 0))
		elif Heart.once_today(_flags, "hurt", id):
			_say("", Tale.words(id, "bond_says", "yours", Tale.told(_flags, id)))


func _say(speaker: String, line: String) -> void:
	for hud: Node in get_tree().get_nodes_in_group(&"hud"):
		if line != "":
			hud.call(&"say", speaker, line)
