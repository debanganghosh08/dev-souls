extends SceneTree
## Writes data/spawns/vale.json: where the enemies, the bosses and the people of C-CAST stand. The lists below
## say what belongs where; the script finds each body a dry, level, open spot nearby and refuses what does not
## fit. Rows with a height (`y`) stand on built floors and are taken as they are.
##   godot --headless --path . --script tools/place_cast.gd

const OUT := "res://data/spawns/vale.json"
const SPAWN_CLEAR := 42.0
## Nobody hostile stands this near a waygate: whoever steps out of one gets a breath first.
const GATE_CLEAR := 22.0
const VILLAGES: Array = [[-120, 250, 78], [221, 166, 58], [-208, -202, 52], [-73, -343, 34], [-73, -285, 40]]
const MAX_SLOPE := 27.0
## Where the middle of these islands stood when the lists were written: whatever begins with the prefix moves
## with its island, so after an island has been moved it is enough to run this again.
const ANCHORS: Dictionary = {"cinder": Vector2(790, -790), "forge": Vector2(790, -790), "sallow": Vector2(690, 730), "bones": Vector2(690, 730),
		"boss_unlaid": Vector2(690, 730), "hoar": Vector2(-840, 230)}
const ISLAND_OF: Dictionary = {"forge": "cinder", "bones": "sallow", "boss_unlaid": "sallow"}
const APART := 2.6

# id, kind, x, z, how many, spread (m), patrol (m)
const GROUPS: Array = [
	# the old road from the broken village to the castle: lightly
	["broken_village", "ruined_soldier", -200, 140, 4, 26, 7], ["broken_village_bow", "archer", -186, 128, 1, 14, 3],
	["west_road", "ruined_soldier", -112, 82, 1, 10, 8], ["west_road_dogs", "wolf", -140, 40, 2, 16, 12],
	["cutting", "hunter", -146, -30, 2, 14, 7], ["castle_road", "ruined_soldier", 118, -84, 2, 12, 7], ["castle_road_low", "ruined_soldier", 100, -52, 1, 14, 8],
	# the siege ground and the castle's skirts
	["siege", "ruined_soldier", 224, -108, 3, 16, 6], ["siege_bow", "archer", 214, -100, 2, 14, 3], ["picket", "ruined_soldier", 140, -146, 2, 10, 5],
	["castle_gate_out", "castle_guard", 224, -120, 2, 8, 0],
	# war camps
	["camp_a", "ruined_soldier", -288, 102, 3, 13, 5], ["camp_a_bow", "archer", -280, 92, 1, 14, 3], ["camp_b", "ruined_soldier", 168, -88, 2, 13, 5],
	["camp_c", "ruined_soldier", -59, -240, 2, 14, 6], ["camp_d", "hunter", 82, 295, 2, 13, 6], ["camp_e", "ruined_soldier", -277, 241, 2, 13, 5],
	# woods
	["holt", "hunter", 296, 14, 3, 24, 9], ["holt_dogs", "wolf", 262, 46, 2, 20, 14], ["mirewood", "giant_spider", 34, -232, 3, 22, 8],
	["fellwood", "giant_spider", -262, -150, 2, 20, 8], ["hedge", "hunter", -268, 26, 1, 14, 9],
	# water's edge
	["sunken_field", "drowned", -14, -178, 3, 20, 4], ["wide_water", "drowned", 92, -262, 2, 16, 4], ["last_mouth", "drowned", -180, -268, 2, 16, 4],
	["pond_north", "drowned", -66, -48, 1, 26, 4],
	# graves, towers, ruins
	["mere_graves", "skeleton", -32, 292, 3, 20, 5], ["graveyard_east", "skeleton", 150, 62, 2, 16, 5], ["graveyard_north", "skeleton", -74, 171, 2, 13, 5],
	["ashfarm", "rat", -215, -118, 4, 13, 6], ["barn_rats", "rat", -290, -60, 3, 13, 6], ["cold_watch", "bat", -155, -103, 2, 12, 8],
	["green_watch", "bat", 252, 78, 2, 12, 8], ["hill_tower", "archer", 332, 146, 1, 10, 3], ["fallen_ring", "ruined_soldier", 304, -34, 2, 16, 6],
	["wolves_south", "wolf", 20, 350, 3, 20, 14], ["dragon_rats", "rat", -96, 170, 2, 14, 6],
	# the Farrow
	["farrow_gate", "ruined_soldier", -650, -650, 2, 12, 5], ["farrow_lane", "drowned", -690, -690, 4, 20, 5], ["farrow_lip", "drowned", -714, -712, 3, 16, 4],
	["farrow_sheds", "rat", -690, -742, 4, 16, 6], ["farrow_moor", "hunter", -770, -660, 2, 24, 9], ["farrow_far", "wolf", -762, -792, 3, 44, 14],
	["farrow_causeway", "drowned", -628, -628, 1, 14, 4],
	# the Keel
	["keel_foot", "skeleton", -438, 768, 3, 18, 5], ["keel_wood", "wolf", -456, 780, 2, 16, 8], ["keel_gate", "castle_guard", -360, 818, 2, 9, 3],
	["keel_crown", "archer", -346, 852, 1, 10, 3], ["keel_back", "skeleton", -306, 868, 2, 14, 5],
	# the Spine
	["spine_brood", "giant_spider", 806, 18, 2, 16, 7], ["spine_bats", "bat", 858, 72, 2, 18, 9], ["spine_wrecked", "drowned", 812, 56, 2, 22, 4],
	# the Cinder: the burnt wood, the forge's door, the crater
	["cinder_wood", "ruined_soldier", 752, -724, 3, 18, 7], ["cinder_wood_far", "hunter", 716, -776, 2, 22, 9], ["cinder_door", "ruined_soldier", 744, -760, 2, 12, 5],
	["cinder_bow", "archer", 772, -738, 1, 14, 3], ["cinder_mouth", "castle_guard", 776, -792, 2, 9, 3],
	["cinder_crater", "ruined_soldier", 812, -806, 3, 12, 6], ["cinder_crater_bow", "archer", 824, -826, 2, 10, 3], ["cinder_bats", "bat", 798, -826, 2, 14, 8],
	# the Sallow: dry knolls in the mire, the graves on the hill
	["sallow_knoll_a", "drowned", 631, 698, 2, 8, 3], ["sallow_knoll_b", "drowned", 664, 783, 2, 7, 3], ["sallow_knoll_c", "giant_spider", 739, 787, 2, 9, 5],
	["sallow_knoll_d", "drowned", 721, 638, 2, 8, 3], ["sallow_knoll_e", "drowned", 773, 726, 2, 7, 3], ["sallow_graves", "skeleton", 722, 698, 3, 14, 4],
	["sallow_rim", "giant_spider", 690, 838, 2, 18, 5], ["sallow_path", "drowned", 672, 704, 1, 6, 2],
	# the Hoar: wolves on the shelf, a watch nobody relieved on the crown
	["hoar_shelf", "wolf", -768, 252, 3, 18, 12], ["hoar_foot", "castle_guard", -770, 226, 2, 10, 3], ["hoar_wood", "hunter", -786, 200, 2, 20, 9],
	["hoar_back", "wolf", -846, 300, 3, 20, 12],
]

