extends SceneTree
## Saves a picture of each room as the game draws it, from an off-screen viewport, then quits.
## Run: Godot --path . --minimized -s res://prototype/tools/shot_rooms.gd -- <output folder> [room id ...]
## A room id can be followed by the player's cell, such as f1@19,12, to look at one part of a large area,
## and by a facing and a tool to use there, such as f2@16,7!E:cutter.

const ZONE := preload("res://prototype/zone.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")

var ids: Array = []
var out := ""
var view: SubViewport = null
var frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	ids = Array(args.slice(1))
	DirAccess.make_dir_recursive_absolute(out)
	# never read or write the player's own save
	SaveGame.dir = "user://shot_saves_%d" % OS.get_process_id()
	SaveGame.prompt_on_start = false


func _process(_delta: float) -> bool:
	if view == null:
		view = SubViewport.new()
		view.size = Vector2i(1280, 720)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		var z = ZONE.new()
		view.add_child(z)
		if ids.is_empty():
			ids = z.ROOMS.keys()
		var use: PackedStringArray = str(ids[0]).split("!")
		var at: PackedStringArray = use[0].split("@")
		z.cur = at[0]
		z.pos = z.ROOMS[z.cur]["spawn"]
		if at.size() > 1:
			z.pos = Vector2i(int(at[1].split(",")[0]), int(at[1].split(",")[1]))
		z.player_from = z.pos
		z.Wild.enter(z)
		if use.size() > 1:
			var how: PackedStringArray = use[1].split(":")
			z.facing = how[0]
			z.inv[how[1]] = 1
			z._use_tool(how[1])
			if not z.wild.is_empty():
				z.wild["t"] = z.wild["end"] * (float(how[2]) if how.size() > 2 else 1.0)
		z.set_process(false)
		z.queue_redraw()
		frames = 0
		return false
	frames += 1
	if frames < 4:
		return false
	view.get_texture().get_image().save_png("%s/%s.png" % [out, str(ids[0]).replace(":", "_")])
	view.queue_free()
	view = null
	ids.pop_front()
	return ids.is_empty()
