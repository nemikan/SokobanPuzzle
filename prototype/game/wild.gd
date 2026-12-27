extends RefCounted
## The outdoor areas: what the land does when a tool is used on it, and how it is drawn. Rooms with a "biome" use this file.
##
## Tiles: '#' dense wood, '%' the keep's outer wall, 't' a tree to fell, 'e' its stump, 'q' and 'Q' a felled trunk lying across or
## along, 'r' brambles, ',' ash, 'c' a cliff face, 'H' the rope ladder hung on one, 'y' a post.
## A trunk, a stump and a hung ladder carry the player but not a crate. Ash is plain floor.
##   Axe: the tree falls the way the player faces and covers up to REACH cells. A tree it hits falls the same way.
##   Torch: fire runs through every bramble that touches, and takes the trees, trunks and wooden crates beside them.
##   Grapple: pulls the player along a clear line to the cell before a post or a tree, over water and low growth.
##   Rope Ladder: hangs on one cliff cell at a time. Hanging it elsewhere takes it with you.
## Quarry: 'O' is a round boulder. It rolls until something stops it, fills the cut 'D' it drops into, and smashes a rockfall 'o'.
## Frost Hollow: 'I' is glare ice, and the player slides across it until something stops them.
## Ember Caves: crust 'K' breaks into lava 'M' when the player steps off it. Standing on a brazier 'F' lights it ('f'), and the gate
## 'G' opens for good once all are lit. From its far side the gate can always be lifted.
## Everything that changes is in the room's own data, so undo, reset and saves need nothing extra; z.wild only holds what moves
## on screen for a moment.

const REACH := 3
const LINE := 7
const WALK := ["q", "Q", "e", "H", "I", "K", "F", "f"]  # and glare ice, which carries the player on
const LIES_ON := [".", ",", "~", "w", "u", "r", "i", "h", "q", "Q", "e"]
const FLIES_OVER := [".", ",", "~", "w", "u", "r", "i", "h", "p", "s", "q", "Q", "e", "D", "j"]
const FALL_TIME := 0.45
const BURN_STEP := 0.07


# Pictures and colours by biome: the prefix of its art, its ground, and the shade its walls stand in.
const SKIN := {
	"forest": {"art": "fo_", "floors": 6, "shade": Color(0.42, 0.56, 0.5)},
	"quarry": {"art": "qu_", "floors": 1, "shade": Color(0.55, 0.48, 0.46)},
	"frost": {"art": "fr_", "floors": 1, "shade": Color(0.66, 0.76, 0.84)},
	"ember": {"art": "em_", "floors": 1, "shade": Color(0.5, 0.42, 0.48)},
}
# Indoor rooms that lie in a biome wear its look and keep their own rules: the ground, walls and weather are the biome's.
const LOOK := {
	"r4": "quarry", "r9": "quarry", "r10": "quarry", "r12": "quarry",
	"r5": "forest", "r8": "forest", "r14": "forest",
	"r6": "frost", "r13": "frost", "r20": "frost",
}


# The look a room is drawn in, or "" for the keep's stone and the Waterworks, which zone.gd draws.
static func look_of(z, id: String) -> String:
	var biome: String = z.ROOMS[id].get("biome", "")
	return biome if biome != "" else LOOK.get(id, "")


static func _skin(z) -> Dictionary:
	return SKIN[look_of(z, z.cur)]


static func gate_open(z) -> bool:
	return z.collected.has(z.cur + ":gate")


# The player pushes against the brazier gate. True when it lets them through.
static func try_gate(z, step: Vector2i) -> bool:
	if gate_open(z):
		return true
	if step.y > 0:
		z.collected[z.cur + ":gate"] = true
		z._show("The bar lifts easily from this side. The gate stays open.")
		return true
	z._show("Barred from the other side. Cold braziers are carved all over it.")
	return false


# After a step in the caves: the crust left behind breaks, and a brazier underfoot catches.
static func stepped(z, from: Vector2i) -> void:
	var r: Dictionary = z.rooms[z.cur]
	if r["tiles"].get(from, "") == "K" and from != z.pos:
		r["tiles"][from] = "M"
		z.Effects.spawn(z, "dust", z._cell_centre(from))
	if r["tiles"].get(z.pos, "") == "F":
		r["tiles"][z.pos] = "f"
		z.Effects.spawn(z, "sparkle", z._cell_centre(z.pos))
		var cold := 0
		for c in r["tiles"]:
			cold += int(r["tiles"][c] == "F")
		if cold == 0:
			z.collected[z.cur + ":gate"] = true
			z._show("The last brazier catches, and somewhere above a bar drops. The gate is open.")
		else:
			z._show("The brazier catches. %d still cold." % cold)
	elif r["tiles"].get(z.pos, "") == "K":
		for d in z.DIR_VEC:
			if z._can_stand(r, z.pos + z.DIR_VEC[d]):
				return
		z._show("Fire on every side. Undo a few steps, or reset the room.")


