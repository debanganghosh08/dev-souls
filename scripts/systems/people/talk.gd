extends RefCounted
## W23-B. One conversation: who says what, and which answers are open. No nodes: the panel gives it Flags, the
## Inventory and how the world stands (`world`: hour, rain 0..1, places), asks begin() and then choose(id), and
## shows what comes back: {"line", "choices": [{"id", "text"}], "done", "does": [...]}. `does` is what the world has
## to do about it: {"gave": item}, {"took": item}, {"mark": place}, {"travel": id}, {"send_home": id},
## {"wait": bool}, {"sleep": id}, {"trust": n}.

const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Drawn := preload("res://scripts/systems/romance/drawn_book.gd")
## W24-R: courtship is its own module; this file only asks it.
const TalkHeart := preload("res://scripts/systems/romance/talk_heart.gd")
const GIFT_KINDS: Array[String] = ["consumable", "keepsake", "curio"]
const BOSSES: Array[String] = ["boss_unlaid_down", "boss_keel_down", "boss_weaver_down"]
## Trust at which she will walk with the player, and at which she has a bed for them.
const TRAVEL_AT := 2
const BED_AT := 2
const TALK_CAP := 3

static var _turns: Dictionary = {}

var id: String = ""
var person: Dictionary = {}
var flags: Node
var inventory: Node
var world: Dictionary = {}
## She is the one walking with the player now.
var travelling: bool = false
var waiting: bool = false
var _does: Array = []
var _menu: String = "root"
var heart: TalkHeart = TalkHeart.new()


func setup(who: String, entry: Dictionary, flags_node: Node, inventory_node: Node, how: Dictionary) -> void:
	id = who
	person = entry
	flags = flags_node
	inventory = inventory_node
	world = how
	heart.setup(self)


func is_woman() -> bool:
	return Women.is_woman(person)


func trust() -> int:
	return Trust.level(flags, id)


func begin() -> Dictionary:
	_does = []
	_menu = "root"
	if not is_woman():
		return _out(_listen())
	var line: String = _greeting()
	if not Trust.met(flags, id):
		flags.set_flag(StringName("met/" + id))
	if Trust.once_today(flags, "talk", id) and trust() < TALK_CAP:
		_raise(1)
	return _out(heart.greeting(line))


func choose(what: String) -> Dictionary:
	_does = []
	if heart.takes(what):
		var warm: String = heart.choose(what)
		return _out(warm, heart.done)
	match what:
		"bye":
			return _out(_pick("bye_night" if Women.is_night(_hour()) and is_woman() else "bye"), true)
		"back", "later":
			_menu = "root"
			return _out("" if what == "back" else _pick("bye"), what == "later")
		"talk", "deal", "ask":
			_menu = what
			return _out("")
		"listen":
			return _out(_listen())
		"self":
			return _out(_about_her())
		"place":
			return _out(_about_place())
		"rumour":
			return _out(_rumour())
		"gift":
			_menu = "gift"
			return _out("" if not _giftable().is_empty() else _pick("nothing_to_give"))
		"trade":
			_menu = "trade"
			return _out(_trade_opening())
		"favour":
			return _out(_favour())
		"travel":
			return _out(_travel())
		"bed":
			return _out(_bed())
		"sleep":
			_does.append({"sleep": id})
			return _out("", true)
		"wait", "come":
			waiting = what == "wait"
			_does.append({"wait": waiting})
			return _out(_pick(what), true)
		"home":
			_does.append({"send_home": id})
			return _out(_pick("home"), true)
		"fare":
			return _out(_pick("hurt" if float(world.get("companion_health", 1.0)) < 0.6 else "fare"))
	if what.begins_with("give:"):
		return _out(_give(what.trim_prefix("give:")))
	if what.begins_with("swap:"):
		return _out(_swap(int(what.trim_prefix("swap:"))))
	return _out("")


