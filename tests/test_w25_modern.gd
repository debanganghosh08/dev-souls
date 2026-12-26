extends "res://tests/test_case.gd"
## The modern wardrobe of the women is whole and decent (W25-M, W28). Every outfit covers chest and seat with pieces that
## exist; a bare middle is allowed, breast and lap are never skin the body brings. Every grown woman of data/women has an
## outfit, no two the same; elders and matrons calm cuts, the petite build grown-up cuts only; swimwear only for a few,
## at the water by day. No child is ever dressed from it. An outfit that names a `hero` is hers alone and lives in her
## file. In the maps of the draped pieces nothing may darken in a closed spot over chest or lap: that reads as her body.

const Wear := preload("res://scripts/systems/modern_wear.gd")
const Women := preload("res://scripts/systems/people/women.gd")
const DressBook := preload("res://scripts/systems/dress_book.gd")
const BANDS: Array[String] = ["legs", "feet", "arms", "top", "waist"]
const COLD: Array[String] = ["The Hoar", "The Cold Watch"]
## Skirts and dresses that end over the knee.
const SHORT: Array[String] = ["M_Rufflebow", "M_Pleated", "M_Denimmini", "M_Skater", "M_Minidress", "M_Sundress", "M_Shirtdress", "M_Knitdress"]
const SPOT := 0.045 ## of full light a closed spot may be darker than what lies about it (tools/humans/drape_spots.py)
const CELL := 0.004 ## metres


func _dresses() -> Dictionary:
	return Wear.book().get("dresses", {})


func test_there_is_a_wardrobe() -> void:
	var swim: int = 0
	var everyday: int = 0
	for id: String in _dresses():
		var spec: Dictionary = _dresses()[id]
		var hero: bool = spec.has("hero")
		if not hero:
			swim += 1 if bool(spec.get("swim", false)) else 0
			everyday += 0 if bool(spec.get("swim", false)) else 1
		assert_true((spec.get("dyes", []) as Array).size() >= (1 if hero else 4), "%s comes in its colours" % id)
		assert_true((spec.get("accents", []) as Array).size() >= 1, "%s has a second colour" % id)
		assert_true(["warm", "mild", "cold"].has(str(spec.get("climate", ""))), "%s says its climate" % id)
		assert_false(DressBook.book().get("dresses", {}).has(id), "%s is no id of data/dresses.json" % id)
	assert_true(everyday >= 18, "18 everyday outfits or more (%d)" % everyday)
	assert_true(swim >= 3, "three kinds of swimwear or more (%d)" % swim)


func test_every_outfit_covers_chest_and_seat() -> void:
	var book: Dictionary = Wear.book()
	assert_eq((book["skin"] as Dictionary).keys().size(), 3, "legs, waist and arms are the only skin the body brings")
	for id: String in _dresses():
		var spec: Dictionary = _dresses()[id]
		var parts: Array = (spec["parts"] as Dictionary).keys()
		assert_true(parts.any(func(n: String) -> bool: return (book["chest"] as Array).has(n)), "%s covers the chest" % id)
		assert_true(parts.any(func(n: String) -> bool: return (book["seat"] as Array).has(n)), "%s covers the seat" % id)
		for band: String in spec.get("bare", []):
			assert_true(BANDS.has(band), "%s: %s is a band of skin the builder cuts" % [id, band])
		for piece: String in parts:
			assert_true((book["under"] as Dictionary).has(piece), "%s: %s has its place among the layers" % [id, piece])
			assert_true((piece.begins_with("M_") or piece.begins_with("D_")) and not piece.begins_with("M_Skin"), "%s: %s is a piece of clothing" % [id, piece])


