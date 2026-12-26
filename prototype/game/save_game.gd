extends RefCounted
## Save and load. Everything that persists lives in one dictionary (see FIELDS); a new field goes there.
## The dictionary is written as JSON with tagged values, so Vector2i and dictionary keys survive the round trip.
## A save that is missing, damaged or from a newer version is refused before anything changes, so the player
## keeps the game they are in. Nothing here draws on its own except the start prompt, drawn by draw_prompt().
##
## Slots: slot 0 is the game's save (autosave, F5 and the start prompt use it). Slots 1 and 2 are free for a home
## screen to use later through write(), load_slot(), slot_info() and delete_slot().
##
## Usage from zone.gd: SaveGame.autosave(self), SaveGame.manual_save(self), SaveGame.manual_load(self),
## SaveGame.start_prompt_needed(), SaveGame.draw_prompt(self, font), SaveGame.prompt_key(self, keycode).

const Surface := preload("res://prototype/game/surface.gd")
const PlayHud := preload("res://prototype/game/play_hud.gd")

const VERSION := 1  # bump when the layout changes, and add a step to _upgrade() that reads the old layout
const SLOTS := 3

# Zone variables that make up a save. A new persistent variable in zone.gd must be listed here.
const FIELDS := [
	"cur", "pos", "facing", "rooms", "inv", "collected", "panels", "aug_saw", "gate2_open", "won",
	"bag_rot", "bag_placed", "bp_layout", "floor_items",
]

# Tests point this at a separate folder so no real save is touched. The game uses the default.
static var dir := "user://saves"
# The selftest turns this off, so test zones never open the start prompt.
static var prompt_on_start := true

static var _new_armed := false  # the first N or Y press asks to confirm the new game
static var _bad := false  # set by _dec when a value does not have the shape the encoder writes


static func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [dir, slot]


static func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(slot_path(slot))


static func delete_slot(slot: int) -> void:
	if has_save(slot):
		var d := DirAccess.open(dir)
		if d != null:
			d.remove("slot_%d.json" % slot)


# What a slot holds, without changing any game. {"exists", "ok", "room", "saved_at"}.
static func slot_info(slot: int) -> Dictionary:
	var got := _read_file(slot)
	if got.get("reason", "") == "missing":
		return {"exists": false, "ok": false, "room": "", "saved_at": ""}
	var f: Dictionary = got.get("file", {})
	return {
		"exists": true,
		"ok": got["ok"],
		"room": str(f.get("room", "")),
		"saved_at": str(f.get("saved_at", "")),
	}


# Writes the zone's state to a slot. Returns "" on success, or a message for the player.
static func write(z, slot: int = 0) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"room": str(z.ROOMS[z.cur]["name"]),
		"layouts": _layouts(z),
		"state": _enc(capture(z)),
	}
	var text := JSON.stringify(file)
	var path := slot_path(slot)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "The game could not be saved (%s)." % error_string(FileAccess.get_open_error())
	f.store_string(text)
	f.close()
	var d := DirAccess.open(dir)
	if d == null:
		return "The game could not be saved (no save folder)."
	# write to a temporary file first, so a crash mid-save cannot leave a half-written save
	if d.rename(tmp.get_file(), path.get_file()) != OK:
		d.remove(path.get_file())
		if d.rename(tmp.get_file(), path.get_file()) != OK:
			return "The game could not be saved (the old save could not be replaced)."
	return ""


# Loads a slot into the zone. Returns "" on success, or a message for the player; the zone is unchanged on failure.
static func load_slot(z, slot: int = 0) -> String:
	var got := _read_file(slot)
	if not got["ok"]:
		return _reason_text(got["reason"])
	var state = _decode_state(got["file"].get("state", null))
	if state == null:
		return _reason_text("damaged")
	# a room whose layout changed since the save starts fresh; the items, tools and opened chests are kept
	var changed := []
	if typeof(state.get("rooms")) == TYPE_DICTIONARY:
		var saved_layouts = got["file"].get("layouts", {})
		var now := _layouts(z)
		for id in state["rooms"].keys():
			if typeof(saved_layouts) != TYPE_DICTIONARY or saved_layouts.get(id, "") != now.get(id, ""):
				state["rooms"].erase(id)
				changed.append(id)
		if changed.has(state.get("cur")) and z.ROOMS.has(state["cur"]):
			state["pos"] = z.ROOMS[state["cur"]]["spawn"]
	var problem := _check(z, state)
	if problem != "":
		return _reason_text(problem)
	apply(z, state)
	for id in changed:
		z._return_room_items(id)
	return ""


# A short fingerprint of every room's layout, stored with a save to notice rooms that were redesigned since.
static func _layouts(z) -> Dictionary:
	var out := {}
	for id in z.ROOMS:
		out[id] = ("\n".join(PackedStringArray(z.ROOMS[id]["rows"])) + str(z.ROOMS[id]["pieces"])).md5_text()
	return out