static func _floor_name(z, h: int) -> String:
	var skin := _skin(z)
	return "%sfloor%s" % [skin["art"], str(h % 6) if skin["floors"] > 1 else ""]


# The player pushes a boulder and steps into the place it left. tools/ring_layouts.py follows the same rule.
static func roll(z, at: Vector2i, step: Vector2i) -> void:
	var r: Dictionary = z.rooms[z.cur]
	var c := at
	var end := ""
	while true:
		var n: Vector2i = c + step
		var t: String = r["tiles"].get(n, "#")
		if not z._is_interior(n) or r["boxes"].has(n) or z._has_floor_item(z.cur, n) or not t in [".", ",", "j", "D", "o"]:
			break
		c = n
		if t == "D" or t == "o":
			end = t
			break
	if c == at:
		return
	z._snapshot()
	r["tiles"][at] = "."
	r["tiles"][c] = "O" if end == "" else ("j" if end == "D" else ".")
	var time := 0.055 * Vector2(c - at).length() + 0.06
	z._start_anim(z.pos)
	z.pos = at
	z.wild = {"t": 0.0, "end": time, "falls": [], "burn": {}, "hide": {c: [time, end if end != "" else "."]}, "roll": [at, c]}
	z.cooldown = maxf(z.cooldown, time)
	z.Effects.spawn(z, "dust", z._cell_centre(at))
	if end == "D":
		z._show("The boulder drops into the cut and jams there.")
	elif end == "o":
		z._show("The boulder and the rockfall burst apart.")


# Carries the player on over glare ice. Called after a step.
static func slide(z, step: Vector2i) -> void:
	var r: Dictionary = z.rooms[z.cur]
	var far: Vector2i = z.pos
	while r["tiles"].get(far, "") == "I":
		var n: Vector2i = far + step
		if not z._is_interior(n) or not z._can_stand(r, n):
			break
		far = n
	if far != z.pos:
		z.pos = far
		z.anim_len = 0.055 * Vector2(far - z.player_from).length() + 0.05
		z.cooldown = maxf(z.cooldown, z.anim_len)


static func is_wild(z, id: String) -> bool:
	return z.ROOMS[id].get("biome", "") != ""


# Uses a tool on the land. Returns true when this file dealt with it (also when it only said why not).
static func use_tool(z, tool: String) -> bool:
	var step: Vector2i = z.DIR_VEC[z.facing]
	var at: Vector2i = z.pos + step
	var t: String = z.rooms[z.cur]["tiles"].get(at, "#")
	if tool == "saw" and t == "t":
		_fell(z, at, step)
		return true
	if tool == "torch" and t == "r":
		_burn(z, at)
		return true
	if tool == "ladder" and t == "c":
		_hang(z, at)
		return true
	if tool == "tether" and is_wild(z, z.cur) and not t in ["v", "l"]:
		_grapple(z, step)
		return true
	return false


static func _cover(r: Dictionary, c: Vector2i, now: String) -> void:
	# remembers what lies under a trunk, for when the trunk burns
	if not r.has("under"):
		r["under"] = {}
	if not r["under"].has(c):
		r["under"][c] = r["tiles"][c]
	r["tiles"][c] = now


static func _fell(z, first: Vector2i, step: Vector2i) -> void:
	var r: Dictionary = z.rooms[z.cur]
	var falls := []
	var tree := first
	var next := true
	while next:
		next = false
		var cells := []
		var root := tree
		for k in range(1, REACH + 1):
			var c: Vector2i = root + step * k
			var t: String = r["tiles"].get(c, "#")
			if t == "t":
				tree = c
				next = true
				break
			if not z._is_interior(c) or not t in LIES_ON or r["boxes"].has(c) or z._has_floor_item(z.cur, c):
				break
			cells.append(c)
		if falls.is_empty() and cells.is_empty() and not next:
			z._show("There is no room for it to fall that way.")
			return
		falls.append({"root": root, "cells": cells, "step": step})
	z._snapshot()
	r = z.rooms[z.cur]
	var hide := {}
	for i in falls.size():
		var f: Dictionary = falls[i]
		hide[f["root"]] = [FALL_TIME * (i + 0.15), "t"]
		r["tiles"][f["root"]] = "e"
		for c in f["cells"]:
			hide[c] = [FALL_TIME * (i + 1), r["tiles"][c]]
			_cover(r, c, "q" if step.x != 0 else "Q")
	z.wild = {"t": 0.0, "end": FALL_TIME * falls.size(), "falls": falls, "hide": hide, "burn": {}}
	z.cooldown = z.wild["end"]
	z._show("Timber!" if falls.size() == 1 else "Timber! One tree takes the next with it.")


