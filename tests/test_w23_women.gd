extends "res://tests/test_case.gd"
## The women of the Vale (W23-A): ten bodies, their dresses, their skins, and that nobody is ever undressed.
## Where the figures are not built (a fresh checkout) only the book is read.

const DressBook := preload("res://scripts/systems/dress_book.gd")
const MODELS := "res://assets/models/"
const TRIANGLES := 20000
const COVERS: Array[String] = ["Skirt_line", "Skirt_full", "Skirt_knee", "Skirt_short", "Skirt_train", "Skirt_open", "Skirt_wrap", "Skirt_petal", "Skirt_tier", "Vestment", "Shift", "Trousers"]
const SLEEVES: Array[String] = ["Sleeve_long", "Sleeve_short", "Sleeve_puff", "Sleeve_bell", "Sleeve_trail", "Chemise", "Mail", "Shift"]


func _bodies() -> Dictionary:
	return DressBook.book()["bodies"]


func _built() -> Array[String]:
	var out: Array[String] = []
	for id: String in _bodies():
		if ResourceLoader.exists(MODELS + str(_bodies()[id]["model"])):
			out.append(str(_bodies()[id]["model"]))
	return out


func test_ten_bodies_and_twenty_five_dresses() -> void:
	assert_eq(_ten_bodies_and_twenty_five_dresses(), "", "what is wrong")


func _ten_bodies_and_twenty_five_dresses() -> String:
	var dresses: Dictionary = DressBook.book()["dresses"]
	if _bodies().size() < 10:
		return "only %d bodies" % _bodies().size()
	if dresses.size() < 26:
		return "only %d dresses" % dresses.size()
	var cuts: Dictionary = {}
	for id: String in dresses:
		var worn: Array = (dresses[id]["parts"] as Dictionary).keys()
		worn.sort()
		var look: String = " ".join(worn)
		if cuts.has(look):
			return "%s is cut exactly like %s" % [id, cuts[look]]
		cuts[look] = id
	return ""


func test_everybody_is_grown() -> void:
	assert_eq(_everybody_is_grown(), "", "what is wrong")


func _everybody_is_grown() -> String:
	var said: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/humans/women.json"))
	for id: String in said["bodies"]:
		if float(said["bodies"][id]["shape"]["age"]) < 0.5:
			return id + " is younger than twenty-five"
	return ""


func test_skins_of_all_kinds() -> void:
	assert_eq(_skins_of_all_kinds(), "", "what is wrong")


func _skins_of_all_kinds() -> String:
	var skins: Dictionary = DressBook.book()["skins"]
	var kinds: Dictionary = {}
	for id: String in skins:
		kinds[skins[id]] = true
		if not _built().is_empty():
			var sheet: Dictionary = FolkLook.sheets().get("Skin_" + id, {})
			if sheet.is_empty() or not ResourceLoader.exists(str(sheet["albedo"])):
				return "no sheet for skin " + id
	for kind: String in ["white", "brown", "black", "asian"]:
		if not kinds.has(kind):
			return "no %s skin" % kind
	return ""


func test_nobody_is_undressed() -> void:
	assert_eq(_nobody_is_undressed(), "", "what is wrong")


func _nobody_is_undressed() -> String:
	var dresses: Dictionary = DressBook.book()["dresses"]
	for id: String in dresses:
		var parts: Dictionary = dresses[id]["parts"]
		if not COVERS.any(func(n: String) -> bool: return parts.has(n)):
			return id + " has nothing below the waist"
		if not SLEEVES.any(func(n: String) -> bool: return parts.has(n)):
			return id + " has no sleeves"
		if not (parts.has("Slippers") or parts.has("Boots")):
			return id + " is barefoot"
		if (parts.has("Skirt_short") or parts.has("Skirt_knee") or parts.has("Skirt_petal")) and not (parts.has("Hose") or parts.has("Trousers")):
			return id + " is short and has no hose"
	# a dress nobody knows, on a body that owns the shift and on one that does not
	var shift: Dictionary = DressBook.unfold({"dress": "no such dress"}, ["Shift", "Slippers", "Bob"])["parts"]
	if not shift.has("Shift"):
		return "an unknown dress leaves a woman without her shift"
	var old: Dictionary = DressBook.unfold({"dress": "noble_trailing"}, ["Gown", "Shirt", "Boots", "Bob"])["parts"]
	return "" if old.has("Gown") else "an old body wears nothing"


