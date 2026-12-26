extends RefCounted
## W24-R. The courting part of a conversation, kept apart from talk.gd (which only asks it): the "Something warmer"
## pages (kind words, coming closer, the two of us), her own story beat by beat, jealousy when another is courted,
## making a home, and what a gift means to her. It answers with a line and adds to the talk's `does`:
## {"heart": level, "up": bool}, {"embrace": "hand|hug|kiss", "line"}, {"walk": id, "line"}, {"evening": id, "line"},
## {"favour": id}, {"warmth": true}, {"lore": title}, {"home": id}, {"home_end": id}, {"family": bool}.
## Only the women of data/women have any of this, and none of it is offered while a child is within earshot: then the
## partner at home speaks of the house alone (h_house: supper, whether to hope for a child, living apart).

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const Trust := preload("res://scripts/systems/people/trust.gd")
const Drawn := preload("res://scripts/systems/romance/drawn_book.gd")
## W27-B: three of them have a long story of their own, told by this in place of the five beats.
const HeartStory := preload("res://scripts/systems/romance/heart_story.gd")
const PAGES: Dictionary = {
	"h_root": ["h_words", "h_near", "h_us"], "h_words": ["compliment", "flirt", "tease"], "h_near": ["hand", "hug", "kiss"],
	"h_us": ["story", "walk", "h_home"], "h_rival": ["honest", "deny"]}
const UP: Dictionary = {"h_words": "h_root", "h_near": "h_root", "h_us": "h_root", "h_home": "h_us", "h_more": "h_home", "h_house": "root"}
const HOUSEHOLD: Array[String] = ["house", "supper", "child", "child_wait", "home_end"]
const ACTS: Array[String] = ["heart", "compliment", "flirt", "tease", "hand", "hug", "kiss", "story", "walk", "evening", "our_home",
		"supper", "child", "child_wait", "home_end", "honest", "deny"]

## The Talk this belongs to (talk.gd): its id, person, flags, inventory and `_does` are used as they are.
var talk: RefCounted:
	get:
		return _of.get_ref() as RefCounted
var _of: WeakRef
## The answer just given ends the conversation (an embrace, a walk, an evening follow).
var done: bool = false
var _rival: String = ""
var tale: HeartStory = HeartStory.new()


func setup(of: RefCounted) -> void:
	_of = weakref(of)
	tale.setup(self)


func _id() -> String:
	return str(talk.get(&"id"))


func _flags() -> Node:
	return talk.get(&"flags") as Node


func level() -> int:
	return Heart.level(_flags(), _id())


## Whether there is anything of the heart to offer here at all.
func open() -> bool:
	return _known() and (not Heart.child_near or _at_home())


func _known() -> bool:
	return _flags() != null and Heart.courtable(_id()) and Women.is_woman(talk.get(&"person")) and Trust.met(_flags(), _id())


func _at_home() -> bool:
	return Heart.partner(_flags()) == _id()


func entry() -> Dictionary:
	return _choice("house" if Heart.child_near else "heart")


func owns(menu: String) -> bool:
	return menu.begins_with("h_")


func takes(what: String) -> bool:
	if tale.known() and tale.takes(what):
		return true
	if not open():
		return false
	var menu: String = str(talk.get(&"_menu"))
	if what == "back":
		return UP.has(menu)
	if Heart.child_near:
		return HOUSEHOLD.has(what)
	if what == "house":
		return false
	return ACTS.has(what) or (what.begins_with("h_") and what != "h_rival")


func choices() -> Array:
	var menu: String = str(talk.get(&"_menu"))
	if menu == HeartStory.PAGE:
		return tale.choices()
	var out: Array = []
	var keys: Array = PAGES.get(menu, [])
	# a child may come in while a page is open: from then on every page is the page of the house
	if Heart.child_near:
		keys = ["supper", "child_wait" if _flags().has(&"family/wanted") else "child", "home_end"]
	elif menu == "h_home":
		keys = ["evening", "supper", "h_more"] if Heart.partner(_flags()) == _id() else ["evening", "our_home"]
	elif menu == "h_more":
		keys = ["child_wait" if _flags().has(&"family/wanted") else "child", "home_end"]
	for key: String in keys:
		out.append(_choice(key))
	if menu != "h_rival":
		out.append(_choice("back"))
	return out


