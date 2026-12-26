extends RefCounted
# The workbench (pick a recipe) and the bag board (fit each crafted tool into its slot), drawn over the room.
# Input stays in zone.gd; these only draw. Both use the stone frame, the pixel font, and a key bar underneath.

const PlayHud := preload("res://prototype/game/play_hud.gd")

const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.78, 0.75, 0.86)
const GOLD := Color(0.93, 0.77, 0.38)
const GOOD := Color(0.56, 0.94, 0.56)
const SLOT_BG := Color(0.12, 0.10, 0.18)

const WORK_BOX := Rect2(212, 24, 600, 608)  # nine recipes need the height
const BAG_BOX := Rect2(152, 40, 720, 500)
const WORK_KEYS := [["1-9", "Craft"], ["E", "Close"]]
const BAG_KEYS := [["1-3", "Pick tool"], ["F", "Rotate"], ["E", "Place"], ["X", "Take back"], ["Esc", "Close"]]


static func _dim(z) -> void:
	z.draw_rect(Rect2(0, 0, 1024, 576), Color(0.04, 0.03, 0.07, 0.6))


static func workbench(z, font: Font) -> void:
	_dim(z)
	PlayHud.frame(z, WORK_BOX, z.ui_stone)
	var x := WORK_BOX.position.x + 24.0
	var w := WORK_BOX.size.x - 48.0
	z.draw_string(font, Vector2(x, WORK_BOX.position.y + 40), "Workbench", HORIZONTAL_ALIGNMENT_LEFT, w, 24, GOLD)
	var y := WORK_BOX.position.y + 60.0
	for i in z.RECIPES.size():
		var rec: Dictionary = z.RECIPES[i]
		var row := Rect2(x, y, w, 52)
		z.draw_rect(row, Color(0.12, 0.10, 0.18))
		z.draw_string(font, row.position + Vector2(8, 34), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
		var cx := row.position.x + 30.0
		for ing in rec["ins"]:
			z.draw_texture_rect(z.item_tex.get(ing, z.placeholder_tex), Rect2(cx, y + 10, 32, 32), false)
			cx += 36.0
		z.draw_string(font, Vector2(cx + 2, y + 34), "=", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
		cx += 22.0
		z.draw_texture_rect(z.item_tex.get(rec["out"], z.placeholder_tex), Rect2(cx, y + 10, 32, 32), false)
		cx += 42.0
		PlayHud.paragraph(z, font, Vector2(cx, y + 14), rec["desc"], row.end.x - cx - 6, 16, TEXT, 2)
		y += 58.0
	PlayHud.key_bar(z, font, WORK_KEYS, 648.0)


static func bag(z, font: Font) -> void:
	_dim(z)
	PlayHud.frame(z, BAG_BOX, z.ui_stone)
	var x := BAG_BOX.position.x + 28.0
	var w := BAG_BOX.size.x - 56.0
	z.draw_string(font, Vector2(x, BAG_BOX.position.y + 44), "Bag Board", HORIZONTAL_ALIGNMENT_LEFT, w, 24, GOLD)
	var cell := 76.0
	var bo := Vector2(x + 16, BAG_BOX.position.y + 80)
	for y in z.BAG_H:
		for xx in z.BAG_W:
			var rr := Rect2(bo + Vector2(xx, y) * cell, Vector2(cell - 6, cell - 6))
			z.draw_rect(rr, SLOT_BG)
			PlayHud.frame(z, rr.grow(2), z.ui_wood)
	for tool in z.TOOLS:
		for c in z.BAG_TARGET[tool]:
			z.draw_rect(Rect2(bo + Vector2(c) * cell, Vector2(cell - 6, cell - 6)).grow(-10), Color(z.TOOL_COL[tool], 0.45))
	for tool in z.bag_placed:
		for c in z.bag_placed[tool]:
			z.draw_texture_rect(z.item_tex.get(tool, z.placeholder_tex), Rect2(bo + Vector2(c) * cell, Vector2(cell - 6, cell - 6)).grow(-8), false)
	if z.bag_sel != "":
		var prev: Array = z._bag_cells(z.bag_sel, z.bag_cursor)
		var ok: bool = z._bag_fits(z.bag_sel, prev)
		for c in prev:
			if c.x >= 0 and c.y >= 0 and c.x < z.BAG_W and c.y < z.BAG_H:
				z.draw_rect(Rect2(bo + Vector2(c) * cell, Vector2(cell - 6, cell - 6)).grow(-4), Color(0.5, 0.9, 0.5, 0.4) if ok else Color(0.9, 0.3, 0.3, 0.4))
	# the cursor last, so no neighbouring slot covers it
	z.draw_rect(Rect2(bo + Vector2(z.bag_cursor) * cell, Vector2(cell - 6, cell - 6)).grow(4), Color.WHITE, false, 3.0)
	var status: String
	if z.bag_sel != "":
		status = "%s, turned %d quarter turns" % [z.ITEM_NAMES[z.bag_sel], int(z.bag_rot.get(z.bag_sel, 0))]
	else:
		status = "Pick a tool with 1, 2 or 3."
	z.draw_string(font, Vector2(x, BAG_BOX.end.y - 124), status, HORIZONTAL_ALIGNMENT_LEFT, w, 16, TEXT)
	var door := "The door is open." if z._bag_solved() else "The door is locked. Fit every tool into its slot."
	PlayHud.paragraph(z, font, Vector2(x, BAG_BOX.end.y - 92), door, w, 16, GOOD if z._bag_solved() else MUTED, 2)
	PlayHud.key_bar(z, font, BAG_KEYS, 556.0)
