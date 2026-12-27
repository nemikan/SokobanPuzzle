extends RefCounted
# Short feedback effects drawn over the room: dust when a crate slides, a ring when a crate lands on a plate,
# a burst of sparkles when a room is solved or a chest opens, a splash when a crate goes into water. Effects live in zone.fx and are updated each frame.

const DUST := Color(0.52, 0.45, 0.34)  # a darker tan, so the puff shows against the sand
const FOAM := Color(0.78, 0.93, 0.95)
const GOLD := Color(1.0, 0.85, 0.42)


static func spawn(z, kind: String, centre: Vector2) -> void:
	var n := 5 if kind == "dust" else 9 if kind == "splash" else (14 if kind == "sparkle" else 1)
	var dur := 0.35 if kind == "dust" else (0.9 if kind == "sparkle" else 0.45)
	var parts := []
	for i in n:
		var a := TAU * float(i) / float(n) + float(i % 3) * 0.3
		var speed := 90.0 if kind == "sparkle" else 60.0  # dust spreads wider, so the puff reads as several
		parts.append({"dir": Vector2(cos(a), sin(a)), "speed": speed * (0.6 + 0.4 * float(i % 4) / 3.0)})
	z.fx.append({"kind": kind, "at": centre, "t": 0.0, "dur": dur, "parts": parts})


static func update(z, delta: float) -> void:
	var keep := []
	for f in z.fx:
		f["t"] += delta
		if f["t"] < f["dur"]:
			keep.append(f)
	z.fx = keep


static func draw(z) -> void:
	for f in z.fx:
		var k: float = clampf(f["t"] / f["dur"], 0.0, 1.0)
		var alpha := 1.0 - k
		match f["kind"]:
			"dust":
				for p in f["parts"]:
					var c: Vector2 = f["at"] + p["dir"] * p["speed"] * k
					z.draw_circle(c, 3.0 + 6.0 * k, Color(DUST.r, DUST.g, DUST.b, 0.8 * alpha))
			"splash":
				# drops that fly up and fall back
				for p in f["parts"]:
					var c3: Vector2 = f["at"] + p["dir"] * p["speed"] * k * 0.6 + Vector2(0, -34.0 * sin(k * PI) + 6.0)
					z.draw_rect(Rect2(c3 - Vector2(3, 3), Vector2(6, 6)), Color(FOAM.r, FOAM.g, FOAM.b, 0.9 * alpha))
			"ring":
				z.draw_arc(f["at"], 8.0 + 30.0 * k, 0.0, TAU, 32, Color(GOLD.r, GOLD.g, GOLD.b, 0.9 * alpha), 4.0)
			"sparkle":
				for p in f["parts"]:
					var c2: Vector2 = f["at"] + p["dir"] * p["speed"] * k
					z.draw_rect(Rect2(c2 - Vector2(3, 3), Vector2(6, 6)), Color(GOLD.r, GOLD.g, GOLD.b, alpha))
