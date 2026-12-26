extends SceneTree
## Renders one room of the prototype in a real window and saves the game viewport to a PNG, then quits.
## Captures only the game's own viewport, never the desktop.
## Run: Godot --path . -s res://prototype/shot.gd -- <room id> <output.png> [extra flags]
## Extra flags: "bag" opens the bag board, "bp" opens the backpack (with sample items), "warp:x,y" puts the mouse over a point for tooltips.

const ZONE := preload("res://prototype/zone.gd")

var frames := 0
var zone: Node2D = null


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		var args := OS.get_cmdline_user_args()
		for a in args:
			if a.begins_with("size:"):
				var wh := a.substr(5).split("x")
				DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
		zone = ZONE.new()
		root.add_child(zone)
		if args.size() >= 1:
			zone.cur = args[0]
			zone.pos = zone.ROOMS[zone.cur]["spawn"]
		zone.inv = {"shaft": 1, "head": 1, "rope": 1, "pyre": 1, "hammer": 1}
		if args.has("bag"):
			zone.bag_open = true
		if args.has("bp"):
			zone._bp_open()
		if args.has("demo"):
			# a shaft touching a head (craftable), and a saw with a pyre crystal beside it (powered)
			zone.inv = {"shaft": 1, "head": 1, "saw": 1, "pyre": 1}
			zone.bp_layout = {
				"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false},
				"head": {"origin": Vector2i(1, 1), "rot": 0, "flip": false},
				"saw": {"origin": Vector2i(2, 0), "rot": 0, "flip": false},
				"pyre": {"origin": Vector2i(2, 1), "rot": 0, "flip": false},
			}
			zone._bp_open()
			zone.bp_layout = {
				"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false},
				"head": {"origin": Vector2i(1, 1), "rot": 0, "flip": false},
				"saw": {"origin": Vector2i(2, 0), "rot": 0, "flip": false},
				"pyre": {"origin": Vector2i(2, 1), "rot": 0, "flip": false},
			}
		if args.has("side"):
			# the sample items in the always-on side panel, without opening the full backpack
			zone.inv = {"shaft": 1, "head": 1, "saw": 1, "pyre": 1, "rope": 1, "hammer": 1, "lodestone": 1}
			zone.bp_layout = {
				"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false},
				"head": {"origin": Vector2i(2, 0), "rot": 0, "flip": false},
				"saw": {"origin": Vector2i(3, 0), "rot": 0, "flip": false},
				"pyre": {"origin": Vector2i(1, 2), "rot": 0, "flip": false},
				"rope": {"origin": Vector2i(4, 2), "rot": 0, "flip": false},
				"hammer": {"origin": Vector2i(0, 3), "rot": 0, "flip": false},
				"lodestone": {"origin": Vector2i(3, 4), "rot": 0, "flip": false},
			}
		if args.has("pause"):
			zone.pause_open = true
		if args.has("menu"):
			zone.menu_open = true
		if args.has("panel"):
			zone.panel_open = true
			zone.panel_room = zone.cur
			zone.panel_cursor = 0
	if frames == 3:
		# "warp:x,y" moves the mouse over the game window, so hover tooltips show in the capture
		for a in OS.get_cmdline_user_args():
			if a.begins_with("warp:"):
				var parts := a.substr(5).split(",")
				Input.warp_mouse(Vector2(float(parts[0]), float(parts[1])))
	if frames == 12:
		var args := OS.get_cmdline_user_args()
		var out := "user://shot.png"
		if args.size() >= 2:
			out = args[1]
		var img := root.get_texture().get_image()
		img.save_png(out)
		print("saved ", out)
		return true
	return false