static func _burn(z, first: Vector2i) -> void:
	z._snapshot()
	var r: Dictionary = z.rooms[z.cur]
	var when := {first: 0}
	var queue := [first]
	var crates := 0
	var hide := {}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		hide[c] = [BURN_STEP * (when[c] + 5), r["tiles"][c]]
		if r["boxes"].has(c):
			r["boxes"].erase(c)
			crates += 1
			continue  # a burning crate leaves the floor, and what else it touches, as it was
		r["tiles"][c] = ","
		if r.get("under", {}).has(c):
			if r["under"][c] in ["~", "w", "u", "h"]:
				r["tiles"][c] = r["under"][c]
			r["under"].erase(c)
		for d in z.DIR_VEC:
			var n: Vector2i = c + z.DIR_VEC[d]
			if when.has(n) or not z._is_interior(n):
				continue
			var crate: bool = r["boxes"].get(n, false) is bool and r["boxes"].has(n) and not z._wet(r["tiles"][n])
			if crate or r["tiles"].get(n, "#") in ["r", "v", "t", "q", "Q"]:
				when[n] = when[c] + 1
				queue.append(n)
	var last := 0
	for c in when:
		last = maxi(last, when[c])
	z.wild = {"t": 0.0, "end": BURN_STEP * (last + 9), "falls": [], "hide": hide, "burn": when}
	z._show("The brambles go up in one long rush of flame." if crates == 0 else "The fire runs on, and takes %s with it." % ("a crate" if crates == 1 else "%d crates" % crates))


static func _hang(z, at: Vector2i) -> void:
	var r: Dictionary = z.rooms[z.cur]
	if r["tiles"].get(z.pos, "") == "H":
		z._show("You are standing on the ladder.")
		return
	z._snapshot()
	for c in r["tiles"]:
		if r["tiles"][c] == "H":
			r["tiles"][c] = "c"
	r["tiles"][at] = "H"
	z._show("The ladder holds. You have only the one, so it goes where you go.")


static func _grapple(z, step: Vector2i) -> void:
	var r: Dictionary = z.rooms[z.cur]
	for k in range(1, LINE + 1):
		var c: Vector2i = z.pos + step * k
		var t: String = r["tiles"].get(c, "#")
		if t == "y" or t == "t":
			var land: Vector2i = c - step
			if k == 1:
				z._show("Too close to throw.")
			elif not z._can_stand(r, land):
				z._show("The hook bites, but there is nowhere to land.")
			else:
				z._snapshot()
				z._start_anim(z.pos)
				z.anim_len = 0.07 * k
				z.wild = {"t": 0.0, "end": 0.07 * k, "falls": [], "hide": {}, "burn": {}, "rope": c}
				z.cooldown = 0.07 * k
				z.pos = land
				z._pick_floor_item(z.cur, land)
				z._show("The line snaps tight and pulls you over.")
			return
		if not z._is_interior(c) or not t in FLIES_OVER or (r["boxes"].has(c) and not z._wet(t)):
			break
	z._show("The hook finds nothing to bite along that line.")


# ---------- drawing ----------

static func update(z, delta: float) -> void:
	if not z.wild.is_empty():
		z.wild["t"] += delta
		if z.wild["t"] >= z.wild["end"]:
			z.wild = {}
	for b in z.wild_birds:
		if b["up"] < 0.0 and Vector2(b["at"] - z.pos).length() < 3.2:
			b["up"] = 0.0
			b["away"] = signf(float(b["at"].x - z.pos.x) + 0.1)
		elif b["up"] >= 0.0:
			b["up"] += delta


# The tile to draw at p: while something falls or burns, a cell keeps its old look until the change gets there.
static func look(z, p: Vector2i, t: String) -> String:
	if not z.wild.is_empty() and z.wild["hide"].has(p) and z.wild["t"] < z.wild["hide"][p][0]:
		return z.wild["hide"][p][1]
	return t


static func _seen(z) -> Rect2i:
	var l = z.layout()
	var from: Vector2 = (l.room_area.position - z._room_origin()) / float(l.tile)
	return Rect2i(Vector2i(from.floor()) - Vector2i(1, 1), Vector2i((l.room_area.size / float(l.tile)).ceil()) + Vector2i(3, 4)).intersection(Rect2i(Vector2i.ZERO, z._room_size(z.cur)))


