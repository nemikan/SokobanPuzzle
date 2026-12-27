extends RefCounted
## Mini-games for things that stand in the way: vines to pull free, rock to crack, a log to split. A tool that works on the thing
## opens its game; finishing it clears the way. Boards come from obstacles.json (tools/obstacle_boards.py makes and proves them).
##
## z.play is {} or the open game: {"kind", "cell", "board", "history", "cursor", "shake", "slide"}. It is not saved: leaving
## costs nothing. History holds one entry per move: a vine's index, a struck [column, height], or the gap that was marked.

const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")
const BOX := Rect2(204, 52, 600, 472)
const KEYS_Y := 540.0
const KEYS := [["Arrows", "Move", "D-pad"], ["Space", "Use", "A"], ["Z", "Undo", "X"], ["R", "Reset", "Y"], ["Esc", "Leave", "B"]]
const ACTIONS := ["", "press", "undo", "reset", "leave"]
const KIND := {"v": "vine", "o": "rock", "l": "log"}
const TITLE := {"vine": "Tangled Vines", "rock": "Cracked Rock", "log": "Fallen Log"}
const GOAL := {
	"vine": "Pull every vine free. A vine slides out tip first, so its way to the edge must be clear.",
	"rock": "Break it all. A blow shatters every touching chunk of one color, and the rest drops down.",
	"log": "Mark cuts so that all %d pieces weigh the same. Then they can be rolled aside.",
}
const DONE := {"vine": "The last vine slips free and the tangle falls apart.", "rock": "The rock comes down in rubble. The way is open.", "log": "Even pieces, easily rolled aside."}
const STEP := {"N": Vector2i(0, -1), "S": Vector2i(0, 1), "W": Vector2i(-1, 0), "E": Vector2i(1, 0)}
const GREENS := [Color("3f8a45"), Color("6aa84a"), Color("2f7560"), Color("8a9a3c"), Color("4f7a35"), Color("5fa57a")]
const ROCKS := {"a": Color("8b8f9c"), "b": Color("a9785a"), "c": Color("5f7f8c")}

static var _boards := {}


static func boards() -> Dictionary:
	if _boards.is_empty():
		_boards = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/obstacles.json"))
	return _boards


static func open(z, cell: Vector2i, tile: String) -> void:
	var kind: String = KIND[tile]
	var list: Array = boards()[kind]
	var board: Dictionary = list[(cell.x + cell.y * 3 + z.cur.hash()) % list.size()]
	z.play = {"kind": kind, "cell": cell, "board": board, "history": [], "cursor": 0, "shake": {}, "slide": {}}


# ---------- rules ----------

# vine: the indexes still in place. rock: the columns, each a string from the bottom up. log: the marked gaps.
static func state(kind: String, board: Dictionary, history: Array) -> Array:
	match kind:
		"vine":
			var left := []
			var pulled := history.map(func(i): return int(i))
			for i in board["vines"].size():
				if not pulled.has(i):
					left.append(i)
			return left
		"rock":
			var cols: Array = board["cols"].duplicate()
			for s in history:
				cols = _strike(cols, int(s[0]), int(s[1]))
			return cols
	var marks := []
	for g in history:
		if marks.has(int(g)):
			marks.erase(int(g))
		else:
			marks.append(int(g))
	marks.sort()
	return marks


static func solved(kind: String, board: Dictionary, history: Array) -> bool:
	var s := state(kind, board, history)
	match kind:
		"vine": return s.is_empty()
		"rock": return s.all(func(c): return c == "")
	var w := weights(board, s)
	return w.size() == int(board["pieces"]) and w.all(func(x): return x == w[0])


static func weights(board: Dictionary, marks: Array) -> Array:
	var out := [0]
	for i in board["weights"].size():
		out[-1] += int(board["weights"][i])
		if marks.has(i):
			out.append(0)
	return out


static func _strike(cols: Array, x: int, y: int) -> Array:
	var kind: String = cols[x][y]
	var hit := {Vector2i(x, y): true}
	var todo := [Vector2i(x, y)]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in STEP:
			var n: Vector2i = c + STEP[d]
			if not hit.has(n) and n.x >= 0 and n.x < cols.size() and n.y >= 0 and n.y < (cols[n.x] as String).length() and cols[n.x][n.y] == kind:
				hit[n] = true
				todo.append(n)
	var out := []
	for i in cols.size():
		var col := ""
		for j in (cols[i] as String).length():
			if not hit.has(Vector2i(i, j)):
				col += cols[i][j]
		out.append(col)
	return out


