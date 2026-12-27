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
const PROMPTS := [["E", "Pick up / put down"], ["F", "Rotate"], ["G", "Flip"], ["X", "Drop"], ["I", "Close"]]


static func draw(z, font: Font) -> void:
	var l = z.layout()
	z.draw_rect(Rect2(Vector2.ZERO, l.size), Color(0.06, 0.05, 0.09, 0.92))
	var u := Surface.new(z, l.screen_origin(), l.m)
	PlayHud.frame(u, LEFT, z.ui_stone)
	PlayHud.frame(u, RIGHT, z.ui_stone)
	z._draw_bp_grid(u, GRID_ORIGIN, CELL)
	z._draw_bp_items(u, GRID_ORIGIN, CELL, font, true)
	z._draw_bp_drag(u, GRID_ORIGIN, CELL)
	u.draw_rect(Rect2(GRID_ORIGIN + Vector2(z.bp_cursor) * CELL, Vector2(CELL, CELL)), TEXT, false, 2.0)
	_card(z, u, font, _focus(z))
	_prompts(z, u, font)


static func _focus(z) -> String:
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
	u.draw_string(font, Vector2(x, 128), str(d.get("name", focus)), HORIZONTAL_ALIGNMENT_LEFT, w, 24, GOLD)
	u.draw_texture_rect(z.item_tex.get(focus, z.placeholder_tex), Rect2(x + (w - 200) * 0.5, 156, 200, 200), false)
	PlayHud.paragraph(u, font, Vector2(x, 400), d.get("line", ""), w, 16, TEXT, 3)
	var y := 470.0
	for r in z.RECIPES:
		if r["out"] == focus:
			PlayHud.paragraph(u, font, Vector2(x, y), "Craft: " + r["line"], w, 16, GOOD, 3)
			y += 76.0
			break
	if z.USE_TOOLS.has(focus):
		var key: String = z.Items.use_key(z.USE_TOOLS.find(focus))
		PlayHud.paragraph(u, font, Vector2(x, y), "Use in the world: press %s while facing the obstacle." % key, w, 16, MUTED, 3)
	_used_in(z, u, focus, x, y + 84.0, w)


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
	var widths := []
	var total := 0.0
	for p in PROMPTS:
		var tw: float = font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		widths.append(tw)
		total += 30.0 + 8.0 + tw + 28.0
	total -= 28.0
	var x := (1280.0 - total) * 0.5
	var y := 664.0
	for i in PROMPTS.size():
		var p = PROMPTS[i]
		var r := Rect2(x, y, 30, 30)
		u.draw_rect(r, CHIP_BG)
		u.draw_rect(r, GOLD, false, 2.0)
		u.draw_string(font, r.position + Vector2(7, 22), p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
		u.draw_string(font, r.position + Vector2(38, 22), p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
		x += 30.0 + 8.0 + widths[i] + 28.0
