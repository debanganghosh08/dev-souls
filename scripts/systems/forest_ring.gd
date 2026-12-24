extends RefCounted
## Hill woods: trees over a ring of ground in patches, the way pines hold a valley's sides, planned the way Forest
## plans its other woods (four parallel arrays, nothing grounded yet: slope, water and clearings are the level's).
## A jittered grid instead of dice, so no two trunks meet and the cost is the ring's area and nothing else.

const EDGE := 12.0


## Every ring listed under `rings` in the groves file, one after the other.
static func plan_all(path: String, seed_v: int, mix: Dictionary) -> Dictionary:
	var out: Dictionary = _empty()
	if path == "" or not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var rows: Array = (data as Dictionary).get("rings", []) if data is Dictionary else []
	for i: int in rows.size():
		var one: Dictionary = plan(rows[i], seed_v + 50021 * (i + 1), mix)
		for key: String in out:
			out[key].append_array(one[key])
	return out


## One ring: {centre [x, z], inner, outer, spacing, patch (metres), cover 0..1, scale [least, most]}.
static func plan(row: Dictionary, seed_v: int, mix: Dictionary) -> Dictionary:
	var positions := PackedVector3Array()
	var archetypes := PackedStringArray()
	var yaws := PackedFloat32Array()
	var scales := PackedFloat32Array()
	var inner: float = maxf(0.0, float(row.get("inner", 0.0)))
	var outer: float = float(row.get("outer", 0.0))
	var spacing: float = maxf(3.0, float(row.get("spacing", 8.0)))
	var cover: float = clampf(float(row.get("cover", 0.5)), 0.0, 1.0)
	var names: Array[String] = []
	var total: float = 0.0
	for key: Variant in mix:
		if float(mix[key]) > 0.0:
			names.append(str(key))
			total += float(mix[key])
	if outer <= inner or names.is_empty() or cover <= 0.0:
		return _empty()
	var at: Array = row.get("centre", [0.0, 0.0])
	var size: Array = row.get("scale", [0.8, 1.3])
	var centre := Vector2(float(at[0]), float(at[1]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var patches := FastNoiseLite.new()
	patches.seed = seed_v
	patches.frequency = 1.0 / maxf(8.0, float(row.get("patch", 80.0)))
	var n: int = ceili(outer / spacing)
	for j: int in range(-n, n + 1):
		for i: int in range(-n, n + 1):
			# Every die is thrown for every square, so one square's fate never moves another square's tree.
			var p := Vector2(float(i) + rng.randf_range(-0.38, 0.38), float(j) + rng.randf_range(-0.38, 0.38)) * spacing
			var chance: float = rng.randf()
			var pick: float = rng.randf() * total
			var yaw: float = rng.randf() * TAU
			var scale: float = rng.randf_range(float(size[0]), float(size[1]))
			var d: float = p.length()
			if d < inner or d > outer:
				continue
			var wood: float = smoothstep(0.5 - cover, 0.8 - cover, patches.get_noise_2d(p.x, p.y))
			wood *= smoothstep(inner, inner + EDGE, d) * (1.0 - smoothstep(outer - EDGE, outer, d))
			if chance >= wood:
				continue
			var name: String = names[names.size() - 1]
			for key: String in names:
				pick -= float(mix[key])
				if pick < 0.0:
					name = key
					break
			positions.append(Vector3(centre.x + p.x, 0.0, centre.y + p.y))
			archetypes.append(name)
			yaws.append(yaw)
			scales.append(scale)
	return {"positions": positions, "archetypes": archetypes, "yaws": yaws, "scales": scales}


static func _empty() -> Dictionary:
	return {"positions": PackedVector3Array(), "archetypes": PackedStringArray(), "yaws": PackedFloat32Array(), "scales": PackedFloat32Array()}
