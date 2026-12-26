extends SceneTree
## Headless check: plays each craft route through the real game code and reports whether the zone is won.
## Crate rooms replay the solver's verified solutions. Chests are opened by applying each room's stored
## light-panel solution. Everything else is walked with a breadth-first planner over the current room.
## Run: Godot --headless --path . -s res://prototype/selftest.gd

const ZONE := preload("res://prototype/zone.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")
const TRACE := false

var ran := false
var solutions := {}
var chest_solutions := {}
var failures: Array = []


func load_solutions() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))
	for id in data:
		if data[id]["solution"] != null:
			solutions[id] = data[id]["solution"]
		chest_solutions[id] = data[id]["chest"]["solution"]


func plan(z, goal: Vector2i) -> Array:
	# breadth-first search over the current room; the goal may be a gap or an object's neighbour
	var room: Dictionary = z.rooms[z.cur]
	var start: Vector2i = z.pos
	var prev := {start: null}
	var queue: Array = [start]
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if p == goal:
			var moves: Array = []
			var c: Vector2i = goal
			while prev[c] != null:
				var pr: Dictionary = prev[c]
				moves.push_front(pr["dir"])
				c = pr["from"]
			return moves
		for d in ZONE.DIR_VEC:
			var n: Vector2i = p + ZONE.DIR_VEC[d]
			if prev.has(n):
				continue
			if n != goal:
				if z._is_edge(n) or not z._floor(room, n) or room["boxes"].has(n):
					continue
			prev[n] = {"from": p, "dir": d}
			queue.append(n)
	return []


func goto_cell(z, goal: Vector2i) -> bool:
	if z.pos == goal:
		return true
	var moves := plan(z, goal)
	if moves.is_empty():
		failures.append("no path in %s from %s to %s" % [z.cur, z.pos, goal])
		return false
	for d in moves:
		z._move(d)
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
		if z._is_edge(n) or not z._floor(room, n) or room["boxes"].has(n):
			continue
		if z.pos != n and plan(z, n).is_empty():
			continue
		if not goto_cell(z, n):
			return false
		z._move(_dir_of(o - n))
		return true
	failures.append("cannot reach object %s in %s" % [ch, z.cur])
	return false


