extends RefCounted
## Chain panel: a press flips its whole row of the 3x3 board and the row below it (no wrap).
## Solved when every row reads 1 0 1. The three row effects are independent over GF(2),
## so every start can be cleared with at most three presses.
## Implements the panel interface in prototype/game/INTERFACES.md.

const TARGET := [1, 0, 1, 1, 0, 1, 1, 0, 1]


static func state(start: Array, history: Array) -> Array:
	var cells: Array = []
	for v in start:
		cells.append(int(v))
	for i in history:
		var r := int(i) / 3
		for row in [r, r + 1]:
			if row < 3:
				for c in 3:
					cells[row * 3 + c] = 1 - int(cells[row * 3 + c])
	return cells


static func solved(start: Array, history: Array) -> bool:
	return state(start, history) == TARGET


static func press_limit(_start: Array) -> int:
	return 9
