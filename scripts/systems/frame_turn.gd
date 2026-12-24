extends RefCounted
## One heavy thing a frame. Trees, dressing, sites and people all come and go by the same few metres walked, so they
## used to land in the same frame and that frame was three long. Whoever has something to put into the world asks for
## the turn first and waits for the next frame when it is taken. Preloaded, not a class_name.

static var _taken: int = -1


static func take() -> bool:
	var now: int = Engine.get_process_frames()
	if now == _taken:
		return false
	_taken = now
	return true
