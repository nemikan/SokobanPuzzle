extends RefCounted
## Count panel: three buttons each add their step to a display that wraps at 10.
## start = [target, step_0, step_1, step_2]. Solved when the display shows the target.
## Implements the panel interface in prototype/game/INTERFACES.md.


static func state(start: Array, history: Array) -> int:
	var shown := 0
	for i in history:
		shown = (shown + int(start[1 + int(i)])) % 10
	return shown


static func solved(start: Array, history: Array) -> bool:
	return state(start, history) == int(start[0])


static func press_limit(_start: Array) -> int:
	return 3  # three step buttons
