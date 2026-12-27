extends Node2D
## Two zones: the first (crate rooms, maze rooms and a bag gatehouse) leads into the second, the Waterworks.
## Layer 1: crate puzzles. Layer 2: chests unlock items. Layer 3: tools clear obstacles.
## Layer 4: permanent workbench crafting and one elemental augment (Pyre Crystal on the Hand Saw).
## Layer 5: a bag board. Fit your crafted tool into its slot to open the final door.
## Room layouts come from prototype/rooms.json (built and verified by prototype/tools/build_rooms.py).

const TILE := 48  # 3x the 16px art: whole-pixel scale, the same for every room, so the hero keeps its size
const ORIGIN := Vector2(0, 0)
const COLS := 21  # the largest room; each room's own size is in ROOMS[id]["w"] and ["h"]
const ROWS := 12
const STEP_DELAY := 0.12
const UNDO_LIMIT := 400
const BAG_W := 6
const BAG_H := 3
# The backpack grid. One setting: change these two numbers to resize the bag.
const BP_W := 10
const BP_H := 10

const DIR_VEC := {"N": Vector2i(0, -1), "S": Vector2i(0, 1), "W": Vector2i(-1, 0), "E": Vector2i(1, 0)}
const DIR_ACTION := {"N": "move_up", "S": "move_down", "W": "move_left", "E": "move_right"}
# Second door (layer 5b): a sealed cell in the Gatehouse, opened by the bag arrangement (see _gate2_pattern).
# It is set in code, not in rooms.json, so the generated layout stays as build_rooms.py writes it.
const DOOR2_CELL := {"r7": Vector2i(11, 9)}

# Each link: room A, A's side, room B, B's side, and the blocker on A's side of the gap.
# "g" gate (opens when the room's crates are solved), "o" boulder (Heavy Hammer),
# "l" log (Hand Saw), "v" vine (Precision Cutter or fire-augmented Hand Saw),
# "k" bag door (opens when the bag board is solved), "." open.
var LINKS := [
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
	["r7", "E", "r15", "W", "k"],  # the bag door leads on to zone 2, the Waterworks
	["r5", "S", "r8", "N", "."],  # side area: the Log Gap (a two-cell log across a pit gap)
	["r4", "W", "r9", "E", "."],  # side area: the Metal Cache (metal crate on a side plate opens its gate)
	["r3", "N", "r11", "N", ".", [2, 0], [2, 0]],  # the Oil Arch: a second doorway on the Workshop's north side
	["r11", "E", "r7", "W", "g", [20, 5], [0, 2]],  # the plate opens the Oil Arch's east door into the Gatehouse
	["r3", "N", "r12", "S", ".", [19, 0]],  # the Glue Gap: a second north doorway, into the deep-gap chamber
	["r12", "N", "r7", "N", ".", [10, 0], [18, 0]],  # the Glue Gap leads on to the Gatehouse's north side
	["r12", "W", "r13", "E", "."],  # the Glue Cellar: a side chest past two deep cells
	["r13", "S", "r14", "N", "."],  # the Gust Island: the Glue Cellar's pocket leads south to a gust puzzle
	["r0", "W", "r10", "E", "."],  # side area: Pit Pull (the Magnet Glove drops a metal crate into a pit)
	["r15", "E", "r16", "W", "g"],
	["r16", "E", "r17", "W", "g"],
	["r17", "N", "r18", "S", "o"],  # three ways on, one for each bag-board tool, so every player has at least one
	["r17", "E", "r19", "W", "v"],
	["r17", "S", "r20", "N", "l"],
	["r18", "E", "r21", "N", "g"],
	["r19", "E", "r21", "W", "g"],
	["r20", "E", "r21", "S", "g"],
	["r21", "E", "", "", "x"],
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
	"lodestone": "Lodestone",
	"magnet": "Magnet Glove",
	"repulsor": "Repulsor Badge",
	"tether": "Tether Hook",
	"ladder": "Rope Ladder",
	"resin": "Resin",
	"oil": "Oil Dispenser",
	"glue": "Glue Pot",
	"gale": "Gale Rune",
	"handle": "Valve Handle",
}
const TOOLS := ["hammer", "saw", "cutter"]
# Every tool with a use key (1-7), in key order. TOOLS stays the bag board's three slots.
const USE_TOOLS := ["hammer", "saw", "cutter", "tether", "ladder", "magnet", "repulsor", "oil", "glue", "gale"]
# the Oil Dispenser has this many charges in each room; a reset refills them
const OIL_CHARGES := 2
const TOOL_FOR := {"o": "hammer", "l": "saw", "v": "cutter"}
# The recipe list lives in prototype/recipes.json (read by _load_recipes). Fields: out, ins, desc, line, and
# optional: augment (the out item must already be held and keeps its place; ins are used up), via (an item that must be held
# for the craft but is not used up, the anvil).
var RECIPES: Array = _load_recipes()