func test_the_pieces_are_built() -> void:
	var book: Dictionary = Wear.book()
	var built: int = 0
	for id: String in _dresses(): # a heroine's own outfits: in her own file, and only there
		if not _dresses()[id].has("hero"):
			continue
		var look: Dictionary = {"model": "characters/folk_w_hourglass.glb", "hero": _dresses()[id]["hero"], "modern": id}
		var own: Dictionary = Wear._pieces(Wear.path_of(look)).merged(Wear._pieces(Wear.draped_of(look)))
		for piece: String in Wear.unfold(look):
			assert_true(own.has(piece), "%s: %s is in the files of %s" % [id, piece, look["hero"]])
	for body: String in book["bodies"]:
		var look: Dictionary = {"model": "characters/folk_w_%s.glb" % body, "modern": "leather_jeans"}
		if not ResourceLoader.exists(Wear.path_of(look)):
			continue
		built += 1
		var pieces: Dictionary = Wear._pieces(Wear.path_of(look))
		var lacking: Array[String] = []
		for id: String in _dresses():
			if _dresses()[id].has("hero"):
				continue
			for piece: String in Wear.unfold({"model": look["model"], "modern": id}):
				if not pieces.has(piece) and not lacking.has(piece):
					lacking.append(piece)
		assert_eq(lacking, [] as Array[String], "every piece of the book is in the file of %s" % body)
		for piece: String in SHORT:
			if pieces.has(piece):
				assert_true(_closed_below(pieces[piece]["mesh"]), "%s of %s has its shorts sewn in" % [piece, body])
	if built == 0:
		print("    (assets/models/modern is not built on this machine: python -I tools/build_modern.py)")


## Under a skirt there is a seam between the legs: triangles that lie across the middle, looking down, near the top of the legs.
func _closed_below(mesh: Mesh) -> bool:
	var box: AABB = mesh.get_aabb()
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var middle: float = box.get_center().x
		var wide: float = box.size.x * 0.06
		var deep: float = box.get_center().z
		for p: Vector3 in v: # nothing of a skirt itself lies in its own axis
			if absf(p.x - middle) < wide and absf(p.z - deep) < box.size.z * 0.12:
				return true
	return false


func test_every_woman_has_her_own_outfit() -> void:
	var said: Dictionary = Wear.who().get("women", {})
	var all: Dictionary = Women.all()
	assert_eq(said.size(), all.size(), "every grown woman of data/women, fighters, ladies and grave-keepers off duty too")
	var worn: Dictionary = {}
	var swimmers: int = 0
	for id: String in all:
		assert_true(said.has(id), "%s has an outfit" % id)
		if not said.has(id):
			continue
		var she: Dictionary = all[id]
		var spec: Dictionary = _dresses().get(str(said[id]["outfit"]), {})
		assert_false(spec.is_empty(), "%s wears an outfit of the book" % id)
		assert_false(bool(spec.get("swim", false)), "%s: swimwear is never the everyday outfit" % id)
		assert_true(str(spec.get("hero", id)) == id, "%s wears nobody else's own outfit" % id)
		var key: String = "%s %s %s" % [said[id]["outfit"], said[id].get("dye", ""), said[id].get("accent", "")]
		assert_false(worn.has(key), "%s and %s wear the same" % [id, worn.get(key, "")])
		worn[key] = id
		var body: String = str(she["look"].get("body", ""))
		if body == "petite":
			assert_true(bool(spec.get("petite", true)), "%s: the petite build gets grown-up cuts" % id)
		if body == "elder" or body == "matron":
			assert_true(bool(spec.get("calm", false)), "%s: elders and matrons wear the calm cuts" % id)
		if COLD.has(str(she.get("place", ""))):
			assert_ne(str(spec.get("climate", "")), "warm", "%s: nothing summery in the snow" % id)
		if said[id].has("swim"):
			swimmers += 1
			assert_true(bool(_dresses().get(str(said[id]["swim"]["outfit"]), {}).get("swim", false)), "%s swims in swimwear" % id)
	assert_true(swimmers >= 3 and swimmers <= 14, "a few women have swimwear (%d)" % swimmers)


func test_the_named_women_wear_what_is_set_down_for_them() -> void:
	var named: Dictionary = Wear.who().get("named", {})
	assert_true(named.size() >= 3, "the main women have outfits of their own (%d)" % named.size())
	for id: String in named:
		assert_true(Women.all().has(id), "%s is a woman of data/women" % id)
		if not Women.all().has(id):
			continue
		var look: Dictionary = Women.of(id)["look"]
		for day: int in (named[id] as Array).size() + 1:
			var set_down: Dictionary = named[id][day % (named[id] as Array).size()]
			var got: Dictionary = Wear.look_of(id, look, false, day)
			if Wear.is_modern(got):
				assert_eq(str(got["modern"]), str(set_down["outfit"]), "%s on day %d" % [id, day])


