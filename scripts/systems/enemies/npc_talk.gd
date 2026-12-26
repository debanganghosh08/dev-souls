class_name NpcTalk
extends LoreStone
## Speaking to somebody. With a HUD that has taken it up (`panel`), pressing the key opens the conversation panel
## on whoever `who` is; without one the words go to the reading card, the next of `lines` each time, and `after`
## swaps them once a flag is set.

signal spoke()
## Asked of the HUD: open the conversation with `who` (a CastNpc or a Companion).
signal talk_requested(who: Node3D)

var speaker: String = ""
var lines: Array = []
## flag -> lines, the last one whose flag is set wins.
var after: Dictionary = {}
## Whoever is spoken to, and whether a panel is listening.
var who: Node3D
var panel: bool = false
var _turn: int = 0


func words() -> Array:
	var out: Array = lines
	for flag: String in after:
		if _flags != null and _flags.has(StringName(flag)):
			out = after[flag]
	return out


func _on_interact(_who: Node) -> void:
	if panel and who != null:
		talk_requested.emit(who)
		spoke.emit()
		return
	var said: Array = words()
	if said.is_empty():
		return
	reading_requested.emit(speaker, str(said[_turn % said.size()]))
	_turn += 1
	spoke.emit()
