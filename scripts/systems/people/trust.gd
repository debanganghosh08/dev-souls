extends RefCounted
## W23-B. How well somebody knows the player, 0 to 5, kept as flags so that the save holds it without a new field:
## `trust/<id>/<n>` (one at a time), `met/<id>`, `story/<id>/<n>`, and `today/<what>/<id>` for what may happen once
## a day, wiped when the clock passes dawn (People does that).

const MAX := 5
const DAWN := 5.0


static func level(flags: Node, id: String) -> int:
	if flags == null:
		return 0
	for n: int in range(MAX, 0, -1):
		if flags.has(StringName("trust/%s/%d" % [id, n])):
			return n
	return 0


static func set_level(flags: Node, id: String, to: int) -> void:
	if flags == null:
		return
	var was: int = level(flags, id)
	var now: int = clampi(to, 0, MAX)
	if was == now:
		return
	if was > 0:
		flags.clear_flag(StringName("trust/%s/%d" % [id, was]))
	if now > 0:
		flags.set_flag(StringName("trust/%s/%d" % [id, now]))


static func add(flags: Node, id: String, by: int = 1) -> int:
	set_level(flags, id, level(flags, id) + by)
	return level(flags, id)


static func met(flags: Node, id: String) -> bool:
	return flags != null and flags.has(StringName("met/" + id))


## True the first time it is asked on a day, and remembers that it was.
static func once_today(flags: Node, what: String, id: String) -> bool:
	if flags == null:
		return true
	var key := StringName("today/%s/%s" % [what, id])
	if flags.has(key):
		return false
	flags.set_flag(key)
	return true


static func new_day(flags: Node) -> void:
	if flags == null:
		return
	for flag: StringName in flags.all_flags():
		if String(flag).begins_with("today/"):
			flags.clear_flag(flag)


## Whether the clock went past dawn between two readings, by a tick or by a rest.
static func crossed_dawn(before: float, now: float) -> bool:
	if before < 0.0 or is_equal_approx(before, now):
		return false
	return fposmod(DAWN - before, 24.0) <= fposmod(now - before, 24.0) and fposmod(DAWN - before, 24.0) > 0.0


static func step(flags: Node, id: String) -> int:
	var at: int = 0
	while flags != null and flags.has(StringName("story/%s/%d" % [id, at + 1])):
		at += 1
	return at


static func companion(flags: Node) -> String:
	if flags == null:
		return ""
	for flag: StringName in flags.all_flags():
		if String(flag).begins_with("companion/"):
			return String(flag).trim_prefix("companion/")
	return ""


static func set_companion(flags: Node, id: String) -> void:
	if flags == null:
		return
	var was: String = companion(flags)
	if was == id:
		return
	if was != "":
		flags.clear_flag(StringName("companion/" + was))
	if id != "":
		flags.set_flag(StringName("companion/" + id))