func test_an_old_look_is_left_alone() -> void:
	assert_eq(_an_old_look_is_left_alone(), "", "what is wrong")


func _an_old_look_is_left_alone() -> String:
	var look: Dictionary = {"model": "characters/folk_woman.glb", "parts": {"Gown": "#5a5040"}}
	return "" if DressBook.unfold(look) == look else "a look without a dress was changed"


func test_every_dress_fits_every_body() -> void:
	assert_eq(_every_dress_fits_every_body(), "", "what is wrong")


func _every_dress_fits_every_body() -> String:
	var dresses: Dictionary = DressBook.book()["dresses"]
	for path: String in _built():
		var model: Node = (load(MODELS + path) as PackedScene).instantiate()
		var tris: Dictionary = {}
		var said: String = ""
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var n: int = 0
			for s: int in part.mesh.get_surface_count():
				n += int(part.mesh.surface_get_array_index_len(s)) / 3
			tris[String(part.name)] = n
			if String(part.name) in ["Skirt_full", "Skin", "Chemise"] and part.mesh is ArrayMesh and _lods(part.mesh) == 0:
				said = "%s of %s has no coarser meshes" % [part.name, path]
		model.free()
		if said != "":
			return said
		for hair: String in DressBook.book()["hair"]:
			if not tris.has(hair) or not tris.has(hair + "_low"):
				return "%s lacks the hair %s" % [path, hair]
		for id: String in dresses:
			var sum: int = int(tris["Skin"]) + int(tris["Face"]) + int(tris["Long"])
			for piece: String in dresses[id]["parts"]:
				if not tris.has(piece):
					return "%s has no %s for %s" % [path, piece, id]
				sum += int(tris[piece])
			if sum > TRIANGLES * 1.35:
				return "%s in %s has %d triangles" % [path, id, sum]
	return ""


