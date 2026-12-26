extends RefCounted
# Where everything sits, worked out from the window size. This is the only file that does that.
#
# The room scale is picked first: the largest whole number at which a 21x12 tile room of 16px art fits beside the
# backpack column and above the tool bar. The column and bar get the rest of the window.
#   1280x720:  3x, room 1008x576,  column 272, bar 144
#   1920x1080: 5x, room 1680x960,  column 240, bar 120
#   2560x1440: 6x, room 2016x1152, column 544, bar 288
#
# Screens are drawn in "design units" through game/surface.gd, each with its own factor:
#   col_k, bar_k  whole numbers for the column and bar
#   m             menus, tooltips and overlays: 1, 1.5 or 2 (the 8px pixel font stays on whole pixels at each)
# A window smaller than 1280x720 keeps the 1280x720 layout and is scaled down as a whole (zone.gd _ready).

const COLS := 21
const ROWS := 12
const ART := 16
const BASE := Vector2(1280, 720)  # the smallest window laid out at its own size
const BASE_ROOM := Vector2(1008, 576)  # the room area at 1280x720, which over-room menus are designed against
const MIN_COL := 240.0
const MIN_BAR := 120.0

var size := BASE
var scale := 3
var tile := 48
var room_area := Rect2()
var column := Rect2()
var bar := Rect2()
var m := 1.0
var col_k := 1
var bar_k := 1


static func of(window: Vector2) -> RefCounted:
	var l = load("res://prototype/game/layout.gd").new()
	l._compute(window.max(BASE))
	return l


func _compute(window: Vector2) -> void:
	size = window
	scale = maxi(1, int(minf(floorf((size.x - MIN_COL) / float(COLS * ART)), floorf((size.y - MIN_BAR) / float(ROWS * ART)))))
	tile = ART * scale
	room_area = Rect2(0, 0, COLS * tile, ROWS * tile)
	column = Rect2(room_area.end.x, 0, size.x - room_area.end.x, size.y)
	bar = Rect2(0, room_area.end.y, room_area.end.x, size.y - room_area.end.y)
	m = maxf(1.0, floorf(minf(size.x / BASE.x, size.y / BASE.y) * 2.0) / 2.0)
	col_k = maxi(1, int(minf(column.size.x / MIN_COL, size.y / BASE.y)))
	bar_k = maxi(1, int(minf(bar.size.y / MIN_BAR, bar.size.x / 1000.0)))


# ---------- the room ----------

# Top left of a room of cols by rows tiles: a room smaller than 21x12 is centred at the same scale.
func room_origin(cols: int, rows: int) -> Vector2:
	var spare := room_area.size - Vector2(cols, rows) * tile
	return room_area.position + (spare / (2.0 * scale)).floor() * scale


# zone.gd draws rooms in 48-unit tiles; this scales those units to the screen.
func room_factor() -> float:
	return tile / 48.0


# ---------- menus and overlays ----------

# Where design point (0, 0) of a full-screen 1280x720 overlay sits.
func screen_origin() -> Vector2:
	return ((size - BASE * m) * 0.5).floor()


# Where design point (0, 0) of a menu over the room sits: centred on the room area, never off the window.
func over_room_origin() -> Vector2:
	var at := ((room_area.size - BASE_ROOM * m) * 0.5).floor()
	return Vector2(maxf(0.0, at.x), clampf(at.y, 0.0, maxf(0.0, size.y - BASE.y * m)))


# ---------- backpack column (design units, col_k) ----------

func column_metrics() -> Dictionary:
	var w := column.size.x / col_k
	var h := size.y / col_k
	var inner := minf(w, 320.0)
	var left := floorf((w - inner) * 0.5)
	var cell := minf(24.0, floorf((inner - 16.0) / 10.0))
	var grid := Vector2(left + floorf((inner - 10.0 * cell) * 0.5), 52.0)
	var top := grid.y + 10.0 * cell + 14.0
	var card := Rect2(left + 12.0, top, inner - 24.0, h - top - 12.0)
	var picture := 192.0 if card.size.y >= 600.0 and card.size.x >= 208.0 else 112.0
	return {"w": w, "h": h, "cell": cell, "grid": grid, "card": card, "picture": picture}


# ---------- tool bar (design units, bar_k) ----------

func bar_metrics(tools: int) -> Dictionary:
	var w := bar.size.x / bar_k
	var h := bar.size.y / bar_k
	var big := w >= 1500.0  # room for larger slots and 24px text
	var area := 740.0 if big else 508.0
	var max_step := 72.0 if big else 64.0
	var step := minf(max_step, floorf((area - 8.0) / maxi(tools, 1)))
	var slot := step - 8.0
	var total := (tools - 1) * step + slot
	var top := 20.0 if h >= 144.0 else 16.0
	var slots: Array = []
	for i in tools:
		slots.append(Rect2(16.0 + floorf((area - total) * 0.5) + i * step, top, slot, slot))
	var dialogue := Rect2(area + 32.0, 8.0, w - area - 48.0, h - 16.0)
	return {"w": w, "h": h, "slots": slots, "dialogue": dialogue, "text": 24 if big else 16,
		"lines": 3 if big else 4, "leading": 1.25 if big else 1.5, "first": 36.0 if big else 34.0}
