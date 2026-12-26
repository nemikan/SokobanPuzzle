extends Node2D
## First playable slice: one zone of 8 screens (crate rooms, maze rooms and a bag gatehouse).
## Layer 1: crate puzzles. Layer 2: chests unlock items. Layer 3: tools clear obstacles.
## Layer 4: permanent workbench crafting and one elemental augment (Pyre Crystal on the Hand Saw).
## Layer 5: a bag board. Fit your crafted tool into its slot to open the final door.
## Room layouts come from prototype/rooms.json (built and verified by prototype/tools/build_rooms.py).

const TILE := 48
const ORIGIN := Vector2(48, 88)
const COLS := 16
const ROWS := 9
const STEP_DELAY := 0.12
const UNDO_LIMIT := 400
const BAG_W := 6
const BAG_H := 3
const BP_W := 6
const BP_H := 4

const DIR_VEC := {"N": Vector2i(0, -1), "S": Vector2i(0, 1), "W": Vector2i(-1, 0), "E": Vector2i(1, 0)}
const DIR_ACTION := {"N": "move_up", "S": "move_down", "W": "move_left", "E": "move_right"}
const GAP := {"N": Vector2i(7, 0), "S": Vector2i(7, 8), "W": Vector2i(0, 4), "E": Vector2i(15, 4)}
const ARRIVE := {"N": Vector2i(7, 1), "S": Vector2i(7, 7), "W": Vector2i(1, 4), "E": Vector2i(14, 4)}

# Each link: room A, A's side, room B, B's side, and the blocker on A's side of the gap.
# "g" gate (opens when the room's crates are solved), "o" boulder (Heavy Hammer),
# "l" log (Hand Saw), "v" vine (Precision Cutter or fire-augmented Hand Saw),
# "k" bag door (opens when the bag board is solved), "." open.
const LINKS := [
	["r0", "E", "r1", "W", "g"],
	["r1", "S", "r2", "N", "g"],
	["r2", "E", "r3", "W", "g"],
	["r3", "N", "r4", "S", "."],
	["r3", "E", "r5", "W", "."],
	["r3", "S", "r6", "N", "."],
	["r4", "N", "r7", "S", "o"],
	["r4", "E", "r5", "N", "."],
	["r5", "E", "r7", "W", "v"],
	["r6", "S", "r7", "N", "l"],
	["r2", "S", "r6", "W", "."],
	["r7", "E", "", "", "k"],
]

var ROOMS := {}

const ITEM_NAMES := {
	"shaft": "Wooden Shaft",
	"head": "Hardened Steel Head",
	"rope": "Coiled Rope",
	"pyre": "Pyre Crystal",
	"hammer": "Heavy Hammer",
	"saw": "Hand Saw",
	"cutter": "Precision Cutter",
}
const CHEST_ITEM := {"c": "shaft", "d": "shaft", "h": "head", "r": "rope", "e": "rope", "f": "pyre"}
const CHEST_NAME := {"c": "shaft", "d": "shaft", "h": "head", "r": "rope", "e": "rope", "f": "crystal"}
const TOOLS := ["hammer", "saw", "cutter"]
const TOOL_FOR := {"o": "hammer", "l": "saw", "v": "cutter"}
const RECIPES := [
	{"out": "hammer", "ins": ["shaft", "head"], "desc": "Breaks boulders", "line": "Heavy Hammer = Wooden Shaft + Hardened Steel Head"},
	{"out": "saw", "ins": ["shaft", "rope"], "desc": "Cuts logs", "line": "Hand Saw = Wooden Shaft + Coiled Rope"},
	{"out": "cutter", "ins": ["head", "rope"], "desc": "Snips vines", "line": "Precision Cutter = Hardened Steel Head + Coiled Rope"},
	{"out": "saw", "ins": ["pyre"], "augment": true, "desc": "Augment: your Hand Saw also burns vines", "line": "Fire-augment Hand Saw = Pyre Crystal"},
]

# Bag board: base shape of each piece, and the slot it must fill (after rotation and placement).
const BAG_SHAPE := {
	"hammer": [Vector2i(0, 0), Vector2i(1, 0)],
	"saw": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"cutter": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
}
const BAG_TARGET := {
	"hammer": [Vector2i(0, 0), Vector2i(0, 1)],
	"saw": [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)],
	"cutter": [Vector2i(3, 1), Vector2i(3, 2), Vector2i(4, 2)],
}

# Backpack: every item you hold gets a spot on a grid. Shapes are the items' footprints.
const BP_SHAPE := {
	"shaft": [Vector2i(0, 0), Vector2i(0, 1)],
	"head": [Vector2i(0, 0)],
	"rope": [Vector2i(0, 0), Vector2i(1, 0)],
	"pyre": [Vector2i(0, 0)],
	"hammer": [Vector2i(0, 0), Vector2i(1, 0)],
	"saw": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"cutter": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
}
const ITEM_DESC := {
	"shaft": "Wooden shaft. Used in the Heavy Hammer and Hand Saw.",
	"head": "Hardened steel head. Used in the Heavy Hammer and Precision Cutter.",
	"rope": "Coiled rope. Used in the Hand Saw and Precision Cutter.",
	"pyre": "Pyre Crystal. A fire element; it augments the Hand Saw.",
	"hammer": "Heavy Hammer. Breaks boulders.",
	"saw": "Hand Saw. Cuts logs.",
	"cutter": "Precision Cutter. Snips vines.",
}
const ITEM_COL := {
	"shaft": Color(0.62, 0.42, 0.22),
	"head": Color(0.66, 0.68, 0.74),
	"rope": Color(0.84, 0.72, 0.42),
	"pyre": Color(0.96, 0.46, 0.2),
	"hammer": Color(0.5, 0.52, 0.58),
	"saw": Color(0.56, 0.36, 0.18),
	"cutter": Color(0.3, 0.64, 0.32),
}

