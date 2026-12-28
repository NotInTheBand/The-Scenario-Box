extends Control
## Who is speaking: the scenario's own picture, or a plain figure drawn here.

var look: RefCounted
## `picture` (Texture2D or null), `colour`, `soldier` (they are on the field), `radio`, `called` (their name).
## A drawn figure comes from the name: the same person always looks the same, and two of them hardly ever do. It says nothing
## that the scenario didn't: no beards and no long hair, because a line may speak of "her" or "him".
var person := {}:
	set(value):
		person = value
		queue_redraw()
## 0 to 1: how far the head is down, for somebody who talks in noises (talk.gd). A picture moves as a whole.
var nod := 0.0:
	set(value):
		value = snappedf(value, 0.25)
		if value != nod:
			nod = value
			queue_redraw()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _draw() -> void:
	var tone: Color = person.get("colour", Color.GRAY)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.075, 0.09, 0.105).lerp(tone, 0.12))
	var picture = person.get("picture")
	if picture is Texture2D and picture.get_width() > 0 and picture.get_height() > 0:
		# Fills the frame and keeps its shape. What sticks out is cut off, more below than above.
		var full: Vector2 = picture.get_size()
		var part := size / maxf(size.x / full.x, size.y / full.y)
		draw_texture_rect_region(picture, Rect2(Vector2.ZERO, size * Vector2(1.0, 1.0 + 0.03 * nod)), Rect2((full - part) * Vector2(0.5, 0.2), part))
	else:
		_figure(tone)
	if person.get("radio", false):
		for y in range(1, int(size.y), 3):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0, 0, 0, 0.2))
	draw_line(Vector2(size.x, 0), Vector2(size.x, size.y), Color(1, 1, 1, 0.12))


# How a name begins, and what somebody with that rank wears. Ranks of other languages are missing, then the name decides alone.
const RANKS := {
	"cap": ["lt", "lieutenant", "leutnant", "cpt", "capt", "captain", "hauptmann", "hptm", "maj", "major", "col", "colonel", "oberst", "gen", "general", "cdr", "commander"],
	"ranks": ["sgt", "sergeant", "feldwebel", "cpl", "corporal", "pvt", "private", "gefreiter"],
	"doctor": ["dr", "doctor", "doktor", "medic"],
}


## What this person looks like: {"on": what is on their head, "skin", "hair", "wide", "glasses", "scarf", "extra"}.
static func looks_of(called: String, soldier: bool) -> Dictionary:
	# "Capt. Haddad" in a talk is "Captain Haddad: the shield" as a role, so only the name itself counts.
	var name_ := called.strip_edges().to_lower().get_slice(":", 0).get_slice(",", 0).left(60)
	var first := name_.get_slice(" ", 0).trim_suffix(".")
	var rank := ""
	for kind in RANKS:
		if first in RANKS[kind]:
			rank = kind
			name_ = name_.trim_prefix(name_.get_slice(" ", 0)).strip_edges()
	var dice := (name_ + "1632").md5_buffer()       # one number for each choice below, the same on every computer. 1632 suits our own missions
	var on: String = "helmet" if soldier else "cap"
	var some := dice[0]
	if called != "":
		if soldier:
			on = ["helmet", "net", "goggles", "helmet", "beret"][some % 5] if rank != "doctor" else "helmet"
		elif rank == "ranks":
			on = ["field", "beret", "net"][some % 3]
		elif rank == "doctor":
			on = "bare"
		elif rank == "":
			on = ["bare", "wool", "bare", "field"][some % 4]
	return {"on": on, "rank": rank, "skin": dice[1] % 4 if called != "" else 0, "hair": dice[2] % 4, "wide": 0.9 + dice[3] % 5 * 0.05 if called != "" else 1.0,
		"glasses": called != "" and dice[4] % (2 if rank == "doctor" else 6) == 0, "scarf": called != "" and rank != "doctor" and dice[5] % 4 == 0, "parting": dice[6] % 3}


