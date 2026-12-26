extends SceneTree
## Headless check: plays each craft route through the real move code and reports whether the zone is won.
## Run: Godot --headless --path . -s res://prototype/selftest.gd

const ZONE := preload("res://prototype/zone.gd")

var ran := false


func rep(d: String, n: int) -> Array:
	var a: Array = []
	for i in n:
		a.append(d)
	return a


func join(parts: Array) -> Array:
	var out: Array = []
	for p in parts:
		out.append_array(p)
	return out


func common_to_workshop() -> Array:
	# r0: push crate onto plate, leave through the gate
	var r0 := join([rep("E", 7), ["N"], rep("E", 5), ["S", "E"]])
	# r1: push crate south onto plate, take the shaft, then the pyre crystal, leave south
	var r1 := join([["N", "N", "E", "E", "S", "S", "N", "N"], rep("E", 8), ["I"], rep("S", 4), ["E", "I"], rep("W", 5), ["S", "S"]])
	# r2: push both crates onto plates, take head and rope, leave east
	var r2 := join([["W", "W", "S", "S", "S", "S", "N", "N", "N"], rep("E", 5), rep("S", 3), rep("W", 8), ["S", "I"], ["N"], rep("E", 11), ["S", "I"], ["N", "N", "E", "E"]])
	return join([r0, r1, r2])


func run_route(label: String, seq: Array) -> void:
	var z = ZONE.new()
	root.add_child(z)
	for step in seq:
		match step:
			"I":
				z._interact()
			"T1":
				z._use_tool("hammer")
			"T2":
				z._use_tool("saw")
			"T3":
				z._use_tool("cutter")
			"C0":
				z._craft(0)
			"C1":
				z._craft(1)
			"C2":
				z._craft(2)
			"C3":
				z._craft(3)
			"BR":
				z._bag_rotate()
			"BP":
				z._bag_place()
			"BC":
				z.bag_open = false
			"BS:hammer":
				z._bag_select("hammer")
			"BS:saw":
				z._bag_select("saw")
			"BS:cutter":
				z._bag_select("cutter")
			"BCUR:0,0":
				z.bag_cursor = Vector2i(0, 0)
			"BCUR:2,0":
				z.bag_cursor = Vector2i(2, 0)
			"BCUR:3,1":
				z.bag_cursor = Vector2i(3, 1)
			_:
				z._move(step)
	print("%s: won=%s room=%s pos=%s inv=%s aug_saw=%s msg=%s" % [label, z.won, z.cur, z.pos, z.inv, z.aug_saw, z.message])
	z.queue_free()


func _process(_delta: float) -> bool:
	if ran:
		return false
	ran = true
	# Hammer route: craft hammer at the bench, break the boulder, bag the hammer, exit east
	var hammer := join([common_to_workshop(), rep("E", 7), ["N", "I", "C0", "W", "N", "N", "N", "N"], ["N"], rep("N", 6), ["T1", "N"], ["N", "N", "N"], rep("E", 5), ["N", "I", "BS:hammer", "BR", "BP", "BC", "S"], rep("E", 2), ["E"]])
	run_route("hammer", hammer)

	# Cutter route: craft precision cutter (head + rope), go east through the thicket, bag it, exit east
	var cutter := join([common_to_workshop(), rep("E", 7), ["N", "I", "C2"], rep("E", 6), ["E"], rep("E", 13), ["T3", "E"], rep("E", 11), ["N", "I", "BS:cutter", "BCUR:3,1", "BP", "BC", "S"], rep("E", 2), ["E"]])
	run_route("cutter", cutter)

	# Saw route: craft hand saw (shaft + rope), augment it with the pyre crystal, go south through the creek, bag it, exit east
	var saw := join([common_to_workshop(), rep("E", 7), ["N", "I", "C1", "C3"], ["W"], rep("S", 4), rep("S", 6), ["T2", "S"], rep("S", 3), rep("E", 5), ["N", "I", "BS:saw", "BCUR:2,0", "BP", "BC", "S"], rep("E", 2), ["E"]])
	run_route("saw", saw)
	return true