# Palette: warm stone floors, cool blue-grey walls, gold accents (original colours for this game).
const FLOOR_A := Color(0.80, 0.72, 0.56)
const FLOOR_B := Color(0.76, 0.67, 0.51)
const GROUT := Color(0.62, 0.53, 0.40)
const SPECK := Color(0.68, 0.60, 0.46)
const WALL_TOP := Color(0.46, 0.50, 0.62)
const WALL_FACE := Color(0.30, 0.33, 0.42)
const WALL_SHADE := Color(0.20, 0.22, 0.30)
const OUTLINE := Color(0.10, 0.08, 0.12)
const PLATE_C := Color(0.36, 0.62, 0.96)
const GATE_C := Color(0.42, 0.34, 0.30)
const BOULDER_C := Color(0.58, 0.58, 0.62)
const VINE_C := Color(0.22, 0.58, 0.28)
const VINE_D := Color(0.14, 0.40, 0.20)
const LOG_C := Color(0.56, 0.36, 0.20)
const LOG_D := Color(0.38, 0.23, 0.12)
const BENCH_C := Color(0.52, 0.34, 0.18)
const CHEST_C := Color(0.90, 0.70, 0.24)
const CHEST_D := Color(0.56, 0.38, 0.12)
const EXIT_C := Color(0.98, 0.94, 0.52)
const BOX_C := Color(0.74, 0.48, 0.24)
const BOX_D := Color(0.46, 0.28, 0.12)
const BOARD_C := Color(0.44, 0.34, 0.66)
const PLAYER_C := Color(0.22, 0.62, 0.36)
const PLAYER_HAT := Color(0.16, 0.42, 0.24)
const SKIN_C := Color(0.96, 0.82, 0.66)
const HUD_BG := Color(0.10, 0.12, 0.30, 0.94)
const HUD_EDGE := Color(0.92, 0.92, 1.0)
const TEXT_C := Color(0.97, 0.96, 0.92)
const MUTED_C := Color(0.66, 0.66, 0.74)
const GOOD_C := Color(0.56, 0.94, 0.56)
const WARN_C := Color(1.0, 0.86, 0.45)
const TOOL_COL := {"hammer": Color(0.5, 0.52, 0.58), "saw": Color(0.56, 0.36, 0.18), "cutter": Color(0.3, 0.64, 0.32)}

var rooms := {}
var exits := {}
var blockers := {}
var cur := "r0"
var pos := Vector2i(2, 4)
var facing := "E"
var inv := {}
var collected := {}
var aug_saw := false
var undo_stack: Array = []
var menu_open := false
var bag_open := false
var bag_cursor := Vector2i(0, 0)
var bag_sel := ""
var bag_rot := {}
var bag_placed := {}
var bp_open := false
var bp_cursor := Vector2i(0, 0)
var bp_sel := ""
var bp_layout := {}
var won := false
var message := ""
var message_time := 0.0
var cooldown := 0.0
var anim_t := 1.0
var player_from := Vector2i(2, 4)
var box_anim := {}
const ANIM_TIME := 0.12


func _ready() -> void:
	get_window().content_scale_size = Vector2i(1280, 720)
	_load_rooms()
	_check_layouts()
	_setup_actions()
	_build_links()
	for id in ROOMS:
		rooms[id] = _fresh_room(id)
	pos = ROOMS[cur]["spawn"]
	_show("Arrow keys or WASD to move. E to use things. I opens the backpack. Z undo. R resets the room.")
	queue_redraw()


func _load_rooms() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("prototype/rooms.json could not be read")
		return
	for id in data:
		var d: Dictionary = data[id]
		var s: Array = d["spawn"]
		ROOMS[id] = {
			"name": d["name"],
			"spawn": Vector2i(int(s[0]), int(s[1])),
			"hint": d["hint"],
			"rows": d["rows"],
		}


func _check_layouts() -> void:
	for id in ROOMS:
		var rows: Array = ROOMS[id]["rows"]
		if rows.size() != ROWS:
			push_error("%s has %d rows, expected %d" % [id, rows.size(), ROWS])
		for row in rows:
			if (row as String).length() != COLS:
				push_error("%s row has length %d, expected %d: %s" % [id, (row as String).length(), COLS, row])


