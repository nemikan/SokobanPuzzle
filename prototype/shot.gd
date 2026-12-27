extends SceneTree
## Renders one room of the prototype in a real window and saves the game viewport to a PNG, then quits.
## Captures only the game's own viewport, never the desktop.
## Run: Godot --path . -s res://prototype/shot.gd -- <room id> <output.png> [extra flags]
## Extra flags: "bag" opens the bag board, "bp" opens the backpack (with sample items), "warp:x,y" puts the mouse over a point for tooltips.

const ZONE := preload("res://prototype/zone.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")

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
		# never read or write the player's own save; "home" shows the home screen ("home:hero", "home:replace")
		SaveGame.dir = "user://shot_saves_%d" % OS.get_process_id()
		SaveGame.prompt_on_start = false
		zone = ZONE.new()
		root.add_child(zone)
		for a in args:
			if a.begins_with("home"):
				zone.home = a.substr(5) if a.length() > 4 else "main"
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
		if args.has("big"):
			# a temporary 21 by 12 room, to check that bigger rooms draw, move and read at 3x
			var rows := []
			for y in 12:
				var row := ""
				for x in 21:
					var edge := x == 0 or y == 0 or x == 20 or y == 11
					if edge:
						row += "#"
					elif x == 4 and y == 3:
						row += "b"
					elif x == 7 and y == 6:
						row += "p"
					elif x == 15 and y == 4:
						row += "C"
					elif x == 10 and y == 8:
						row += "o"
					else:
						row += "."
				rows.append(row)
			zone.ROOMS["big"] = {"w": 21, "h": 12, "name": "Test Hall", "hint": "A larger room, to check the scale.", "spawn": Vector2i(2, 2), "rows": rows, "chest": {"type": "lights", "item": "shaft", "start": [0, 0, 0, 0, 0, 0, 0, 0, 0], "solution": []}, "pieces": []}
			zone.rooms["big"] = zone._fresh_room("big")
			zone.cur = "big"
			zone.pos = Vector2i(2, 2)
		if args.has("fx"):
			const EFX := preload("res://prototype/game/effects.gd")
			# spawn each effect part-way through its life, so a capture a few frames later still shows it
			EFX.spawn(zone, "dust", zone._cell_centre(Vector2i(5, 4)))
			EFX.spawn(zone, "ring", zone._cell_centre(Vector2i(8, 4)))
			EFX.spawn(zone, "sparkle", zone._cell_centre(Vector2i(11, 4)))
			# frames can be long in a headless capture, so the effects are held at their chosen point
			# held at 100 seconds long, so the time into each effect is a fraction of its life: 12%, 18% and 35%
			for f in zone.fx:
				f["dur"] = 100.0
			zone.fx[0]["t"] = 12.0
			zone.fx[1]["t"] = 18.0
			zone.fx[2]["t"] = 35.0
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
