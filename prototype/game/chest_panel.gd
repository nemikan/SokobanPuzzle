extends RefCounted
# A chest puzzle, drawn over the room: the room is dimmed, the panel sits centred and is large, the buttons are
# stone or gem shapes with a pressed state, and the entered sequence shows in slots above the buttons.
# Input stays in zone.gd (_panel_input); this file only draws.

const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")

const BOX := Rect2(204, 52, 600, 472)  # centred on the 1008x576 room area
const TITLE := Color(0.93, 0.77, 0.38)
const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.78, 0.75, 0.86)
const SLOT_BG := Color(0.12, 0.10, 0.18)
const GEM_COLORS := [Color(0.90, 0.30, 0.30), Color(0.35, 0.55, 1.00), Color(0.35, 0.85, 0.40), Color(0.95, 0.80, 0.30)]

const TITLES := {"lights": "Light Panel", "rotate": "Pipe Panel", "sequence": "Color Panel", "toggle_chain": "Switch Panel", "count_match": "Counter Panel"}
# the goal first, then how a press works; the rules are the ones the solver checks (see game/panels/)
const HINTS := {
	"lights": "Goal: turn every light off. A press flips a light and its neighbors.",
	"rotate": "Goal: every pipe upright, in gold. A press turns one pipe a quarter turn.",
	"sequence": "Goal: press the colors in the order the room gives.",
	"toggle_chain": "Goal: each row reads on, off, on. A press flips its row and the row below.",
	"count_match": "Goal: make the display show the target. Each button adds its step.",
}
const KEYS_Y := 540.0
const KEYS := [["Z", "Undo"], ["R", "Reset"], ["E", "Press"], ["Esc", "Leave"]]


static func draw(z, font: Font) -> void:
	var kind: String = z.ROOMS[z.panel_room]["chest"]["type"]
	var hist: Array = z._panel_history(z.panel_room)
	var st = z._panel_state(z.panel_room, hist)
	# dim the room behind the panel, as the backpack does
	var l = z.layout()
	z.draw_rect(l.room_area, Color(0.04, 0.03, 0.07, 0.6))
	var u := Surface.new(z, l.over_room_origin(), l.m)
	PlayHud.frame(u, BOX, z.ui_stone)
	var x := BOX.position.x + 28.0
	var w := BOX.size.x - 56.0
	u.draw_string(font, Vector2(x, BOX.position.y + 44), TITLES.get(kind, "Chest Panel"), HORIZONTAL_ALIGNMENT_LEFT, w, 24, TITLE)
	if kind == "count_match":
		_counter(z, u, font, st, x, w)
	elif kind == "sequence":
		_colors(z, u, font, st, x, w, hist)
	else:
		_tiles(z, u, font, st, kind, x, w)
	PlayHud.paragraph(u, font, Vector2(x, BOX.end.y - 92), HINTS.get(kind, ""), w, 16, MUTED, 3)
	PlayHud.key_bar(z, u, font, KEYS, KEYS_Y)


static func _gem(z, u, r: Rect2, col: Color, selected: bool) -> void:
	# an octagon stone button: a light top edge, a shadow bottom edge, and a dark outline. Selected sits lower and darker.
	var c := 12.0
	var off := 4.0 if selected else 0.0
	var rr := Rect2(r.position + Vector2(0, off), r.size - Vector2(0, off))
	var shade := col.darkened(0.25 if selected else 0.0)
	var pts := PackedVector2Array([
		rr.position + Vector2(c, 0), rr.position + Vector2(rr.size.x - c, 0),
		rr.position + Vector2(rr.size.x, c), rr.position + Vector2(rr.size.x, rr.size.y - c),
		rr.position + Vector2(rr.size.x - c, rr.size.y), rr.position + Vector2(c, rr.size.y),
		rr.position + Vector2(0, rr.size.y - c), rr.position + Vector2(0, c),
	])
	u.draw_colored_polygon(pts, shade)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(rr.get_center() + (p - rr.get_center()) * 0.86)
	u.draw_colored_polygon(inner, col)
	u.draw_line(rr.position + Vector2(c, 5), rr.position + Vector2(rr.size.x - c, 5), col.lightened(0.45), 4.0)
	u.draw_line(rr.position + Vector2(5, c), rr.position + Vector2(5, rr.size.y - c), col.lightened(0.3), 4.0)
	var edge := pts.duplicate()
	edge.append(pts[0])
	u.draw_polyline(edge, Color(0.09, 0.07, 0.10), 3.0)