static func ground(z, tiles: Dictionary) -> void:
	var view := _seen(z)
	_ground(z, tiles, view)
	if look_of(z, z.cur) != "forest":
		return
	# broad patches of deeper and lighter green lie across the cells, so the meadow has no grid in it
	for i in 26:
		var a: int = z._hash(Vector2i(i, 17))
		var at := Vector2(float(a % (z._cols() * z.TILE)), float((a >> 9) % (z._rows() * z.TILE)))
		if i % 2 == 0:
			_patch(z, at, tiles, Color(0.10, 0.30, 0.16, 0.13))
		else:
			_patch(z, at, tiles, Color(0.86, 0.92, 0.42, 0.10))


static func _patch(z, at: Vector2, tiles: Dictionary, col: Color) -> void:
	var c := Vector2i(at / z.TILE)
	if tiles.get(c, "#") in [".", "#"]:
		for k in 6:
			z.draw_circle(at, 130.0 - k * 17.0, Color(col.r, col.g, col.b, col.a / 6.0))


static func _ground(z, tiles: Dictionary, view: Rect2i) -> void:
	for y in range(view.position.y, view.end.y):
		for x in range(view.position.x, view.end.x):
			var p := Vector2i(x, y)
			var t := look(z, p, tiles.get(p, "#"))
			var rect := Rect2(Vector2(p) * z.TILE, Vector2(z.TILE, z.TILE))
			var h: int = z._hash(p)
			match t:
				"~":
					_river(z, p, rect, tiles, h)
				"I":
					z._spr("fr_ice", rect)
				"O":
					z._spr(_floor_name(z, h), rect)
				"j" when is_wild(z, z.cur):
					z.draw_rect(rect, Color(0.16, 0.12, 0.12))
					z._spr("qu_boulder0", rect.grow(3), Color(0.82, 0.78, 0.76))
				"D" when is_wild(z, z.cur):
					_cut(z, p, rect, tiles)
				"M":
					z._spr("em_lava%d" % (int(Time.get_ticks_msec() / 320.0) % 4), rect)
					if not tiles.get(p + Vector2i(0, -1), "#") in ["M", "K"]:
						z.draw_rect(Rect2(rect.position, Vector2(48, 8)), Color(0.16, 0.10, 0.13))
				"K":
					z._spr("em_crust", rect)
				"F", "f":
					z._spr("em_brazier1" if t == "f" else "em_brazier0", rect)
				"G":
					z._spr(_floor_name(z, h), rect)
					if not gate_open(z):
						z._spr("gate", rect)
				"q", "Q", "e", "H", "c", "t", "y", "r", "#":
					var under: String = z.rooms[z.cur].get("under", {}).get(p, ".")
					if t == "e" or t == "t":
						under = "~" if _in_water(tiles, p) else "."
					if under == "~" and t in ["q", "Q"]:
						_river(z, p, rect, tiles, h)
					elif t == "#":
						var deep: bool = tiles.get(p + Vector2i(0, -1), "#") == "#" and tiles.get(p + Vector2i(0, 1), "#") == "#"
						var iced := 0
						for d in z.DIR_VEC:
							iced += int(tiles.get(p + z.DIR_VEC[d], "") == "I")
						if iced >= 2:
							z._spr("fr_ice", rect)  # a rock that stands out on the ice
						else:
							z._spr(_floor_name(z, h), rect, _skin(z)["shade"] if deep else Color.WHITE)
					elif t == "c" or t == "H":
						z._spr("fo_cliff", rect)
						if t == "H":
							z._spr("fo_ladder", rect)
					else:
						if under == "~":
							# an islet: just enough sand and grass for one tree
							_river(z, p, rect, tiles, 2)
							z.draw_circle(rect.get_center() + Vector2(0, 2), 25.0, Color(0.86, 0.79, 0.52))
							z.draw_circle(rect.get_center(), 20.0, Color("5d9849"))
						else:
							z._spr("fo_floor%d" % (h % 6), rect)
					if t == "q" or t == "Q":
						z.draw_rect(Rect2(rect.position + Vector2(0, 38) if t == "q" else rect.position + Vector2(38, 0), Vector2(48, 7) if t == "q" else Vector2(7, 48)), Color(0, 0, 0, 0.22))
						z._spr("fo_trunk_h" if t == "q" else "fo_trunk_v", rect)
					elif t == "e":
						z._spr("fo_stump", rect)
				"%":
					var foot: bool = tiles.get(p + Vector2i(0, 1), "%") not in ["%", "#"]
					var top: bool = tiles.get(p + Vector2i(0, -1), "%") != "%"
					z._spr("wall_cap" if top else ("wall_face" if foot else "wall_block"), rect)
					if top:
						# battlements along the top of the keep
						for k in 2:
							z._spr("wall_block", Rect2(rect.position + Vector2(k * 24 + 3, -14), Vector2(18, 18)))
					elif tiles.get(p + Vector2i(1, 0), "%") == "." or tiles.get(p + Vector2i(-1, 0), "%") == ".":
						if p.y % 3 == 0:
							_torch(z, rect.get_center())
				",":
					z._spr("fo_ash", rect)
				"p", "C", "o", "v", "l", "g", "s", "W", "h", "i", "T", "L", "z", "a", "D", "j", "w", "u", "V", "U", "B", "k", "x", "d":
					z._spr(_floor_name(z, h), rect)
					z._draw_map_tile(p, t, rect, tiles, Color.WHITE)
				_:
					if tiles.get(p + Vector2i(-1, 0), "") == "%" and tiles.get(p + Vector2i(1, 0), "") == "%":
						z._spr("fo_paving", rect)  # the way out of the keep
						continue
					z._spr(_floor_name(z, h), rect)
					if _skin(z)["art"] == "qu_":
						if h % 9 == 0:
							z._spr("qu_ore", rect)
						continue
					if _skin(z)["art"] in ["fr_", "em_"]:
						continue
					_plants(z, p, rect, tiles, h)
			# the wood throws its shade on the grass south of it
			if t != "#" and t != "%" and tiles.get(p + Vector2i(0, -1), ".") in ["#", "%"]:
				z.draw_rect(Rect2(rect.position, Vector2(z.TILE, 14)), Color(0.04, 0.12, 0.10, 0.28))


