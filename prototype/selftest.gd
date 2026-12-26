extends SceneTree
## Headless check: plays each craft route through the real game code and reports whether the zone is won.
## Crate rooms replay the solver's verified solutions from rooms.json. Everything else is walked with a
## breadth-first planner over the current room, so mazes do not need hand-written paths.
## Run: Godot --headless --path . -s res://prototype/selftest.gd

const ZONE := preload("res://prototype/zone.gd")

const TRACE := false

var ran := false
var solutions := {}
var failures: Array = []


func load_solutions() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://prototype/rooms.json"))
	for id in data:
		if data[id]["solution"] != null:
			solutions[id] = data[id]["solution"]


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


func face(z, d: String) -> void:
	z._move(d)


func run_step(z, step: String) -> bool:
	if step.begins_with("moves:"):
		for d in step.substr(6):
			z._move(d)
		return true
	if step.begins_with("solve:"):
		var rid: String = step.substr(6)
		for d in solutions[rid]:
			z._move(d)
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
		var ch := step.substr(4)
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
			if TRACE:
				print("    object %s at %s, standing at %s, pos now %s" % [ch, o, n, z.pos])
			face(z, _dir_of(o - n))
			return true
		failures.append("cannot reach object %s in %s" % [ch, z.cur])
		return false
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
	failures.append("unknown step %s" % step)
	return false


func _dir_of(v: Vector2i) -> String:
	for d in ZONE.DIR_VEC:
		if ZONE.DIR_VEC[d] == v:
			return d
	return "E"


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
	# Every crate room is solved from its spawn (goto first where the entry is not the spawn).
	var common: Array = [
		"solve:r0", "gap:E",
		"goto:2,4", "solve:r1", "obj:c", "I", "obj:f", "I", "gap:S",
		"solve:r2", "obj:h", "I", "obj:r", "I", "gap:E",
		"solve:r3", "obj:d", "I",
	]
	var hammer: Array = common + [
		"obj:W", "I", "C0", "gap:N",
		"solve:r4", "obj:f", "I", "goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "obj:B", "I", "BAG:hammer:1:0,0", "BAGCLOSE", "gap:E",
	]
	run_route("hammer", hammer)
	var cutter: Array = common + [
		"obj:W", "I", "C2", "gap:E",
		"solve:r5", "obj:f", "I", "goto:14,4", "face:E", "T3", "gap:E",
		"goto:7,3", "solve:r7", "obj:B", "I", "BAG:cutter:0:3,1", "BAGCLOSE", "gap:E",
	]
	run_route("cutter", cutter)
	var saw: Array = common + [
		"obj:W", "I", "C1", "C3", "gap:S",
		"solve:r6", "obj:f", "I", "goto:7,7", "face:S", "T2", "gap:S",
		"goto:7,3", "solve:r7", "obj:B", "I", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("saw", saw)

	# Two-tool combinations. Shafts: 2 (Storeroom + Workshop). Heads: 1. Ropes: 1 (Switch Room).
	# Hammer + Saw: shafts for both, the one head, the one rope. Checked in both craft orders.
	var hammer_saw: Array = common + [
		"obj:W", "I", "C0", "C1", "gap:N",
		"solve:r4", "obj:f", "I", "goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "obj:B", "I", "BAG:hammer:1:0,0", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("hammer+saw", hammer_saw)
	var saw_hammer: Array = common + [
		"obj:W", "I", "C1", "C0", "gap:N",
		"solve:r4", "obj:f", "I", "goto:7,1", "face:N", "T1", "gap:N",
		"goto:7,3", "solve:r7", "obj:B", "I", "BAG:hammer:1:0,0", "BAG:saw:0:2,0", "BAGCLOSE", "gap:E",
	]
	run_route("saw+hammer (saw crafted first)", saw_hammer)
	# Cutter + Saw: both need the one rope, so the second craft is refused and the route cannot reach the exit.
	var cutter_saw: Array = common + [
		"obj:W", "I", "C2", "C1",
	]
	run_route("cutter+saw", cutter_saw, false)
	# Hammer + Cutter: both need the one Heavy Head, so only one can be crafted.
	var hammer_cutter: Array = common + ["obj:W", "I", "C0", "C2"]
	run_route("hammer+cutter", hammer_cutter, false)
	return true