static func capture(z) -> Dictionary:
	z._bp_sync()  # the backpack layout is derived from the items; bring it up to date before reading it
	var s := {}
	for f in FIELDS:
		var v = z.get(f)
		if v is Dictionary or v is Array:
			v = v.duplicate(true)
		s[f] = v
	return s


static func apply(z, s: Dictionary) -> void:
	for f in FIELDS:
		z.set(f, s[f])
	# rebuild any room the save does not hold (a room added later), and fit the zone's own helpers
	var rooms := {}
	for id in z.ROOMS:
		rooms[id] = s["rooms"][id] if s["rooms"].has(id) else z._fresh_room(id)
	z.rooms = rooms
	# transient state: never restored, so the player is never stuck in a menu or a drag
	z.undo_stack = []
	z.panel_open = false
	z.menu_open = false
	z.bag_open = false
	z.bp_open = false
	z.bag_sel = ""
	z.bp_sel = ""
	z.drag_item = ""
	z.buffered_dir = ""
	z.anim_t = 1.0
	z.box_anim = {}
	z.save_prompt = false
	z._bp_sync()
	z.queue_redraw()


# Autosave after a change the player would not want to replay (room entry, chest, craft). A failure is shown
# but never stops play.
static func autosave(z) -> void:
	var err := write(z, 0)
	if err != "":
		z._show(err)


static func manual_save(z) -> void:
	var err := write(z, 0)
	z._show(err if err != "" else "Game saved. F9 loads it.")


static func manual_load(z) -> void:
	var err := load_slot(z, 0)
	z._show(err if err != "" else "Game loaded.")


static func start_prompt_needed() -> bool:
	_new_armed = false
	return prompt_on_start and has_save(0)


# Keyboard and controller share one path. C or Enter (A) continues. N (Y) asks once, and a second press starts
# a new game, so one slip cannot replace the save.
static func prompt_key(z, keycode: int) -> void:
	if keycode == KEY_C or keycode == KEY_ENTER or keycode == KEY_KP_ENTER:
		_choose_continue(z)
	elif keycode == KEY_N:
		_choose_new(z)
	elif keycode == KEY_ESCAPE:
		_new_armed = false


static func prompt_button(z, button: int) -> void:
	if button == JOY_BUTTON_A:
		_choose_continue(z)
	elif button == JOY_BUTTON_Y:
		_choose_new(z)
	elif button == JOY_BUTTON_B:
		_new_armed = false


static func _choose_continue(z) -> void:
	var err := load_slot(z, 0)
	if err != "":
		z.save_prompt = false
		z._show(err + " Starting a new game.")
	else:
		z._show("Continued your saved game.")


static func _choose_new(z) -> void:
	if not _new_armed:
		_new_armed = true
		return
	_new_armed = false
	z.save_prompt = false
	z._show("New game. The save is replaced the next time you save.")


static func draw_prompt(z, font: Font) -> void:
	var l = z.layout()
	z.draw_rect(Rect2(Vector2.ZERO, l.size), Color(0.0, 0.0, 0.0, 0.6))
	var u := Surface.new(z, l.screen_origin(), l.m)
	var box := Rect2(Vector2(340, 230), Vector2(600, 260))
	z._panel(u, box)
	var o := box.position
	var info := slot_info(0)
	u.draw_string(font, o + Vector2(30, 52), "A saved game was found", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, z.TEXT_C)
	u.draw_string(font, o + Vector2(30, 92), "Last saved in: %s" % info["room"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, z.MUTED_C)
	_choice(z, u, font, o + Vector2(30, 140), "A", "Enter", "Continue")
	_choice(z, u, font, o + Vector2(30, 190), "Y", "N", "New game")
	if _new_armed:
		PlayHud.paragraph(u, font, o + Vector2(30, 224), "Press N or Y again to start a new game.", 540.0, 16, z.WARN_C, 2, 1.25)
	else:
		PlayHud.paragraph(u, font, o + Vector2(30, 224), "A new game replaces the save when you next save.", 540.0, 16, z.MUTED_C, 2, 1.25)


# One choice line: a controller button (its coloured disc) or a keycap, then the words.
static func _choice(z, u, font: Font, at: Vector2, pad_label: String, keycap: String, text: String) -> void:
	if z.last_device == "pad":
		var c := at + Vector2(15, -6)
		var col: Color = PlayHud.PAD_COLOR.get(pad_label, Color(0.8, 0.8, 0.8))
		u.draw_circle(c, 15.0, col)
		u.draw_circle(c, 15.0, Color(0.09, 0.07, 0.10), false, 2.0)
		u.draw_string(font, c + Vector2(-8, 7), pad_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.08, 0.06, 0.08))
		u.draw_string(font, at + Vector2(42, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, z.TEXT_C)
	else:
		var w := 26.0 + 12.0 * keycap.length()
		var r := Rect2(at + Vector2(0, -22), Vector2(w, 30))
		u.draw_rect(r, Color(0.16, 0.14, 0.22))
		u.draw_rect(r, Color(0.93, 0.77, 0.38), false, 2.0)
		u.draw_string(font, r.position + Vector2(8, 22), keycap, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.93, 0.77, 0.38))
		u.draw_string(font, at + Vector2(w + 14, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, z.TEXT_C)


# ---------- reading and checking ----------

# {"ok": true, "file": parsed} or {"ok": false, "reason": "missing" | "damaged" | "newer"}
static func _read_file(slot: int) -> Dictionary:
	if not has_save(slot):
		return {"ok": false, "reason": "missing"}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(slot_path(slot)))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "damaged"}
	var v = parsed.get("version", null)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return {"ok": false, "reason": "damaged"}
	var version := int(v)
	if version > VERSION:
		return {"ok": false, "reason": "newer", "file": parsed}
	if version < 1:
		return {"ok": false, "reason": "damaged"}
	return {"ok": true, "file": _upgrade(parsed, version)}


