extends "res://tests/test_case.gd"
## W29: the kiss, the embrace and the kind no are actions with a key and a pad's button each, that nothing else uses, and
## the prompt names the one in the player's hands; and Riya and Sophie are up from noon into the evening.

const Pad := preload("res://scripts/ui/pad.gd")
const HeartOpen := preload("res://scripts/systems/romance/heart_open.gd")
const Women := preload("res://scripts/systems/people/women.gd")


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func test_both_have_a_key_and_a_button_of_their_own() -> void:
	for row: Array in [[HeartOpen.TAKE, KEY_K, JOY_BUTTON_X], [HeartOpen.KIND_NO, KEY_N, JOY_BUTTON_LEFT_SHOULDER]]:
		assert_true(InputMap.has_action(row[0]), "%s is in project.godot" % row[0])
		assert_eq(InputMap.action_get_events(row[0]).size(), 2, "%s: one key, one button" % row[0])
		for event: InputEvent in [_key(row[1]), _button(row[2])]:
			assert_true(event.is_action(row[0]), "%s answers to %s" % [row[0], event.as_text()])
			for other: StringName in InputMap.get_actions():
				# Godot's own colour picker uses that button; the game has none
				assert_true(other == row[0] or String(other).begins_with("ui_colorpicker") or not event.is_action(other), "%s is not also %s" % [event.as_text(), other])


func test_the_prompt_names_what_is_in_the_hand() -> void:
	Pad.note(_key(KEY_W))
	assert_eq([Pad.label(HeartOpen.TAKE), Pad.label(HeartOpen.KIND_NO)], ["K", "N"], "on the keyboard")
	Pad.note(_button(JOY_BUTTON_A))
	assert_eq([Pad.label(HeartOpen.TAKE), Pad.label(HeartOpen.KIND_NO)], ["X", "LB"], "on a pad, whatever was pressed on it")
	var drift := InputEventJoypadMotion.new()
	Pad.note(_key(KEY_W))
	drift.axis_value = 0.1
	Pad.note(drift)
	assert_eq(Pad.label(HeartOpen.TAKE), "K", "a stick that drifts is no hand")
	assert_eq(Pad.label(&"guard", "Ctrl"), UiUtil.action_key_label(&"guard", "Ctrl"), "an action without a button keeps its key")
	assert_true(Pad.controls().contains("[K / X]") and Pad.controls().contains("[N / LB]"), "and the bag lists both")


func test_the_two_night_folk_are_up_from_noon() -> void:
	for id: String in ["riya", "sophie"]:
		var woman: Dictionary = Women.of(id)
		var up: float = 0.0
		for i: int in 32: # noon to eight, by the quarter hour
			up += 0.25 if not Women.asleep(woman, 12.0 + i * 0.25) else 0.0
		assert_eq(up, 8.0, id + ": all afternoon and into the evening")
		assert_true(Women.asleep(woman, 9.0), id + " still sleeps after her night")
		assert_true(Women.place_at(woman, 13.0).distance_to(Vector2(float(woman["at"][0]), float(woman["at"][1]))) < 14.0, id + ": near her post")
