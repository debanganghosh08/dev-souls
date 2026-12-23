extends Node
## What the player wears, wields in the left hand, has drunk and keeps ready (I-ITEMS). A child of the player.
## Every item's numbers come from its definition in data/items_gear.json; GearStats adds them up and the
## player, Melee, the torch and the creatures ask here. Without this node each of them behaves as it did.
##
## Choices are saved as flags ("gear/<slot>/<item>"), so the save format is unchanged. main.gd loads the slot
## after the level is standing, so everything is read again on SaveGame.loaded.
##
## Slots: shield, ring1, ring2, head, chest, hands, legs, cloak, weapon, quick.

signal changed()
## The quick slot's item, its count or its cooldown moved.
signal quick_changed()
## A line for the HUD: why a use was refused, or the night hint.
signal notice(text: String)

const Stats := preload("res://scripts/systems/gear_stats.gd")
const Thrown := preload("res://scripts/systems/thrown_item.gd")
const PREFIX := "gear/"
const PIECES: Array[StringName] = [&"head", &"chest", &"hands", &"legs"]
const RINGS: Array[StringName] = [&"ring1", &"ring2"]
const SLOTS: Array[StringName] = [&"shield", &"ring1", &"ring2", &"head", &"chest", &"hands", &"legs", &"cloak",
		&"weapon", &"quick"]
const USE_COOLDOWN := 0.9
const HINT_FLAG := &"hint/torch"
const QUICK_USE := &"use_quick"
const QUICK_NEXT := &"next_quick"
const GUARD := &"guard"

## A picture study can hold the shield up; play never touches it.
var force_guard: bool = false

var _player: Node3D = null
var _inventory: Node = null
var _flags: Node = null
var _game: Node = null
var _melee: Melee = null
var _wardrobe: Node = null
var _torch: Node = null
var _weapons: Node = null
var _shield: Node = null
var _worn: Dictionary = {}
## effect name -> {"left": seconds, "full": seconds, "effects": Dictionary, "id": StringName}
var _running: Dictionary = {}
var _totals: Dictionary = Stats.neutral()
var _base_health: float = 100.0
var _cooldown: float = 0.0
var _guarding: bool = false
var _syncing: bool = false
var _hint_wait: float = 6.0


func _ready() -> void:
	if _player == null:
		_inject(get_parent() as Node3D, get_node_or_null(^"/root/Inventory"), get_node_or_null(^"/root/Flags"),
				get_node_or_null(^"/root/Game"))
	var save: Node = get_node_or_null(^"/root/SaveGame")
	if save != null and not save.is_connected(&"loaded", sync):
		save.connect(&"loaded", sync)
	sync.call_deferred()


func _inject(player: Node3D, inventory: Node, flags: Node, game: Node) -> void:
	_player = player
	_inventory = inventory
	_flags = flags
	_game = game
	if _player != null:
		_melee = _player.get_node_or_null(^"Melee") as Melee
		_wardrobe = _player.get_node_or_null(^"Wardrobe")
		_torch = _player.get_node_or_null(^"OffhandTorch")
		_weapons = _player.get_node_or_null(^"Weapons")
		_shield = _player.get_node_or_null(^"OffhandShield")
		if _player.get(&"max_health") != null:
			_base_health = float(_player.get(&"max_health"))
	if _melee != null:
		_melee.gear = self
		if not _melee.weapon_changed.is_connected(_on_weapon_changed):
			_melee.weapon_changed.connect(_on_weapon_changed)
			_melee.hit_landed.connect(_on_hit_landed)
	if _inventory != null and _inventory.has_signal(&"item_added") and not _inventory.is_connected(&"item_added", _on_item_added):
		_inventory.connect(&"item_added", _on_item_added)
		_inventory.connect(&"item_removed", _on_item_removed)


## Reads the saved choices back. Anything no longer held is forgotten.
func sync() -> void:
	_syncing = true
	_worn.clear()
	_running.clear()
	_guarding = false
	_hint_wait = 6.0
	if _torch != null:
		_hint_wait = float(_torch.call(&"load_spec").get("hint_delay_seconds", 6.0))
	if _flags != null:
		for flag: Variant in _flags.all_flags():
			var parts: PackedStringArray = String(flag).split("/")
			if parts.size() == 3 and parts[0] + "/" == PREFIX and SLOTS.has(StringName(parts[1])) and _held(StringName(parts[2])):
				_worn[StringName(parts[1])] = StringName(parts[2])
	if _wardrobe != null and _worn.has(&"cloak"):
		_wardrobe.wear(_worn[&"cloak"])
	if _melee != null and _worn.has(&"weapon"):
		_melee.equip(_worn[&"weapon"])
	if _torch != null:
		_torch.sync()
	if quick() == &"":
		_pick_quick()
	_syncing = false
	_refresh()
	quick_changed.emit()


