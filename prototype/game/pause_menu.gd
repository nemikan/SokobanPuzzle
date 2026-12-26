extends RefCounted
# The pause menu, opened with Start. Entries are listed in ENTRIES: add a line to add an entry (Save and Load can go
# here later). Each entry is [label, action]; zone.gd runs the action when the entry is chosen.

const PlayHud := preload("res://prototype/game/play_hud.gd")

const BOX := Rect2(332, 150, 360, 290)
const ENTRIES := [
	["Resume", "resume"],
	["Reset room", "reset"],
	["Save game", "save"],
	["Load game", "load"],
	["Controls", "controls"],
]
const CONTROLS := [
	"Move: left stick, d-pad, or arrows and WASD",
	"A use / craft   B cancel   X inspect",
	"Y backpack   Back undo   Start pause",
	"LB RB pick a tool   RT use it",
	"Keyboard: E use, C inspect, I backpack, Z undo, R reset",
]
const TEXT := Color(0.94, 0.92, 0.88)
const GOLD := Color(0.93, 0.77, 0.38)


static func draw(z, font: Font, cursor: int, controls_view: bool) -> void:
	z.draw_rect(Rect2(0, 0, 1024, 576), Color(0.04, 0.03, 0.07, 0.6))
	PlayHud.frame(z, BOX, z.ui_stone)
	z.draw_string(font, BOX.position + Vector2(24, 40), "Paused" if not controls_view else "Controls", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
	if controls_view:
		var y := BOX.position.y + 76.0
		for line in CONTROLS:
			PlayHud.paragraph(z, font, Vector2(BOX.position.x + 24, y), line, BOX.size.x - 48, 16, TEXT, 2)
			y += 46.0
		PlayHud.key_bar(z, font, [["Esc", "Back"]], 684.0)
		return
	for i in ENTRIES.size():
		var r := Rect2(BOX.position.x + 40, BOX.position.y + 76 + i * 56, BOX.size.x - 80, 44)
		z.draw_rect(r, Color(0.12, 0.10, 0.18))
		if i == cursor:
			z.draw_rect(r.grow(3), Color.WHITE, false, 2.0)
		z.draw_string(font, r.position + Vector2(16, 30), ENTRIES[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXT)
	PlayHud.key_bar(z, font, [["E", "Choose"], ["Esc", "Resume"]], 684.0)
