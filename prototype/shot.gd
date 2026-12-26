extends SceneTree
## Renders the prototype in a real window and saves the game viewport to a PNG, then quits.
## Run: Godot --path . -s res://prototype/shot.gd -- <output.png>

const ZONE := preload("res://prototype/zone.gd")

var frames := 0
var zone: Node2D = null


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		zone = ZONE.new()
		root.add_child(zone)
		zone.inv = {"shaft": 1, "head": 1, "rope": 1, "pyre": 1}
		zone._bp_open()
	if frames == 10:
		var out := "user://shot.png"
		for arg in OS.get_cmdline_user_args():
			if arg.ends_with(".png"):
				out = arg
		var img := root.get_texture().get_image()
		img.save_png(out)
		print("saved ", out)
		return true
	return false