static func _slot(z, u, r: Rect2) -> void:
	u.draw_rect(r, SLOT_BG)
	PlayHud.frame(u, r.grow(4), z.ui_wood)


static func _colors(z, u, font: Font, st, x: float, w: float, hist: Array) -> void:
	# the sequence entered so far, in slots above the buttons
	var sy := BOX.position.y + 80.0
	for k in 4:
		var sr := Rect2(x + 40 + k * 124, sy, 96, 96)
		_slot(z, u, sr)
		if k < int(st):
			z._draw_glyph(u, int(z.ROOMS[z.panel_room]["chest"]["start"][k]), sr.get_center(), 22.0)
	# the four gem buttons
	var by := sy + 150.0
	for k in 4:
		var br := Rect2(x + 40 + k * 124, by, 96, 96)
		_gem(z, u, br, GEM_COLORS[k], k == z.panel_cursor)
		z._draw_glyph(u, k, br.get_center() + Vector2(0, 4 if k == z.panel_cursor else 0), 22.0)


static func _tiles(z, u, font: Font, st, kind: String, x: float, w: float) -> void:
	# lights, pipes and switches: a 3 by 3 grid of stone tiles
	var step := 94.0
	var gx := BOX.position.x + (BOX.size.x - 3 * step + 10.0) * 0.5
	var gy := BOX.position.y + 78.0
	for i in 9:
		var r := i / 3
		var c := i % 3
		var tr := Rect2(gx + c * step, gy + r * step, 84, 84)
		PlayHud.frame(u, tr.grow(4), z.ui_stone)  # the frame first: its centre would hide the tile's content
		if kind == "lights" or kind == "toggle_chain":
			var on := int(st[i]) == 1
			u.draw_rect(tr, Color(0.95, 0.80, 0.30) if on else Color(0.18, 0.15, 0.30))
			if on:
				u.draw_rect(tr.grow(-14), Color(1.0, 0.96, 0.7))
		else:
			u.draw_rect(tr, Color(0.20, 0.18, 0.30))
			_pipe(z, u, tr, int(st[i]))
	# the cursor is drawn last, so the tiles beside it cannot cover it
	var cr := Rect2(gx + (z.panel_cursor % 3) * step, gy + (z.panel_cursor / 3) * step, 84, 84).grow(8)
	u.draw_rect(cr, Color(1, 1, 1, 0.95), false, 3.0)


# An elbow pipe through the tile centre, from the middle of one edge to the middle of the next, so neighbours meet
# at the tile edge. Upright (state 0) pipes are bright gold; the others are dim.
static func _pipe(z, u, tr: Rect2, turn: int) -> void:
	var lit := turn == 0
	var col := Color(0.98, 0.82, 0.30) if lit else Color(0.42, 0.34, 0.20)
	var edge := Color(0.10, 0.07, 0.04)
	var centre := tr.get_center()
	var half := tr.size.x * 0.5
	var dirs := [Vector2(0, -1), Vector2(1, 0)]
	var ends := []
	for dv in dirs:
		ends.append(centre + dv.rotated(turn * PI / 2.0) * half)
	for e in ends:
		u.draw_line(centre, e, edge, 16.0)
	for e in ends:
		u.draw_line(centre, e, col, 10.0)


static func _counter(z, u, font: Font, st, x: float, w: float) -> void:
	# the display shows the running total; the three buttons add their steps
	var target: int = int(z.ROOMS[z.panel_room]["chest"]["start"][0])
	var dr := Rect2(BOX.position.x + 150, BOX.position.y + 80, 300, 110)
	PlayHud.frame(u, dr.grow(4), z.ui_wood)
	u.draw_rect(dr, Color(0.04, 0.03, 0.07))
	u.draw_string(font, dr.position + Vector2(0, 74), str(int(st)), HORIZONTAL_ALIGNMENT_CENTER, dr.size.x, 48, Color(0.95, 0.85, 0.45))
	u.draw_string(font, Vector2(x, dr.end.y + 30), "Target %d" % target, HORIZONTAL_ALIGNMENT_CENTER, w, 16, MUTED)
	for k in 3:
		var br := Rect2(BOX.position.x + 60 + k * 150, BOX.position.y + 230, 120, 96)
		_gem(z, u, br, GEM_COLORS[k], k == z.panel_cursor)
		u.draw_string(font, br.get_center() + Vector2(-20, 14 + (4 if k == z.panel_cursor else 0)), "+%d" % int(z.ROOMS[z.panel_room]["chest"]["start"][1 + k]), HORIZONTAL_ALIGNMENT_LEFT, 120, 24, TEXT)
