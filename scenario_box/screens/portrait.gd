extends Control
## Who is speaking: the scenario's own picture, or a plain figure drawn here.

var look: RefCounted
## `picture` (Texture2D or null), `colour`, `soldier` (helmet instead of a cap), `radio`.
var person := {}:
	set(value):
		person = value
		queue_redraw()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var tone: Color = person.get("colour", Color.GRAY)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.075, 0.09, 0.105).lerp(tone, 0.12))
	var picture = person.get("picture")
	if picture is Texture2D and picture.get_width() > 0 and picture.get_height() > 0:
		# Fills the frame and keeps its shape. What sticks out is cut off, more below than above.
		var full: Vector2 = picture.get_size()
		var part := size / maxf(size.x / full.x, size.y / full.y)
		draw_texture_rect_region(picture, Rect2(Vector2.ZERO, size), Rect2((full - part) * Vector2(0.5, 0.2), part))
	else:
		_figure(tone)
	if person.get("radio", false):
		for y in range(1, int(size.y), 3):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.2))
	draw_line(Vector2(size.x, 0), Vector2(size.x, size.y), Color(1, 1, 1, 0.12))


func _figure(tone: Color) -> void:
	var u := minf(size.y / 100.0, size.x / 84.0)
	draw_set_transform(Vector2(size.x * 0.5, size.y), 0, Vector2(u, u))
	var cloth := Color(0.2, 0.23, 0.25).lerp(tone, 0.22)
	var dark := cloth.darkened(0.35)
	var skin := Color(0.45, 0.47, 0.48).lerp(tone, 0.15)
	# Shoulders, collar, neck, head.
	draw_colored_polygon(_curve([Vector2(-46, 2), Vector2(-43, -20), Vector2(-26, -30), Vector2(-9, -35), Vector2(9, -35), Vector2(26, -30), Vector2(43, -20), Vector2(46, 2)]), cloth)
	draw_colored_polygon([Vector2(-8, -46), Vector2(8, -46), Vector2(9, -33), Vector2(0, -24), Vector2(-9, -33)], skin.darkened(0.3))
	draw_colored_polygon([Vector2(-11, -37), Vector2(-14, -31), Vector2(-3, -17), Vector2(0, -24)], dark)
	draw_colored_polygon([Vector2(11, -37), Vector2(14, -31), Vector2(3, -17), Vector2(0, -24)], dark)
	draw_colored_polygon(_curve([Vector2(-14, -68), Vector2(-13, -54), Vector2(-7, -43), Vector2(0, -40), Vector2(7, -43), Vector2(13, -54), Vector2(14, -68)]), skin)
	# One side in shadow.
	draw_colored_polygon([Vector2(2, -68), Vector2(4, -56), Vector2(1, -41), Vector2(7, -43.5), Vector2(12.5, -53), Vector2(13.5, -68)], skin.darkened(0.2))
	if person.get("soldier", false):
		draw_colored_polygon(_curve([Vector2(-19, -63), Vector2(-19, -76), Vector2(-12, -87), Vector2(0, -90), Vector2(12, -87), Vector2(19, -76), Vector2(19, -63)]), cloth.lightened(0.1))
		draw_colored_polygon([Vector2(-19, -66), Vector2(19, -66), Vector2(20, -61), Vector2(-20, -61)], dark)
		draw_polyline([Vector2(-15, -61), Vector2(-11, -46), Vector2(0, -39), Vector2(11, -46), Vector2(15, -61)], dark, 1.8, true)
	else:
		draw_colored_polygon(_curve([Vector2(-16, -68), Vector2(-20, -80), Vector2(-10, -88), Vector2(4, -90), Vector2(19, -82), Vector2(16, -68)]), cloth.lightened(0.1))
		draw_colored_polygon([Vector2(-16, -71), Vector2(16, -71), Vector2(17, -65), Vector2(0, -62), Vector2(-17, -65)], dark)
		draw_circle(Vector2(0, -77), 2.2, look.GOLD, true, -1, true)
	if person.get("radio", false):
		# Headphones and a microphone.
		draw_colored_polygon(_curve([Vector2(-17, -65), Vector2(-20, -59), Vector2(-17, -52), Vector2(-13, -53), Vector2(-13, -64)]), dark.darkened(0.45))
		draw_polyline(_curve([Vector2(-17, -53), Vector2(-13, -44), Vector2(-3, -42)]), dark.darkened(0.45), 1.6, true)
		draw_circle(Vector2(-3, -42.5), 1.9, dark.darkened(0.45), true, -1, true)
	draw_set_transform(Vector2.ZERO)


## Rounds the corners between the first and the last point.
static func _curve(points: Array) -> PackedVector2Array:
	var line := Curve2D.new()
	for i in points.size():
		var way := Vector2.ZERO
		if i > 0 and i < points.size() - 1:
			way = (points[i + 1] - points[i - 1]) * 0.16
		line.add_point(points[i], -way, way)
	return line.tessellate(3, 6)