func _lods(mesh: Mesh) -> int:
	return (RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", []) as Array).size()


func test_a_dressed_woman_wears_what_her_dress_says() -> void:
	assert_eq(_a_dressed_woman_wears_what_her_dress_says(), "", "what is wrong")


func _a_dressed_woman_wears_what_her_dress_says() -> String:
	if _built().is_empty():
		return ""
	var path: String = _built()[0]
	var look: Dictionary = {"model": path, "skin": "w_fair", "hair": "#3a2618", "hair_piece": "Braid", "dress": "court_brocade", "dye": "#6b1f2a"}
	var model: Node3D = CastLook.build(look, "test_w23", {})
	var seen: Array = model.find_children("*", "MeshInstance3D", true, false).map(func(n: Node) -> String: return String(n.name))
	var said: String = ""
	for piece: String in (DressBook.book()["dresses"]["court_brocade"]["parts"] as Dictionary).keys() + ["Skin", "Face", "Braid"]:
		if not seen.has(piece):
			said = "she does not wear " + piece
	if seen.has("Trousers"):
		said = "she wears what nobody named"
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name != &"Sword" and part.material_override == null and part.get_surface_override_material(0) == null:
			said = "%s is unpainted" % part.name
	model.free()
	return said


func test_sheets_are_compressed() -> void:
	assert_eq(_sheets_are_compressed(), "", "what is wrong")


func _sheets_are_compressed() -> String:
	for id: String in FolkLook.sheets():
		if not (id.begins_with("Skin_w_") or id.begins_with("Hair_w_") or id.begins_with("Pattern_") or id == "Trims" or id in ["Linen", "Wool", "Velvet", "Silk", "Suede", "Yarn", "Fur"]):
			continue
		for map: String in ["albedo", "normal", "orm"]:
			var file: String = str(FolkLook.sheets()[id].get(map, ""))
			if file == "" or not ResourceLoader.exists(file):
				continue
			var picture: Image = (load(file) as Texture2D).get_image()
			if picture == null or not picture.is_compressed():
				return file + " is not compressed"
	return ""


## Woven stuff over the breast hangs in one broad sheet. Cloth cut along the skin takes over its small shapes, and the
## shading then turns by 60 to 200 radians a metre there; cloth that hangs stays under 45 (Form.bumps in cuts.py).
const CHEST: Array[String] = ["Chemise", "Top_round", "Top_square", "Top_high", "Top_wrap", "Bodice", "Vestment", "Shift", "Pinafore", "Smithbib", "Tabard", "Mail", "Shawl", "Capelet"]
const TURN := 48.0


func test_no_small_shapes_show_through_the_cloth() -> void:
	assert_eq(_no_small_shapes_show_through_the_cloth(), "", "what is wrong")


func _no_small_shapes_show_through_the_cloth() -> String:
	var said: PackedStringArray = []
	for path: String in _built():
		var model: Node = (load(MODELS + path) as PackedScene).instantiate()
		var bust: float = _bust(model.find_child("Top_round", true, false) as MeshInstance3D)
		for piece: String in CHEST:
			var turn: float = _sharpest(model.find_child(piece, true, false) as MeshInstance3D, bust)
			if turn > TURN:
				said.append("%s %s %d" % [path.get_file().get_basename(), piece, turn])
		model.free()
	return ", ".join(said)


# The height of the foremost point of a top, in metres. The meshes lie on their backs, in hundredths of a metre.
func _bust(part: MeshInstance3D) -> float:
	var v: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var top: float = 0.0
	for p: Vector3 in v:
		top = maxf(top, p.z)
	var best := Vector3.ZERO
	for p: Vector3 in v:
		if p.z > top * 0.84 and p.z < top * 0.945 and p.y < best.y:
			best = p
	return best.z * 100.0


func _sharpest(part: MeshInstance3D, bust: float) -> float:
	var arrays: Array = part.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var hem: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var worst: float = 0.0
	for k: int in ix.size():
		var a: int = ix[k]
		var b: int = ix[k - k % 3 + (k + 1) % 3]
		var p: Vector3 = v[a] * 100.0
		var q: Vector3 = v[b] * 100.0
		if absf(p.z - bust) > 0.075 or absf(q.z - bust) > 0.075 or absf(p.x) > 0.13 or absf(q.x) > 0.13 or p.y > -0.02 or hem[a].y < 0.025 or hem[b].y < 0.025:
			continue
		var far: float = p.distance_to(q)
		if far > 0.007: # finer than that are only the laces
			worst = maxf(worst, n[a].angle_to(n[b]) / far)
	return worst


func test_no_picture_of_the_skin_lies_on_cloth() -> void:
	assert_eq(_no_picture_of_the_skin_lies_on_cloth(), "", "what is wrong")


func _no_picture_of_the_skin_lies_on_cloth() -> String:
	if _built().is_empty():
		return ""
	for id: String in DressBook.book()["dresses"]:
		var model: Node3D = CastLook.build({"model": _built()[0], "skin": "w_fair", "hair": "#3a2618", "hair_piece": "Bun", "dress": id}, "test_w23", {})
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for s: int in part.mesh.get_surface_count():
				var made: ShaderMaterial = part.get_surface_override_material(s) as ShaderMaterial
				if made == null or part.name == &"Skin":
					continue
				var bumps: Texture2D = made.get_shader_parameter(&"normal_map") as Texture2D
				if bumps != null and (bumps.resource_path.contains("Grain_") or bumps.resource_path.contains("Skin_")):
					var name: String = part.name
					model.free()
					return "%s: %s has the skin's normal map" % [id, name]
		model.free()
	return ""
