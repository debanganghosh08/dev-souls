extends "res://tests/test_case.gd"
## The fire behind a window has to compete with the day: leaded glass whose glow follows the clock.

const Forms := preload("res://scripts/systems/structures/kit_forms.gd")


func test_daylight_runs_from_night_to_noon() -> void:
	assert_eq(DayNightCycle.daylight_at(270.0), 0.0, "midnight")
	assert_eq(DayNightCycle.daylight_at(90.0), 1.0, "noon")
	assert_eq(DayNightCycle.daylight_at(350.0), 0.0, "an hour before sunrise")
	var dusk: float = DayNightCycle.daylight_at(175.0)
	assert_true(dusk > 0.05 and dusk < 0.6, "the windows come on while the sun goes down (%.2f)" % dusk)


func test_a_lit_window_is_glass_that_reads_the_clock() -> void:
	var pane := Forms.material("glow") as ShaderMaterial
	assert_not_null(pane, "lit windows are glass")
	assert_true(pane == Forms.material("glow"), "one material for every window")
	var dark := Forms.material("pane") as ShaderMaterial
	assert_true(dark != null and dark.get_shader_parameter(&"strength") == 0.0, "and a dark one is the same glass with no fire")
	assert_true(pane.shader.code.contains("global uniform float daylight"), "it knows the hour")
	assert_true(FileAccess.get_file_as_string("res://project.godot").contains("daylight={"), "and the project declares it")
