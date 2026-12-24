extends "res://tests/test_case.gd"
## The player's body gives way when the camera is on top of it (camera_fade.gd), and comes back whole.

const Fade := preload("res://scripts/systems/camera_fade.gd")


func test_solid_at_the_usual_distance_and_gone_at_arms_length() -> void:
	assert_eq(Fade.share(Vector3(0.42, 1.6, 3.9)), 1.0, "where the camera normally stands the body is solid")
	assert_eq(Fade.share(Vector3(0.78, 1.9, 1.2)), 1.0, "and close in a fight it still is")
	assert_eq(Fade.share(Vector3(0.42, 1.6, 0.0)), 0.0, "at the shoulder with the arm shut it is gone")
	assert_eq(Fade.share(Vector3(0.0, 1.0, 0.3)), 0.0, "low against the back as well")
	var half: float = Fade.share(Vector3(0.0, 1.6, 0.8))
	assert_true(half > 0.05 and half < 0.95, "between the two it is thinning (%.2f)" % half)


func test_everything_worn_fades_and_comes_back_as_it_was() -> void:
	var body := Node3D.new()
	var rig := Node3D.new()
	var coat := MeshInstance3D.new()
	var glow := MeshInstance3D.new()
	var lens := MeshInstance3D.new()
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(coat)
	coat.add_child(glow)
	body.add_child(rig)
	rig.add_child(lens)
	var fade := Fade.new()
	fade._gather(body, rig)
	fade._apply(0.0)
	assert_eq(coat.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "the coat leaves its shadow behind")
	assert_eq(glow.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "what never cast one does not begin to")
	assert_true(glow.transparency > 0.9, "and is as good as gone")
	assert_eq(lens.transparency, 0.0, "nothing of the camera's own is touched")
	fade._apply(1.0)
	assert_eq(coat.transparency, 0.0, "back in full")
	assert_eq(coat.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "with its shadow as before")
	body.free()
