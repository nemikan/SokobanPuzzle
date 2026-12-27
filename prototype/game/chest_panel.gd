extends RefCounted
# A chest puzzle, drawn over the room: the room is dimmed, the panel sits centred and is large, the buttons are
# stone or gem shapes with a pressed state, and the entered sequence shows in slots above the buttons.
# Input stays in zone.gd (_panel_input); this file only draws.

const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")
const PipePanel := preload("res://prototype/game/panels/pipe_panel.gd")

const BOX := Rect2(204, 52, 600, 472)  # centred on the 1008x576 room area
const TITLE := Color(0.93, 0.77, 0.38)
const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.78, 0.75, 0.86)
const SLOT_BG := Color(0.12, 0.10, 0.18)
const GEM_COLORS := [Color(0.90, 0.30, 0.30), Color(0.35, 0.55, 1.00), Color(0.35, 0.85, 0.40), Color(0.95, 0.80, 0.30)]

const TITLES := {"lights": "Light Panel", "rotate": "Pipe Panel", "sequence": "Color Panel", "toggle_chain": "Switch Panel", "count_match": "Counter Panel"}
# the goal first, then how a press works; the rules are the ones the solver checks (see game/panels/)
const HINTS := {
	"lights": "Goal: turn every light off. Click or press a tile to flip it and its neighbors.",
	"rotate": "Goal: water every drain with no spills. Click turns a pipe, right-click turns it back.",
	"rotate_linked": "Goal: water every drain, no spills. Click or right-click to turn. Matching marks turn as one.",
	"sequence": "Goal: click or press the colors in the Lock order shown at the top of the room.",
	"toggle_chain": "Goal: each row reads on, off, on. Click or press to flip that row and the one below.",
	"count_match": "Goal: make the display show the target. Click or press a button to add its number.",
}
const KEYS_Y := 540.0
# [keyboard, words, controller]; a click on a prompt does what it says (see zone.gd _panel_mouse)
const KEYS := [["Arrows", "Move", "D-pad"], ["Space", "Press", "A"], ["Z", "Undo", "X"], ["R", "Reset", "Y"], ["Esc", "Leave", "B"]]
const PIPE_KEYS := [["Arrows", "Move", "D-pad"], ["Q", "Left", "LB"], ["E", "Right", "A"], ["Z", "Undo", "X"], ["R", "Reset", "Y"], ["Esc", "Leave", "B"]]
# what each prompt past "Move" does, in order
const ACTIONS := ["", "press", "undo", "reset", "leave"]
const PIPE_ACTIONS := ["", "back", "press", "undo", "reset", "leave"]


static func keys_for(kind: String) -> Array:
	return PIPE_KEYS if kind == "rotate" else KEYS


# The action of the prompt at point p (design units), or "".
static func key_at(z, font: Font, kind: String, p: Vector2) -> String:
	var rects := PlayHud.key_rects(z, font, keys_for(kind), KEYS_Y)
	for i in rects.size():
		if (rects[i] as Rect2).grow(6).has_point(p):
			return (PIPE_ACTIONS if kind == "rotate" else ACTIONS)[i]
	return ""


# How many things the cursor can be on: tiles, gems, buttons or pipe cells.
static func cell_count(kind: String, start: Variant) -> int:
	match kind:
		"sequence": return 4
		"count_match": return 3
		"rotate": return int(start["w"]) * int(start["h"])
		_: return 9


# Where thing i sits, for drawing and for the mouse.
static func cell_rect(kind: String, start: Variant, i: int) -> Rect2:
	match kind:
		"sequence":
			return Rect2(BOX.position.x + 68 + i * 124, BOX.position.y + 230, 96, 96)
		"count_match":
			return Rect2(BOX.position.x + 60 + i * 150, BOX.position.y + 230, 120, 96)
		"rotate":
			return pipe_cell(start, i)
		_:
			var step := 94.0
			var gx := BOX.position.x + (BOX.size.x - 3 * step + 10.0) * 0.5
			return Rect2(gx + (i % 3) * step, BOX.position.y + 78.0 + (i / 3) * step, 84, 84)