# Older layouts are converted here one version at a time. Version 1 is the first, so nothing to convert yet.
static func _upgrade(parsed: Dictionary, _version: int) -> Dictionary:
	return parsed


static func _reason_text(reason: String) -> String:
	match reason:
		"missing":
			return "There is no saved game."
		"newer":
			return "That save was made by a newer version of the game."
		_:
			return "The save file is damaged, so it was not loaded. Your game is unchanged."


# Returns "" when the state can be applied, or "damaged" when a part of it is missing or the wrong shape.
static func _check(z, s: Dictionary) -> String:
	for f in FIELDS:
		if not s.has(f):
			return "damaged"
	if typeof(s["cur"]) != TYPE_STRING or not z.ROOMS.has(s["cur"]):
		return "damaged"
	if not _in_room(z, s["cur"], s["pos"]):
		return "damaged"
	for f in ["inv", "collected", "panels", "bag_rot", "bag_placed", "bp_layout", "floor_items", "rooms"]:
		if typeof(s[f]) != TYPE_DICTIONARY:
			return "damaged"
	for f in ["aug_saw", "gate2_open", "won"]:
		if typeof(s[f]) != TYPE_BOOL:
			return "damaged"
	for item in s["inv"]:
		if typeof(item) != TYPE_STRING or typeof(s["inv"][item]) != TYPE_INT:
			return "damaged"
	for id in s["rooms"]:
		if not z.ROOMS.has(id):
			continue  # a room that no longer exists is dropped
		var r = s["rooms"][id]
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("tiles")) != TYPE_DICTIONARY or typeof(r.get("boxes")) != TYPE_DICTIONARY:
			return "damaged"
		for p in r["tiles"]:
			if not _in_room(z, id, p):
				return "damaged"
		for p in r["boxes"]:
			if not _in_room(z, id, p):
				return "damaged"
		# tool charges are any "<name>_left" count in the room, so a new tool needs no change here
		for key in r:
			if str(key).ends_with("_left") and typeof(r[key]) != TYPE_INT:
				return "damaged"
		if r.has("fused"):
			if typeof(r["fused"]) != TYPE_ARRAY:
				return "damaged"
			for f in r["fused"]:
				if typeof(f) != TYPE_DICTIONARY or not _in_room(z, id, f.get("a")) or not ["H", "V"].has(f.get("o")):
					return "damaged"
	return ""


static func _in_room(z, id: String, p) -> bool:
	return typeof(p) == TYPE_VECTOR2I and p.x >= 0 and p.y >= 0 and p.x < z._cols(id) and p.y < z._rows(id)


# ---------- encoding ----------

static func _enc(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2I:
			return {"__v2i": [v.x, v.y]}
		TYPE_DICTIONARY:
			var pairs := []
			for k in v:
				pairs.append([_enc(k), _enc(v[k])])
			return {"__dict": pairs}
		TYPE_ARRAY:
			var out := []
			for x in v:
				out.append(_enc(x))
			return out
		_:
			return v


static func _decode_state(raw: Variant) -> Variant:
	_bad = false
	var s = _dec(raw)
	if _bad or typeof(s) != TYPE_DICTIONARY:
		return null
	return s


static func _dec(v: Variant) -> Variant:
	match typeof(v):
		TYPE_ARRAY:
			var out := []
			for x in v:
				out.append(_dec(x))
			return out
		TYPE_DICTIONARY:
			if v.has("__v2i") and v["__v2i"] is Array and v["__v2i"].size() == 2:
				return Vector2i(int(v["__v2i"][0]), int(v["__v2i"][1]))
			if v.has("__dict") and v["__dict"] is Array:
				var d := {}
				for pair in v["__dict"]:
					if not (pair is Array and pair.size() == 2):
						_bad = true
						return null
					d[_dec(pair[0])] = _dec(pair[1])
				return d
			_bad = true
			return null
		TYPE_FLOAT:
			# JSON reads every number as a float; the game's numbers are whole, so they go back to int
			if is_equal_approx(v, roundf(v)):
				return int(v)
			return v
		_:
			return v
