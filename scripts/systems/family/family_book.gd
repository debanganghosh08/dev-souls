extends RefCounted
## W24-F. The book of the player's House: who belongs to it and what the days bring, read from flags alone so a save
## needs no new field (data/family.json says which). Pure: it knows no node but the Flags it is handed.
##   family/day/<n>                  the day of the House, one at a time; it turns over when the clock passes dawn
##   family/next_day/<n>             the dawn a hoped-for child is born at, one at a time
##   child/<n>                       the n-th child is born (W24's shared flag); count_with_prefix("child/") is how many
##   family/child/<n>/born/<day>     ...on this day, and
##   family/child/<n>/of/<id>        ...of this mother: her id stays here when she is no partner any more
##   house/named, house/named/<k>    the player gave the House one of the names of the book
##   house/banner/<k>                and one of its banners
## A child is only ever family. Nothing here knows of courting, and a child has no talk, gift or touch of any kind.
## There is no wedding and no must: a child is born only to a partner who is willing (`"family": true` on her, or
## W24-R's list), only while the player's own choice `family/wanted` stands, at most one in seven days, six in all.

const PATH := "res://data/family.json"
const ROMANCE := "res://data/romance.json"
const Women := preload("res://scripts/systems/people/women.gd")
const WANTED := &"family/wanted"
const NAMED := &"house/named"

static var _data: Dictionary = {}
static var _willing: Array = []
static var _asked: bool = false


static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(PATH):
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data


static func rule(name: String) -> float:
	return float((data().get("rules", {}) as Dictionary).get(name, 0.0))


static func text(key: String) -> String:
	return str((data().get("text", {}) as Dictionary).get(key, key))


# --- flags that hold a number or a word, one at a time

static func one(flags: Node, prefix: String) -> String:
	if flags == null:
		return ""
	for flag: StringName in flags.all_flags():
		var said: String = String(flag)
		if said.begins_with(prefix) and not said.trim_prefix(prefix).contains("/"):
			return said.trim_prefix(prefix)
	return ""


static func number(flags: Node, prefix: String, none: int = -1) -> int:
	var said: String = one(flags, prefix)
	return int(said) if said.is_valid_int() else none


static func put(flags: Node, prefix: String, value: String) -> void:
	if flags == null:
		return
	var was: String = one(flags, prefix)
	if was == value:
		return
	if was != "":
		flags.clear_flag(StringName(prefix + was))
	if value != "":
		flags.set_flag(StringName(prefix + value))


# --- days

static func day(flags: Node) -> int:
	return number(flags, "family/day/", 0)


static func next_day(flags: Node) -> int:
	return number(flags, "family/next_day/")


## Whether the clock went past dawn between two readings, by a tick or by a night's sleep.
static func crossed_dawn(before: float, now: float) -> bool:
	if before < 0.0 or is_equal_approx(before, now):
		return false
	var dawn: float = rule("dawn")
	return fposmod(dawn - before, 24.0) <= fposmod(now - before, 24.0) and fposmod(dawn - before, 24.0) > 0.0


# --- who

static func partner(flags: Node) -> String:
	return one(flags, "partner/")


## Only some women would raise a child, and none is asked twice by this book: the choice is the player's and hers.
static func willing(id: String) -> bool:
	if bool(Women.of(id).get("family", false)):
		return true
	if not _asked:
		_asked = true
		if FileAccess.file_exists(ROMANCE):
			var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROMANCE))
			if read is Dictionary and (read as Dictionary).get("family", []) is Array:
				_willing = (read as Dictionary)["family"]
	return _willing.has(id)


static func count(flags: Node) -> int:
	var n: int = 0
	while flags != null and flags.has(StringName("child/%d" % (n + 1))):
		n += 1
	return n


static func born_on(flags: Node, n: int) -> int:
	return number(flags, "family/child/%d/born/" % n, 0)


static func mother_of(flags: Node, n: int) -> String:
	return one(flags, "family/child/%d/of/" % n)


