extends RefCounted
## A pure function run on a worker thread, with somewhere to leave its answer. The function must not touch a node, a
## server or anything the main thread writes. Whoever starts one waits for it before letting go of what it reads.
## Preloaded, not a class_name.

var answer: Variant = null
var _work: Callable
var _task: int = -1


static func begin(work: Callable) -> RefCounted:
	var job := new()
	job._work = work
	job._task = WorkerThreadPool.add_task(job._run, false, "side job")
	return job


func _run() -> void:
	answer = _work.call()


func done() -> bool:
	return _task < 0 or WorkerThreadPool.is_task_completed(_task)


## Waits if it must; safe to ask twice.
func take() -> Variant:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	return answer
