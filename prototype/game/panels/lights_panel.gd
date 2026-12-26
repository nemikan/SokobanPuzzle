extends RefCounted
## Light panel: a press flips a light and its orthogonal neighbours on a 3x3 board.
## Implements the panel interface in prototype/game/INTERFACES.md.


static func state(start: Array, history: Array) -> Array:
	var cells := start.duplicate()
	for i in history:
		toggle(cells, i)
	return cells


static func solved(start: Array, history: Array) -> bool:
	return not state(start, history).has(1)


static func press_limit(_start: Array) -> int:
	return 9


static func toggle(cells: Array, i: int) -> void:
	var r := i / 3
	var c := i % 3
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var rr: int = r + d.y
		var cc: int = c + d.x
		if rr >= 0 and rr < 3 and cc >= 0 and cc < 3:
			cells[rr * 3 + cc] = 1 - int(cells[rr * 3 + cc])
