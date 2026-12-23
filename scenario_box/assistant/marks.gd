extends RefCounted
## Draws on the plan what an assistant and its person talk about: pins, what was changed last, groups and their first orders.
## The groups are only here until the editor can place them itself.

const PIN := Color("7a3fa0")

var tools: RefCounted
var look: RefCounted
var symbols: RefCounted


func draw(on: Control, view: Control) -> void:
	if tools.edits == null:
		return
	var put: Transform2D = view.put()
	for id in tools.fresh:
		if tools._on_map(id) and tools._value(id) is Dictionary:
			symbols.glow(on, tools.desk.layer_of(id), tools._value(id), put)
	_groups(on, view, put)
	for pin in tools.pins:
		var at: Vector2 = put * pin.at
		on.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-9, -20), at + Vector2(9, -20)]), PIN)
		on.draw_circle(at + Vector2(0, -24), 12.0, PIN, true, -1, true)
		var font: Font = look.font(700)
		var wide := font.get_string_size(pin.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		on.draw_string(font, at + Vector2(-wide * 0.5, -19), pin.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


func _groups(on: Control, view: Control, put: Transform2D) -> void:
	var s: Dictionary = tools.edits.scenario
	var groups: Dictionary = tools._table(s.get("groups"))
	var places: Dictionary = tools._table(s.get("places"))
	var stacked := {}
	for n in groups:
		var g: Dictionary = tools._table(groups[n])
		var stands = tools._table(groups.get(str(g.rides))).get("at") if g.has("rides") else g.get("at")
		var place := str(stands)
		var from: Dictionary = {"at": stands} if tools.map_data.is_point(stands) else tools._table(places.get(place))
		if tools.map_data.points_of("places", from).is_empty():
			continue
		var middle: Vector2 = put * tools.map_data.middle_of("places", from)
		var colour: Color = symbols.side_colour(g.get("side"))
		_order(on, put, g, places, middle, colour)
		var row: int = stacked.get(place, 0)
		stacked[place] = row + 1
		_flag(on, view, n, g, middle + Vector2(0, 20.0 + row * 22.0), colour)      # below the name of the place


# A box with the usual cross for men, or a bar for vehicles.
func _flag(on: Control, view: Control, n: String, g: Dictionary, at: Vector2, colour: Color) -> void:
	var box := Rect2(at - Vector2(13, 9), Vector2(26, 18))
	if tools.fresh.has("groups." + n):
		on.draw_rect(box.grow(5.0), Color(symbols.CHOSEN, 0.55))
	var later: bool = g.get("waits") is bool and g.waits
	on.draw_rect(box, Color(symbols.PAPER, 0.55 if later else 0.95))
	on.draw_rect(box, colour, false, 2.0)
	var units: Array = tools._list(g.get("units"))
	var rolls: bool = units.any(func(u: Variant) -> bool: return tools._table(tools._table(tools.words_list.get("units")).get(str(u).get_slice(":", 0))).get("vehicle", false))
	if rolls:
		on.draw_circle(box.get_center(), 5.0, colour, false, 1.6, true)
	else:
		on.draw_line(box.position, box.end, colour, 1.4, true)
		on.draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), colour, 1.4, true)
	if view.zoom > 0.25:
		var text: String = look.plain(n.replace("_", " ").capitalize(), 40) + (" (later)" if later else "")
		var wide: float = look.font(560).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		view.write(on, at + Vector2(20 + wide * 0.5, 0), text, 12, colour)


func _order(on: Control, put: Transform2D, g: Dictionary, places: Dictionary, from: Vector2, colour: Color) -> void:
	var order: Dictionary = tools._table(g.get("order"))
	var to: Dictionary = tools._table(places.get(str(order.get("along", order.get("place", "")))))
	var line := PackedVector2Array([from])
	for p in tools.map_data.points_of("places", to):
		line.append(put * p)
	if line.size() < 2 or line[-1].distance_to(from) < 24.0:
		return
	var faint := Color(colour, 0.6)
	on.draw_polyline(line, faint, 2.0, true)
	var ahead := (line[-1] - line[-2]).normalized()
	if ahead != Vector2.ZERO:
		on.draw_colored_polygon(PackedVector2Array([line[-1], line[-1] - ahead * 12 + ahead.orthogonal() * 6, line[-1] - ahead * 12 - ahead.orthogonal() * 6]), faint)
