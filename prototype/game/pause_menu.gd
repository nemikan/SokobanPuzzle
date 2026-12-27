extends RefCounted
# The pause menu, opened with Start. Entries are listed in ENTRIES: add a line to add an entry (Save and Load can go
# here later). Each entry is [label, action]; zone.gd runs the action when the entry is chosen.

const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")

const BOX := Rect2(324, 60, 360, 420)
const CONTROLS_BOX := Rect2(204, 80, 600, 400)
const KEYS_Y := 496.0
const CONTROLS_KEYS_Y := 500.0
const ENTRIES := [
	["Resume", "resume"],
	["Reset room", "reset"],
	["Save game", "save"],
	["Load game", "load"],
	["Controls", "controls"],
	["Main menu", "home"],
]
const CONTROLS := [
	"Move: left stick, d-pad, or arrows and WASD",
	"A use / craft   B cancel   X inspect",
	"Y backpack   Back undo   Start pause",
	"LB RB pick a tool   RT use it",
	"Keyboard: E use, C inspect, I backpack, Z undo, R reset",
	"Chest puzzles: click, or move and press",
]
const TEXT := Color(0.94, 0.92, 0.88)
const GOLD := Color(0.93, 0.77, 0.38)


static func draw(z, font: Font, cursor: int, controls_view: bool) -> void:
	var l = z.layout()
	z.draw_rect(l.room_area, Color(0.04, 0.03, 0.07, 0.6))
	var u := Surface.new(z, l.over_room_origin(), l.m)
	var box := CONTROLS_BOX if controls_view else BOX
	PlayHud.frame(u, box, z.ui_stone)
	u.draw_string(font, box.position + Vector2(24, 40), "Paused" if not controls_view else "Controls", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
	if controls_view:
		var y := box.position.y + 80.0
		for line in CONTROLS:
			PlayHud.paragraph(u, font, Vector2(box.position.x + 24, y), line, box.size.x - 48, 16, TEXT, 2)
			y += 60.0
		PlayHud.key_bar(z, u, font, [["Esc", "Back"]], CONTROLS_KEYS_Y)
		return
	for i in ENTRIES.size():
		var r := Rect2(BOX.position.x + 40, BOX.position.y + 76 + i * 56, BOX.size.x - 80, 44)
		u.draw_rect(r, Color(0.12, 0.10, 0.18))
		if i == cursor:
			u.draw_rect(r.grow(3), Color.WHITE, false, 2.0)
		u.draw_string(font, r.position + Vector2(16, 30), ENTRIES[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	PlayHud.key_bar(z, u, font, [["E", "Choose"], ["Esc", "Resume"]], KEYS_Y)
