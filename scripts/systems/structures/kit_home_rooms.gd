extends RefCounted
## The furnished room, the kit's last kind (`"kind": "room"`): everything that stands in one room of a home drawn into
## one node with a surface a material, so a home full of things is a few dozen draws and not a few hundred.
##
##   {"kind": "room", "at": [0, 0.12, 0], "far": 26, "params": {"scheme": "rose", "seed": 3,
##       "items": [{"k": "settle", "at": [1.2, 0, -3.1], "yaw": 180, "w": 1.9}, ...]}}
##
## A thing's own keys (w, h, style, ...) are read by the function that draws it. tools/build_homes.py lays the rooms
## out and says where a person may sit, sleep and cook in them.

const Pen := preload("res://scripts/systems/structures/kit_pen.gd")
const Forms := preload("res://scripts/systems/structures/kit_forms.gd")
const Sit := preload("res://scripts/systems/structures/kit_home_sit.gd")
const Deco := preload("res://scripts/systems/structures/kit_home_deco.gd")
const Bed := preload("res://scripts/systems/structures/kit_home_bed.gd")
const Cook := preload("res://scripts/systems/structures/kit_home_cook.gd")
const THINGS: Array[String] = [
	"settle", "armchair", "footstool", "chair", "bench", "table", "sideboard", "desk", "shelves", "rug", "tapestry", "curtains", "candelabra", "vase", "plant", "basket", "side_table",
	"bed", "wardrobe", "clothes_rail", "dressing_table", "tub", "washstand", "towel_rail", "privy", "candles", "screen",
	"cooker", "worktable", "sink", "larder", "herbs", "spinning_wheel", "yarn", "loom", "pegs", "washing_line"]


static func make(kind: String, p: Dictionary, name: String = "") -> Dictionary:
	if kind != "room":
		return {}
	var outside: bool = Pen.KitSkin.deep
	Pen.KitSkin.deep = not bool(p.get("yard", false)) # no moss or rain on what stands indoors
	var n := Pen.new(name, str(p.get("scheme", "rust")), int(p.get("seed", 1)))
	for item: Dictionary in p.get("items", []):
		var at: Array = item.get("at", [0, 0, 0])
		var x := Forms.at(float(at[0]), float(at[1]), float(at[2]), deg_to_rad(Forms.f(item, "yaw", 0.0)))
		n.place(x)
		if not draw(n, str(item.get("k", "")), item):
			push_warning("room %s: nothing is called '%s'" % [name, item.get("k", "")])
		n.done()
	var out: Dictionary = n.piece("room")
	Pen.KitSkin.deep = outside
	return out


static func draw(n: Pen, thing: String, p: Dictionary) -> bool:
	match thing:
		"settle": Sit.settle(n, p)
		"armchair": Sit.armchair(n, p)
		"footstool": Sit.footstool(n, p)
		"chair": Sit.chair(n, p)
		"bench": Sit.bench(n, p)
		"table": Sit.table(n, p)
		"sideboard": Sit.sideboard(n, p)
		"desk": Sit.desk(n, p)
		"shelves": Sit.shelves(n, p)
		"rug": Deco.rug(n, p)
		"tapestry": Deco.tapestry(n, p)
		"curtains": Deco.curtains(n, p)
		"candelabra": Deco.candelabra(n, p)
		"vase": Deco.vase(n, p)
		"plant": Deco.plant(n, p)
		"side_table": Deco.side_table(n, p)
		"basket": Deco.basket(n, p)
		"bed": Bed.bed(n, p)
		"wardrobe": Bed.wardrobe(n, p)
		"clothes_rail": Bed.clothes_rail(n, p)
		"dressing_table": Bed.dressing_table(n, p)
		"tub": Bed.tub(n, p)
		"washstand": Bed.washstand(n, p)
		"towel_rail": Bed.towel_rail(n, p)
		"privy": Bed.privy(n, p)
		"candles": Bed.candles(n, p)
		"screen": Bed.screen(n, p)
		"cooker": Cook.cooker(n, p)
		"worktable": Cook.worktable(n, p)
		"sink": Cook.sink(n, p)
		"larder": Cook.larder(n, p)
		"herbs": Cook.herbs(n, p)
		"spinning_wheel": Cook.spinning_wheel(n, p)
		"yarn": Cook.yarn(n, p)
		"loom": Cook.loom(n, p)
		"pegs": Cook.pegs(n, p)
		"washing_line": Cook.washing_line(n, p)
		_: return false
	return true
