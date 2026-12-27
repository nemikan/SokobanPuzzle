extends SceneTree
## Headless check: plays each craft route through the real game code and reports whether the zone is won.
## Crate rooms replay the solver's verified solutions. Chests are opened by applying each room's stored
## light-panel solution. Everything else is walked with a breadth-first planner over the current room.
## Run: Godot --headless --path . -s res://prototype/selftest.gd
## The two halves can run at the same time: add "-- routes" or "-- checks". With neither, everything runs.

const ZONE := preload("res://prototype/zone.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")
const HomeScreen := preload("res://prototype/game/home_screen.gd")
const TRACE := false

var ran := false
var solutions := {}
var chest_solutions := {}
var failures: Array = []


func load_solutions() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))
	data.merge(JSON.parse_string(FileAccess.get_file_as_string("res://prototype/side_rooms.json")))
	data.merge(JSON.parse_string(FileAccess.get_file_as_string("res://prototype/zone2_rooms.json")))
	data.merge(JSON.parse_string(FileAccess.get_file_as_string("res://prototype/wild_rooms.json")))
	for id in data:
		if data[id]["solution"] != null:
			solutions[id] = data[id]["solution"]
		if data[id]["chest"].has("solution"):
			chest_solutions[id] = data[id]["chest"]["solution"]


# Presses keys the way a player does: N S W E move or turn, U uses the thing faced (a wheel), and a digit uses that tool.
func play_keys(z, keys: String) -> void:
	for k in keys:
		if ZONE.DIR_VEC.has(k):
			z._move(k)
		elif k == "U":
			z._interact()
		else:
			z._use_tool(ZONE.USE_TOOLS[(int(k) + 9) % 10])


# A new game standing at a room's spawn cell with the given tools.
func in_room(id: String, tools: Array = []) -> Object:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = id
	z.pos = z.ROOMS[id]["spawn"]
	for t in tools:
		z.inv[t] = 1
	return z


func plan(z, goal: Vector2i) -> Array:
	# breadth-first search over the current room; the goal may be a gap or an object's neighbour. A step is a direction,
	# or "U" and a direction: turn the wheel on that side. The third coordinate says whether the water is swapped.
	var room: Dictionary = z.rooms[z.cur]
	var now := {"tiles": room["tiles"], "boxes": room["boxes"]}
	var swapped := {"tiles": room["tiles"].duplicate(), "boxes": room["boxes"]}
	var wheels := {}
	for p in room["tiles"]:
		var t: String = room["tiles"][p]
		if t == "w" or t == "u":
			swapped["tiles"][p] = "u" if t == "w" else "w"
		elif t == "V" or (t == "U" and int(z.inv.get("handle", 0)) > 0):
			wheels[p] = true
	var start := Vector3i(z.pos.x, z.pos.y, 0)
	var prev := {start: null}
	var queue: Array = [start]
	while not queue.is_empty():
		var at: Vector3i = queue.pop_front()
		var p := Vector2i(at.x, at.y)
		if p == goal:
			var moves: Array = []
			var c := at
			while prev[c] != null:
				var pr: Dictionary = prev[c]
				moves.push_front(pr["dir"])
				c = pr["from"]
			return moves
		for d in ZONE.DIR_VEC:
			var n: Vector2i = p + ZONE.DIR_VEC[d]
			if wheels.has(n) and not room["tiles"][p] in ["w", "u"]:
				var turned := Vector3i(p.x, p.y, 1 - at.z)
				if not prev.has(turned):
					prev[turned] = {"from": at, "dir": "U" + d}
					queue.append(turned)
				continue
			var to := Vector3i(n.x, n.y, at.z)
			if prev.has(to):
				continue
			if n != goal:
				if z._is_edge(n) or not z._can_stand(swapped if at.z else now, n):
					continue
			prev[to] = {"from": at, "dir": d}
			queue.append(to)
	return []


# Plays the steps of plan().
func follow(z, moves: Array) -> void:
	for d in moves:
		z._move(d[-1])
		if d.length() == 2:
			z._interact()


func goto_cell(z, goal: Vector2i) -> bool:
	if z.pos == goal:
		return true
	var moves := plan(z, goal)
	if moves.is_empty():
		failures.append("no path in %s from %s to %s" % [z.cur, z.pos, goal])
		return false
	follow(z, moves)
	return true


func object_cell(z, ch: String) -> Vector2i:
	var tiles: Dictionary = z.rooms[z.cur]["tiles"]
	for p in tiles:
		if tiles[p] == ch:
			return p
	return Vector2i(-1, -1)


func _dir_of(v: Vector2i) -> String:
	for d in ZONE.DIR_VEC:
		if ZONE.DIR_VEC[d] == v:
			return d
	return "E"


func stand_next_to(z, ch: String) -> bool:
	# walk to an open cell beside the object and face it
	var o := object_cell(z, ch)
	if o.x < 0:
		failures.append("no object %s in %s" % [ch, z.cur])
		return false
	var room: Dictionary = z.rooms[z.cur]
	for d in ZONE.DIR_VEC:
		var n: Vector2i = o + -ZONE.DIR_VEC[d]
		# a drained channel counts, as plan() can turn the wheels
		if z._is_edge(n) or not (z._can_stand(room, n) or room["tiles"].get(n, "#") in ["w", "u"]):
			continue
		if z.pos != n and plan(z, n).is_empty():
			continue
		if not goto_cell(z, n):
			return false
		z._move(_dir_of(o - n))
		return true
	failures.append("cannot reach object %s in %s" % [ch, z.cur])
	return false


# Plays the open obstacle mini-game with its stored solution.
func finish_game(z) -> bool:
	if z.play.is_empty():
		return true
	for entry in z.play["board"]["solution"]:
		z.ObstaclePanel.move(z, entry)
	if not z.play.is_empty():
		failures.append("the %s game in %s is not finished by its solution" % [z.play["kind"], z.cur])
		return false
	return true


# From one side of a forest area to the other with one tool, walking and pressing keys like a player.
# Each entry: the cell to stand on, the way to face. The last cell is on the far side.
const CROSSING := {
	"saw": [[Vector2i(17, 14), "N"]],
	"tether": [[Vector2i(20, 13), "N"]],
	"ladder": [[Vector2i(30, 14), "N"], [Vector2i(30, 7), "N"]],
	"hammer": [[Vector2i(15, 17), "E"], [Vector2i(21, 17), "E"]],
	"cutter": [[Vector2i(16, 7), "E"]],
	"torch": [[Vector2i(14, 11), "E"]],
}
const CROSSING_BACK := {
	"saw": [[Vector2i(23, 6), "S"]],
	"tether": [[Vector2i(20, 7), "S"]],
	"ladder": [[Vector2i(30, 5), "S"], [Vector2i(30, 12), "S"]],
	"hammer": [[Vector2i(23, 17), "W"], [Vector2i(17, 17), "W"]],
	"cutter": [[Vector2i(18, 7), "W"]],
	"torch": [[Vector2i(26, 11), "W"]],
}


func cross(z, tool: String, back: bool = false) -> bool:
	for at in (CROSSING_BACK if back else CROSSING)[tool]:
		if not goto_cell(z, at[0]):
			return false
		z._move(at[1])
		z._use_tool(tool)
		if not finish_game(z):
			return false
	return true


func run_step(z, step: String) -> bool:
	if step.begins_with("solve:"):
		# a stored solution starts at the room's spawn cell
		var rid: String = step.substr(6)
		if z.cur != rid or not goto_cell(z, z.ROOMS[rid]["spawn"]):
			failures.append("%s not at its spawn" % rid)
			return false
		play_keys(z, solutions[rid])
		return true
	if step.begins_with("check:"):
		# the room's crate puzzle must read as solved in the game itself
		var rid: String = step.substr(6)
		if not z._solved(rid):
			failures.append("%s crate puzzle not solved by its solution" % rid)
			return false
		return true
	if step == "chest":
		# open this room's chest: stand beside it, interact, then press its solution on the light panel
		if not stand_next_to(z, "C"):
			return false
		z._interact()
		for i in chest_solutions[z.cur]:
			z._panel_press(i)
		if z.panel_open:
			failures.append("panel in %s did not open the chest" % z.cur)
			return false
		return true
	if step.begins_with("goto:"):
		var parts := step.substr(5).split(",")
		return goto_cell(z, Vector2i(int(parts[0]), int(parts[1])))
	if step.begins_with("door:"):
		# walk to the cell in front of a doorway and face it
		var side: String = step.substr(5)
		if not goto_cell(z, z._gap(z.cur, side) - ZONE.DIR_VEC[side]):
			return false
		z._move(side)
		return true
	if step.begins_with("gap:"):
		var d: String = step.substr(4)
		var before: String = z.cur
		var goal: Vector2i = z._gap(z.cur, d)
		var moves := plan(z, goal)
		if moves.is_empty():
			failures.append("no path to gap %s in %s" % [d, z.cur])
			return false
		follow(z, moves)
		if z.cur == before and not z.won:
			z._move(d)
		if z.cur == before and not z.won:
			failures.append("could not pass gap %s in %s (pos %s)" % [d, z.cur, z.pos])
			return false
		return true
	if step.begins_with("obj:"):
		return stand_next_to(z, step.substr(4))
	if step.begins_with("face:"):
		z._move(step.substr(5))
		return true
	if step == "I":
		z._interact()
		return true
	if step.begins_with("C"):
		z._craft(int(step.substr(1)))
		z.menu_open = false
		return true
	if step.begins_with("T"):
		var tool_names := {"T1": "hammer", "T2": "saw", "T3": "cutter"}
		z._use_tool(tool_names[step])
		return finish_game(z)
	if step.begins_with("BAG:"):
		# BAG:tool:rot:x,y
		var parts := step.split(":")
		var tool: String = parts[1]
		var rot := int(parts[2])
		var xy := parts[3].split(",")
		z._bag_select(tool)
		for i in rot:
			z._bag_rotate()
		z.bag_cursor = Vector2i(int(xy[0]), int(xy[1]))
		z._bag_place()
		return true
	if step == "BAGCLOSE":
		z.bag_open = false
		return true
	# new tool routes only. Lodestone parts have no chest yet, so the route grants one (test-only).
	if step.begins_with("U:"):
		z._use_tool(step.substr(2))
		return finish_game(z)
	if step.begins_with("cross:"):
		return cross(z, step.substr(6))
	if step.begins_with("grant:"):
		var item: String = step.substr(6)
		z.inv[item] = int(z.inv.get(item, 0)) + 1
		return true
	if step.begins_with("dir:"):
		z.facing = step.substr(4)
		return true
	if step.begins_with("inject:"):
		# test-only: place a crate on an open cell of the current room
		var xy := step.substr(7).split(":")[0].split(",")
		var kind: Variant = "metal" if step.ends_with(":metal") else true
		z.rooms[z.cur]["boxes"][Vector2i(int(xy[0]), int(xy[1]))] = kind
		return true
	if step.begins_with("expect_box:") or step.begins_with("expect_empty:"):
		var want_box := step.begins_with("expect_box:")
		var xy := step.substr(step.find(":") + 1).split(",")
		var has: bool = z.rooms[z.cur]["boxes"].has(Vector2i(int(xy[0]), int(xy[1])))
		if has != want_box:
			failures.append("%s %s crate at %s" % [z.cur, "no" if want_box else "unexpected", xy])
			return false
		return true
	failures.append("unknown step %s" % step)
	return false


func run_route(label: String, steps: Array, expect_win: bool = true) -> void:
	if OS.get_cmdline_user_args().has("checks"):
		return
	failures.clear()
	var z = ZONE.new()
	root.add_child(z)
	for step in steps:
		var ok_step := run_step(z, step)
		if TRACE:
			print("  %s -> %s room=%s pos=%s msg=%s" % [step, ok_step, z.cur, z.pos, z.message])
		if not ok_step:
			break
	var ok: bool = z.won and failures.is_empty()
	var status := "WON" if ok else "FAILED"
	if not expect_win:
		status = "AS EXPECTED (not won)" if not ok else "UNEXPECTED WIN"
	print("%s: %s room=%s pos=%s inv=%s aug_saw=%s %s" % [label, status, z.cur, z.pos, z.inv, z.aug_saw, failures])
	z.queue_free()