# built floors: id, kind, x, y, z, yaw, patrol
const PLACED: Array = [
	["ward_west", "castle_guard", 184.0, 16.2, -150.0, 160.0, 4.0], ["ward_middle", "castle_guard", 203.0, 16.2, -158.0, 180.0, 5.0],
	["ward_east", "castle_guard", 216.0, 16.2, -150.0, 200.0, 4.0], ["ward_bow", "archer", 208.0, 16.2, -165.0, 180.0, 2.0],
	["ward_soldier", "ruined_soldier", 193.0, 16.2, -165.0, 180.0, 4.0], ["keep_guard", "castle_guard", 216.0, 16.2, -170.0, 180.0, 1.5],
	["keep_postern", "castle_guard", 193.0, 16.1, -183.2, 180.0, 1.0], ["keep_solar", "castle_guard", 190.5, 28.1, -197.0, 180.0, 1.5],
	["keep_loft", "ruined_soldier", 191.0, 40.1, -194.5, 150.0, 2.0], ["keep_loft_bow", "archer", 185.5, 40.1, -196.0, 230.0, 0.0],
	["keep_roof", "archer", 185.5, 50.1, -200.0, 180.0, 1.0],
	["chapel_bones", "skeleton", 183.5, 16.2, -172.0, 180.0, 1.5],
	["unlaid_door", "castle_guard", 206.0, 16.2, -176.0, 180.0, 1.5],
	# the Sallow's catacomb, room by room (floor at -9.55)
	["bones_ossuary_1", "skeleton", 684.0, -9.5, 694.0, 200.0, 1.5], ["bones_ossuary_2", "skeleton", 693.0, -9.5, 694.0, 160.0, 1.5],
	["bones_rest_1", "skeleton", 669.0, -9.5, 711.0, 270.0, 2.0], ["bones_rest_2", "skeleton", 667.0, -9.5, 716.5, 270.0, 2.0],
	["bones_drowned_1", "drowned", 670.5, -9.5, 733.0, 0.0, 1.5], ["bones_drowned_2", "drowned", 671.5, -9.5, 739.0, 0.0, 1.5],
	["bones_embalmers", "skeleton", 691.0, -9.5, 733.0, 90.0, 2.0], ["bones_rats_1", "rat", 710.0, -9.5, 736.0, 90.0, 2.0], ["bones_rats_2", "rat", 707.5, -9.5, 736.0, 90.0, 2.0],
	# the Hoar's crown (court at +34)
	["hoar_court_1", "castle_guard", -835.0, 34.1, 226.0, 270.0, 3.0], ["hoar_court_2", "castle_guard", -847.0, 34.1, 224.5, 270.0, 3.0],
	["hoar_court_bow", "archer", -855.0, 34.1, 232.0, 270.0, 2.0], ["hoar_cells", "skeleton", -840.5, 34.1, 246.0, 0.0, 2.0],
	["hoar_hall_1", "skeleton", -846.0, 34.3, 216.0, 180.0, 1.5], ["hoar_hall_2", "skeleton", -846.0, 34.3, 211.0, 180.0, 1.5], ["hoar_cloister", "skeleton", -863.5, 34.1, 218.0, 180.0, 1.5],
	# inside the Cinder's forge
	["forge_nave", "ruined_soldier", 762.8, 4.3, -762.8, 135.0, 1.5],
]

