extends "res://tests/test_case.gd"
## The picture quality option: remembered, clamped, and really handed to the viewport.

const PATH := "user://test_quality.cfg"


func teardown() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_every_tier_has_a_name_and_costs_no_less_than_the_one_below() -> void:
	assert_eq(GraphicsQuality.NAMES.size(), GraphicsQuality.TIERS.size(), "one name a tier")
	for key: String in GraphicsQuality.NAMES:
		assert_ne(UiText.text(key), key, "%s has words" % key)
	for i: int in range(1, GraphicsQuality.TIERS.size()):
		for part: String in ["scale", "msaa", "shadow", "filter"]:
			assert_true(float(GraphicsQuality.TIERS[i][part]) >= float(GraphicsQuality.TIERS[i - 1][part]),
				"tier %d draws at least as much %s as tier %d" % [i, part, i - 1])


func test_quality_is_remembered_and_clamped() -> void:
	var s: GameSettings = GameSettings.load_settings(PATH)
	assert_eq(s.quality, GraphicsQuality.DEFAULT, "High until it is changed")
	s.quality = GraphicsQuality.Tier.LOW
	s.save_settings()
	assert_eq(GameSettings.load_settings(PATH).quality, GraphicsQuality.Tier.LOW, "Low is remembered")
	s.quality = 99
	s.save_settings()
	assert_eq(GameSettings.load_settings(PATH).quality, GraphicsQuality.Tier.ULTRA, "a nonsense value is clamped")


func test_a_tier_reaches_the_viewport() -> void:
	var view := SubViewport.new()
	GraphicsQuality.apply(GraphicsQuality.Tier.MEDIUM, view)
	assert_eq(view.scaling_3d_mode, Viewport.SCALING_3D_MODE_FSR2, "Medium is upscaled")
	assert_false(view.use_taa, "FSR2 does its own smoothing over time")
	GraphicsQuality.apply(GraphicsQuality.Tier.HIGH, view)
	assert_eq(view.scaling_3d_mode, Viewport.SCALING_3D_MODE_BILINEAR, "High is drawn at full size")
	assert_true(is_equal_approx(view.scaling_3d_scale, 1.0), "at the window's own size")
	assert_eq(view.msaa_3d, Viewport.MSAA_2X, "with 2x MSAA for the foliage edges")
	assert_true(view.use_taa, "and TAA")
	view.free()
	GraphicsQuality.apply(GraphicsQuality.DEFAULT, Engine.get_main_loop().root)
