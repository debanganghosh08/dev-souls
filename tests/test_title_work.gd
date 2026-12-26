extends "res://tests/test_case.gd"
## The worker behind the title screen: what it reads, the order it builds in, and that it can be put down at any time.

const TitleWork := preload("res://scripts/systems/title_work.gd")


func test_files_are_named_once_and_exist() -> void:
	var sites: Array[Dictionary] = SiteRegistry.load_area(TitleWork.SITES)
	var files: PackedStringArray = TitleWork.files(sites)
	var seen: Dictionary = {}
	for path: String in files:
		seen[path] = true
		assert_true(ResourceLoader.exists(path), "%s is there to be read" % path)
	assert_eq(seen.size(), files.size(), "no file is asked for twice")
	assert_true(files.size() > 20, "the sites and the scatter name their files")


func test_the_nearest_site_is_built_first() -> void:
	var sites: Array[Dictionary] = SiteRegistry.load_area(TitleWork.SITES)
	var from := Vector3(40.0, 3.0, -60.0)
	var sorted: Array[Dictionary] = TitleWork.nearest_first(sites, from)
	assert_eq(sorted.size(), sites.size(), "every site is kept")
	var last: float = -1.0
	for site: Dictionary in sorted:
		var at: Vector3 = SiteRegistry.site_transform(site, 0.0).origin
		var far: float = Vector2(at.x - from.x, at.z - from.z).length()
		assert_true(far >= last - 0.01, "%s comes after nearer ones" % str(site.get("id", "")))
		last = far


func test_a_worker_never_started_is_ready_at_once() -> void:
	assert_true(TitleWork.new().finish(), "nothing to wait for")
