extends SceneTree
## Renders every screen at each window size into an off-screen viewport and saves PNGs, then quits.
## Captures only the game's own viewport, never the desktop.
## Run: Godot --path . -s res://prototype/tools/shot_layout.gd -- <output folder> [WxH ...]

const ZONE := preload("res://prototype/zone.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")
const SCREENS := ["play", "backpack", "pause", "controls", "workbench", "bag", "chest_lights", "chest_sequence", "chest_rotate", "clue", "tooltip", "win", "prompt"]

var out := "user://layout_shots"
var sizes: Array = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
var jobs: Array = []
var view: SubViewport = null
var frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		sizes = []
		for a in args.slice(1):
			var wh := (a as String).split("x")
			sizes.append(Vector2i(int(wh[0]), int(wh[1])))
	DirAccess.make_dir_recursive_absolute(out)
	# never read or write the player's own save
	SaveGame.dir = "user://shot_saves_%d" % OS.get_process_id()
	SaveGame.prompt_on_start = false
	for s in sizes:
		for screen in SCREENS:
			jobs.append([s, screen])


func _setup(size: Vector2i, screen: String) -> void:
	view = SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var z = ZONE.new()
	view.add_child(z)
	z.inv = {"shaft": 1, "head": 1, "saw": 1, "pyre": 1, "rope": 1, "hammer": 1, "lodestone": 1}
	z.bp_layout = {
		"shaft": {"origin": Vector2i(0, 0), "rot": 0, "flip": false},
		"head": {"origin": Vector2i(2, 0), "rot": 0, "flip": false},
		"saw": {"origin": Vector2i(3, 0), "rot": 0, "flip": false},
		"pyre": {"origin": Vector2i(1, 2), "rot": 0, "flip": false},
		"rope": {"origin": Vector2i(4, 2), "rot": 0, "flip": false},
		"hammer": {"origin": Vector2i(0, 3), "rot": 0, "flip": false},
		"lodestone": {"origin": Vector2i(3, 4), "rot": 0, "flip": false},
	}
	match screen:
		"backpack":
			z.bp_open = true
			z.bp_sel = "saw"
		"pause":
			z.pause_open = true
		"controls":
			z.pause_open = true
			z.pause_view = true
		"workbench":
			z.menu_open = true
		"bag":
			z.bag_open = true
			z.bag_sel = "hammer"
		"chest_lights", "chest_sequence", "chest_rotate":
			var kind: String = screen.trim_prefix("chest_")
			for id in z.ROOMS:
				if z.ROOMS[id]["chest"].get("type", "") == kind:
					z.cur = id
					z.pos = z.ROOMS[id]["spawn"]
					z.panel_open = true
					z.panel_room = id
					break
		"clue":
			for id in z.ROOMS:
				if z.ROOMS[id]["chest"].get("type", "") == "sequence":
					z.cur = id
					z.pos = z.ROOMS[id]["spawn"]
					break
		"win":
			z.won = true
		"prompt":
			z.save_prompt = true
	# freeze the game so the screen stays as set up
	z.set_process(false)
	z.banner_room = z.cur
	z.banner_time = 3.0 if screen == "play" else 0.0
	if screen == "tooltip":
		z.hover_cell = Vector2i(0, 0)
		z.hover_cell = z.pos
		for p in z.rooms[z.cur]["boxes"]:
			z.hover_cell = p
			break
	z.queue_redraw()


func _process(_delta: float) -> bool:
	if view == null:
		if jobs.is_empty():
			return true
		_setup(jobs[0][0], jobs[0][1])
		frames = 0
		return false
	frames += 1
	if frames < 4:
		return false
	var path := "%s/%s_%d.png" % [out, jobs[0][1], (jobs[0][0] as Vector2i).x]
	view.get_texture().get_image().save_png(path)
	print("saved ", path)
	view.queue_free()
	view = null
	jobs.pop_front()
	return false