## Every child of the House, eldest first: {n, mother, born, age (days), stage "babe"|"child", girl, name, build,
## outfit, look (as FolkLook reads one), size}. Names are never shared between brothers and sisters.
static func children(flags: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var taken: Array[String] = []
	var today: int = day(flags)
	for n: int in range(1, count(flags) + 1):
		var child: Dictionary = draw(mother_of(flags, n), n, taken)
		child["born"] = born_on(flags, n)
		child["age"] = maxi(today - int(child["born"]), 0)
		child["stage"] = "babe" if int(child["age"]) < int(rule("babe_days")) else "child"
		var grow: Array = data().get("grow", [0.9, 1.0])
		var grown: float = clampf((float(child["age"]) - rule("babe_days")) / maxf(rule("grown_days"), 1.0), 0.0, 1.0)
		child["size"] = lerpf(float(grow[0]), float(grow[1]), grown)
		taken.append(str(child["name"]))
		out.append(child)
	return out


## The child a mother's id and its number give, always the same one. `taken`: names its elder siblings have.
static func draw(mother: String, n: int, taken: Array[String] = []) -> Dictionary:
	var book: Dictionary = data()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [mother, n])
	var girl: bool = rng.randf() < 0.5
	var sex: String = "girl" if girl else "boy"
	var names: Array = book.get("girls" if girl else "boys", ["Child"])
	var at: int = rng.randi() % names.size()
	for _k: int in names.size():
		if not taken.has(str(names[at])):
			break
		at = (at + 1) % names.size()
	var builds: Array = (book.get("builds", {}) as Dictionary).keys()
	var build: String = str(builds[rng.randi() % builds.size()]) if not builds.is_empty() else ""
	var fitting: Array = []
	for id: String in book.get("outfits", {}):
		if (book["outfits"][id].get("for", []) as Array).has(sex):
			fitting.append(id)
	var outfit: String = str(fitting[rng.randi() % fitting.size()]) if not fitting.is_empty() else ""
	var hers: Dictionary = Women.of(mother).get("look", {})
	var skin: String = str(hers.get("skin", "w_fair"))
	skin = str((book.get("young_skin", {}) as Dictionary).get(skin, skin))
	if rng.randf() < 0.5: # the other half of the child is the player's
		skin = str((book.get("toward_player", {}) as Dictionary).get(skin, skin))
	var player: Dictionary = book.get("player", {})
	var hair := Color(str(hers.get("hair", player.get("hair", "#3a2c20"))))
	if (book.get("grey_hair", []) as Array).has(str(hers.get("hair", ""))): # her youth's colour is not known: the player's
		hair = Color(str(player.get("hair", "#3a2c20")))
	hair = hair.lerp(Color(str(player.get("hair", "#3a2c20"))), rng.randf() * 0.6)
	var curly: bool = (book.get("curly_skins", []) as Array).has(skin)
	var pieces: Array = (book.get("curly_hair" if curly else "hair", {}) as Dictionary).get(sex, ["Short"])
	var piece: String = str(pieces[rng.randi() % pieces.size()])
	var dyes: Array = book.get("dyes", ["#6a6048"])
	var linens: Array = book.get("linens", ["#b5aa92"])
	var dye: String = str(dyes[rng.randi() % dyes.size()])
	var linen: String = str(linens[rng.randi() % linens.size()])
	var parts: Dictionary = {}
	var cut: Dictionary = (book.get("outfits", {}) as Dictionary).get(outfit, {}).get("parts", {})
	for name: String in cut:
		parts[name] = _coloured(cut[name], dye, linen)
	parts[piece] = ""
	var model: String = str((book.get("builds", {}) as Dictionary).get(build, {}).get("model", ""))
	return {"n": n, "mother": mother, "girl": girl, "name": str(names[at]), "build": build, "outfit": outfit, "hair_piece": piece,
			"look": {"model": model, "skin": skin, "hair": "#" + hair.to_html(false), "parts": parts, "grime": 0.08}}


static func _coloured(said: Variant, dye: String, linen: String) -> Variant:
	if said is Dictionary:
		var out: Dictionary = (said as Dictionary).duplicate()
		for key: String in ["tint", "second"]:
			if out.has(key):
				out[key] = _coloured(out[key], dye, linen)
		return out
	return dye if str(said) == "dye" else (linen if str(said) == "linen" else str(said))


static func kin(flags: Node) -> Array[String]:
	var out: Array[String] = []
	if flags == null:
		return out
	for flag: StringName in flags.all_flags():
		if String(flag).begins_with("kin/"):
			out.append(String(flag).trim_prefix("kin/"))
	return out


## There is a House once somebody has made her home with the player, and for as long as a child of it lives there.
static func founded(flags: Node) -> bool:
	return flags != null and (partner(flags) != "" or count(flags) > 0 or flags.has(NAMED))


# --- the turn of the day

## Whether a child may be hoped for now: her, the player's choice, her own will, and room in the house.
static func hoped(flags: Node) -> bool:
	var with: String = partner(flags)
	return with != "" and flags.has(WANTED) and willing(with) and count(flags) < int(rule("most"))


## Sets or drops the dawn a child is waited for. Called at every dawn and whenever a flag of it changes.
static func plan(flags: Node) -> void:
	if flags == null:
		return
	if not hoped(flags):
		put(flags, "family/next_day/", "")
		return
	if next_day(flags) >= 0:
		return
	var today: int = day(flags)
	var due: int = today + int(rule("wait_days"))
	var born: int = count(flags)
	if born > 0:
		due = maxi(due, born_on(flags, born) + int(rule("between_births")))
	put(flags, "family/next_day/", str(due))