func _figure(tone: Color) -> void:
	var u := minf(size.y / 100.0, size.x / 84.0)
	draw_set_transform(Vector2(size.x * 0.5, size.y), 0, Vector2(u, u))
	var how := looks_of(str(person.get("called", "")), person.get("soldier", false))
	var cloth := Color(0.2, 0.23, 0.25).lerp(tone, 0.22)
	var dark := cloth.darkened(0.35)
	var skin: Color = [Color(0.47, 0.485, 0.49), Color(0.56, 0.57, 0.57), Color(0.37, 0.38, 0.385), Color(0.29, 0.3, 0.305)][how.skin].lerp(tone, 0.15)
	var hair: Color = [Color(0.12, 0.13, 0.14), Color(0.2, 0.21, 0.22), Color(0.36, 0.37, 0.38), Color(0.62, 0.63, 0.64)][how.hair]
	var civil: bool = how.on in ["bare", "wool"] and how.rank == ""
	# Shoulders, collar, neck.
	draw_colored_polygon(_curve([Vector2(-46, 2), Vector2(-43, -20), Vector2(-26, -30), Vector2(-9, -35), Vector2(9, -35), Vector2(26, -30), Vector2(43, -20), Vector2(46, 2)]), cloth if not civil else cloth.lerp(Color(0.3, 0.29, 0.27), 0.45))
	draw_colored_polygon([Vector2(-8, -46), Vector2(8, -46), Vector2(9, -33), Vector2(0, -24), Vector2(-9, -33)], skin.darkened(0.3))
	draw_colored_polygon([Vector2(-11, -37), Vector2(-14, -31), Vector2(-3, -17), Vector2(0, -24)], dark)
	draw_colored_polygon([Vector2(11, -37), Vector2(14, -31), Vector2(3, -17), Vector2(0, -24)], dark)
	if how.rank == "doctor":
		draw_polyline(_curve([Vector2(-12, -34), Vector2(-11, -16), Vector2(0, -9), Vector2(11, -16), Vector2(12, -34)]), hair.lightened(0.45), 2.0, true)
		draw_circle(Vector2(0, -7), 3.0, hair.lightened(0.45), true, -1, true)
	elif how.scarf:
		draw_colored_polygon(_curve([Vector2(-13, -38), Vector2(-15, -30), Vector2(-4, -23), Vector2(6, -24), Vector2(15, -31), Vector2(13, -38), Vector2(0, -33)]), cloth.lightened(0.28))
	elif how.on in ["net", "helmet", "goggles"] and person.get("soldier", false):
		# The straps of what they carry.
		for x in [-25.0, 21.0]:
			draw_colored_polygon([Vector2(x, -29), Vector2(x + 5, -31), Vector2(x + 6, 2), Vector2(x + 1, 2)], dark)
	# The head. One side in shadow.
	draw_set_transform(Vector2(size.x * 0.5, size.y + 2.2 * nod * u), 0, Vector2(u * how.wide, u))
	draw_colored_polygon(_curve([Vector2(-14, -68), Vector2(-13, -54), Vector2(-7, -43), Vector2(0, -40), Vector2(7, -43), Vector2(13, -54), Vector2(14, -68)]), skin)
	draw_colored_polygon([Vector2(2, -68), Vector2(4, -56), Vector2(1, -41), Vector2(7, -43.5), Vector2(12.5, -53), Vector2(13.5, -68)], skin.darkened(0.2))
	if how.glasses:
		for x in [-6.0, 6.0]:
			draw_circle(Vector2(x, -59), 4.3, Color(0.75, 0.8, 0.85, 0.35), true, -1, true)
			draw_arc(Vector2(x, -59), 4.3, 0, TAU, 20, dark.darkened(0.4), 1.3, true)
		draw_line(Vector2(-1.8, -59.5), Vector2(1.8, -59.5), dark.darkened(0.4), 1.3, true)
	_on_the_head(how, cloth, dark, hair)
	if person.get("radio", false):
		# Headphones and a microphone.
		draw_colored_polygon(_curve([Vector2(-17, -65), Vector2(-20, -59), Vector2(-17, -52), Vector2(-13, -53), Vector2(-13, -64)]), dark.darkened(0.45))
		draw_polyline(_curve([Vector2(-17, -53), Vector2(-13, -44), Vector2(-3, -42)]), dark.darkened(0.45), 1.6, true)
		draw_circle(Vector2(-3, -42.5), 1.9, dark.darkened(0.45), true, -1, true)
		if how.on == "bare":
			draw_arc(Vector2(0, -68), 18.5, PI * 1.02, PI * 1.98, 24, dark.darkened(0.45), 2.4, true)
	draw_set_transform(Vector2.ZERO)


