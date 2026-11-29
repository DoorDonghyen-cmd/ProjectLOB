extends Node
## One tick per processed frame, owned by the view that waits on it (2026-11-25). A coroutine that
## awaits `tick` ends quietly when its view is freed mid-animation (leaving combat during a volley),
## where awaiting the SceneTree's process_frame resumed into a freed instance and logged an error.

signal tick

func _process(_delta: float) -> void:
	tick.emit()