static func _load_recipes() -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/recipes.json"))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("recipes"):
		push_error("recipes.json could not be read")
		return []
	return parsed["recipes"]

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
	"rope": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],
	"pyre": [Vector2i(0, 0)],
	"hammer": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)],
	"saw": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"cutter": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
	"lodestone": [Vector2i(0, 0), Vector2i(1, 0)],
	"magnet": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],
	"repulsor": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)],
	"tether": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)],
	"ladder": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],
	"resin": [Vector2i(0, 0)],
	"oil": [Vector2i(0, 0), Vector2i(0, 1)],
	"glue": [Vector2i(0, 0), Vector2i(1, 0)],
	"handle": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
}
const ITEM_DESC := {
	"shaft": "Wooden shaft. Used in the Heavy Hammer and Hand Saw.",
	"head": "Hardened steel head. Used in the Heavy Hammer and Precision Cutter.",
	"rope": "Coiled rope. Used in the Hand Saw and Precision Cutter.",
	"pyre": "Pyre Crystal. A fire element. Put it next to the Hand Saw in the bag to fire-power the saw.",
	"hammer": "Heavy Hammer. Breaks boulders.",
	"saw": "Hand Saw. Cuts logs.",
	"cutter": "Precision Cutter. Snips vines.",
	"lodestone": "Lodestone. A magnetic part. Used in the Magnet Glove or the Repulsor Badge.",
	"tether": "Tether Hook. Hooks a log or vine clear of a gap.",
	"ladder": "Rope Ladder. Climbs over a boulder or a log.",
	"magnet": "Magnet Glove. Pulls a crate toward you.",
	"repulsor": "Repulsor Badge. Pushes a crate away from you.",
	"resin": "Resin. A sticky amber part. The workbench makes it into an Oil Dispenser.",
	"oil": "Oil Dispenser. Oils the floor in front of you: crates slide across it like ice. Two charges per room.",
	"handle": "Valve Handle. Turns a spindle that has lost its wheel.",
}
# Each item belongs to one kind; the kind sets the colour behind its cells (part, tool or element).
const ITEM_KIND := {
	"shaft": "part", "head": "part", "rope": "part", "lodestone": "part",
	"pyre": "element",
	"hammer": "tool", "saw": "tool", "cutter": "tool", "tether": "tool", "ladder": "tool", "magnet": "tool", "repulsor": "tool",
	"oil": "tool", "glue": "tool", "gale": "tool", "resin": "part", "handle": "part",
}
# backgrounds chosen to contrast with the icons: wood on pale grey-green, steel on dark plum, crystal on teal
const KIND_COL := {"part": Color(0.46, 0.42, 0.38), "tool": Color(0.24, 0.20, 0.30), "element": Color(0.22, 0.46, 0.50)}
const ITEM_COL := {
	"shaft": Color(0.62, 0.42, 0.22),
	"head": Color(0.66, 0.68, 0.74),
	"rope": Color(0.84, 0.72, 0.42),
	"pyre": Color(0.96, 0.46, 0.2),
	"hammer": Color(0.5, 0.52, 0.58),
	"saw": Color(0.56, 0.36, 0.18),
	"cutter": Color(0.3, 0.64, 0.32),
	"lodestone": Color(0.42, 0.44, 0.52),
	"tether": Color(0.80, 0.66, 0.36),
	"ladder": Color(0.70, 0.56, 0.30),
	"magnet": Color(0.36, 0.40, 0.70),
	"repulsor": Color(0.62, 0.36, 0.66),
	"resin": Color(0.84, 0.56, 0.2),
	"oil": Color(0.2, 0.44, 0.48),
	"glue": Color(0.7, 0.5, 0.3),
	"gale": Color(0.5, 0.72, 0.8),
	"handle": Color(0.79, 0.56, 0.2),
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
const HUD_BG := Color(0.10, 0.12, 0.30, 1.0)
const HUD_EDGE := Color(0.92, 0.92, 1.0)
const TEXT_C := Color(0.97, 0.96, 0.92)
const MUTED_C := Color(0.66, 0.66, 0.74)
const GOOD_C := Color(0.56, 0.94, 0.56)
const WARN_C := Color(1.0, 0.86, 0.45)
const TOOL_COL := {"hammer": Color(0.5, 0.52, 0.58), "saw": Color(0.56, 0.36, 0.18), "cutter": Color(0.3, 0.64, 0.32)}

var rooms := {}
var exits := {}
var extra_doors := {}  # room id -> the doorway cells that are not the middle of a side
var blockers := {}
var cur := "r0"
var pos := Vector2i(2, 4)
var facing := "E"
var inv := {}
var collected := {}
var panels := {}
var panel_open := false
var panel_cursor := 0
var panel_room := ""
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
var bp_combine := ""  # the first item picked for a combine in the backpack; the next item picked completes it
# mouse drag in the full backpack: the item held, its origin before the drag, the grabbed cell offset, and the cell under the mouse
var drag_item := ""
var drag_from := Vector2i.ZERO
var drag_grab := Vector2i.ZERO
var drag_target := Vector2i.ZERO
var bp_layout := {}
var floor_items := {}  # room id -> {Vector2i: item id}; dropped items wait here until walked over
var gate2_open := false  # latched once the bag holds a shaft and a rope touching
var won := false
var home := ""  # the home screen page that is open (game/home_screen.gd), "" while playing
var home_cursor := 0
var home_note := ""  # why Continue did not work
var hero := ""  # the chosen hero, saved with the game; an entry of "heroes" in art/assets.json
var heroes := {}
var hero_tex := {}  # hero id -> sprite sheet
var _default_hero := ""
var _fresh_state := {}  # a new game's save fields, taken once at the start
var message := ""
var message_time := 0.0
var cooldown := 0.0
var anim_t := 1.0
var player_from := Vector2i(2, 4)
var box_anim := {}
var buffered_dir := ""  # one turn pressed during a step, applied when the step ends
var tool_sel := 0  # the quick slot the bumpers have selected; the right trigger uses its tool
# Quick slots: the number keys 1-0 (and the bumpers and right trigger) use the tool the player put in each slot.
# Starts with the tools in their old order; the backpack changes it. A slot can be empty ("").
const QUICK_SLOTS := 10
const DEFAULT_QUICK := ["hammer", "saw", "cutter", "tether", "ladder", "magnet", "repulsor", "oil", "glue", "gale"]
var quick: Array = DEFAULT_QUICK.duplicate()
# Hints setting: on for now, so the picture of the tool that works on an obstacle shows beside it.
# Turn it off to leave the player to work out which tool helps. Never a key number.
var show_hints := true
var menu_cursor := 0  # the workbench row the cursor is on
var craft_confirm := -1  # a craft that uses up a shared part waits for a second press
var last_device := "key"  # "key" or "pad": decides whether prompts show keycaps or controller buttons
var pause_open := false
var pause_cursor := 0
var pause_view := false  # the Controls list inside the pause menu
var fx := []  # short feedback effects (see game/effects.gd)
var bump_t := 1.0  # 0 to 1 over a blocked step; the hero leans toward the blocked cell and springs back
var bump_dir := Vector2.ZERO
var water_t := 1.0  # 0 to 1 while the water moves after a wheel is turned
var wheel_at := Vector2i(-1, -1)  # the wheel that was turned last
var zone_title_time := 0.0  # the zone's name, shown on the first step into it
const ZONE_NAMES := {2: "The Waterworks"}
var solved_seen := {}  # room id -> was it solved last frame, so a solve shows once
var banner_time := 0.0  # room name banner: counts down from 3 seconds after you enter a room
var banner_room := ""
var hover_cell := Vector2i(-1, -1)  # room cell under the mouse, for the tooltip (-1 when off the room)
var hover_bp := ""  # item under the mouse in the full backpack
const ANIM_TIME := 0.12
const Layout := preload("res://prototype/game/layout.gd")
const Surface := preload("res://prototype/game/surface.gd")
var _layout: RefCounted = null
var _layout_for := Vector2.ZERO


func _ready() -> void:
	if get_viewport() == get_window():
		get_window().title = HomeScreen.TITLE
		get_window().size_changed.connect(_fit_window)
		_fit_window()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_load_art()
	_load_rooms()
	_check_layouts()
	_setup_actions()
	_build_links()
	for id in ROOMS:
		rooms[id] = _fresh_room(id)
	pos = ROOMS[cur]["spawn"]
	_fresh_state = SaveGame.capture(self)
	if SaveGame.prompt_on_start:
		HomeScreen.open(self)
	queue_redraw()


# The game draws at the window's own size, laid out by game/layout.gd. A window smaller than 1280x720 keeps the
# 1280x720 layout and is scaled down as a whole.
func _fit_window() -> void:
	var w := get_window()
	var small: bool = w.size.x < Layout.BASE.x or w.size.y < Layout.BASE.y
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if small else Window.CONTENT_SCALE_MODE_DISABLED
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	w.content_scale_size = Vector2i(Layout.BASE) if small else Vector2i.ZERO
	queue_redraw()


# The layout for the screen being drawn on, worked out again when its size changes.
func layout() -> RefCounted:
	var now: Vector2 = get_viewport_rect().size if is_inside_tree() else Layout.BASE
	if _layout == null or _layout_for != now:
		_layout = Layout.of(now)
		_layout_for = now
	return _layout


# Screen position of the current room's top left corner.
func _room_origin() -> Vector2:
	return layout().room_origin(_cols(), _rows())


func _load_rooms() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("prototype/rooms.json could not be read")
		return
	# side areas (hand-made, not from build_rooms.py) live in side_rooms.json and are linked in LINKS
	# zone 2 (written by build_rooms.py) has its own file
	for path in ["res://prototype/side_rooms.json", "res://prototype/zone2_rooms.json"]:
		var more = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(more) == TYPE_DICTIONARY:
			data.merge(more, true)
	for id in data:
		var d: Dictionary = data[id]
		var s: Array = d["spawn"]
		ROOMS[id] = {
			"w": (d["rows"][0] as String).length(),
			"h": (d["rows"] as Array).size(),
			"name": d["name"],
			"spawn": Vector2i(int(s[0]), int(s[1])),
			"hint": d["hint"],
			"rows": d["rows"],
			"chest": d["chest"],
			"pieces": d.get("pieces", []),
			"glue": int(d.get("glue", 0)),
			"gale": int(d.get("gale", 0)),
			"zone": int(d.get("zone", 1)),
		}


# A room's size comes from its own rows, so rooms can differ (up to COLS by ROWS).
# Rooms made by tests may carry only their rows, so the size falls back to the rows themselves.
func _room_size(id: String) -> Vector2i:
	var r: Dictionary = ROOMS[id]
	if r.has("w") and r.has("h"):
		return Vector2i(int(r["w"]), int(r["h"]))
	var rows: Array = r["rows"]
	return Vector2i((rows[0] as String).length(), rows.size())


func _cols(id: String = "") -> int:
	return _room_size(id if id != "" else cur).x


func _rows(id: String = "") -> int:
	return _room_size(id if id != "" else cur).y


func _check_layouts() -> void:
	for id in ROOMS:
		var rows: Array = ROOMS[id]["rows"]
		if rows.size() > ROWS or rows.size() < 3:
			push_error("%s has %d rows, expected 3 to %d" % [id, rows.size(), ROWS])
		for row in rows:
			if (row as String).length() != int(ROOMS[id]["w"]) or int(ROOMS[id]["w"]) > COLS:
				push_error("%s has a row of length %d, which does not match its width %d: %s" % [id, (row as String).length(), int(ROOMS[id]["w"]), row])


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
		"tool_5": [KEY_5],
		"tool_6": [KEY_6],
		"tool_7": [KEY_7],
		"tool_8": [KEY_8],
		"tool_9": [KEY_9],
		"tool_10": [KEY_0],
		"rotate": [KEY_F],
		"flip": [KEY_G],
		"pickup": [KEY_X],
		"inventory": [KEY_I],
		"inspect": [KEY_C],
		"quick_assign": [],  # a controller's Back button, inside the backpack
		"combine": [KEY_T],  # inside the backpack: pick one item, then a second, to combine them
		"save_game": [KEY_F5],
		"load_game": [KEY_F9],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in bindings[action]:
			var ev := InputEventKey.new()
			ev.keycode = key
			InputMap.action_add_event(action, ev)
	Controls.add_bindings()


# The middle cell of a side, by the room's own size: (7, 0) on the north side of a 16 by 9 room, (10, 0) at 21 by 12.
func _gap(id: String, side: String) -> Vector2i:
	var s := _room_size(id)
	match side:
		"N": return Vector2i((s.x - 1) / 2, 0)
		"S": return Vector2i((s.x - 1) / 2, s.y - 1)
		"W": return Vector2i(0, (s.y - 1) / 2)
		_: return Vector2i(s.x - 1, (s.y - 1) / 2)


# A doorway is a cell on a room's edge. The middle of each side is the default one (its key is room + side);
# any other cell on a side has its own key, room + side + "@x,y", so one side can hold several doorways.
func _door_key(room: String, side: String, cell: Vector2i) -> String:
	if cell == _gap(room, side):
		return room + side
	return "%s%s@%d,%d" % [room, side, cell.x, cell.y]


func _build_links() -> void:
	for link in LINKS:
		var a: String = link[0]
		var da: String = link[1]
		var b: String = link[2]
		var db: String = link[3]
		var ca: Vector2i = _gap(a, da) if link.size() < 6 else Vector2i(int(link[5][0]), int(link[5][1]))
		var cb: Vector2i = (_gap(b, db) if b != "" else Vector2i.ZERO) if link.size() < 7 else Vector2i(int(link[6][0]), int(link[6][1]))
		var ka := _door_key(a, da, ca)
		blockers[ka] = link[4]
		if ca != _gap(a, da):
			extra_doors[a] = extra_doors.get(a, []) + [ca]
		if b != "":
			var kb := _door_key(b, db, cb)
			exits[ka] = {"to": b, "dir": db, "arrive": cb - DIR_VEC[db]}
			exits[kb] = {"to": a, "dir": da, "arrive": ca - DIR_VEC[da]}
			blockers[kb] = "."
			if cb != _gap(b, db):
				extra_doors[b] = extra_doors.get(b, []) + [cb]


# true when cell c lies on the edge that faces side d
func _is_side_cell(id: String, c: Vector2i, d: String) -> bool:
	match d:
		"N": return c.y == 0
		"S": return c.y == _rows(id) - 1
		"W": return c.x == 0
		_: return c.x == _cols(id) - 1


func _fresh_room(id: String) -> Dictionary:
	var rows: Array = ROOMS[id]["rows"]
	var tiles := {}
	var boxes := {}
	for y in _rows(id):
		var row: String = rows[y]
		for x in _cols(id):
			var p := Vector2i(x, y)
			var ch := row.substr(x, 1)
			if ch == "b":
				boxes[p] = true
				ch = "."
			elif ch == "a":
				boxes[p] = true  # a low arch with a crate on it: the crate passes under, the player never stands here
			elif ch == "m":
				boxes[p] = "metal"
				ch = "."
			elif ch == "@":
				ch = "."
			tiles[p] = ch
	for d in DIR_VEC:
		var g := _gap(id, d)
		tiles[g] = blockers.get(_door_key(id, d, g), "#")
	for cell in extra_doors.get(id, []):
		var side := ""
		for d in DIR_VEC:
			if _is_side_cell(id, cell, d):
				side = d
		tiles[cell] = blockers.get(_door_key(id, side, cell), "#")
	if DOOR2_CELL.has(id) and not gate2_open:
		tiles[DOOR2_CELL[id]] = "d"
	var pieces: Array = []
	for pc in ROOMS[id]["pieces"]:
		pieces.append({"a": Vector2i(int(pc[0]), int(pc[1])), "o": pc[2]})
	return {"tiles": tiles, "boxes": boxes, "pieces": pieces, "oil_left": OIL_CHARGES,
		"fused": [], "glue_left": int(ROOMS[id].get("glue", 0)), "gale_left": int(ROOMS[id].get("gale", 0))}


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
	return p.x == 0 or p.y == 0 or p.x == _cols() - 1 or p.y == _rows() - 1


func _is_interior(p: Vector2i) -> bool:
	return p.x >= 1 and p.x <= _cols() - 2 and p.y >= 1 and p.y <= _rows() - 2


func _floor(r: Dictionary, p: Vector2i) -> bool:
	var t: String = r["tiles"].get(p, "#")
	# an inner gate ('g') is floor once its room is solved
	return _plain(t) or t == "p" or t == "i" or t == "s" or t == "u" or (t == "g" and _solved(cur))


# ---------- water (zone 2) ----------
# "w" is a flooded channel, "u" a dry one, and "~" a pool that never drains. A wheel ("V") swaps every "w" and "u" of the
# room, so the letters always say how the water stands now. A crate in water floats: it cannot be pushed, and the
# player can stand on it. tools/room_solver.mjs follows the same rules.

func _wet(t: String) -> bool:
	return t == "w" or t == "~"


# Where the player can stand: open floor, or a crate that floats in water.
func _can_stand(r: Dictionary, p: Vector2i) -> bool:
	return r["boxes"].has(p) if _wet(r["tiles"].get(p, "#")) else _floor(r, p) and not r["boxes"].has(p)


func _turn_wheel(at: Vector2i) -> void:
	var r: Dictionary = rooms[cur]
	if r["tiles"].get(pos, "") in ["w", "u"]:
		_show("The channel is no place to stand while the water moves. Step out of it first.")
		return
	_snapshot()
	for p in r["tiles"]:
		var t: String = r["tiles"][p]
		if t == "w" or t == "u":
			r["tiles"][p] = "u" if t == "w" else "w"
	water_t = 0.0
	wheel_at = at
	_show("The water moves. Dry channels fill and full ones drain.")


# Plain floor: "." and a bridged gap "j" (a fused crate wedged across a deep gap, walkable like floor).
func _plain(t: String) -> bool:
	return t == "." or t == "j"


func _beam_lit(r: Dictionary) -> bool:
	# lasers are switched off while a crate sits on a switch
	for p in r["boxes"]:
		if r["tiles"].get(p, "#") == "s":
			return false
	return true


func _beam_cells(r: Dictionary) -> Dictionary:
	# a laser 'z' sits on one wall side and fires away from it until a solid tile stops the beam
	var cells := {}
	for e in r["tiles"]:
		if r["tiles"][e] != "z":
			continue
		var sides := []
		for d in DIR_VEC:
			var n: Vector2i = e + DIR_VEC[d]
			if not _is_interior(n) or r["tiles"].get(n, "#") == "#":
				sides.append(d)
		if sides.size() != 1:
			continue
		var step: Vector2i = -DIR_VEC[sides[0]]
		var c: Vector2i = e + step
		while _is_interior(c) and (_floor(r, c) or r["tiles"].get(c, "#") in ["h", "L", "T", "w", "~"]):
			cells[c] = true
			c += step
	return cells


func _slide_end(r: Dictionary, start: Vector2i, step: Vector2i) -> Vector2i:
	# ice keeps a pushed crate moving until the next cell is blocked
	var dest := start
	while r["tiles"].get(dest, "#") == "i":
		var nxt := dest + step
		if not _is_interior(nxt) or not (_floor(r, nxt) or _wet(r["tiles"].get(nxt, "#"))) or r["boxes"].has(nxt) or _has_floor_item(cur, nxt):
			break
		dest = nxt
	return dest


# ---------- two-cell log pieces (mirrors push_piece in tools/crate_solver.py) ----------
# A piece is a tile 'T' on each of its two cells plus an entry in r["pieces"]: anchor "a" and orientation "o".


func _piece_cells(pc: Dictionary) -> Array:
	var a: Vector2i = pc["a"]
	return [a, a + (Vector2i(1, 0) if pc["o"] == "H" else Vector2i(0, 1))]


func _piece_index(r: Dictionary, cell: Vector2i) -> int:
	for i in r["pieces"].size():
		if _piece_cells(r["pieces"][i]).has(cell):
			return i
	return -1


# A crate on the piece's cell pushes it one step. Returns "roll", "fall", or "" when blocked.
# With apply false it only checks; with apply true it changes the room (the caller takes the snapshot first).
func _push_piece(r: Dictionary, cell: Vector2i, step: Vector2i, apply: bool) -> String:
	var i := _piece_index(r, cell)
	if i < 0:
		return ""
	var pc: Dictionary = r["pieces"][i]
	var old := _piece_cells(pc)
	var fresh: Array = []
	var pits := 0
	for c in old:
		var nc: Vector2i = c + step
		if old.has(nc) or fresh.has(nc):
			continue  # the piece's own cell
		fresh.append(nc)
		if not _is_interior(nc) or r["boxes"].has(nc) or _has_floor_item(cur, nc):
			return ""
		var t: String = r["tiles"].get(nc, "#")
		if t == "h":
			pits += 1
		elif t != ".":
			return ""
	var fall := pits == 2 and fresh.size() == 2
	if pits > 0 and not fall:
		return ""  # one pit is not enough: the piece is blocked by it
	if not apply:
		return "fall" if fall else "roll"
	for c in old:
		r["tiles"][c] = "."
	if fall:
		for c in fresh:
			r["tiles"][c] = "."
		r["pieces"].remove_at(i)
		return "fall"
	# every cell the piece now covers is a log cell, including the one it still shares with its old place
	for c in old:
		r["tiles"][c + step] = "T"
	pc["a"] = pc["a"] + step
	return "roll"


# ---------- fused crates (Glue Pot): two crates that move as one piece ----------
# A fused crate is two boxes cells ("fused") plus an entry in r["fused"]: anchor "a" and orientation "o".


# The kind of a box: "metal", "fused", or "" for a plain wood crate (wood crates hold true, which is not a String).
func _box_kind(r: Dictionary, cell: Vector2i) -> String:
	var v: Variant = r["boxes"].get(cell, false)
	return v if v is String else ""


func _fused_cells(f: Dictionary) -> Array:
	var a: Vector2i = f["a"]
	return [a, a + (Vector2i(1, 0) if f["o"] == "H" else Vector2i(0, 1))]


func _fused_index(r: Dictionary, cell: Vector2i) -> int:
	for i in r["fused"].size():
		if _fused_cells(r["fused"][i]).has(cell):
			return i
	return -1


# The fused crate under `cell` is pushed one step in `step`. Returns "move", "fill", "bridge" or "" when blocked.
# It moves as one piece: a cell that cannot move blocks the whole crate. A cell over a pit or a deep gap keeps it
# up; when both cells would be over pits the crate fills them, and when both are over deep gaps it wedges into a
# bridge. On ice it keeps sliding as one piece. With apply false it only checks.
func _push_fused(r: Dictionary, cell: Vector2i, step: Vector2i, apply: bool) -> String:
	var i := _fused_index(r, cell)
	if i < 0:
		return ""
	var f: Dictionary = r["fused"][i]
	var old := _fused_cells(f)
	if old.has(pos):
		return ""  # nobody pushes the raft they stand on
	var moved: Array = []
	for c in old:
		moved.append(c + step)
	if not _fused_free(r, moved, old):
		return ""
	while _all_ice(r, moved):
		var nxt: Array = []
		for c in moved:
			nxt.append(c + step)
		if not _fused_free(r, nxt, old):
			break
		moved = nxt
	var drop := true
	var deep := false
	for c in moved:
		var t: String = r["tiles"].get(c, "#")
		if t != "h" and t != "D":
			drop = false
		if t == "D":
			deep = true
	var kind := "move"
	if drop:
		kind = "bridge" if deep else "fill"
	if not apply:
		return kind
	for c in old:
		r["boxes"].erase(c)
	if drop:
		for c in moved:
			var was: String = r["tiles"].get(c, "")
			if was == "h":
				r["tiles"][c] = "."  # a pit filled
			elif was == "D":
				r["tiles"][c] = "j"  # a deep gap wedged over: a bridged gap
		r["fused"].remove_at(i)
	else:
		for c in moved:
			r["boxes"][c] = "fused"
		var lo: Vector2i = moved[0] if (moved[0].y * _cols() + moved[0].x) < (moved[1].y * _cols() + moved[1].x) else moved[1]
		f["a"] = lo
	return kind


# Every new cell of a fused crate must be open floor (or a pit or deep gap, which it can cover) and free.
func _fused_free(r: Dictionary, cells: Array, old: Array) -> bool:
	for c in cells:
		if old.has(c):
			continue
		if not _is_interior(c) or r["boxes"].has(c) or _has_floor_item(cur, c):
			return false
		var t: String = r["tiles"].get(c, "#")
		if not [".", "j", "p", "i", "s", "h", "D", "a", "w", "u", "~"].has(t):
			return false
		if _beam_lit(r) and _beam_cells(r).has(c):
			return false
	return true


func _all_ice(r: Dictionary, cells: Array) -> bool:
	for c in cells:
		if r["tiles"].get(c, "") != "i":
			return false
	return true


func _snapshot() -> void:
	undo_stack.append({"cur": cur, "pos": pos, "rooms": rooms.duplicate(true)})
	if undo_stack.size() > UNDO_LIMIT:
		undo_stack.pop_front()


func _start_anim(from: Vector2i) -> void:
	player_from = from
	anim_t = 0.0
	box_anim = {}


# Linear, not smoothstep: a held walk keeps one speed, so steps join without a stop at every cell.
func _ease() -> float:
	return anim_t


func _show(text: String) -> void:
	message = text
	message_time = 4.0


func _process(delta: float) -> void:
	Effects.update(self, delta)
	bump_t = minf(1.0, bump_t + delta / 0.16)
	water_t = minf(1.0, water_t + delta / 0.5)
	if not solved_seen.has(cur):
		solved_seen[cur] = _solved(cur)  # entering a room does not count as solving it
	elif _solved(cur) and not solved_seen[cur]:
		Effects.spawn(self, "sparkle", _cell_centre(_room_centre(cur)))
		solved_seen[cur] = true
	elif not _solved(cur):
		solved_seen[cur] = false
	if home != "":
		HomeScreen.update(self)
		queue_redraw()
		return
	if pause_open:
		_pause_input()
		queue_redraw()
		return
	_bp_sync()
	zone_title_time = maxf(0.0, zone_title_time - delta)
	if cur != banner_room:
		if ROOMS.has(banner_room) and _zone_of(banner_room) != _zone_of(cur) and ZONE_NAMES.has(_zone_of(cur)):
			zone_title_time = 3.5
		banner_room = cur
		banner_time = 3.0
	banner_time = maxf(0.0, banner_time - delta)
	hover_cell = _room_cell_at(get_viewport().get_mouse_position())
	if not bp_open:
		hover_bp = ""
	_check_gate2()
	if message_time > 0.0:
		message_time -= delta
	if cooldown > 0.0:
		cooldown -= delta
	if anim_t < 1.0:
		anim_t = minf(1.0, anim_t + delta / ANIM_TIME)
	if panel_open:
		_panel_input()
		queue_redraw()
		return
	if bp_open:
		_bp_input()
		queue_redraw()
		return
	if bag_open:
		_bag_input()
		queue_redraw()
		return
	if menu_open:
		if Input.is_action_just_pressed("move_down"):
			menu_cursor = (menu_cursor + 1) % RECIPES.size()
			craft_confirm = -1
		if Input.is_action_just_pressed("move_up"):
			menu_cursor = (menu_cursor + RECIPES.size() - 1) % RECIPES.size()
			craft_confirm = -1
		for i in mini(RECIPES.size(), USE_TOOLS.size()):
			if Input.is_action_just_pressed("tool_%d" % (i + 1)):
				_try_craft(i)
		if Input.is_action_just_pressed("interact"):
			_try_craft(menu_cursor)
		if Input.is_action_just_pressed("cancel"):
			menu_open = false
			craft_confirm = -1
		queue_redraw()
		return

	var dir := ""
	for d in ["N", "S", "W", "E"]:
		if Input.is_action_just_pressed(DIR_ACTION[d]):
			buffered_dir = d
			break
	if cooldown <= 0.0:
		if buffered_dir != "":
			dir = buffered_dir
		else:
			for d in ["N", "S", "W", "E"]:
				if Input.is_action_pressed(DIR_ACTION[d]):
					dir = d
					break
		buffered_dir = ""
	if dir != "":
		cooldown = STEP_DELAY
		var before := pos
		_move(dir)
		if pos == before and not won and not panel_open and not bag_open:
			# blocked (a wall, a crate that will not move, a laser): the hero leans into it and springs back
			bump_t = 0.0
			bump_dir = Vector2(DIR_VEC[dir])
	if Input.is_action_just_pressed("pause"):
		pause_open = true
		pause_cursor = 0
		pause_view = false
	if Input.is_action_just_pressed("inventory"):
		_bp_open()
	if Input.is_action_just_pressed("inspect"):
		_inspect()
	if Input.is_action_just_pressed("undo"):
		_undo()
	if Input.is_action_just_pressed("reset"):
		_reset_room()
	if Input.is_action_just_pressed("save_game"):
		SaveGame.manual_save(self)
	if Input.is_action_just_pressed("load_game"):
		SaveGame.manual_load(self)
	if Input.is_action_just_pressed("interact"):
		_interact()
	for i in QUICK_SLOTS:
		if Input.is_action_just_pressed("tool_%d" % (i + 1)):
			tool_sel = i  # the number key also selects that slot, so the bar's frame follows it
			_use_slot(i)
	if Input.is_action_just_pressed("tool_next"):
		tool_sel = (tool_sel + 1) % QUICK_SLOTS
	if Input.is_action_just_pressed("tool_prev"):
		tool_sel = (tool_sel + QUICK_SLOTS - 1) % QUICK_SLOTS
	if Input.is_action_just_pressed("tool_use"):
		_use_slot(tool_sel)
	queue_redraw()


# The key shown for a quick slot: 1 to 9, then 0 for the tenth.
func _slot_key(i: int) -> String:
	return str((i + 1) % 10)


func _use_slot(i: int) -> void:
	if quick[i] == "":
		_show("Quick slot %s is empty. Open the backpack and put a tool in it." % _slot_key(i))
		return
	_use_tool(quick[i])


# Puts a crafted tool in a quick slot. A tool already in another slot moves here.
func _assign_quick(i: int, item: String) -> void:
	if item == "":
		_show("Nothing to put in slot %s." % _slot_key(i))
		return
	if not USE_TOOLS.has(item):
		_show("Only tools go in quick slots. The %s is not one." % ITEM_NAMES[item])
		return
	if int(inv.get(item, 0)) < 1:
		_show("You have not made the %s yet." % ITEM_NAMES[item])
		return
	for j in QUICK_SLOTS:
		if quick[j] == item:
			quick[j] = ""
	quick[i] = item
	tool_sel = i
	_show("The %s is in quick slot %s." % [ITEM_NAMES[item], _slot_key(i)])
	SaveGame.autosave(self)


func _move(d: String) -> void:
	facing = d
	won = false  # the first step after an ending goes back to the game
	var target: Vector2i = pos + DIR_VEC[d]
	var r: Dictionary = rooms[cur]
	var t: String = r["tiles"].get(target, "#")
	if _is_edge(target):
		if t == "x":
			_snapshot()
			pos = target
			won = true
			_show("The way out. That is the end of the Waterworks for now. Thanks for playing.")
			SaveGame.autosave(self)
			return
		if t == "k" and _bag_solved():
			# the bag door stays open from now on, so a tool made later does not shut it again
			_snapshot()
			r["tiles"][target] = "."
			_enter(exits[_door_key(cur, d, target)])
			return
		if t == "k":
			_show("The bag door is locked. Fit your crafted tool into its slot on the bag board (B).")
			return
		var key: String = _door_key(cur, d, target)
		if exits.has(key) and (_plain(t) or (t == "g" and _solved(cur))):
			_snapshot()
			_enter(exits[key])
		return
	if t == "T":
		# the player pushes a two-cell log piece one step and takes the cell it leaves
		var pres := _push_piece(r, target, DIR_VEC[d], false)
		if pres == "":
			return
		_snapshot()
		_push_piece(r, target, DIR_VEC[d], true)
		_start_anim(pos)
		pos = target
		_show("The log falls into the gap. The gap is floor now." if pres == "fall" else "You push the log.")
		return
	if t == "d":
		_show("A sealed door. Bind a Wooden Shaft and a Coiled Rope together in the bag to open it.")
		return
	if r["boxes"].has(target) and not _wet(t):
		if _box_kind(r, target) == "fused":
			var fres := _push_fused(r, target, DIR_VEC[d], false)
			if fres == "":
				return
			_snapshot()
			_push_fused(r, target, DIR_VEC[d], true)
			_start_anim(pos)
			if r["tiles"].get(target, "") != "a":
				pos = target  # under an arch the fused crate is shoved through and the player stays put
			_show({"bridge": "The fused crate wedges across the deep gap. It is a bridge now.", "fill": "The fused crate drops into the pits and fills them.", "move": "The fused crates move as one."}[fres])
			return
		if _box_kind(r, target) == "metal":  # wood crates hold true; a metal crate holds "metal"
			_show("The metal crate is too heavy to push. A Magnet Glove or Repulsor Badge can move it.")
			return
		var step: Vector2i = DIR_VEC[d]
		var beyond: Vector2i = target + step
		if not _is_interior(beyond) or r["boxes"].has(beyond) or _has_floor_item(cur, beyond):
			return
		# a crate may not enter a laser beam while the lasers are on
		if _beam_lit(r) and _beam_cells(r).has(beyond):
			_show("A laser beam stops the crate.")
			return
		var there: String = r["tiles"].get(beyond, "#")
		if there == "D":
			# a single crate dropped into a deep gap is lost; the gap stays
			_snapshot()
			r["boxes"].erase(target)
			_start_anim(pos)
			box_anim = {"from": target, "to": beyond, "sink": true}
			pos = target
			_show("The crate falls into the deep gap and is lost.")
			return
		var sink := there == "h"
		if sink:
			# a crate pushed onto a pit fills it: the pit becomes floor and the crate is gone
			_snapshot()
			r["tiles"][beyond] = "."
		elif there == "T":
			# a two-cell log piece: it rolls or shoves one step, or falls into a two-cell gap
			var kind_res := _push_piece(r, beyond, step, false)
			if kind_res == "":
				return
			_snapshot()
			_push_piece(r, beyond, step, true)
			if kind_res == "fall":
				_show("The log falls into the gap. The gap is floor now.")
			else:
				_show("The crate moves the log.")
		elif there == "L":
			# a log rolls along its length (east or west) and stands still when pushed across
			var far: Vector2i = beyond + step
			if step.x == 0 or not _is_interior(far) or not _plain(r["tiles"].get(far, "#")) or r["boxes"].has(far):
				return
			_snapshot()
			r["tiles"][beyond] = "."
			r["tiles"][far] = "L"
		elif _floor(r, beyond) or there == "a" or _wet(there):
			_snapshot()
		else:
			return
		var landing := beyond if sink else _slide_end(r, beyond, step)
		var kind_of_crate: Variant = r["boxes"][target]  # wood (true) or metal
		r["boxes"].erase(target)
		if not sink:
			r["boxes"][landing] = kind_of_crate
		_start_anim(pos)
		box_anim = {"from": target, "to": landing, "sink": sink}
		Effects.spawn(self, "dust", _cell_centre(target))
		if not sink and r["tiles"].get(landing, "") == "p":
			Effects.spawn(self, "ring", _cell_centre(landing))
		# under an arch the crate is shoved through and the player stays where they are
		if r["tiles"].get(target, "") != "a":
			pos = target
		if sink:
			_show("The crate fills the pit.")
		elif _wet(r["tiles"].get(landing, "")):
			Effects.spawn(self, "splash", _cell_centre(landing))
			_show("The crate floats. You can step on it.")
		if _solved(cur):
			_show("Crates solved.")
		return
	if _can_stand(r, target):
		_snapshot()
		_start_anim(pos)
		pos = target
		_pick_floor_item(cur, target)
	elif _wet(t):
		_show("Too deep to wade. A crate would float here.")


func _zone_of(id: String) -> int:
	return int(ROOMS[id].get("zone", 1))


# Through a doorway into the next room.
func _enter(e: Dictionary) -> void:
	cur = e["to"]
	pos = e["arrive"]
	anim_t = 1.0
	box_anim = {}
	SaveGame.autosave(self)


func _interact() -> void:
	var target: Vector2i = pos + DIR_VEC[facing]
	var t: String = rooms[cur]["tiles"].get(target, "#")
	if _has_floor_item(cur, target):
		_pick_floor_item(cur, target)
		return
	if t == "W":
		menu_open = true
		return
	if t == "V" or (t == "U" and int(inv.get("handle", 0)) > 0):
		_turn_wheel(target)
		return
	if t == "U":
		_show("A bare spindle. A Valve Handle would turn it.")
		return
	if t == "B":
		if not _solved(cur):
			_show("The bag board is locked. Solve this room's crate first.")
			return
		bag_open = true
		_show("Bag board. Pick a tool with 1-3, arrows move, F rotates, E places, X takes back, Esc closes.")
		return
	if t == "C":
		if collected.has(cur + ":chest"):
			_show("The chest is empty.")
			return
		if ROOMS[cur]["chest"].get("needs_room", false) and not _solved(cur):
			_show("The chest is locked. Solve the crate in this room first.")
			return
		panel_open = true
		panel_room = cur
		panel_cursor = 0
		_show(PANEL_OPENED.get(ROOMS[cur]["chest"].get("type", ""), "A puzzle locks the chest."))
		return
	_show("Nothing to use there.")


func _tool_works(tool: String, t: String) -> bool:
	return Tools.works(tool, t, aug_saw or _saw_powered())


# Adjacency augment: a Pyre Crystal touching the Hand Saw in the bag powers it while they stay together.
# The workbench augment (permanent, uses up a crystal) still works on its own.
func _saw_powered() -> bool:
	_bp_sync()
	return bp_layout.has("saw") and bp_layout.has("pyre") and Backpack.touching(_bp_cells("saw"), _bp_cells("pyre"))


func _use_tool(tool: String) -> void:
	if int(inv.get(tool, 0)) < 1:
		_show("You have not crafted the %s yet." % ITEM_NAMES[tool])
		return
	var target: Vector2i = pos + DIR_VEC[facing]
	var r: Dictionary = rooms[cur]
	var t: String = r["tiles"].get(target, "#")
	if tool == "gale":
		if int(r.get("gale_left", 0)) < 1:
			_show("The Gale Rune is spent for this room. Reset the room to refill it.")
			return
		if not _gust(facing):
			_show("The gust finds nothing it can move. A crate or log two cells away is needed.")
			return
		_show("The gust moves the thing in front of you, away from you.")
		return
	if tool == "glue":
		var c1 := target
		var c2: Vector2i = target + DIR_VEC[facing]
		if r["boxes"].get(c1, false) != true or r["boxes"].get(c2, false) != true:
			_show("Face a crate that has another crate directly behind it.")
			return
		if not _is_interior(c1) or not _is_interior(c2):
			_show("Face a crate that has another crate directly behind it.")
			return
		if int(r.get("glue_left", 0)) < 1:
			_show("The Glue Pot is empty for this room. Reset the room to refill it.")
			return
		_snapshot()
		var positive: bool = facing == "E" or facing == "S"
		var a: Vector2i = c1 if positive else c2
		r["boxes"][c1] = "fused"
		r["boxes"][c2] = "fused"
		r["fused"].append({"a": a, "o": "H" if DIR_VEC[facing].x != 0 else "V"})
		r["glue_left"] = int(r.get("glue_left", 0)) - 1
		_show("The Glue Pot fuses the two crates. They move as one.")
		return
	if tool == "oil":
		if not _plain(t) or not _is_interior(target) or r["boxes"].has(target) or _has_floor_item(cur, target):
			_show("Oil only works on bare floor in front of you.")
			return
		if int(r.get("oil_left", OIL_CHARGES)) < 1:
			_show("The Oil Dispenser is empty for this room. Reset the room to refill it.")
			return
		_snapshot()
		r["tiles"][target] = "i"
		r["oil_left"] = int(r.get("oil_left", OIL_CHARGES)) - 1
		_show("The floor turns slick. Crates slide across it until something stops them.")
		return
	if tool in Tools.LODESTONE_TOOLS:
		# a lodestone can drop a crate into a pit: the crate fills the pit, as a push does
		# a repulsor can also drive a metal crate into the boulder: both are smashed (the boulder sits on an edge cell)
		var free := func(p: Vector2i) -> bool:
			if tool == "repulsor" and r["tiles"].get(p, "#") == "o":
				return true
			return _is_interior(p) and (_floor(r, p) or r["tiles"].get(p, "#") in ["h", "w", "~"]) and not r["boxes"].has(p)
		var mv := Tools.lodestone_move(tool, pos, DIR_VEC[facing], r["boxes"], free)
		if mv.is_empty():
			_show("The %s finds no crate it can move there." % ITEM_NAMES[tool])
			return
		_snapshot()
		var kind: Variant = r["boxes"][mv["from"]]
		r["boxes"].erase(mv["from"])
		if r["tiles"].get(mv["to"], "#") == "o":
			r["tiles"][mv["to"]] = "."
			_show("The metal crate smashes the boulder. Both are gone.")
		elif r["tiles"].get(mv["to"], "#") == "h":
			r["tiles"][mv["to"]] = "."
			_show("The crate drops into the pit and fills it.")
		else:
			r["boxes"][mv["to"]] = kind
			_show("The %s moves the crate." % ITEM_NAMES[tool] + (" Crates solved." if _solved(cur) else ""))
		return
	if _tool_works(tool, t):
		_snapshot()
		r["tiles"][target] = "."
		_show("The %s clears the way." % ITEM_NAMES[tool])
	else:
		_show("The %s does nothing here." % ITEM_NAMES[tool])


# ---------- the Gale Rune's gust (mirrors gust_step in tools/crate_solver.py; test_gale.py has the cases) ----------
# Looks along the line from the player: the first wooden crate or rolling log two or more cells away moves one cell
# away from the player. Walls, boulders, metal and fused crates, and anything else solid stop it. The player stays put.
# Returns true when something moved (only then is a charge spent).
func _gust(d: String) -> bool:
	var r: Dictionary = rooms[cur]
	if int(r.get("gale_left", 0)) < 1:
		return false
	var step: Vector2i = DIR_VEC[d]
	var k := 1
	var at := Vector2i.ZERO
	var kind := ""
	while true:
		var c: Vector2i = pos + step * k
		if not _is_interior(c):
			return false
		var t: String = r["tiles"].get(c, "#")
		if r["boxes"].has(c):
			if k >= 2 and _box_kind(r, c) == "":
				at = c
				kind = "crate"
				break
			return false
		if t == "L":
			if k >= 2:
				at = c
				kind = "log"
				break
			return false
		if not (t in [".", "j", "p", "i", "s", "h", "D", "w", "u", "~"]):
			return false
		k += 1
	var dest: Vector2i = at + step
	var dt: String = r["tiles"].get(dest, "#")
	if kind == "log":
		# a rolling log rolls for a crate, not for a player: the gust moves it by hand, onto plain floor only
		if not _is_interior(dest) or not _plain(dt) or r["boxes"].has(dest) or _has_floor_item(cur, dest):
			return false
		_snapshot()
		r["tiles"][at] = "."
		r["tiles"][dest] = "L"
	else:
		if not _is_interior(dest) or r["boxes"].has(dest) or _has_floor_item(cur, dest) or not (dt in [".", "j", "p", "i", "s", "h", "D", "w", "u", "~"]):
			return false
		if _beam_lit(r) and _beam_cells(r).has(dest):
			return false
		_snapshot()
		r["boxes"].erase(at)
		if dt == "h":
			r["tiles"][dest] = "."  # a crate fills the pit
		elif dt == "D":
			pass  # a single crate dropped into a deep gap is lost; the gap stays
		else:
			var landing := _slide_end(r, dest, step) if dt == "i" else dest
			r["boxes"][landing] = true
	r["gale_left"] = int(r.get("gale_left", 0)) - 1
	return true


func _craft_preview() -> String:
	# names the recipe that two touching parts in the bag would make at the workbench
	for rec in RECIPES:
		var ins: Array = rec["ins"]
		if ins.size() != 2 or rec.get("augment", false):
			continue
		var a: String = ins[0]
		var b: String = ins[1]
		var via: String = rec.get("via", "")
		if via != "" and not bp_layout.has(via):
			continue
		if bp_layout.has(a) and bp_layout.has(b) and Backpack.touching(_bp_cells(a), _bp_cells(b)):
			return "Craft preview: %s (at the workbench)" % ITEM_NAMES[rec["out"]]
	return ""


func _carried(item: String) -> bool:
	# a part only counts while it sits in the bag grid; a full bag leaves it out of reach
	_bp_sync()
	return bp_layout.has(item)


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
		SaveGame.autosave(self)
		return
	if int(inv.get(out, 0)) > 0:
		_show("You already crafted the %s." % ITEM_NAMES[out])
		return
	for ing in rec["ins"]:
		if int(inv.get(ing, 0)) < 1:
			_show("You need a %s for the %s." % [ITEM_NAMES[ing], ITEM_NAMES[out]])
			return
	var via: String = rec.get("via", "")
	if via != "" and int(inv.get(via, 0)) < 1:
		_show("You need a %s as the anvil for the %s." % [ITEM_NAMES[via], ITEM_NAMES[out]])
		return
	for ing in rec["ins"]:
		if not _carried(ing):
			_show("Your bag has no room for the %s. Drop something first." % ITEM_NAMES[ing])
			return
	for ing in rec["ins"]:
		inv[ing] = int(inv[ing]) - 1
	inv[out] = 1
	menu_open = false
	_show("Crafted the %s. Crafting is permanent: its parts are used up." % ITEM_NAMES[out])
	SaveGame.autosave(self)


# Workbench: a two-part recipe also needs its two parts to touch in the bag. The craft rule itself
# (parts used up, crafting permanent, augment) stays in _craft.
# A workbench craft: a recipe that is not ready says why; a craft that uses up a shared part asks once more.
func _try_craft(i: int) -> void:
	var st: Dictionary = CraftScreens.recipe_state(self, i)
	if st["state"] != "ready":
		_show(st["why"])
		craft_confirm = -1
		return
	if CraftScreens.uses_shared_part(self, i) and craft_confirm != i:
		craft_confirm = i
		return
	craft_confirm = -1
	_craft_from_bench(i)


# The pause menu: Resume, Reset room, Controls. Entries live in game/pause_menu.gd.
func _pause_input() -> void:
	if pause_view:
		if Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("interact"):
			pause_view = false
		return
	if Input.is_action_just_pressed("move_down"):
		pause_cursor = (pause_cursor + 1) % PauseMenu.ENTRIES.size()
	if Input.is_action_just_pressed("move_up"):
		pause_cursor = (pause_cursor + PauseMenu.ENTRIES.size() - 1) % PauseMenu.ENTRIES.size()
	if Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("pause"):
		pause_open = false
	if Input.is_action_just_pressed("interact"):
		var action: String = PauseMenu.ENTRIES[pause_cursor][1]
		if action == "resume":
			pause_open = false
		elif action == "reset":
			pause_open = false
			_reset_room()
		elif action == "save":
			pause_open = false
			SaveGame.manual_save(self)
		elif action == "load":
			pause_open = false
			SaveGame.manual_load(self)
		elif action == "controls":
			pause_view = true
		elif action == "home":
			_go_home()


# Saves and opens the home screen. If the save fails, the game stays open so nothing is lost.
func _go_home() -> void:
	pause_open = false
	var err := SaveGame.write(self, 0)
	if err != "":
		_show(err)
		return
	HomeScreen.open(self)


# Starts over with the chosen hero, and saves, so Continue leads here from now on.
func _new_game(hero_id: String) -> void:
	SaveGame.apply(self, _fresh_state.duplicate(true))
	_set_hero(hero_id)
	tool_sel = 0
	menu_cursor = 0
	craft_confirm = -1
	banner_room = ""
	message = ""
	message_time = 0.0
	pause_open = false
	SaveGame.autosave(self)


func _set_hero(id: String) -> void:
	hero = id if heroes.has(id) else _default_hero
	if hero_tex.has(hero):
		player_tex = hero_tex[hero]


func _craft_from_bench(i: int) -> void:
	var rec: Dictionary = RECIPES[i]
	if not rec.get("augment", false) and rec["ins"].size() == 2 and int(inv.get(rec["out"], 0)) < 1:
		var both_held := true
		for ing in rec["ins"]:
			if int(inv.get(ing, 0)) < 1:
				both_held = false
		if both_held:
			_bp_sync()
			var a: String = rec["ins"][0]
			var b: String = rec["ins"][1]
			if not Backpack.touching(_bp_cells(a), _bp_cells(b)):
				_show("Place the %s and the %s next to each other in the bag to combine them." % [ITEM_NAMES[a], ITEM_NAMES[b]])
				return
	_craft(i)


# ---------- dropped items (never block progress) ----------
# A dropped item lies on an open floor cell. Walking onto it or pressing E in front of it picks it up.
# Crates cannot be pushed onto it, and R (reset room) returns every item dropped in that room to the bag.

func _has_floor_item(room_id: String, p: Vector2i) -> bool:
	return floor_items.has(room_id) and floor_items[room_id].has(p)


func _pick_floor_item(room_id: String, p: Vector2i) -> void:
	if not _has_floor_item(room_id, p):
		return
	var item: String = floor_items[room_id][p]
	floor_items[room_id].erase(p)
	inv[item] = int(inv.get(item, 0)) + 1
	_show("Picked up the %s." % ITEM_NAMES[item])


func _drop_held(item: String) -> void:
	# one unit goes on the open floor cell in front of you
	if int(inv.get(item, 0)) < 1:
		return
	var target: Vector2i = pos + DIR_VEC[facing]
	var r: Dictionary = rooms[cur]
	if not _plain(r["tiles"].get(target, "#")) or not _is_interior(target) or r["boxes"].has(target) or _has_floor_item(cur, target):
		_show("Face an open floor cell to drop the %s." % ITEM_NAMES[item])
		return
	inv[item] = int(inv[item]) - 1
	if not floor_items.has(cur):
		floor_items[cur] = {}
	floor_items[cur][target] = item
	_show("Dropped the %s on the floor. Walk onto it to pick it up again." % ITEM_NAMES[item])


func _reconcile_floor_items() -> void:
	# after an undo, a crate can be back where a dropped item lies: the item returns to the bag
	for id in floor_items.keys():
		for p in floor_items[id].keys():
			if rooms.has(id) and rooms[id]["boxes"].has(p):
				var item: String = floor_items[id][p]
				floor_items[id].erase(p)
				inv[item] = int(inv.get(item, 0)) + 1


func _return_room_items(id: String) -> void:
	if not floor_items.has(id):
		return
	for p in floor_items[id].keys():
		var item: String = floor_items[id][p]
		inv[item] = int(inv.get(item, 0)) + 1
	floor_items[id] = {}


# ---------- second door (Gatehouse): a shaft and a rope touching in the bag ----------

func _gate2_pattern() -> bool:
	_bp_sync()
	return bp_layout.has("shaft") and bp_layout.has("rope") and Backpack.touching(_bp_cells("shaft"), _bp_cells("rope"))


func _check_gate2() -> void:
	# the lodestone is only a cache behind this door: it opens in the Gatehouse, and nowhere else
	if gate2_open or cur != "r7" or not _gate2_pattern():
		return
	gate2_open = true
	_apply_doors()
	inv["pyre"] = int(inv.get("pyre", 0)) + 1
	_show("The second door grinds open. A Pyre Crystal lies in the cache behind it.")


func _apply_doors() -> void:
	# once opened, the door stays open (also after an undo or a room reset rebuilds the tiles)
	if not gate2_open:
		return
	for id in DOOR2_CELL:
		if rooms.has(id) and rooms[id]["tiles"].get(DOOR2_CELL[id], "") == "d":
			rooms[id]["tiles"][DOOR2_CELL[id]] = "."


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

# ---------- backpack ----------

func _shape_cells(shape: Array, rot: int, at: Vector2i) -> Array:
	return Backpack.shape_cells(shape, rot, at)


func _bp_cells(item: String) -> Array:
	return Backpack.cells_of(bp_layout, item, BP_SHAPE)


func _bp_fits(item: String, cells: Array) -> bool:
	return Backpack.fits(bp_layout, item, cells, BP_SHAPE, BP_W, BP_H)


func _bp_cells_for(item: String, origin: Vector2i, rot: int, flip: bool) -> Array:
	return Backpack.shape_cells(BP_SHAPE[item], rot, origin, flip)


func _bp_sync() -> void:
	Backpack.sync(bp_layout, inv, BP_SHAPE, BP_W, BP_H)
	if bp_sel != "" and not bp_layout.has(bp_sel):
		bp_sel = ""
	if bp_combine != "" and not bp_layout.has(bp_combine):
		bp_combine = ""


func _bp_item_at(c: Vector2i) -> String:
	return Backpack.item_at(bp_layout, c, BP_SHAPE)


# Full backpack grid: its top-left corner on screen (matches _draw_backpack).
func _bp_grid_origin() -> Vector2:
	var l := layout()
	return l.screen_origin() + BackpackScreen.GRID_ORIGIN * l.m


func _bp_cell_at(mouse: Vector2) -> Vector2i:
	var local: Vector2 = (mouse - _bp_grid_origin()) / (BackpackScreen.CELL * layout().m)
	return Vector2i(floori(local.x), floori(local.y))


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		last_device = "pad"
	elif event is InputEventKey and event.pressed:
		last_device = "key"
	if home != "":
		HomeScreen.mouse(self, event)
		return
	if panel_open and not pause_open and event is InputEventMouse:
		_panel_mouse(event)
		return
	if event is InputEventMouseMotion and bp_open:
		hover_bp = _bp_item_at(_bp_cell_at(event.position))
	if not bp_open or not (event is InputEventMouse):
		return
	var cell := _bp_cell_at(event.position)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and bp_combine != "":
			_bp_combine_pick(_bp_item_at(cell))
			queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit := _bp_item_at(cell)
			if hit != "":
				drag_item = hit
				drag_from = bp_layout[hit]["origin"]
				drag_grab = cell - drag_from
				drag_target = drag_from
				bp_sel = hit
				bp_cursor = cell
				queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and drag_item != "":
			_bp_end_drag(cell)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var turn := _bp_item_at(cell)
			if turn != "" and drag_item == "":
				var l: Dictionary = bp_layout[turn]
				var nr := (int(l["rot"]) + 1) % 4
				if _bp_fits(turn, _bp_cells_for(turn, l["origin"], nr, bool(l.get("flip", false)))):
					l["rot"] = nr
					_show("Turned the %s." % ITEM_NAMES[turn])
				else:
					_show("It does not fit turned that way.")
				queue_redraw()
	elif event is InputEventMouseMotion and drag_item != "":
		drag_target = cell - drag_grab
		queue_redraw()


# Lets go of a dragged item: it stays where it fits, or goes back where it was.
func _bp_end_drag(cell: Vector2i) -> void:
	var item := drag_item
	var target := cell - drag_grab
	drag_item = ""
	var l: Dictionary = bp_layout[item]
	var cells := _bp_cells_for(item, target, int(l["rot"]), bool(l.get("flip", false)))
	var other := "" if _bp_fits(item, cells) else _bp_overlap_item(item, cells)
	if _bp_fits(item, cells):
		l["origin"] = target
		bp_cursor = target
		_show("Placed the %s." % ITEM_NAMES[item])
	elif other != "":
		# dropped on another item: the pair combines, or the dragged item goes back
		l["origin"] = drag_from
		bp_cursor = drag_from
		_bp_combine(item, other)  # says why when the pair makes nothing
	else:
		l["origin"] = drag_from
		bp_cursor = drag_from
		_show("No room for the %s there. It went back." % ITEM_NAMES[item])
	bp_sel = ""
	_bp_sync()
	queue_redraw()


# The second pick of a combine: another item completes it, the same item or an empty cell cancels it.
func _bp_combine_pick(hit: String) -> void:
	if hit == "" or hit == bp_combine:
		bp_combine = ""
		_show("Combine cancelled.")
	else:
		_bp_combine(bp_combine, hit)


func _bp_overlap_item(item: String, cells: Array) -> String:
	# the first other item that a footprint would cover, or "" when it covers none
	for other in bp_layout.keys():
		if other == item:
			continue
		for c in _bp_cells(other):
			if cells.has(c):
				return other
	return ""


# The recipe that two held items make, or {} when they make nothing. Read from recipes.json.
func _bp_recipe_for(a: String, b: String) -> Dictionary:
	for rec in RECIPES:
		var ins: Array = rec["ins"]
		if rec.get("augment", false):
			# a pyre augments the saw: the saw stays, and the pyre is used up
			if (a == rec["out"] and b == ins[0]) or (b == rec["out"] and a == ins[0]):
				return rec
		elif ins.size() == 2 and ((ins[0] == a and ins[1] == b) or (ins[0] == b and ins[1] == a)):
			return rec
	return {}


# Combines two items held in the backpack. Returns true when a recipe was made.
# A recipe with "via" also needs that item in the bag: it is an anvil, used again and not consumed.
func _bp_combine(a: String, b: String) -> bool:
	_bp_sync()
	var rec := _bp_recipe_for(a, b)
	if rec.is_empty():
		_show("The %s and the %s do not make anything." % [ITEM_NAMES[a], ITEM_NAMES[b]])
		return false
	var out: String = rec["out"]
	var via: String = rec.get("via", "")
	if via != "":
		if int(inv.get(via, 0)) < 1 or not _carried(via):
			_show("You need a %s in the bag to combine these." % ITEM_NAMES[via])
			return false
	if rec.get("augment", false):
		if aug_saw:
			_show("The Hand Saw is already fire-augmented.")
			return false
		inv[rec["ins"][0]] = int(inv[rec["ins"][0]]) - 1
		aug_saw = true
		bp_combine = ""
		_bp_sync()
		_show("Fire-augmented the Hand Saw. It now also burns vines. Augments are permanent too.")
		SaveGame.autosave(self)
		return true
	if int(inv.get(out, 0)) > 0:
		_show("You already crafted the %s." % ITEM_NAMES[out])
		return false
	for ing in rec["ins"]:
		inv[ing] = int(inv[ing]) - 1
	inv[out] = 1
	bp_combine = ""
	_bp_sync()
	_show("Combined them into the %s. Crafting is permanent: its parts are used up." % ITEM_NAMES[out])
	SaveGame.autosave(self)
	return true


func _bp_open() -> void:
	if menu_open or bag_open:
		return
	bp_open = true
	bp_combine = ""
	_bp_sync()
	_show("Backpack. Arrows move the cursor or a held item. E picks up and drops. T combines two items. F rotates, I or Esc closes.")


func _bp_input() -> void:
	if Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("inventory"):
		if bp_combine != "":
			bp_combine = ""
			_show("Combine cancelled.")
			return
		bp_open = false
		bp_sel = ""
		return
	# quick slots: a number key (or the bumper and Back, on a controller) puts the item under the cursor in a slot
	var under := bp_sel if bp_sel != "" else _bp_item_at(bp_cursor)
	for i in QUICK_SLOTS:
		if Input.is_action_just_pressed("tool_%d" % (i + 1)):
			_assign_quick(i, under)
	if Input.is_action_just_pressed("quick_assign"):
		_assign_quick(tool_sel, under)
	if Input.is_action_just_pressed("tool_next"):
		tool_sel = (tool_sel + 1) % QUICK_SLOTS
	if Input.is_action_just_pressed("tool_prev"):
		tool_sel = (tool_sel + QUICK_SLOTS - 1) % QUICK_SLOTS
	if Input.is_action_just_pressed("combine"):
		if bp_combine != "":
			bp_combine = ""
			_show("Combine cancelled.")
		else:
			var first := bp_sel if bp_sel != "" else _bp_item_at(bp_cursor)
			if first == "":
				_show("Move onto an item, then press T to combine it with another item.")
			else:
				bp_sel = ""
				bp_combine = first
				_show("Combining the %s. Move to another item and press E, or click it. T or Esc cancels." % ITEM_NAMES[first])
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
			if _bp_fits(bp_sel, _bp_cells_for(bp_sel, no, int(l["rot"]), bool(l.get("flip", false)))):
				l["origin"] = no
				bp_cursor = no
			else:
				_show("No room that way.")
		else:
			bp_cursor = Vector2i(clampi(bp_cursor.x + mv.x, 0, BP_W - 1), clampi(bp_cursor.y + mv.y, 0, BP_H - 1))
	if Input.is_action_just_pressed("interact") and bp_combine != "":
		_bp_combine_pick(_bp_item_at(bp_cursor))
	elif Input.is_action_just_pressed("interact"):
		if bp_sel == "":
			var hit := _bp_item_at(bp_cursor)
			if hit == "":
				_show("Nothing at the cursor.")
			else:
				bp_sel = hit
				bp_cursor = bp_layout[hit]["origin"]
				_show("Holding the %s. Arrows move it, F rotates, G flips, E drops it in the bag." % ITEM_NAMES[hit])
		else:
			_show("Put the %s down." % ITEM_NAMES[bp_sel])
			bp_sel = ""
	if Input.is_action_just_pressed("rotate") and bp_sel != "":
		var l2: Dictionary = bp_layout[bp_sel]
		var nr := (int(l2["rot"]) + 1) % 4
		if _bp_fits(bp_sel, _bp_cells_for(bp_sel, l2["origin"], nr, bool(l2.get("flip", false)))):
			l2["rot"] = nr
		else:
			_show("It does not fit turned that way.")
	if Input.is_action_just_pressed("flip") and bp_sel != "":
		var l3: Dictionary = bp_layout[bp_sel]
		var nf := not bool(l3.get("flip", false))
		if _bp_fits(bp_sel, _bp_cells_for(bp_sel, l3["origin"], int(l3["rot"]), nf)):
			l3["flip"] = nf
		else:
			_show("It does not fit mirrored that way.")
	if Input.is_action_just_pressed("pickup"):
		# X drops one unit of the held item (or the item under the cursor) on the floor in front of you
		var item := bp_sel if bp_sel != "" else _bp_item_at(bp_cursor)
		if item == "":
			_show("Nothing to drop here.")
		else:
			_drop_held(item)
			_bp_sync()


# ---------- chest puzzles: light panels, colour sequences, pipe rotation ----------
# Each chest has one panel type. A panel's state is the start state replayed with the press history,
# so undo is "drop the last press" and reset is "clear the history".

const PuzzlePanels := preload("res://prototype/game/puzzle_panels.gd")
const Backpack := preload("res://prototype/game/backpack.gd")
const Tools := preload("res://prototype/game/tools.gd")
const Describe := preload("res://prototype/game/describe.gd")
const BackpackScreen := preload("res://prototype/game/backpack_screen.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")
const HomeScreen := preload("res://prototype/game/home_screen.gd")
const ChestPanel := preload("res://prototype/game/chest_panel.gd")
const PipePanel := preload("res://prototype/game/panels/pipe_panel.gd")
const CraftScreens := preload("res://prototype/game/craft_screens.gd")
const Effects := preload("res://prototype/game/effects.gd")
const Laser := preload("res://prototype/game/laser.gd")
const Controls := preload("res://prototype/game/controls.gd")
const PauseMenu := preload("res://prototype/game/pause_menu.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")
const SEQ_COLORS := [Color(0.9, 0.3, 0.3), Color(0.35, 0.55, 1.0), Color(0.35, 0.85, 0.4), Color(0.95, 0.8, 0.3)]
# Each colour also has a shape (circle, square, triangle, diamond), so the order works without colour.
const SEQ_NAMES := ["red circle", "blue square", "green triangle", "gold diamond"]


const PANEL_OPENED := {
	"lights": "A light panel locks the chest. Switch every light off.",
	"toggle_chain": "A switch panel locks the chest. Make each row read on, off, on.",
	"sequence": "A color lock holds the chest. Press the colors in the room's order.",
	"count_match": "A counter locks the chest. Make it show the target number.",
	"rotate": "A pipe panel locks the chest. Get the water to every drain.",
}


func _panel_history(id: String) -> Array:
	if not panels.has(id):
		panels[id] = []
	return panels[id]


func _panel_state(id: String, history: Array) -> Variant:
	var ch: Dictionary = ROOMS[id]["chest"]
	return PuzzlePanels.state(ch["type"], ch["start"], history)


func _panel_solved(id: String, history: Array) -> bool:
	var ch: Dictionary = ROOMS[id]["chest"]
	return PuzzlePanels.solved(ch["type"], ch["start"], history)


func _panel_toggle(cells: Array, i: int) -> void:
	PuzzlePanels.toggle_lights(cells, i)


func _panel_press(i: int, backward: bool = false) -> void:
	if not panel_open:
		return
	var ch: Dictionary = ROOMS[panel_room]["chest"]
	if ch["type"] == "rotate" and PipePanel.is_fixed(ch["start"], i):
		_show("That piece is bolted down.")
		return
	var hist := _panel_history(panel_room)
	hist.append(i + PipePanel.BACKWARD if backward and ch["type"] == "rotate" else i)
	if _panel_solved(panel_room, hist):
		_chest_open(panel_room)


func _panel_undo() -> void:
	var hist := _panel_history(panel_room)
	if hist.is_empty():
		_show("Nothing to undo on this panel.")
		return
	hist.pop_back()


func _panel_reset() -> void:
	panels[panel_room] = []
	_show("Panel reset.")


func _chest_open(id: String) -> void:
	if collected.has(id + ":chest"):
		return
	var item: String = ROOMS[id]["chest"]["item"]
	collected[id + ":chest"] = true
	Effects.spawn(self, "sparkle", _cell_centre(_find_tile(id, "C")))
	inv[item] = int(inv.get(item, 0)) + 1
	panel_open = false
	_show("The chest opens. Found the %s." % ITEM_NAMES[item])
	SaveGame.autosave(self)


# Keys and controller on a chest panel (the actions are listed in game/controls.gd). The cursor wraps at the edges.
func _panel_input() -> void:
	if Input.is_action_just_pressed("panel_leave"):
		panel_open = false
		return
	var ch: Dictionary = ROOMS[panel_room]["chest"]
	var kind: String = ch["type"]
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
		# gems and counter buttons are one row; lights and switches 3 by 3; a pipe board gives its own size
		var n := ChestPanel.cell_count(kind, ch["start"])
		var w := n if kind == "sequence" or kind == "count_match" else 3
		if kind == "rotate":
			w = int(ch["start"]["w"])
		var c := posmod(panel_cursor % w + mv.x, w)
		var r := posmod(panel_cursor / w + mv.y, n / w)
		panel_cursor = r * w + c
	for action in ["press", "back", "undo", "reset"]:
		if panel_open and Input.is_action_just_pressed("panel_" + action):
			_panel_do(action)


func _panel_do(action: String) -> void:
	match action:
		"press": _panel_press(panel_cursor)
		"back":
			if ROOMS[panel_room]["chest"]["type"] == "rotate":
				_panel_press(panel_cursor, true)
		"undo": _panel_undo()
		"reset": _panel_reset()
		"leave": panel_open = false


# The mouse on a chest panel: pointing picks a thing, a left click presses it (a right click turns a pipe the other
# way), and the prompts under the panel can be clicked too.
func _panel_mouse(event: InputEventMouse) -> void:
	var ch: Dictionary = ROOMS[panel_room]["chest"]
	var l := layout()
	var local: Vector2 = (event.position - l.over_room_origin()) / l.m
	var cell := ChestPanel.cell_at(ch["type"], ch["start"], local)
	if event is InputEventMouseMotion:
		if cell >= 0:
			panel_cursor = cell
	elif event is InputEventMouseButton and event.pressed:
		var button: int = event.button_index
		if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_RIGHT:
			return
		last_device = "key"
		if cell >= 0:
			panel_cursor = cell
			if button == MOUSE_BUTTON_LEFT:
				_panel_do("press")
			else:
				_panel_do("back")
		elif button == MOUSE_BUTTON_LEFT:
			_panel_do(ChestPanel.key_at(self, _ui_font, ch["type"], local))
	queue_redraw()


# A colour's shape, drawn at centre c with half-size s. Shape k belongs to colour k.
func _draw_glyph(g, k: int, c: Vector2, s: float) -> void:
	var col: Color = SEQ_COLORS[k]
	match k:
		0:
			g.draw_circle(c, s, col)
			g.draw_arc(c, s, 0.0, TAU, 24, Color.BLACK, 1.5)
		1:
			g.draw_rect(Rect2(c - Vector2(s, s), Vector2(2 * s, 2 * s)), col)
			g.draw_rect(Rect2(c - Vector2(s, s), Vector2(2 * s, 2 * s)), Color.BLACK, false, 1.5)
		2:
			var tri := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, s), c + Vector2(-s, s)])
			g.draw_colored_polygon(tri, col)
			g.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color.BLACK, 1.5)
		_:
			var dia := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)])
			g.draw_colored_polygon(dia, col)
			g.draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color.BLACK, 1.5)