func choose(what: String) -> String:
	done = false
	if tale.known() and tale.takes(what):
		var said: String = tale.choose(what)
		done = tale.done
		return said
	var menu: String = str(talk.get(&"_menu"))
	if what == "back":
		talk.set(&"_menu", UP.get(menu, "root"))
		return ""
	if what == "house":
		talk.set(&"_menu", "h_house")
		return ""
	if what == "heart":
		talk.set(&"_menu", "h_root")
		return ""
	if what.begins_with("h_"):
		talk.set(&"_menu", what)
		return ""
	match what:
		"compliment":
			if Heart.once_today(_flags(), "compliment", _id()):
				_warm(1)
				return _line("compliment")
			return _likes_hint()
		"flirt":
			return _flirt()
		"tease":
			return _tease()
		"hand", "hug":
			return _near(what)
		"kiss":
			return _kiss()
		"story":
			return _story()
		"walk":
			return _walk()
		"evening":
			return _evening()
		"our_home":
			return _home()
		"supper":
			return _supper()
		"child", "child_wait":
			return _child(what == "child")
		"home_end":
			return _home_end()
		"honest", "deny":
			return _answer_rival(what == "honest")
	return ""


## Her first words, or what she has to say before them: about somebody else the player was seen with, or about
## having been left alone for days.
func greeting(line: String) -> String:
	if tale.forgets():
		return tale.morning()
	if not open():
		return line
	var flags: Node = _flags()
	Heart.once_today(flags, "seen", _id())
	if Heart.child_near:
		return _line("greet_home") if Heart.once_today(flags, "greet", _id()) else line
	var prefix: String = "heart/rival/%s/" % _id()
	for flag: StringName in flags.all_flags():
		if String(flag).begins_with(prefix):
			_rival = String(flag).trim_prefix(prefix)
			talk.set(&"_menu", "h_rival")
			return _line("jealous") % str(Women.of(_rival).get("name", "somebody"))
	var cooled := StringName("heart/cooled/" + _id())
	if flags.has(cooled):
		flags.clear_flag(cooled)
		return _line("missed")
	if Heart.partner(flags) == _id() and Heart.once_today(flags, "greet", _id()):
		return _line("greet_home")
	return tale.hail(line)


## What a gift means to her, beyond the thanks talk.gd has already said.
func gifted(item: String) -> String:
	if not open() or Heart.child_near:
		return ""
	if Heart.likes(_id()).has(item):
		if Heart.once_today(_flags(), "gift", _id()):
			_warm(1)
		return _line("gift_liked")
	if Heart.dislike(_id()) == item:
		_warm(-1)
		return _line("gift_disliked")
	return ""


# --- words

func _flirt() -> String:
	var no: String = _gate("flirt")
	if no != "":
		return no
	_flags().set_flag(StringName("wooed/" + _id()))
	_seen_by_rivals()
	if Heart.once_today(_flags(), "flirt", _id()):
		_warm(1)
	return _line("flirt")


func _tease() -> String:
	var no: String = _gate("tease")
	if no != "":
		return no
	# the shy and the warm want to know somebody before they are laughed at
	if level() < Heart.FOND and not ["bold", "wry"].has(Heart.temper(_id())):
		_warm(-1)
		return _line("tease_bad")
	if Heart.once_today(_flags(), "tease", _id()):
		_warm(1)
	return _line("tease")


func _likes_hint() -> String:
	var liked: Array[String] = Heart.likes(_id())
	if liked.size() < 2:
		return _line("again")
	return _line("likes_hint") % [_item(liked[0]), _item(liked[1]), _item(Heart.dislike(_id()))]


# --- nearness

func _near(what: String) -> String:
	var no: String = _gate(what)
	if no != "":
		return no
	_seen_by_rivals()
	if Heart.once_today(_flags(), what, _id()):
		_warm(1)
		if what == "hug":
			_does({"warmth": true})
	done = true
	_does({"embrace": what, "line": _line(what)})
	return ""


func _kiss() -> String:
	var no: String = _gate("kiss")
	if no != "":
		return no
	if not Heart.once_today(_flags(), "kiss", _id()):
		return _line("again")
	_seen_by_rivals()
	_warm(1)
	_does({"favour": _id()})
	done = true
	_does({"embrace": "kiss", "line": _line("kiss")})
	return ""


func _walk() -> String:
	var no: String = _gate("walk")
	if no != "":
		return no
	if not Heart.once_today(_flags(), "walk", _id()):
		return _line("again")
	_warm(1)
	done = true
	_does({"walk": _id(), "line": _line("walk"), "after": _line("walk_after")})
	return ""


func _evening() -> String:
	var no: String = _gate("evening")
	if no != "":
		return no
	done = true
	_does({"evening": _id(), "line": _line("evening"), "after": _line("morning")})
	return ""


# --- her story, and the old ways when there is no more of it for today

func _story() -> String:
	if tale.running():
		return tale.from_menu()
	var flags: Node = _flags()
	var told: int = Heart.beats(flags, _id())
	var beats: Array[String] = Heart.story(_id())
	if told < beats.size() and told < Heart.BEAT_AT.size() and level() >= Heart.BEAT_AT[told] \
			and Heart.once_today(flags, "beat", _id()):
		flags.set_flag(StringName("heart/beat/%s/%d" % [_id(), told + 1]))
		if told == 3:
			talk.call(&"_hand_over", Heart.keepsake(_id()))
		_warm(1)
		return beats[told]
	if not Heart.once_today(flags, "lore", _id()):
		return _line("not_yet")
	var key: String = Heart.next_lore(flags, _id())
	var piece: Dictionary = (Heart.lore().get("pieces", {}) as Dictionary).get(key, {})
	if piece.is_empty():
		return _line("not_yet")
	if not flags.has(StringName("lore/hearth/" + key)):
		flags.set_flag(StringName("lore/hearth/" + key))
		_does({"lore": str(piece.get("title", ""))})
	return str(piece.get("body", ""))


