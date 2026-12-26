extends RefCounted
class_name PlayerLoadout
## Which held weapon the player fights with. Best weapon held wins: sword > hammer > torch. Nothing held
## leaves the hands empty (Melee's unarmed entry), so there is never a stale weapon after a drop.

## Best first. The spear outranges the sword but swings slowest, so it sits under it: auto-equip should
## hand the player the quickest thing that hits hard, and the spear is a choice, not a default.
const PRIORITY: Array[StringName] = [&"sword", &"spear", &"hammer", &"torch"]
const TORCH := &"torch"
## What a traveller has at their side from the first step.
const FIRST := &"wayfarer_longsword"
## And on their back and arm (W23-D): what goes in which slot of PlayerGear.
const FIRST_GEAR := {&"head": &"wayfarer_helm", &"chest": &"wayfarer_plate", &"hands": &"wayfarer_gauntlets",
		&"legs": &"wayfarer_greaves", &"cloak": &"wayfarer_cape", &"shield": &"wayfarer_shield"}
const PLAIN := &"levy_shortsword"
## Set once the gear above was handed over, so that whoever takes it off stays without it.
const DRESSED := &"loadout/wayfarer"


## Nobody walks the Vale with empty hands: whoever holds no weapon is given the plain sword. True when it was.
## In the game itself the first gear comes with it, for old journeys too.
static func arm(inventory: Node) -> bool:
	var armed: bool = _arm(inventory)
	if inventory != null and inventory.is_inside_tree():
		dress(inventory, inventory.get_node_or_null(^"/root/Flags"))
	return armed


## The Wayfarer's gear, put in the bag and on, once in a journey and without a word. What somebody already wears stays
## on: only an empty slot is filled. The sword takes the place of the plain one only for whoever has no other. The
## choices are PlayerGear's own flags; it reads them at the end of the frame the level is entered in.
static func dress(inventory: Node, flags: Node) -> bool:
	if inventory == null or flags == null or flags.has(DRESSED):
		return false
	var held: Dictionary = inventory.to_dict()
	var only_plain: bool = _weapons_in(inventory) == [PLAIN]
	for id: StringName in FIRST_GEAR.values() + [FIRST]:
		if not held.has(String(id)):
			held[String(id)] = 1
	inventory.restore(held)
	for slot: StringName in FIRST_GEAR:
		if flags.count_with_prefix("gear/%s/" % slot) == 0:
			flags.set_flag(StringName("gear/%s/%s" % [slot, FIRST_GEAR[slot]]))
	if only_plain:
		flags.clear_flag(StringName("gear/weapon/%s" % PLAIN))
		flags.set_flag(StringName("gear/weapon/%s" % FIRST))
	flags.set_flag(DRESSED)
	return true


static func _weapons_in(inventory: Node) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: Variant in inventory.items():
		if str((inventory.definition(StringName(str(id))) as Dictionary).get("slot", "")) == "weapon" or PRIORITY.has(StringName(str(id))):
			if StringName(str(id)) != TORCH:
				out.append(StringName(str(id)))
	return out


static func _arm(inventory: Node) -> bool:
	if inventory == null or not best_weapon(inventory) in [WeaponTable.UNARMED, TORCH]:
		return false
	# put in the bag, not found on the road: nothing to announce
	var held: Dictionary = inventory.to_dict()
	held[String(FIRST)] = 1
	inventory.restore(held)
	return true


static func best_weapon(inventory: Node) -> StringName:
	if inventory == null:
		return WeaponTable.UNARMED
	for id: StringName in PRIORITY:
		if id != TORCH and inventory.has(id):
			return id
	var found: StringName = first_catalogue_weapon(inventory)
	if found != WeaponTable.UNARMED:
		return found
	return TORCH if inventory.has(TORCH) else WeaponTable.UNARMED


## The first held weapon of the gear catalogue (data/items_gear.json) in its own order, for a player who has
## found a club and no sword. Fakes without a catalogue have none.
static func first_catalogue_weapon(inventory: Node) -> StringName:
	if not inventory.has_method(&"all_definitions"):
		return WeaponTable.UNARMED
	var all: Dictionary = inventory.all_definitions()
	for id: Variant in all:
		if not PRIORITY.has(id) and str((all[id] as Dictionary).get("slot", "")) == "weapon" and inventory.has(id):
			return id
	return WeaponTable.UNARMED


## Whether picking up `added` should re-rank the hand. Only a new weapon can change which weapon is best,
## so a keepsake or a key must not: re-ranking on every pickup took a torch the player had chosen out of
## their hand the moment they picked anything up (S1-N). Empty hands always re-rank, and so does a hand
## whose weapon is no longer held (`still_held` false): a pickup is when Melee catches up with a loss.
static func should_reequip(added: StringName, equipped: StringName, still_held: bool = true) -> bool:
	return equipped == WeaponTable.UNARMED or not still_held or PRIORITY.has(added)


## The `torch` key: out comes the torch if it is held and away, and back goes the best other weapon if
## it is out. With nothing else to hold, the torch stays in the hand. A press during a swing is dropped,
## as Melee drops an attack press outside IDLE: a swing is a commitment. Returns what Melee ends up with.
static func toggle_torch(melee: Node, inventory: Node) -> StringName:
	if melee == null or inventory == null:
		return WeaponTable.UNARMED
	if melee.has_method(&"state_name") and melee.state_name() != "IDLE":
		return melee.equipped()
	if melee.equipped() != TORCH:
		if inventory.has(TORCH):
			melee.equip(TORCH)
		return melee.equipped()
	for id: StringName in PRIORITY:
		if id != TORCH and inventory.has(id) and melee.equip(id):
			break
	if melee.equipped() == TORCH:
		var other: StringName = first_catalogue_weapon(inventory)
		if other != WeaponTable.UNARMED:
			melee.equip(other)
	return melee.equipped()