# The lock order, shown in the room's top margin while the colour lock is shut.
func _draw_sequence_clue(font: Font) -> void:
	var ch: Dictionary = ROOMS[cur]["chest"]
	if ch.get("type", "") != "sequence" or collected.has(cur + ":chest"):
		return
	var l := layout()
	var u := Surface.new(self, _room_origin(), l.m)
	var n: int = ch["start"].size()
	var w := 196.0 + n * 40.0
	# left of the doorway in the middle of the north side, so the sign never covers a door
	var mid: float = maxf(_gap(cur, "N").x * l.tile * 0.5 / l.m, w * 0.5 + 4.0)
	PlayHud.frame(u, Rect2(mid - w * 0.5, 4, w, 40), ui_stone)
	u.draw_string(font, Vector2(mid - w * 0.5 + 14, 32), "Lock order", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT_C)
	for i in n:
		_draw_glyph(u, int(ch["start"][i]), Vector2(mid - w * 0.5 + 196 + i * 40, 24), 11.0)


func _draw_panel(font: Font) -> void:
	ChestPanel.draw(self, font)
func _undo() -> void:
	if undo_stack.is_empty():
		_show("Nothing to undo.")
		return
	var s: Dictionary = undo_stack.pop_back()
	cur = s["cur"]
	pos = s["pos"]
	anim_t = 1.0
	box_anim = {}
	rooms = s["rooms"]
	won = false
	_apply_doors()
	_reconcile_floor_items()
	_show("Undone. Crafting, augments and collected items stay.")


