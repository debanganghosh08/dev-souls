extends Interactable
## A range with the fire in. A heel of bread from the bag becomes a hot supper; with nothing to cook there is always
## the pot, which warms but does less. One meal at a time: it is some hours before you are hungry again.

signal cooked(who: Node, with: StringName)

const HUNGRY_AFTER := 4.0
const HOURS := 24.0
## Plain food worth putting in the pan, and what it gives hot. Nothing here is needed by any errand.
const RAW: Dictionary = {&"heel_of_bread": 55.0}
const POT := 25.0

## Shared by every range in the valley: you have one stomach.
static var _ate_at: float = -100.0
static var _day: float = 0.0
static var _last_clock: float = 0.0

var _game_override: Node = null


func _inject_game(game: Node) -> void:
	_game_override = game


static func forget() -> void:
	_ate_at = -100.0
	_day = 0.0
	_last_clock = 0.0


# Hours since the first meal's midnight: the clock itself only knows the hour.
func _now() -> float:
	var game: Node = _game_override if _game_override != null else _game
	var clock: float = float(game.time_of_day) if game != null else 0.0
	if clock < _last_clock - 0.001:
		_day += HOURS
	_last_clock = clock
	return _day + clock


func raw_food() -> StringName:
	for id: StringName in RAW:
		if _has_item(id):
			return id
	return &""


func is_hungry() -> bool:
	return _now() - _ate_at >= HUNGRY_AFTER


func can_interact() -> bool:
	return super() and is_hungry()


func refusal_reason() -> String:
	return "You have only just eaten."


func prompt_text() -> String:
	return "Cook the %s" % _item_name(raw_food()).to_lower() if raw_food() != &"" else "Take a bowl from the pot"


func _on_interact(who: Node) -> void:
	var food: StringName = raw_food()
	if food != &"" and _inventory != null:
		_inventory.remove(food, 1)
	_ate_at = _now()
	if who != null and who.has_method(&"heal"):
		who.heal(float(RAW.get(food, POT)))
	var gear: Node = who.call(&"get_gear") if who != null and who.has_method(&"get_gear") else null
	if gear != null and gear.has_signal(&"notice"):
		gear.emit_signal(&"notice", "Fried bread, hot from the pan." if food != &"" else "A bowl of barley broth. It warms you through.")
	cooked.emit(who, food)
