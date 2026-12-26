extends RefCounted
# Draws design-unit shapes on the zone at an origin and factor from game/layout.gd. It offers the same draw_*
# calls a CanvasItem does, so a screen is written once. Positions land on whole pixels, the pixel font on whole
# multiples of its 8px design, and pixel art on whole multiples of its own size.

var z: CanvasItem
var o := Vector2.ZERO
var k := 1.0


func _init(zone: CanvasItem, origin: Vector2, factor: float) -> void:
	z = zone
	o = origin
	k = factor


func pt(p: Vector2) -> Vector2:
	return (o + p * k).round()


func rect(r: Rect2) -> Rect2:
	var a := pt(r.position)
	return Rect2(a, pt(r.end) - a)


func text_size(size: int) -> int:
	return maxi(8, int(floorf(size * k / 8.0 + 0.001)) * 8)


# The largest whole multiple of the texture that fits the rect, centred (each axis on its own).
func art_rect(tex: Texture2D, r: Rect2) -> Rect2:
	var d := rect(r)
	var ts := tex.get_size()
	var n := Vector2(maxf(1.0, floorf(d.size.x / ts.x + 0.001)), maxf(1.0, floorf(d.size.y / ts.y + 0.001)))
	return Rect2((d.get_center() - ts * n * 0.5).round(), ts * n)


func draw_rect(r: Rect2, color: Color, filled: bool = true, width: float = -1.0) -> void:
	z.draw_rect(rect(r), color, filled, width * k if width > 0.0 else width)


func draw_string(font: Font, pos: Vector2, text: String, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, size: int = 16, color: Color = Color.WHITE) -> void:
	z.draw_string(font, pt(pos), text, align, width * k if width > 0.0 else -1.0, text_size(size), color)


func draw_texture_rect(tex: Texture2D, r: Rect2, tiled: bool = false, tint: Color = Color.WHITE) -> void:
	z.draw_texture_rect(tex, art_rect(tex, r), tiled, tint)


func draw_texture_rect_region(tex: Texture2D, r: Rect2, src: Rect2, tint: Color = Color.WHITE) -> void:
	z.draw_texture_rect_region(tex, rect(r), src, tint)


func draw_circle(centre: Vector2, radius: float, color: Color, filled: bool = true, width: float = -1.0) -> void:
	z.draw_circle(pt(centre), radius * k, color, filled, width * k if width > 0.0 else width)


func draw_line(a: Vector2, b: Vector2, color: Color, width: float = -1.0) -> void:
	z.draw_line(pt(a), pt(b), color, width * k if width > 0.0 else width)


func draw_polyline(points: PackedVector2Array, color: Color, width: float = -1.0) -> void:
	z.draw_polyline(_points(points), color, width * k if width > 0.0 else width)


func draw_colored_polygon(points: PackedVector2Array, color: Color) -> void:
	z.draw_colored_polygon(_points(points), color)


func _points(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(o + p * k)
	return out


func draw_arc(centre: Vector2, radius: float, from: float, to: float, count: int, color: Color, width: float = -1.0) -> void:
	z.draw_arc(pt(centre), radius * k, from, to, count, color, width * k if width > 0.0 else width)