## The answers open now, at most four.
func choices() -> Array:
	var menu: Dictionary = Women.common().get("menu", {})
	var out: Array = []
	if not is_woman():
		return [_choice("listen", menu), _choice("place", menu), _choice("bye", menu)]
	if heart.owns(_menu):
		return heart.choices()
	match _menu:
		"talk":
			for key: String in ["self", "place", "rumour", "back"]:
				out.append(_choice(key, menu))
		"deal":
			for key: String in ["gift", "trade", "favour", "back"]:
				out.append(_choice(key, menu))
		"ask":
			for key: String in ["travel", "bed", "back"]:
				out.append(_choice(key, menu))
			if heart.open():
				out.insert(2, heart.entry())
		"bed":
			out = [_choice("sleep", menu), _choice("later", menu)]
		"gift":
			for item: String in _giftable():
				out.append({"id": "give:" + item, "text": str(menu.get("give", "Give the %s")) % _name(item)})
			out.append(_choice("back", menu))
		"trade":
			var swaps: Array = _swaps()
			for i: int in swaps.size():
				if _has(str(swaps[i][0])) and out.size() < 3:
					out.append({"id": "swap:%d" % i, "text": str(menu.get("swap", "%s for %s")) % [_name(str(swaps[i][0])), _name(str(swaps[i][1]))]})
			out.append(_choice("back", menu))
		_:
			if travelling:
				out = [_choice("talk", menu), _choice("come" if waiting else "wait", menu), _choice("home", menu), _choice("bye", menu)]
			else:
				out = [_choice("talk", menu), _choice("deal", menu), _choice("ask", menu), _choice("bye", menu)]
	return out


# --- what she says

func _greeting() -> String:
	var say: Dictionary = person.get("say", {})
	if travelling:
		return _pick("fare")
	if not Trust.met(flags, id):
		return str(say.get("first", _pick("again")))
	for boss: String in BOSSES:
		var heard := StringName("heard/%s/%s" % [id, boss])
		if flags.has(StringName(boss)) and not flags.has(heard):
			flags.set_flag(heard)
			var own: Dictionary = say.get("boss", {})
			return str(own[boss]) if own.has(boss) else _from((Women.common().get("boss", {}) as Dictionary).get(boss, []), boss)
	if say.has("water") and _by_water():
		return str(say["water"][_turn("water") % (say["water"] as Array).size()])
	var turn: int = _turn("greet")
	var trade: String = str(person.get("trade", ""))
	var said: Array = []
	if float(world.get("rain", 0.0)) > 0.35:
		said.append(str(say["rain"]) if say.has("rain") else _from((Women.common().get("rain", {}) as Dictionary).get(trade, []), "rain"))
	if Women.is_night(_hour()):
		said.append(str(say["night"]) if say.has("night") else _from((Women.common().get("night", {}) as Dictionary).get(trade, []), "night"))
	said.append(str(say.get("again", _pick("again"))))
	for level: String in ["2", "4"]:
		if trust() >= int(level):
			said.append(_from((Women.common().get("trusted", {}) as Dictionary).get(level, []), "trusted" + level))
	return str(said[turn % said.size()])


func _by_water() -> bool:
	return Women.by_water(person, _hour(), float(world.get("rain", 0.0))) and Women.at_shore(person, world.get("at", Vector2.ZERO))


func _about_her() -> String:
	var story: Array = person.get("story", [])
	var at: int = Trust.step(flags, id)
	if at < story.size():
		var step: Dictionary = story[at]
		if _may(step):
			flags.set_flag(StringName("story/%s/%d" % [id, at + 1]))
			if step.has("sets"):
				flags.set_flag(StringName(str(step["sets"])))
			if step.has("gives"):
				_hand_over(str(step["gives"]))
			if step.has("mark"):
				_mark(str(step["mark"]))
			if at + 1 == story.size():
				_raise(1)
			return str(step["line"])
		# what she has told already, or that it is too soon
		if at == 0 or _turn("soon") % 2 == 0:
			return _own_line() if at == 0 else _pick("not_yet")
		return str(story[_turn("retell") % at]["line"])
	var own: String = _own_line()
	return own if own != "" else _pick("told")


func _own_line() -> String:
	var lines: Array = (person.get("say", {}) as Dictionary).get("self", [])
	if lines.is_empty():
		return _pick("not_yet")
	return str(lines[_turn("self") % lines.size()])