func _on_the_head(how: Dictionary, cloth: Color, dark: Color, hair: Color) -> void:
	var light := cloth.lightened(0.1)
	if how.on in ["cap", "field", "beret"]:
		# A little hair at the temples.
		for x in [-1.0, 1.0]:
			draw_colored_polygon([Vector2(14.5 * x, -69), Vector2(14 * x, -59), Vector2(11.5 * x, -63), Vector2(11 * x, -69)], hair)
	match how.on:
		"helmet", "net", "goggles":
			var shell := _curve([Vector2(-19, -63), Vector2(-19, -76), Vector2(-12, -87), Vector2(0, -90), Vector2(12, -87), Vector2(19, -76), Vector2(19, -63)])
			draw_colored_polygon(shell, light)
			if how.on == "net":
				for x in range(-15, 18, 6):
					var high := 23.0 * sqrt(1.0 - pow(x / 20.0, 2.0))
					draw_line(Vector2(x, -66), Vector2(x * 0.8, -65 - high), dark, 1.0, true)
				for y in [-72.0, -78.0, -84.0]:
					var far := 18.0 * sqrt(1.0 - pow((-y - 66.0) / 26.0, 2.0))
					draw_line(Vector2(-far, y), Vector2(far, y), dark, 1.0, true)
			elif how.on == "goggles":
				draw_line(Vector2(-18.5, -73), Vector2(18.5, -73), dark.darkened(0.3), 3.0, true)
				draw_colored_polygon(_curve([Vector2(-11, -70), Vector2(-12, -76), Vector2(0, -78), Vector2(12, -76), Vector2(11, -70)]), dark.darkened(0.4))
				draw_colored_polygon(_curve([Vector2(-9, -71.5), Vector2(-9.5, -75), Vector2(0, -76.3), Vector2(9.5, -75), Vector2(9, -71.5)]), Color(0.55, 0.65, 0.72, 0.8))
			draw_colored_polygon([Vector2(-19, -66), Vector2(19, -66), Vector2(20, -61), Vector2(-20, -61)], dark)
			draw_polyline([Vector2(-15, -61), Vector2(-11, -46), Vector2(0, -39), Vector2(11, -46), Vector2(15, -61)], dark, 1.8, true)
			if how.rank == "cap":
				draw_rect(Rect2(-1.2, -84 if how.on != "goggles" else -87, 2.4, 7), look.GOLD)
		"cap":
			draw_colored_polygon(_curve([Vector2(-16, -68), Vector2(-20, -80), Vector2(-10, -88), Vector2(4, -90), Vector2(19, -82), Vector2(16, -68)]), light)
			draw_colored_polygon([Vector2(-16, -71), Vector2(16, -71), Vector2(17, -65), Vector2(0, -62), Vector2(-17, -65)], dark)
			draw_circle(Vector2(0, -77), 2.2, look.GOLD, true, -1, true)
		"field":
			draw_colored_polygon(_curve([Vector2(-15.5, -67), Vector2(-16, -81), Vector2(-9, -85), Vector2(9, -85), Vector2(16, -81), Vector2(15.5, -67)]), light)
			draw_line(Vector2(-15.5, -74), Vector2(15.5, -74), dark, 1.2, true)
			draw_colored_polygon(_curve([Vector2(-14, -69), Vector2(-17, -63.5), Vector2(0, -65.5), Vector2(17, -63.5), Vector2(14, -69)]), dark)
		"beret":
			var way := 1.0 if how.parting == 0 else -1.0
			var shape := _curve([Vector2(-15.5, -67), Vector2(-16, -78), Vector2(-6, -86), Vector2(10, -86), Vector2(23, -77), Vector2(22, -69), Vector2(15.5, -68)])
			for i in shape.size():
				shape[i].x *= way
			draw_colored_polygon(shape, dark.lerp(light, 0.35))
			draw_line(Vector2(-15.5, -68), Vector2(15.5, -68), dark.darkened(0.3), 2.6, true)
			draw_circle(Vector2(-8 * way, -73.5), 2.0, look.GOLD, true, -1, true)
		"wool":
			draw_colored_polygon(_curve([Vector2(-15.5, -66), Vector2(-16, -78), Vector2(-8, -88), Vector2(0, -90), Vector2(8, -88), Vector2(16, -78), Vector2(15.5, -66)]), light.lerp(Color(0.34, 0.32, 0.3), 0.5))
			draw_colored_polygon([Vector2(-16.5, -72), Vector2(16.5, -72), Vector2(16, -64.5), Vector2(-16, -64.5)], dark.lightened(0.12))
			for x in range(-12, 14, 4):
				draw_line(Vector2(x, -71), Vector2(x, -65.5), dark, 0.9, true)
		"bare":
			match how.parting:
				0: draw_colored_polygon(_curve([Vector2(-14.5, -58), Vector2(-17, -74), Vector2(-9, -86), Vector2(4, -87), Vector2(16, -78), Vector2(14.5, -59), Vector2(12, -69), Vector2(2, -75), Vector2(-9, -71), Vector2(-12, -67)]), hair)
				1: draw_colored_polygon(_curve([Vector2(-14.5, -61), Vector2(-15.5, -75), Vector2(-7, -83), Vector2(7, -83), Vector2(15.5, -75), Vector2(14.5, -61), Vector2(12, -72), Vector2(-12, -72)]), hair)
				_: draw_colored_polygon(_curve([Vector2(-15, -55), Vector2(-18.5, -72), Vector2(-10, -87), Vector2(7, -88), Vector2(18, -76), Vector2(15.5, -55), Vector2(12.5, -66), Vector2(8, -75), Vector2(-4, -70), Vector2(-12, -70)]), hair)


## Rounds the corners between the first and the last point.
static func _curve(points: Array) -> PackedVector2Array:
	var line := Curve2D.new()
	for i in points.size():
		var way := Vector2.ZERO
		if i > 0 and i < points.size() - 1:
			way = (points[i + 1] - points[i - 1]) * 0.16
		line.add_point(points[i], -way, way)
	return line.tessellate(3, 6)