## The clock passed dawn: the day of the House turns. -> {"born": child} when one came with it, and "grown": [child, ...]
## for whoever left the cradle. The wish is spent with the birth: another child is another choice.
static func dawn(flags: Node) -> Dictionary:
	var out: Dictionary = {}
	if flags == null:
		return out
	var today: int = day(flags) + 1
	put(flags, "family/day/", str(today))
	plan(flags)
	var due: int = next_day(flags)
	if due >= 0 and today >= due and hoped(flags):
		var n: int = count(flags) + 1
		flags.set_flag(StringName("child/%d" % n))
		flags.set_flag(StringName("family/child/%d/born/%d" % [n, today]))
		flags.set_flag(StringName("family/child/%d/of/%s" % [n, partner(flags)]))
		put(flags, "family/next_day/", "")
		flags.clear_flag(WANTED)
		out["born"] = children(flags)[n - 1]
	var grown: Array = []
	for child: Dictionary in children(flags):
		if int(child["age"]) == int(rule("babe_days")):
			grown.append(child)
	if not grown.is_empty():
		out["grown"] = grown
	return out


# --- the House's name and banner

static func house_name(flags: Node) -> String:
	var house: Dictionary = data().get("house", {})
	var names: Array = house.get("names", ["House"])
	return str(names[clampi(number(flags, "house/named/", int(house.get("default", 0))), 0, names.size() - 1)])


static func banner(flags: Node) -> Dictionary:
	var all: Array = (data().get("house", {}) as Dictionary).get("banners", [{}])
	return all[clampi(number(flags, "house/banner/", 0), 0, all.size() - 1)]


## The player gives the House the next name of the book (a save holds flags, not text).
static func rename(flags: Node, step: int = 1) -> String:
	var house: Dictionary = data().get("house", {})
	var names: Array = house.get("names", ["House"])
	var now: int = posmod(number(flags, "house/named/", int(house.get("default", 0))) + step, names.size())
	put(flags, "house/named/", str(now))
	flags.set_flag(NAMED)
	return str(names[now])


static func next_banner(flags: Node, step: int = 1) -> Dictionary:
	var all: Array = (data().get("house", {}) as Dictionary).get("banners", [{}])
	put(flags, "house/banner/", str(posmod(number(flags, "house/banner/", 0) + step, all.size())))
	return banner(flags)


# --- the House page

static func person_name(id: String) -> String:
	return str(Women.of(id).get("name", id.capitalize()))


## What the House page shows, as lines: {"title", "day", "rows": [[heading or "", line], ...], "next": [line, ...]}.
static func tree(flags: Node) -> Dictionary:
	var rows: Array = []
	if not founded(flags):
		return {"title": text("title_none"), "day": "", "rows": [["", text("none")]], "next": [], "founded": false}
	rows.append(["", text("you")])
	var with: String = partner(flags)
	rows.append(["", text("partner") % person_name(with) if with != "" else text("partner_none")])
	var young: Array[Dictionary] = children(flags)
	rows.append([text("children"), text("no_children") if young.is_empty() else ""])
	for child: Dictionary in young:
		var line: String
		if child["stage"] == "babe":
			line = text("babe") % [child["name"], int(child["age"]) + 1]
		else:
			line = text("child") % [child["name"], text("daughter" if child["girl"] else "son"), int(child["age"]) + 1]
		if str(child["mother"]) != with and str(child["mother"]) != "":
			line += ", " + text("mother") % person_name(str(child["mother"]))
		rows.append(["", line])
	var guests: Array[String] = kin(flags)
	if not guests.is_empty():
		rows.append([text("kin"), ""])
		for id: String in guests:
			rows.append(["", text("kin_row") % person_name(id)])
	return {"title": house_name(flags), "day": text("day") % maxi(day(flags), 1), "rows": rows, "next": coming(flags), "founded": true,
			"banner": banner(flags)}


## What is waited for, soonest first.
static func coming(flags: Node) -> Array:
	var out: Array = []
	var today: int = day(flags)
	for child: Dictionary in children(flags):
		if child["stage"] == "babe":
			out.append(text("next_grows") % [child["name"], when(int(child["born"]) + int(rule("babe_days")) - today)])
	var due: int = next_day(flags)
	if due >= 0 and hoped(flags):
		out.append(text("next_birth") % when(due - today))
	if out.is_empty():
		out.append(text("next_none"))
	return out


static func when(days: int) -> String:
	if days <= 0:
		return text("today")
	return text("tomorrow") if days == 1 else text("in_days") % days
