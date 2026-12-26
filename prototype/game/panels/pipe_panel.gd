extends RefCounted
## Pipe panel: each press turns one tile a quarter turn. Solved when every tile points the right way.
## Implements the panel interface in prototype/game/INTERFACES.md.


static func state(start: Array, history: Array) -> Array:
	var turned := start.duplicate()
	for i in history:
		turned[i] = (int(turned[i]) + 1) % 4
	return turned


static func solved(start: Array, history: Array) -> bool:
	var st := state(start, history)
	return not st.has(1) and not st.has(2) and not st.has(3)


static func press_limit(_start: Array) -> int:
	return 9