func _reset_room() -> void:
	_snapshot()
	rooms[cur] = _fresh_room(cur)
	_return_room_items(cur)
	pos = ROOMS[cur]["spawn"]
	anim_t = 1.0
	box_anim = {}
	_show("Room reset. Crafted tools, augments and collected items stay. Items dropped here are back in your bag.")


# ---------- drawing: 16-bit style, all shapes are original ----------

# ---------- drawing: pixel art from prototype/art, named in art/assets.json (see art/README.md) ----------

const ART_DIR := "res://prototype/art/"
const TILE_PX := 16  # the player sheet is cut into 16px frames
# Overlay tiles: their images are see-through, so the floor is painted under them first.
const OVERLAY_TILES := ["p", "o", "v", "l", "T", "W", "B", "h", "L", "s", "V", "U"]
var art_tex := {}  # tile name -> Texture2D
var item_tex := {}  # item id -> Texture2D
var player_tex: Texture2D = null
var placeholder_tex: Texture2D = null
var ui_stone: Texture2D = null  # nine-patch frame, stone (art/tiles/ui_stone.png)
var ui_wood: Texture2D = null  # nine-patch frame, wood
var _ui_font: Font = null  # Press Start 2P (OFL), see fonts/OFL.txt


# The pixel font, or the default if it has not loaded yet (so nothing is drawn with a null font).
func _font() -> Font:
	return _ui_font if _ui_font != null else ThemeDB.fallback_font


