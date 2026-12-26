extends RefCounted
## W23-B. What the women wear, read from disk on a thread, one file at a time, from the moment the level stands. A
## woman made for the first time otherwise stops a frame for 40 to 80 ms while her cloth, skin and figure are read;
## made from what is already in memory she costs a few. Whatever is read is kept: FolkLook keeps its materials too.

const DressBook := preload("res://scripts/systems/dress_book.gd")
const Reading := preload("res://scripts/systems/reading.gd")
const MODELS := "res://assets/models/"

var _wait: PackedStringArray = PackedStringArray()
var _kept: Array[Resource] = []
var _now: String = ""


func setup(women: Dictionary) -> void:
	var seen: Dictionary = {}
	for id: String in women:
		var path: String = MODELS + DressBook.model_path(str((women[id]["look"] as Dictionary).get("model", "")))
		seen[path] = true
	var sheets: Dictionary = FolkLook.sheets()
	for sheet: String in sheets:
		if sheet.begins_with("Skin_") and not sheet.begins_with("Skin_w_"):
			continue
		for map: String in ["albedo", "normal", "orm"]:
			if (sheets[sheet] as Dictionary).has(map):
				seen[str(sheets[sheet][map])] = true
	for path: String in seen:
		_wait.append(path)


func left() -> int:
	return _wait.size() + (1 if _now != "" else 0)


## One look at the reader; called a few times a second.
func step() -> void:
	if _now != "":
		var status: int = ResourceLoader.load_threaded_get_status(_now)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_kept.append(ResourceLoader.load_threaded_get(_now))
		_now = ""
	while not _wait.is_empty() and _now == "":
		var path: String = _wait[_wait.size() - 1]
		_wait.remove_at(_wait.size() - 1)
		if not ResourceLoader.exists(path):
			continue
		if ResourceLoader.has_cached(path):
			_kept.append(load(path))
			continue
		if Reading.request(path) == OK:
			_now = path
