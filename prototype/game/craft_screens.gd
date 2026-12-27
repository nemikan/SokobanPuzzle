extends RefCounted
# The workbench (pick a recipe) and the bag board (fit each crafted tool into its slot), drawn over the room.
# Input stays in zone.gd; these only draw. Both use the stone frame, the pixel font, and a key bar underneath.

const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")

const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.78, 0.75, 0.86)
const GOLD := Color(0.93, 0.77, 0.38)
const GOOD := Color(0.56, 0.94, 0.56)
const SLOT_BG := Color(0.12, 0.10, 0.18)

const WORK_BOX := Rect2(204, 24, 600, 620)  # ten recipes need the height
const BAG_BOX := Rect2(144, 40, 720, 500)
const WORK_KEYS_Y := 656.0
const BAG_KEYS_Y := 552.0
const WORK_KEYS := [["E", "Craft"], ["Esc", "Close"], ["1-9", "Shortcut"]]
const BAG_KEYS := [["1-3", "Pick tool"], ["F", "Rotate"], ["E", "Place"], ["X", "Take back"], ["Esc", "Close"]]


# dims the room and returns the surface the menu is drawn on
static func _dim(z) -> RefCounted:
	var l = z.layout()
	z.draw_rect(l.room_area, Color(0.04, 0.03, 0.07, 0.6))
	return Surface.new(z, l.over_room_origin(), l.m)


const READY := Color(0.96, 0.94, 0.90)
const MISSING := Color(0.46, 0.44, 0.52)
const RULED := Color(0.62, 0.42, 0.44)
const ROW_X := 200.0  # every description starts at this x, measured from the row's left edge
# one short line per recipe (about 20 characters, so it never wraps): the name is on the line above it
const SHORT := {
	"hammer": "breaks boulders", "saw": "cuts logs", "cutter": "snips vines", "augment": "burns vines too",
	"tether": "hooks over gaps", "ladder": "climbs boulders", "magnet": "pulls crates in", "repulsor": "pushes crates away",
	"oil": "crates slide", "glue": "joins two crates", "gale": "gusts crates away",
}


# ready (bright), missing a part (dim), ruled out by an earlier permanent choice (red-grey), or already made.
static func recipe_state(z, i: int) -> Dictionary:
	var rec: Dictionary = z.RECIPES[i]
	var out: String = rec["out"]
	if rec.get("augment", false):
		if z.aug_saw:
			return {"state": "done", "why": "Already applied."}
	elif int(z.inv.get(out, 0)) >= 1:
		return {"state": "done", "why": "Already made."}
	for other in z.RECIPES:
		# exclusive pairs: two recipes that each take one and the same part (lodestone, resin, coiled rope)
		if other["out"] != out and rec["ins"].size() == 1 and other["ins"].size() == 1 and other["ins"][0] == rec["ins"][0] and not other.get("augment", false):
			if int(z.inv.get(other["out"], 0)) >= 1:
				return {"state": "ruled", "why": "Ruled out by %s" % z.ITEM_NAMES[other["out"]].split(" ")[-1]}
	for ing in rec["ins"]:
		if int(z.inv.get(ing, 0)) < 1:
			return {"state": "missing", "why": "Needs %s." % z.ITEM_NAMES[ing]}
	var via: String = rec.get("via", "")
	if via != "" and int(z.inv.get(via, 0)) < 1:
		return {"state": "missing", "why": "Needs %s as the anvil." % z.ITEM_NAMES[via]}
	return {"state": "ready", "why": ""}


# true when a part this craft would use up is also needed by a recipe that is still open
static func uses_shared_part(z, i: int) -> bool:
	var rec: Dictionary = z.RECIPES[i]
	for j in z.RECIPES.size():
		if j == i or recipe_state(z, j)["state"] == "done" or recipe_state(z, j)["state"] == "ruled":
			continue
		for ing in rec["ins"]:
			if z.RECIPES[j]["ins"].has(ing):
				return true
	return false