# --- a home, and whether to hope for more

func _home() -> String:
	var flags: Node = _flags()
	var no: String = tale.no_to("home")
	if no != "":
		return no
	var with: String = Heart.partner(flags)
	if with != "" and with != _id():
		return _line("home_taken") % str(Women.of(with).get("name", "another"))
	if level() < Heart.ASK["home"]:
		return _line("home_not_yet")
	if not Heart.family(_id()):
		return _line("home_no")
	Heart.set_partner(flags, _id())
	talk.call(&"_hand_over", str(Heart.data().get("house_ring", "")))
	_does({"heart": Heart.PARTNER, "up": true})
	_does({"home": _id()})
	talk.set(&"_menu", "h_home")
	return _line("home_yes")


func _supper() -> String:
	if Heart.partner(_flags()) != _id():
		return _line("elsewhere")
	if not Heart.once_today(_flags(), "supper", _id()):
		return _line("supper_done")
	var dishes: Array = Heart.data().get("supper", [])
	if not dishes.is_empty():
		talk.call(&"_hand_over", str(dishes[int(talk.call(&"_turn", "h_supper")) % dishes.size()]))
	return _line("supper")


func _child(wanted: bool) -> String:
	var flags: Node = _flags()
	if Heart.partner(flags) != _id():
		return _line("child_not_home")
	if wanted:
		flags.set_flag(&"family/wanted")
	else:
		flags.clear_flag(&"family/wanted")
	_does({"family": wanted})
	return _line("child_yes" if wanted else "child_wait")


func _home_end() -> String:
	if Heart.partner(_flags()) != _id():
		return _line("elsewhere")
	Heart.set_partner(_flags(), "")
	_does({"home_end": _id()})
	talk.set(&"_menu", "root" if Heart.child_near else "h_us")
	return _line("home_end")


# --- somebody else

## Whoever is beloved hears of it when another is courted where people can see.
func _seen_by_rivals() -> void:
	for other: String in Heart.rivals_of(_flags(), _id()):
		_flags().set_flag(StringName("heart/rival/%s/%s" % [other, _id()]))


func _answer_rival(honest: bool) -> String:
	var flags: Node = _flags()
	flags.clear_flag(StringName("heart/rival/%s/%s" % [_id(), _rival]))
	talk.set(&"_menu", "root")
	if honest:
		_warm(-1)
		return _line("honest")
	# she believes it, or she saw for herself: hers to know, drawn once for the two of them
	if absi(hash(_id() + "|" + _rival)) % 2 == 0:
		return _line("deny_ok")
	var at: int = level()
	if at > Heart.FRIEND and at < Heart.PARTNER:
		Heart.set_level(flags, _id(), at - 1)
		_does({"heart": at - 1, "up": false})
	return _line("deny_caught")


# --- small things

## "" when she is fond enough for `what`; else what she says, and a clumsy step back if it was asked far too soon.
func _gate(what: String) -> String:
	var no: String = tale.no_to(what)
	if no != "":
		return no
	var short: int = int(Heart.ASK.get(what, 0)) - level()
	if short <= 0 or Drawn.lets(_flags(), _id(), what): # W33: she has said so herself, before her time
		return ""
	var terms: String = Drawn.refusal(_flags(), _id(), what, _item)
	if terms != "": # W33: no, and what would change it; it costs nothing
		return terms
	if short >= 2:
		_warm(-1)
		return _line("rude")
	return _line("soon")


func _warm(by: int) -> void:
	var change: int = Heart.warm(_flags(), _id(), by)
	if change != 0:
		_does({"heart": level(), "up": change > 0})


func _does(act: Dictionary) -> void:
	(talk.get(&"_does") as Array).append(act)


func _item(item: String) -> String:
	return str(talk.call(&"_name", item)).to_lower()


func _line(key: String) -> String:
	var own: Array = ((Heart.data().get("lines", {}) as Dictionary).get(Heart.temper(_id()), {}) as Dictionary).get(key, [])
	if own.is_empty():
		own = (Heart.data().get("plain", {}) as Dictionary).get(key, [])
	if own.is_empty():
		return ""
	return str(own[(absi(hash(_id())) + int(talk.call(&"_turn", "h_" + key))) % own.size()])


func _choice(key: String) -> Dictionary:
	return {"id": key, "text": str((Heart.data().get("menu", {}) as Dictionary).get(key, key.capitalize()))}
