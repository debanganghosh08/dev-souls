extends SceneTree
## Turns the files of tools/retarget_ual.py (.cache/ual/ual_<group>.json) into AnimationLibrary resources
## (assets/anim/ual_<group>.res) whose track paths match the character models. Run once, headless:
##   godot --headless --path . --script tools/build_anim.gd
## The .res files are git-ignored like every other asset; without them the cast plays the models' own clips.

const MODELS: Dictionary = {"a": "wick", "b": "man_tunic", "c": "traveller_pack", "folk_man": "folk_man", "folk_lad": "folk_lad",
		"folk_broad": "folk_broad", "folk_elder": "folk_elder", "folk_woman": "folk_woman", "folk_crone": "folk_crone",
		"folk_youth": "folk_youth", "folk_dead": "folk_dead", "folk_bones": "folk_bones", "folk_unlaid": "folk_unlaid", "wanderer": "wanderer"}


func _init() -> void:
	var only: String = OS.get_environment("ONLY_GROUPS") # "folk_man,folk_lad"; empty builds them all
	for group: String in MODELS:
		if (only != "" and not only.split(",").has(group)) or not FileAccess.file_exists("res://.cache/ual/ual_%s.json" % group):
			continue
		var model: Node = (load("res://assets/models/characters/%s.glb" % MODELS[group]) as PackedScene).instantiate()
		var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var base: String = String(player.get_node(player.root_node).get_path_to(skeleton))
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://.cache/ual/ual_%s.json" % group))
		var library := AnimationLibrary.new()
		var missing: Dictionary = {}
		for clip_name: String in data:
			var clip: Dictionary = data[clip_name]
			var step: float = 1.0 / float(clip["fps"])
			var out := Animation.new()
			out.length = float(clip["length"])
			out.loop_mode = Animation.LOOP_LINEAR if int(clip["loop"]) == 1 else Animation.LOOP_NONE
			for bone: String in clip["rot"]:
				if skeleton.find_bone(bone) < 0:
					missing[bone] = true
					continue
				var track: int = out.add_track(Animation.TYPE_ROTATION_3D)
				out.track_set_path(track, NodePath("%s:%s" % [base, bone]))
				var keys: Array = clip["rot"][bone]
				for k: int in keys.size():
					out.rotation_track_insert_key(track, float(k) * step, Quaternion(keys[k][0], keys[k][1], keys[k][2], keys[k][3]).normalized())
			for bone: String in clip["pos"]:
				if skeleton.find_bone(bone) < 0:
					continue
				var track: int = out.add_track(Animation.TYPE_POSITION_3D)
				out.track_set_path(track, NodePath("%s:%s" % [base, bone]))
				var keys: Array = clip["pos"][bone]
				for k: int in keys.size():
					out.position_track_insert_key(track, float(k) * step, Vector3(keys[k][0], keys[k][1], keys[k][2]))
			out.optimize()
			library.add_animation(StringName(clip_name), out)
		var path: String = "res://assets/anim/ual_%s.res" % group
		var err: Error = ResourceSaver.save(library, path, ResourceSaver.FLAG_COMPRESS)
		print("ANIM %s clips=%d save=%s base=%s missing=%s bytes=%d" % [path, library.get_animation_list().size(), error_string(err), base,
				missing.keys(), FileAccess.get_file_as_bytes(path).size()])
		model.free()
	quit()
