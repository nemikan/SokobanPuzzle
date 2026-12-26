extends RefCounted
## Backpack grid rules. Pure logic on plain data, so it can be tested headless.
##
## A layout maps item id -> {"origin": Vector2i, "rot": int, "flip": bool}. The item's footprint comes
## from a shape table (item id -> Array of Vector2i cells). The footprint is mirrored first when
## "flip" is set (x -> -x), then turned a quarter turn at a time (x, y) -> (-y, x), then re-normalised
## so its top-left cell sits on the origin. Items keep their origin, rotation and flip until moved.


static func shape_cells(shape: Array, rot: int, at: Vector2i, flip: bool = false) -> Array:
	var pts: Array = []
	for c in shape:
		pts.append(Vector2i(-c.x, c.y) if flip else c)
	for i in rot:
		var np: Array = []
		for v in pts:
			np.append(Vector2i(-v.y, v.x))
		pts = np
	var mx := 999
	var my := 999
	for v in pts:
		mx = mini(mx, v.x)
		my = mini(my, v.y)
	var out: Array = []
	for v in pts:
		out.append(Vector2i(v.x - mx, v.y - my) + at)
	return out


static func cells_of(layout: Dictionary, item: String, shapes: Dictionary) -> Array:
	var l: Dictionary = layout[item]
	return shape_cells(shapes[item], int(l["rot"]), l["origin"], bool(l.get("flip", false)))


static func fits(layout: Dictionary, item: String, cells: Array, shapes: Dictionary, w: int, h: int) -> bool:
	# inside the grid, and not on another item
	for c in cells:
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
			return false
	for other in layout.keys():
		if other == item:
			continue
		var oc := cells_of(layout, other, shapes)
		for c in cells:
			if oc.has(c):
				return false
	return true


static func sync(layout: Dictionary, inv: Dictionary, shapes: Dictionary, w: int, h: int) -> void:
	# drop items you no longer hold, then give each new item the first free spot (reading order)
	for item in layout.keys():
		if int(inv.get(item, 0)) < 1:
			layout.erase(item)
	var missing: Array = []
	for item in shapes.keys():
		if int(inv.get(item, 0)) < 1 or layout.has(item):
			continue
		if not _place_first_free(layout, item, shapes, w, h):
			missing.append(item)
	if missing.is_empty():
		return
	# Fragmented grid: repack everything you hold (largest first) so no held item goes missing.
	# Only happens when the bag was arranged so badly that a new item has no room.
	var held: Array = []
	for item in shapes.keys():
		if int(inv.get(item, 0)) >= 1:
			held.append(item)
	held.sort_custom(func(a, b): return shapes[a].size() > shapes[b].size())
	layout.clear()
	for item in held:
		_place_first_free(layout, item, shapes, w, h)


static func _place_first_free(layout: Dictionary, item: String, shapes: Dictionary, w: int, h: int) -> bool:
	for y in h:
		for x in w:
			var o := Vector2i(x, y)
			if fits(layout, item, shape_cells(shapes[item], 0, o), shapes, w, h):
				layout[item] = {"origin": o, "rot": 0, "flip": false}
				return true
	return false


static func item_at(layout: Dictionary, cell: Vector2i, shapes: Dictionary) -> String:
	for item in layout.keys():
		if cells_of(layout, item, shapes).has(cell):
			return item
	return ""


# True when any cell of cells_a shares an edge with any cell of cells_b.
static func touching(cells_a: Array, cells_b: Array) -> bool:
	for a in cells_a:
		for b in cells_b:
			if absi(a.x - b.x) + absi(a.y - b.y) == 1:
				return true
	return false