# The thing at point p, or -1.
static func cell_at(kind: String, start: Variant, p: Vector2) -> int:
	for i in cell_count(kind, start):
		if cell_rect(kind, start, i).has_point(p):
			return i
	return -1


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
	u.draw_string(font, Vector2(x, BOX.position.y + 44), TITLES.get(kind, "Chest Panel"), HORIZONTAL_ALIGNMENT_LEFT, w, 16, TITLE)
	if kind == "count_match":
		_counter(z, u, font, st, x, w)
	elif kind == "sequence":
		_colors(z, u, font, st, x, w, hist)
	elif kind == "rotate":
		_pipes(z, u, font, st, z.ROOMS[z.panel_room]["chest"]["start"], x, w)
	else:
		_tiles(z, u, font, st, x, w)
	var hint := kind
	if kind == "rotate" and not z.ROOMS[z.panel_room]["chest"]["start"]["links"].is_empty():
		hint = "rotate_linked"
	PlayHud.paragraph(u, font, Vector2(x, BOX.end.y - 92), HINTS.get(hint, ""), w, 16, MUTED, 3)
	PlayHud.key_bar(z, u, font, keys_for(kind), KEYS_Y)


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
	for k in 4:
		var br := cell_rect("sequence", null, k)
		_gem(z, u, br, GEM_COLORS[k], k == z.panel_cursor)
		z._draw_glyph(u, k, br.get_center() + Vector2(0, 4 if k == z.panel_cursor else 0), 22.0)


static func _tiles(z, u, font: Font, st, x: float, w: float) -> void:
	# lights and switches: a 3 by 3 grid of stone tiles
	for i in 9:
		var tr := cell_rect("lights", null, i)
		PlayHud.frame(u, tr.grow(4), z.ui_stone)  # the frame first: its centre would hide the tile's content
		var on := int(st[i]) == 1
		u.draw_rect(tr, Color(0.95, 0.80, 0.30) if on else Color(0.18, 0.15, 0.30))
		if on:
			u.draw_rect(tr.grow(-14), Color(1.0, 0.96, 0.7))
	# the cursor is drawn last, so the tiles beside it cannot cover it
	var cr := cell_rect("lights", null, z.panel_cursor).grow(8)
	u.draw_rect(cr, Color(1, 1, 1, 0.95), false, 3.0)


const CELL := 72.0
const WATER := Color(0.30, 0.68, 1.00)
const IRON := Color(0.55, 0.47, 0.40)
const PIPE_EDGE := Color(0.06, 0.04, 0.05)


# The pipe board's cell i, in the same design units as BOX.
static func pipe_cell(start: Dictionary, i: int) -> Rect2:
	var w := int(start["w"])
	var origin := Vector2(BOX.position.x + (BOX.size.x - w * CELL) * 0.5, BOX.position.y + 66.0)
	return Rect2(origin + Vector2(i % w, i / w) * CELL, Vector2(CELL, CELL))


# One straight run of pipe, outlined: water blue when wet, dull iron when dry.
static func _run(u, a: Vector2, b: Vector2, wet: bool) -> void:
	u.draw_line(a, b, PIPE_EDGE, 22.0)
	u.draw_line(a, b, WATER if wet else IRON, 14.0)