func _process(_delta: float) -> bool:
	if ran:
		return false
	ran = true
	load_solutions()
	# saves go to a test folder only: the player's own save is never read or written here
	# one folder per run: two selftests at once would otherwise overwrite each other's saves
	SaveGame.dir = "user://test_saves_%d" % OS.get_process_id()
	SaveGame.prompt_on_start = false
	_clear_saves()
	# Every chest is opened on the way: r0, r1, r2 and r3 are on the main chain.
	var common: Array = [
		"solve:r0", "chest", "gap:E",
		"solve:r1", "chest", "gap:S",
		"solve:r2", "chest", "gap:E",
		"solve:r3", "chest",
	]
	# The axe crosses the river to the North Pass and back.
	var pass_and_back: Array = ["gap:N", "cross:saw", "gap:N", "solve:r4", "chest", "gap:S", "gap:S"]

	# Zone 2, the Waterworks. Each bag-board tool opens its own way from the Valve Hall to the Deep Sluice.
	var hall: Array = ["solve:r15", "gap:E", "solve:r16", "gap:E", "solve:r17", "chest"]
	var last: Array = ["gap:E", "solve:r21", "gap:E"]
	var by_hammer: Array = hall + ["door:N", "T1", "gap:N", "solve:r18", "chest"] + last
	var by_saw: Array = hall + ["door:S", "T2", "gap:S", "solve:r20", "chest"] + last
	var by_cutter: Array = hall + ["door:E", "T3", "gap:E", "solve:r19", "chest"] + last

	var hammer: Array = common + [
		"obj:W", "I", "C0", "gap:E", "solve:f2", "chest", "cross:hammer", "gap:E", "gap:N",
		"door:N", "T1", "gap:N",
		"solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("hammer", hammer + by_hammer)

	var saw: Array = common + ["obj:W", "I", "C1"] + pass_and_back + [
		"gap:S", "solve:r6", "check:r6",
		"door:S", "T2", "gap:S",
		"solve:r7", "chest", "obj:B", "I", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("saw", saw + by_saw)

	var cutter: Array = common + [
		"gap:S", "solve:r6", "chest", "gap:N", "obj:W", "I", "C2", "gap:E", "cross:cutter", "gap:E", "solve:r5", "chest",
		"door:E", "T3", "gap:E",
		"solve:r7", "chest", "obj:B", "I", "BAG:cutter:0:3,1", "BAGCLOSE", "gap:E",
	]
	run_route("cutter", cutter + by_cutter)

	# Two-tool combinations. Shafts: 2. Heads: 1. Ropes: 1.
	var hammer_saw: Array = common + [
		"obj:W", "I", "C0", "C1", "gap:N", "solve:f1", "chest", "cross:saw", "gap:N",
		"door:N", "T1", "gap:N",
		"solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("hammer+saw", hammer_saw + by_saw)
	var saw_hammer: Array = common + [
		"obj:W", "I", "C1", "C0", "gap:N", "cross:saw", "gap:N",
		"door:N", "T1", "gap:N",
		"solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("saw+hammer (saw crafted first)", saw_hammer + by_hammer)
	# One blade: once it is in an axe there is none left for a sickle.
	var one_blade: Array = common + ["obj:W", "I", "C1", "gap:S", "solve:r6", "chest", "C2"]
	run_route("axe+sickle", one_blade, false)

	# The Storeroom's rope is the second way past the r6 log (Grapple) and the r4 boulder (Rope Ladder).
	var tether: Array = common + [
		"obj:W", "I", "C0", "gap:S", "solve:r6", "check:r6",
		"chest", "C3", "door:S", "U:tether", "gap:S",
		"solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("tether (hammer for the bag)", tether + hall + ["door:E", "U:tether", "gap:E", "solve:r19", "chest"] + last)
	var ladder: Array = common + [
		"obj:W", "I", "C0", "C4", "gap:N", "cross:ladder", "gap:N", "door:N", "U:ladder", "gap:N",
		"solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("ladder (hammer for the bag)", ladder + hall + ["door:S", "U:ladder", "gap:S", "solve:r20", "chest"] + last)

	# Lodestone: no iron crate exists in the rooms yet, so these check the crate effect in r0 and do not win.
	var magnet: Array = ["grant:lodestone", "grant:glove", "C5", "goto:2,1", "dir:E", "inject:4,1:metal", "U:magnet", "expect_box:3,1", "expect_empty:4,1"]
	run_route("magnet (crate effect only)", magnet, false)
	var repulsor: Array = ["grant:lodestone", "grant:shield", "C6", "goto:2,1", "dir:E", "inject:3,1:metal", "U:repulsor", "expect_box:4,1", "expect_empty:3,1"]
	run_route("repulsor (crate effect only)", repulsor, false)
	if OS.get_cmdline_user_args().has("routes"):
		_remove_test_folder()
		return true
	backpack_checks()
	old_save_checks()
	wild_checks()
	ring_checks()
	log_checks()
	water_checks()
	zone_two_checks()
	side_checks()
	motion_checks()
	lodestone_replays()
	east_thicket_checks()
	north_pass_checks()
	oil_checks()
	doorway_checks()
	arch_checks()
	glue_checks()
	glue_route_checks()
	gust_checks()
	island_checks()
	describe_checks()
	hint_checks()
	hero_checks()
	save_checks()
	panel_checks()
	gamepad_checks()
	hero_sheet_checks()
	layout_checks()
	return true


# Walks out of a room by the doorway in the middle of a side.
func leave(z, id: String, side: String) -> void:
	z.cur = id
	z.pos = z._gap(id, side) - ZONE.DIR_VEC[side]
	z._move(side)


# The side rooms, through the real game code: each doorway leads where it should, the stored solution works with the
# right tool, and the chest gives its reward. (tools/build_rooms.py proves that they cannot be done without the tool.)
func log_checks() -> void:
	for link in [["r5", "S", "r8", "N"], ["r4", "W", "r9", "E"], ["r0", "W", "r10", "E"], ["r12", "W", "r13", "E"], ["r13", "S", "r14", "N"]]:
		var z = in_room(link[0])
		leave(z, link[0], link[1])
		_check("%s %s leads into %s" % [link[0], link[1], link[2]], z.cur == link[2] and z.pos == z._gap(link[2], link[3]) - ZONE.DIR_VEC[link[3]], "in %s at %s" % [z.cur, z.pos])
		z.queue_free()
	for side in [["r8", [], "shaft"], ["r9", ["repulsor"], "head"], ["r10", ["magnet"], "hook"], ["r13", ["glue"], "feather"], ["r14", ["gale"], "lodestone"]]:
		var id: String = side[0]
		var z = in_room(id, side[1])
		play_keys(z, solutions[id])
		_check("%s is solved by its stored keys" % id, z.cur == id and z._solved(id))
		failures.clear()
		run_step(z, "chest")
		_check("the %s chest gives its %s" % [id, side[2]], int(z.inv.get(side[2], 0)) == 1, str(failures))
		z.queue_free()
	var zl = in_room("r8")
	play_keys(zl, solutions["r8"])
	_check("the log fell into the Log Gap's pits, which are floor now", zl.rooms["r8"]["pieces"].is_empty() and zl.rooms["r8"]["tiles"][Vector2i(9, 5)] == "." and zl.rooms["r8"]["tiles"][Vector2i(10, 5)] == ".")
	zl.queue_free()


# Metal crates and the backpack drag.
# Water, one rule at a time, in a small made-up room.
func _water_room(rows: Array, pos: Vector2i, facing: String = "E") -> Object:
	var z = in_room("r15")
	z.ROOMS["r15"] = z.ROOMS["r15"].duplicate(true)
	z.ROOMS["r15"].merge({"rows": rows, "w": (rows[0] as String).length(), "h": rows.size(), "spawn": pos, "gale": 1, "glue": 1}, true)
	z.rooms["r15"] = z._fresh_room("r15")
	z.pos = pos
	z.facing = facing
	return z


func water_checks() -> void:
	var z = _water_room(["#########", "#.b.wu..#", "#...V...#", "#...U...#", "#########"], Vector2i(1, 1))
	var tiles := func(p: Vector2i) -> String: return z.rooms["r15"]["tiles"][p]
	var boxes := func(p: Vector2i) -> bool: return z.rooms["r15"]["boxes"].has(p)
	z._move("E")
	z._move("E")
	_check("a crate pushed into a flooded channel floats there", boxes.call(Vector2i(4, 1)) and z.pos == Vector2i(3, 1))
	z._move("E")
	_check("the player steps onto the floating crate and does not push it", z.pos == Vector2i(4, 1) and boxes.call(Vector2i(4, 1)))
	z._move("S")
	z._interact()
	_check("a wheel does not turn while the player stands in a channel", tiles.call(Vector2i(4, 1)) == "w")
	z._move("W")
	z._move("S")
	z._move("E")
	z._interact()
	_check("a wheel drains the full channel and fills the dry one", tiles.call(Vector2i(4, 1)) == "u" and tiles.call(Vector2i(5, 1)) == "w")
	z._undo()
	_check("undo brings the water back", tiles.call(Vector2i(4, 1)) == "w" and tiles.call(Vector2i(5, 1)) == "u")
	z._interact()
	z._move("N")
	z._move("E")
	_check("a crate in a drained channel is pushed like any other", z.pos == Vector2i(4, 1) and boxes.call(Vector2i(5, 1)))
	z.pos = Vector2i(3, 3)
	z._move("E")
	z._interact()
	_check("a bare spindle does nothing without the Valve Wheel", tiles.call(Vector2i(4, 1)) == "u")
	z.inv["handle"] = 1
	z._interact()
	_check("the Valve Wheel turns a bare spindle", tiles.call(Vector2i(4, 1)) == "w")
	z._reset_room()
	_check("a room reset puts the water and the crate back", tiles.call(Vector2i(4, 1)) == "w" and boxes.call(Vector2i(2, 1)))
	z.queue_free()

	var g = _water_room(["#########", "#.~b~.~.#", "#..bb...#", "#.~m.m~.#", "#########"], Vector2i(1, 1))
	g._move("E")
	_check("nobody walks into open water", g.pos == Vector2i(1, 1))
	for t in ["gale", "glue", "repulsor", "magnet"]:
		g.inv[t] = 1
	g._use_tool("gale")
	_check("a gust crosses water and moves a crate into it", g.rooms["r15"]["boxes"].has(Vector2i(4, 1)) and g.rooms["r15"]["tiles"][Vector2i(4, 1)] == "~")
	g.pos = Vector2i(4, 3)
	g.facing = "E"
	g._use_tool("repulsor")
	_check("the Repel Shield shoves a metal crate into water as a step", g._can_stand(g.rooms["r15"], Vector2i(6, 3)))
	g.rooms["r15"]["tiles"][Vector2i(2, 3)] = "~"
	g.pos = Vector2i(1, 3)
	g._use_tool("magnet")
	_check("the Magnet Glove pulls a metal crate into water as a step", g._can_stand(g.rooms["r15"], Vector2i(2, 3)))
	g.rooms["r15"]["tiles"][Vector2i(5, 2)] = "~"
	g.rooms["r15"]["tiles"][Vector2i(6, 2)] = "~"
	g.pos = Vector2i(2, 2)
	g._use_tool("glue")
	g._move("E")
	g._move("E")
	_check("a fused crate goes into water and floats as a raft of two", g.rooms["r15"]["boxes"].has(Vector2i(5, 2)) and g.rooms["r15"]["boxes"].has(Vector2i(6, 2)) and g.pos == Vector2i(4, 2), str(g.pos))
	g._move("E")
	g._move("E")
	g._move("E")
	_check("the player crosses on the raft", g.pos == Vector2i(7, 2), str(g.pos))
	g.queue_free()


# Zone 2 as a whole: its chests that wait for a tool, the backtrack with the Valve Wheel, and a save in mid-puzzle.
func zone_two_checks() -> void:
	for tool in ["magnet", "repulsor"]:
		failures.clear()
		var z = in_room("r16", [tool])
		play_keys(z, solutions["r16"])
		var ok := goto_cell(z, Vector2i(18, 10) if tool == "magnet" else Vector2i(10, 10))
		z._move("W" if tool == "magnet" else "E")
		z._use_tool(tool)
		ok = ok and run_step(z, "chest")
		_check("the %s opens its own way to the Stepping Stones chest" % ZONE.ITEM_NAMES[tool], ok and z.inv.get("shaft", 0) == 1, str(failures))
		z.queue_free()
	failures.clear()
	var b = in_room("r15", ["handle"])
	play_keys(b, solutions["r15"])
	_check("the Valve Wheel opens the Spillway chest", run_step(b, "chest") and b.inv.get("rope", 0) == 1, str(failures))
	_check("and the player can walk back out of it", goto_cell(b, Vector2i(1, 5)) and goto_cell(b, Vector2i(19, 5)), str(failures))
	b.queue_free()
	var a = in_room("r17")
	var keys: String = solutions["r17"]
	play_keys(a, keys.substr(0, keys.length() / 2))
	SaveGame.write(a, 0)
	var c = ZONE.new()
	root.add_child(c)
	var err := SaveGame.load_slot(c, 0)
	play_keys(c, keys.substr(keys.length() / 2))
	_check("a save in the middle of a water puzzle loads and can be finished", err == "" and c._solved("r17"), err)
	SaveGame.delete_slot(0)
	a.queue_free()
	c.queue_free()


func side_checks() -> void:
	# the Magnet Glove pulls a metal crate two cells away one cell closer
	var z4 = in_room("r9", ["magnet"])
	z4.rooms["r9"]["boxes"] = {Vector2i(15, 3): "metal"}
	z4.pos = Vector2i(15, 5)
	z4.facing = "N"
	z4._use_tool("magnet")
	_check("the Magnet Glove pulls the metal crate toward the player", z4.rooms["r9"]["boxes"].has(Vector2i(15, 4)))
	z4.queue_free()

	# a metal crate cannot be pushed by hand: the player stays put and the crate stays
	var zm = ZONE.new()
	root.add_child(zm)
	zm.cur = "r9"
	zm.rooms["r9"] = zm._fresh_room("r9")
	zm.rooms["r9"]["boxes"] = {Vector2i(15, 4): "metal"}
	zm.pos = Vector2i(15, 5)
	zm._move("N")
	_check("a metal crate cannot be pushed by hand", zm.pos == Vector2i(15, 5) and zm.rooms["r9"]["boxes"].get(Vector2i(15, 4)) == "metal")
	zm.queue_free()

	# mouse drag in the backpack: a drop on free cells moves the item, a drop on another item sends it back
	var zb = ZONE.new()
	root.add_child(zb)
	zb.bp_layout = {"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false},
		"lodestone": {"origin": Vector2i(5, 5), "rot": 0, "flip": false}}
	zb.inv = {"shaft": 1, "lodestone": 1}
	zb.drag_item = "shaft"
	zb.drag_from = Vector2i(0, 0)
	zb.drag_grab = Vector2i(0, 0)
	zb._bp_end_drag(Vector2i(3, 3))
	_check("a drag onto free cells moves the item", zb.bp_layout["shaft"]["origin"] == Vector2i(3, 3))
	zb.drag_item = "shaft"
	zb.drag_from = Vector2i(3, 3)
	zb.drag_grab = Vector2i(0, 0)
	zb._bp_end_drag(Vector2i(5, 5))
	_check("a drag onto an item that makes nothing sends it back", zb.bp_layout["shaft"]["origin"] == Vector2i(3, 3))
	# a drop onto the head makes the hammer: both parts are used up and the hammer is held
	zb.bp_layout["lodestone"]["origin"] = Vector2i(8, 8)
	zb.bp_layout["head"] = {"origin": Vector2i(5, 5), "rot": 0, "flip": false}
	zb.inv["head"] = 1
	zb.drag_item = "shaft"
	zb.drag_from = Vector2i(3, 3)
	zb.drag_grab = Vector2i(0, 0)
	zb._bp_end_drag(Vector2i(5, 5))
	_check("a drop onto the head combines them into the hammer", int(zb.inv.get("hammer", 0)) == 1 and int(zb.inv.get("shaft", 0)) == 0 and int(zb.inv.get("head", 0)) == 0)
	zb.queue_free()


# Motion checks: the drawn position of the player and of a pushed crate, sampled each frame of a held walk and a
# push, in the real zone code. Steps must be even, with no frame that stands still between two cells.
func motion_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r0"
	z.pos = Vector2i(8, 5)
	z.anim_t = 1.0
	var xs: Array = []
	for step in 3:
		z._move("E")
		var frames := 0
		while z.anim_t < 1.0 and frames < 60:
			z._process(1.0 / 60.0)
			xs.append(roundf(lerpf(float(z.player_from.x), float(z.pos.x), z._ease()) * z.TILE))
			frames += 1
	var steps_even := true
	var still := false
	var first := true
	var last := 0.0
	# the last frame of a step is only a fraction of a frame long, so it moves less; it is skipped
	for i in range(1, xs.size()):
		var d: float = xs[i] - xs[i - 1]
		if absf(d) < 2.0 * z.TILE / 48.0:
			continue
		if first:
			last = d
			first = false
		elif absf(d - last) > 1.0 * z.TILE / 48.0:  # the tolerance is in 48px tiles; scale it to the current tile size
			steps_even = false
	for i in range(1, xs.size()):
		if xs[i] == xs[i - 1] and i % 8 != 0:
			still = true
	_check("a held walk moves at one speed, frame to frame", steps_even, "deltas %s" % str(xs))
	_check("a held walk never stands still between cells", not still)
	z.queue_free()

	# a crate pushed ahead of the player moves in step with the player
	var zc = ZONE.new()
	root.add_child(zc)
	zc.cur = "r0"
	zc.pos = Vector2i(8, 5)
	zc.rooms["r0"]["boxes"] = {Vector2i(9, 5): true}
	zc.anim_t = 1.0
	zc.facing = "E"
	zc._move("E")
	var cx: Array = []
	var frames2 := 0
	while zc.anim_t < 1.0 and frames2 < 60:
		zc._process(1.0 / 60.0)
		var from_x: float = float(zc.box_anim["from"].x)
		var to_x: float = float(zc.box_anim["to"].x)
		cx.append(roundf(lerpf(from_x, to_x, zc._ease()) * zc.TILE))
		frames2 += 1
	var crate_even := true
	for i in range(1, cx.size()):
		var d: float = cx[i] - cx[i - 1]
		if absf(d) < 2.0 * zc.TILE / 48.0:
			continue  # the last, fractional frame
		if absf(d - (cx[1] - cx[0])) > 1.0 * zc.TILE / 48.0:
			crate_even = false
	_check("a pushed crate moves at the player's speed", cx.size() > 2 and crate_even, "deltas %s" % str(cx))
	zc.queue_free()


# Lodestone replays through the real game: the route to the Gatehouse door, the shaft and rope touching in the
# backpack, then the Magnet Glove (Pit Pull) or the Repel Shield (Metal Cache). Each ends with the cache chest.
func lodestone_replays() -> void:
	var common: Array = [
		"solve:r0", "chest", "gap:E",
		"solve:r1", "chest", "gap:S",
		"solve:r2", "chest", "gap:E",
		"solve:r3", "chest",
	]
	var to_gatehouse: Array = common + [
		"obj:W", "I", "C0", "C1", "gap:N", "cross:saw", "gap:N", "solve:r4", "chest",
		"door:N", "T1", "gap:N",
		"solve:r7", "chest",
	]
	for branch in ["magnet", "repulsor"]:
		var z = ZONE.new()
		root.add_child(z)
		z.cur = "r0"
		z.pos = z.ROOMS["r0"]["spawn"]
		var ok := true
		for step in to_gatehouse:
			if not run_step(z, step):
				ok = false
				break
		_check("%s branch: the North Pass chest gave the lodestone" % branch, int(z.inv.get("lodestone", 0)) == 1, "lodestone %s" % z.inv.get("lodestone", 0))
		# the Gatehouse door: a shaft and a rope touching in the backpack (no bag board needed); it gives a Ember Crystal
		z.bp_layout["shaft"] = {"origin": Vector2i(0, 0), "rot": 0, "flip": false}
		z.bp_layout["rope"] = {"origin": Vector2i(1, 0), "rot": 0, "flip": false}
		var pyres: int = int(z.inv.get("pyre", 0))
		z._check_gate2()
		z._bp_sync()
		_check("%s branch: the second door gives a Ember Crystal" % branch, z.gate2_open and int(z.inv.get("pyre", 0)) == pyres + 1)
		z._craft(5 if branch == "magnet" else 6)
		z._bp_sync()
		_check("%s branch: the lodestone becomes the %s" % [branch, branch], int(z.inv.get(branch, 0)) == 1)
		# walk back to the cache's entrance: Gatehouse, north pass, workshop, south-west, north, west, Pit Pull or Metal Cache
		var back: Array = ["gap:S", "gap:S", "gap:S"] if branch == "magnet" else ["gap:S", "gap:W"]
		if branch == "magnet":
			back += ["gap:W", "gap:N", "gap:W", "gap:W"]
		for step in back:
			run_step(z, step)
		var cache: String = "r10" if branch == "magnet" else "r9"
		_check("%s branch: reached the %s" % [branch, cache], z.cur == cache, "in %s" % z.cur)
		var reward: String = "rope" if branch == "magnet" else "head"
		var had: int = int(z.inv.get(reward, 0))
		failures.clear()
		run_step(z, "solve:" + cache)
		run_step(z, "chest")
		_check("%s branch: the cache chest gives a %s" % [branch, reward], int(z.inv.get(reward, 0)) == had + 1, str(failures))
		z.queue_free()


# East Thicket: the metal crate plugs the corridor to the east door. The Magnet Glove, used from (14,3) facing south,
# parks it at (14,4), which opens the short way.
func east_thicket_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r5"
	z.rooms["r5"] = z._fresh_room("r5")
	z.pos = Vector2i(10, 5)
	var before: Array = plan(z, Vector2i(19, 5))
	_check("the east door is reached the long way while the metal crate plugs the corridor", before.size() > 0, "%d moves" % before.size())
	goto_cell(z, Vector2i(14, 2))
	z._move("S")
	z.inv["magnet"] = 1
	z._use_tool("magnet")
	_check("the Magnet Glove parks the metal crate beside the corridor", z.pos == Vector2i(14, 3) and z.rooms["r5"]["boxes"].get(Vector2i(14, 4)) == "metal" and not z.rooms["r5"]["boxes"].has(Vector2i(14, 5)))
	z.pos = Vector2i(10, 5)
	var after: Array = plan(z, Vector2i(19, 5))
	_check("with the crate parked, the corridor is the shorter way", after.size() > 0 and after.size() + 8 <= before.size(), "%d moves, was %d" % [after.size(), before.size()])
	z.queue_free()


# North Pass: the chest sits behind an inner gate that opens once the crates here are solved, and a Repel Shield can
# drive the metal crate into the column and up into the boulder, smashing both, and walk out north.
func north_pass_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r4"
	z.rooms["r4"] = z._fresh_room("r4")
	z.pos = z.ROOMS["r4"]["spawn"]
	_check("the North Pass chest is shut in until the crates are solved", plan(z, Vector2i(2, 1)).is_empty())
	for d in solutions["r4"]:
		z._move(d)
	_check("the North Pass crates are solved", z._solved("r4"))
	goto_cell(z, Vector2i(2, 1))
	z._move("W")
	z._interact()
	_check("solving the crates opens the way to the North Pass chest", z.panel_open)
	z.queue_free()

	for solve_first in [false, true]:
		var zb = ZONE.new()
		root.add_child(zb)
		zb.cur = "r4"
		zb.rooms["r4"] = zb._fresh_room("r4")
		zb.pos = zb.ROOMS["r4"]["spawn"]
		zb.inv["repulsor"] = 1
		if solve_first:
			for d in solutions["r4"]:
				zb._move(d)
		goto_cell(zb, Vector2i(12, 2))
		zb._move("W")  # faces the metal crate at (11,2)
		zb._use_tool("repulsor")
		_check("the badge slides the metal crate west into the column", zb.rooms["r4"]["boxes"].get(Vector2i(10, 2)) == "metal")
		goto_cell(zb, Vector2i(10, 3))
		# U = the badge, N = a step north; the crate climbs to the boulder, which smashes both
		for d in "NUNUNN":
			if d == "U":
				zb._use_tool("repulsor")
			else:
				zb._move(d)
		_check("the metal crate smashes the boulder and the exit leads to the Gatehouse", zb.rooms["r4"]["tiles"].get(Vector2i(10, 0), "") == "." and zb.cur == "r7", "in %s" % zb.cur)
		zb.queue_free()


# Oil Flask: a safe first use on a plain floor in an empty room. Two oiled cells let a crate slide.
func oil_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.ROOMS["oiltest"] = {"name": "Oil test", "spawn": Vector2i(4, 4), "hint": "", "rows": [
		"################", "#..............#", "#..............#", "#..............#", "#..............#",
		"#..............#", "#..............#", "#..............#", "################"], "chest": {}, "pieces": []}
	z.cur = "oiltest"
	z.rooms["oiltest"] = z._fresh_room("oiltest")
	z.pos = Vector2i(4, 4)
	z.facing = "E"
	z.inv["oil"] = 1
	z.rooms["oiltest"]["boxes"] = {Vector2i(3, 4): true}
	z._use_tool("oil")
	_check("the Oil Flask oils the floor in front of the player", z.rooms["oiltest"]["tiles"][Vector2i(5, 4)] == "i")
	z._move("E")
	z._use_tool("oil")
	_check("a second charge oils the next cell", z.rooms["oiltest"]["tiles"][Vector2i(6, 4)] == "i")
	z._use_tool("oil")
	_check("a room has two charges: a third is refused", z.rooms["oiltest"]["tiles"][Vector2i(7, 4)] == "." and z.rooms["oiltest"]["oil_left"] == 0)
	goto_cell(z, Vector2i(2, 3))
	z._move("S")
	z._move("E")  # the crate at (3,4) is pushed onto (4,4)
	z._move("E")  # the crate goes onto oiled floor at (5,4) and slides over (6,4)
	_check("the crate slides across the oiled floor and stops past it", z.rooms["oiltest"]["boxes"].has(Vector2i(7, 4)) and not z.rooms["oiltest"]["boxes"].has(Vector2i(5, 4)), "boxes %s" % str(z.rooms["oiltest"]["boxes"].keys()))
	z.rooms["oiltest"] = z._fresh_room("oiltest")
	_check("a room reset clears the oil and refills the charges", z.rooms["oiltest"]["tiles"][Vector2i(5, 4)] == "." and z.rooms["oiltest"]["oil_left"] == 2)
	z.queue_free()


# Two doorways on one side: the middle of r0's north side leads to r1, and the cell (12,0) on the same side leads to
# r2. Each doorway has its own target and arrival cell.
func doorway_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.LINKS.append(["r0", "N", "r1", "N", "."])
	z.LINKS.append(["r0", "N", "r2", "N", ".", [12, 0], [12, 0]])
	z._build_links()
	z.cur = "r0"
	z.rooms["r0"] = z._fresh_room("r0")
	z.rooms["r1"] = z._fresh_room("r1")
	z.rooms["r2"] = z._fresh_room("r2")
	z.pos = Vector2i(10, 1)
	z._move("N")
	_check("the middle doorway on a side leads to its own room", z.cur == "r1" and z.pos == Vector2i(10, 1), "in %s at %s" % [z.cur, z.pos])
	z.cur = "r0"
	z.pos = Vector2i(12, 1)
	z._move("N")
	_check("a second doorway on the same side leads to a different room", z.cur == "r2" and z.pos == Vector2i(12, 1), "in %s at %s" % [z.cur, z.pos])
	z.queue_free()


# Oil Arch (r11): a crate under a low arch. The player never stands on the arch, so a shove without oil leaves the crate
# just past it. Played with the stored keys, oil carries it on, every plate is filled and the east door opens.
func arch_checks() -> void:
	var z = in_room("r3")
	z.pos = Vector2i(2, 1)
	z._move("N")
	_check("the Workshop's second doorway leads into the Oil Arch", z.cur == "r11" and z.pos == Vector2i(2, 1), "in %s at %s" % [z.cur, z.pos])
	z.queue_free()

	var zo = in_room("r11", ["oil"])
	play_keys(zo, solutions["r11"])
	_check("the Oil Arch is solved with its two charges of oil", zo._solved("r11") and int(zo.rooms["r11"]["oil_left"]) == 0)
	leave_from_here(zo, "E")
	_check("the plates open the Oil Arch's door into the Gatehouse", zo.cur == "r7" and zo.pos == Vector2i(1, 2), "in %s at %s" % [zo.cur, zo.pos])
	zo.queue_free()


# Walks to the doorway in the middle of a side and through it.
func leave_from_here(z, side: String) -> void:
	goto_cell(z, z._gap(z.cur, side) - ZONE.DIR_VEC[side])
	z._move(side)


# Glue Pot: fuses the crate in front with the crate behind it; a fused crate moves as one piece; the deep gap
# loses a single crate and wedges a fused one into a bridge. Undo and reset bring the crates and the charge back.
func glue_checks() -> void:
	var rows := [
		"################", "#..............#", "#..............#", "#..............#", "#.bb.D.........#",
		"#..............#", "#..............#", "#..............#", "################"]
	var z = ZONE.new()
	root.add_child(z)
	z.ROOMS["gluetest"] = {"name": "Glue test", "spawn": Vector2i(1, 4), "hint": "", "rows": rows, "chest": {}, "pieces": [], "glue": 1}
	z.cur = "gluetest"
	z.rooms["gluetest"] = z._fresh_room("gluetest")
	z.pos = Vector2i(1, 4)
	z.facing = "E"
	z.inv["glue"] = 1
	z._use_tool("glue")
	var r: Dictionary = z.rooms["gluetest"]
	_check("the Glue Pot fuses the two crates in front of the player", r["fused"].size() == 1 and z._box_kind(r, Vector2i(2, 4)) == "fused" and z._box_kind(r, Vector2i(3, 4)) == "fused")
	_check("gluing uses the room's one charge and the player does not move", int(r["glue_left"]) == 0 and z.pos == Vector2i(1, 4))
	z._move("E")
	_check("a fused crate moves as one piece when pushed", z._box_kind(r, Vector2i(3, 4)) == "fused" and z._box_kind(r, Vector2i(4, 4)) == "fused" and not r["boxes"].has(Vector2i(2, 4)) and z.pos == Vector2i(2, 4))
	z._undo()  # back to the glued crates
	z._undo()  # back to the two separate crates
	r = z.rooms["gluetest"]
	_check("undo brings back the separate crates and the glue charge", r["boxes"].get(Vector2i(2, 4)) == true and r["boxes"].get(Vector2i(3, 4)) == true and int(r["glue_left"]) == 1 and r["fused"].is_empty())
	z._reset_room()
	_check("a room reset refills the Glue Pot", int(z.rooms["gluetest"]["glue_left"]) == 1)
	z.queue_free()

	# a fused crate covering both deep-gap cells wedges into a bridge the player can walk on
	var zb = ZONE.new()
	root.add_child(zb)
	zb.ROOMS["gluebridge"] = {"name": "Glue bridge", "spawn": Vector2i(1, 4), "hint": "", "rows": [
		"################", "#..............#", "#..............#", "#..............#", "#.bbDD.........#",
		"#..............#", "#..............#", "#..............#", "################"], "chest": {}, "pieces": [], "glue": 1}
	zb.cur = "gluebridge"
	zb.rooms["gluebridge"] = zb._fresh_room("gluebridge")
	zb.pos = Vector2i(1, 4)
	zb.facing = "E"
	zb.inv["glue"] = 1
	zb._use_tool("glue")
	zb._move("E")  # the fused crate covers (3,4),(4,4): one deep cell under it
	zb._move("E")  # now it covers (4,4),(5,4): both deep cells, so it wedges into a bridge
	var rb: Dictionary = zb.rooms["gluebridge"]
	_check("a fused crate over both deep cells wedges into a bridge", rb["fused"].is_empty() and rb["tiles"].get(Vector2i(4, 4)) == "j" and rb["tiles"].get(Vector2i(5, 4)) == "j")
	zb._move("E")
	zb._move("E")
	_check("the bridge is walkable", zb.pos.x >= 5)
	zb.queue_free()

	# a single crate pushed into the deep gap is lost, and the gap stays
	var zd = ZONE.new()
	root.add_child(zd)
	zd.ROOMS["gluedeep"] = {"name": "Deep", "spawn": Vector2i(2, 4), "hint": "", "rows": [
		"################", "#..............#", "#..............#", "#..............#", "#..bD..........#",
		"#..............#", "#..............#", "#..............#", "################"], "chest": {}, "pieces": [], "glue": 0}
	zd.cur = "gluedeep"
	zd.rooms["gluedeep"] = zd._fresh_room("gluedeep")
	zd.pos = Vector2i(2, 4)
	zd.facing = "E"
	zd._move("E")
	_check("a single crate pushed into a deep gap is lost and the gap stays", not zd.rooms["gluedeep"]["boxes"].has(Vector2i(4, 4)) and zd.rooms["gluedeep"]["tiles"][Vector2i(4, 4)] == "D")
	zd.queue_free()


# The Glue Gap: from the Workshop, across the deep gap on two glued crates, and out into the Gatehouse.
func glue_route_checks() -> void:
	var z = in_room("r3", ["glue"])
	z.pos = Vector2i(19, 1)
	z._move("N")
	_check("the Workshop's north edge leads into the Glue Gap", z.cur == "r12" and z.pos == Vector2i(10, 10), "in %s at %s" % [z.cur, z.pos])
	play_keys(z, solutions["r12"])
	_check("the Glue Gap is crossed with one glue charge", z.cur == "r12" and z.pos == Vector2i(10, 1) and int(z.rooms["r12"]["glue_left"]) == 0, "in %s at %s" % [z.cur, z.pos])
	z._move("N")
	_check("the north door leads out into the Gatehouse", z.cur == "r7" and z.pos == Vector2i(18, 1), "in %s at %s" % [z.cur, z.pos])
	z.queue_free()


# The Feather Fan's gust, mirroring tools/test_gale.py: each rule has one case here.
func _gust_room(id: String, row4: String, gale: int, glue: int = 0) -> Object:
	var z = ZONE.new()
	root.add_child(z)
	var base := ["################", "#..............#", "#..............#", "#..............#", "#..............#",
		"#..............#", "#..............#", "#..............#", "################"]
	base[4] = row4
	z.ROOMS[id] = {"name": "Gust test", "spawn": Vector2i(1, 4), "hint": "", "rows": base, "chest": {}, "pieces": [], "glue": glue, "gale": gale}
	z.cur = id
	z.rooms[id] = z._fresh_room(id)
	z.pos = Vector2i(1, 4)
	z.facing = "E"
	return z


func gust_checks() -> void:
	var z = _gust_room("gust1", "#..b..........#", 0)
	_check("gust: no charge, the gust is refused", not z._gust("E"))
	z.queue_free()
	z = _gust_room("gust2", "#..b..........#", 1)
	_check("gust: a crate two cells away moves one cell away, the player stays, the charge is spent", z._gust("E") and z.rooms["gust2"]["boxes"].has(Vector2i(4, 4)) and not z.rooms["gust2"]["boxes"].has(Vector2i(3, 4)) and z.pos == Vector2i(1, 4) and int(z.rooms["gust2"]["gale_left"]) == 0)
	z.queue_free()
	z = _gust_room("gust3", "#.bb..........#", 1)
	_check("gust: a crate next to the player is not moved", not z._gust("E") and z.rooms["gust3"]["boxes"].has(Vector2i(2, 4)))
	z.queue_free()
	z = _gust_room("gust4", "#.#..b.........#", 1)
	_check("gust: a wall stops the gust", not z._gust("E"))
	z.queue_free()
	z = _gust_room("gust5", "#.o..b.........#", 1)
	_check("gust: a boulder stops the gust", not z._gust("E"))
	z.queue_free()
	z = _gust_room("gust6", "#.bb............#", 1, 1)
	z.inv["glue"] = 1
	z._use_tool("glue")
	_check("gust: glue fuses the pair for the gust test", int(z.rooms["gust6"]["glue_left"]) == 0)
	_check("gust: a fused crate stops the gust", not z._gust("E"))
	z.queue_free()
	z = _gust_room("gust7", "#..bh.........#", 1)
	_check("gust: a crate pushed into a pit fills it", z._gust("E") and z.rooms["gust7"]["tiles"][Vector2i(4, 4)] == "." and not z.rooms["gust7"]["boxes"].has(Vector2i(4, 4)))
	z.queue_free()
	z = _gust_room("gust8", "#..bD.........#", 1)
	_check("gust: a crate pushed into a deep gap is lost and the gap stays", z._gust("E") and not z.rooms["gust8"]["boxes"].has(Vector2i(3, 4)) and z.rooms["gust8"]["tiles"][Vector2i(4, 4)] == "D")
	z.queue_free()
	z = _gust_room("gust9", "#..L..........#", 1)
	_check("gust: a rolling log two cells away moves one cell", z._gust("E") and z.rooms["gust9"]["tiles"][Vector2i(4, 4)] == "L" and z.rooms["gust9"]["tiles"][Vector2i(3, 4)] == ".")
	z.queue_free()
	z = _gust_room("gust10", "#..b..........#", 2)
	var two: bool = z._gust("E") and z._gust("E")
	_check("gust: two charges let the same crate go two cells", two and z.rooms["gust10"]["boxes"].has(Vector2i(5, 4)) and int(z.rooms["gust10"]["gale_left"]) == 0)
	_check("gust: a third gust is refused with no charges left", not z._gust("E"))
	z.queue_free()
	gale_tool_checks()
	z = _gust_room("gust11", "#...............#", 1)
	_check("gust: a gust that moves nothing is refused and costs nothing", not z._gust("E") and int(z.rooms["gust11"]["gale_left"]) == 1)
	z.queue_free()

# The Feather Fan as a tool: its charge is spent by a gust, undo brings the crate and the charge back, and a reset refills.
func gale_tool_checks() -> void:
	var z = _gust_room("galetool", "#..b..........#", 1)
	z.inv["gale"] = 1
	z.facing = "E"
	z._use_tool("gale")
	_check("the Feather Fan tool moves the crate and spends its charge", z.rooms["galetool"]["boxes"].has(Vector2i(4, 4)) and int(z.rooms["galetool"]["gale_left"]) == 0)
	z._undo()
	_check("undo brings the crate back and refills the Feather Fan charge", z.rooms["galetool"]["boxes"].has(Vector2i(3, 4)) and int(z.rooms["galetool"]["gale_left"]) == 1)
	z._use_tool("gale")
	z._reset_room()
	_check("a room reset refills the Feather Fan charge", int(z.rooms["galetool"]["gale_left"]) == 1)
	z.queue_free()

# Gust Island (r14): reached from the Workshop with no glue, then solved with the rune's three charges.
func island_checks() -> void:
	var z = in_room("r3", ["gale"])
	z.pos = Vector2i(19, 1)
	z._move("N")
	leave_from_here(z, "W")
	leave_from_here(z, "S")
	_check("the Gust Island is reached from the Workshop without glue", z.cur == "r14", "in %s" % z.cur)
	play_keys(z, solutions["r14"])
	_check("Gust Island is solved with three gusts", z._solved("r14") and int(z.rooms["r14"]["gale_left"]) == 0, "charges %s" % z.rooms["r14"]["gale_left"])
	z.queue_free()


# Backpack checks: run only with `-- backpack`, so the default route output stays the same seven lines.
# Each check prints one line (ok or FAILED with the reason) after the routes.
func _save_check(name: String, ok: bool, detail: String = "") -> void:
	print("SAVE %s: %s %s" % ["ok" if ok else "FAILED", name, detail])


# names the save fields that differ, with both values, for a failing check
func _field_diff(a: Dictionary, b: Dictionary) -> String:
	var out := ""
	for f in a:
		if a[f] != b.get(f):
			out += " [%s: %s  VS  %s]" % [f, str(a[f]).substr(0, 300), str(b.get(f)).substr(0, 300)]
	return out


# A save from version 1 keeps all it had, and gets what its opened chests would add today.
func old_save_checks() -> void:
	var z = in_room("r3", ["saw"])
	z.inv.merge({"lodestone": 1, "pyre": 1})
	z.collected = {"r0:chest": true, "r1:chest": true, "r4:chest": true, "r5:chest": true}
	z.aug_saw = true
	z.rooms["r4"]["tiles"][Vector2i(17, 0)] = "#"  # the way to the Quarry was not there yet
	SaveGame.write(z, 0)
	var path := SaveGame.slot_path(0)
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	file["version"] = 1
	_write_raw(path, JSON.stringify(file))
	var c = ZONE.new()
	root.add_child(c)
	var err := SaveGame.load_slot(c, 0)
	_save_check("a version 1 save loads with its items", err == "" and c.cur == "r3" and c.inv.get("saw") == 1 and c.inv.get("pyre") == 1 and c._tool_works("saw", "v"), err)
	_save_check("and gains the new parts from the chests it had opened", c.inv.get("lodestone") == 2 and c.inv.get("shield") == 1 and c.inv.get("glove") == 1 and c.inv.get("jar") == 1 and c.inv.get("feather") == 1 and c.inv.get("shaft", 0) == 0, str(c.inv))
	_save_check("and finds the doorways added since", c.rooms["r4"]["tiles"][Vector2i(17, 0)] == ".")
	SaveGame.write(c, 0)
	SaveGame.load_slot(c, 0)
	_save_check("and only once", c.inv.get("lodestone") == 2, str(c.inv))
	SaveGame.delete_slot(0)
	z.queue_free()
	c.queue_free()


# True when the player can walk to a cell with nothing but their feet.
func can_walk(z, cell: Vector2i) -> bool:
	return z.pos == cell or not plan(z, cell).is_empty()


# The forest: no way over without a tool, a way over and back for each of six tools, and what trees and fire do.
func wild_checks() -> void:
	var far := {"f1": Vector2i(19, 1), "f2": Vector2i(38, 10)}
	for id in far:
		var z = in_room(id)
		_check("%s cannot be crossed on foot" % id, not can_walk(z, far[id]))
		play_keys(z, solutions[id])
		_check("%s still cannot be, with its crates in place" % id, not can_walk(z, far[id]))
		failures.clear()
		_check("the %s puzzle leads to its chest" % id, run_step(z, "chest"), str(failures))
		z.queue_free()
	for tool in CROSSING:
		var id: String = "f1" if tool in ["saw", "tether", "ladder"] else "f2"
		var z = in_room(id, [tool])
		failures.clear()
		_check("the %s gets over %s" % [ZONE.ITEM_NAMES[tool], id], cross(z, tool) and goto_cell(z, far[id]), str(failures))
		var side: String = "N" if id == "f1" else "E"
		z._move(side)
		var other: String = z.cur
		_check("and out to the %s" % ("North Pass" if id == "f1" else "East Thicket"), other == ("r4" if id == "f1" else "r5"), other)
		# back in from the far side, with everything as it was at first
		z._move({"N": "S", "E": "W"}[side])
		z._reset_room()
		failures.clear()
		_check("a reset on the far side stays there, and the %s leads back" % ZONE.ITEM_NAMES[tool], z.pos == far[id] and not can_walk(z, z.ROOMS[id]["spawn"]) and cross(z, tool, true) and goto_cell(z, z.ROOMS[id]["spawn"]), "at %s %s" % [z.pos, failures])
		z.queue_free()
	var ring = in_room("f1")
	ring.pos = Vector2i(38, 3)
	ring._move("E")
	_check("the two sides of the forest meet beyond the river", ring.cur == "f2" and ring.pos == Vector2i(30, 1), "%s %s" % [ring.cur, ring.pos])
	ring.queue_free()

	# one tree takes the next, and undo stands them up again
	var t = in_room("f1", ["saw"])
	var before: Dictionary = t.rooms["f1"]["tiles"].duplicate()
	cross(t, "saw")
	_check("the bank tree knocks over the islet tree", t.rooms["f1"]["tiles"][Vector2i(17, 13)] == "e" and t.rooms["f1"]["tiles"][Vector2i(17, 10)] == "e" and t.rooms["f1"]["tiles"][Vector2i(17, 7)] == "Q")
	SaveGame.write(t, 0)
	var t2 = ZONE.new()
	root.add_child(t2)
	_check("a bridge of trees is still there after a save", SaveGame.load_slot(t2, 0) == "" and t2.rooms["f1"]["tiles"] == t.rooms["f1"]["tiles"] and can_walk(t2, far["f1"]))
	SaveGame.delete_slot(0)
	t2.queue_free()
	t._undo()
	_check("undo stands the trees up again", t.rooms["f1"]["tiles"] == before)
	goto_cell(t, Vector2i(16, 13))
	t._move("N")
	t._use_tool("saw")
	_check("a tree with nothing to reach falls short", not can_walk(t, far["f1"]) and t.rooms["f1"]["tiles"][Vector2i(16, 9)] == "Q")
	t.queue_free()

	# fire takes the crates it touches, and the trees
	var f = in_room("f2", ["torch"])
	f.rooms["f2"]["boxes"][Vector2i(14, 10)] = true
	f.rooms["f2"]["boxes"][Vector2i(15, 10)] = true
	var crates: int = f.rooms["f2"]["boxes"].size()
	cross(f, "torch")
	var left := 0
	for c in f.rooms["f2"]["tiles"]:
		left += int(f.rooms["f2"]["tiles"][c] == "r")
	_check("fire burns every bramble it can reach, and the crate beside them", not f.rooms["f2"]["boxes"].has(Vector2i(15, 10)) and f.rooms["f2"]["boxes"].has(Vector2i(14, 10)) and f.rooms["f2"]["boxes"].size() == crates - 1 and f.rooms["f2"]["tiles"][Vector2i(20, 14)] == ",", "%d brambles left" % left)
	f._undo()
	_check("undo puts the fire out", f.rooms["f2"]["boxes"].size() == crates)
	f.queue_free()

	# the ladder is one ladder
	var l = in_room("f1", ["ladder"])
	cross(l, "ladder")
	_check("hanging the ladder again takes it from where it was", l.rooms["f1"]["tiles"][Vector2i(30, 13)] == "c" and l.rooms["f1"]["tiles"][Vector2i(30, 6)] == "H")
	l.queue_free()

	# every mini-game board: its solution works, no shorter play does by accident, and giving up costs nothing
	var bad := []
	for kind in ["vine", "rock", "log"]:
		for board in load("res://prototype/game/obstacle_panel.gd").boards()[kind]:
			var P = load("res://prototype/game/obstacle_panel.gd")
			if P.solved(kind, board, []) or P.solved(kind, board, board["solution"].slice(0, -1)) or not P.solved(kind, board, board["solution"]):
				bad.append(kind)
			if kind == "rock" and board["solution"].size() != int(board["limit"]):
				bad.append("rock limit")
			if kind == "vine":
				# whatever is pulled first, something can always be pulled next
				var hist := []
				while hist.size() < board["vines"].size() and not bad.has("vine stuck"):
					var can: Array = P.state(kind, board, hist).filter(func(i): return P.blocked_by(board, P.state(kind, board, hist), i) < 0)
					if can.is_empty():
						bad.append("vine stuck")
					else:
						hist.append(can[hist.size() % can.size()])
	_check("every vine, rock and log board can be finished", bad.is_empty(), str(bad))
	var g = in_room("f2", ["cutter"])
	goto_cell(g, Vector2i(16, 7))
	g._move("E")
	g._use_tool("cutter")
	var opened: bool = not g.play.is_empty()
	g.ObstaclePanel.act(g, "leave")
	_check("the sickle opens the vine game, and leaving it changes nothing", opened and g.play.is_empty() and g.rooms["f2"]["tiles"][Vector2i(17, 7)] == "v")
	g.queue_free()


# The Quarry and Frost Hollow: the chest and the far door from the near side, the near door from the far side.
func ring_checks() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/wild_rooms.json"))
	for id in ["q1", "h1"]:
		var z = in_room(id)
		var name: String = z.ROOMS[id]["name"]
		play_keys(z, solutions[id])
		failures.clear()
		var beside := false
		for d in ZONE.DIR_VEC:
			if z.rooms[id]["tiles"].get(z.pos + ZONE.DIR_VEC[d], "") == "C":
				z._move(d)
				beside = true
		z._interact()
		_check("%s: the way to its chest" % name, beside and z.panel_open, "at %s" % z.pos)
		z.panel_open = false
		play_keys(z, data[id]["cross"])
		z._move("N")
		var on: String = z.cur
		_check("%s: and on to the far door" % name, on == ("h1" if id == "q1" else "r20"), "%s %s" % [z.cur, z.pos])
		z._move("N" if id == "h1" else "S")
		z._reset_room()
		play_keys(z, data[id]["back"])
		z._move("S")
		_check("%s: the way back from the far door" % name, z.cur == ("r4" if id == "q1" else "q1"), "%s %s" % [z.cur, z.pos])
		z.queue_free()
	# the Ember Caves: braziers in the wrong order leave no way on, the right one opens the gate for good, both ways
	var e = in_room("e1")
	var way: String = solutions["e1"]
	play_keys(e, way.substr(0, way.length() / 2))
	_check("Ember Caves: the crust is gone where the player walked", e.rooms["e1"]["tiles"][Vector2i(3, 8)] == "M" and not e.Wild.gate_open(e))
	SaveGame.write(e, 0)
	var e2 = ZONE.new()
	root.add_child(e2)
	var err := SaveGame.load_slot(e2, 0)
	SaveGame.delete_slot(0)
	play_keys(e2, way.substr(way.length() / 2))
	_check("Ember Caves: a save half way across can be finished", err == "" and e2.Wild.gate_open(e2), "%s at %s" % [err, e2.pos])
	e2._move("E")
	e2._interact()
	_check("Ember Caves: the chest stands behind the gate", e2.panel_open, "at %s" % e2.pos)
	e2.panel_open = false
	play_keys(e2, data["e1"]["cross"])
	e2._move("N")
	_check("Ember Caves: the far door leads to Frost Hollow's far shore", e2.cur == "h1" and e2.pos == Vector2i(28, 3), "%s %s" % [e2.cur, e2.pos])
	e2.queue_free()
	e.queue_free()
	var f = in_room("e1")
	f.pos = Vector2i(14, 1)
	play_keys(f, data["e1"]["back"])
	f._move("W")
	_check("Ember Caves: the gate lifts from inside, and the way back leads to the Quarry's near side", f.cur == "q1" and f.pos == Vector2i(28, 10) and f.collected.has("e1:gate"), "%s %s" % [f.cur, f.pos])
	_check("and from there the North Pass is a walk away", can_walk(f, Vector2i(14, 16)))
	f.queue_free()
	var b = in_room("e1")
	b.pos = Vector2i(14, 5)
	b._move("N")
	_check("Ember Caves: the gate is barred until every brazier is lit", b.pos == Vector2i(14, 5) and not b.Wild.gate_open(b))
	b.queue_free()
	var w = in_room("r20")
	w.pos = Vector2i(5, 1)
	_check("from there the Valve Hall and the Deep Sluice are open", can_walk(w, Vector2i(10, 1)))
	w._undo()
	w.queue_free()


func _clear_saves() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveGame.dir))
	var d := DirAccess.open(SaveGame.dir)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)


func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


# Save and load: whole-game round trips in several states, a save in the middle of a room puzzle, a loaded
# game that still wins, refused files that leave the game unchanged, and the home screen.
func save_checks() -> void:
	failures.clear()
	var head: Array = ["solve:r0", "chest", "gap:E", "solve:r1", "chest", "gap:S",
		"solve:r2", "chest", "gap:E", "solve:r3", "chest"]
	var tail: Array = ["obj:W", "I", "C0", "gap:E", "cross:hammer", "gap:E", "gap:N", "door:N", "T1", "gap:N", "solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E"]
	var nodes: Array = []

	# fresh game
	var fresh = ZONE.new()
	root.add_child(fresh)
	nodes.append(fresh)
	var werr := SaveGame.write(fresh, 0)
	_save_check("fresh game writes its save file", werr == "", werr)
	var loaded = ZONE.new()
	root.add_child(loaded)
	nodes.append(loaded)
	var err := SaveGame.load_slot(loaded, 0)
	_save_check("fresh game saves and loads the same", err == "" and SaveGame.capture(loaded) == SaveGame.capture(fresh), err + _field_diff(SaveGame.capture(fresh), SaveGame.capture(loaded)))

	# middle of a crate puzzle (r0): half its solution is played, then saved
	var mid = ZONE.new()
	root.add_child(mid)
	nodes.append(mid)
	var moves: String = solutions["r0"]
	var half := moves.length() / 2
	for i in half:
		mid._move(moves[i])
	var mid_state := SaveGame.capture(mid)
	SaveGame.write(mid, 0)
	var resumed = ZONE.new()
	root.add_child(resumed)
	nodes.append(resumed)
	err = SaveGame.load_slot(resumed, 0)
	_save_check("mid-room save loads the same", err == "" and SaveGame.capture(resumed) == mid_state, err)
	for i in range(half, moves.length()):
		resumed._move(moves[i])
	_save_check("mid-room save finishes the crate puzzle after loading", resumed._solved("r0"))

	# after chests, crafting and the bag: a loaded game still reaches the win
	failures.clear()
	var prog = ZONE.new()
	root.add_child(prog)
	nodes.append(prog)
	for step in head:
		run_step(prog, step)
	SaveGame.write(prog, 0)
	var cont = ZONE.new()
	root.add_child(cont)
	nodes.append(cont)
	err = SaveGame.load_slot(cont, 0)
	_save_check("chests and rooms save and load the same", err == "" and SaveGame.capture(cont) == SaveGame.capture(prog), err + _field_diff(SaveGame.capture(prog), SaveGame.capture(cont)))
	for step in tail:
		run_step(cont, step)
	_save_check("a loaded game still gets through the bag door into the Waterworks", cont.cur == "r15" and failures.is_empty(), str(failures))
	old_ending_checks(cont)

	# refused files: the game is left exactly as it was
	var g = ZONE.new()
	root.add_child(g)
	nodes.append(g)
	var before := SaveGame.capture(g)
	var path := SaveGame.slot_path(0)
	var good := FileAccess.get_file_as_string(path)
	var bad := {
		"truncated": good.substr(0, good.length() / 2),
		"not json": "this is not a save",
		"no version": '{"state": {}}',
		"newer version": '{"version": 99, "state": {}}',
		"wrong shape": '{"version": 1, "room": "x", "state": {"__dict": [["cur", "nowhere"]]}}',
	}
	for label in bad:
		_write_raw(path, bad[label])
		err = SaveGame.load_slot(g, 0)
		_save_check("%s save is refused, game unchanged" % label, err != "" and SaveGame.capture(g) == before, err)
	SaveGame.delete_slot(0)
	err = SaveGame.load_slot(g, 0)
	_save_check("missing save is refused, game unchanged", err != "" and SaveGame.capture(g) == before, err)
	_save_check("slot info reports an empty slot", not SaveGame.slot_info(0)["exists"])

	home_checks(prog)
	var info := SaveGame.slot_info(0)
	_save_check("slot info names the saved room", info["exists"] and info["ok"] and info["room"] != "", str(info))
	_save_check("tests use their own save folder", SaveGame.dir != "user://saves")
	glue_save_checks()
	charge_save_checks()
	for n in nodes:
		n.queue_free()
	_remove_test_folder()


# A save made at the old ending: the player stood in the bag door with the zone won. It loads into the next room, with
# everything kept, and the way back is open.
func old_ending_checks(done) -> void:
	var old = ZONE.new()
	root.add_child(old)
	SaveGame.apply(old, SaveGame.capture(done))
	old.cur = "r7"
	old.pos = Vector2i(20, 5)
	old.rooms["r7"]["tiles"][old.pos] = "k"
	old.won = true
	for id in ["r15", "r16", "r17", "r18", "r19", "r20", "r21"]:
		old.rooms.erase(id)  # rooms that the save of that time did not know
	SaveGame.write(old, 0)
	var w = ZONE.new()
	root.add_child(w)
	var err := SaveGame.load_slot(w, 0)
	_save_check("a save from the old ending continues in the Waterworks", err == "" and w.cur == "r15" and w.pos == Vector2i(1, 5) and not w.won, "%s in %s at %s" % [err, w.cur, w.pos])
	_save_check("it keeps the items and opened chests", w.inv == old.inv and w.collected == old.collected)
	w._move("W")
	_save_check("and the way back to the Gatehouse is open", w.cur == "r7" and w.pos == Vector2i(19, 5))
	w.inv["cutter"] = 1  # a tool that is not on the bag board
	w._move("E")
	_save_check("a tool made later does not shut the bag door again", w.cur == "r15")
	old.queue_free()
	w.queue_free()


# The home screen: Continue, New game (which asks before replacing a save), the hero choice and Main menu.
# Leaves prog saved in slot 0.
func home_checks(prog) -> void:
	SaveGame.write(prog, 0)
	var saved := SaveGame.capture(prog)
	SaveGame.prompt_on_start = true
	var z = ZONE.new()
	root.add_child(z)
	SaveGame.prompt_on_start = false
	var actions := func() -> Array: return HomeScreen.entries(z).map(func(e): return e[1])
	_save_check("the home screen opens at the start, with Continue first", z.home == "main" and actions.call() == ["continue", "new", "quit"])
	HomeScreen.confirm(z)
	_save_check("Continue loads the saved game", z.home == "" and SaveGame.capture(z) == saved, _field_diff(saved, SaveGame.capture(z)))
	var file := FileAccess.get_file_as_string(SaveGame.slot_path(0))
	HomeScreen.open(z)
	HomeScreen.move(z, 1)
	HomeScreen.confirm(z)
	_save_check("New game asks first when there is a save, with Keep chosen", z.home == "replace" and actions.call()[z.home_cursor] == "keep")
	HomeScreen.confirm(z)
	_save_check("keeping the save goes back and leaves it as it was", z.home == "main" and FileAccess.get_file_as_string(SaveGame.slot_path(0)) == file)
	HomeScreen.move(z, 1)
	HomeScreen.confirm(z)
	HomeScreen.move(z, 1)
	HomeScreen.confirm(z)
	_save_check("Start over leads to the hero choice without touching the save", z.home == "hero" and FileAccess.get_file_as_string(SaveGame.slot_path(0)) == file)
	HomeScreen.move(z, actions.call().find("wizard") - z.home_cursor)
	HomeScreen.confirm(z)
	_save_check("picking a hero starts a new game at the first room", z.home == "" and z.hero == "wizard" and z.cur == "r0" and z.pos == z.ROOMS["r0"]["spawn"] and z.inv.is_empty() and z.collected.is_empty() and z.player_tex == z.hero_tex["wizard"])
	_save_check("the new game is saved with its hero", SaveGame.slot_info(0)["hero"] == "wizard")
	prog._set_hero("cloak")
	SaveGame.write(prog, 0)
	SaveGame.load_slot(z, 0)
	_save_check("loading brings back the saved hero", z.hero == "cloak" and z.player_tex == z.hero_tex["cloak"])
	z._go_home()
	_save_check("Main menu saves and opens the home screen", z.home == "main" and SaveGame.slot_info(0)["ok"])
	# a save written before there were heroes
	var old = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.slot_path(0)))
	old.erase("hero")
	old["state"]["__dict"] = old["state"]["__dict"].filter(func(pair): return pair[0] != "hero")
	_write_raw(SaveGame.slot_path(0), JSON.stringify(old))
	var err := SaveGame.load_slot(z, 0)
	_save_check("an older save loads with the default hero", err == "" and z.hero == "knight", err)
	_write_raw(SaveGame.slot_path(0), "this is not a save")
	HomeScreen.open(z)
	HomeScreen.confirm(z)
	_save_check("a damaged save is reported and the home screen stays", z.home == "main" and z.home_note != "")
	SaveGame.delete_slot(0)
	HomeScreen.open(z)
	_save_check("with no save there is no Continue", actions.call() == ["new", "quit"])
	HomeScreen.confirm(z)
	_save_check("New game goes straight to the heroes", z.home == "hero")
	z.queue_free()
	SaveGame.write(prog, 0)


func _fused_over_deep(z) -> bool:
	var r: Dictionary = z.rooms["r12"]
	for f in r["fused"]:
		for c in z._fused_cells(f):
			if r["tiles"].get(c, "") == "D":
				return true
	return false


# The Glue Gap saved as soon as a fused crate has one end over the deep gap. A game loaded from that save must finish
# the room in exactly the state of the game that was never saved.
func glue_save_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.inv["glue"] = 1
	z.cur = "r12"
	z.rooms["r12"] = z._fresh_room("r12")
	z.pos = z.ROOMS["r12"]["spawn"]
	var keys: String = solutions["r12"]
	var split := -1
	var saved := {}
	var err := ""
	for i in keys.length():
		play_keys(z, keys[i])
		if split < 0 and not z.rooms["r12"]["fused"].is_empty() and _fused_over_deep(z):
			split = i + 1
			err = SaveGame.write(z, 0)
			saved = SaveGame.capture(z)
	_save_check("the Glue Gap has a fused crate with one end over the deep gap", split > 0, "split at %d" % split)
	var w = ZONE.new()
	root.add_child(w)
	var lerr := SaveGame.load_slot(w, 0)
	_save_check("the halfway save loads the same", err == "" and lerr == "" and SaveGame.capture(w) == saved, err + lerr + _field_diff(saved, SaveGame.capture(w)))
	for i in range(split, keys.length()):
		play_keys(w, keys[i])
	_save_check("the loaded game finishes the Glue Gap as the unsaved one does", w.cur == "r12" and w.pos == Vector2i(10, 1) and SaveGame.capture(w) == SaveGame.capture(z), _field_diff(SaveGame.capture(z), SaveGame.capture(w)))
	z.queue_free()
	w.queue_free()


# Tool charges are saved as any "<name>_left" count in a room, so a new tool needs no change to the save code.
func charge_save_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.rooms[z.cur]["gale_left"] = 2
	SaveGame.write(z, 0)
	var w = ZONE.new()
	root.add_child(w)
	var err := SaveGame.load_slot(w, 0)
	_save_check("an unknown tool's charges save and load", err == "" and int(w.rooms[z.cur].get("gale_left", -1)) == 2, err)
	z.rooms[z.cur]["gale_left"] = "two"
	SaveGame.write(z, 0)
	err = SaveGame.load_slot(w, 0)
	_save_check("a charge that is not a number is refused", err != "", err)
	z.queue_free()
	w.queue_free()


func _remove_test_folder() -> void:
	_clear_saves()
	var parent := DirAccess.open("user://")
	if parent != null:
		parent.remove(SaveGame.dir.get_file())


func _check(name: String, ok: bool, detail: String = "") -> void:
	print("BACKPACK %s: %s %s" % ["ok" if ok else "FAILED", name, detail])


func _cells_eq(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for c in a:
		if not b.has(c):
			return false
	return true


func backpack_checks() -> void:
	const Backpack := preload("res://prototype/game/backpack.gd")
	var shapes: Dictionary = ZONE.BP_SHAPE
	# shape rules: flip mirrors x, rotate turns, both re-normalise to the origin
	var cutter: Array = shapes["cutter"]
	_check("cutter flipped", _cells_eq(Backpack.shape_cells(cutter, 0, Vector2i.ZERO, true),
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]))
	_check("cutter turned once", _cells_eq(Backpack.shape_cells(cutter, 1, Vector2i.ZERO),
		[Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1)]))
	_check("cutter flip then turn", _cells_eq(Backpack.shape_cells(cutter, 1, Vector2i.ZERO, true),
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]))
	_check("touching cells", Backpack.touching([Vector2i(0, 0)], [Vector2i(1, 0)]) and not Backpack.touching([Vector2i(0, 0)], [Vector2i(1, 1)]))

	# items.json: every recipe is two different known parts, no two recipes share a pair, and every item has a shape
	var pairs := {}
	var wrong := []
	for rec in ZONE.RECIPES:
		var pair: Array = rec["ins"].duplicate()
		pair.sort()
		if pair.size() != 2 or pair[0] == pair[1] or pairs.has(pair) or not ZONE.USE_TOOLS.has(rec["out"]):
			wrong.append(rec["out"])
		for item in pair + [rec["out"]]:
			if not ZONE.ITEM_NAMES.has(item) or (ZONE.BP_SHAPE.get(item, []) as Array).is_empty():
				wrong.append(item)
		pairs[pair] = true
	_check("every recipe is its own pair of two known parts", wrong.is_empty() and pairs.size() == ZONE.USE_TOOLS.size(), str(wrong))
	_check("two parts combine in either order", ZONE.Items.combine("rope", "hook").get("out", "") == "tether" and ZONE.Items.combine("hook", "rope").get("out", "") == "tether" and ZONE.Items.combine("rope", "jar").is_empty())
	var zq = ZONE.new()
	root.add_child(zq)
	zq.inv = {"shaft": 1, "pyre": 1, "hammer": 1}
	_check("a tool with no quick slot gets one when it is made", zq._bp_combine("pyre", "shaft") and zq.quick.has("torch") and zq.quick.has("hammer"), str(zq.quick))
	zq.queue_free()
	var all := {}
	for item in ZONE.ITEM_NAMES:
		all[item] = 1
	var packed := {}
	Backpack.sync(packed, all, shapes, ZONE.BP_W, ZONE.BP_H)
	_check("the bag has room for one of everything", packed.size() == all.size(), "%d of %d" % [packed.size(), all.size()])
	var z

	# workbench: two parts must touch in the bag before they become an axe
	z = ZONE.new()
	root.add_child(z)
	z.inv = {"shaft": 1, "blade": 1}
	z.bp_layout = {"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false}, "blade": {"origin": Vector2i(3, 3), "rot": 0, "flip": false}}
	z._craft_from_bench(1)
	_check("apart parts do not craft", int(z.inv.get("saw", 0)) == 0 and int(z.inv.get("shaft", 0)) == 1 and z.message.find("next to each other") >= 0)
	z.bp_layout["blade"]["origin"] = Vector2i(1, 0)
	z._craft_from_bench(1)
	_check("touching parts craft the saw", int(z.inv.get("saw", 0)) == 1 and int(z.inv.get("shaft", 0)) == 0)
	z.queue_free()

	# second door: a shaft and a rope touching in the bag opens it, and it stays open
	z = ZONE.new()
	root.add_child(z)
	z.cur = "r7"
	var door: Vector2i = ZONE.DOOR2_CELL["r7"]
	_check("second door starts sealed", z.rooms["r7"]["tiles"][door] == "d")
	z.inv = {"shaft": 1, "rope": 1}
	z.bp_layout = {"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false}, "rope": {"origin": Vector2i(3, 3), "rot": 0, "flip": false}}
	z._check_gate2()
	_check("apart shaft and rope keep the door shut", not z.gate2_open and z.rooms["r7"]["tiles"][door] == "d")
	z.bp_layout["rope"]["origin"] = Vector2i(1, 0)
	z.bp_layout["rope"]["rot"] = 0
	z._check_gate2()
	_check("touching shaft and rope open the door", z.gate2_open and z.rooms["r7"]["tiles"][door] == ".")
	z.queue_free()

	# dropped items: dropping puts one unit on the floor in front, walking onto it returns it, reset returns it too
	z = ZONE.new()
	root.add_child(z)
	z.inv = {"head": 1}
	z.cur = "r3"
	z.pos = Vector2i(1, 5)
	z.facing = "E"
	var target: Vector2i = z.pos + ZONE.DIR_VEC[z.facing]
	z._drop_held("head")
	var dropped: bool = int(z.inv.get("head", 0)) == 0 and z._has_floor_item("r3", target)
	_check("drop leaves the item on the floor", dropped, "target %s" % str(target))
	z._move(z.facing)
	_check("walking onto a dropped item picks it up", int(z.inv.get("head", 0)) == 1 and not z._has_floor_item("r3", target))
	z._drop_held("head")
	z._reset_room()
	_check("room reset returns dropped items", int(z.inv.get("head", 0)) == 1 and not z._has_floor_item("r3", target))
	z.queue_free()


# Tooltip text: every tile, crate kind and item the game can show has a name and a line in descriptions.json,
# and inspect reports what the player faces.
func describe_checks() -> void:
	var Describe := preload("res://prototype/game/describe.gd")
	var zc = ZONE.new()
	root.add_child(zc)
	var missing := []
	for id in zc.ROOMS:
		for row in zc.ROOMS[id]["rows"]:
			for ch in row:
				# b and m are crates in the layout (zone.gd turns them into boxes), so they are checked as boxes below
				if ch == "." or ch == "@" or ch == "b" or ch == "m":
					continue
				if Describe.entry("tiles", ch).get("name", "") == "":
					missing.append("tile " + ch)
	for k in ["crate", "metal"]:
		if Describe.entry("boxes", k).get("name", "") == "":
			missing.append("box " + k)
	for item in zc.ITEM_NAMES:
		if Describe.entry("items", item).get("line", "") == "":
			missing.append("item " + item)
	_check("every tile, crate and item has a tooltip entry", missing.is_empty(), "missing %s" % str(missing))
	zc.cur = "r0"
	zc.pos = Vector2i(4, 1)  # r0 (5, 1) is a wall
	zc.facing = "E"
	zc._inspect()
	_check("inspect names the wall the player faces", zc.message.begins_with("Wall."), "message '%s'" % zc.message)
	zc.facing = "E"
	zc.pos = Vector2i(2, 3)
	zc._inspect()
	_check("inspect names the crate the player faces", zc.message.begins_with("Crate."), "message '%s'" % zc.message)
	# every image the game draws loads from art/assets.json (none falls back to the placeholder)
	var tile_names := ["floor0", "floor1", "floor2", "floor3", "floor4", "floor5", "wall_face", "wall_face_w", "wall_face_e", "wall_face_we", "wall_block", "wall_cap", "gate", "bagdoor", "plate", "exit", "crate", "crate_on", "chest", "chest_open", "boulder", "vine", "log", "bench", "bagboard", "ice", "pit", "roll_log", "laser", "switch", "water0", "water1", "water2", "water3", "pool0", "pool1", "pool2", "pool3", "bed", "wheel", "wheel_turn", "spindle", "crate_float", "w2_gate", "w2_exit", "w2_floor0", "w2_floor1", "w2_floor2", "w2_floor3", "w2_floor4", "w2_floor5", "w2_wall_face", "w2_wall_face_w", "w2_wall_face_e", "w2_wall_face_we", "w2_wall_block", "w2_wall_cap", "decor_pebble", "decor_grass", "decor_flower"]
	var no_art := []
	for n in tile_names:
		if not zc.art_tex.has(n) or zc.art_tex[n] == zc.placeholder_tex:
			no_art.append(n)
	for item in zc.ITEM_NAMES:
		if not zc.item_tex.has(item) or zc.item_tex[item] == zc.placeholder_tex:
			no_art.append("item " + item)
	_check("every tile and item has an image file", no_art.is_empty(), "no image for %s" % str(no_art))
	zc.queue_free()


# Every room hint fits the dialogue box: four lines at its width, with no text cut off.
func hint_checks() -> void:
	var PlayHud := preload("res://prototype/game/play_hud.gd")
	var zc = ZONE.new()
	root.add_child(zc)
	var too_long := []
	for id in zc.ROOMS:
		var lines: Array = PlayHud.wrap_lines(zc._ui_font, zc.ROOMS[id]["hint"], 428.0, 16)
		if lines.size() > 4:
			too_long.append("%s (%d lines)" % [id, lines.size()])
	_check("every room hint fits the dialogue box in four lines", too_long.is_empty(), "too long: %s" % str(too_long))
	zc.queue_free()


# The active hero's sheet loads, and every hero listed in assets.json has a sheet.
func hero_checks() -> void:
	var zc = ZONE.new()
	root.add_child(zc)
	_check("the active hero's sheet loads", zc.player_tex != null and zc.player_tex != zc.placeholder_tex, "active %s" % str(zc.player_tex))
	zc.queue_free()


# Every chest panel's title and instruction fit inside the panel, at its width and with three lines at most.
func panel_checks() -> void:
	pipe_checks()
	panel_control_checks()
	var PlayHud := preload("res://prototype/game/play_hud.gd")
	var ChestPanel := preload("res://prototype/game/chest_panel.gd")
	var zc = ZONE.new()
	root.add_child(zc)
	var too_long := []
	var width: float = ChestPanel.BOX.size.x - 56.0
	for k in ChestPanel.HINTS:
		var lines: Array = PlayHud.wrap_lines(zc._ui_font, ChestPanel.HINTS[k], width, 16)
		if lines.size() > 3:
			too_long.append("%s (%d lines)" % [k, lines.size()])
	for k in ChestPanel.TITLES:
		if zc._ui_font.get_string_size(ChestPanel.TITLES[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x > width:
			too_long.append("title " + k)
	_check("every chest panel title and instruction fits its panel", too_long.is_empty(), "too long: %s" % str(too_long))
	zc.queue_free()


# Every chest panel with the mouse: a click presses the thing under it and the prompts under the panel work; a
# right click turns a pipe back. The panel keys match their actions, and Y is not also the room's reset.
func panel_control_checks() -> void:
	var ChestPanel := preload("res://prototype/game/chest_panel.gd")
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var z = ZONE.new()
	view.add_child(z)
	var bad := []
	var seen := {}
	var l = z.layout()
	var click := func(p: Vector2, button: int) -> void:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = true
		ev.position = l.over_room_origin() + p * l.m
		z._input(ev)
	for device in ["key", "pad"]:
		for id in z.ROOMS:
			var ch: Dictionary = z.ROOMS[id]["chest"]
			var kind: String = ch.get("type", "")
			if kind == "" or seen.has(device + kind):
				continue
			seen[device + kind] = true
			var keys: Array = ChestPanel.keys_for(kind)
			var actions: Array = ChestPanel.PIPE_ACTIONS if kind == "rotate" else ChestPanel.ACTIONS
			z.cur = id
			z.panel_room = id
			z.panel_open = true
			z.panels = {}
			z.last_device = device
			var cell := 0
			while kind == "rotate" and z.PipePanel.is_fixed(ch["start"], cell):
				cell += 1
			var centre: Vector2 = ChestPanel.cell_rect(kind, ch["start"], cell).get_center()
			click.call(centre, MOUSE_BUTTON_LEFT)
			if z.panels.get(id, []) != [cell]:
				bad.append("%s click gave %s" % [kind, z.panels.get(id, [])])
			click.call(centre, MOUSE_BUTTON_RIGHT)
			if kind == "rotate" and z._panel_state(id, z.panels[id]) != z._panel_state(id, []):
				bad.append("a right click does not turn the pipe back")
			elif kind != "rotate" and z.panels[id].size() != 1:
				bad.append("%s right click pressed something" % kind)
			z.last_device = device
			var rects: Array = z.PlayHud.key_rects(z, z._ui_font, keys, ChestPanel.KEYS_Y)
			if rects[0].position.x < 14.0 or rects[-1].end.x > 994.0:
				bad.append("%s %s prompts are wider than the room" % [kind, device])
			for what in ["undo", "reset", "leave"]:
				z.last_device = device
				z.panel_open = true
				z.panels = {id: [cell]}
				rects = z.PlayHud.key_rects(z, z._ui_font, keys, ChestPanel.KEYS_Y)
				var r: Rect2 = rects[actions.find(what)]
				# a click reads the prompts as drawn for the last device
				if ChestPanel.key_at(z, z._ui_font, kind, r.get_center()) != what:
					bad.append("%s prompt %s not found" % [kind, what])
				z._panel_do(what)
				if what == "leave" and z.panel_open or what != "leave" and not z.panels[id].is_empty():
					bad.append("%s %s did nothing" % [kind, what])
	for pair in [[KEY_SPACE, "panel_press"], [KEY_ENTER, "panel_press"], [KEY_E, "panel_press"], [KEY_Q, "panel_back"], [KEY_BACKSPACE, "panel_undo"], [KEY_R, "panel_reset"], [KEY_ESCAPE, "panel_leave"]]:
		var key := InputEventKey.new()
		key.keycode = pair[0]
		key.pressed = true
		if not InputMap.event_is_action(key, pair[1]):
			bad.append("key for " + pair[1])
	var y := InputEventJoypadButton.new()
	y.button_index = JOY_BUTTON_Y
	y.pressed = true
	if InputMap.event_is_action(y, "reset") or not InputMap.event_is_action(y, "panel_reset"):
		bad.append("Y resets the room")
	_check("every chest panel takes mouse clicks and its own keys, and its prompts work", seen.size() == 10 and bad.is_empty(), "seen %d, %s" % [seen.size(), str(bad)])
	view.queue_free()


# The pipe boards: unsolved and dry at the drains when first shown, solved by the stored presses (also after a
# trip through JSON), bolted pieces stay put, linked pieces turn together, and a mouse click turns a piece.
func pipe_checks() -> void:
	var Pipe := preload("res://prototype/game/panels/pipe_panel.gd")
	var ChestPanel := preload("res://prototype/game/chest_panel.gd")
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var z = ZONE.new()
	view.add_child(z)
	var bad := []
	var boards := 0
	for id in z.ROOMS:
		var ch: Dictionary = z.ROOMS[id]["chest"]
		if ch.get("type", "") != "rotate":
			continue
		boards += 1
		var start: Dictionary = ch["start"]
		var sol: Array = ch["solution"].map(func(i): return int(i))
		if Pipe.solved(start, []) or not Pipe.flow(start, Pipe.state(start, []))["fed"].is_empty():
			bad.append("%s starts fed" % id)
		if not Pipe.solved(start, sol) or not Pipe.solved(JSON.parse_string(JSON.stringify(start)), JSON.parse_string(JSON.stringify(sol))):
			bad.append("%s solution does not solve it" % id)
		var bolt := int(start["fixed"][0])
		if Pipe.state(start, [bolt]) != Pipe.state(start, []):
			bad.append("%s bolted piece turned" % id)
		for g in start["links"]:
			var now: Array = Pipe.state(start, [int(g[1])])
			if now[int(g[0])] == int(start["tiles"][int(g[0])]) and not int(start["tiles"][int(g[0])]) == 15:
				bad.append("%s linked piece did not turn" % id)
		# from any half-finished state (and any saved history) the board can still be solved: four presses on a
		# piece undo themselves, so finishing every piece's round of four leads back to the start
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for trial in 200:
			var hist := []
			for n in rng.randi_range(1, 40):
				hist.append(rng.randi_range(0, start["tiles"].size() - 1))
			var back := hist.duplicate()
			for i in hist:
				back.append_array([i, i, i])
			if not Pipe.solved(start, back + sol):
				bad.append("%s stuck after %s" % [id, hist])
				break
		# a click on a piece turns it, and a click on a bolted one records nothing
		z.cur = id
		z.panel_room = id
		z.panel_open = true
		z.panels = {}
		var l = z.layout()
		for cell in [sol[0], bolt]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = l.over_room_origin() + ChestPanel.pipe_cell(start, cell).get_center() * l.m
			z._input(click)
		if z.panels.get(id, []) != [sol[0]]:
			bad.append("%s clicks gave %s" % [id, z.panels.get(id, [])])
	_check("the pipe boards start unsolved, solve by their stored presses, and take mouse clicks", boards == 2 and bad.is_empty(), "boards %d, %s" % [boards, str(bad)])
	view.queue_free()


# Every action the game uses has a gamepad binding (buttons or sticks), so the controller works on every screen.
func gamepad_checks() -> void:
	var zc = ZONE.new()
	root.add_child(zc)
	var missing := []
	for a in ["move_up", "move_down", "move_left", "move_right", "interact", "cancel", "inspect", "inventory", "undo", "panel_press", "panel_back", "panel_undo", "panel_reset", "panel_leave", "tool_prev", "tool_next", "tool_use", "rotate", "flip", "pickup"]:
		var pad := false
		for ev in InputMap.action_get_events(a):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				pad = true
		if not pad:
			missing.append(a)
	_check("every action has a gamepad binding", missing.is_empty(), "missing %s" % str(missing))
	zc.queue_free()
	# simulated controller input: each event is matched against the actions the way the game matches it. A presses
	# interact, the left stick (past the deadzone) pushes move_left and not inside the deadzone, and the right
	# trigger uses a tool.
	var press := InputEventJoypadButton.new()
	press.button_index = JOY_BUTTON_A
	press.pressed = true
	var a_ok := InputMap.event_is_action(press, "interact")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = -1.0
	var stick_ok := InputMap.event_is_action(stick, "move_left")
	var dead_ok := absf(InputMap.action_get_deadzone("move_left") - 0.35) < 0.001  # the deadzone is set on the stick actions
	var trig := InputEventJoypadMotion.new()
	trig.axis = JOY_AXIS_TRIGGER_RIGHT
	trig.axis_value = 1.0
	var rt_ok := InputMap.event_is_action(trig, "tool_use")
	_check("simulated pad input: A, the stick past its deadzone, and the right trigger match their actions", a_ok and stick_ok and dead_ok and rt_ok, "A %s stick %s deadzone %s RT %s" % [a_ok, stick_ok, dead_ok, rt_ok])
	# the D-pad picks quick slots in a room, so it must not walk the hero: it is on dpad_* and not move_*
	var dpad := InputEventJoypadButton.new()
	dpad.button_index = JOY_BUTTON_DPAD_RIGHT
	dpad.pressed = true
	_check("the D-pad is a quick-slot key, not a walk key", InputMap.event_is_action(dpad, "dpad_right") and not InputMap.event_is_action(dpad, "move_right"))
	zc.queue_free()


# Every hero in assets.json has a sheet of 80 by 64 (5 frames by 4 directions), and every frame has pixels.
# The three heroes (knight, wizard, red cloak) must all be listed.
func hero_sheet_checks() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/art/assets.json"))
	var heroes: Dictionary = data.get("heroes", {}) if typeof(data) == TYPE_DICTIONARY else {}
	var missing := []
	for want in ["knight", "wizard", "cloak"]:
		if not heroes.has(want):
			missing.append("listed " + want)
	var bad := []
	for hid in heroes:
		var img := Image.load_from_file("res://prototype/art/" + str(heroes[hid]["sheet"]))
		if img == null or img.get_width() != 80 or img.get_height() != 64:
			bad.append("%s sheet size" % hid)
			continue
		for row in 4:
			for col in 5:
				var empty := true
				for y in 16:
					for x in 16:
						if img.get_pixel(col * 16 + x, row * 16 + y).a > 0.0:
							empty = false
				if empty:
					bad.append("%s frame %d,%d empty" % [hid, col, row])
	_check("all three heroes are listed, and every sheet has 5 by 4 frames with pixels", missing.is_empty() and bad.is_empty(), "missing %s bad %s" % [str(missing), str(bad)])



# The screen layout (game/layout.gd) at the three target sizes and some others: nothing overlaps or leaves the
# window, text fits its box, and the mouse finds the cell it is over.
func layout_checks() -> void:
	var Layout := preload("res://prototype/game/layout.gd")
	var Surface := preload("res://prototype/game/surface.gd")
	var PlayHud := preload("res://prototype/game/play_hud.gd")
	var BackpackScreen := preload("res://prototype/game/backpack_screen.gd")
	var ChestPanel := preload("res://prototype/game/chest_panel.gd")
	var CraftScreens := preload("res://prototype/game/craft_screens.gd")
	var PauseMenu := preload("res://prototype/game/pause_menu.gd")
	var Describe := preload("res://prototype/game/describe.gd")
	var bad: Array = []
	var expect := {Vector2i(1280, 720): [3, 272, 144], Vector2i(1920, 1080): [5, 240, 120], Vector2i(2560, 1440): [6, 544, 288]}
	var view := SubViewport.new()
	root.add_child(view)
	var z = ZONE.new()
	view.add_child(z)
	for size in expect.keys() + [Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(3840, 2160)]:
		var l = Layout.of(Vector2(size))
		var window := Rect2(Vector2.ZERO, Vector2(size))
		var say := func(what: String) -> void: bad.append("%dx%d: %s" % [size.x, size.y, what])
		if expect.has(size) and [l.scale, int(l.column.size.x), int(l.bar.size.y)] != expect[size]:
			say.call("scale, column, bar are %s" % [[l.scale, l.column.size.x, l.bar.size.y]])
		for pair in [[l.room_area, l.column], [l.room_area, l.bar], [l.column, l.bar]]:
			if pair[0].intersects(pair[1]):
				say.call("room, column and bar overlap")
		for r in [l.room_area, l.column, l.bar]:
			if not window.encloses(r):
				say.call("a region leaves the window")
		# column: the grid sits above the card, both inside the column
		var at: Dictionary = l.column_metrics()
		var col := Rect2(0, 0, at["w"], at["h"])
		var grid := Rect2(at["grid"], Vector2(10, 10) * at["cell"])
		if not col.encloses(grid) or not col.encloses(at["card"]) or grid.intersects(at["card"]):
			say.call("backpack column")
		# bar: the slots and the dialogue box sit inside it and apart
		var b: Dictionary = l.bar_metrics(z.USE_TOOLS.size())
		var bar := Rect2(0, 0, b["w"], b["h"])
		for r in b["slots"]:
			if not bar.encloses(r) or r.intersects(b["dialogue"]) or r.end.y + 16 > b["h"]:
				say.call("a tool slot")
		if not bar.encloses(b["dialogue"]):
			say.call("dialogue box outside the bar")
		# every room hint fits the dialogue box, and every item's name and line fit the column card
		var box: Rect2 = b["dialogue"]
		for id in z.ROOMS:
			var n: int = PlayHud.wrap_lines(z._ui_font, z.ROOMS[id]["hint"], box.size.x - 40.0, b["text"]).size()
			if n > b["lines"] or b["first"] + (n - 1) * b["text"] * b["leading"] > box.size.y - 4.0:
				say.call("hint of %s does not fit" % id)
		var card: Rect2 = at["card"]
		for item in z.ITEM_NAMES:
			var d: Dictionary = Describe.entry("items", item)
			var names: int = PlayHud.wrap_lines(z._ui_font, d.get("name", item), card.size.x - 32.0, 16).size()
			var lines: int = PlayHud.wrap_lines(z._ui_font, d.get("line", ""), card.size.x - 32.0, 16).size()
			if names > 2 or 16.0 + at["picture"] + 40.0 + (names + lines) * 24.0 > card.size.y:
				say.call("card text of %s does not fit" % item)
		# menus and overlays: inside the window, and their key prompts below them
		var full = Surface.new(z, l.screen_origin(), l.m)
		var over = Surface.new(z, l.over_room_origin(), l.m)
		if not window.encloses(full.rect(BackpackScreen.LEFT)) or not window.encloses(full.rect(BackpackScreen.RIGHT)) \
				or full.rect(BackpackScreen.LEFT).intersects(full.rect(BackpackScreen.RIGHT)):
			say.call("backpack panels")
		for menu in [["chest", ChestPanel.BOX, ChestPanel.KEYS_Y], ["workbench", CraftScreens.WORK_BOX, CraftScreens.WORK_KEYS_Y],
				["bag board", CraftScreens.BAG_BOX, CraftScreens.BAG_KEYS_Y], ["pause", PauseMenu.BOX, PauseMenu.KEYS_Y],
				["controls", PauseMenu.CONTROLS_BOX, PauseMenu.CONTROLS_KEYS_Y]]:
			var keys: Rect2 = over.rect(Rect2(504, menu[2] - 8.0, 1, 46))
			if not window.encloses(over.rect(menu[1])) or not window.encloses(keys) or keys.intersects(over.rect(menu[1])):
				say.call("%s menu" % menu[0])
		if PauseMenu.BOX.position.y + 76 + PauseMenu.ENTRIES.size() * 56 > PauseMenu.BOX.end.y:
			say.call("pause entries leave their box")
		# the mouse finds the room cell and the backpack cell under it
		view.size = size
		var origin: Vector2 = z._room_origin()
		var cell := Vector2i(2, 3)
		if z._room_cell_at(origin + (Vector2(cell) + Vector2(0.5, 0.5)) * l.tile) != cell or z._room_cell_at(origin - Vector2(1, 1)) != Vector2i(-1, -1):
			say.call("room mouse cell")
		if z.ROOMS[z.cur]["biome"] == "" and not l.room_area.encloses(Rect2(origin, Vector2(z._cols(), z._rows()) * l.tile)):
			say.call("room leaves its area")
		if z._bp_cell_at(full.pt(BackpackScreen.GRID_ORIGIN + (Vector2(cell) + Vector2(0.5, 0.5)) * BackpackScreen.CELL)) != cell:
			say.call("backpack mouse cell")
	view.queue_free()
	print("layout: %s" % ("ok" if bad.is_empty() else "FAILED " + "; ".join(bad)))
