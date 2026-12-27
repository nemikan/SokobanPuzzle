extends RefCounted
# The laser: a thin bright core inside a coloured glow, a gentle flicker, and sparks where the beam meets a crate or a
# wall. An emitter glows on the side it fires from. A beam switched off by a crate on a switch is a dim stub.
# Drawn by zone.gd over the floor, under the crates.

const RED := Color(1.0, 0.22, 0.18)
const CORE := Color(1.0, 0.92, 0.88)


static func draw(z, r: Dictionary) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var lit: bool = z._beam_lit(r)
	for e in r["tiles"]:
		if r["tiles"][e] != "z":
			continue
		var step := _fire_step(z, r, e)
		if step == Vector2i.ZERO:
			continue
		var path := _path(z, r, e, step)
		var start: Vector2 = z._cell_centre(e) + Vector2(step) * (z.TILE * 0.36)
		var end: Vector2 = z._cell_centre(path["end"]) if not path["cells"].is_empty() or path["hit_crate"] else start
		if path["cells"].is_empty() and not path["hit_crate"]:
			end = start + Vector2(step) * z.TILE * 0.2
		end = end - Vector2(step) * (z.TILE * 0.5)
		_emitter(z, start, step, lit, t)
		if not lit:
			continue
		var flicker := 0.92 + 0.08 * sin(t * 37.0) * sin(t * 11.0 + float(e.x))
		# glow, then body, then the bright core, each thinner and brighter
		z.draw_line(start, end, Color(RED.r, RED.g, RED.b, 0.24 * flicker), 18.0)
		z.draw_line(start, end, Color(RED.r, RED.g, RED.b, 0.55 * flicker), 8.0)
		z.draw_line(start, end, Color(CORE.r, CORE.g, CORE.b, 0.95 * flicker), 3.0)
		_impact(z, end, step, t, e)


# the direction the emitter fires: away from the one open side of its wall
static func _fire_step(z, r: Dictionary, e: Vector2i) -> Vector2i:
	var sides := []
	for d in z.DIR_VEC:
		var n: Vector2i = e + z.DIR_VEC[d]
		if not z._is_interior(n) or r["tiles"].get(n, "#") == "#":
			sides.append(d)
	if sides.size() != 1:
		return Vector2i.ZERO
	return -z.DIR_VEC[sides[0]]


# the cells the beam passes and the cell it ends in, the same rule as zone.gd's _beam_cells
static func _path(z, r: Dictionary, e: Vector2i, step: Vector2i) -> Dictionary:
	var cells := []
	var c: Vector2i = e + step
	while z._is_interior(c) and (z._floor(r, c) or r["tiles"].get(c, "#") in ["h", "L", "T", "w", "~"]):
		cells.append(c)
		c += step
	var hit_crate: bool = z._is_interior(c) and r["boxes"].has(c)
	return {"cells": cells, "end": c, "hit_crate": hit_crate}


static func _emitter(z, at: Vector2, step: Vector2i, lit: bool, t: float) -> void:
	# a glowing lens on the wall, facing the beam; dim and cold when switched off
	var lens := RED if lit else Color(0.35, 0.2, 0.2)
	var glow := 0.35 + 0.1 * sin(t * 5.0) if lit else 0.08
	z.draw_circle(at, 14.0, Color(lens.r, lens.g, lens.b, glow))
	z.draw_circle(at, 7.0, lens)
	z.draw_circle(at + Vector2(step) * 1.5, 3.0, CORE if lit else Color(0.5, 0.4, 0.4))


# sparks where the beam meets a crate or a wall: a few short lines that jump about each frame
static func _impact(z, at: Vector2, step: Vector2i, t: float, e: Vector2i) -> void:
	var seed := int(t * 14.0) + e.x * 7 + e.y * 13
	for i in 4:
		var a := float((seed * (i + 3)) % 97) / 97.0 * PI - PI * 0.5
		var dir := Vector2(-float(step.x), -float(step.y)).rotated(a * 0.6)
		var len := 4.0 + float((seed + i * 5) % 6)
		z.draw_line(at, at + dir * len, Color(1.0, 0.8, 0.5, 0.9), 2.0)
		z.draw_circle(at + dir * len, 1.5, Color(1.0, 0.95, 0.7, 0.9))