static func workbench(z, font: Font) -> void:
	var u := _dim(z)
	PlayHud.frame(u, WORK_BOX, z.ui_stone)
	var x := WORK_BOX.position.x + 24.0
	var w := WORK_BOX.size.x - 48.0
	u.draw_string(font, Vector2(x, WORK_BOX.position.y + 40), "Workbench", HORIZONTAL_ALIGNMENT_LEFT, w, 16, GOLD)
	# the rows share the box: ten or more recipes take less height each, so the list never runs off the box
	var step := minf(56.0, (WORK_BOX.size.y - 80.0 - 16.0) / float(maxi(z.RECIPES.size(), 1)))
	var row_h := step - 4.0
	var y := WORK_BOX.position.y + 56.0
	for i in z.RECIPES.size():
		var rec: Dictionary = z.RECIPES[i]
		var st := recipe_state(z, i)
		var row := Rect2(x, y, w, row_h)
		u.draw_rect(row, Color(0.12, 0.10, 0.18))
		if i == z.menu_cursor:
			u.draw_rect(row.grow(2), Color.WHITE, false, 2.0)
		var dim := 1.0 if st["state"] == "ready" else 0.5
		u.draw_string(font, row.position + Vector2(8, 31), str((i + 1) % 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
		var cx := row.position.x + 34.0
		for ing in rec["ins"]:
			u.draw_texture_rect(z.item_tex.get(ing, z.placeholder_tex), Rect2(cx, y + 8, 32, 32), false, Color(1, 1, 1, dim))
			cx += 36.0
		u.draw_string(font, Vector2(cx + 2, y + 31), "=", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
		cx += 22.0
		u.draw_texture_rect(z.item_tex.get(rec["out"], z.placeholder_tex), Rect2(cx, y + 8, 32, 32), false, Color(1, 1, 1, dim))
		# two lines in every row, at the same x: the name, then the short description (or why it is not ready)
		var colour := READY if st["state"] == "ready" else (RULED if st["state"] == "ruled" else MISSING)
		var name_s: String = z.ITEM_NAMES[rec["out"]] if not rec.get("augment", false) else "Hand Saw (fire)"
		var second: String = SHORT["augment" if rec.get("augment", false) else rec["out"]]
		second = second.substr(0, 1).to_upper() + second.substr(1)
		if st["state"] != "ready":
			second = st["why"]
		if z.craft_confirm == i:
			second = "E again: uses a shared part"
			colour = GOLD
		var tx := row.position.x + ROW_X
		u.draw_string(font, Vector2(tx, y + row_h * 0.38 + 6.0), name_s, HORIZONTAL_ALIGNMENT_LEFT, row.end.x - tx - 6.0, 16, GOLD if st["state"] == "ready" else MUTED)
		u.draw_string(font, Vector2(tx, y + row_h * 0.38 + 24.0), second, HORIZONTAL_ALIGNMENT_LEFT, row.end.x - tx - 6.0, 16, colour)
		y += step
	PlayHud.key_bar(z, u, font, WORK_KEYS, WORK_KEYS_Y)


# the three tools this board takes, each with its icon and number; the selected one is framed
static func _tool_list(z, u, font: Font, at: Vector2) -> void:
	u.draw_string(font, at + Vector2(0, -16), "Tools", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
	for k in z.TOOLS.size():
		var tool: String = z.TOOLS[k]
		var r := Rect2(at + Vector2(0, k * 90.0), Vector2(230, 82))
		u.draw_rect(r, Color(0.12, 0.10, 0.18))
		if tool == z.bag_sel:
			u.draw_rect(r.grow(2), GOLD, false, 3.0)
		u.draw_texture_rect(z.item_tex.get(tool, z.placeholder_tex), Rect2(r.position + Vector2(8, 16), Vector2(40, 40)), false)
		u.draw_string(font, r.position + Vector2(58, 22), str(k + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
		PlayHud.paragraph(u, font, r.position + Vector2(78, 22), z.ITEM_NAMES[tool], 146, 16, READY if tool == z.bag_sel else MUTED, 2)
		# the status sits on its own line under the name, so a two-line name never runs into it
		u.draw_string(font, r.position + Vector2(58, 76), "placed" if z.bag_placed.has(tool) else "not placed", HORIZONTAL_ALIGNMENT_LEFT, 170, 16, MUTED)


static func bag(z, font: Font) -> void:
	var u := _dim(z)
	PlayHud.frame(u, BAG_BOX, z.ui_stone)
	var x := BAG_BOX.position.x + 28.0
	var w := BAG_BOX.size.x - 56.0
	u.draw_string(font, Vector2(x, BAG_BOX.position.y + 44), "Bag Board", HORIZONTAL_ALIGNMENT_LEFT, w, 16, GOLD)
	var cell := 66.0
	# the board is centred in the space left of the tool list
	var room := BAG_BOX.size.x - 56.0 - 230.0
	var bo := Vector2(x + (room - z.BAG_W * cell) * 0.5, BAG_BOX.position.y + 80)
	_tool_list(z, u, font, Vector2(BAG_BOX.end.x - 28 - 230, BAG_BOX.position.y + 80))
	for y in z.BAG_H:
		for xx in z.BAG_W:
			var rr := Rect2(bo + Vector2(xx, y) * cell, Vector2(cell - 6, cell - 6))
			u.draw_rect(rr, SLOT_BG)
			PlayHud.frame(u, rr.grow(2), z.ui_wood)
	for tool in z.TOOLS:
		for c in z.BAG_TARGET[tool]:
			u.draw_rect(Rect2(bo + Vector2(c) * cell, Vector2(cell - 6, cell - 6)).grow(-10), Color(z.TOOL_COL[tool], 0.45))
	for tool in z.bag_placed:
		for c in z.bag_placed[tool]:
			u.draw_texture_rect(z.item_tex.get(tool, z.placeholder_tex), Rect2(bo + Vector2(c) * cell, Vector2(cell - 6, cell - 6)).grow(-8), false)
	if z.bag_sel != "":
		var prev: Array = z._bag_cells(z.bag_sel, z.bag_cursor)
		var ok: bool = z._bag_fits(z.bag_sel, prev)
		for c in prev:
			if c.x >= 0 and c.y >= 0 and c.x < z.BAG_W and c.y < z.BAG_H:
				u.draw_rect(Rect2(bo + Vector2(c) * cell, Vector2(cell - 6, cell - 6)).grow(-4), Color(0.5, 0.9, 0.5, 0.4) if ok else Color(0.9, 0.3, 0.3, 0.4))
	# the cursor last, so no neighbouring slot covers it
	u.draw_rect(Rect2(bo + Vector2(z.bag_cursor) * cell, Vector2(cell - 6, cell - 6)).grow(4), Color.WHITE, false, 3.0)
	var status: String
	if z.bag_sel != "":
		status = "%s, turned %d quarter turns" % [z.ITEM_NAMES[z.bag_sel], int(z.bag_rot.get(z.bag_sel, 0))]
	else:
		status = "Pick a tool with the bumpers." if z.last_device == "pad" else "Pick a tool with 1, 2 or 3."
	u.draw_string(font, Vector2(x, BAG_BOX.end.y - 124), status, HORIZONTAL_ALIGNMENT_LEFT, w, 16, TEXT)
	var door := "The door is open." if z._bag_solved() else "The door is locked. Fit every tool into its slot."
	PlayHud.paragraph(u, font, Vector2(x, BAG_BOX.end.y - 92), door, w, 16, GOOD if z._bag_solved() else MUTED, 2)
	PlayHud.key_bar(z, u, font, BAG_KEYS, BAG_KEYS_Y)
