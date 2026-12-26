extends RefCounted
## W29. Which hand-held thing the player used last, a keyboard or a gamepad, and what an action is called on it, for
## prompts that must name the right button. Whoever shows such a prompt passes the events on to note(). Static.

## Names as they stand on most pads (Godot's own order of the buttons).
const BUTTONS: Dictionary = {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back",
		JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB"}
## A stick that only drifts is nobody's hand.
const MEANT := 0.5

static var in_hand: bool = false


static func note(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > MEANT):
		in_hand = true
	elif event is InputEventKey or event is InputEventMouseButton:
		in_hand = false


## The button of `action` on a pad; "" when it has none.
static func button(action: StringName) -> String:
	for event: InputEvent in InputMap.action_get_events(action) if InputMap.has_action(action) else ([] as Array[InputEvent]):
		if event is InputEventJoypadButton:
			return str(BUTTONS.get((event as InputEventJoypadButton).button_index, "?"))
	return ""


## What to press for `action` with what is in the player's hands now.
static func label(action: StringName, fallback: String = "?") -> String:
	var named: String = button(action) if in_hand else ""
	return named if named != "" else UiUtil.action_key_label(action, fallback)


## Both at once, for a list of the controls: "K / X".
static func both(action: StringName, fallback: String = "?") -> String:
	var named: String = button(action)
	return UiUtil.action_key_label(action, fallback) + (" / " + named if named != "" else "")


## The controls as the inventory lists them under the bag.
static func controls() -> String:
	return "%s    %s\n%s" % [UiText.text("inventory_hint") % [
		UiUtil.action_key_label(&"inventory", "Tab"), UiUtil.action_key_label(&"ui_accept", "Enter"),
	], UiText.text("controls_hint") % [
		UiUtil.action_key_label(&"torch", "T"), UiUtil.action_key_label(&"use_quick", "Q"),
		UiUtil.action_key_label(&"next_quick", "R"), UiUtil.action_key_label(&"guard", "Ctrl"),
		UiUtil.action_key_label(&"lock_on", "X"),
	], UiText.text("heart_hint") % [both(&"heart_kiss", "K"), both(&"heart_no", "N")]]
