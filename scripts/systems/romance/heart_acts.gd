extends RefCounted
## W24-R. What the talk panel does about the acts of the heart (talk_heart.gd writes them into `does`): a note for
## the panel's gold line, and what has to wait until the panel has closed (an embrace, a walk, an evening).
## One call from talk_panel.gd, so that file stays as it was but for the asking.

const Heart := preload("res://scripts/systems/romance/heart.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const GROUP := &"heart_life"


## {} when `act` is none of the heart's; else {"note": text} and, for what follows the talk, {"after": Callable}.
static func apply(panel: Node, who: Node3D, act: Dictionary) -> Dictionary:
	var notes: Dictionary = Heart.data().get("notes", {})
	var life: Node = panel.get_tree().get_first_node_in_group(GROUP) if panel != null and panel.is_inside_tree() else null
	if act.has("heart"):
		return {"note": str(notes.get("heart_up" if bool(act.get("up", true)) else "heart_down", "%s")) % Heart.level_name(int(act["heart"]))}
	if act.has("lore"):
		return {"note": str(notes.get("lore", "%s")) % str(act["lore"])}
	if act.has("family"):
		return {"note": str(notes.get("family", "")) if bool(act["family"]) else ""}
	if act.has("home") or act.has("home_end"):
		var key: String = "home" if act.has("home") else "home_end"
		if life != null:
			life.call(&"home_changed")
		return {"note": str(notes.get(key, "%s")) % str(Women.of(str(act[key])).get("name", ""))}
	if act.has("warmth"):
		if life != null:
			life.call(&"warmth")
		return {"note": str(notes.get("warmth", ""))}
	if act.has("favour"):
		return {"note": str(life.call(&"favour", str(act["favour"]))) if life != null else ""}
	if life == null:
		return {"note": ""} if act.has("embrace") or act.has("walk") or act.has("evening") or act.has("bout") else {}
	if act.has("embrace"):
		return {"note": "", "after": Callable(life, &"embrace").bind(who, str(act["embrace"]), str(act.get("line", "")))}
	if act.has("walk"):
		return {"note": "", "after": Callable(life, &"walk").bind(str(act["walk"]), str(act.get("line", "")), str(act.get("after", "")))}
	if act.has("bout"):
		return {"note": "", "after": Callable(life, &"bout").bind(who, str(act["bout"]))}
	if act.has("evening"):
		return {"note": "", "after": Callable(life, &"evening").bind(str(act["evening"]), str(act.get("line", "")), str(act.get("after", "")))}
	return {}


## What stands beside the trust pips: how fond she is, by name, once she is anything at all.
static func pips(flags: Node, id: String) -> String:
	var at: int = Heart.level(flags, id)
	return "   " + Heart.level_name(at) if at > 0 else ""
