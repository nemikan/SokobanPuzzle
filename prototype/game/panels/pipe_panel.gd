extends RefCounted
## Pipe panel: water comes in from the left of row "in" and must reach every drain (right of each row in "out")
## with no open end spilling. A press turns one piece a quarter turn clockwise, and its linked partner with it.
## Bolted pieces ("fixed") do not turn. Each piece is a mask of its open ends: N=1, E=2, S=4, W=8.
## The start is {"w", "h", "tiles", "in", "out", "fixed", "links"}; tools/pipe_boards.py follows the same rules.
## Implements the panel interface in prototype/game/INTERFACES.md. state() gives the pieces as they now stand.

const STEP := {1: Vector2i(0, -1), 2: Vector2i(1, 0), 4: Vector2i(0, 1), 8: Vector2i(-1, 0)}
const BACK := {1: 4, 2: 8, 4: 1, 8: 2}
const BACKWARD := 100  # added to a cell index for a counter-clockwise turn


static func state(start: Dictionary, history: Array) -> Array:
	var tiles: Array = start["tiles"].map(func(m): return int(m))
	for press in history:
		# a press is a cell; a turn the other way is stored as the cell plus BACKWARD
		var i := int(press) % BACKWARD
		var quarters := 3 if int(press) >= BACKWARD else 1
		if is_fixed(start, i):
			continue
		for c in group(start, i):
			if c < tiles.size():
				for q in quarters:
					tiles[c] = ((tiles[c] << 1) | (tiles[c] >> 3)) & 15
	return tiles


static func is_fixed(start: Dictionary, i: int) -> bool:
	for f in start["fixed"]:
		if int(f) == i:
			return true
	return false


# The cells that turn when cell i is pressed.
static func group(start: Dictionary, i: int) -> Array:
	for g in start["links"]:
		if int(g[0]) == i or int(g[1]) == i:
			return [int(g[0]), int(g[1])]
	return [i]


# Where the water gets to: "wet" cells, "spills" as [cell, side] for every open end that leaks, and the
# rows of the drains it reaches ("fed").
static func flow(start: Dictionary, tiles: Array) -> Dictionary:
	var w := int(start["w"])
	var h := int(start["h"])
	var first := int(start["in"]) * w
	var outs: Array = start["out"].map(func(r): return int(r))
	var wet: Array = []
	var spills: Array = []
	var fed: Array = []
	if int(tiles[first]) & 8:
		wet.append(first)
	var at := 0
	while at < wet.size():
		var c: int = wet[at]
		at += 1
		for d in STEP:
			if not int(tiles[c]) & d:
				continue
			var n: Vector2i = Vector2i(c % w, c / w) + STEP[d]
			if n.x >= 0 and n.x < w and n.y >= 0 and n.y < h:
				var j := n.y * w + n.x
				if not int(tiles[j]) & BACK[d]:
					spills.append([c, d])
				elif not wet.has(j):
					wet.append(j)
			elif d == 2 and n.x == w and outs.has(n.y):
				fed.append(n.y)
			elif not (d == 8 and c == first):
				spills.append([c, d])
	return {"wet": wet, "spills": spills, "fed": fed}


static func solved(start: Dictionary, history: Array) -> bool:
	var f := flow(start, state(start, history))
	return not f["wet"].is_empty() and f["spills"].is_empty() and f["fed"].size() == start["out"].size()


static func press_limit(_start: Variant) -> int:
	return 9
