extends RefCounted
# The play screen around the room, at 1280x720:
#   room 1024x576 at the top left (tiles at 4x), right column x 1024..1280 for the backpack,
#   bottom bar y 576..720: tool slots on the left, the dialogue box (messages, else the room hint) on the right.
# Everything here is drawn by zone.gd's _draw. Colours are local so this file has no dependencies beyond zone.

const Describe := preload("res://prototype/game/describe.gd")

const COL_X := 1024.0
const BAR_Y := 576.0
const CELL := 22.0
const SLOT := 64.0
const SLOT_STEP := 72.0

const COL_BG := Color(0.12, 0.10, 0.18)
const BAR_BG := Color(0.11, 0.09, 0.16)
const PANEL_BG := Color(0.17, 0.15, 0.25)
const EDGE := Color(0.36, 0.31, 0.50)
const SLOT_BG := Color(0.20, 0.18, 0.30)
const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.60, 0.56, 0.68)
const GOLD := Color(0.93, 0.77, 0.38)
const WARN := Color(1.0, 0.86, 0.45)
const GOOD := Color(0.56, 0.94, 0.56)


static func draw(z, font: Font) -> void:
	_column(z, font)
	_bar(z, font)


# Room name on a banner over the top wall; fades out over its last second (z.banner_time counts down from 3).
static func banner(z, font: Font, room_name: String) -> void:
	if z.banner_time <= 0.0:
		return
	var a := clampf(z.banner_time, 0.0, 1.0)
	var r := Rect2(16, 16, 340, 46)
	z.draw_rect(r, Color(0.08, 0.07, 0.12, 0.92 * a))
	z.draw_rect(r, Color(EDGE.r, EDGE.g, EDGE.b, a), false, 2.0)
	z.draw_string(font, r.position + Vector2(16, 31), room_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(GOLD.r, GOLD.g, GOLD.b, a))


static func _column(z, font: Font) -> void:
	z.draw_rect(Rect2(COL_X, 0, 256, 720), COL_BG)
	z.draw_rect(Rect2(COL_X, 0, 2, 720), EDGE)
	var gx := COL_X + 18.0
	z.draw_string(font, Vector2(gx, 30), "Backpack", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TEXT)
	z._draw_bp_grid(Vector2(gx, 44), CELL)
	z._draw_bp_items(Vector2(gx, 44), CELL, font, false)
	# the selected item, below the grid: its picture, name and one line
	var focus: String = z.hover_bp if z.hover_bp != "" else z.bp_sel
	var y := 44.0 + 10.0 * CELL + 24.0
	z.draw_rect(Rect2(gx, y, 220, 150), PANEL_BG)
	z.draw_rect(Rect2(gx, y, 220, 150), EDGE, false, 2.0)
	if focus != "":
		z.draw_texture_rect(z.item_tex.get(focus, z.placeholder_tex), Rect2(gx + 12, y + 12, 64, 64), false)
		z.draw_string(font, Vector2(gx + 88, y + 34), Describe.entry("items", focus).get("name", focus), HORIZONTAL_ALIGNMENT_LEFT, 124, 16, TEXT)
		z.draw_multiline_string(font, Vector2(gx + 12, y + 96), Describe.entry("items", focus).get("line", ""), HORIZONTAL_ALIGNMENT_LEFT, 196, 14, 2, MUTED)
	else:
		z.draw_string(font, Vector2(gx + 12, y + 28), "Select an item to see it", HORIZONTAL_ALIGNMENT_LEFT, 196, 14, MUTED)


static func _bar(z, font: Font) -> void:
	z.draw_rect(Rect2(0, BAR_Y, COL_X, 144), BAR_BG)
	z.draw_rect(Rect2(0, BAR_Y, COL_X, 2), EDGE)
	# tool slots: the icon when crafted, a dark silhouette when not; the number is the key
	for i in z.USE_TOOLS.size():
		var tool: String = z.USE_TOOLS[i]
		var have := int(z.inv.get(tool, 0)) > 0
		var r := Rect2(16 + i * SLOT_STEP, BAR_Y + 16, SLOT, SLOT)
		z.draw_rect(r, SLOT_BG)
		z.draw_rect(r, EDGE, false, 2.0)
		var tex: Texture2D = z.item_tex.get(tool, z.placeholder_tex)
		if have:
			z.draw_texture_rect(tex, r.grow(-8), false)
		else:
			z.draw_texture_rect(tex, r.grow(-8), false, Color(0.05, 0.05, 0.08, 0.85))
		z.draw_string(font, r.position + Vector2(5, SLOT - 6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD if have else MUTED)
	# dialogue box: a message when there is one, else the room's hint; short, with no permanent paragraphs
	var dr := Rect2(540, BAR_Y + 16, COL_X - 556, 112)
	z.draw_rect(dr, PANEL_BG)
	z.draw_rect(dr, EDGE, false, 2.0)
	var line := ""
	var col := TEXT
	if z.message_time > 0.0 and z.message != "":
		line = z.message
		col = WARN
	else:
		line = z.ROOMS[z.cur]["hint"]
	z.draw_multiline_string(font, dr.position + Vector2(18, 30), line, HORIZONTAL_ALIGNMENT_LEFT, dr.size.x - 36, 17, 4, col)
