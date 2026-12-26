extends RefCounted
## Every file that is read off the main thread is asked for here, so that the game can wait for them before it closes: a reader
## still at work when the engine shuts down can leave the window hanging for good (seen once in eight, on a cold first start).
## No class_name.

static var _asked: Dictionary = {}
static var _closing: bool = false


## As ResourceLoader.load_threaded_request; refuses once the game is closing.
static func request(path: String, whole: bool = false) -> Error:
	if _closing:
		return ERR_UNAVAILABLE
	var err: Error = ResourceLoader.load_threaded_request(path, "", whole)
	if err == OK:
		_asked[path] = true
	return err


## True while any file asked for is still being read.
static func busy() -> bool:
	for path: String in _asked.keys():
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return true
		_asked.erase(path)
	return false


static func close() -> void:
	_closing = true


## For the tests.
static func open_again() -> void:
	_closing = false
