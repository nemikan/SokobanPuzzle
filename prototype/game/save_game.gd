extends RefCounted
## Save and load. Everything that persists lives in one dictionary (see FIELDS); a new field goes there.
## The dictionary is written as JSON with tagged values, so Vector2i and dictionary keys survive the round trip.
## A save that is missing, damaged or from a newer version is refused before anything changes, so the player
## keeps the game they are in. Nothing here draws: the home screen (home_screen.gd) offers Continue and New game.
##
## Slots: slot 0 is the game's save (autosave, F5 and the home screen use it). Slots 1 and 2 are free to use
## through write(), load_slot(), slot_info() and delete_slot().
##
## Usage from zone.gd: SaveGame.autosave(self), SaveGame.manual_save(self), SaveGame.manual_load(self).

const VERSION := 2  # bump when the layout changes, and add a step to _upgrade() that reads the old layout
const SLOTS := 3

# Zone variables that make up a save. A new persistent variable in zone.gd must be listed here.
const FIELDS := [
	"cur", "pos", "facing", "rooms", "inv", "collected", "panels", "aug_saw", "gate2_open", "won",
	"bag_rot", "bag_placed", "bp_layout", "floor_items", "hero", "quick",
]

# What each chest held in version 1. Chests hold other things now, so an old save is given whatever its opened chests
# would add today, and keeps everything it had.
const V1_CHESTS := {"r0": "shaft", "r1": "lodestone", "r2": "head", "r3": "shaft", "r4": "rope", "r5": "pyre", "r6": "resin",
	"r7": "pyre", "r8": "pyre", "r9": "head", "r10": "rope", "r13": "pyre", "r14": "pyre", "r15": "rope", "r16": "shaft",
	"r17": "handle", "r18": "resin", "r19": "lodestone", "r20": "head"}

# Tests point this at a separate folder so no real save is touched. The game uses the default.
static var dir := "user://saves"
# The selftest turns this off, so test zones never open the home screen.
static var prompt_on_start := true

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


# What a slot holds, without changing any game. {"exists", "ok", "room", "hero", "saved_at"}.
static func slot_info(slot: int) -> Dictionary:
	var got := _read_file(slot)
	if got.get("reason", "") == "missing":
		return {"exists": false, "ok": false, "room": "", "hero": "", "saved_at": ""}
	var f: Dictionary = got.get("file", {})
	return {
		"exists": true,
		"ok": got["ok"],
		"room": str(f.get("room", "")),
		"hero": str(f.get("hero", "")),
		"saved_at": str(f.get("saved_at", "")),
	}


# Writes the zone's state to a slot. Returns "" on success, or a message for the player.
static func write(z, slot: int = 0) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"room": str(z.ROOMS[z.cur]["name"]),
		"hero": z.hero,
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
	if int(got["file"]["version"]) < 2:
		_add_new_parts(z, state)
	# saves from before the hero choice have no hero
	if not state.has("hero"):
		state["hero"] = z._default_hero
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
	_step_past_old_ending(z)
	return ""


static func _add_new_parts(z, state: Dictionary) -> void:
	if typeof(state.get("collected")) != TYPE_DICTIONARY or typeof(state.get("inv")) != TYPE_DICTIONARY:
		return  # damaged: _check refuses it
	for id in V1_CHESTS:
		if state["collected"].has(id + ":chest") and z.ROOMS.has(id) and z.ROOMS[id]["chest"].has("item"):
			var now: Array = z._chest_items(id)
			now.erase(V1_CHESTS[id])
			for item in now:
				state["inv"][item] = int(state["inv"].get(item, 0)) + 1


# A save made at an ending that now leads on (the Gatehouse's bag door, before there was a zone 2): the player stands
# in that doorway, so they step through it into the next room. The door stays open behind them.
static func _step_past_old_ending(z) -> void:
	if not z.won:
		return
	for d in z.DIR_VEC:
		var key: String = z._door_key(z.cur, d, z.pos)
		if z._is_side_cell(z.cur, z.pos, d) and z.exits.has(key):
			z.rooms[z.cur]["tiles"][z.pos] = "."
			z.won = false
			z.pos = z.exits[key]["arrive"]
			z.cur = z.exits[key]["to"]
			return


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
		if s.has(f):
			z.set(f, s[f])
	# saves made before quick slots have none: they start with the default tools in their slots
	if not s.has("quick"):
		z.quick = z.DEFAULT_QUICK.duplicate()
	z._set_hero(z.hero)
	# rebuild any room the save does not hold (a room added later), and fit the zone's own helpers
	var rooms := {}
	for id in z.ROOMS:
		var fresh: Dictionary = z._fresh_room(id)
		rooms[id] = s["rooms"][id] if s["rooms"].has(id) else fresh
		# a doorway added since the save is still wall in the saved room: open it
		for c in fresh["tiles"]:
			if (c.x == 0 or c.y == 0 or c.x == z._cols(id) - 1 or c.y == z._rows(id) - 1) and rooms[id]["tiles"].get(c, "#") == "#":
				rooms[id]["tiles"][c] = fresh["tiles"][c]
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
	z.play = {}
	z.wild = {}
	z.wild_room = ""
	z.box_anim = {}
	z.fx = []
	z.water_t = 1.0
	z.solved_seen = {}  # a loaded room that is already solved must not sparkle again
	z.home = ""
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


# Older layouts are converted here one version at a time. From 1 to 2 only the
# items change, which load_slot does once they are decoded.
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
	if typeof(s["hero"]) != TYPE_STRING or typeof(s["cur"]) != TYPE_STRING or not z.ROOMS.has(s["cur"]):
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
