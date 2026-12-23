class_name NpcTalk
extends LoreStone
## Speaking to somebody: the prompt and the reading card are those of the inscriptions, but the words are the
## speaker's own and move on by one each time. `after` swaps the words once a flag is set.

signal spoke()

var speaker: String = ""
var lines: Array = []
## flag -> lines, the last one whose flag is set wins.
var after: Dictionary = {}
var _turn: int = 0


func words() -> Array:
	var out: Array = lines
	for flag: String in after:
		if _flags != null and _flags.has(StringName(flag)):
			out = after[flag]
	return out


func _on_interact(_who: Node) -> void:
	var said: Array = words()
	if said.is_empty():
		return
	reading_requested.emit(speaker, str(said[_turn % said.size()]))
	_turn += 1
	spoke.emit()