func _setup_actions() -> void:
	var bindings := {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"interact": [KEY_E],
		"undo": [KEY_Z],
		"reset": [KEY_R],
		"cancel": [KEY_ESCAPE, KEY_Q],
		"tool_1": [KEY_1],
		"tool_2": [KEY_2],
		"tool_3": [KEY_3],
		"tool_4": [KEY_4],
		"rotate": [KEY_F],
		"pickup": [KEY_X],
		"inventory": [KEY_I],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.keycode = key
			InputMap.action_add_event(action, ev)


func _build_links() -> void:
	for link in LINKS:
		var a: String = link[0]
		var da: String = link[1]
		var b: String = link[2]
		var db: String = link[3]
		blockers[a + da] = link[4]
		if b != "":
			exits[a + da] = {"to": b, "dir": db}
			exits[b + db] = {"to": a, "dir": da}
			blockers[b + db] = "."


func _fresh_room(id: String) -> Dictionary:
	var rows: Array = ROOMS[id]["rows"]
	var tiles := {}
	var boxes := {}
	for y in ROWS:
		var row: String = rows[y]
		for x in COLS:
			var p := Vector2i(x, y)
			var ch := row.substr(x, 1)
			if ch == "b":
				boxes[p] = true
				ch = "."
			elif ch == "@":
				ch = "."
			tiles[p] = ch
	for d in DIR_VEC:
		var g: Vector2i = GAP[d]
		tiles[g] = blockers.get(id + d, "#")
	return {"tiles": tiles, "boxes": boxes}


func _solved(id: String) -> bool:
	var r: Dictionary = rooms[id]
	var plates := 0
	for p in r["tiles"]:
		if r["tiles"][p] == "p":
			plates += 1
			if not r["boxes"].has(p):
				return false
	return plates > 0


func _is_edge(p: Vector2i) -> bool:
	return p.x == 0 or p.y == 0 or p.x == COLS - 1 or p.y == ROWS - 1


func _is_interior(p: Vector2i) -> bool:
	return p.x >= 1 and p.x <= COLS - 2 and p.y >= 1 and p.y <= ROWS - 2


func _floor(r: Dictionary, p: Vector2i) -> bool:
	var t: String = r["tiles"].get(p, "#")
	return t == "." or t == "p"


func _snapshot() -> void:
	undo_stack.append({"cur": cur, "pos": pos, "rooms": rooms.duplicate(true)})
	if undo_stack.size() > UNDO_LIMIT:
		undo_stack.pop_front()


func _start_anim(from: Vector2i) -> void:
	player_from = from
	anim_t = 0.0
	box_anim = {}


func _ease() -> float:
	return anim_t * anim_t * (3.0 - 2.0 * anim_t)


func _show(text: String) -> void:
	message = text
	message_time = 4.0


func _process(delta: float) -> void:
	if message_time > 0.0:
		message_time -= delta
	if cooldown > 0.0:
		cooldown -= delta
	if anim_t < 1.0:
		anim_t = minf(1.0, anim_t + delta / ANIM_TIME)
	if bp_open:
		_bp_input()
		queue_redraw()
		return
	if bag_open:
		_bag_input()
		queue_redraw()
		return
	if menu_open:
		for i in RECIPES.size():
			if Input.is_action_just_pressed("tool_%d" % (i + 1)):
				_craft(i)
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("cancel"):
			menu_open = false
		queue_redraw()
		return

	var dir := ""
	for d in ["N", "S", "W", "E"]:
		if Input.is_action_just_pressed(DIR_ACTION[d]):
			dir = d
			break
	if dir == "" and cooldown <= 0.0:
		for d in ["N", "S", "W", "E"]:
			if Input.is_action_pressed(DIR_ACTION[d]):
				dir = d
				break
	if dir != "":
		cooldown = STEP_DELAY
		_move(dir)
	if Input.is_action_just_pressed("inventory"):
		_bp_open()
	if Input.is_action_just_pressed("undo"):
		_undo()
	if Input.is_action_just_pressed("reset"):
		_reset_room()
	if Input.is_action_just_pressed("interact"):
		_interact()
	for i in TOOLS.size():
		if Input.is_action_just_pressed("tool_%d" % (i + 1)):
			_use_tool(TOOLS[i])
	queue_redraw()


func _move(d: String) -> void:
	facing = d
	var target: Vector2i = pos + DIR_VEC[d]
	var r: Dictionary = rooms[cur]
	var t: String = r["tiles"].get(target, "#")
	if _is_edge(target):
		if t == "x" or (t == "k" and _bag_solved()):
			_snapshot()
			pos = target
			won = true
			_show("Zone complete. Thanks for trying the first slice.")
			return
		if t == "k":
			_show("The bag door is locked. Fit your crafted tool into its slot on the bag board (B).")
			return
		var key: String = cur + d
		if exits.has(key) and (t == "." or (t == "g" and _solved(cur))):
			_snapshot()
			var e: Dictionary = exits[key]
			cur = e["to"]
			pos = ARRIVE[e["dir"]]
			anim_t = 1.0
			box_anim = {}
		return
	if r["boxes"].has(target):
		var beyond: Vector2i = target + DIR_VEC[d]
		if _is_interior(beyond) and _floor(r, beyond) and not r["boxes"].has(beyond):
			_snapshot()
			r["boxes"].erase(target)
			r["boxes"][beyond] = true
			_start_anim(pos)
			box_anim = {"from": target, "to": beyond}
			pos = target
			if _solved(cur):
				_show("Crates solved.")
		return
	if _floor(r, target):
		_snapshot()
		_start_anim(pos)
		pos = target


func _interact() -> void:
	var target: Vector2i = pos + DIR_VEC[facing]
	var t: String = rooms[cur]["tiles"].get(target, "#")
	if t == "W":
		menu_open = true
		return
	if t == "B":
		if not _solved(cur):
			_show("The bag board is locked. Solve this room's crate first.")
			return
		bag_open = true
		_show("Bag board. Pick a tool with 1-3, arrows move, F rotates, E places, X takes back, Esc closes.")
		return
	if CHEST_ITEM.has(t):
		var key := "%s:%d:%d" % [cur, target.x, target.y]
		if collected.has(key):
			_show("The chest is empty.")
			return
		if not _solved(cur):
			_show("Locked. Solve this room's crates first.")
			return
		var item: String = CHEST_ITEM[t]
		collected[key] = true
		inv[item] = int(inv.get(item, 0)) + 1
		_show("Found the %s." % ITEM_NAMES[item])
		return
	_show("Nothing to use there.")


func _tool_works(tool: String, t: String) -> bool:
	if TOOL_FOR.get(t, "") == tool:
		return true
	return tool == "saw" and aug_saw and t == "v"


func _use_tool(tool: String) -> void:
	if int(inv.get(tool, 0)) < 1:
		_show("You have not crafted the %s yet." % ITEM_NAMES[tool])
		return
	var target: Vector2i = pos + DIR_VEC[facing]
	var r: Dictionary = rooms[cur]
	var t: String = r["tiles"].get(target, "#")
	if _tool_works(tool, t):
		_snapshot()
		r["tiles"][target] = "."
		_show("The %s clears the way." % ITEM_NAMES[tool])
	else:
		_show("The %s does nothing here." % ITEM_NAMES[tool])


func _craft(i: int) -> void:
	var rec: Dictionary = RECIPES[i]
	var out: String = rec["out"]
	if rec.get("augment", false):
		if int(inv.get(out, 0)) < 1:
			_show("You need a Hand Saw before you can augment it.")
			return
		if aug_saw:
			_show("The Hand Saw is already fire-augmented.")
			return
		if int(inv.get("pyre", 0)) < 1:
			_show("You need a Pyre Crystal to augment the Hand Saw.")
			return
		inv["pyre"] = int(inv["pyre"]) - 1
		aug_saw = true
		menu_open = false
		_show("Fire-augmented the Hand Saw. It now also burns vines. Augments are permanent too.")
		return
	if int(inv.get(out, 0)) > 0:
		_show("You already crafted the %s." % ITEM_NAMES[out])
		return
	for ing in rec["ins"]:
		if int(inv.get(ing, 0)) < 1:
			_show("You need a %s for the %s." % [ITEM_NAMES[ing], ITEM_NAMES[out]])
			return
	for ing in rec["ins"]:
		inv[ing] = int(inv[ing]) - 1
	inv[out] = 1
	menu_open = false
	_show("Crafted the %s. Crafting is permanent: its parts are used up." % ITEM_NAMES[out])


# ---------- bag board (layer 5) ----------

func _bag_input() -> void:
	if Input.is_action_just_pressed("cancel"):
		bag_open = false
		return
	var mv := Vector2i.ZERO
	if Input.is_action_just_pressed("move_up"):
		mv = Vector2i(0, -1)
	elif Input.is_action_just_pressed("move_down"):
		mv = Vector2i(0, 1)
	elif Input.is_action_just_pressed("move_left"):
		mv = Vector2i(-1, 0)
	elif Input.is_action_just_pressed("move_right"):
		mv = Vector2i(1, 0)
	if mv != Vector2i.ZERO:
		bag_cursor = Vector2i(clampi(bag_cursor.x + mv.x, 0, BAG_W - 1), clampi(bag_cursor.y + mv.y, 0, BAG_H - 1))
	for i in TOOLS.size():
		if Input.is_action_just_pressed("tool_%d" % (i + 1)):
			_bag_select(TOOLS[i])
	if Input.is_action_just_pressed("rotate"):
		_bag_rotate()
	if Input.is_action_just_pressed("interact"):
		_bag_place()
	if Input.is_action_just_pressed("pickup"):
		_bag_pickup()


func _bag_select(tool: String) -> void:
	if int(inv.get(tool, 0)) < 1:
		_show("You have not crafted the %s yet." % ITEM_NAMES[tool])
		return
	bag_sel = tool
	_show("Selected the %s. F rotates, E places." % ITEM_NAMES[tool])


func _bag_rotate() -> void:
	if bag_sel == "":
		_show("Pick a tool first (1-3).")
		return
	bag_rot[bag_sel] = (int(bag_rot.get(bag_sel, 0)) + 1) % 4


func _bag_cells(tool: String, at: Vector2i) -> Array:
	return _shape_cells(BAG_SHAPE[tool], int(bag_rot.get(tool, 0)), at)


func _bag_fits(tool: String, cells: Array) -> bool:
	for c in cells:
		if c.x < 0 or c.y < 0 or c.x >= BAG_W or c.y >= BAG_H:
			return false
	for other in bag_placed.keys():
		if other == tool:
			continue
		for c in bag_placed[other]:
			if cells.has(c):
				return false
	return true


func _bag_place() -> void:
	if bag_sel == "":
		_show("Pick a tool first (1-3).")
		return
	var cells := _bag_cells(bag_sel, bag_cursor)
	if not _bag_fits(bag_sel, cells):
		_show("That spot is off the board or overlaps another piece.")
		return
	bag_placed[bag_sel] = cells
	_show("Placed. The door is %s." % ("open" if _bag_solved() else "still locked"))


func _bag_pickup() -> void:
	if bag_sel != "" and bag_placed.has(bag_sel):
		bag_placed.erase(bag_sel)
		_show("Took the %s back." % ITEM_NAMES[bag_sel])


func _same_cells(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for c in a:
		if not b.has(c):
			return false
	return true


func _bag_solved() -> bool:
	var owned := 0
	for t in TOOLS:
		if int(inv.get(t, 0)) > 0:
			owned += 1
			if not bag_placed.has(t) or not _same_cells(bag_placed[t], BAG_TARGET[t]):
				return false
	return owned > 0


# ---------- shared shape helpers ----------

func _shape_cells(shape: Array, rot: int, at: Vector2i) -> Array:
	var pts: Array = []
	for c in shape:
		pts.append(c)
	for i in rot:
		var np: Array = []
		for v in pts:
			np.append(Vector2i(-v.y, v.x))
		pts = np
	var mx := 999
	var my := 999
	for v in pts:
		mx = mini(mx, v.x)
		my = mini(my, v.y)
	var out: Array = []
	for v in pts:
		out.append(Vector2i(v.x - mx, v.y - my) + at)
	return out


# ---------- backpack ----------

func _bp_cells(item: String) -> Array:
	var l: Dictionary = bp_layout[item]
	return _shape_cells(BP_SHAPE[item], int(l["rot"]), l["origin"])


func _bp_fits(item: String, cells: Array) -> bool:
	for c in cells:
		if c.x < 0 or c.y < 0 or c.x >= BP_W or c.y >= BP_H:
			return false
	for other in bp_layout.keys():
		if other == item:
			continue
		var oc := _bp_cells(other)
		for c in cells:
			if oc.has(c):
				return false
	return true


func _bp_sync() -> void:
	# Drop items you no longer have (crafted away), then give every new item the first free spot.
	for item in bp_layout.keys():
		if int(inv.get(item, 0)) < 1:
			bp_layout.erase(item)
	for item in BP_SHAPE.keys():
		if int(inv.get(item, 0)) < 1 or bp_layout.has(item):
			continue
		var placed := false
		for y in BP_H:
			for x in BP_W:
				var o := Vector2i(x, y)
				if _bp_fits(item, _shape_cells(BP_SHAPE[item], 0, o)):
					bp_layout[item] = {"origin": o, "rot": 0}
					placed = true
					break
			if placed:
				break


func _bp_item_at(c: Vector2i) -> String:
	for item in bp_layout.keys():
		if _bp_cells(item).has(c):
			return item
	return ""


func _bp_open() -> void:
	if menu_open or bag_open:
		return
	bp_open = true
	_bp_sync()
	_show("Backpack. Arrows move the cursor or a held item. E picks up and drops, F rotates, I or Esc closes.")


func _bp_input() -> void:
	if Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("inventory"):
		bp_open = false
		bp_sel = ""
		return
	var mv := Vector2i.ZERO
	if Input.is_action_just_pressed("move_up"):
		mv = Vector2i(0, -1)
	elif Input.is_action_just_pressed("move_down"):
		mv = Vector2i(0, 1)
	elif Input.is_action_just_pressed("move_left"):
		mv = Vector2i(-1, 0)
	elif Input.is_action_just_pressed("move_right"):
		mv = Vector2i(1, 0)
	if mv != Vector2i.ZERO:
		if bp_sel != "":
			var l: Dictionary = bp_layout[bp_sel]
			var no: Vector2i = l["origin"] + mv
			if _bp_fits(bp_sel, _shape_cells(BP_SHAPE[bp_sel], int(l["rot"]), no)):
				l["origin"] = no
				bp_cursor = no
			else:
				_show("No room that way.")
		else:
			bp_cursor = Vector2i(clampi(bp_cursor.x + mv.x, 0, BP_W - 1), clampi(bp_cursor.y + mv.y, 0, BP_H - 1))
	if Input.is_action_just_pressed("interact"):
		if bp_sel == "":
			var hit := _bp_item_at(bp_cursor)
			if hit == "":
				_show("Nothing at the cursor.")
			else:
				bp_sel = hit
				bp_cursor = bp_layout[hit]["origin"]
				_show("Holding the %s. Arrows move it, F rotates, E drops it." % ITEM_NAMES[hit])
		else:
			_show("Dropped the %s." % ITEM_NAMES[bp_sel])
			bp_sel = ""
	if Input.is_action_just_pressed("rotate") and bp_sel != "":
		var l2: Dictionary = bp_layout[bp_sel]
		var nr := (int(l2["rot"]) + 1) % 4
		if _bp_fits(bp_sel, _shape_cells(BP_SHAPE[bp_sel], nr, l2["origin"])):
			l2["rot"] = nr
		else:
			_show("It does not fit turned that way.")


# ---------- undo / reset ----------

func _undo() -> void:
	if undo_stack.is_empty():
		_show("Nothing to undo.")
		return
	var s: Dictionary = undo_stack.pop_back()
	cur = s["cur"]
	pos = s["pos"]
	rooms = s["rooms"]
	won = false
	_show("Undone. Crafting, augments and collected items stay.")


func _reset_room() -> void:
	_snapshot()
	rooms[cur] = _fresh_room(cur)
	pos = ROOMS[cur]["spawn"]
	anim_t = 1.0
	box_anim = {}
	_show("Room reset. Crafted tools, augments and collected items stay.")


# ---------- drawing: 16-bit style, all shapes are original ----------

func _hash(p: Vector2i) -> int:
	return ((p.x * 73856093) ^ (p.y * 19349663)) & 0x7fffffff


func _label(font: Font, rect: Rect2, text: String, col: Color) -> void:
	draw_string(font, Vector2(rect.position.x, rect.get_center().y + 4), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, col)


func _panel(rect: Rect2) -> void:
	draw_rect(rect, HUD_BG)
	draw_rect(rect, HUD_EDGE, false, 3.0)
	draw_rect(rect.grow(-4), Color(0.3, 0.34, 0.6, 0.9), false, 1.0)


func _room_tint(id: String) -> Color:
	# each area gets its own floor colour: crate rooms sand, maze rooms greener, gatehouse violet
	match id:
		"r3", "r4", "r5", "r6":
			return Color(0.9, 1.0, 0.88)
		"r7":
			return Color(0.96, 0.9, 1.06)
	return Color(1, 1, 1)


func _floor_tile(rect: Rect2, p: Vector2i, tint: Color, shade: bool) -> void:
	var h := _hash(p)
	draw_rect(rect, (FLOOR_A if (p.x + p.y) % 2 == 0 else FLOOR_B) * tint)
	if shade:
		draw_rect(Rect2(rect.position, Vector2(TILE, 10)), Color(0, 0, 0, 0.28))
	draw_rect(Rect2(rect.position, Vector2(TILE, 2)), Color(0.9, 0.84, 0.7, 0.35))
	draw_rect(Rect2(rect.position + Vector2(0, TILE - 2), Vector2(TILE, 2)), Color(0.45, 0.38, 0.28, 0.35))
	draw_rect(rect, GROUT, false, 1.0)
	if h % 5 == 0:
		draw_rect(Rect2(rect.position + Vector2(8 + h % 26, 10 + (h >> 4) % 24), Vector2(3, 3)), SPECK)


func _wall_tile(rect: Rect2, p: Vector2i) -> void:
	draw_rect(rect, WALL_FACE)
	draw_rect(Rect2(rect.position, Vector2(TILE, 12)), WALL_TOP)
	draw_rect(Rect2(rect.position + Vector2(0, TILE - 6), Vector2(TILE, 6)), WALL_SHADE)
	var row_off := 0 if p.y % 2 == 0 else 12
	draw_line(rect.position + Vector2(0, 24), rect.position + Vector2(TILE, 24), WALL_SHADE, 2.0)
	draw_line(rect.position + Vector2(row_off + 12, 12), rect.position + Vector2(row_off + 12, 24), WALL_SHADE, 2.0)
	draw_line(rect.position + Vector2(row_off + 36, 24), rect.position + Vector2(row_off + 36, TILE), WALL_SHADE, 2.0)
	draw_rect(rect, OUTLINE, false, 1.0)


func _draw_crate(rect: Rect2, on_plate: bool) -> void:
	var r := rect.grow(-6)
	draw_rect(r, BOX_D)
	draw_rect(r.grow(-3), BOX_C)
	for i in 3:
		var y := r.position.y + 3 + (r.size.y - 6) * (i + 1) / 4.0
		draw_line(Vector2(r.position.x + 3, y), Vector2(r.end.x - 3, y), BOX_D, 2.0)
	for c in [r.position + Vector2(4, 4), Vector2(r.end.x - 4, r.position.y + 4), Vector2(r.position.x + 4, r.end.y - 4), r.end - Vector2(4, 4)]:
		draw_circle(c, 2.0, BOX_D)
	if on_plate:
		draw_rect(r.grow(2), GOOD_C, false, 2.0)


func _draw_player(c: Vector2) -> void:
	# shadow, tunic, head, hat, eyes; outlined so it reads on busy floors
	draw_circle(c + Vector2(0, 14), 10, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(c + Vector2(-10, -2), Vector2(20, 16)).grow(1), OUTLINE)
	draw_rect(Rect2(c + Vector2(-9, -1), Vector2(18, 14)), PLAYER_C)
	draw_circle(c + Vector2(0, -6), 10, OUTLINE)
	draw_circle(c + Vector2(0, -6), 9, SKIN_C)
	draw_rect(Rect2(c + Vector2(-10, -17), Vector2(20, 7)), PLAYER_HAT)
	draw_rect(Rect2(c + Vector2(-12, -11), Vector2(24, 3)), PLAYER_HAT)
	var eye := Vector2.ZERO
	if facing == "N":
		eye = Vector2(0, -4)
	elif facing == "S":
		eye = Vector2(0, 0)
	elif facing == "W":
		eye = Vector2(-3, -2)
	else:
		eye = Vector2(3, -2)
	draw_circle(c + Vector2(-3, -6) + eye, 1.6, OUTLINE)
	draw_circle(c + Vector2(3, -6) + eye, 1.6, OUTLINE)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), Color(0.07, 0.06, 0.10))
	if rooms.is_empty():
		draw_string(font, Vector2(48, 60), "Missing prototype/rooms.json", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, WARN_C)
		return
	var r: Dictionary = rooms[cur]
	var tiles: Dictionary = r["tiles"]
	# room frame
	draw_rect(Rect2(ORIGIN - Vector2(8, 8), Vector2(COLS * TILE + 16, ROWS * TILE + 16)), OUTLINE)

	for p in tiles:
		var t: String = tiles[p]
		var rect := Rect2(ORIGIN + Vector2(p) * TILE, Vector2(TILE, TILE))
		if t == "#":
			_wall_tile(rect, p)
			continue
		_floor_tile(rect, p, _room_tint(cur), tiles.get(p + Vector2i(0, -1), ".") == "#")
		match t:
			"p":
				draw_circle(rect.get_center(), 14, Color(0.2, 0.36, 0.7))
				draw_circle(rect.get_center(), 11, PLATE_C)
				draw_circle(rect.get_center(), 5, Color(0.7, 0.86, 1.0))
			"g":
				if not _solved(cur):
					draw_rect(rect, GATE_C)
					for i in 4:
						draw_line(rect.position + Vector2(8 + i * 10, 4), rect.position + Vector2(8 + i * 10, TILE - 4), OUTLINE, 2.0)
					_label(font, rect, "gate", TEXT_C)
			"k":
				if _bag_solved():
					draw_rect(rect, EXIT_C)
				else:
					draw_rect(rect, GATE_C)
					for i in 4:
						draw_line(rect.position + Vector2(8 + i * 10, 4), rect.position + Vector2(8 + i * 10, TILE - 4), OUTLINE, 2.0)
					_label(font, rect, "bag door", TEXT_C)
			"o":
				var c := rect.get_center()
				draw_circle(c + Vector2(2, 3), 19, Color(0, 0, 0, 0.3))
				draw_circle(c, 18, BOULDER_C)
				draw_circle(c + Vector2(-5, -6), 6, Color(0.78, 0.78, 0.82))
				draw_line(c + Vector2(-8, 4), c + Vector2(4, -2), OUTLINE, 2.0)
				_label(font, rect, "boulder", TEXT_C)
			"v":
				var c2 := rect.get_center()
				draw_circle(c2 + Vector2(-8, 4), 10, VINE_D)
				draw_circle(c2 + Vector2(8, -4), 10, VINE_D)
				draw_circle(c2, 11, VINE_C)
				draw_circle(c2 + Vector2(-3, -4), 4, Color(0.4, 0.78, 0.4))
				_label(font, rect, "vine", TEXT_C)
			"l":
				draw_rect(Rect2(rect.position + Vector2(4, 14), Vector2(TILE - 8, 20)), LOG_D)
				draw_rect(Rect2(rect.position + Vector2(4, 12), Vector2(TILE - 8, 18)), LOG_C)
				draw_circle(rect.position + Vector2(TILE - 8, 22), 7, Color(0.7, 0.5, 0.3))
				draw_circle(rect.position + Vector2(TILE - 8, 22), 3, LOG_D)
				_label(font, rect, "log", TEXT_C)
			"W":
				draw_rect(rect.grow(-3), Color(0, 0, 0, 0.3))
				draw_rect(Rect2(rect.position + Vector2(4, 8), Vector2(TILE - 8, TILE - 16)), BENCH_C)
				draw_rect(Rect2(rect.position + Vector2(4, 8), Vector2(TILE - 8, 4)), Color(0.7, 0.5, 0.3))
				draw_rect(Rect2(rect.position + Vector2(10, 14), Vector2(8, 8)), Color(0.6, 0.6, 0.66))
				draw_rect(Rect2(rect.position + Vector2(26, 14), Vector2(8, 8)), Color(0.9, 0.7, 0.3))
				_label(font, rect, "bench", TEXT_C)
			"B":
				draw_rect(rect.grow(-4), BOARD_C)
				draw_rect(rect.grow(-4), HUD_EDGE, false, 2.0)
				for i in 3:
					draw_rect(Rect2(rect.position + Vector2(10 + i * 11, 14), Vector2(7, 7)), Color(0.8, 0.8, 1.0, 0.7))
				_label(font, rect, "bag board", TEXT_C)
			"x":
				draw_rect(rect.grow(-6), EXIT_C)
				_label(font, rect, "exit", Color(0.2, 0.2, 0.2))
			"c", "d", "e", "h", "r", "f":
				var key := "%s:%d:%d" % [cur, p.x, p.y]
				var opened: bool = collected.has(key)
				var body: Color = Color(0.5, 0.5, 0.52) if opened else CHEST_C
				draw_rect(Rect2(rect.position + Vector2(8, 14), Vector2(TILE - 16, TILE - 20)), CHEST_D)
				draw_rect(Rect2(rect.position + Vector2(10, 16), Vector2(TILE - 20, TILE - 24)), body)
				draw_rect(Rect2(rect.position + Vector2(10, 16), Vector2(TILE - 20, 6)), body.lightened(0.25))
				draw_rect(Rect2(rect.position + Vector2(TILE / 2.0 - 3, 24), Vector2(6, 6)), HUD_EDGE)
				_draw_icon(CHEST_ITEM[t], Rect2(rect.position + Vector2(14, 16), Vector2(TILE - 28, TILE - 30)))

	# vignette: darker edges give the room a lit centre
	for i in 6:
		draw_rect(Rect2(ORIGIN + Vector2(i, i), Vector2(COLS * TILE - 2 * i, ROWS * TILE - 2 * i)), Color(0, 0, 0, 0.05), false, 1.0)

	for p in r["boxes"]:
		var draw_at := Vector2(p) * TILE
		if box_anim.size() > 0 and box_anim["to"] == p:
			draw_at = Vector2(box_anim["from"]).lerp(Vector2(box_anim["to"]), _ease()) * TILE
		_draw_crate(Rect2(ORIGIN + draw_at, Vector2(TILE, TILE)), tiles[p] == "p")

	var pf := Vector2(player_from).lerp(Vector2(pos), _ease()) * TILE
	var bob := -sin(_ease() * PI) * 3.0 if anim_t < 1.0 else 0.0
	_draw_player(ORIGIN + pf + Vector2(TILE, TILE) * 0.5 + Vector2(0, bob))

	# HUD
	var hx := 840.0
	draw_string(font, Vector2(48, 56), "Zone 1 · %s" % ROOMS[cur]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, TEXT_C)
	# backpack is always on screen; I opens it for moving items
	_panel(Rect2(hx - 16, 84, 400, 336))
	draw_string(font, Vector2(hx, 108), "Backpack · press I to organise", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT_C)
	_draw_bp_grid(Vector2(hx, 122), 40.0)
	_draw_bp_items(Vector2(hx, 122), 40.0, font, false)
	var y := 306.0
	draw_string(font, Vector2(hx, y), "Tools (face the obstacle, press key)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, TEXT_C)
	y += 26.0
	for i in TOOLS.size():
		var tool: String = TOOLS[i]
		var have := int(inv.get(tool, 0)) > 0
		var col: Color = TEXT_C if have else MUTED_C
		draw_string(font, Vector2(hx, y), "%d  %s  %s" % [i + 1, ITEM_NAMES[tool], "ready" if have else "not crafted"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
		y += 24.0
	if aug_saw:
		draw_string(font, Vector2(hx, y), "Hand Saw is fire-augmented (also burns vines)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOOD_C)
		y += 22.0
	if _solved(cur):
		draw_string(font, Vector2(hx, 446), "Crates solved", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOOD_C)
	_panel(Rect2(hx - 16, 600, 400, 92))
	draw_string(font, Vector2(hx, 628), "Move: arrows / WASD", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)
	draw_string(font, Vector2(hx, 650), "I backpack · E use · 1-3 tools", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)
	draw_string(font, Vector2(hx, 672), "Z undo · R reset room", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)

	draw_multiline_string(font, Vector2(48, 560), ROOMS[cur]["hint"], HORIZONTAL_ALIGNMENT_LEFT, 760.0, 18, -1, TEXT_C)
	if message_time > 0.0:
		draw_multiline_string(font, Vector2(48, 676), message, HORIZONTAL_ALIGNMENT_LEFT, 760.0, 18, 2, WARN_C)

	if menu_open:
		_draw_workbench(font)
	if bp_open:
		_draw_backpack(font)
	if bag_open:
		_draw_bag(font)
	if won:
		_panel(Rect2(ORIGIN + Vector2(170, 220), Vector2(430, 110)))
		draw_string(font, ORIGIN + Vector2(200, 290), "ZONE 1 COMPLETE", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, EXIT_C)


func _draw_icon(item: String, r: Rect2) -> void:
	# one hand-drawn icon per item, used on the map (chests) and in the backpack
	var c := r.get_center()
	var s := minf(r.size.x, r.size.y) * 0.5
	match item:
		"shaft":
			draw_line(c + Vector2(-s, s), c + Vector2(s, -s), Color(0.42, 0.26, 0.12), maxf(3.0, s * 0.35))
			draw_line(c + Vector2(-s * 0.6, s * 0.2), c + Vector2(-s * 0.1, -s * 0.3), Color(0.82, 0.62, 0.36), 2.0)
		"head":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s, -s * 0.4), c + Vector2(s * 0.7, -s * 0.6), c + Vector2(s, 0), c + Vector2(s * 0.7, s * 0.6), c + Vector2(-s, s * 0.4)]), Color(0.72, 0.74, 0.8))
			draw_line(c + Vector2(-s * 0.8, 0), c + Vector2(s * 0.8, 0), Color(0.46, 0.48, 0.54), 1.5)
		"rope":
			draw_arc(c, s * 0.8, 0.0, TAU * 0.85, 16, Color(0.66, 0.5, 0.26), maxf(2.5, s * 0.3))
			draw_arc(c, s * 0.42, 0.0, TAU * 0.85, 12, Color(0.86, 0.72, 0.42), maxf(2.0, s * 0.25))
		"pyre":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.7, 0), c + Vector2(0, s), c + Vector2(-s * 0.7, 0)]), Color(0.98, 0.5, 0.15))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.5), c + Vector2(s * 0.35, 0), c + Vector2(0, s * 0.5), c + Vector2(-s * 0.35, 0)]), Color(1.0, 0.93, 0.55))
		"hammer":
			draw_line(c + Vector2(-s * 0.2, s), c + Vector2(-s * 0.2, -s * 0.2), Color(0.46, 0.3, 0.15), maxf(3.0, s * 0.3))
			draw_rect(Rect2(c + Vector2(-s * 0.8, -s * 0.9), Vector2(s * 1.6, s * 0.7)), Color(0.56, 0.58, 0.64))
		"saw":
			draw_rect(Rect2(c + Vector2(-s, -s * 0.6), Vector2(s * 2.0, s * 0.8)), Color(0.74, 0.76, 0.82))
			for i in 5:
				var x := -s + i * s * 0.4
				draw_colored_polygon(PackedVector2Array([c + Vector2(x, s * 0.2), c + Vector2(x + s * 0.2, s * 0.2), c + Vector2(x + s * 0.1, s * 0.5)]), Color(0.74, 0.76, 0.82))
			draw_rect(Rect2(c + Vector2(-s * 1.1, -s * 0.9), Vector2(s * 0.5, s * 0.5)), Color(0.46, 0.3, 0.15))
		"cutter":
			draw_line(c + Vector2(-s, -s), c + Vector2(s * 0.5, s * 0.5), Color(0.82, 0.84, 0.88), 3.0)
			draw_line(c + Vector2(s, -s), c + Vector2(-s * 0.5, s * 0.5), Color(0.82, 0.84, 0.88), 3.0)
			draw_circle(c + Vector2(-s * 0.6, s * 0.65), s * 0.25, Color(0.3, 0.64, 0.32))
			draw_circle(c + Vector2(s * 0.6, s * 0.65), s * 0.25, Color(0.3, 0.64, 0.32))