# The cut in the quarry floor: sheer walls going down into the dark, joined up from cell to cell.
static func _cut(z, p: Vector2i, rect: Rect2, tiles: Dictionary) -> void:
	z.draw_rect(rect, Color(0.10, 0.07, 0.08))
	if not tiles.get(p + Vector2i(0, -1), "#") in ["D", "j"]:
		z.draw_rect(Rect2(rect.position, Vector2(48, 6)), Color(0.80, 0.62, 0.42))
		z.draw_rect(Rect2(rect.position + Vector2(0, 6), Vector2(48, 15)), Color(0.42, 0.30, 0.26))
		z.draw_rect(Rect2(rect.position + Vector2(0, 21), Vector2(48, 9)), Color(0.24, 0.17, 0.17))
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		if not tiles.get(p + d, "#") in ["D", "j"]:
			var at := Rect2(rect.position + (Vector2(43, 0) if d.x > 0 else (Vector2(0, 43) if d.y > 0 else Vector2.ZERO)), Vector2(48, 5) if d.y > 0 else Vector2(5, 48))
			z.draw_rect(at, Color(0.55, 0.40, 0.31))


static func _torch(z, c: Vector2) -> void:
	var f := sin(Time.get_ticks_msec() / 90.0 + c.x) * 1.5
	z.draw_circle(c, 30.0 + f, Color(1.0, 0.7, 0.3, 0.13))
	z.draw_rect(Rect2(c + Vector2(-3, 2), Vector2(6, 14)), Color(0.32, 0.26, 0.22))
	z.draw_circle(c + Vector2(0, -3), 6.0 + f * 0.5, Color(1.0, 0.62, 0.2))
	z.draw_circle(c + Vector2(0, -4), 3.0, Color(1.0, 0.9, 0.5))


static func _in_water(tiles: Dictionary, p: Vector2i) -> bool:
	return tiles.get(p + Vector2i(-1, 0), "") == "~" and tiles.get(p + Vector2i(1, 0), "") == "~"