func _may(step: Dictionary) -> bool:
	if trust() < int(step.get("trust", 0)):
		return false
	if step.has("flag") and not flags.has(StringName(str(step["flag"]))):
		return false
	return not step.has("has") or _has(str(step["has"]))


func _about_place() -> String:
	var say: Dictionary = person.get("say", {})
	var region: Dictionary = Places.region_at(world.get("places", {}), world.get("at", Vector2.ZERO))
	var note: String = str((Women.common().get("plain", {}) as Dictionary).get("listen_place", "%s. %s")) % [str(region.get("name", "the Vale")), str(region.get("note", ""))]
	if say.has("place") and _turn("place") % 2 == 0:
		return str(say["place"])
	return note


func _listen() -> String:
	var lines: Array = person.get("lines", [])
	var after: Dictionary = person.get("after", {})
	for flag: String in after:
		if flags != null and flags.has(StringName(flag)):
			lines = after[flag]
	if lines.is_empty():
		return ""
	return str(lines[(_turn("listen")) % lines.size()])


func _rumour() -> String:
	var all: Array = Women.common().get("rumours", [])
	if all.is_empty():
		return _pick("not_yet")
	var start: int = absi(hash(id)) % all.size()
	for i: int in all.size():
		var rumour: Dictionary = all[(start + i) % all.size()]
		if str(rumour["place"]) == str(person.get("place", "")):
			continue
		if not flags.has(StringName("rumour/" + str(rumour["place"]))):
			_mark(str(rumour["place"]))
			return str(rumour["line"])
	return str((all[(start + _turn("rumour")) % all.size()] as Dictionary)["line"])


# --- giving and taking

func _giftable() -> Array:
	var out: Array = []
	if inventory == null:
		return out
	var likes: Array = (Women.common().get("likes", {}) as Dictionary).get(str(person.get("trade", "")), [])
	var held: Dictionary = inventory.items()
	for liked: String in likes:
		if int(held.get(StringName(liked), held.get(liked, 0))) > 0 and out.size() < 3:
			out.append(liked)
	for item: Variant in held:
		if out.size() >= 3:
			break
		var kind: String = str((inventory.definition(StringName(item)) as Dictionary).get("kind", ""))
		if GIFT_KINDS.has(kind) and not out.has(String(item)) and int(held[item]) > 0:
			out.append(String(item))
	return out


func _give(item: String) -> String:
	if not _has(item) or not inventory.remove(StringName(item), 1):
		return _pick("nothing_to_give")
	_does.append({"took": item})
	Drawn.gave(flags, id, item) # W33: what a hard woman asked for
	_menu = "root"
	var likes: Array = (Women.common().get("likes", {}) as Dictionary).get(str(person.get("trade", "")), [])
	var liked: bool = likes.has(item)
	if (liked or trust() == 0) and Trust.once_today(flags, "gift", id):
		_raise(1)
	return _join(_join(_pick("thanks_liked" if liked else "thanks_plain"), heart.gifted(item)), _gift_back())


## What she gives of her own accord once she trusts the player: once at three, once at five.
func _gift_back() -> String:
	var gifts: Array = (Women.common().get("gifts", {}) as Dictionary).get(str(person.get("trade", "")), [])
	var marks: Array = [3, Trust.MAX]
	for i: int in mini(gifts.size(), marks.size()):
		var given := StringName("gave/%s/%d" % [id, int(marks[i])])
		if trust() >= int(marks[i]) and not flags.has(given):
			flags.set_flag(given)
			_hand_over(str(gifts[i]))
			return _pick("gift_back" if i == 0 else "gift_back_last")
	return ""


func _swaps() -> Array:
	return (Women.common().get("trades", {}) as Dictionary).get(str(person.get("trade", "")), [])


func _trade_opening() -> String:
	var wants: PackedStringArray = PackedStringArray()
	for swap: Array in _swaps():
		if _has(str(swap[0])):
			return ""
		wants.append(_name(str(swap[0])))
	return _pick("no_trade") % " or ".join(wants) if not wants.is_empty() else _pick("nothing_to_give")


