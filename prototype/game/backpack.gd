extends RefCounted
## Backpack grid rules. Pure logic on plain data, so it can be tested headless.
##
## A layout maps item id -> {"origin": Vector2i, "rot": int}. The item's footprint comes from a
## shape table (item id -> Array of Vector2i cells). Rotation turns the footprint a quarter turn
## at a time (x, y) -> (-y, x) and re-normalises it to the origin.


static func shape_cells(shape: Array, rot: int, at: Vector2i) -> Array:
	var pts: Array = []
	for c in shape:
		pts.append(c)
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
	return shape_cells(shapes[item], int(l["rot"]), l["origin"])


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
	for item in shapes.keys():
		if int(inv.get(item, 0)) < 1 or layout.has(item):
			continue
		var placed := false
		for y in h:
			for x in w:
				var o := Vector2i(x, y)
				if fits(layout, item, shape_cells(shapes[item], 0, o), shapes, w, h):
					layout[item] = {"origin": o, "rot": 0}
					placed = true
					break
			if placed:
				break


static func item_at(layout: Dictionary, cell: Vector2i, shapes: Dictionary) -> String:
	for item in layout.keys():
		if cells_of(layout, item, shapes).has(cell):
			return item
	return ""
