extends RefCounted
## Chest puzzle rules. Pure logic, no drawing and no scene access, so it can be tested headless.
##
## Every panel kind follows the same contract (see prototype/game/INTERFACES.md):
##   state(kind, start, history) -> state after the presses in history
##   solved(kind, start, history) -> true when the chest should open
##   press_count_limit(kind, start) -> number of distinct press indices the panel accepts
## A press is an int index. History is the list of presses so far. Undo = drop the last press,
## reset = empty history. Both are therefore free for every kind.


static func state(kind: String, start: Array, history: Array) -> Variant:
	match kind:
		"lights":
			var cells := start.duplicate()
			for i in history:
				toggle_lights(cells, i)
			return cells
		"rotate":
			var turned := start.duplicate()
			for i in history:
				turned[i] = (int(turned[i]) + 1) % 4
			return turned
		"sequence":
			# progress through the target order; a wrong press starts again (or counts if it is the first colour)
			var progress := 0
			for i in history:
				if i == start[progress]:
					progress += 1
				else:
					progress = 1 if i == start[0] else 0
			return progress
	return null


static func solved(kind: String, start: Array, history: Array) -> bool:
	var st = state(kind, start, history)
	match kind:
		"lights":
			return not st.has(1)
		"rotate":
			return not st.has(1) and not st.has(2) and not st.has(3)
		"sequence":
			return st == start.size()
	return false


static func press_count_limit(kind: String, start: Array) -> int:
	match kind:
		"sequence":
			return start.size()
	return 9


static func toggle_lights(cells: Array, i: int) -> void:
	# a press flips the light and its orthogonal neighbours on a 3x3 board
	var r := i / 3
	var c := i % 3
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var rr: int = r + d.y
		var cc: int = c + d.x
		if rr >= 0 and rr < 3 and cc >= 0 and cc < 3:
			cells[rr * 3 + cc] = 1 - int(cells[rr * 3 + cc])