static func _river(z, p: Vector2i, rect: Rect2, tiles: Dictionary, h: int) -> void:
	z._spr("water%d" % (int(Time.get_ticks_msec() / 200.0) % 4), rect, Color(0.92, 1.05, 0.98))
	# a sandy bank and a thin line of foam wherever the water meets the land
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var n: String = tiles.get(p + d, "~")
		if n in ["~", "q", "Q"] or (n in ["t", "e"] and _in_water(tiles, p + d)):
			continue
		var wide := 9.0 if d.y < 0 else 5.0
		var edge := Rect2(rect.position, Vector2(rect.size.x, wide))
		if d.y > 0:
			edge = Rect2(rect.position + Vector2(0, rect.size.y - wide), Vector2(rect.size.x, wide))
		elif d.x != 0:
			edge = Rect2(rect.position + Vector2(rect.size.x - wide if d.x > 0 else 0.0, 0), Vector2(wide, rect.size.y))
		z.draw_rect(edge, Color(0.62, 0.52, 0.32) if d.y < 0 else Color(0.86, 0.79, 0.52))
		var lap := 3.0 + sin(Time.get_ticks_msec() / 500.0 + p.x + p.y) * 1.5
		if d.y < 0:
			z.draw_rect(Rect2(edge.position + Vector2(0, wide), Vector2(rect.size.x, lap)), Color(0.85, 0.96, 0.95, 0.5))
	if h % 19 == 0:
		z._spr("fo_lily", Rect2(rect.position + Vector2(sin(Time.get_ticks_msec() / 1400.0 + h) * 3.0, 0), rect.size))
	elif h % 41 == 1:
		# a fish turns just under the surface now and then
		var k := fposmod(Time.get_ticks_msec() / 1000.0 + float(h % 90) / 10.0, 9.0)
		if k < 1.2:
			z.draw_arc(rect.get_center(), 4.0 + 14.0 * k, 0.0, TAU, 20, Color(0.9, 1.0, 1.0, 0.55 * (1.0 - k / 1.2)), 2.0)


static func _plants(z, p: Vector2i, rect: Rect2, tiles: Dictionary, h: int) -> void:
	var by_water := false
	var by_wood := false
	for d in z.DIR_VEC:
		var n: String = tiles.get(p + z.DIR_VEC[d], "#")
		by_water = by_water or n == "~"
		by_wood = by_wood or n == "#"
	var name := ""
	if by_water and h % 4 == 0:
		name = "fo_reeds"
	elif by_wood and h % 5 == 0:
		name = "fo_mushroom" if h % 3 == 0 else "fo_tuft"
	elif h % 9 == 0:
		name = "fo_flower%d" % (h % 2)
	elif h % 7 == 0:
		name = "fo_tuft"
	if name == "":
		return
	# grass and reeds lean in the wind, and part when someone stands in them
	var lean := sin(Time.get_ticks_msec() / 700.0 + p.x * 0.7 + p.y * 0.4) * 2.0
	if z.pos == p:
		lean = 7.0
	_leaning(z, name, rect, lean if name != "fo_mushroom" else 0.0)


# A picture that stands on the bottom of its cell; its upper half is drawn shifted by `lean`.
static func _leaning(z, name: String, rect: Rect2, lean: float) -> void:
	var tex: Texture2D = z.art_tex.get(name, z.placeholder_tex)
	var s := tex.get_size()
	var px: float = z.TILE / 16.0
	var at := Vector2(rect.get_center().x - s.x * px * 0.5, rect.end.y - s.y * px)
	var half := floorf(s.y * 0.5)
	z.draw_texture_rect_region(tex, Rect2(at + Vector2(roundf(lean), 0), Vector2(s.x, half) * px), Rect2(0, 0, s.x, half))
	z.draw_texture_rect_region(tex, Rect2(at + Vector2(0, half * px), Vector2(s.x, s.y - half) * px), Rect2(0, half, s.x, s.y - half))


# Things taller than a cell. Those on rows up to the player's are drawn before the player, the rest after, so the player
# walks behind a tree that stands in front.
static func tall(z, tiles: Dictionary, in_front: bool) -> void:
	var view := _seen(z)
	var wind := Time.get_ticks_msec() / 900.0
	for y in range(view.position.y, view.end.y):
		if (y > z.pos.y) != in_front:
			continue
		for x in range(view.position.x, view.end.x):
			var p := Vector2i(x, y)
			var t := look(z, p, tiles.get(p, "#"))
			var rect := Rect2(Vector2(p) * z.TILE, Vector2(z.TILE, z.TILE))
			var h: int = z._hash(p)
			match t:
				"f":
					_leaning(z, "fo_fire%d" % (int(Time.get_ticks_msec() / 90.0 + p.x) % 3), Rect2(rect.position - Vector2(0, 14), rect.size), 0.0)
				"#":
					# the deep wood: big trees set a little off the grid, so no edge is straight
					var off := Vector2(float(h % 13) - 6.0, float((h >> 4) % 5))
					var low: bool = p.y > 0 and tiles.get(p + Vector2i(0, -1), "#") != "#"
					if low:
						off.y = 0.0
					_leaning(z, _skin(z)["art"] + ("bush%d" % ((h >> 7) % 2) if low else "dense%d" % ((h >> 7) % 3)), Rect2(rect.position + off, rect.size), sin(wind + p.x * 0.5) * 1.2 if _skin(z)["art"] == "fo_" else 0.0)
				"O":
					_shadow(z, rect)
					z._spr("qu_boulder0", rect)
				"t":
					_shadow(z, rect)
					_leaning(z, "fo_tree", rect, sin(wind * 1.3 + p.x) * 1.6)
				"r":
					_leaning(z, "fo_bramble%d" % ((h >> 3) % 4), rect, 0.0)
				"y":
					_shadow(z, rect)
					_leaning(z, "fo_post", rect, 0.0)
	if in_front and not z.wild.is_empty():
		_moving(z)


