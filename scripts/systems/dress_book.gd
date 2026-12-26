extends RefCounted
## Unfolds the dresses of the women of the Vale (data/dresses.json, W23-A) into the `parts` FolkLook wears:
##   {"model", "skin", "hair": colour, "hair_piece", "dress": id, "dye": "#hex", "accent": "#hex", "parts": {laid over}}
## A look without `dress` passes through untouched. Nobody is ever undressed: a dress nobody knows, or pieces the
## body does not own, become the shift, and where there is no shift the old woollen gown.

const BOOK := "res://data/dresses.json"
const WOMAN := "characters/folk_woman.glb"
const NEW := "folk_w_"
## What the old bodies wear for a dress they have no pieces of.
const OLD_GOWN: Array[String] = ["Gown", "Shirt", "Boots"]
const COVERS: Array[String] = ["Top_square", "Top_round", "Top_high", "Top_wrap", "Chemise", "Vestment", "Shift", "Mail", "Gown", "Tunic", "Habit", "Coat", "Jersey", "Smock"]
## Under these the hair is worn as a hat leaves it.
const ON_THE_HEAD: Array[String] = ["Hood", "Scarf", "Straw", "Wide", "Kettle", "Cap"]
## A veil lies on hair, but only on hair that lies close itself.
const UNDER_A_VEIL: Array[String] = ["Bun", "Braid"]
const EYES := {"white": ["blue", "grey", "green", "hazel", "brown"], "brown": ["brown", "hazel", "dark"], "black": ["dark", "brown"], "asian": ["dark", "brown"]}
const NAMED := {"brown": "brown", "blue": "blue", "green": "green", "grey": "grey", "hazel": "hazel", "dark": "dark"}

const GOLD := "#c8983a"
const BINDI := "#4a0c16"

static var _book: Dictionary = {}


static func book() -> Dictionary:
	if _book.is_empty() and FileAccess.file_exists(BOOK):
		_book = JSON.parse_string(FileAccess.get_file_as_string(BOOK))
	return _book


## The model to load for a look: folk_woman until a body of the new ones is built on this machine.
static func model_path(said: String) -> String:
	if said.get_file().begins_with(NEW) and not ResourceLoader.exists("res://assets/models/" + said):
		return WOMAN
	return said


static func is_new(path: String) -> bool:
	return path.get_file().begins_with(NEW)


## -> the look with `parts` in it. `owns` (piece names of the body) decides what can be worn; empty asks nothing.
static func unfold(look: Dictionary, owns: Array = []) -> Dictionary:
	if not look.has("dress"):
		return look
	var dresses: Dictionary = book().get("dresses", {})
	var id: String = str(look["dress"])
	var spec: Dictionary = dresses.get(id, dresses.get("shift", {}))
	var dye := Color(str(look.get("dye", spec.get("dye", "#6a6048"))))
	var accent := Color(str(look.get("accent", spec.get("accent", "#b5aa92"))))
	var parts: Dictionary = _worn(spec, dye, accent)
	for piece: String in look.get("parts", {}):
		parts[piece] = _coloured(look["parts"][piece], dye, accent)
	for piece: String in look.get("jewels", []):
		parts[piece] = {"tint": BINDI if piece == "Bindi" else str(look.get("jewel", GOLD))}
	if not owns.is_empty():
		parts = _only_owned(parts, owns, dresses, dye, accent)
	var hair: String = str(look.get("hair_piece", ""))
	if hair != "":
		if parts.has("Veil") and not UNDER_A_VEIL.has(hair) and (owns.is_empty() or owns.has("Bun")):
			hair = "Bun"
		if (parts.has("Scarf") or parts.has("Hood")) and (owns.is_empty() or owns.has("Bun_low")): # loose hair would come through them
			hair = "Bun"
		if ON_THE_HEAD.any(func(n: String) -> bool: return parts.has(n)) and owns.has(hair + "_low"):
			hair += "_low"
		if owns.is_empty() or owns.has(hair):
			parts[hair] = ""
		else:
			parts["Bob"] = ""
	var out: Dictionary = look.duplicate()
	out["parts"] = parts
	return out


## The sheet of a woman's eyes: `eyes` of the look, else what goes with her skin, always the same for one hair and skin.
static func eyes(look: Dictionary) -> String:
	var said: String = str(look.get("eyes", ""))
	if said.begins_with("w_"):
		return "Eyes_" + said
	if NAMED.has(said):
		return "Eyes_w_" + str(NAMED[said])
	var kind: String = str(book().get("skins", {}).get(str(look.get("skin", "")), "white"))
	var choice: Array = EYES[kind]
	return "Eyes_w_" + str(choice[absi(hash(str(look.get("hair", "")) + str(look.get("skin", "")))) % choice.size()])


static func _worn(spec: Dictionary, dye: Color, accent: Color) -> Dictionary:
	var out: Dictionary = {}
	for piece: String in spec.get("parts", {}):
		out[piece] = _coloured(spec["parts"][piece], dye, accent)
	return out


static func _only_owned(parts: Dictionary, owns: Array, dresses: Dictionary, dye: Color, accent: Color) -> Dictionary:
	var out: Dictionary = {}
	for piece: String in parts:
		if owns.has(piece):
			out[piece] = parts[piece]
	if COVERS.any(func(n: String) -> bool: return out.has(n)):
		return out
	if owns.has("Shift"):
		out.merge(_worn(dresses.get("shift", {}), dye, accent))
		return out
	for piece: String in OLD_GOWN:
		out[piece] = {"tint": "#%s" % (dye if piece == "Gown" else (accent if piece == "Shirt" else Color("#33271d"))).to_html(false)}
	return out


# Every colour word of a piece turned into a colour.
static func _coloured(said: Variant, dye: Color, accent: Color) -> Variant:
	if not said is Dictionary:
		return _word(str(said), dye, accent)
	var out: Dictionary = (said as Dictionary).duplicate()
	for key: String in ["tint", "second", "trim_tint"]:
		if out.has(key):
			out[key] = _word(str(out[key]), dye, accent)
	return out


static func _word(said: String, dye: Color, accent: Color) -> String:
	var colour: Color
	match said:
		"dye": colour = dye
		"dye dark": colour = Color.from_hsv(dye.h, minf(dye.s * 1.05, 1.0), dye.v * 0.68)
		"dye pale": colour = Color.from_hsv(dye.h, dye.s * 0.62, minf(dye.v * 1.35, 0.9))
		"accent": colour = accent
		"accent dark": colour = Color.from_hsv(accent.h, accent.s, accent.v * 0.68)
		_: return said
	return "#" + colour.to_html(false)