func _load_art() -> void:
	# a missing or unreadable image is drawn as a black and magenta check, so the game still runs
	placeholder_tex = _placeholder()
	_ui_font = load("res://prototype/fonts/PressStart2P-Regular.ttf")
	var assets = JSON.parse_string(FileAccess.get_file_as_string(ART_DIR + "assets.json"))
	if typeof(assets) != TYPE_DICTIONARY:
		push_warning("prototype/art/assets.json could not be read: every image is a placeholder")
		assets = {}
	for n in assets.get("tiles", {}):
		art_tex[n] = _load_png(ART_DIR + str(assets["tiles"][n]))
	ui_stone = art_tex.get("ui_stone", placeholder_tex)
	ui_wood = art_tex.get("ui_wood", placeholder_tex)
	for n in assets.get("items", {}):
		item_tex[n] = _load_png(ART_DIR + str(assets["items"][n]))
	# one sheet per hero; "active_hero" in assets.json is the one an older save gets, and the choice before any other
	heroes = assets.get("heroes", {})
	for id in heroes:
		hero_tex[id] = _load_png(ART_DIR + str(heroes[id]["sheet"]))
	_default_hero = str(assets.get("active_hero", ""))
	player_tex = _load_png(ART_DIR + str(assets.get("player", "player.png")))
	_set_hero(_default_hero)