static func _shadow(z, rect: Rect2) -> void:
	z.draw_rect(Rect2(rect.position + Vector2(9, 40), Vector2(30, 7)), Color(0.03, 0.12, 0.08, 0.3))


# A tree on its way down, and flames.
static func _moving(z) -> void:
	var now: float = z.wild["t"]
	for i in z.wild["falls"].size():
		var f: Dictionary = z.wild["falls"][i]
		var k: float = (now - FALL_TIME * i) / FALL_TIME
		if k < 0.15 or k >= 1.0:
			continue
		k = (k - 0.15) / 0.85
		var angle: float = [0.0, PI * 0.5, PI, -PI * 0.5][[Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)].find(f["step"])]
		var tex: Texture2D = z.art_tex.get("fo_tree", z.placeholder_tex)
		var foot: Vector2 = z._cell_centre(f["root"]) + Vector2(0, 10)
		var f2: float = z.layout().room_factor()
		# north and south falls have no sideways turn to show, so the tree stretches toward its end instead
		var turn: float = angle * k * k if f["step"].x != 0 else (0.0 if f["step"].y < 0 else PI * k * k)
		z.draw_set_transform(z._room_origin() + foot * f2, turn, Vector2(f2, f2 * (1.0 + 0.9 * k)))
		z.draw_texture_rect(tex, Rect2(Vector2(-24, -78), Vector2(48, 78)), false)
		z.draw_set_transform(z._room_origin(), 0.0, Vector2(f2, f2))
	for c in z.wild["burn"]:
		var since: float = now - BURN_STEP * z.wild["burn"][c]
		if since < 0.0 or since > BURN_STEP * 9.0:
			continue
		var rect := Rect2(Vector2(c) * z.TILE, Vector2(z.TILE, z.TILE))
		z.draw_circle(rect.get_center(), 34.0, Color(1.0, 0.6, 0.2, 0.16))
		_leaning(z, "fo_fire%d" % (int(now * 14.0 + c.x) % 3), rect, sin(now * 20.0 + c.y) * 3.0)
	if z.wild.has("roll"):
		var k: float = clampf(now / z.wild["end"], 0.0, 1.0)
		var at: Vector2 = Vector2(z.wild["roll"][0]).lerp(Vector2(z.wild["roll"][1]), k) * z.TILE
		z._spr("qu_boulder%d" % (int(now * 14.0) % 2), Rect2(at, Vector2(z.TILE, z.TILE)))
	if z.wild.has("rope"):
		var hero: Vector2 = Vector2(z.player_from).lerp(Vector2(z.pos), z._ease()) * z.TILE + Vector2(24, 24)
		z.draw_line(hero, z._cell_centre(z.wild["rope"]), Color(0.84, 0.72, 0.42), 3.0)


