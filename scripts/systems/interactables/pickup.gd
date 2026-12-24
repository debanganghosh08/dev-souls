extends Interactable
class_name Pickup
## A thing lying on the ground. Taken once, then gone; needs a once_flag to stay gone across reloads
## (derived from id when not given).
##
## Placed from pickup.tscn it lies there as the item it is, with the same glint as the rest of the Vale's loot
## (pickup_field.gd); the scene's lantern stands in for an item nobody has described.

@export var item: StringName
@export var amount: int = 1


func _ready() -> void:
	if once_flag == &"" and id != &"":
		once_flag = StringName("picked_" + String(id))
	super()
	if is_spent():
		_vanish()
	elif has_node(^"Lantern") and _inventory != null and item != &"":
		_wear_item()


func _wear_item() -> void:
	var definition: Dictionary = _inventory.definition(item)
	if definition.is_empty():
		return
	# load, not preload: the field makes Pickups, so each would wait for the other to compile.
	var field: GDScript = load("res://scripts/systems/pickup_field.gd")
	get_node(^"Lantern").queue_free()
	if has_node(^"Glow"):
		(get_node(^"Glow") as Node3D).visible = false
	add_child(field.call(&"lying", item, definition, "") as Node3D)
	add_child(field.call(&"glint") as Node3D)


func _on_interact(_who: Node) -> void:
	if _inventory != null and item != &"":
		_inventory.add(item, amount)
	_vanish()


func _vanish() -> void:
	visible = false
	set_deferred(&"monitorable", false)
