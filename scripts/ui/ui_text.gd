extends RefCounted
class_name UiText
## Every player-facing UI string comes from data/ui_text.json. The English table below is only the fallback
## so a missing or broken file never leaves a blank button.

const PATH := "res://data/ui_text.json"
const DEFAULTS: Dictionary = {
	"title": "DEV SOULS",
	"subtitle": "Hollowmere lies cold",
	"continue": "Continue",
	"new_journey": "New Journey",
	"settings": "Settings",
	"quit": "Quit",
	"confirm_unmake": "This will unmake your journey.",
	"begin_anew": "Begin anew",
	"keep": "Keep",
	"loading": "Awakening…",
	"you_faded": "YOU FADED",
	"resume": "Resume",
	"save_and_quit": "Save and Quit to Title",
	"prompt_format": "[%s]  %s",
	"acquired": "Acquired — %s",
	"acquired_amount": "%s ×%d",
	"lore_dismiss": "[%s]  close",
	"settings_title": "Settings",
	"master_volume": "Master volume",
	"music_volume": "Music volume",
	"sfx_volume": "Effects volume",
	"mouse_sensitivity": "Mouse sensitivity",
	"invert_y": "Invert vertical look",
	"fullscreen": "Fullscreen",
	"vsync": "Vertical sync",
	"fps_cap": "Frame cap",
	"fps_unlimited": "Unlimited",
	"quality": "Graphics quality",
	"quality_low": "Low",
	"quality_medium": "Medium",
	"quality_high": "High",
	"quality_ultra": "Ultra",
	"reset_defaults": "Reset to defaults",
	"back": "Back",
	"unarmed": "Unarmed",
	"inventory_title": "Carried",
	"inventory_progress": "%d of %d found",
	"kindling_progress": "Kindling  %d of %d",
	"unknown_item": "???",
	"not_yet_found": "Not yet found.",
	"row_count": "%s  ×%d",
	"count_line": "Carried  ×%d",
	"kind_kindling": "Kindling",
	"kind_fragment": "Name Fragments",
	"kind_key": "Keys",
	"kind_tool": "Tools",
	"kind_lore": "Writings",
	"kind_keepsake": "Keepsakes",
	"kind_garment": "Clothes",
	"equip": "Equip",
	"equipped": "Equipped",
	"inventory_hint": "[%s]  close    [%s]  equip",
	"item_card_hint": "[%s]  continue",
	# The endgame (scripts/systems/hearth.gd). DRAFT WORDING pending O-3: the owner's voice, not an agent's.
	"hearth_prompt": "Kindle",
	"rest_prompt": "Rest",
	"hearth_sealed": "The water has not left this place yet.",
	"hearth_needs": "It will not take you yet. Still wanting: %s",
	"hearth_spent": "There is nothing here left to light.",
	"ending_rekindle_title": "THE HEARTH REMEMBERS",
	"ending_rekindle_body": "You spoke the name into the fire, and the fire took it back. Dawn finds Hollowmere warm, and finds you a stub of wax, content.",
	"ending_become_title": "YOU ARE THE FLAME",
	"ending_become_body": "Nameless, it could only feed. The valley is warm again. Warm is all you are now.",
	"ending_dismiss": "[%s]  rest",
	"kind_weapon": "Arms",
	"kind_shield": "Shields",
	"kind_armour": "Armour",
	"kind_ring": "Rings",
	"kind_consumable": "Food and Remedies",
	"kind_writing": "Papers",
	"kind_curio": "Curios",
	"put_on": "Put on",
	"take_off": "Take off",
	"to_quick_slot": "Keep ready",
	"in_quick_slot": "Kept ready",
	"quick_line": "[%s]  %s  ×%d",
	"running_line": "%s  %d s",
	"controls_hint": "[%s]  torch    [%s]  use    [%s]  next    [%s]  guard",
	"heart_hint": "Beside a beloved:  [%s]  a kiss    hold it  an embrace    [%s]  a kind no",
	"torch_hint": "It is dark. Press %s to raise your torch.",
	"use_whole": "You are whole. Save it.",
	"use_no_weapon": "There is nothing in your hand to coat.",
	"pickup_prompt": "Take the %s",
	"talk_hint": "[1-4]  answer    [%s]  leave",
	"talk_received": "Received: %s",
	"talk_given": "Given: %s",
	"talk_marked": "Worth finding: %s",
	"talk_trust": "She thinks better of you.",
	"talk_travels": "%s walks with you.",
	"said_format": "%s:  %s",
}

static var _table: Dictionary = {}
static var _loaded: bool = false


static func text(key: String) -> String:
	if not _loaded:
		_table = _load(PATH)
		_loaded = true
	if _table.has(key) and _table[key] is String:
		return _table[key]
	if DEFAULTS.has(key):
		return DEFAULTS[key]
	push_warning("UiText: no string for '%s'" % key)
	return key


## Tests use this to point at a throwaway file; the game never calls it.
static func reload_from(path: String = PATH) -> void:
	_table = _load(path)
	_loaded = true


static func _load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("UiText: %s missing, using built-in English" % path)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		push_error("UiText: %s is not a valid JSON object, using built-in English" % path)
		return {}
	return json.data