func _draw_bp_grid(origin: Vector2, cell: float) -> void:
	for y in BP_H:
		for x in BP_W:
			var rr := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
			draw_rect(rr, Color(0.16, 0.14, 0.26))
			draw_rect(rr, Color(0.36, 0.34, 0.56), false, 1.0)


func _draw_bp_items(origin: Vector2, cell: float, font: Font, full: bool) -> void:
	for item in bp_layout.keys():
		var cells: Array = _bp_cells(item)
		var lo := Vector2i(999, 999)
		var hi := Vector2i(-1, -1)
		for c in cells:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		for c in cells:
			var rr := Rect2(origin + Vector2(c) * cell, Vector2(cell, cell)).grow(-3)
			draw_rect(rr, ITEM_COL[item].darkened(0.25))
		var box := Rect2(origin + Vector2(lo) * cell, Vector2(hi - lo + Vector2i(1, 1)) * cell).grow(-5)
		_draw_icon(item, box)
		var count := int(inv.get(item, 0))
		if count > 1:
			draw_string(font, box.position + Vector2(box.size.x - 22, 12), "x%d" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT_C)
		if item == bp_sel:
			draw_rect(Rect2(origin + Vector2(lo) * cell, Vector2(hi - lo + Vector2i(1, 1)) * cell).grow(-1), Color.WHITE, false, 2.0)


