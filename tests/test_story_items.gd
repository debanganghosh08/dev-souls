extends "res://tests/test_case.gd"
## Every story item has a shape of its own, and pickup.tscn shows it: they used to be forty-two identical lanterns.

const Models := preload("res://scripts/systems/item_models.gd")
const PICKUP := "res://scenes/props/pickup.tscn"
const OWN: Array[String] = ["maren_spade", "dog_collar", "cracked_mirror", "pruning_hook", "watchmans_horn", "oath_ribbon", "woodcutter_wedge",
	"pilgrim_token", "bell_rope", "sluice_wheel", "smith_tongs", "millers_measure", "lamplighters_wick", "oxbow_yoke", "leather_coat"]


func _items() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))


func test_each_is_modelled_at_a_believable_size() -> void:
	var items: Dictionary = _items()
	var seen: Dictionary = {}
	for id: String in OWN:
		var look: Dictionary = Models.look_of(StringName(id), items[id])
		assert_eq(look["shape"], "story", "%s is modelled" % id)
		assert_false(seen.has(look["form"]), "%s has a form no other has" % id)
		seen[look["form"]] = true
		var node: Node3D = Models.build(StringName(id), items[id])
		var size: Vector3 = Models.bounds(node).size
		var longest: float = maxf(size.x, maxf(size.y, size.z))
		assert_true(longest > 0.06 and longest < 1.4, "%s is %.2f m long" % [id, longest])
		var tris: int = 0
		for part: Node in node.get_children():
			var mesh: Mesh = (part as MeshInstance3D).mesh
			assert_not_null((part as MeshInstance3D).material_override, "%s: every part has its material" % id)
			tris += (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		assert_true(tris > 60 and tris < 9000, "%s: %d triangles" % [id, tris])
		node.free()


func test_a_placed_pickup_wears_its_item() -> void:
	var inventory: Node = (load("res://scripts/autoloads/inventory.gd") as GDScript).new()
	inventory._load_definitions()
	var pickup: Pickup = (load(PICKUP) as PackedScene).instantiate() as Pickup
	pickup.item = &"maren_spade"
	pickup._inventory = inventory
	pickup._wear_item()
	assert_not_null(pickup.get_node_or_null(^"Model"), "the spade lies there")
	assert_not_null(pickup.get_node_or_null(^"Glint"), "and catches the light like other loot")
	assert_false((pickup.get_node(^"Glow") as Node3D).visible, "the lantern's own glow is put out")
	pickup.free()
	inventory.free()