func _load_png(path: String) -> Texture2D:
	var img := Image.load_from_file(path)
	if img == null:
		push_warning("missing art file %s: drawn as a placeholder" % path)
		return placeholder_tex
	return ImageTexture.create_from_image(img)


func _placeholder() -> Texture2D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			img.set_pixel(x, y, Color(1, 0, 1) if ((x / 4) + (y / 4)) % 2 == 0 else Color(0, 0, 0))
	return ImageTexture.create_from_image(img)


func _spr(name: String, rect: Rect2, tint: Color = Color.WHITE) -> void:
	draw_texture_rect(art_tex.get(name, placeholder_tex), rect, false, tint)


func _spr_item(item: String, rect: Rect2) -> void:
	draw_texture_rect(item_tex.get(item, placeholder_tex), rect, false)


func _hash(p: Vector2i) -> int:
	return ((p.x * 73856093) ^ (p.y * 19349663)) & 0x7fffffff


func _panel(g, rect: Rect2) -> void:
	# opaque, so nothing shows through the panel
	g.draw_rect(rect, HUD_BG)
	g.draw_rect(rect, HUD_EDGE, false, 3.0)
	g.draw_rect(rect.grow(-4), Color(0.45, 0.5, 0.8, 1.0), false, 1.0)
	# notched corners give the panel a pixel-frame look
	for c in [rect.position, Vector2(rect.end.x - 6, rect.position.y), Vector2(rect.position.x, rect.end.y - 6), rect.end - Vector2(6, 6)]:
		g.draw_rect(Rect2(c, Vector2(6, 6)), Color(0, 0, 0, 0))


# Wall decoration, drawn in soft colours so it never reads as a puzzle object. Each room gets at most four torches,
# spaced at least four cells apart; the other wall faces vary with cracks and banners. Chosen by position, so the
# same room always looks the same.
var _torch_cache := {}


func _torch_cells(room: String, tiles: Dictionary) -> Dictionary:
	if _torch_cache.has(room):
		return _torch_cache[room]
	var picks: Array = []
	var size := _room_size(room)
	for y in size.y:
		for x in size.x:
			var p := Vector2i(x, y)
			if picks.size() >= 4:
				break
			if tiles.get(p, "#") != "#" or tiles.get(p + Vector2i(0, 1), "#") == "#":
				continue
			if _hash(p) % 3 != 0:
				continue
			var far := true
			for q in picks:
				if absi(q.x - x) + absi(q.y - y) < 4:
					far = false
			if far:
				picks.append(p)
	var out := {}
	for q in picks:
		out[q] = true
	_torch_cache[room] = out
	return out


func _wall_decor(p: Vector2i, tiles: Dictionary, rect: Rect2) -> void:
	if tiles.get(p + Vector2i(0, 1), "#") == "#":
		return
	var h := _hash(p)
	if _torch_cells(cur, tiles).has(p):
		var c := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.42)
		draw_circle(c, 26.0, Color(1.0, 0.7, 0.3, 0.12))
		draw_circle(c, 14.0, Color(1.0, 0.7, 0.3, 0.12))
		draw_rect(Rect2(c + Vector2(-4, 2), Vector2(8, 12)), Color(0.32, 0.26, 0.22))
		draw_circle(c + Vector2(0, -2), 4.0, Color(1.0, 0.62, 0.2))
		draw_circle(c + Vector2(0, -4), 2.0, Color(1.0, 0.9, 0.5))
	elif h % 7 == 3:
		var a := rect.position + Vector2(rect.size.x * 0.3, rect.size.y * 0.3)
		draw_line(a, a + Vector2(8, 10), Color(0.12, 0.12, 0.18, 0.7), 2.0)
		draw_line(a + Vector2(8, 10), a + Vector2(16, 8), Color(0.12, 0.12, 0.18, 0.7), 2.0)
	elif h % 11 == 5:
		# a banner: a cloth hanging from a bar, with a gold trim
		var b := Rect2(rect.position + Vector2(rect.size.x * 0.28, rect.size.y * 0.18), Vector2(rect.size.x * 0.44, rect.size.y * 0.62))
		draw_rect(Rect2(b.position + Vector2(-3, -2), Vector2(b.size.x + 6, 3)), Color(0.45, 0.4, 0.3))
		draw_rect(b, Color(0.42, 0.14, 0.18) if _zone_of(cur) == 1 else Color(0.12, 0.28, 0.42))
		draw_rect(Rect2(b.position, Vector2(b.size.x, 3)), Color(0.85, 0.66, 0.3))
		draw_rect(Rect2(b.position + Vector2(0, b.size.y - 3), Vector2(b.size.x, 3)), Color(0.85, 0.66, 0.3))


