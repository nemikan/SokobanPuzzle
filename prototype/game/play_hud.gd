extends RefCounted
# The play screen around the room, at 1280x720:
#   room 1024x576 at the top left (tiles at 4x), right column x 1024..1280 for the backpack and the selected item,
#   bottom bar y 576..720: tool slots on the left (centred), the dialogue box on the right (messages, else the room hint).
# Text uses the pixel font at whole multiples of its 8px design (16 and 24). Frames are nine-patch textures in
# assets/art (ui_stone, ui_wood). Everything is drawn by zone.gd's _draw.

const Describe := preload("res://prototype/game/describe.gd")

const Surface := preload("res://prototype/game/surface.gd")

const FRAME := 12.0  # on-screen width of a frame's corner: 3 texels at 4x

const COL_BG := Color(0.12, 0.10, 0.18)
const BAR_BG := Color(0.11, 0.09, 0.16)
const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.78, 0.75, 0.86)  # light enough to read on the dark panels
const GOLD := Color(0.93, 0.77, 0.38)
const WARN := Color(1.0, 0.86, 0.45)
const GOOD := Color(0.56, 0.94, 0.56)
const CHIP_BG := Color(0.16, 0.14, 0.22)


const LEADING := 1.5  # line spacing: lines sit 1.5 times the font size apart, so they never touch


# Splits text into lines that fit the width. Used for the paragraphs on the play screen and by the selftest,
# which checks every room hint against the dialogue box.
static func wrap_lines(font: Font, text: String, width: float, size: int) -> Array:
	var lines: Array = []
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			line = trial
		else:
			if line != "":
				lines.append(line)
			line = word
	if line != "":
		lines.append(line)
	return lines


