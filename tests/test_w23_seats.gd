extends "res://tests/test_case.gd"
## Nobody sits in a skirt that has no seated shape (W23-A). The knee skirt, the knit dress and the shirt dress hang as for
## a standing woman: until they carry the shape "Sit", as the draped skirts do, no woman who wears one takes a sitting place.

const Women := preload("res://scripts/systems/people/women.gd")
const Wear := preload("res://scripts/systems/modern_wear.gd")
const STANDING: Array[String] = ["M_Kneeskirt", "M_Knitdress", "M_Shirtdress"]
const SEATED: Array[String] = ["Sit", "Sit_Talk", "ual/Sit", "ual/Sit_Talk"]
## Who may play a seated clip from code: the player's own chair, and the benches of data/couples.json, which are read below.
const MAY_SEAT: Array[String] = ["sit_pose.gd", "couple.gd"]


## Whether `said` holds a seated clip or a seat of its own, however deep. A spoken line that begins with "Sit" is none.
static func _seated(said: Variant) -> bool:
	if said is Dictionary:
		var row: Dictionary = said
		return str(row.get("seat", "")) != "" or row.values().any(_seated)
	if said is Array:
		return (said as Array).any(_seated)
	return said is String and SEATED.has(said)


static func _pieces_of(outfit: String) -> Dictionary:
	return ((Wear.book().get("dresses", {}) as Dictionary).get(outfit, {}) as Dictionary).get("parts", {})


## The pieces of `outfit` that would have to be sat in as they hang; `body`: "slim" and so on.
static func _stiff(outfit: String, body: String) -> Array[String]:
	var out: Array[String] = []
	var path: String = "res://assets/models/modern/%s.glb" % body
	var built: Dictionary = Wear._pieces(path) if ResourceLoader.exists(path) else {}
	for piece: String in STANDING:
		if not _pieces_of(outfit).has(piece):
			continue
		var mesh: ArrayMesh = (built[piece] as Dictionary)["mesh"] as ArrayMesh if built.has(piece) else null
		var bends: bool = mesh != null and range(mesh.get_blend_shape_count()).any(func(k: int) -> bool: return mesh.get_blend_shape_name(k) == &"Sit")
		if not bends:
			out.append(piece)
	return out


## Every outfit a woman may have on, on any day, at the water or not.
static func _outfits(id: String, look: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var rows: Array = [look, (Wear.who().get("women", {}) as Dictionary).get(id, {})]
	rows.append_array((Wear.who().get("named", {}) as Dictionary).get(id, []))
	for row: Dictionary in rows:
		for outfit: String in [str(row.get("modern", "")), str(row.get("outfit", "")), str((row.get("swim", {}) as Dictionary).get("outfit", ""))]:
			if outfit != "" and not out.has(outfit):
				out.append(outfit)
	return out


## -> {who: [her entry, her look]}: the women of the villages, whoever stands about, and the couples on a bench.
static func _everybody() -> Dictionary:
	var out: Dictionary = {}
	for id: String in Women.all():
		out[id] = [Women.of(id), Women.of(id).get("look", {})]
	var others: Dictionary = EnemyTable.read("res://data/npcs.json").get("people", {})
	for id: String in others:
		out["npc " + id] = [others[id], (others[id] as Dictionary).get("look", {})]
	var pairs: Dictionary = EnemyTable.read("res://data/couples.json").get("pairs", {})
	for id: String in pairs:
		for one: Dictionary in (pairs[id] as Dictionary)["two"]:
			out["couple " + id + " " + str(one["name"])] = [{"idle": ["Sit"]} if str(pairs[id]["kind"]) == "bench" else {}, one["look"]]
	return out


func test_nobody_sits_in_a_skirt_that_only_hangs() -> void:
	var wearers: int = 0
	var sitters: int = 0
	var wrong: Array[String] = []
	var all: Dictionary = _everybody()
	for id: String in all:
		var look: Dictionary = all[id][1]
		var sits: bool = _seated(all[id][0])
		sitters += 1 if sits else 0
		for outfit: String in _outfits(id, look):
			var stiff: Array[String] = _stiff(outfit, Wear.body_of(look))
			wearers += 1 if not stiff.is_empty() else 0
			if sits and not stiff.is_empty():
				wrong.append("%s in %s" % [id, ", ".join(stiff)])
	print("    %d people read, %d of them sit, %d outfits hang for standing only" % [all.size(), sitters, wearers])
	assert_eq(", ".join(wrong), "", "who sits in a skirt without a seated shape")
	assert_true(all.size() > 139 and sitters > 0, "the villages and the sitters are really read")


## The outfits of these three are known by their pieces, so a new outfit with one of them is held as well.
func test_the_three_are_in_the_book_and_a_sitter_would_be_found() -> void:
	var dresses: Dictionary = Wear.book().get("dresses", {})
	for piece: String in STANDING:
		assert_true(dresses.keys().any(func(id: String) -> bool: return _pieces_of(id).has(piece)), "%s is worn in some outfit" % piece)
	assert_true(_seated({"day": [[6.0, [[1.0, 2.0, "Stand", 9.0], [1.0, 2.0, "Sit_Talk", 30.0]]]]}), "a seated stop of a day is found")
	assert_true(_seated({"seat": "res://stool.gltf"}), "and a seat of her own")
	assert_false(_seated({"idle": ["Stand"], "lines": ["Sit down, you have not."]}), "but no spoken line")


## A new script that seats people has to be read by the test above first.
func test_no_other_script_seats_anybody() -> void:
	var found: Array[String] = []
	var open: Array[String] = ["res://scripts"]
	while not open.is_empty():
		var dir: String = open.pop_back()
		for sub: String in DirAccess.get_directories_at(dir):
			open.append(dir.path_join(sub))
		for file: String in DirAccess.get_files_at(dir):
			if not file.ends_with(".gd") or MAY_SEAT.has(file):
				continue
			var source: String = FileAccess.get_file_as_string(dir.path_join(file))
			for clip: String in SEATED:
				if (file != "neat_legs.gd" or clip != "Sit") and source.contains("\"%s\"" % clip): # there it is the name of the shape
					found.append("%s: %s" % [file, clip])
	assert_eq(", ".join(found), "", "scripts that name a seated clip")