static func _vine_at(board: Dictionary, left: Array, c: Vector2i) -> int:
	for i in left:
		for v in board["vines"][i]["cells"]:
			if Vector2i(int(v[0]), int(v[1])) == c:
				return i
	return -1


# The vine that lies across vine i's way out, or -1.
static func blocked_by(board: Dictionary, left: Array, i: int) -> int:
	var tip: Array = board["vines"][i]["cells"][-1]
	var c := Vector2i(int(tip[0]), int(tip[1]))
	var step: Vector2i = STEP[board["vines"][i]["dir"]]
	c += step
	while c.x >= 0 and c.y >= 0 and c.x < int(board["w"]) and c.y < int(board["h"]):
		var other := _vine_at(board, left, c)
		if other >= 0:
			return other
		c += step
	return -1


# ---------- playing ----------

static func move(z, entry: Variant) -> void:
	var p: Dictionary = z.play
	if p["kind"] == "rock" and p["history"].size() >= int(p["board"]["limit"]):
		p["shake"] = {"i": 0, "t": 0.3}
		return
	p["history"].append(entry)
	if solved(p["kind"], p["board"], p["history"]):
		z._snapshot()
		z.rooms[z.cur]["tiles"][p["cell"]] = "."
		z.play = {}
		z.Effects.spawn(z, "dust", z._cell_centre(p["cell"]))
		z.Effects.spawn(z, "sparkle", z._cell_centre(p["cell"]))
		z._show(DONE[p["kind"]])


static func press(z) -> void:
	var p: Dictionary = z.play
	var b: Dictionary = p["board"]
	match p["kind"]:
		"log":
			move(z, p["cursor"])
		"vine":
			var left := state("vine", b, p["history"])
			var i := _vine_at(b, left, _cursor_cell(p))
			if i < 0:
				return
			var by := blocked_by(b, left, i)
			if by >= 0:
				p["shake"] = {"i": by, "t": 0.45}
				return
			p["slide"] = {"i": i, "t": 0.0}
			move(z, i)
		"rock":
			var c := _cursor_cell(p)
			var y := int(b["h"]) - 1 - c.y
			if y < (state("rock", b, p["history"])[c.x] as String).length():
				move(z, [c.x, y])


static func act(z, action: String) -> void:
	match action:
		"press": press(z)
		"undo": z.play["history"].pop_back()
		"reset": z.play["history"] = []
		"leave": z.play = {}


static func _wide(p: Dictionary) -> int:
	return p["board"]["weights"].size() - 1 if p["kind"] == "log" else int(p["board"]["w"])


static func _high(p: Dictionary) -> int:
	return 1 if p["kind"] == "log" else int(p["board"]["h"])


static func _cursor_cell(p: Dictionary) -> Vector2i:
	return Vector2i(p["cursor"] % _wide(p), p["cursor"] / _wide(p))


static func input(z, delta: float) -> void:
	for k in ["shake", "slide"]:
		var a: Dictionary = z.play[k]
		if not a.is_empty():
			a["t"] += delta if k == "slide" else -delta
			if a["t"] <= 0.0 or a["t"] > 0.35 and k == "slide":
				z.play[k] = {}
	var mv := Vector2i.ZERO
	for m in [["move_up", Vector2i(0, -1)], ["move_down", Vector2i(0, 1)], ["move_left", Vector2i(-1, 0)], ["move_right", Vector2i(1, 0)]]:
		if z.Controls.menu_just((m[0] as String).substr(5)):
			mv = m[1]
	if mv != Vector2i.ZERO:
		var c := _cursor_cell(z.play) + mv
		z.play["cursor"] = posmod(c.y, _high(z.play)) * _wide(z.play) + posmod(c.x, _wide(z.play))
	for action in ["press", "undo", "reset", "leave"]:
		if not z.play.is_empty() and Input.is_action_just_pressed("panel_" + action):
			act(z, action)