# id, kind, x, z, yaw, arena, spread, floor height or null
const BOSSES: Array = [
	["boss_keel", "boss_keel", -337.0, 839.0, 60.0, 19.0, 5.0, null],
	["boss_unlaid", "boss_unlaid", 731.0, 714.0, 148.0, 14.0, 0.0, -9.5],
	["boss_morrow", "boss_morrow", 189.0, -198.9, 180.0, 7.0, 0.0, 16.1], # and its "room", by hand
	["boss_weaver", "boss_weaver", 894.0, 34.0, 90.0, 24.0, 8.0, null],
]

# who, x, z, yaw, spread, (floor height)
const PEOPLE: Array = [
	["maren", 57.0, 84.0, 40.0, 5.0], ["aldous", 192.0, -128.5, 200.0, 4.0], ["bell_ringer", 92.0, 134.0, 180.0, 6.0], ["pell", 60.0, 46.0, 40.0, 18.0],
	["oduya", 120.0, 281.0, 150.0, 6.0], ["bram", -118.0, 66.0, 90.0, 8.0], ["bog_fisher", -124.0, -58.0, 200.0, 6.0], ["deer_speaker", 0.0, 210.0, 0.0, 10.0],
	["salt_merchant", -164.0, 262.0, 90.0, 6.0], ["vesna", -248.0, -222.0, 120.0, 8.0], ["prophet", -232.0, 14.0, 250.0, 6.0], ["tam", 60.0, 236.0, 60.0, 8.0],
	["pilgrim", 98.0, 58.0, 90.0, 16.0],
	["sweeper", -120.0, 245.0, 0.0, 3.0], ["water_carrier", -119.0, 242.0, 0.0, 3.0], ["old_talker", -122.0, 263.0, 90.0, 2.5], ["old_listener", -119.4, 264.0, 270.0, 4.5],
	["smith_hand", -128.0, 220.0, 90.0, 3.0], ["gate_watch", -116.0, 204.0, 0.0, 3.0], ["reaper", -170.0, 296.0, 0.0, 6.0], ["planter", -160.0, 300.0, 0.0, 6.0],
	["fold_boy", -92.0, 233.0, 20.0, 3.0], ["market_wife", -110.5, 246.0, 270.0, 2.5], ["drunk", -112.0, 233.0, 200.0, 3.0],
	["wood_carrier", -204.0, -206.0, 0.0, 4.0], ["pyre_keeper", -213.0, -204.0, 90.0, 4.0], ["ferry_wife", -73.0, -285.0, 180.0, 6.0], ["net_mender", -80.0, -290.0, 180.0, 6.0],
]

var _hf: Heightfield
var _out: KeepOutMask
var _holes: Array[Rect2]
var _spawn: Vector2
var _taken: Array[Vector2] = []
var _centres: Dictionary = {}


