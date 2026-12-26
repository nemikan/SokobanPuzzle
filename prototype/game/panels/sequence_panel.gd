extends RefCounted
## Colour panel: press the colours in the order the room's hint gives. A wrong press starts again,
## unless it is the first colour, which counts as the start of a new try.
## Implements the panel interface in prototype/game/INTERFACES.md.


static func state(start: Array, history: Array) -> int:
	var progress := 0
	for i in history:
		if i == start[progress]:
			progress += 1
		else:
			progress = 1 if i == start[0] else 0
	return progress


static func solved(start: Array, history: Array) -> bool:
	return state(start, history) == start.size()


static func press_limit(start: Array) -> int:
	return start.size()