static func mouse(z, event: InputEventMouse) -> void:
	var l = z.layout()
	var at: Vector2 = (event.position - l.over_room_origin()) / l.m
	var over := -1
	for i in _wide(z.play) * _high(z.play):
		if spot(z.play, i).has_point(at):
			over = i
	if over >= 0:
		z.play["cursor"] = over
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		z.last_device = "key"
		if over >= 0:
			press(z)
			return
		var rects := PlayHud.key_rects(z, z._font(), KEYS, KEYS_Y)
		for i in rects.size():
			if (rects[i] as Rect2).grow(6).has_point(at):
				act(z, ACTIONS[i])
				return


# ---------- drawing ----------

static func _cell(p: Dictionary) -> float:
	return 46.0 if p["kind"] == "vine" else 52.0


static func _corner(p: Dictionary) -> Vector2:
	return Vector2(BOX.get_center().x - _wide(p) * _cell(p) * 0.5, BOX.position.y + 66.0)


# Where cursor place i sits, in design units.
static func spot(p: Dictionary, i: int) -> Rect2:
	if p["kind"] == "log":
		var bar := _log_rect()
		var each: float = bar.size.x / p["board"]["weights"].size()
		return Rect2(bar.position.x + each * (i + 1) - 14.0, bar.position.y - 16.0, 28.0, bar.size.y + 32.0)
	var c := _cell(p)
	return Rect2(_corner(p) + Vector2(i % _wide(p), i / _wide(p)) * c, Vector2(c, c))


static func _log_rect() -> Rect2:
	return Rect2(BOX.position.x + 30.0, BOX.position.y + 140.0, BOX.size.x - 60.0, 84.0)


static func draw(z, font: Font) -> void:
	var p: Dictionary = z.play
	var l = z.layout()
	z.draw_rect(l.room_area, Color(0.04, 0.03, 0.07, 0.6))
	var u := Surface.new(z, l.over_room_origin(), l.m)
	PlayHud.frame(u, BOX, z.ui_stone)
	var x := BOX.position.x + 28.0
	var w := BOX.size.x - 56.0
	u.draw_string(font, Vector2(x, BOX.position.y + 44), TITLE[p["kind"]], HORIZONTAL_ALIGNMENT_LEFT, w, 16, Color(0.93, 0.77, 0.38))
	var goal: String = GOAL[p["kind"]]
	match p["kind"]:
		"vine": _draw_vines(u, p)
		"rock":
			_draw_rock(u, p)
			var left: int = int(p["board"]["limit"]) - p["history"].size()
			var words := "%d blows left" % left if left != 1 else "1 blow left"
			if left == 0:
				words = "Out of blows. Reset to try again."
			var tw: float = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			u.draw_string(font, Vector2(BOX.end.x - 28.0 - tw, BOX.position.y + 44), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.86, 0.45))
		"log":
			_draw_log(u, font, p)
			goal = goal % int(p["board"]["pieces"])
	PlayHud.paragraph(u, font, Vector2(x, BOX.end.y - 76), goal, w, 16, Color(0.78, 0.75, 0.86), 3)
	PlayHud.key_bar(z, u, font, KEYS, KEYS_Y)


static func _draw_vines(u, p: Dictionary) -> void:
	var b: Dictionary = p["board"]
	var c := _cell(p)
	var o := _corner(p)
	u.draw_rect(Rect2(o - Vector2(8, 8), Vector2(int(b["w"]), int(b["h"])) * c + Vector2(16, 16)), Color(0.09, 0.13, 0.11))
	var left := state("vine", b, p["history"])
	var show := left.duplicate()
	if not p["slide"].is_empty():
		show.append(p["slide"]["i"])
	for i in show:
		var v: Dictionary = b["vines"][i]
		var step := Vector2(STEP[v["dir"]])
		var off := Vector2.ZERO
		var col: Color = GREENS[i % GREENS.size()]
		if not left.has(i):
			off = step * float(p["slide"]["t"]) * 900.0
			col.a = 1.0 - float(p["slide"]["t"]) / 0.35
		elif p["shake"].get("i", -1) == i:
			off = step.orthogonal() * sin(float(p["shake"]["t"]) * 60.0) * 4.0
			col = col.lerp(Color(0.95, 0.4, 0.3), 0.55)
		var pts := []
		for q in v["cells"]:
			pts.append(o + (Vector2(int(q[0]), int(q[1])) + Vector2(0.5, 0.5)) * c + off)
		for pass_i in 2:
			var wide := 20.0 if pass_i == 0 else 14.0
			var tone := Color(0.05, 0.10, 0.07, col.a) if pass_i == 0 else col
			for k in pts.size():
				u.draw_circle(pts[k], wide * 0.5, tone)
				if k > 0:
					u.draw_line(pts[k - 1], pts[k], tone, wide)
		# the tip: a pale arrowhead that points the way the vine slides
		var tip: Vector2 = pts[-1]
		var side := step.orthogonal()
		u.draw_colored_polygon(PackedVector2Array([tip + step * 20.0, tip + side * 12.0, tip - side * 12.0]), Color(0.90, 0.96, 0.66, col.a))
	u.draw_rect(spot(p, p["cursor"]).grow(-2), Color.WHITE, false, 3.0)