# Clouds, butterflies, birds and leaves. None of them touch the puzzles.
static func life(z, tiles: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var view := _seen(z)
	var size: Vector2 = Vector2(z._room_size(z.cur)) * z.TILE
	if _skin(z)["art"] == "em_":
		# the caves are dark away from the fire; the lake throws a slow red light, and embers climb out of it
		z.draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.02, 0.08, 0.20))
		for y in range(view.position.y, view.end.y):
			for x in range(view.position.x, view.end.x):
				var c := Vector2i(x, y)
				if tiles.get(c, "#") == "M" and z._hash(c) % 4 == 0:
					z.draw_circle(z._cell_centre(c), 58.0 + 6.0 * sin(now * 1.4 + x), Color(1.0, 0.45, 0.12, 0.055))
				if tiles.get(c, "#") == "M" and z._hash(c) % 7 == 0:
					var up := fposmod(now * 0.5 + float(z._hash(c) % 100) / 25.0, 2.0)
					z.draw_rect(Rect2(z._cell_centre(c) + Vector2(sin(now * 2.0 + x) * 9.0, -95.0 * up), Vector2(4, 4)), Color(1.0, 0.78, 0.35, 1.0 - up * 0.5))
		return
	if _skin(z)["art"] == "fr_":
		# snow, falling at three depths, and a glint that crosses the ice
		for i in 90:
			var s: int = z._hash(Vector2i(i, 53))
			var deep := 1.0 + float(i % 3)
			var flake := Vector2(fposmod(float(s >> 4) - now * 14.0 * deep + sin(now + i) * 12.0, size.x), fposmod(float(s % 4000) + now * 26.0 * deep, size.y))
			z.draw_rect(Rect2(flake, Vector2(deep + 1.0, deep + 1.0)), Color(1, 1, 1, 0.45 + 0.15 * deep))
		return
	if _skin(z)["art"] == "qu_":
		# dust drifting over the workings, and a trickle of grit down into the cut
		for i in 26:
			var s2: int = z._hash(Vector2i(i, 29))
			var puff := Vector2(fposmod(float(s2 % 5000) + now * (16.0 + i % 4 * 6.0), size.x), fposmod(float(s2 >> 8) + sin(now * 0.6 + i) * 20.0, size.y))
			z.draw_circle(puff, 9.0 + i % 3 * 5.0, Color(0.93, 0.80, 0.60, 0.07))
		for y in range(view.position.y, view.end.y):
			for x in range(view.position.x, view.end.x):
				var c := Vector2i(x, y)
				if tiles.get(c, "#") == "D" and z._hash(c) % 5 == 0:
					var drop := fposmod(now * 1.3 + z._hash(c) % 10, 3.0)
					if drop < 1.0:
						z.draw_rect(Rect2(Vector2(c) * z.TILE + Vector2(20 + z._hash(c) % 9, 4.0 + 38.0 * drop), Vector2(3, 3)), Color(0.80, 0.62, 0.42, 1.0 - drop))
		return
	for i in 4:
		var cloud := Vector2(fposmod(i * 640.0 + now * 11.0, size.x + 600.0) - 300.0, fposmod(i * 410.0 + 120.0, size.y))
		for k in 4:
			for ring in 5:
				z.draw_circle(cloud + Vector2(k * 70.0, sin(k * 2.0 + i) * 26.0), 105.0 - ring * 16.0, Color(0.02, 0.10, 0.12, 0.010))
	for y in range(view.position.y, view.end.y):
		for x in range(view.position.x, view.end.x):
			var p := Vector2i(x, y)
			var h: int = z._hash(p)
			if tiles.get(p, "#") == "." and h % 27 == 0:
				var at: Vector2 = z._cell_centre(p) + Vector2(sin(now * 0.9 + h) * 40.0 + sin(now * 2.3) * 9.0, cos(now * 1.1 + h) * 26.0 - 14.0)
				var open := 5.0 * absf(sin(now * 11.0 + h)) + 1.0
				var col: Color = [Color("f6e27a"), Color("f2f0ea"), Color("8fc4ee")][(h >> 5) % 3]
				z.draw_rect(Rect2(at - Vector2(open, 3), Vector2(open, 6)), col)
				z.draw_rect(Rect2(at + Vector2(2, -3), Vector2(open, 6)), col)
				z.draw_rect(Rect2(at + Vector2(0, -3), Vector2(2, 7)), Color("2c2a33"))
	for b in z.wild_birds:
		var at: Vector2 = z._cell_centre(b["at"])
		var up: float = b["up"]
		if up > 3.0:
			continue
		var name := "fo_bird0"
		if up >= 0.0:
			at += Vector2(b["away"] * 190.0 * up, -150.0 * up - 20.0 * sin(up * 9.0))
			name = "fo_bird%d" % (int(up * 12.0) % 2)
		elif fposmod(now + b["at"].x, 2.6) < 0.25:
			at.y += 3.0  # pecks at the ground
		z.draw_texture_rect(z.art_tex.get(name, z.placeholder_tex), Rect2(at - Vector2(15, 8), Vector2(30, 24)), false)
	for i in 14:
		var h2: int = z._hash(Vector2i(i, 91))
		var fall := fposmod(now * (22.0 + i % 5 * 5.0) + h2 % 2000, size.y)
		var leaf := Vector2(fposmod(float(h2 >> 3), size.x) + sin(now + i) * 40.0, fall)
		z.draw_rect(Rect2(leaf, Vector2(6, 3) if int(now * 3.0 + i) % 2 == 0 else Vector2(3, 6)), [Color("d9a441"), Color("a9c65a"), Color("c8703a")][i % 3])


# Birds settle again each time an area is entered.
static func enter(z) -> void:
	z.wild = {}
	z.wild_birds = []
	if look_of(z, z.cur) != "forest":
		return
	for p in z.rooms[z.cur]["tiles"]:
		if z.rooms[z.cur]["tiles"][p] == "." and z._hash(p + Vector2i(5, 3)) % 37 == 0 and Vector2(p - z.pos).length() > 4.0:
			z.wild_birds.append({"at": p, "up": -1.0, "away": 1.0})