# --- what is worn ----------------------------------------------------------------------------------------

func worn(slot: StringName) -> StringName:
	return _worn.get(slot, &"")


func is_worn(id: StringName) -> bool:
	return _worn.values().has(id)


## The slot an item would go in: "" for what is not worn (keys, writings).
func slot_for(id: StringName) -> StringName:
	var d: Dictionary = _definition(id)
	match str(d.get("slot", "")):
		"weapon":
			return &"weapon"
		"shield":
			return &"shield"
		"use":
			return &"quick"
		"wear":
			return StringName(str(d.get("piece", "cloak")))
		"ring":
			for slot: StringName in RINGS:
				if worn(slot) == id:
					return slot
			return &"ring1" if worn(&"ring1") == &"" else &"ring2"
	return &""


## Puts it on, in its hand, or in the quick slot. False when it is not held or is not that kind of thing.
func equip(id: StringName) -> bool:
	var slot: StringName = slot_for(id)
	if slot == &"" or not _held(id):
		return false
	if slot == &"weapon":
		return _melee != null and _melee.equip(id)
	if slot == &"cloak":
		if _wardrobe == null or not _wardrobe.wear(id):
			return false
	_put(slot, id)
	return true


func take_off(id: StringName) -> void:
	for slot: StringName in SLOTS:
		if worn(slot) == id and slot != &"weapon":
			if slot == &"cloak" and _wardrobe != null:
				_wardrobe.take_off()
			_put(slot, &"")


func _put(slot: StringName, id: StringName) -> void:
	var old: StringName = worn(slot)
	if old == id:
		return
	if _flags != null:
		if old != &"":
			_flags.clear_flag(StringName("%s%s/%s" % [PREFIX, slot, old]))
		if id != &"":
			_flags.set_flag(StringName("%s%s/%s" % [PREFIX, slot, id]))
	if id == &"":
		_worn.erase(slot)
	else:
		_worn[slot] = id
	_refresh()
	if slot == &"quick":
		quick_changed.emit()


# --- what it all adds up to ------------------------------------------------------------------------------

## A summed number or a multiplied factor from GearStats; neutral when nothing touches it.
func stat(key: String) -> float:
	return float(_totals.get(key, 0.0))


func defence() -> float:
	return clampf(stat("defence"), 0.0, Stats.MAX_DEFENCE)


## How well creatures notice the player: 1 as ever, less is quieter. Creature multiplies its sight by it.
func noise_factor() -> float:
	return stat("noise")


func pace() -> float:
	return float(_definition(worn(&"shield")).get("pace", 1.0)) if _guarding else 1.0


## Melee asks these three. Damage is (weapon + fire) x the last wall's rage.
func bonus_damage() -> float:
	return float((_running.get(&"weapon_fire", {}) as Dictionary).get("amount", 0.0))


func damage_factor() -> float:
	var low: bool = _player != null and _player.has_method(&"health_fraction") and _player.health_fraction() < Stats.LOW_HEALTH
	return stat("low_health_damage") if low else 1.0


func swing_factor() -> float:
	return stat("swing_speed")


## What is left of a blow after the shield and the armour. Drowning and falls (from the player or nobody)
## are not blows: neither is stopped by a breastplate.
func incoming(amount: float, from: Node) -> float:
	if from == null or from == _player:
		return amount
	if _guarding and from is Node3D and _player != null:
		var ahead: Vector3 = -_basis_of(_player).z
		amount = Stats.through_shield(amount, float(_definition(worn(&"shield")).get("block", 0.0)), ahead,
				_place_of(from as Node3D) - _place_of(_player))
	return Stats.through_armour(amount, stat("defence"))


func _refresh() -> void:
	var effects: Array[Dictionary] = []
	for slot: StringName in _worn:
		if slot == &"weapon" or slot == &"quick":
			continue
		var d: Dictionary = _definition(_worn[slot])
		if d.get("effects", null) is Dictionary:
			effects.append(d["effects"])
		if slot == &"cloak" and _wardrobe != null:
			d = _wardrobe.definitions().get(String(_worn[slot]), {})
		if d.has("defence"):
			effects.append({"defence": d["defence"]})
	for key: StringName in _running:
		effects.append((_running[key] as Dictionary).get("effects", {}))
	_totals = Stats.total(effects)
	if _player != null and _player.has_method(&"set_max_health"):
		_player.set_max_health(_base_health + stat("max_health"))
	if _torch != null:
		_torch.set(&"reach_factor", stat("torch"))
	if _weapons != null:
		_weapons.set(&"light_factor", stat("torch"))
		if _weapons.has_method(&"set_burning"):
			_weapons.set_burning(_running.has(&"weapon_fire"))
	if _shield != null:
		_shield.show_item(worn(&"shield"), _definition(worn(&"shield")))
	if _wardrobe != null and _wardrobe.has_method(&"show_armour"):
		var pieces: Dictionary = {}
		for piece: StringName in PIECES:
			if worn(piece) != &"":
				pieces[piece] = _definition(worn(piece))
		_wardrobe.show_armour(pieces)
	changed.emit()


