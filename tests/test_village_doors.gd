extends "res://tests/test_case.gd"
## Every house of the villages can be walked into. Until 24 Dec the doorsteps of seven village layouts were
## turned round: a block of stairs 1.5 m high climbed AWAY from the sill and walled the doorway up.

const Field := preload("res://scripts/systems/pickup_field.gd")
const Reach := preload("res://tests/support_reach.gd")
const ENTERED: Array[String] = ["mill", "smithy", "townhouse", "townhouse_ruined", "workshop_leanto", "walled_yard", "village_well_house"]
const FLOOR := 0.12


func test_a_person_can_walk_in_at_every_village_door() -> void:
	var hf: Heightfield = Heightfield.from_dict(JSON.parse_string(FileAccess.get_file_as_string("res://data/areas/vale.json")))
	var seen: int = 0
	for site: Dictionary in SiteRegistry.load_area("vale"):
		var layout: String = str(site.get("layout", ""))
		if not layout.contains("/village/") or not layout.get_file().get_basename() in ENTERED:
			continue
		seen += 1
		var reach: RefCounted = Reach.new()
		reach.survey(site, hf)
		var inside: int = 0
		for key: Vector3i in reach.reached:
			var at: Vector3 = reach.reached[key]["at"]
			if absf(at.y - FLOOR) < 0.06 and absf(at.x) < 2.4 and absf(at.z) < 2.4:
				inside += 1
		assert_true(inside >= 12, "%s can be walked into (%d spots on its floor)" % [site["id"], inside])
	assert_true(seen >= 8, "the villages have houses (%d)" % seen)