static func _pipes(z, u, font: Font, st, start: Dictionary, x: float, w: float) -> void:
	var cols := int(start["w"])
	var flow: Dictionary = PipePanel.flow(start, st)
	var outs: Array = start["out"]
	var board := Rect2(pipe_cell(start, 0).position, Vector2(cols, int(start["h"])) * CELL)
	PlayHud.frame(u, board.grow(6), z.ui_stone)
	for i in st.size():
		var tr := pipe_cell(start, i)
		var bolted := PipePanel.is_fixed(start, i)
		u.draw_rect(tr.grow(-1), Color(0.30, 0.27, 0.36) if bolted else Color(0.17, 0.15, 0.26))
		var c := tr.get_center()
		var wet: bool = flow["wet"].has(i)
		var ends := []
		for d in PipePanel.STEP:
			if int(st[i]) & d:
				ends.append(c + Vector2(PipePanel.STEP[d]) * CELL * 0.5)
		# every outline first, so a joint reads as one piece of pipe
		for e in ends:
			u.draw_line(c, e, PIPE_EDGE, 22.0)
		u.draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), PIPE_EDGE)
		for e in ends:
			u.draw_line(c, e, WATER if wet else IRON, 14.0)
		u.draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), WATER if wet else IRON)
		if bolted:
			for corner in [Vector2(11, 11), Vector2(61, 11), Vector2(11, 61), Vector2(61, 61)]:
				u.draw_rect(Rect2(tr.position + corner - Vector2(5, 5), Vector2(10, 10)), PIPE_EDGE)
				u.draw_rect(Rect2(tr.position + corner - Vector2(3, 3), Vector2(6, 6)), Color(0.85, 0.83, 0.90))
	# linked pairs carry the same mark: a colour and a shape, so it reads without colour
	for k in start["links"].size():
		for c in start["links"][k]:
			z._draw_glyph(u, k, pipe_cell(start, int(c)).position + Vector2(14, 14), 8.0)
	# the supply pipe, from the left edge of the panel
	var inlet := pipe_cell(start, int(start["in"]) * cols)
	var iy := inlet.get_center().y
	_run(u, Vector2(board.position.x - 44, iy), Vector2(board.position.x, iy), true)
	u.draw_rect(Rect2(board.position.x - 56, iy - 20, 14, 40), PIPE_EDGE)
	u.draw_rect(Rect2(board.position.x - 53, iy - 17, 8, 34), WATER)
	u.draw_string(font, Vector2(board.position.x - 62, iy - 28), "IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, WATER)
	# the drains: a basin each, full once the water reaches it
	for r in outs:
		var cell := pipe_cell(start, int(r) * cols + cols - 1)
		var y := cell.get_center().y
		var full: bool = flow["fed"].has(int(r))
		_run(u, Vector2(board.end.x, y), Vector2(board.end.x + 22, y), full)
		var basin := Rect2(board.end.x + 22, y - 20, 34, 40)
		u.draw_string(font, Vector2(basin.position.x - 6, basin.position.y - 6), "OUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, WATER)
		u.draw_rect(basin, PIPE_EDGE)
		u.draw_rect(basin.grow(-4), WATER if full else Color(0.17, 0.15, 0.26))
		u.draw_rect(Rect2(basin.position + Vector2(4, 4), Vector2(26, 6)), Color(0.80, 0.93, 1.0) if full else Color(0.35, 0.31, 0.44))
	# spills: drops at each open end, ringed in red
	for s in flow["spills"]:
		var at: Vector2 = pipe_cell(start, s[0]).get_center() + Vector2(PipePanel.STEP[s[1]]) * CELL * 0.45
		u.draw_rect(Rect2(at - Vector2(9, 9), Vector2(18, 18)), Color(1.0, 0.35, 0.30))
		u.draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), PIPE_EDGE)
		for drop in [Vector2(-3, -3), Vector2(1, 0), Vector2(-2, 2)]:
			u.draw_rect(Rect2(at + drop, Vector2(3, 4)), WATER)
	# the score, beside the title
	var tally := "Drains %d/%d" % [flow["fed"].size(), outs.size()]
	u.draw_string(font, Vector2(x, BOX.position.y + 42), tally, HORIZONTAL_ALIGNMENT_RIGHT, w, 16, MUTED)
	# the cursor last; its linked partner is outlined too
	for c in PipePanel.group(start, z.panel_cursor):
		if c != z.panel_cursor:
			u.draw_rect(pipe_cell(start, c).grow(-2), Color(1, 1, 1, 0.45), false, 3.0)
	u.draw_rect(pipe_cell(start, z.panel_cursor).grow(1), Color(1, 1, 1, 0.95), false, 4.0)


static func _counter(z, u, font: Font, st, x: float, w: float) -> void:
	# the display shows the running total; the three buttons add their steps
	var target: int = int(z.ROOMS[z.panel_room]["chest"]["start"][0])
	var dr := Rect2(BOX.position.x + 150, BOX.position.y + 80, 300, 110)
	PlayHud.frame(u, dr.grow(4), z.ui_wood)
	u.draw_rect(dr, Color(0.04, 0.03, 0.07))
	u.draw_string(font, dr.position + Vector2(0, 74), str(int(st)), HORIZONTAL_ALIGNMENT_CENTER, dr.size.x, 48, Color(0.95, 0.85, 0.45))
	u.draw_string(font, Vector2(x, dr.end.y + 30), "Target %d" % target, HORIZONTAL_ALIGNMENT_CENTER, w, 16, MUTED)
	for k in 3:
		var br := cell_rect("count_match", null, k)
		_gem(z, u, br, GEM_COLORS[k], k == z.panel_cursor)
		u.draw_string(font, br.get_center() + Vector2(-20, 14 + (4 if k == z.panel_cursor else 0)), "+%d" % int(z.ROOMS[z.panel_room]["chest"]["start"][1 + k]), HORIZONTAL_ALIGNMENT_LEFT, 120, 24, TEXT)