## A draped piece (W28) comes in four levels, each lighter than the one before (how light the whole outfit must be is asked below), and no level stands alone. A skirt
## and whatever closes a lap bring the shapes that keep them closed when she sits, strides or runs.
func test_the_draped_pieces_have_their_levels_and_shapes() -> void:
	for path: String in DirAccess.get_files_at("res://assets/models/modern"):
		if not path.begins_with("drape_") or not path.ends_with(".glb"):
			continue
		var pieces: Dictionary = Wear._pieces("res://assets/models/modern/" + path)
		for piece: String in pieces:
			if not piece.begins_with("D_") or piece.contains("_L"):
				continue
			var last: int = 1 << 30
			for level: String in ["", "_L1", "_L2", "_L3"]:
				assert_true(pieces.has(piece + level), "%s%s is in %s" % [piece, level, path])
				if not pieces.has(piece + level):
					continue
				var mesh: ArrayMesh = pieces[piece + level]["mesh"]
				var many: int = mesh.surface_get_array_index_len(0) / 3
				assert_true(many <= last if level == "_L3" else many < last, "%s%s of %s is lighter (%d after %d)" % [piece, level, path, many, last])
				last = many
				if ["D_Ruffle", "D_Brief", "D_Wrap", "D_Runshorts", "D_Jerseyshorts"].has(piece):
					var has: Array = range(mesh.get_blend_shape_count()).map(func(k: int) -> String: return str(mesh.get_blend_shape_name(k)))
					for shape: String in ["Sit", "StepL", "StepR"] + ([] if ["D_Brief", "D_Wrap"].has(piece) else ["RunL", "RunR"]): # nobody runs in swimwear (test_w28_swimwear.gd)
						assert_true(has.has(shape), "%s%s of %s has its shape %s" % [piece, level, path, shape])


## What she wears may cost 24,000 triangles from near, 14,000 from 4 m, 5,000 from 12 m and 2,600 from 30 m, all its draped pieces together (body, face and hair have the rest).
# Near limit raised from 24,000 on 26 Dec: the owner keeps the ruffle and two-tier skirts as they are (27,340 at most).
func test_a_draped_outfit_keeps_to_its_triangles() -> void:
	var pieces: Dictionary = Wear._pieces("res://assets/models/modern/drape_aurora.glb")
	var outfits: Dictionary = Wear.book().get("dresses", {})
	for name: String in outfits:
		if not outfits[name].has("hero"):
			continue
		for level: String in ["", "_L1", "_L2", "_L3"]:
			var many: int = 0
			for piece: String in outfits[name]["parts"]:
				if pieces.has(piece + level):
					many += (pieces[piece + level]["mesh"] as ArrayMesh).surface_get_array_index_len(0) / 3
			assert_true(many <= int({"": 27500, "_L1": 14000, "_L2": 5000, "_L3": 2600}[level]), "%s%s has %d triangles" % [name, level, many])


func test_no_child_is_dressed_from_it() -> void:
	var look: Dictionary = {"model": "characters/folk_w_slim.glb", "modern": "leather_jeans"}
	assert_true(_dresses().has("leather_jeans"), "a real outfit, or the rest of this proves nothing")
	assert_true(Wear.is_grown(look), "a grown woman may")
	if ResourceLoader.exists(Wear.path_of(look)):
		assert_true(Wear.is_modern(look), "and is dressed")
	for word: String in Wear.YOUNG:
		var young: Dictionary = look.duplicate()
		young[word] = true
		assert_false(Wear.is_grown(young) or Wear.is_modern(young), "nobody marked %s" % word)
		young = look.duplicate()
		young["model"] = "characters/folk_w_%s.glb" % word
		assert_false(Wear.is_grown(young) or Wear.is_modern(young), "no body called %s" % word)
	for own: Dictionary in [{"scale": 0.8}, {"stage": "kid"}, {"model": "characters/child_girl.glb"}, {"model": "characters/folk_w_nobody.glb"}, {"model": ""}]:
		var small: Dictionary = look.merged(own, true)
		assert_false(Wear.is_grown(small) or Wear.is_modern(small), "not with %s" % str(own))
		small["hero"] = "aurora"
		assert_false(Wear.is_modern(small), "nor by a heroine's name")


