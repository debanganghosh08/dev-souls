extends Interactable
## A bed to sleep in until morning. Yours when `own`, or once somebody has offered it (flag `lodging/<home>`, which the
## people of the villages set); otherwise the prompt says whose it is. Sleeping is a dark that lifts on the morning:
## the clock moves on, wounds are closed, the journey is saved. `rested` tells whoever wants to know.

signal rested(who: Node)

const Fade := preload("res://scripts/systems/interactables/quiet_fade.gd")
const MORNING := 6.6

@export var home: StringName
## Whose bed it is, as the prompt says it: "Hild", "the miller".
@export var whose: String = ""
@export var own: bool = false

var _game_override: Node = null


func _inject_game(game: Node) -> void:
	_game_override = game


func lodging_flag() -> StringName:
	return StringName("lodging/" + String(home))


func can_interact() -> bool:
	return super() and (own or _has_flag(lodging_flag()))


func prompt_text() -> String:
	if own or _has_flag(lodging_flag()):
		return "Sleep until morning"
	return "The bed of %s" % whose if whose != "" else "Somebody's bed"


func refusal_reason() -> String:
	return "This bed is not yours. Someone would have to offer it."


func _on_interact(who: Node) -> void:
	Fade.over(who, _sleep.bind(who), 1.1)


func _sleep(who: Node) -> void:
	var game: Node = _game_override if _game_override != null else _game
	if game != null:
		game.advance_time(RestFire.next_stop(float(game.time_of_day), [MORNING], 0.5))
	if who != null and who.has_method(&"heal"):
		who.heal(100000.0)
	if _save != null:
		_save.request_autosave()
	rested.emit(who)
