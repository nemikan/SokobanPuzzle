extends RefCounted
# The open backpack: the grid on the left takes the full height, the item card on the right.
# Prompts run along the bottom of the card. Everything is drawn by zone.gd's _draw_backpack.

const Surface := preload("res://prototype/game/surface.gd")
const Describe := preload("res://prototype/game/describe.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")

const GRID_ORIGIN := Vector2(72, 90)  # top left of the 10x10 grid
const CELL := 54.0  # 10 cells = 540 px, the grid's full height
const LEFT := Rect2(56, 74, 572, 572)
const RIGHT := Rect2(660, 74, 564, 572)

const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.60, 0.56, 0.68)
const GOLD := Color(0.93, 0.77, 0.38)
const GOOD := Color(0.56, 0.94, 0.56)
const CHIP_BG := Color(0.16, 0.14, 0.22)

# bottom row prompts, in keyboard form (controller prompts come with the controller pass)
const PROMPTS := [["E", "Pick up"], ["F", "Rotate"], ["G", "Flip"], ["X", "Drop"], ["T", "Combine"], ["1-0", "Quick slot"], ["I", "Close"]]
const COMBINING_PROMPTS := [["E", "Combine with this"], ["T", "Cancel"]]
# the controller button each keyboard key is on, inside the backpack (see game/controls.gd)
const PAD_LABEL := {"E": "A", "F": "X", "G": "L3", "X": "Y", "T": "R3", "1-0": "BK", "I": "B"}
# the quick-slot row across the top of the right panel: 10 slots, each 40 px, with the selected one outlined
const SLOT_ROW := Vector2(684, 88)
const SLOT_STEP := 52.0
const SLOT_SIZE := 40.0


static func draw(z, font: Font) -> void:
	var l = z.layout()
	z.draw_rect(Rect2(Vector2.ZERO, l.size), Color(0.06, 0.05, 0.09, 0.92))
	var u := Surface.new(z, l.screen_origin(), l.m)
	PlayHud.frame(u, LEFT, z.ui_stone)
	PlayHud.frame(u, RIGHT, z.ui_stone)
	z._draw_bp_grid(u, GRID_ORIGIN, CELL)
	z._draw_bp_items(u, GRID_ORIGIN, CELL, font, true)
	z._draw_bp_drag(u, GRID_ORIGIN, CELL)
	if z.bp_combine != "":
		# the first pick of a combine is outlined in gold; the item under the cursor is outlined in white
		for c in z._bp_cells(z.bp_combine):
			u.draw_rect(Rect2(GRID_ORIGIN + Vector2(c) * CELL + Vector2(2, 2), Vector2(CELL - 4, CELL - 4)), GOLD, false, 3.0)
	u.draw_rect(Rect2(GRID_ORIGIN + Vector2(z.bp_cursor) * CELL, Vector2(CELL, CELL)), TEXT, false, 2.0)
	_card(z, u, font, _focus(z))
	_quick_row(z, u, font)
	_prompts(z, u, font)