func test_nothing_of_her_shows_in_the_maps() -> void:
	var dark := PackedFloat32Array()
	dark.resize(100 * 50)
	dark.fill(0.95)
	assert_eq(_spots(dark, 100, 50, []).size(), 0, "even cloth has no spot")
	for y: int in range(20, 25):
		for x: int in range(30, 36):
			dark[y * 100 + x] = 0.55
	assert_eq(_spots(dark, 100, 50, []).size(), 1, "a round dark mark of 2 cm is found")
	for path: String in DirAccess.get_files_at("res://assets/models/modern"):
		if not path.begins_with("drape_") or not path.ends_with(".glb"):
			continue
		var pieces: Dictionary = Wear._pieces("res://assets/models/modern/" + path)
		for piece: String in ["D_Bandtop", "D_Halter", "D_Brief", "D_Crop", "D_Scooptop", "D_Squaretop"]:
			if pieces.has(piece):
				var got: Array = _map_of(pieces[piece]["mesh"])
				assert_true(got.size() == 3, "%s of %s has its map" % [piece, path])
				if got.size() == 3:
					var found: Array = _spots(got[0], got[1], got[2], [0.055 if piece != "D_Brief" else 0.0, 0.075])
					assert_eq(found, [], "no closed dark spot in the map of %s (%s)" % [piece, path])


## The shade of the largest patch of a draped piece by the metre of its cloth: [light, cells wide, cells high].
func _map_of(mesh: Mesh) -> Array:
	var a: Array = mesh.surface_get_arrays(0)
	var file: String = Wear.SHEETS + mesh.surface_get_material(0).resource_name.trim_prefix("Drape_") + "_mask.png"
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(file))
	if image == null or a[Mesh.ARRAY_TEX_UV2] == null:
		return []
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var root: PackedInt32Array = PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
	for _round: int in 40: # corners that hang together get the smallest number among them
		var moved: bool = false
		for t: int in range(0, index.size(), 3):
			var low: int = mini(root[index[t]], mini(root[index[t + 1]], root[index[t + 2]]))
			for k: int in 3:
				if root[index[t + k]] != low:
					root[index[t + k]] = low
					moved = true
		if not moved:
			break
	var many: Dictionary = {}
	for r: int in root:
		many[r] = int(many.get(r, 0)) + 1
	var main: int = many.keys().reduce(func(x: int, y: int) -> int: return x if many[x] >= many[y] else y)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var cloth: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var on := Rect2()
	var by := Rect2()
	var first: bool = true
	for k: int in root.size():
		if root[k] == main:
			on = Rect2(uv[k], Vector2.ZERO) if first else on.expand(uv[k])
			by = Rect2(cloth[k], Vector2.ZERO) if first else by.expand(cloth[k])
			first = false
	var wide: int = int(by.size.x / CELL)
	var high: int = int(by.size.y / CELL)
	var light := PackedFloat32Array()
	for y: int in high:
		for x: int in wide:
			var at: Vector2 = (on.position + on.size * Vector2((x + 0.5) / wide, (y + 0.5) / high)) * Vector2(image.get_size())
			light.append(image.get_pixel(clampi(int(at.x), 0, image.get_width() - 1), clampi(int(at.y), 0, image.get_height() - 1)).r)
	return [light, wide, high]


## Closed spots darker than what lies within 3 cm of them; rows that are dark all along (hems, a flounce over them) do not
## count, nor does the place of the bow: `bow` = [metres to either side of the middle, metres down].
func _spots(light: PackedFloat32Array, wide: int, high: int, bow: Array) -> Array:
	var skip := PackedByteArray()
	skip.resize(light.size())
	for y: int in high:
		var row: Array = Array(light.slice(y * wide, (y + 1) * wide))
		row.sort()
		if y < 4 or y >= high - 4 or float(row[wide / 2]) < 0.80:
			for x: int in wide:
				skip[y * wide + x] = 1
		elif bow.size() == 2 and y * CELL < float(bow[1]):
			for x: int in wide:
				if absf(x - wide * 0.5) * CELL < float(bow[0]):
					skip[y * wide + x] = 1
	var low := PackedByteArray()
	low.resize(light.size())
	for y: int in high:
		for x: int in wide:
			if skip[y * wide + x] == 1:
				continue
			var sum: float = 0.0
			var n: int = 0
			for dy: int in range(-9, 10, 3):
				for dx: int in range(-9, 10, 3):
					var q: int = clampi(y + dy, 0, high - 1) * wide + posmod(x + dx, wide)
					if skip[q] == 0:
						sum += light[q]
						n += 1
			if n > 0 and sum / n - light[y * wide + x] > SPOT:
				low[y * wide + x] = 1
	var out: Array = []
	for k: int in low.size():
		if low[k] != 1:
			continue
		var todo: Array[int] = [k]
		var size: int = 0
		var open: bool = false
		low[k] = 2
		while not todo.is_empty():
			var c: int = todo.pop_back()
			size += 1
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var y: int = c / wide + step.y
				var q: int = clampi(y, 0, high - 1) * wide + posmod(c % wide + step.x, wide)
				if y < 0 or y >= high or skip[q] == 1:
					open = true
				elif low[q] == 1:
					low[q] = 2
					todo.append(q)
		if not open and size >= 3:
			out.append("%d cells at %d, %d" % [size, k % wide, k / wide])
	return out