func run_step(z, step: String) -> bool:
	if step.begins_with("solve:"):
		var rid: String = step.substr(6)
		for d in solutions[rid]:
			z._move(d)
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
	if step.begins_with("gap:"):
		var d: String = step.substr(4)
		var before: String = z.cur
		var goal: Vector2i = ZONE.GAP[d]
		var moves := plan(z, goal)
		if moves.is_empty():
			failures.append("no path to gap %s in %s" % [d, z.cur])
			return false
		for m in moves:
			z._move(m)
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
		return true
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
		return true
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
		"goto:2,4", "solve:r1", "chest", "gap:S",
		"solve:r2", "chest", "gap:E",
		"solve:r3", "chest",
	]
	# The North Pass chest holds the only rope, so routes that need rope visit it first.
	var rope: Array = ["gap:N", "solve:r4", "chest", "gap:S"]

	var hammer: Array = common + [
		"obj:W", "I", "C0", "gap:N",
		"goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("hammer", hammer)

	var saw: Array = common + rope + [
		"obj:W", "I", "C1", "C3", "gap:S", "solve:r6", "check:r6",
		"goto:7,7", "face:S", "T2", "gap:S",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("saw", saw)

	var cutter: Array = common + rope + [
		"obj:W", "I", "C2", "gap:E", "chest",
		"goto:14,4", "face:E", "T3", "gap:E",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:cutter:0:3,1", "BAGCLOSE", "gap:E",
	]
	run_route("cutter", cutter)

	# Two-tool combinations. Shafts: 2. Heads: 1. Ropes: 1.
	var hammer_saw: Array = common + rope + [
		"obj:W", "I", "C0", "C1", "gap:N",
		"goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("hammer+saw", hammer_saw)
	var saw_hammer: Array = common + rope + [
		"obj:W", "I", "C1", "C0", "gap:N",
		"goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("saw+hammer (saw crafted first)", saw_hammer)
	# Cutter + Saw: both need the one rope, so the second craft is refused and the route cannot reach the exit.
	var cutter_saw: Array = common + rope + ["obj:W", "I", "C2", "C1"]
	run_route("cutter+saw", cutter_saw, false)
	# Hammer + Cutter: both need the one Heavy Head, so only one can be crafted.
	var hammer_cutter: Array = common + ["obj:W", "I", "C0", "C2"]
	run_route("hammer+cutter", hammer_cutter, false)

	# Coiled Rope: the one rope is the second way past the r6 log (Tether Hook) and the r4 boulder (Rope Ladder).
	var tether: Array = common + rope + [
		"obj:W", "I", "C0", "C4", "gap:S", "solve:r6", "check:r6",
		"goto:7,7", "face:S", "U:tether", "gap:S",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("tether (hammer for the bag)", tether)
	var ladder: Array = common + rope + [
		"obj:W", "I", "C0", "C5", "gap:N", "goto:7,1", "face:N", "U:ladder", "gap:N",
		"goto:7,3", "solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("ladder (hammer for the bag)", ladder)

	# Lodestone: no iron crate exists in the rooms yet, so these check the crate effect in r0 and do not win.
	var magnet: Array = ["grant:lodestone", "C6", "goto:1,5", "dir:E", "inject:3,5:metal", "U:magnet", "expect_box:2,5", "expect_empty:3,5"]
	run_route("magnet (crate effect only)", magnet, false)
	var repulsor: Array = ["grant:lodestone", "C7", "goto:1,5", "dir:E", "inject:2,5:metal", "U:repulsor", "expect_box:3,5", "expect_empty:2,5"]
	run_route("repulsor (crate effect only)", repulsor, false)
	if OS.get_cmdline_user_args().has("backpack"):
		backpack_checks()
	log_checks()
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
	island_walk_checks()
	describe_checks()
	hint_checks()
	hero_checks()
	save_checks()
	panel_checks()
	gamepad_checks()
	hero_sheet_checks()
	layout_checks()
	return true


# Side areas and the two-cell log piece, through the real game code (no route output, just checks).
# r8 (Log Gap) is entered from r5's south edge. Its solution drops the log into the pits and pushes the crate
# onto the plate. Without the log the crate fills the first pit and the plate is out of reach.
# r9 (Metal Cache) is entered from r4's west edge. Its metal crate on the side plate opens the gate.
func log_checks() -> void:
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/side_rooms.json"))
	var z = ZONE.new()
	root.add_child(z)
	var r8: Dictionary = side["r8"]
	var r9: Dictionary = side["r9"]
	z.cur = "r5"
	z.pos = Vector2i(7, 7)
	z._move("S")
	_check("r5 south edge leads into the Log Gap", z.cur == "r8" and z.pos == Vector2i(7, 1), "in %s at %s" % [z.cur, z.pos])
	_check("Log Gap starts with pits under the log", z.rooms["r8"]["tiles"][Vector2i(7, 4)] == "h")
	for d in r8["solution"]:
		z._move(d)
	_check("Log Gap is solved by the log and one crate", z._solved("r8"))
	_check("the gap pits are floor after the log falls", z.rooms["r8"]["tiles"][Vector2i(7, 4)] == "." and z.rooms["r8"]["tiles"][Vector2i(8, 4)] == ".")
	_check("the log is gone", z.rooms["r8"]["pieces"].is_empty())
	z.queue_free()

	# without the log: the same crate walk fails
	var z2 = ZONE.new()
	root.add_child(z2)
	var rows: Array = []
	for row in r8["rows"]:
		rows.append((row as String).replace("T", "."))
	z2.ROOMS["r8"]["rows"] = rows
	z2.ROOMS["r8"]["pieces"] = []
	z2.rooms["r8"] = z2._fresh_room("r8")
	z2.cur = "r8"
	z2.pos = z2.ROOMS["r8"]["spawn"]
	for d in r8["solution"]:
		z2._move(d)
	_check("without the log the Log Gap is not solved", not z2._solved("r8"))
	z2.queue_free()

	# Metal Cache: the gate opens only when the metal crate sits on the side plate
	var z3 = ZONE.new()
	root.add_child(z3)
	z3.cur = "r4"
	z3.pos = Vector2i(1, 4)
	z3._move("W")
	_check("r4 west edge leads into the Metal Cache", z3.cur == "r9" and z3.pos == Vector2i(14, 4), "in %s at %s" % [z3.cur, z3.pos])
	_check("cache gate starts shut", z3.rooms["r9"]["tiles"][Vector2i(4, 4)] == "g" and not z3._floor(z3.rooms["r9"], Vector2i(4, 4)))
	# the Repulsor Badge is the only way to move the metal crate; "U" in the solution uses it
	z3.inv["repulsor"] = 1
	for d in r9["solution"]:
		if d == "U":
			z3._use_tool("repulsor")
		else:
			z3._move(d)
	_check("the Repulsor Badge walks the metal crate onto the side plate", z3._solved("r9") and z3._floor(z3.rooms["r9"], Vector2i(4, 4)))
	z3.queue_free()

	# the Magnet Glove cannot push the same crate away from its plate, and the cache stays shut without the plate
	var z4 = ZONE.new()
	root.add_child(z4)
	z4.cur = "r9"
	z4.pos = Vector2i(14, 4)
	z4.rooms["r9"] = z4._fresh_room("r9")
	z4.inv["magnet"] = 1
	z4.rooms["r9"]["boxes"] = {Vector2i(11, 4): "metal"}  # a metal crate in the open, two cells north of the player
	z4.pos = Vector2i(11, 6)
	z4.facing = "N"
	z4._use_tool("magnet")
	_check("the Magnet Glove pulls the metal crate toward the player", z4.rooms["r9"]["boxes"].has(Vector2i(11, 5)))
	z4.queue_free()


# Side area checks: the Pit Pull (r10) with the Magnet Glove, and each side chest's own puzzle.
func side_checks() -> void:
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/side_rooms.json"))
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r0"
	z.pos = Vector2i(1, 4)
	z._move("W")
	_check("r0 west edge leads into the Pit Pull", z.cur == "r10" and z.pos == Vector2i(14, 4), "in %s at %s" % [z.cur, z.pos])
	_check("the metal crate sits past the pit", z.rooms["r10"]["boxes"].get(Vector2i(6, 4), "") == "metal" and z.rooms["r10"]["tiles"][Vector2i(7, 4)] == "h")
	# the route: the crate on the plate opens the gate, round the turn to the pull spot, then the Magnet Glove ("M")
	z.inv["magnet"] = 1
	for d in side["r10"]["solution"]:
		if d == "M":
			z._use_tool("magnet")
		else:
			z._move(d)
	_check("the Pit Pull route fills the pit with the metal crate", z.rooms["r10"]["tiles"][Vector2i(7, 4)] == "." and not z.rooms["r10"]["boxes"].has(Vector2i(6, 4)))
	goto_cell(z, Vector2i(3, 4))
	z._interact()
	for i in side["r10"]["chest"]["solution"]:
		z._panel_press(i)
	_check("the Pit Pull chest gives a Coiled Rope", int(z.inv.get("rope", 0)) == 1, "rope %s" % z.inv.get("rope", 0))
	z.queue_free()

	# Metal Cache chest (r9): behind the repulsor gate, with its own sequence lock
	var z9 = ZONE.new()
	root.add_child(z9)
	z9.cur = "r9"
	z9.pos = Vector2i(14, 4)
	z9.rooms["r9"] = z9._fresh_room("r9")
	z9.inv["repulsor"] = 1
	for d in side["r9"]["solution"]:
		if d == "U":
			z9._use_tool("repulsor")
		else:
			z9._move(d)
	goto_cell(z9, Vector2i(3, 4))
	z9._interact()
	for i in side["r9"]["chest"]["solution"]:
		z9._panel_press(i)
	_check("the Metal Cache chest gives a Hardened Steel Head", int(z9.inv.get("head", 0)) == 1, "head %s" % z9.inv.get("head", 0))
	z9.queue_free()

	# Log Gap chest (r8): behind the log, with its own toggle-chain lock
	var z8 = ZONE.new()
	root.add_child(z8)
	z8.cur = "r8"
	z8.pos = Vector2i(7, 1)
	z8.rooms["r8"] = z8._fresh_room("r8")
	for d in side["r8"]["solution"]:
		z8._move(d)
	goto_cell(z8, Vector2i(11, 6))
	z8._move("E")  # faces the chest at (12,6)
	z8._interact()
	for i in side["r8"]["chest"]["solution"]:
		z8._panel_press(i)
	_check("the Log Gap chest gives a Pyre Crystal", int(z8.inv.get("pyre", 0)) == 1, "pyre %s" % z8.inv.get("pyre", 0))
	z8.queue_free()

	# a metal crate cannot be pushed by hand: the player stays put and the crate stays
	var zm = ZONE.new()
	root.add_child(zm)
	zm.cur = "r9"
	zm.rooms["r9"] = zm._fresh_room("r9")
	zm.rooms["r9"]["boxes"] = {Vector2i(11, 5): "metal"}
	zm.pos = Vector2i(11, 6)
	zm._move("N")
	_check("a metal crate cannot be pushed by hand", zm.pos == Vector2i(11, 6) and zm.rooms["r9"]["boxes"].get(Vector2i(11, 5)) == "metal")
	zm.queue_free()

	# mouse drag in the backpack: a drop on free cells moves the item, a drop on another item sends it back
	var zb = ZONE.new()
	root.add_child(zb)
	zb.bp_layout = {"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false},
		"head": {"origin": Vector2i(5, 5), "rot": 0, "flip": false}}
	zb.inv = {"shaft": 1, "head": 1}
	zb.drag_item = "shaft"
	zb.drag_from = Vector2i(0, 0)
	zb.drag_grab = Vector2i(0, 0)
	zb._bp_end_drag(Vector2i(3, 3))
	_check("a drag onto free cells moves the item", zb.bp_layout["shaft"]["origin"] == Vector2i(3, 3))
	zb.drag_item = "shaft"
	zb.drag_from = Vector2i(3, 3)
	zb.drag_grab = Vector2i(0, 0)
	zb._bp_end_drag(Vector2i(5, 5))
	_check("a drag onto another item sends it back", zb.bp_layout["shaft"]["origin"] == Vector2i(3, 3))
	zb.queue_free()


# Motion checks: the drawn position of the player and of a pushed crate, sampled each frame of a held walk and a
# push, in the real zone code. Steps must be even, with no frame that stands still between two cells.
func motion_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r0"
	z.pos = Vector2i(2, 4)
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
	zc.pos = Vector2i(3, 4)
	zc.rooms["r0"]["boxes"] = {Vector2i(4, 4): true}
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
# backpack, then the Magnet Glove (Pit Pull) or the Repulsor Badge (Metal Cache). Each ends with the cache chest.
func lodestone_replays() -> void:
	var common: Array = [
		"solve:r0", "chest", "gap:E",
		"goto:2,4", "solve:r1", "chest", "gap:S",
		"solve:r2", "chest", "gap:E",
		"solve:r3", "chest",
	]
	var rope: Array = ["gap:N", "solve:r4", "chest", "gap:S"]
	var to_gatehouse: Array = common + rope + [
		"obj:W", "I", "C0", "gap:N",
		"goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "chest",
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
		_check("%s branch: the early r1 chest gave the lodestone" % branch, int(z.inv.get("lodestone", 0)) == 1, "lodestone %s" % z.inv.get("lodestone", 0))
		# the Gatehouse door: a shaft and a rope touching in the backpack (no bag board needed); it gives a Pyre Crystal
		z.bp_layout["shaft"] = {"origin": Vector2i(0, 0), "rot": 0, "flip": false}
		z.bp_layout["rope"] = {"origin": Vector2i(1, 0), "rot": 0, "flip": false}
		var pyres: int = int(z.inv.get("pyre", 0))
		z._check_gate2()
		z._bp_sync()
		_check("%s branch: the second door gives a Pyre Crystal" % branch, z.gate2_open and int(z.inv.get("pyre", 0)) == pyres + 1)
		z._craft(6 if branch == "magnet" else 7)
		z._bp_sync()
		_check("%s branch: the lodestone becomes the %s" % [branch, branch], int(z.inv.get(branch, 0)) == 1)
		# walk back to the cache's entrance: Gatehouse, north pass, workshop, south-west, north, west, Pit Pull or Metal Cache
		var back: Array = ["gap:S", "gap:S"] if branch == "magnet" else ["gap:S", "gap:W"]
		if branch == "magnet":
			back += ["gap:W", "gap:N", "gap:W", "gap:W"]
		for step in back:
			run_step(z, step)
		var solution: String = side_solution(branch)
		var cache: String = "r10" if branch == "magnet" else "r9"
		_check("%s branch: reached the %s" % [branch, cache], z.cur == cache, "in %s" % z.cur)
		for d in solution:
			if d == "M" or d == "U":
				z._use_tool("magnet" if d == "M" else "repulsor")
			else:
				z._move(d)
		goto_cell(z, Vector2i(3, 4))
		z._interact()
		var chest: Dictionary = side_chest(cache)
		for i in chest["solution"]:
			z._panel_press(i)
		var reward: String = str(chest["item"])
		_check("%s branch: the cache chest gives a %s" % [branch, reward], int(z.inv.get(reward, 0)) >= 1, "%s %s" % [reward, z.inv.get(reward, 0)])
		z.queue_free()

	# a wooden crate that fills the pit does not open the way: the metal crate still blocks the corridor
	var zp = ZONE.new()
	root.add_child(zp)
	zp.cur = "r10"
	zp.rooms["r10"] = zp._fresh_room("r10")
	zp.rooms["r10"]["tiles"][Vector2i(7, 4)] = "."
	zp.rooms["r10"]["boxes"][Vector2i(11, 6)] = true  # the wooden crate on the plate, so the gate is open
	zp.pos = Vector2i(8, 4)
	_check("a wooden crate in the pit leaves the metal crate blocking the way to the chest", plan(zp, Vector2i(3, 4)).is_empty())
	zp.queue_free()


func side_solution(branch: String) -> String:
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/side_rooms.json"))
	return side["r10" if branch == "magnet" else "r9"]["solution"]


func side_chest(cache: String) -> Dictionary:
	var side: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/side_rooms.json"))
	return side[cache]["chest"]


# East Thicket: the Magnet Glove parks the metal crate in the niche at (5,6), which opens the west pocket as a
# shorter way to the south corridor. Without the magnet the room is as before.
func east_thicket_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r5"
	z.rooms["r5"] = z._fresh_room("r5")
	z.pos = Vector2i(1, 4)
	var before: Array = plan(z, Vector2i(6, 7))
	_check("the south corridor is reached the long way while the metal crate blocks the pocket", before.size() > 0, "%d moves" % before.size())
	z.pos = Vector2i(5, 5)
	z.facing = "S"
	z.inv["magnet"] = 1
	z._use_tool("magnet")
	_check("the Magnet Glove parks the metal crate in the niche", z.rooms["r5"]["boxes"].get(Vector2i(5, 6)) == "metal" and not z.rooms["r5"]["boxes"].has(Vector2i(5, 7)))
	z.pos = Vector2i(1, 4)
	var after: Array = plan(z, Vector2i(6, 7))
	_check("with the crate parked, the pocket is a shorter way to the south corridor", after.size() > 0 and after.size() < before.size(), "%d moves, was %d" % [after.size(), before.size()])
	z.queue_free()


# North Pass: the chest opens only once the crate here is solved, and a Repulsor Badge can drive the metal crate up
# the column into the boulder, smashing both, and walk out north.
func north_pass_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r4"
	z.rooms["r4"] = z._fresh_room("r4")
	z.pos = Vector2i(3, 2)
	z.facing = "N"
	z._interact()
	_check("the North Pass chest stays locked until its crate is solved", not z.panel_open)
	z.pos = z.ROOMS["r4"]["spawn"]
	var solution: String = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))["r4"]["solution"]
	for d in solution:
		z._move(d)
	_check("the North Pass crate is solved", z._solved("r4"))
	goto_cell(z, Vector2i(3, 2))
	z.facing = "N"
	z._interact()
	_check("solving the crate opens the North Pass chest", z.panel_open)
	z.queue_free()

	var zb = ZONE.new()
	root.add_child(zb)
	zb.cur = "r4"
	zb.rooms["r4"] = zb._fresh_room("r4")
	zb.pos = zb.ROOMS["r4"]["spawn"]
	zb.inv["repulsor"] = 1
	var solution_b: String = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))["r4"]["solution"]
	for d in solution_b:
		zb._move(d)
	goto_cell(zb, Vector2i(9, 5))
	zb._move("W")  # faces the metal crate at (8,5)
	zb._use_tool("repulsor")
	_check("the badge slides the metal crate west into the column", zb.rooms["r4"]["boxes"].get(Vector2i(7, 5)) == "metal")
	goto_cell(zb, Vector2i(7, 6))
	# U = the badge, N = a step north; the crate climbs to the boulder, which smashes both
	for d in "NUNUNUNUNUNN":
		if d == "U":
			zb._use_tool("repulsor")
		else:
			zb._move(d)
	_check("the metal crate smashes the boulder", zb.rooms["r4"]["tiles"].get(Vector2i(7, 0), "") == "." and not zb.rooms["r4"]["boxes"].has(Vector2i(7, 1)))
	_check("the North Pass exit opens to the Gatehouse", zb.cur == "r7", "in %s" % zb.cur)
	zb.queue_free()


# Oil Dispenser: a safe first use on a plain floor in an empty room. Two oiled cells let a crate slide.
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
	_check("the Oil Dispenser oils the floor in front of the player", z.rooms["oiltest"]["tiles"][Vector2i(5, 4)] == "i")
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
	z.pos = Vector2i(7, 1)
	z._move("N")
	_check("the middle doorway on a side leads to its own room", z.cur == "r1" and z.pos == Vector2i(7, 1), "in %s at %s" % [z.cur, z.pos])
	z.cur = "r0"
	z.pos = Vector2i(12, 1)
	z._move("N")
	_check("a second doorway on the same side leads to a different room", z.cur == "r2" and z.pos == Vector2i(12, 1), "in %s at %s" % [z.cur, z.pos])
	z.queue_free()


# Oil Arch (r11): a crate under a low arch. The player never stands on the arch; pushed without oil the crate stops
# on the floor past it and is stranded. With the floor oiled, one shove slides it onto the plate, which opens the door.
func arch_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.cur = "r3"
	z.pos = Vector2i(2, 1)
	z._move("N")
	_check("the Workshop's second doorway leads into the Oil Arch", z.cur == "r11" and z.pos == Vector2i(2, 1), "in %s at %s" % [z.cur, z.pos])
	goto_cell(z, Vector2i(3, 3))
	z._move("E")
	_check("without oil the shove puts the crate on the floor past the arch, and the player stays", z.rooms["r11"]["boxes"].has(Vector2i(5, 3)) and z.pos == Vector2i(3, 3))
	z._move("E")
	_check("the player cannot step under the arch to push the crate again", z.rooms["r11"]["boxes"].has(Vector2i(5, 3)) and z.pos == Vector2i(3, 3) and not z._solved("r11"))
	z.queue_free()

	var zo = ZONE.new()
	root.add_child(zo)
	zo.cur = "r11"
	zo.rooms["r11"] = zo._fresh_room("r11")
	zo.pos = Vector2i(2, 1)
	zo.inv["oil"] = 1
	goto_cell(zo, Vector2i(5, 4))
	zo.facing = "N"
	zo._use_tool("oil")
	_check("the Oil Dispenser oils the floor past the arch", zo.rooms["r11"]["tiles"][Vector2i(5, 3)] == "i")
	goto_cell(zo, Vector2i(3, 3))
	zo._move("E")
	_check("with the floor oiled, one shove carries the crate onto the plate", zo.rooms["r11"]["boxes"].has(Vector2i(6, 3)) and zo._solved("r11"))
	goto_cell(zo, Vector2i(14, 4))
	zo._move("E")
	_check("the plate opens the Oil Arch's door into the Gatehouse", zo.cur == "r7", "in %s" % zo.cur)
	zo.queue_free()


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


# The Glue Gap and Glue Cellar, played through the game with the solver's move strings (lower case = glue
# in that direction). Each string is the shortest solution the solver finds in tools/test_glue_route.py.
const GLUE_GAP_PATH := "NWWWWWWWWWWSWnWNEEEEEEEEEEESENNNNNN"
const GLUE_CELLAR_PATH := "WWSSWWNENwWWWWWWWWW"

func _replay(z, path: String) -> void:
	for ch in path:
		if ch in "nswe":
			z.facing = ch.to_upper()
			z._use_tool("glue")
		else:
			z._move(ch)


func glue_route_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.inv["glue"] = 1
	z.cur = "r3"
	z.rooms["r3"] = z._fresh_room("r3")
	z.pos = Vector2i(13, 1)
	z.facing = "N"
	z._move("N")
	_check("the Workshop's north edge leads into the Glue Gap", z.cur == "r12" and z.pos == Vector2i(13, 7), "in %s at %s" % [z.cur, z.pos])
	z.pos = Vector2i(13, 7)
	z.rooms["r12"] = z._fresh_room("r12")
	z.inv["glue"] = 1
	_replay(z, GLUE_GAP_PATH)
	_check("the Glue Gap is walked through with one glue charge (%d moves)" % GLUE_GAP_PATH.length(), z.cur == "r12" and z.pos == Vector2i(13, 1) and int(z.rooms["r12"]["glue_left"]) == 0, "in %s at %s" % [z.cur, z.pos])
	z._move("N")
	_check("the north door leads out into the Gatehouse", z.cur == "r7" and z.pos == Vector2i(13, 1), "in %s at %s" % [z.cur, z.pos])
	z.queue_free()

	var zc = ZONE.new()
	root.add_child(zc)
	zc.inv["glue"] = 1
	zc.cur = "r13"
	zc.rooms["r13"] = zc._fresh_room("r13")
	zc.pos = Vector2i(14, 5)
	zc.facing = "W"
	_replay(zc, GLUE_CELLAR_PATH)
	_check("the Glue Cellar is walked through to its chest (%d moves)" % GLUE_CELLAR_PATH.length(), zc.cur == "r13" and zc.pos == Vector2i(2, 5), "in %s at %s" % [zc.cur, zc.pos])
	zc.queue_free()

# The Gale Rune's gust, mirroring tools/test_gale.py: each rule has one case here.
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

# The Gale Rune as a tool: its charge is spent by a gust, undo brings the crate and the charge back, and a reset refills.
func gale_tool_checks() -> void:
	var z = _gust_room("galetool", "#..b..........#", 1)
	z.inv["gale"] = 1
	z.facing = "E"
	z._use_tool("gale")
	_check("the Gale Rune tool moves the crate and spends its charge", z.rooms["galetool"]["boxes"].has(Vector2i(4, 4)) and int(z.rooms["galetool"]["gale_left"]) == 0)
	z._undo()
	_check("undo brings the crate back and refills the Gale Rune charge", z.rooms["galetool"]["boxes"].has(Vector2i(3, 4)) and int(z.rooms["galetool"]["gale_left"]) == 1)
	z._use_tool("gale")
	z._reset_room()
	_check("a room reset refills the Gale Rune charge", int(z.rooms["galetool"]["gale_left"]) == 1)
	z.queue_free()

# Gust Island (r14): the solver's 12-move solution, played through the game. R, U, L, D are gusts in that direction.
const GUST_ISLAND_PATH := "SSSRSSSEEEEU"

func island_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.inv["gale"] = 1
	z.cur = "r14"
	z.rooms["r14"] = z._fresh_room("r14")
	z.pos = Vector2i(4, 1)
	var gust_of := {"R": "E", "U": "N", "L": "W", "D": "S"}
	for ch in GUST_ISLAND_PATH:
		if gust_of.has(ch):
			z.facing = gust_of[ch]
			z._use_tool("gale")
		else:
			z._move(ch)
	_check("Gust Island is solved by two gusts and the walk (%d moves)" % GUST_ISLAND_PATH.length(), z._solved("r14") and int(z.rooms["r14"]["gale_left"]) == 0, "solved %s, charges %s" % [z._solved("r14"), z.rooms["r14"]["gale_left"]])
	z.queue_free()

# The walk to Gust Island with no glue: Workshop north edge, the Glue Gap's south chamber, the Glue Cellar's
# west edge, its south pocket, then the island. Walking letters are moves, R/U are gusts.
const ISLAND_WALK := "NWWWWWWNWWWWWWNWWWSSWWSSSSRSSSEEEEU"

func island_walk_checks() -> void:
	var z = ZONE.new()
	root.add_child(z)
	z.inv["gale"] = 1
	z.inv["glue"] = 0
	z.cur = "r3"
	z.rooms["r3"] = z._fresh_room("r3")
	z.pos = Vector2i(13, 1)
	z.facing = "N"
	var gust_of := {"R": "E", "U": "N", "L": "W", "D": "S"}
	for ch in ISLAND_WALK:
		if gust_of.has(ch):
			z.facing = gust_of[ch]
			z._use_tool("gale")
		else:
			z._move(ch)
	_check("the Gust Island is reached from the Workshop without glue, and solved with the rune", z.cur == "r14" and z._solved("r14") and int(z.rooms["r14"]["gale_left"]) == 0, "in %s, solved %s" % [z.cur, z._solved("r14")])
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
# game that still wins, refused files that leave the game unchanged, and the start prompt.
func save_checks() -> void:
	failures.clear()
	var head: Array = ["solve:r0", "chest", "gap:E", "goto:2,4", "solve:r1", "chest", "gap:S",
		"solve:r2", "chest", "gap:E", "solve:r3", "chest"]
	var tail: Array = ["obj:W", "I", "C0", "gap:N", "goto:7,1", "face:N", "T1", "gap:N", "goto:7,3",
		"solve:r7", "chest", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E"]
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
	_save_check("a loaded game still wins the route", cont.won, str(failures))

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

	# start prompt: shows when a save exists; C continues it, N starts new
	SaveGame.write(prog, 0)
	SaveGame.prompt_on_start = true
	var pc = ZONE.new()
	root.add_child(pc)
	nodes.append(pc)
	_save_check("start prompt shows when a save exists", pc.save_prompt)
	SaveGame.prompt_key(pc, KEY_C)
	_save_check("continue loads the saved game", not pc.save_prompt and SaveGame.capture(pc) == SaveGame.capture(prog), _field_diff(SaveGame.capture(prog), SaveGame.capture(pc)))
	var pn = ZONE.new()
	root.add_child(pn)
	nodes.append(pn)
	SaveGame.prompt_key(pn, KEY_N)
	_save_check("one N press only asks to confirm", pn.save_prompt)
	SaveGame.prompt_key(pn, KEY_N)
	_save_check("a second N press starts a new game at the first room", not pn.save_prompt and pn.cur == "r0" and pn.pos == pn.ROOMS["r0"]["spawn"])
	var pa = ZONE.new()
	root.add_child(pa)
	nodes.append(pa)
	pa.last_device = "pad"
	SaveGame.prompt_button(pa, JOY_BUTTON_A)
	_save_check("controller A continues the saved game", not pa.save_prompt and SaveGame.capture(pa) == SaveGame.capture(prog))
	var py = ZONE.new()
	root.add_child(py)
	nodes.append(py)
	SaveGame.prompt_button(py, JOY_BUTTON_Y)
	SaveGame.prompt_button(py, JOY_BUTTON_Y)
	_save_check("controller Y twice starts a new game", not py.save_prompt and py.cur == "r0")
	SaveGame.prompt_on_start = false
	var info := SaveGame.slot_info(0)
	_save_check("slot info names the saved room", info["exists"] and info["ok"] and info["room"] != "", str(info))
	_save_check("tests use their own save folder", SaveGame.dir != "user://saves")
	glue_save_checks()
	charge_save_checks()
	for n in nodes:
		n.queue_free()
	_remove_test_folder()


func _replay_char(z, ch: String) -> void:
	if ch in "nswe":
		z.facing = ch.to_upper()
		z._use_tool("glue")
	else:
		z._move(ch)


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
	z.pos = Vector2i(13, 7)
	z.facing = "N"
	var split := -1
	var saved := {}
	var err := ""
	for i in GLUE_GAP_PATH.length():
		_replay_char(z, GLUE_GAP_PATH[i])
		if split < 0 and not z.rooms["r12"]["fused"].is_empty() and _fused_over_deep(z):
			split = i + 1
			err = SaveGame.write(z, 0)
			saved = SaveGame.capture(z)
	_save_check("the Glue Gap has a fused crate with one end over the deep gap", split > 0, "split at %d" % split)
	var w = ZONE.new()
	root.add_child(w)
	var lerr := SaveGame.load_slot(w, 0)
	_save_check("the halfway save loads the same", err == "" and lerr == "" and SaveGame.capture(w) == saved, err + lerr + _field_diff(saved, SaveGame.capture(w)))
	for i in range(split, GLUE_GAP_PATH.length()):
		_replay_char(w, GLUE_GAP_PATH[i])
	_save_check("the loaded game finishes the Glue Gap as the unsaved one does", w.cur == "r12" and w.pos == Vector2i(13, 1) and SaveGame.capture(w) == SaveGame.capture(z), _field_diff(SaveGame.capture(z), SaveGame.capture(w)))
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

	# adjacency augment: a pyre touching the saw powers it
	var z = ZONE.new()
	root.add_child(z)
	z.inv = {"saw": 1, "pyre": 1}
	z.bp_layout = {"saw": {"origin": Vector2i(0, 0), "rot": 0, "flip": false}, "pyre": {"origin": Vector2i(3, 0), "rot": 0, "flip": false}}
	_check("pyre beside saw powers it", z._saw_powered() and z._tool_works("saw", "v"))
	z.bp_layout["pyre"]["origin"] = Vector2i(3, 2)
	_check("pyre apart does not power saw", not z._saw_powered() and not z._tool_works("saw", "v"))
	z.bp_layout["pyre"]["origin"] = Vector2i(0, 1)
	_check("pyre under saw edge powers it", z._saw_powered())
	z.queue_free()

	# workbench: two parts must touch in the bag before the shaft-and-rope saw can be made
	z = ZONE.new()
	root.add_child(z)
	z.inv = {"shaft": 1, "rope": 1}
	z.bp_layout = {"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false}, "rope": {"origin": Vector2i(3, 3), "rot": 0, "flip": false}}
	z._craft_from_bench(1)
	_check("apart parts do not craft", int(z.inv.get("saw", 0)) == 0 and int(z.inv.get("shaft", 0)) == 1 and z.message.find("next to each other") >= 0)
	z.bp_layout["rope"]["origin"] = Vector2i(1, 0)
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
	z.pos = Vector2i(1, 4)
	z.facing = "N"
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
	zc.pos = Vector2i(2, 4)
	zc.pos = Vector2i(6, 1)  # r0 (7, 1) is a wall; (0, 4) is the open west gap, so it is not used
	zc.facing = "E"
	zc._inspect()
	_check("inspect names the wall the player faces", zc.message.begins_with("Wall."), "message '%s'" % zc.message)
	zc.facing = "E"
	zc.pos = Vector2i(5, 3)
	zc._inspect()
	_check("inspect names the crate the player faces", zc.message.begins_with("Crate."), "message '%s'" % zc.message)
	# every image the game draws loads from art/assets.json (none falls back to the placeholder)
	var tile_names := ["floor0", "floor1", "floor2", "floor3", "floor4", "floor5", "wall_face", "wall_face_w", "wall_face_e", "wall_face_we", "wall_block", "wall_cap", "gate", "bagdoor", "plate", "exit", "crate", "crate_on", "chest", "chest_open", "boulder", "vine", "log", "bench", "bagboard", "ice", "pit", "roll_log", "laser", "switch", "decor_pebble", "decor_grass", "decor_flower"]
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


# Every action the game uses has a gamepad binding (buttons or sticks), so the controller works on every screen.
func gamepad_checks() -> void:
	var zc = ZONE.new()
	root.add_child(zc)
	var missing := []
	for a in ["move_up", "move_down", "move_left", "move_right", "interact", "cancel", "inspect", "inventory", "undo", "reset", "tool_prev", "tool_next", "tool_use", "rotate", "flip", "pickup"]:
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
		if not l.room_area.encloses(Rect2(origin, Vector2(z._cols(), z._rows()) * l.tile)):
			say.call("room leaves its area")
		if z._bp_cell_at(full.pt(BackpackScreen.GRID_ORIGIN + (Vector2(cell) + Vector2(0.5, 0.5)) * BackpackScreen.CELL)) != cell:
			say.call("backpack mouse cell")
	view.queue_free()
	print("layout: %s" % ("ok" if bad.is_empty() else "FAILED " + "; ".join(bad)))