# The quick slots: the tool in each, and its key. Filled slots are bright; the selected one has a gold outline.
static func _quick_row(z, u, font: Font) -> void:
	for i in z.QUICK_SLOTS:
		var r := Rect2(SLOT_ROW + Vector2(i * SLOT_STEP, 0), Vector2(SLOT_SIZE, SLOT_SIZE))
		var tool: String = z.quick[i]
		var have := tool != "" and int(z.inv.get(tool, 0)) > 0
		u.draw_rect(r, CHIP_BG)
		u.draw_rect(r, GOLD if i == z.tool_sel else MUTED, false, 3.0 if i == z.tool_sel else 1.0)
		if tool != "":
			u.draw_texture_rect(z.item_tex.get(tool, z.placeholder_tex), r.grow(-5), false, Color.WHITE if have else Color(0.5, 0.5, 0.56, 0.5))
		u.draw_string(font, r.position + Vector2(3, SLOT_SIZE + 14), z._slot_key(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD if have else MUTED)


static func _focus(z) -> String:
	if z.bp_combine != "":
		return z.bp_combine
	if z.drag_item != "":
		return z.drag_item
	if z.hover_bp != "":
		return z.hover_bp
	if z.bp_sel != "":
		return z.bp_sel
	var under: String = z._bp_item_at(z.bp_cursor)
	if under != "":
		return under
	var keys: Array = z.bp_layout.keys()
	keys.sort()
	return keys[0] if not keys.is_empty() else ""


static func _card(z, u, font: Font, focus: String) -> void:
	var x := RIGHT.position.x + 32
	var w := RIGHT.size.x - 64
	if focus == "":
		u.draw_string(font, Vector2(x, 140), "NOTHING IN THE BAG", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
		PlayHud.paragraph(u, font, Vector2(x, 180), "Pick something up on the left to see it here.", w, 16, MUTED, 3)
		return
	var d: Dictionary = Describe.entry("items", focus)
	u.draw_string(font, Vector2(x, 128), str(d.get("name", focus)), HORIZONTAL_ALIGNMENT_LEFT, w, 16, GOLD)
	u.draw_texture_rect(z.item_tex.get(focus, z.placeholder_tex), Rect2(x + (w - 200) * 0.5, 156, 200, 200), false)
	PlayHud.paragraph(u, font, Vector2(x, 400), d.get("line", ""), w, 16, TEXT, 3)
	var y := 470.0
	for r in z.RECIPES:
		if r["out"] == focus:
			PlayHud.paragraph(u, font, Vector2(x, y), "Craft: " + r["line"], w, 16, GOOD, 3)
			y += 76.0
			break
	if z.USE_TOOLS.has(focus):
		var slot: int = z.quick.find(focus)
		var use := "Use in the world: face the obstacle it works on, then use it from its quick slot." if slot >= 0 else "Use in the world: put it in a quick slot (1-0) first, then face the obstacle it works on."
		PlayHud.paragraph(u, font, Vector2(x, y), use, w, 16, MUTED, 3)
	_used_in(z, u, focus, x, y + 84.0, w)
	if z.bp_combine != "":
		PlayHud.paragraph(u, font, Vector2(x, 600), "Combining the %s. Pick another item in the bag to combine it with." % str(d.get("name", focus)), w, 16, GOLD, 3)


# Recipes this item is an input to, shown with icons, only for recipes the player has already made.
static func _used_in(z, u, focus: String, x: float, y: float, w: float) -> void:
	var shown := []
	for r in z.RECIPES:
		if r["ins"].has(focus) and int(z.inv.get(r["out"], 0)) > 0 and not shown.has(r):
			shown.append(r)
	if shown.is_empty():
		return
	u.draw_rect(Rect2(x, y, w, 2), Color(0.36, 0.31, 0.5))
	var row := y + 14.0
	for r in shown:
		var cx := x
		for ing in r["ins"]:
			u.draw_texture_rect(z.item_tex.get(ing, z.placeholder_tex), Rect2(cx, row, 36, 36), false)
			cx += 40.0
		u.draw_string(z._font(), Vector2(cx, row + 26), "=", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
		cx += 24.0
		u.draw_texture_rect(z.item_tex.get(r["out"], z.placeholder_tex), Rect2(cx, row, 36, 36), false)
		row += 44.0
		if row > 680.0:
			break


# One centred bar of prompts under both panels.
static func _prompts(z, u, font: Font) -> void:
	var list: Array = COMBINING_PROMPTS if z.bp_combine != "" else PROMPTS
	var pad: bool = z.last_device == "pad"
	# each prompt is a keycap (wider for "1-0" or a pad word) and its words; the row is centred
	var chips := []
	var total := 0.0
	for p in list:
		var key: String = PAD_LABEL.get(p[0], p[0]) if pad else p[0]
		var cw: float = maxf(30.0, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0)
		var tw: float = font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		chips.append([key, cw, tw])
		total += cw + 8.0 + tw + 22.0
	total -= 22.0
	var x := (1280.0 - total) * 0.5
	var y := 664.0
	for i in list.size():
		var key: String = chips[i][0]
		var cw: float = chips[i][1]
		var r := Rect2(x, y, cw, 30)
		u.draw_rect(r, CHIP_BG)
		u.draw_rect(r, GOLD, false, 2.0)
		u.draw_string(font, r.position + Vector2((cw - font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) * 0.5, 22), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
		u.draw_string(font, r.position + Vector2(cw + 8.0, 22), list[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
		x += cw + 8.0 + float(chips[i][2]) + 22.0
