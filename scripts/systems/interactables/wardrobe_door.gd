extends Interactable
## A wardrobe: opens the bag, where cloaks and mail are put on and taken off.


func _on_interact(who: Node) -> void:
	if who == null or not who.is_inside_tree():
		return
	for panel: Node in who.get_tree().root.find_children("*", "InventoryPanel", true, false):
		if panel.has_method(&"open"):
			panel.call_deferred(&"open") # after this press of the key is done with
			return