# --- the quick slot --------------------------------------------------------------------------------------

func quick() -> StringName:
	return worn(&"quick")


func quick_count() -> int:
	return int(_inventory.count(quick())) if _inventory != null and quick() != &"" else 0


## 1 just used .. 0 ready.
func quick_cooldown() -> float:
	return clampf(_cooldown / USE_COOLDOWN, 0.0, 1.0)


## Every usable thing held, in the catalogue's order.
func usable() -> Array[StringName]:
	var out: Array[StringName] = []
	if _inventory == null or not _inventory.has_method(&"all_definitions"):
		return out
	for id: Variant in _inventory.all_definitions():
		if str(_definition(id).get("slot", "")) == "use" and _held(id):
			out.append(id)
	return out


func next_quick() -> void:
	var all: Array[StringName] = usable()
	if not all.is_empty():
		_put(&"quick", all[(all.find(quick()) + 1) % all.size()])


## Uses one of the quick slot's item. Nothing is spent when it could do nothing.
func use_quick() -> bool:
	return use(quick())


func use(id: StringName) -> bool:
	if id == &"" or not _held(id) or _cooldown > 0.0 or not _free_to_use():
		return false
	var u: Dictionary = _definition(id).get("use", {})
	if not _apply_use(id, u):
		return false
	_cooldown = USE_COOLDOWN
	_inventory.remove(id, 1)
	quick_changed.emit()
	return true


func running(effect: StringName) -> float:
	return float((_running.get(effect, {}) as Dictionary).get("left", 0.0))


## [{"name", "left"}] for the HUD, longest-lived last.
func running_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: StringName in _running:
		out.append({"name": str(_definition(_running[key]["id"]).get("name", key)), "left": float(_running[key]["left"])})
	return out


func _apply_use(id: StringName, u: Dictionary) -> bool:
	var amount: float = float(u.get("amount", 0.0))
	var seconds: float = float(u.get("seconds", 0.0))
	match str(u.get("effect", "")):
		"heal":
			if _player.health_fraction() >= 1.0:
				notice.emit(UiText.text("use_whole"))
				return false
			_player.heal(amount * stat("healing"))
		"regen":
			_run(id, &"regen", seconds, {}, amount * stat("healing"))
		"tonic":
			_player.get_stamina().reset()
			_run(id, &"tonic", seconds, {"swim_drain": float(u.get("swim_drain", 1.0))})
		"weapon_fire":
			if _melee == null or _melee.equipped() == Melee.UNARMED:
				notice.emit(UiText.text("use_no_weapon"))
				return false
			_run(id, &"weapon_fire", seconds, {}, amount)
		"torch_oil":
			_run(id, &"torch_oil", seconds, {"torch": amount})
		"ward":
			_run(id, &"ward", seconds, {"defence": amount})
		"feather":
			_run(id, &"feather", seconds, {"fall_damage": amount})
		"throw":
			_throw(id, u)
		_:
			return false
	return true


func _run(id: StringName, effect: StringName, seconds: float, effects: Dictionary, amount: float = 0.0) -> void:
	_running[effect] = {"left": seconds, "full": seconds, "effects": effects, "amount": amount, "id": id}
	_refresh()


func _throw(id: StringName, u: Dictionary) -> void:
	if not _player.is_inside_tree():
		return
	var from: Vector3 = _player.global_position + Vector3.UP * 1.45 + _player.global_basis * Vector3(0.25, 0.0, -0.45)
	var ahead: Vector3 = -_player.global_basis.z
	var rig: Node3D = _player.get_camera_rig() if _player.has_method(&"get_camera_rig") else null
	if rig != null and rig.has_method(&"get_yaw"):
		ahead = Basis(Vector3.UP, rig.get_yaw()) * Vector3.FORWARD
	var flight: Node3D = Thrown.new()
	flight.setup(id, _definition(id), _player)
	_player.get_parent().add_child(flight)
	flight.launch(from, ahead, float(u.get("speed", 18.0)))