# Floor decoration against a wall: a little moss along the foot of the wall. Low contrast, so the floor stays calm.
func _floor_decor(p: Vector2i, tiles: Dictionary, rect: Rect2) -> void:
	if tiles.get(p + Vector2i(0, -1), ".") != "#":
		return
	if _hash(p) % 3 != 0:
		return
	for k in 4:
		var x := rect.position.x + 6.0 + k * 13.0 + float(_hash(p + Vector2i(k, 0)) % 4)
		draw_rect(Rect2(x, rect.position.y + 4.0, 4, 3), Color(0.35, 0.55, 0.3, 0.45))


# true when no floor-like cell lies within two cells: the wall is deep inside solid rock
func _wall_is_far(p: Vector2i, tiles: Dictionary) -> bool:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if tiles.get(p + Vector2i(dx, dy), "#") != "#":
				return false
	return true


func _room_tint(id: String) -> Color:
	# the side areas each have their own colour: cold for the Glue rooms, rusty for the Metal Cache
	match id:
		"r8":
			return Color(1.0, 0.94, 0.84)
		"r9":
			return Color(1.06, 0.9, 0.82)
		"r10":
			return Color(1.0, 0.92, 0.94)
		"r11":
			return Color(0.94, 0.98, 1.04)
		"r12":
			return Color(0.84, 0.94, 1.08)
		"r13":
			return Color(0.8, 0.9, 1.12)
	# each area gets its own floor colour: crate rooms sand, maze rooms greener, gatehouse violet
	match id:
		"r3", "r4", "r5", "r6":
			return Color(0.9, 1.0, 0.88)
		"r7":
			return Color(0.96, 0.9, 1.06)
	return Color(1, 1, 1)


func _wall_name(p: Vector2i, tiles: Dictionary) -> String:
	var below: bool = tiles.get(p + Vector2i(0, 1), "#") != "#"
	var above: bool = tiles.get(p + Vector2i(0, -1), "#") != "#"
	var west: bool = tiles.get(p + Vector2i(-1, 0), "#") != "#"
	var east: bool = tiles.get(p + Vector2i(1, 0), "#") != "#"
	if below:
		if west and east:
			return "wall_face_we"
		if west:
			return "wall_face_w"
		if east:
			return "wall_face_e"
		return "wall_face"
	if above:
		return "wall_cap"
	return "wall_block"


func _decor_name(p: Vector2i, room_id: String) -> String:
	# small, walkable decoration on plain floor only; never on edges or objects
	if _is_edge(p) or _hash(p) % 13 != 0:
		return ""
	if _zone_of(room_id) == 2:
		return ""  # the flagstones carry their own moss and chips
	match room_id:
		"r3", "r4", "r5", "r6":
			return "decor_grass" if (_hash(p) >> 4) % 2 == 0 else "decor_flower"
	return "decor_pebble"


func _draw_map_tile(p: Vector2i, t: String, rect: Rect2, tiles: Dictionary, tint: Color) -> void:
	var look := "w2_" if _zone_of(cur) == 2 else ""  # each zone has its own stone
	var floor_name := look + "floor%d" % (_hash(p) % 6)
	if t == "j":
		# a bridged gap: two crates jammed into the gap, one over each half of the cell
		_spr(floor_name, rect, tint)
		_spr("crate", rect, tint)
		draw_rect(Rect2(rect.position + Vector2(rect.size.x * 0.5 - 1, 4), Vector2(2, rect.size.y - 8)), Color(0.12, 0.09, 0.07))
		return
	if OVERLAY_TILES.has(t):
		_spr(floor_name, rect, tint)  # overlay images are see-through: the floor goes under them
	match t:
		"#":
			# walls far from any floor are darker, so the eye goes to the playable part of the room
			var wall_tint := tint * (0.7 if _wall_is_far(p, tiles) else 1.0)
			_spr(look + _wall_name(p, tiles), rect, Color(wall_tint.r, wall_tint.g, wall_tint.b, 1.0))
			_wall_decor(p, tiles, rect)
			return
		"p":
			_spr("plate", rect, tint)
		"g":
			if _solved(cur):
				_spr(floor_name, rect, tint)
			else:
				_spr(look + "gate", rect, tint)
		"k":
			_spr("exit" if _bag_solved() else "bagdoor", rect, tint)
		"o":
			_spr("boulder", rect, tint)
		"v":
			_spr("vine", rect, tint)
		"l", "T":
			_spr("log", rect, tint)
		"W":
			_spr("bench", rect, tint)
		"B":
			_spr("bagboard", rect, tint)
		"a":
			# a low arch: crates pass under it; the player never stands on it. The arch itself is drawn over the crate
			# (see _draw_arch), so its posts and lintel show even with a crate on it.
			_spr(floor_name, rect, tint)
		"D":
			# a deep gap: a stone lip, then bands that get darker toward the bottom, so it reads as deeper than a pit
			draw_rect(rect, Color(0.30, 0.28, 0.34), true)
			draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 6)), Color(0.10, 0.09, 0.14), true)
			draw_rect(Rect2(rect.position + Vector2(6, 6), rect.size - Vector2(12, 12)), Color(0.05, 0.05, 0.10), true)
			draw_rect(Rect2(rect.position + Vector2(9, 9), rect.size - Vector2(18, 18)), Color(0.02, 0.02, 0.05), true)
			draw_rect(Rect2(rect.position + Vector2(3, 3), Vector2(rect.size.x - 6, 3)), Color(0.55, 0.52, 0.60), true)
			draw_rect(Rect2(rect.position + Vector2(3, 3), Vector2(3, rect.size.y - 6)), Color(0.45, 0.42, 0.50), true)
		"d":
			_spr("gate", rect, tint)
		"x":
			_spr(look + "exit", rect, tint)
		"w", "u", "~":
			_draw_water(p, t, rect, tiles, tint)
		"V":
			# the wheel spins between its two pictures while the water moves
			_spr("wheel_turn" if water_t < 1.0 and wheel_at == p and int(water_t * 8.0) % 2 == 0 else "wheel", rect, tint)
		"U":
			var spinning: bool = water_t < 1.0 and wheel_at == p
			_spr(("wheel_turn" if int(water_t * 8.0) % 2 == 0 else "wheel") if spinning else "spindle", rect, tint)
		"i":
			_spr("ice", rect, tint)
		"h":
			_spr("pit", rect, tint)
		"L":
			_spr("roll_log", rect, tint)
		"z":
			_spr("laser", rect, tint)
		"s":
			_spr("switch", rect, tint)
		"C":
			_spr(floor_name, rect, tint)
			var opened: bool = collected.has(cur + ":chest")
			_spr("chest_open" if opened else "chest", rect, tint)
			# the item sits above the chest, so the player can read what it holds
			var bob := 0.0 if opened else sin(Time.get_ticks_msec() / 400.0 + p.x) * 1.5
			_draw_icon(ROOMS[cur]["chest"]["item"], Rect2(rect.position + Vector2(13, -2 + bob), Vector2(22, 22)))
		_:
			_spr(floor_name, rect, tint)
			var deco := _decor_name(p, cur)
			if deco != "":
				_spr(deco, rect, tint)
			_floor_decor(p, tiles, rect)
	# shadow along the top of a floor cell that sits under a wall
	if tiles.get(p + Vector2i(0, -1), ".") == "#" and t != "#":
		draw_rect(Rect2(rect.position, Vector2(TILE, 10)), Color(0, 0, 0, 0.26))


# A channel or pool: running water or a dry bed, below a stone lip. A turned wheel fades one into the other.
func _draw_water(p: Vector2i, t: String, rect: Rect2, tiles: Dictionary, tint: Color) -> void:
	var frame := int(Time.get_ticks_msec() / 260.0) % 4
	if t == "~":
		_spr("pool%d" % frame, rect, tint)
	else:
		_spr("bed", rect, tint)
		var full := water_t if t == "w" else 1.0 - water_t
		if full > 0.0:
			_spr("water%d" % frame, rect, Color(tint.r, tint.g, tint.b, full))
	var px := TILE / float(TILE_PX)
	var open := func(d: Vector2i) -> bool: return tiles.get(p + d, "#") in ["w", "u", "~"]
	if not open.call(Vector2i(0, -1)):
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3 * px)), Color(0.20, 0.32, 0.35))
		draw_rect(Rect2(rect.position + Vector2(0, 3 * px), Vector2(rect.size.x, px)), Color(0.08, 0.16, 0.20, 0.7))
	if not open.call(Vector2i(-1, 0)):
		draw_rect(Rect2(rect.position, Vector2(px, rect.size.y)), Color(0.16, 0.27, 0.30))
	if not open.call(Vector2i(1, 0)):
		draw_rect(Rect2(rect.position + Vector2(rect.size.x - px, 0), Vector2(px, rect.size.y)), Color(0.16, 0.27, 0.30))
	if not open.call(Vector2i(0, 1)):
		draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - px), Vector2(rect.size.x, px)), Color(0.62, 0.74, 0.71))


# A low arch: two stone posts down the sides and a lintel across the top. The middle stays open, so a crate under it shows.
func _draw_arch(rect: Rect2) -> void:
	var stone := Color(0.52, 0.49, 0.55)
	var stone_l := Color(0.70, 0.67, 0.74)
	var stone_d := Color(0.30, 0.28, 0.34)
	var w := rect.size.x
	var h := rect.size.y
	var post := w * 0.22
	for x in [rect.position.x, rect.end.x - post]:
		var pr := Rect2(x, rect.position.y + h * 0.12, post, h * 0.88)
		draw_rect(pr, stone)
		draw_rect(Rect2(pr.position, Vector2(post, 4)), stone_l)
		draw_rect(Rect2(pr.position + Vector2(0, pr.size.y - 4), Vector2(post, 4)), stone_d)
	var lintel := Rect2(rect.position.x, rect.position.y, w, h * 0.22)
	draw_rect(lintel, stone)
	draw_rect(Rect2(lintel.position, Vector2(w, 4)), stone_l)
	draw_rect(Rect2(lintel.position + Vector2(0, lintel.size.y - 4), Vector2(w, 4)), stone_d)
	draw_rect(Rect2(rect.position.x + post, rect.position.y + h * 0.22, w - 2 * post, 3), stone_d)
	draw_rect(rect, Color(0.12, 0.10, 0.14), false, 2.0)


# centre of a cell in screen pixels, and the first cell of a room that holds a given tile character
func _cell_centre(p: Vector2i) -> Vector2:
	return ORIGIN + (Vector2(p) + Vector2(0.5, 0.5)) * TILE


func _find_tile(id: String, ch: String) -> Vector2i:
	var rows: Array = ROOMS[id]["rows"]
	for y in rows.size():
		var x := (rows[y] as String).find(ch)
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i(_cols(id) / 2, _rows(id) / 2)


func _room_centre(id: String) -> Vector2i:
	return Vector2i(_cols(id) / 2, _rows(id) / 2)


func _draw_motes(tint: Color) -> void:
	# drifting dust motes for ambience; they never cover the floor for long
	var t := Time.get_ticks_msec() / 1000.0
	var col := Color(1.0, 0.96, 0.8, 0.35)
	if tint.g > tint.r:
		col = Color(0.85, 1.0, 0.8, 0.35)
	elif tint.b > tint.g:
		col = Color(0.9, 0.82, 1.0, 0.35)
	for i in 12:
		var hx := _hash(Vector2i(i, 7))
		var speed := 6.0 + float(i % 3) * 3.0
		var x := ORIGIN.x + float(hx % (_cols() * TILE)) + sin(t + i) * 4.0
		var y := ORIGIN.y + fposmod(float((hx >> 5) % (_rows() * TILE)) - t * speed, float(_rows() * TILE))
		draw_rect(Rect2(x, y, 2, 2), col)


func _draw_icon(item: String, r: Rect2) -> void:
	# icons stay square and centred, so a two-cell item does not stretch its icon
	var f: float = layout().room_factor()
	var art := maxf(1.0, roundf(minf(r.size.x, r.size.y) * f / TILE_PX)) * TILE_PX / f
	_spr_item(item, Rect2(r.get_center() - Vector2(art, art) * 0.5, Vector2(art, art)))


# Horizontal centre of each player frame's drawn pixels (in its 16-pixel cell). Most frames centre at 8; the
# push frames of the west- and east-facing rows sit 1 and 1 pixel off, which made the body jump when a push began.
const FRAME_CENTRE := {"1,3": 7.0, "1,4": 7.0, "2,3": 9.0, "2,4": 9.0}


func _draw_player(center: Vector2, col: int) -> void:
	var row: int = {"S": 0, "W": 1, "E": 2, "N": 3}[facing]
	var centre: float = FRAME_CENTRE.get("%d,%d" % [row, col], 8.0)
	var shift := (8.0 - centre) * (TILE / float(TILE_PX))
	var dest := Rect2(center - Vector2(TILE, TILE) * 0.5 + Vector2(shift, 0), Vector2(TILE, TILE))
	if player_tex != null:
		draw_texture_rect_region(player_tex, dest, Rect2(col * TILE_PX, row * TILE_PX, TILE_PX, TILE_PX))
	else:
		draw_circle(center, 16, Color(0.2, 0.6, 0.35))