static func _draw_rock(u, p: Dictionary) -> void:
	var b: Dictionary = p["board"]
	var cols := state("rock", b, p["history"])
	var c := _cell(p)
	var o := _corner(p)
	u.draw_rect(Rect2(o - Vector2(8, 8), Vector2(int(b["w"]), int(b["h"])) * c + Vector2(16, 16)), Color(0.10, 0.10, 0.13))
	for x in cols.size():
		for y in (cols[x] as String).length():
			var r := Rect2(o + Vector2(x, int(b["h"]) - 1 - y) * c, Vector2(c, c)).grow(-2)
			var kind: String = cols[x][y]
			var col: Color = ROCKS[kind]
			u.draw_rect(r, col)
			u.draw_rect(Rect2(r.position, Vector2(r.size.x, 5)), col.lightened(0.3))
			u.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 6), Vector2(r.size.x, 6)), col.darkened(0.35))
			# a mark as well as a colour, so the three kinds can be told apart without colour
			var m := r.get_center()
			match kind:
				"a": u.draw_line(m + Vector2(-9, 5), m + Vector2(8, -6), col.darkened(0.45), 4.0)
				"b": u.draw_circle(m, 6.0, col.darkened(0.45))
				"c":
					u.draw_line(m + Vector2(-9, -4), m + Vector2(9, -4), col.darkened(0.5), 4.0)
					u.draw_line(m + Vector2(-9, 6), m + Vector2(9, 6), col.darkened(0.5), 4.0)
	u.draw_rect(spot(p, p["cursor"]).grow(-1), Color.WHITE, false, 3.0)


static func _draw_log(u, font: Font, p: Dictionary) -> void:
	var b: Dictionary = p["board"]
	var marks := state("log", b, p["history"])
	var bar := _log_rect()
	var n: int = b["weights"].size()
	var each := bar.size.x / n
	u.draw_rect(bar, Color("7a5030"))
	u.draw_rect(Rect2(bar.position, Vector2(bar.size.x, 14)), Color("a97a4a"))
	u.draw_rect(Rect2(bar.position + Vector2(0, bar.size.y - 14), Vector2(bar.size.x, 14)), Color("4a2f1e"))
	for i in n:
		var c := bar.position + Vector2(each * (i + 0.5), bar.size.y * 0.5)
		u.draw_circle(c, 17.0, Color("4a2f1e"))
		u.draw_circle(c, 14.0, Color("d9b27a"))
		u.draw_string(font, c + Vector2(-7, 9), str(int(b["weights"][i])), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("3a2415"))
		if i < n - 1:
			var gx := bar.position.x + each * (i + 1)
			if marks.has(i):
				u.draw_line(Vector2(gx, bar.position.y - 12), Vector2(gx, bar.end.y + 12), Color("f0e6cc"), 6.0)
			elif i == p["cursor"]:
				u.draw_line(Vector2(gx, bar.position.y - 12), Vector2(gx, bar.end.y + 12), Color(1, 1, 1, 0.55), 3.0)
	if marks.has(p["cursor"]):
		u.draw_rect(spot(p, p["cursor"]).grow(-4), Color.WHITE, false, 2.0)
	# the weight of each piece as it is marked now
	var w := weights(b, marks)
	var even: bool = w.all(func(q): return q == w[0]) and w.size() == int(b["pieces"])
	var from := 0
	for k in w.size():
		var to: int = marks[k] + 1 if k < marks.size() else n
		var mid := bar.position.x + each * (from + to) * 0.5
		var text := str(w[k])
		u.draw_string(font, Vector2(mid - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x * 0.5, bar.end.y + 56), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.56, 0.94, 0.56) if even else Color(0.94, 0.92, 0.88))
		from = to