func _draw_workbench(font: Font) -> void:
	var box := Rect2(ORIGIN + Vector2(120, 96), Vector2(528, 330))
	_panel(box)
	var my := box.position.y + 36.0
	draw_string(font, Vector2(box.position.x + 24, my), "Workbench: pick a recipe", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT_C)
	for i in RECIPES.size():
		my += 52.0
		var rec: Dictionary = RECIPES[i]
		draw_string(font, Vector2(box.position.x + 24, my), "%d  %s" % [i + 1, rec["line"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT_C)
		draw_string(font, Vector2(box.position.x + 44, my + 20), rec["desc"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)
	draw_string(font, Vector2(box.position.x + 24, box.end.y - 42), "Crafting is permanent. Every path still reaches the exit.", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)
	draw_string(font, Vector2(box.position.x + 24, box.end.y - 20), "E or Esc to close", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)


func _draw_bag(font: Font) -> void:
	var panel := Rect2(ORIGIN + Vector2(60, 36), Vector2(648, 360))
	_panel(panel)
	draw_string(font, panel.position + Vector2(20, 34), "Bag board: fit each crafted tool into its slot", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT_C)
	var bo := panel.position + Vector2(60, 70)
	for y in BAG_H:
		for x in BAG_W:
			var rr := Rect2(bo + Vector2(x, y) * 48.0, Vector2(48, 48))
			draw_rect(rr, Color(0.16, 0.14, 0.26))
			draw_rect(rr, Color(0.36, 0.34, 0.56), false, 1.0)
	for tool in TOOLS:
		for c in BAG_TARGET[tool]:
			draw_rect(Rect2(bo + Vector2(c) * 48.0, Vector2(48, 48)).grow(-8), Color(TOOL_COL[tool], 0.5), false, 2.0)
	for tool in bag_placed:
		var col: Color = TOOL_COL[tool]
		for c in bag_placed[tool]:
			draw_rect(Rect2(bo + Vector2(c) * 48.0, Vector2(48, 48)).grow(-4), col)
		var first: Vector2i = bag_placed[tool][0]
		draw_string(font, bo + Vector2(first) * 48.0 + Vector2(6, 28), ITEM_NAMES[tool], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT_C)
	if bag_sel != "":
		var prev := _bag_cells(bag_sel, bag_cursor)
		var ok := _bag_fits(bag_sel, prev)
		for c in prev:
			if c.x >= 0 and c.y >= 0 and c.x < BAG_W and c.y < BAG_H:
				draw_rect(Rect2(bo + Vector2(c) * 48.0, Vector2(48, 48)).grow(-4), Color(0.5, 0.9, 0.5, 0.45) if ok else Color(0.9, 0.3, 0.3, 0.45))
	draw_rect(Rect2(bo + Vector2(bag_cursor) * 48.0, Vector2(48, 48)), Color.WHITE, false, 2.0)
	var status := "Selected: %s, rotated %d quarter turns" % [ITEM_NAMES[bag_sel], int(bag_rot.get(bag_sel, 0))] if bag_sel != "" else "Pick a tool with 1-3"
	draw_string(font, panel.position + Vector2(20, 300), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT_C)
	draw_string(font, panel.position + Vector2(20, 324), "Door: %s" % ("open" if _bag_solved() else "locked"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOOD_C if _bag_solved() else MUTED_C)
	draw_string(font, panel.position + Vector2(20, 348), "Arrows move · 1-3 pick · F rotate · E place · X take back · Esc close", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED_C)


func _draw_backpack(font: Font) -> void:
	var panel := Rect2(ORIGIN + Vector2(120, 40), Vector2(528, 470))
	_panel(panel)
	draw_string(font, panel.position + Vector2(20, 34), "Backpack", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TEXT_C)
	var bo := panel.position + Vector2(40, 60)
	for y in BP_H:
		for x in BP_W:
			var rr := Rect2(bo + Vector2(x, y) * 56.0, Vector2(56, 56))
			draw_rect(rr, Color(0.16, 0.14, 0.26))
			draw_rect(rr, Color(0.36, 0.34, 0.56), false, 1.0)
	_draw_bp_items(bo, 56.0, font, true)
	draw_rect(Rect2(bo + Vector2(bp_cursor) * 56.0, Vector2(56, 56)), Color.WHITE, false, 2.0)

	var py := panel.position.y + 60.0 + BP_H * 56.0 + 24.0
	var focus := bp_sel
	if focus == "":
		focus = _bp_item_at(bp_cursor)
	if focus != "":
		draw_string(font, Vector2(panel.position.x + 20, py), ITEM_NAMES[focus], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TEXT_C)
		draw_string(font, Vector2(panel.position.x + 20, py + 26), ITEM_DESC[focus], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)
	else:
		draw_string(font, Vector2(panel.position.x + 20, py), "Empty cell", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED_C)
	draw_string(font, Vector2(panel.position.x + 20, py + 70), "Items held: %d" % bp_layout.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED_C)
	draw_string(font, Vector2(panel.position.x + 20, panel.end.y - 20), "Arrows move · E pick up / drop · F rotate · I or Esc close", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED_C)
