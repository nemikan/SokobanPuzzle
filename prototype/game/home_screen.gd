extends RefCounted
# The home screen: Continue, New game and Quit, then the hero choice. z.home names the page that is open
# ("" while playing, "main", "replace" or "hero") and z.home_cursor the choice on it. Keyboard, controller and
# mouse all end in confirm() and back(). Drawn in 1280x720 design units, over a hall that fills the window.

const Controls := preload("res://prototype/game/controls.gd")
const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")
const SaveGame := preload("res://prototype/game/save_game.gd")

# The game's name, on the title screen and the window. Change it here. The project name in project.godot stays as
# it is: Godot names the save folder after it, so renaming that would leave existing saves behind.
const TITLE := "EquipPuzzles"

const TEXT := Color(0.94, 0.92, 0.88)
const MUTED := Color(0.78, 0.75, 0.86)
const GOLD := Color(0.93, 0.77, 0.38)
const WARN := Color(1.0, 0.86, 0.45)
const PLATE := Color(0.12, 0.10, 0.18)

const MENU_BOX := Rect2(440, 270, 400, 224)
const ASK_BOX := Rect2(320, 220, 640, 300)
const HERO_CARD := Vector2(240, 260)
const HERO_Y := 230.0
const HERO_GAP := 40.0
const KEYS_Y := 632.0
const WALK := [0, 1, 0, 2]  # sheet columns: the chosen hero walks on the spot


static func open(z) -> void:
	z.home = "main"
	z.home_cursor = 0
	z.home_note = ""
	z.pause_open = false
	z.message_time = 0.0
	z.banner_room = ""
	z.queue_redraw()


# The choices on the open page, as [label, action]. On the hero page the actions are hero ids.
static func entries(z) -> Array:
	match z.home:
		"main":
			var out: Array = []
			if SaveGame.has_save(0):
				out.append(["Continue", "continue"])
			out.append(["New game", "new"])
			out.append(["Quit", "quit"])
			return out
		"replace":
			return [["Keep my save", "keep"], ["Start over", "replace"]]
		"hero":
			var out: Array = []
			for id in z.heroes:
				out.append([str(z.heroes[id].get("name", id)), id])
			return out
	return []


# Where each choice sits, in design units.
static func rects(z) -> Array:
	var out: Array = []
	var n := entries(z).size()
	for i in n:
		match z.home:
			"main":
				out.append(Rect2(MENU_BOX.position + Vector2(40, 24 + i * 64), Vector2(MENU_BOX.size.x - 80, 48)))
			"replace":
				out.append(Rect2(ASK_BOX.position + Vector2(40 + i * 290, 208), Vector2(270, 52)))
			"hero":
				var total := n * HERO_CARD.x + (n - 1) * HERO_GAP
				out.append(Rect2(Vector2(640 - total * 0.5 + i * (HERO_CARD.x + HERO_GAP), HERO_Y), HERO_CARD))
	return out


static func update(z) -> void:
	var step := 0
	if Controls.menu_just("down") or Controls.menu_just("right"):
		step = 1
	elif Controls.menu_just("up") or Controls.menu_just("left"):
		step = -1
	if step != 0:
		move(z, step)
	if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("ui_accept"):
		confirm(z)
	elif Input.is_action_just_pressed("cancel") or Input.is_action_just_pressed("ui_cancel"):
		back(z)


static func move(z, step: int) -> void:
	var n := entries(z).size()
	if n > 0:
		z.home_cursor = posmod(z.home_cursor + step, n)


static func confirm(z) -> void:
	var list := entries(z)
	if z.home_cursor < 0 or z.home_cursor >= list.size():
		return
	var action: String = list[z.home_cursor][1]
	if z.home == "hero":
		z._new_game(action)
		return
	match action:
		"continue":
			var err := SaveGame.load_slot(z, 0)
			if err != "":
				z.home_note = err  # stay here, so a bad save is never replaced without being asked
		"new":
			if SaveGame.has_save(0):
				_page(z, "replace")
			else:
				_page(z, "hero")
		"quit":
			z.get_tree().quit()
		"keep":
			back(z)
		"replace":
			_page(z, "hero")


static func back(z) -> void:
	if z.home == "hero" or z.home == "replace":
		_page(z, "main")


static func _page(z, page: String) -> void:
	z.home = page
	z.home_cursor = 0
	z.home_note = ""
	if page == "hero":
		z.home_cursor = maxi(0, z.heroes.keys().find(z.hero))


static func mouse(z, event: InputEvent) -> void:
	if not (event is InputEventMouse):
		return
	var l = z.layout()
	var at: Vector2 = (event.position - l.screen_origin()) / l.m
	var list := rects(z)
	for i in list.size():
		if list[i].has_point(at):
			z.home_cursor = i
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				confirm(z)
			return


# ---------- drawing ----------