func _init() -> void:
	var area: Dictionary = EnemyTable.read("res://data/areas/vale.json")
	_hf = Heightfield.from_dict(area)
	for island: Dictionary in area.get("islands", []):
		_centres[island["name"]] = Vector2(island["centre"][0], island["centre"][1])
	_out = SiteRegistry.keep_out("vale", 0.6)
	_holes = _hf.holes()
	var at: Vector3 = _hf.spawn_point()
	_spawn = Vector2(at.x, at.z)
	var enemies: Array = []
	var failed: int = 0
	for row: Array in BOSSES:
		var spot: Vector2 = Vector2(row[2], row[3]) + _shift(row[0])
		var entry: Dictionary = {"id": row[0], "kind": row[1]}
		if row[7] == null:
			spot = _find(spot, float(row[6]), 2.2, false)
			if spot == Vector2.INF:
				failed += 1
				print("PLACE no room for ", row[0])
				continue
		else:
			entry["y"] = row[7]
		entry.merge({"x": snappedf(spot.x, 0.1), "z": snappedf(spot.y, 0.1), "yaw": row[4], "patrol": 0.0, "arena": row[5]})
		_taken.append(spot)
		enemies.append(entry)
	for row: Array in PLACED:
		var at_floor: Vector2 = Vector2(row[2], row[4]) + _shift(row[0])
		enemies.append({"id": row[0], "kind": row[1], "x": snappedf(at_floor.x, 0.1), "y": row[3], "z": snappedf(at_floor.y, 0.1), "yaw": row[5], "patrol": row[6]})
	for row: Array in GROUPS:
		var middle: Vector2 = Vector2(row[2], row[3]) + _shift(row[0])
		for i: int in int(row[4]):
			var spot: Vector2 = _find(middle, float(row[5]), 0.9, true)
			if spot == Vector2.INF:
				failed += 1
				print("PLACE no room for %s %d" % [row[0], i])
				continue
			_taken.append(spot)
			var yaw: float = fposmod(rad_to_deg(middle.angle_to_point(spot)) + 90.0 + i * 37.0, 360.0)
			enemies.append({"id": "%s_%d" % [row[0], i + 1], "kind": row[1], "x": snappedf(spot.x, 0.1), "z": snappedf(spot.y, 0.1), "yaw": snappedf(yaw, 1.0), "patrol": float(row[6])})
	var people: Array = []
	for row: Array in PEOPLE:
		var spot: Vector2 = _find(Vector2(row[1], row[2]), float(row[4]), 0.45, false)
		if spot == Vector2.INF:
			failed += 1
			print("PLACE no room for ", row[0])
			continue
		_taken.append(spot)
		people.append({"who": row[0], "x": snappedf(spot.x, 0.1), "z": snappedf(spot.y, 0.1), "yaw": row[3]})
	var lines: PackedStringArray = PackedStringArray()
	lines.append('{\n\t"_comment": "C-CAST: who stands where in the Vale and on its islands, read by CastDirector. Written by tools/place_cast.gd, safe to edit by hand (tests/test_c_cast.gd checks every row). x, z in world metres, yaw in degrees (0 looks to -Z); y only for a built floor. enemies: kind from data/enemies.json, patrol radius (0 stands guard), arena = the ring in which a boss wakes. people: who from data/npcs.json.",\n\t"enemies": [')
	for i: int in enemies.size():
		lines.append("\t\t%s%s" % [JSON.stringify(enemies[i], "", false), "," if i < enemies.size() - 1 else ""])
	lines.append('\t],\n\t"people": [')
	for i: int in people.size():
		lines.append("\t\t%s%s" % [JSON.stringify(people[i], "", false), "," if i < people.size() - 1 else ""])
	lines.append("\t]\n}")
	var file: FileAccess = FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	print("PLACE enemies=%d people=%d failed=%d spawn=%s" % [enemies.size(), people.size(), failed, _spawn])
	quit()


func _shift(id: String) -> Vector2:
	for prefix: String in ANCHORS:
		if id.begins_with(prefix):
			return (_centres.get(ISLAND_OF.get(prefix, prefix), ANCHORS[prefix]) as Vector2) - (ANCHORS[prefix] as Vector2)
	return Vector2.ZERO


# The nearest good spot to a wish that moves round the group's centre, so a group spreads instead of queueing.
func _find(centre: Vector2, spread: float, body: float, hostile: bool) -> Vector2:
	var start: float = float(_taken.size()) * 2.399
	for i: int in 160:
		var r: float = spread * sqrt(float(i) / 160.0) if not hostile else spread * sqrt(fposmod(float(i) * 0.618 + 0.35, 1.0))
		var at: Vector2 = centre + Vector2.from_angle(start + float(i) * 2.399) * r
		if _good(at, body, hostile):
			return at
	return Vector2.INF


func _good(at: Vector2, body: float, hostile: bool) -> bool:
	if hostile:
		if at.distance_to(_spawn) < SPAWN_CLEAR:
			return false
		for gate: Dictionary in Waygates.destinations():
			var stands: Array = (gate["site"] as Dictionary)["at"]
			if at.distance_to(Vector2(float(stands[0]), float(stands[1]))) < GATE_CLEAR:
				return false
		for village: Array in VILLAGES:
			if at.distance_to(Vector2(village[0], village[1])) < float(village[2]):
				return false
	if _hf.is_underwater(at.x, at.y) or _hf.in_river(at.x, at.y, 1.5) or _hf.slope_at(at.x, at.y) > (MAX_SLOPE if body < 2.0 else 16.0):
		return false
	if _out.blocks_near(at.x, at.y, body) or Heightfield.point_in_holes(_holes, at.x, at.y):
		return false
	for other: Vector2 in _taken:
		if other.distance_to(at) < (APART if hostile else 1.6):
			return false
	return true