func test_swimwear_is_for_the_shore_by_day_in_fair_weather() -> void:
	var said: Dictionary = Wear.who().get("women", {})
	var swimmer: String = ""
	var other: String = ""
	for id: String in said:
		if said[id].has("swim") and swimmer == "":
			swimmer = id
		elif not said[id].has("swim") and other == "":
			other = id
	assert_ne(swimmer, "", "somebody has swimwear")
	var rule: Dictionary = Wear.who()["swim"]
	var place: String = str(rule["places"][0])
	var passed: Array = rule["passed"]
	for id: String in passed:
		assert_true((said.get(id, {}) as Dictionary).has("swim"), "%s has swimwear to wear" % id)
	rule["passed"] = [] # who is not on the reviewer's list wears none, whatever else is right
	assert_false(Wear.may_swim(swimmer, place, 12.0, "clear"), "nobody whose suit has not passed")
	rule["passed"] = [swimmer, other]
	assert_true(Wear.may_swim(swimmer, place, 12.0, "clear"), "at the shore at noon in fair weather")
	assert_false(Wear.may_swim(swimmer, place, 22.0, "clear"), "not at night")
	assert_false(Wear.may_swim(swimmer, place, 12.0, "rain"), "not in the rain")
	assert_false(Wear.may_swim(swimmer, "Hollowmere", 12.0, "clear"), "not in town")
	assert_false(Wear.may_swim(swimmer, place, 12.0, "clear", true), "not indoors")
	assert_false(Wear.may_swim(other, place, 12.0, "clear"), "not somebody who has none")
	rule["passed"] = passed
	var look: Dictionary = Women.of(swimmer)["look"]
	var everyday: Dictionary = Wear.look_of(swimmer, look)
	if everyday.has("modern"):
		assert_eq(str(everyday["modern"]), str(said[swimmer]["outfit"]), "without `swims` she wears her everyday outfit (W24-R's scenes)")
		assert_eq(str(Wear.look_of(swimmer, look, true)["modern"]), str(said[swimmer]["swim"]["outfit"]), "with it her swimwear")



func test_nobody_is_left_undressed() -> void:
	var look: Dictionary = {"model": "characters/folk_w_slim.glb", "skin": "w_fair", "hair": "#3a2618", "hair_piece": "Bob", "dress": "kirtle"}
	var odd: Dictionary = look.duplicate()
	odd["modern"] = "no_such_outfit"
	assert_false(Wear.is_modern(odd), "an outfit nobody knows is not worn")
	var old: Dictionary = look.duplicate()
	old["model"] = "characters/folk_woman.glb"
	old["modern"] = "pleated_tee"
	assert_false(Wear.is_modern(old), "the old body has no modern pieces")
	assert_eq(Wear.look_of("nobody_at_all", look), look, "who is not in the roster keeps her look")
	var dressed: Dictionary = look.duplicate()
	dressed["modern"] = "leather_jeans"
	var bare: Dictionary = Wear.body_only(dressed)
	assert_false(bare.has("dress"), "the body under an outfit asks for no dress")
	assert_true((bare["parts"] as Dictionary).has("Bob"), "and keeps her hair")
	var modern: Dictionary = look.duplicate()
	modern["modern"] = "leather_jeans"
	if not Wear.is_modern(modern):
		return
	var model: Node3D = Wear.build(modern, "test_w25")
	assert_not_null(model, "a modern woman is built")
	if model == null:
		return
	var names: Array = model.find_children("*", "MeshInstance3D", true, false).map(func(n: Node) -> String: return String(n.name))
	for piece: String in ["Skin", "Face", "Bob"] + (_dresses()["leather_jeans"]["parts"] as Dictionary).keys():
		assert_true(names.has(piece), "she has her %s" % piece)
	assert_false(names.has("Chemise") or names.has("Skirt_line"), "and nothing of the old chest")
	for node: Node in model.find_children("M_*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		for s: int in part.mesh.get_surface_count():
			assert_not_null(part.get_surface_override_material(s), "%s is painted" % part.name)
	model.free()