func _free_to_use() -> bool:
	if _game != null and _game.state != _game.State.PLAYING:
		return false
	if _player == null or _player.get(&"is_dodging") == true:
		return false
	if _player.has_method(&"is_swimming") and _player.is_swimming():
		return false
	return _melee == null or _melee.state_name() == "IDLE"


# --- time and input --------------------------------------------------------------------------------------

func is_guarding() -> bool:
	return _guarding


func _unhandled_input(event: InputEvent) -> void:
	if _game == null or _game.state != _game.State.PLAYING:
		return
	if event.is_action_pressed(QUICK_USE):
		use_quick()
	elif event.is_action_pressed(QUICK_NEXT):
		next_quick()


func _physics_process(delta: float) -> void:
	step(delta, (InputMap.has_action(GUARD) and Input.is_action_pressed(GUARD)) or force_guard)


## One frame. The guard key is handed in so a test can hold it.
func step(delta: float, guard_held: bool = false) -> void:
	var playing: bool = _game == null or _game.state == _game.State.PLAYING
	_guarding = playing and guard_held and worn(&"shield") != &"" and _can_guard()
	if not playing:
		return
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	_tick_running(delta)
	_tick_hint(delta)


func _can_guard() -> bool:
	if _player == null or _player.get(&"is_dodging") == true:
		return false
	if _player.has_method(&"is_afloat") and _player.is_afloat():
		return false
	if _player.has_method(&"get_climb") and _player.get_climb().active:
		return false
	return _melee == null or (_melee.state_name() == "IDLE" and _melee.weapon_stat(&"two_handed", 0.0) <= 0.0)


func _tick_running(delta: float) -> void:
	if _running.is_empty():
		return
	var ended: bool = false
	for key: StringName in _running.keys():
		var entry: Dictionary = _running[key]
		var spent: float = minf(delta, float(entry["left"]))
		if key == &"regen":
			_player.heal(float(entry["amount"]) * spent / float(entry["full"]))
		entry["left"] = float(entry["left"]) - spent
		if float(entry["left"]) <= 0.0001:
			_running.erase(key)
			ended = true
	if ended:
		_refresh()


# Once in a journey, on the first dark night with no torch up.
func _tick_hint(delta: float) -> void:
	if _flags == null or _game == null or _torch == null or _flags.has(HINT_FLAG) or not _game.is_night() or _torch.is_raised():
		return
	_hint_wait -= delta
	if _hint_wait <= 0.0:
		_flags.set_flag(HINT_FLAG)
		notice.emit(UiText.text("torch_hint") % UiUtil.action_key_label(&"torch", "T"))


# --- signals ---------------------------------------------------------------------------------------------

func _on_weapon_changed(id: StringName) -> void:
	if not _syncing:
		_put(&"weapon", id if id != Melee.UNARMED else &"")


func _on_hit_landed(_target: Node, _amount: float) -> void:
	var back: float = stat("heal_on_hit")
	if back > 0.0 and _player != null and _player.has_method(&"heal"):
		_player.heal(back)


# The house rule since W9-C: press E and it is on. Armour goes on when it is better than what is there, a
# shield or a ring when the place is empty, food into an empty quick slot. A weapon is a choice (PlayerLoadout).
func _on_item_added(id: StringName, _amount: int) -> void:
	var slot: StringName = slot_for(id)
	match slot:
		&"", &"weapon":
			return
		&"cloak":
			_put(&"cloak", id)
		&"quick":
			if quick() == &"":
				_put(&"quick", id)
			elif quick() == id:
				quick_changed.emit()
		&"head", &"chest", &"hands", &"legs":
			if worn(slot) == &"" or float(_definition(id).get("defence", 0.0)) > float(_definition(worn(slot)).get("defence", 0.0)):
				_put(slot, id)
		_:
			if worn(slot) == &"" and not is_worn(id):
				_put(slot, id)


func _on_item_removed(id: StringName, _amount: int) -> void:
	if _held(id):
		return
	for slot: StringName in SLOTS:
		if worn(slot) == id and slot != &"weapon":
			_put(slot, &"")
	if quick() == &"":
		_pick_quick()


func _pick_quick() -> void:
	var all: Array[StringName] = usable()
	if not all.is_empty():
		_put(&"quick", all[0])


func _held(id: StringName) -> bool:
	return _inventory != null and id != &"" and _inventory.has(id)


func _definition(id: StringName) -> Dictionary:
	return _inventory.definition(id) if _inventory != null and _inventory.has_method(&"definition") else {}


# The test runner has no tree, where a global transform is an error.
static func _place_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position


static func _basis_of(node: Node3D) -> Basis:
	return node.global_basis if node.is_inside_tree() else node.basis