func _swap(index: int) -> String:
	var swaps: Array = _swaps()
	if index < 0 or index >= swaps.size() or not _has(str(swaps[index][0])):
		return _pick("nothing_to_give")
	_menu = "root"
	if not Trust.once_today(flags, "trade", id):
		return _pick("traded_today")
	inventory.remove(StringName(str(swaps[index][0])), 1)
	_does.append({"took": str(swaps[index][0])})
	_hand_over(str(swaps[index][1]))
	return _pick("traded")


func _favour() -> String:
	var favour: Dictionary = (Women.common().get("favours", {}) as Dictionary).get(str(person.get("trade", "")), {})
	if favour.is_empty():
		return _pick("favour_done")
	var done := StringName("favour/%s/done" % id)
	var asked := StringName("favour/%s/asked" % id)
	if flags.has(done):
		return _pick("favour_done")
	var want: String = str(favour["want"])
	var count: int = int(favour.get("count", 1))
	if not flags.has(asked):
		flags.set_flag(asked)
		return str(favour["ask"])
	if inventory == null or inventory.count(StringName(want)) < count:
		return _join(_pick("favour_wait"), "(%s, %d)" % [_name(want), count])
	inventory.remove(StringName(want), count)
	_does.append({"took": want})
	flags.set_flag(done)
	_hand_over(str(favour["reward"]))
	_raise(1)
	return _join(str(favour["thanks"]), _gift_back())


# --- the road and the roof

func _travel() -> String:
	if not person.has("companion"):
		return _pick("no_travel")
	var with: String = Trust.companion(flags)
	if with != "" and with != id:
		return _pick("travel_other")
	if trust() < TRAVEL_AT:
		return _pick("travel_not_yet")
	_does.append({"travel": id})
	_menu = "root"
	travelling = true
	return _pick("travel_yes")


func _bed() -> String:
	if not bool(person.get("bed", false)):
		return _pick("no_bed")
	# whoever keeps a house for guests asks less of them
	var keeps_house: bool = str(person.get("trade", "")) == "stall"
	if trust() < (1 if keeps_house else BED_AT):
		return _pick("bed_not_yet")
	flags.set_flag(StringName("lodging/" + str(person.get("home", id))))
	_menu = "bed"
	return _pick("bed_yes")


func morning_line() -> String:
	var say: Dictionary = person.get("say", {})
	return str(say["morning"]) if say.has("morning") else _pick("morning")


# --- small things

func _raise(by: int) -> void:
	var was: int = trust()
	var now: int = Trust.add(flags, id, by)
	if now != was:
		_does.append({"trust": now})


func _hand_over(item: String) -> void:
	if inventory == null or (inventory.definition(StringName(item)) as Dictionary).is_empty():
		return
	inventory.add(StringName(item), 1)
	_does.append({"gave": item})


func _mark(place: String) -> void:
	var key := StringName("rumour/" + place)
	if not flags.has(key):
		flags.set_flag(key)
		_does.append({"mark": place})


func _has(item: String) -> bool:
	return inventory != null and inventory.count(StringName(item)) > 0


func _name(item: String) -> String:
	var definition: Dictionary = inventory.definition(StringName(item)) if inventory != null else {}
	return str(definition.get("name", item.capitalize()))


func _hour() -> float:
	return float(world.get("hour", 12.0))


func _turn(what: String) -> int:
	var key: String = id + "|" + what
	var at: int = int(_turns.get(key, 0))
	_turns[key] = at + 1
	return at


func _pick(what: String) -> String:
	return _from((Women.common().get("lines", {}) as Dictionary).get(what, []), what)


func _from(lines: Array, what: String) -> String:
	if lines.is_empty():
		return ""
	return str(lines[(absi(hash(id)) + _turn(what)) % lines.size()])


func _join(first: String, second: String) -> String:
	return first if second == "" else (second if first == "" else first + "\n" + second)


func _choice(key: String, menu: Dictionary) -> Dictionary:
	return {"id": key, "text": str(menu.get(key, key.capitalize()))}


func _out(line: String, done: bool = false) -> Dictionary:
	return {"line": line, "choices": [] if done else choices(), "done": done, "does": _does}