# A metal crate: grey steel plate with four rivets and a seam. Drawn in code, so no art file is needed.
func _draw_metal_crate(rect: Rect2) -> void:
	var body := rect.grow(-2)
	var steel := Color(0.56, 0.60, 0.66)
	var edge := Color(0.26, 0.29, 0.34)
	draw_rect(body, steel)
	draw_rect(body, edge, false, 2.0)
	draw_line(body.position + Vector2(0, body.size.y * 0.5), body.position + Vector2(body.size.x, body.size.y * 0.5), edge, 1.0)
	for c in [Vector2(0.18, 0.18), Vector2(0.82, 0.18), Vector2(0.18, 0.82), Vector2(0.82, 0.82)]:
		draw_circle(body.position + body.size * c, 2.0, Color(0.86, 0.88, 0.92))


func _draw() -> void:
	var font := _font()
	var l := layout()
	draw_rect(Rect2(Vector2.ZERO, l.size), Color(0.07, 0.06, 0.10))
	if rooms.is_empty():
		draw_string(font, Vector2(48, 60), "Missing prototype/rooms.json", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, WARN_C)
		return
	if home != "":
		HomeScreen.draw(self, font)
		return
	var r: Dictionary = rooms[cur]
	var tiles: Dictionary = r["tiles"]
	# the room is drawn in 48-unit tiles, scaled so each 16px art pixel is a whole number of screen pixels
	var f: float = l.room_factor()
	draw_set_transform(_room_origin(), 0.0, Vector2(f, f))
	# room frame
	draw_rect(Rect2(ORIGIN - Vector2(8, 8), Vector2(_cols() * TILE + 16, _rows() * TILE + 16)), OUTLINE)

	var tint := _room_tint(cur)
	for p in tiles:
		var rect := Rect2(ORIGIN + Vector2(p) * TILE, Vector2(TILE, TILE))
		_draw_map_tile(p, tiles[p], rect, tiles, tint)
		if tiles[p] == ".":
			# worn stone: a faint patch, darker or lighter, chosen by position; it keeps the floor from looking stamped
			var hv := _hash(p * 3 + Vector2i(1, 2)) % 9
			if hv < 3:
				draw_rect(rect.grow(-6), Color(0.25, 0.18, 0.1, 0.06))
			elif hv == 4:
				draw_rect(rect.grow(-10), Color(1.0, 0.97, 0.9, 0.07))
	_draw_motes(tint)
	Laser.draw(self, rooms[cur])  # the beam, its glow, flicker and sparks (game/laser.gd)

	# vignette: darker edges give the room a lit centre
	# a soft falloff toward the walls: more, fainter steps than before, so the light reads as a pool in the middle
	for i in 16:
		draw_rect(Rect2(ORIGIN + Vector2(i, i), Vector2(_cols() * TILE - 2 * i, _rows() * TILE - 2 * i)), Color(0, 0, 0, 0.035), false, 1.0)

	# dropped items lie on the floor until you walk over them
	for p in floor_items.get(cur, {}):
		_draw_icon(floor_items[cur][p], Rect2(ORIGIN + Vector2(p) * TILE, Vector2(TILE, TILE)).grow(-6))

	for p in r["boxes"]:
		var draw_at := Vector2(p) * TILE
		if box_anim.size() > 0 and box_anim["to"] == p:
			draw_at = Vector2(box_anim["from"]).lerp(Vector2(box_anim["to"]), _ease()) * TILE
		var box_rect := Rect2(ORIGIN + draw_at, Vector2(TILE, TILE))
		if _box_kind(r, p) == "metal":  # a metal crate: grey steel with rivets, so it reads apart from wood
			_draw_metal_crate(box_rect)
			if _wet(tiles[p]):
				draw_rect(Rect2(box_rect.position + Vector2(3, TILE - 9), Vector2(TILE - 6, 9)), Color(0.18, 0.49, 0.64, 0.8))
				draw_rect(Rect2(box_rect.position + Vector2(3, TILE - 9), Vector2(TILE - 6, 3)), Color(0.75, 0.91, 0.93))
		elif _wet(tiles[p]):
			_spr("crate_float", box_rect)
		else:
			_spr("crate_on" if tiles[p] == "p" else "crate", box_rect)

	# a crate that falls into a pit sinks into it: it fades as it moves onto the pit
	if box_anim.size() > 0 and box_anim.get("sink", false):
		var sink_at := Vector2(box_anim["from"]).lerp(Vector2(box_anim["to"]), _ease()) * TILE
		_spr("crate", Rect2(ORIGIN + sink_at, Vector2(TILE, TILE)), Color(1, 1, 1, 1.0 - _ease()))

	# low arches: stone posts and a lintel drawn over the crate, so the arch reads at a glance
	for p in tiles:
		if tiles[p] == "a":
			_draw_arch(Rect2(ORIGIN + Vector2(p) * TILE, Vector2(TILE, TILE)))

	# player: idle, two walk frames, or two push frames while a crate moves
	var col := 0
	if anim_t < 1.0:
		if box_anim.size() > 0:
			col = 3 if _ease() < 0.5 else 4
		else:
			col = 1 if _ease() < 0.5 else 2
	# drawn on whole pixels and on the floor line: no hop, no bob
	var art_px := TILE / float(TILE_PX)
	var pf := (Vector2(player_from).lerp(Vector2(pos), _ease()) * TILE / art_px).round() * art_px
	var nudge := bump_dir * sin(bump_t * PI) * 4.0 if bump_t < 1.0 else Vector2.ZERO
	_draw_player(ORIGIN + pf + Vector2(TILE, TILE) * 0.5 + nudge.round(), col)
	Effects.draw(self)
	draw_set_transform(Vector2.ZERO)
	_draw_sequence_clue(font)

	# play screen: backpack column and bottom bar; the banner fades over the top wall
	if not bp_open:
		PlayHud.draw(self, font)
		PlayHud.prompt(self, font)
	PlayHud.banner(self, font, "%s" % ROOMS[cur]["name"])
	PlayHud.zone_title(self, font, ZONE_NAMES.get(_zone_of(cur), ""))

	if not (bp_open or bag_open or panel_open or menu_open or won) and hover_cell != Vector2i(-1, -1):
		var hinfo := _cell_info(hover_cell)
		if not hinfo.is_empty():
			_draw_tooltip(hinfo, get_viewport().get_mouse_position() + Vector2(18, 18) * l.m)
	if menu_open:
		_draw_workbench(font)
	if pause_open:
		PauseMenu.draw(self, _font(), pause_cursor, pause_view)
	if panel_open:
		_draw_panel(font)
	if bp_open:
		_draw_backpack(font)
	if bag_open:
		_draw_bag(font)
	if won:
		var u := Surface.new(self, l.over_room_origin(), l.m)
		_panel(u, Rect2(170, 220, 672, 110))
		u.draw_string(font, Vector2(186, 296), "ZONE %d COMPLETE" % _zone_of(cur), HORIZONTAL_ALIGNMENT_CENTER, 640, 40, EXIT_C)


func _draw_bp_grid(g, origin: Vector2, cell: float) -> void:
	for y in BP_H:
		for x in BP_W:
			var rr := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
			g.draw_rect(rr, Color(0.16, 0.14, 0.26))
			g.draw_rect(rr, Color(0.36, 0.34, 0.56), false, 1.0)


func _draw_bp_items(g, origin: Vector2, cell: float, font: Font, full: bool) -> void:
	for item in bp_layout.keys():
		var cells: Array = _bp_cells(item)
		var lo := Vector2i(999, 999)
		var hi := Vector2i(-1, -1)
		for c in cells:
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
		var mine := {}
		for c in cells:
			mine[c] = true
		var kind_c: Color = KIND_COL[ITEM_KIND[item]]
		for c in cells:
			# every cell is filled, and overlaps its neighbours by a pixel so the shape reads as one object
			var cellrect := Rect2(origin + Vector2(c) * cell, Vector2(cell, cell))
			g.draw_rect(cellrect.grow(1.0), kind_c.darkened(0.35))
			g.draw_rect(cellrect.grow(-2.0), kind_c)
			var edge: Color = kind_c.darkened(0.6)
			if not mine.has(c + Vector2i(0, -1)):
				g.draw_line(cellrect.position, cellrect.position + Vector2(cell, 0), edge, 2.0)
			if not mine.has(c + Vector2i(0, 1)):
				g.draw_line(cellrect.position + Vector2(0, cell), cellrect.position + Vector2(cell, cell), edge, 2.0)
			if not mine.has(c + Vector2i(-1, 0)):
				g.draw_line(cellrect.position, cellrect.position + Vector2(0, cell), edge, 2.0)
			if not mine.has(c + Vector2i(1, 0)):
				g.draw_line(cellrect.position + Vector2(cell, 0), cellrect.position + Vector2(cell, cell), edge, 2.0)
		# the item is drawn once, across all the cells of its shape (a three-cell saw is a long saw)
		var box := Rect2(origin + Vector2(lo) * cell, Vector2(hi - lo + Vector2i(1, 1)) * cell).grow(-2)
		g.draw_texture_rect(item_tex.get(item, placeholder_tex), box, false)
		var count := int(inv.get(item, 0))
		if count > 1:
			g.draw_string(font, box.position + Vector2(box.size.x - 22, 12), "x%d" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT_C)
		if (item == "saw" or item == "pyre") and _saw_powered():
			# a glow on the saw and the crystal that powers it while they touch
			for c in cells:
				g.draw_rect(Rect2(origin + Vector2(c) * cell, Vector2(cell, cell)).grow(-1), Color(1.0, 0.85, 0.3, 0.9), false, 3.0)
		if item == bp_sel:
			g.draw_rect(Rect2(origin + Vector2(lo) * cell, Vector2(hi - lo + Vector2i(1, 1)) * cell).grow(-1), Color.WHITE, false, 2.0)


func _draw_bp_drag(g, origin: Vector2, cell: float) -> void:
	if drag_item == "":
		return
	var l: Dictionary = bp_layout[drag_item]
	var cells := _bp_cells_for(drag_item, drag_target, int(l["rot"]), bool(l.get("flip", false)))
	var ok := _bp_fits(drag_item, cells)
	var tint := Color(0.3, 1.0, 0.4, 0.45) if ok else Color(1.0, 0.25, 0.25, 0.45)
	for c in cells:
		g.draw_rect(Rect2(origin + Vector2(c) * cell, Vector2(cell, cell)), tint)


func _draw_workbench(font: Font) -> void:
	CraftScreens.workbench(self, font)
func _draw_bag(font: Font) -> void:
	CraftScreens.bag(self, font)
func _draw_backpack(font: Font) -> void:
	BackpackScreen.draw(self, font)


# Shortens text with an ellipsis so it never runs past its column (long item names used to overlap).
func _fit_text(font: Font, text: String, size: int, max_w: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
		return text
	var out := text
	while out.length() > 1 and font.get_string_size(out + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		out = out.substr(0, out.length() - 1)
	return out + "..."


# ---------- readability: hover tooltips and the inspect key (text lives in game/descriptions.json) ----------

func _room_cell_at(mouse: Vector2) -> Vector2i:
	var local: Vector2 = (mouse - _room_origin()) / float(layout().tile)
	var c := Vector2i(floori(local.x), floori(local.y))
	if c.x < 0 or c.y < 0 or c.x >= _cols() or c.y >= _rows():
		return Vector2i(-1, -1)
	return c


# What a cell holds, as a description entry: a dropped item, a crate, or the tile. {} when there is nothing to say.
func _cell_info(p: Vector2i) -> Dictionary:
	if floor_items.get(cur, {}).has(p):
		return Describe.entry("items", floor_items[cur][p])
	var r: Dictionary = rooms[cur]
	if r["boxes"].has(p):
		return Describe.entry("boxes", "metal" if _box_kind(r, p) == "metal" else ("fused" if _box_kind(r, p) == "fused" else "crate"))
	var t: String = r["tiles"].get(p, ".")
	if t == ".":
		return {}
	return Describe.entry("tiles", t)


# Inspect (C): the cell under you, or else the cell you face.
func _inspect() -> void:
	var info := _cell_info(pos)
	if info.is_empty():
		info = _cell_info(pos + DIR_VEC[facing])
	if info.is_empty():
		_show("Nothing to inspect here.")
		return
	var text: String = "%s. %s" % [info.get("name", ""), info.get("line", "")]
	if info.get("nudge", "") != "":
		text += " " + info["nudge"]
	_show(text)


func _draw_tooltip(info: Dictionary, at: Vector2) -> void:
	# the same stone frame, text colours and line spacing as the item card
	if info.is_empty():
		return
	var font := _font()
	var w := 300.0
	var name_s: String = info.get("name", "")
	var line_s: String = info.get("line", "")
	var nudge_s: String = info.get("nudge", "")
	var lines := PlayHud.wrap_lines(font, line_s, w, 16).size()
	var nudge_lines := PlayHud.wrap_lines(font, nudge_s, w, 16).size() if nudge_s != "" else 0
	var h := 40.0 + lines * 16 * PlayHud.LEADING + nudge_lines * 16 * PlayHud.LEADING + (12.0 if nudge_lines > 0 else 0.0) + 14.0
	var l := layout()
	var box := Rect2(Vector2.ZERO, Vector2(w + 24.0, h))
	var spare: Vector2 = l.size - box.size * l.m - Vector2(4, 4)
	var u := Surface.new(self, at.clamp(Vector2(4, 4), spare.max(Vector2(4, 4))).floor(), l.m)
	PlayHud.frame(u, box, ui_stone)
	PlayHud.paragraph(u, font, box.position + Vector2(14, 30), name_s, w, 16, Color(0.93, 0.77, 0.38), 1)
	PlayHud.paragraph(u, font, box.position + Vector2(14, 56), line_s, w, 16, Color(0.94, 0.92, 0.88), 4)
	if nudge_s != "":
		PlayHud.paragraph(u, font, box.position + Vector2(14, 56 + lines * 16 * PlayHud.LEADING + 12.0), nudge_s, w, 16, Color(0.78, 0.75, 0.86), 3)