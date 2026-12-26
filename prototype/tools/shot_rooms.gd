extends SceneTree
## Saves a picture of each room as the game draws it, from an off-screen viewport, then quits.
## Run: Godot --path . --minimized -s res://prototype/tools/shot_rooms.gd -- <output folder> [room id ...]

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
		z.cur = ids[0]
		z.pos = z.ROOMS[z.cur]["spawn"]
		z.set_process(false)
		z.queue_redraw()
		frames = 0
		return false
	frames += 1
	if frames < 4:
		return false
	view.get_texture().get_image().save_png("%s/%s.png" % [out, ids[0]])
	view.queue_free()
	view = null
	ids.pop_front()
	return ids.is_empty()