# Draws wrapped text with line spacing; at most max_lines are drawn.
static func paragraph(z, font: Font, pos: Vector2, text: String, width: float, size: int, color: Color, max_lines: int, leading: float = LEADING) -> void:
	var lines := wrap_lines(font, text, width, size)
	for i in mini(lines.size(), max_lines):
		z.draw_string(font, pos + Vector2(0, i * size * leading), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# Draws a nine-patch frame from a 12x12 texture with 3-texel margins.
static func frame(z, rect: Rect2, tex: Texture2D, tint: Color = Color.WHITE) -> void:
	var c := FRAME
	var sx := [0.0, 3.0, 9.0]  # source column starts: left corner, middle, right corner
	var r := rect
	var inner := Rect2(r.position + Vector2(c, c), r.size - Vector2(2 * c, 2 * c))
	# corners
	z.draw_texture_rect_region(tex, Rect2(r.position, Vector2(c, c)), Rect2(0, 0, 3, 3), tint)
	z.draw_texture_rect_region(tex, Rect2(Vector2(r.end.x - c, r.position.y), Vector2(c, c)), Rect2(9, 0, 3, 3), tint)
	z.draw_texture_rect_region(tex, Rect2(Vector2(r.position.x, r.end.y - c), Vector2(c, c)), Rect2(0, 9, 3, 3), tint)
	z.draw_texture_rect_region(tex, Rect2(Vector2(r.end.x - c, r.end.y - c), Vector2(c, c)), Rect2(9, 9, 3, 3), tint)
	# edges, stretched between the corners
	z.draw_texture_rect_region(tex, Rect2(Vector2(inner.position.x, r.position.y), Vector2(inner.size.x, c)), Rect2(3, 0, 6, 3), tint)
	z.draw_texture_rect_region(tex, Rect2(Vector2(inner.position.x, r.end.y - c), Vector2(inner.size.x, c)), Rect2(3, 9, 6, 3), tint)
	z.draw_texture_rect_region(tex, Rect2(Vector2(r.position.x, inner.position.y), Vector2(c, inner.size.y)), Rect2(0, 3, 3, 6), tint)
	z.draw_texture_rect_region(tex, Rect2(Vector2(r.end.x - c, inner.position.y), Vector2(c, inner.size.y)), Rect2(9, 3, 3, 6), tint)
	# centre
	z.draw_texture_rect_region(tex, inner, Rect2(3, 3, 6, 6), tint)


# Room name on a banner over the top wall; fades out over its last second (z.banner_time counts down from 3).
static func banner(z, font: Font, room_name: String) -> void:
	if z.banner_time <= 0.0:
		return
	# a small panel that fits its name, in the top wall row (the first row of the room is wall, 48 px at 3x)
	var a := clampf(z.banner_time, 0.0, 1.0)
	var text_w: float = z._font().get_string_size(room_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var r := Rect2(10, 8, text_w + 28.0, 32)
	var u := Surface.new(z, z._room_origin(), z.layout().m)
	frame(u, r, z.ui_stone, Color(1, 1, 1, a))
	u.draw_string(font, r.position + Vector2(14, 22), room_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(GOLD.r, GOLD.g, GOLD.b, a))


# The name of a zone, in the middle of the room, on the first step into it. Fades like the room banner.
static func zone_title(z, font: Font, title: String) -> void:
	if z.zone_title_time <= 0.0:
		return
	var a := clampf(z.zone_title_time, 0.0, 1.0)
	var w: float = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 64.0
	var u := Surface.new(z, z.layout().over_room_origin(), z.layout().m)
	var r := Rect2(504.0 - w * 0.5, 180, w, 72)
	frame(u, r, z.ui_stone, Color(1, 1, 1, a))
	u.draw_string(font, r.position + Vector2(32, 48), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(GOLD.r, GOLD.g, GOLD.b, a))


static func draw(z, font: Font) -> void:
	var l = z.layout()
	_column(z, Surface.new(z, l.column.position, l.col_k), font, l.column_metrics())
	_bar(z, Surface.new(z, l.bar.position, l.bar_k), font, l.bar_metrics(z.QUICK_SLOTS))


static func _column(z, u, font: Font, at: Dictionary) -> void:
	u.draw_rect(Rect2(0, 0, at["w"], at["h"]), COL_BG)
	var grid: Vector2 = at["grid"]
	var cell: float = at["cell"]
	u.draw_string(font, Vector2(grid.x, 36), "BACKPACK", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	z._draw_bp_grid(u, grid, cell)
	z._draw_bp_items(u, grid, cell, font, false)
	# the item card fills the rest of the column: the picture, its name and its line
	var card: Rect2 = at["card"]
	frame(u, card, z.ui_stone)
	var w := card.size.x - 32.0
	var focus := _focus(z)
	if focus == "":
		paragraph(u, font, card.position + Vector2(16, 40), "Nothing in the bag yet.", w, 16, MUTED, 3)
		return
	var d: Dictionary = Describe.entry("items", focus)
	var picture: float = at["picture"]
	u.draw_texture_rect(z.item_tex.get(focus, z.placeholder_tex), Rect2(card.position + Vector2((card.size.x - picture) * 0.5, 16), Vector2(picture, picture)), false)
	var y := 16.0 + picture + 28.0
	paragraph(u, font, card.position + Vector2(16, y), d.get("name", focus), w, 16, TEXT, 2)
	y += mini(2, wrap_lines(font, d.get("name", focus), w, 16).size()) * 24.0 + 12.0
	var line: String = d.get("line", "")
	paragraph(u, font, card.position + Vector2(16, y), line, w, 16, TEXT, int((card.size.y - y - 8.0) / 24.0) + 1)
	# a tall card has room to say how the item is made and used
	y += wrap_lines(font, line, w, 16).size() * 24.0 + 24.0
	for extra in _extras(z, focus):
		var n := wrap_lines(font, extra[0], w, 16).size()
		if y + n * 24.0 > card.size.y - 8.0:
			break
		paragraph(u, font, card.position + Vector2(16, y), extra[0], w, 16, extra[1], n)
		y += n * 24.0 + 24.0


# What else the column card says about an item, as [text, colour]: its recipe, then its number key.
static func _extras(z, item: String) -> Array:
	var out: Array = []
	# how it is made, in plain words: the parts by name, joined with a plus
	for r in z.RECIPES:
		if r["out"] == item:
			var parts: Array = []
			for ing in r["ins"]:
				parts.append(z.ITEM_NAMES[ing])
			var made := "Made from " + " + ".join(parts) + "."
			if r.get("augment", false):
				made = "Adds fire to your Hand Saw, so it also cuts vines."
			out.append([made, GOOD])
			break
	if z.USE_TOOLS.has(item):
		var slot: int = z.quick.find(item)
		if slot >= 0:
			out.append(["Use: face the obstacle it works on, then use it from its quick slot.", MUTED])
		else:
			out.append(["Use: put it in a quick slot first, then face the obstacle it works on.", MUTED])
	return out


# The item the card shows: the one under the mouse, else the selected one, else the first item in the bag.
static func _focus(z) -> String:
	if z.hover_bp != "":
		return z.hover_bp
	if z.bp_sel != "" and z.bp_layout.has(z.bp_sel):
		return z.bp_sel
	var keys: Array = z.bp_layout.keys()
	keys.sort()
	return keys[0] if not keys.is_empty() else ""


static func _bar(z, u, font: Font, at: Dictionary) -> void:
	u.draw_rect(Rect2(0, 0, at["w"], at["h"]), BAR_BG)
	# tool slots, centred in the left part of the bar; the icon when crafted, a dark silhouette when not
	var slots: Array = at["slots"]
	for i in slots.size():
		var tool: String = z.quick[i]
		var have := tool != "" and int(z.inv.get(tool, 0)) > 0
		var r: Rect2 = slots[i]
		frame(u, r, z.ui_wood, Color.WHITE if have else Color(0.6, 0.6, 0.6, 1.0))
		if tool != "":
			var tex: Texture2D = z.item_tex.get(tool, z.placeholder_tex)
			if have:
				u.draw_texture_rect(tex, r.grow(-8), false)
			else:
				u.draw_texture_rect(tex, r.grow(-8), false, Color(0.5, 0.5, 0.56, 0.45))
		u.draw_string(font, r.position + Vector2(4, r.size.y + 16), z._slot_key(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD if have else MUTED)
		if i == z.tool_sel:
			u.draw_rect(r.grow(4), GOLD, false, 3.0)  # the tool the bumpers picked, used by the right trigger
	# dialogue box: a message when there is one, else the room's hint
	var dr: Rect2 = at["dialogue"]
	frame(u, dr, z.ui_stone)
	var line: String = z.ROOMS[z.cur]["hint"]
	var col := TEXT
	if z.message_time > 0.0 and z.message != "":
		line = z.message
		col = WARN
	paragraph(u, font, dr.position + Vector2(20, at["first"]), line, dr.size.x - 40, at["text"], col, at["lines"], at["leading"])


# Key prompts that appear only where they help: the thing the hero faces, if it can be used.
static func prompt(z, font: Font) -> void:
	var target: Vector2i = z.pos + z.DIR_VEC[z.facing]
	var t: String = z.rooms[z.cur]["tiles"].get(target, ".")
	var label := ""
	var icon: Texture2D = null
	if t in ["W", "B", "C", "V"] or (t == "U" and int(z.inv.get("handle", 0)) > 0):
		label = "E"
	elif z.TOOL_FOR.has(t) and z.show_hints:
		# the hints setting marks what works here with the tool's picture, never with its key number
		icon = z.item_tex.get(z.TOOL_FOR[t], null)
	if label == "" and icon == null:
		return
	var l = z.layout()
	var corner: Vector2 = z._room_origin() + Vector2(target + Vector2i(1, 0)) * l.tile + Vector2(-30, 4) * l.m
	var u := Surface.new(z, corner, l.m)
	var r := Rect2(0, 0, 26, 26)
	u.draw_rect(r, CHIP_BG)
	u.draw_rect(r, GOLD, false, 2.0)
	if icon != null:
		u.draw_texture_rect(icon, r.grow(-3), false)
	else:
		u.draw_string(font, r.position + Vector2(6, 19), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)


# Prompts: keycaps when the last input was a keyboard, controller buttons when it was a gamepad.
const PAD_LABEL := {"E": "A", "Esc": "B", "C": "X", "I": "Y", "Z": "BACK", "R": "START", "F": "RB", "G": "LB", "X": "X", "1-9": "LB RB", "1-3": "LB RB", "Tab": "BACK"}
const PAD_COLOR := {"A": Color(0.36, 0.72, 0.36), "B": Color(0.84, 0.30, 0.30), "X": Color(0.30, 0.52, 0.90), "Y": Color(0.92, 0.80, 0.30)}


# Where each prompt of a key bar sits (chip and words together), in the same units as y, so a screen can let the
# mouse click them. A key is [keyboard label, words] with an optional third entry: its controller label.
static func key_rects(z, font: Font, keys: Array, y: float) -> Array:
	var pad: bool = z.last_device == "pad"
	var widths := []
	var total := 0.0
	for k in keys:
		var cw := _chip_width(font, _label(k, pad), pad)
		widths.append(cw + 8.0 + font.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		total += widths[-1] + 28.0
	var x := 504.0 - (total - 28.0) * 0.5  # centred on the room area the menu sits over
	var out := []
	for width in widths:
		out.append(Rect2(x, y, width, 30))
		x += width + 28.0
	return out


static func _label(k: Array, pad: bool) -> String:
	if not pad:
		return k[0]
	return k[2] if k.size() > 2 else PAD_LABEL.get(k[0], k[0])


static func key_bar(z, g, font: Font, keys: Array, y: float) -> void:
	var pad: bool = z.last_device == "pad"
	var rects := key_rects(z, font, keys, y)
	# a plate behind the prompts, so they read where they sit over the tool bar or the room
	g.draw_rect(Rect2(rects[0].position.x - 14.0, y - 8.0, rects[-1].end.x - rects[0].position.x + 28.0, 46.0), Color(0.08, 0.07, 0.12, 0.97))
	for i in keys.size():
		var k: Array = keys[i]
		var x: float = rects[i].position.x
		var label := _label(k, pad)
		var cw := _chip_width(font, label, pad)
		if pad and PAD_COLOR.has(label):
			g.draw_circle(Vector2(x + 15, y + 15), 15.0, PAD_COLOR[label])
			g.draw_circle(Vector2(x + 15, y + 15), 15.0, Color(0.09, 0.07, 0.10), false, 2.0)
			g.draw_string(font, Vector2(x + 15 - 8, y + 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.08, 0.06, 0.08))
		else:
			var r := Rect2(x, y, cw, 30)
			g.draw_rect(r, CHIP_BG)
			g.draw_rect(r, GOLD, false, 2.0)
			g.draw_string(font, r.position + Vector2(7, 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD)
		g.draw_string(font, Vector2(x + cw + 8, y + 22), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)


static func _chip_width(font: Font, label: String, pad: bool) -> float:
	if pad and PAD_COLOR.has(label):
		return 30.0
	return 14.0 + font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