static func draw(z, font: Font) -> void:
	var l = z.layout()
	_hall(z, l)
	var u := Surface.new(z, l.screen_origin(), l.m)
	var title := TITLE
	if z.home == "hero":
		title = "CHOOSE YOUR HERO"
	var size := 32 if z.home == "hero" else 64
	_centred(u, font, 156.0 + 4.0, title, size, Color(0.0, 0.0, 0.0, 0.7), 4.0)
	_centred(u, font, 156.0, title, size, GOLD)
	var list := entries(z)
	var at := rects(z)
	match z.home:
		"main":
			PlayHud.frame(u, MENU_BOX, z.ui_stone)
			for i in list.size():
				_button(u, font, at[i], list[i][0], i == z.home_cursor)
			if z.home_note != "":
				PlayHud.paragraph(u, font, Vector2(320, 540), z.home_note, 640.0, 16, WARN, 3)
			elif SaveGame.has_save(0):
				_centred(u, font, 540.0, _save_line(z), 16, TEXT)
		"replace":
			PlayHud.frame(u, ASK_BOX, z.ui_stone)
			var o := ASK_BOX.position
			u.draw_string(font, o + Vector2(40, 60), "Start a new game?", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
			PlayHud.paragraph(u, font, o + Vector2(40, 112), "Your saved game is replaced when you pick a new hero.", ASK_BOX.size.x - 80, 16, TEXT, 3)
			for i in list.size():
				_button(u, font, at[i], list[i][0], i == z.home_cursor)
		"hero":
			for i in list.size():
				_hero_card(z, u, font, at[i], list[i][1], list[i][0], i == z.home_cursor)
	var keys: Array = [["E", "Choose"]]
	if z.home != "main":
		keys.append(["Esc", "Back"])
	# key_bar centres on x 504; shift its surface so it centres on the screen
	PlayHud.key_bar(z, Surface.new(z, l.screen_origin() + Vector2(136, 0) * l.m, l.m), font, keys, KEYS_Y)


# "Workshop, as the Knight": where the saved game is.
static func _save_line(z) -> String:
	var info := SaveGame.slot_info(0)
	if not info["ok"]:
		return ""
	var line := str(info["room"])
	if z.heroes.has(info["hero"]):
		line += "  -  " + str(z.heroes[info["hero"]].get("name", info["hero"]))
	return line


static func _centred(u, font: Font, y: float, text: String, size: int, color: Color, shift: float = 0.0) -> void:
	var px: int = u.text_size(size)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / u.k
	u.draw_string(font, Vector2(640.0 - w * 0.5 + shift, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func _button(u, font: Font, r: Rect2, label: String, on: bool) -> void:
	u.draw_rect(r, Color(0.24, 0.19, 0.32) if on else PLATE)
	if on:
		u.draw_rect(r.grow(3), GOLD, false, 3.0)
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	u.draw_string(font, Vector2(r.get_center().x - w * 0.5, r.get_center().y + 8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD if on else TEXT)


static func _hero_card(z, u, font: Font, r: Rect2, id: String, name: String, on: bool) -> void:
	PlayHud.frame(u, r, z.ui_stone, Color.WHITE if on else Color(0.62, 0.62, 0.66))
	if on:
		u.draw_rect(r.grow(4), GOLD, false, 3.0)
	var col: int = WALK[int(Time.get_ticks_msec() / 180) % WALK.size()] if on else 0
	var dest := Rect2(r.position + Vector2((r.size.x - 160) * 0.5, 28), Vector2(160, 160))
	u.draw_texture_rect_region(z.hero_tex.get(id, z.placeholder_tex), dest, Rect2(col * 16, 0, 16, 16))
	var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	u.draw_string(font, Vector2(r.get_center().x - w * 0.5, r.end.y - 30), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GOLD if on else MUTED)


# A stone hall filling the window, dimmed, with torches on its back wall.
static func _hall(z, l) -> void:
	var t: float = l.tile
	var cols := int(ceil(l.size.x / t))
	var rows := int(ceil(l.size.y / t))
	for y in rows:
		for x in cols:
			var r := Rect2(Vector2(x, y) * t, Vector2(t, t))
			if y == rows - 1:
				z._spr("wall_cap", r)
			elif x == 0 or x == cols - 1 or y == 0:
				z._spr("wall_block", r)
			elif y == 1:
				z._spr("wall_face", r)
			else:
				z._spr("floor%d" % (z._hash(Vector2i(x, y)) % 6), r)
	z.draw_rect(Rect2(Vector2(t, t * 2), Vector2((cols - 2) * t, t * 0.25)), Color(0, 0, 0, 0.3))
	z.draw_rect(Rect2(Vector2.ZERO, l.size), Color(0.03, 0.02, 0.07, 0.55))
	var now := Time.get_ticks_msec() / 1000.0
	var k: float = t / 48.0
	var i := 0
	for x in [3, int(cols * 0.3), int(cols * 0.7), cols - 4]:
		var c := Vector2((x + 0.5) * t, 1.45 * t)
		var flicker := 1.0 + 0.08 * sin(now * 9.0 + i * 2.1) + 0.05 * sin(now * 23.0 + i)
		for ring in [70.0, 46.0, 26.0]:
			z.draw_circle(c, ring * k * flicker, Color(1.0, 0.66, 0.28, 0.07))
		z.draw_rect(Rect2(c + Vector2(-4, 2) * k, Vector2(8, 14) * k), Color(0.32, 0.26, 0.22))
		z.draw_circle(c + Vector2(0, -3) * k, 5.0 * k * flicker, Color(1.0, 0.62, 0.2))
		z.draw_circle(c + Vector2(0, -5) * k, 2.5 * k * flicker, Color(1.0, 0.9, 0.5))
		i += 1
