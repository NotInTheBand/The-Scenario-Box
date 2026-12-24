extends RefCounted
## Draws on the plan what an assistant and its person talk about: pins, what the assistant has just made or changed, and
## where it is at work.

## Violet is the assistant's own colour: the first on the paper of the map, the second on the dark parts of the window.
const ON_PAPER := Color("6a45d6")
const ON_DARK := Color("b9a6ff")
const PIN := Color("d9b765")
const GOES := 0.3                # seconds that its pointer takes to the next spot
const STAYS := 6.0

var tools: RefCounted
var look: RefCounted
var symbols: RefCounted

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _since := INF


## The pointer goes to where something was changed.
func point_at(p: Vector2) -> void:
	_from = _where() if _since < STAYS else p
	_to = p
	_since = GOES if look.calm else 0.0


## True as long as the pointer moves or goes away, so the map has to be drawn anew.
func go_on(seconds: float) -> bool:
	if _since > STAYS:
		return false
	var before := _since
	_since += seconds
	return before < GOES or _since > STAYS


func _where() -> Vector2:
	return _from.lerp(_to, smoothstep(0.0, 1.0, clampf(_since / GOES, 0.0, 1.0)))


func draw(on: Control, view: Control, with_pointer := true) -> void:
	if tools.edits == null:
		return
	var put: Transform2D = view.put()
	var marked := {}
	for id in tools.marks:
		marked[id if not id.begins_with("people.") else tools.window.mission.group_with(id.trim_prefix("people."))] = true
	if not marked.is_empty():
		for thing in view.things.call():
			if marked.has(thing[0]):
				symbols.glow(on, thing[1], thing[2], put, ON_PAPER)
	for id in tools.gone:
		var at: Vector2 = put * tools.gone[id]
		on.draw_line(at - Vector2(7, 7), at + Vector2(7, 7), ON_PAPER, 3.0, true)
		on.draw_line(at - Vector2(7, -7), at + Vector2(7, -7), ON_PAPER, 3.0, true)
	for pin in tools.pins:
		var at: Vector2 = put * pin.at
		on.draw_colored_polygon(PackedVector2Array([at, at + Vector2(-9, -20), at + Vector2(9, -20)]), PIN)
		on.draw_circle(at + Vector2(0, -24), 12.0, PIN, true, -1, true)
		on.draw_arc(at + Vector2(0, -24), 12.0, 0, TAU, 32, symbols.INK, 1.2, true)
		var font: Font = look.font(700)
		var wide := font.get_string_size(pin.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		on.draw_string(font, at + Vector2(-wide * 0.5, -19), pin.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, symbols.INK)
	if with_pointer and _since < STAYS:
		_pointer(on, put * _where())


func _pointer(on: Control, at: Vector2) -> void:
	on.draw_colored_polygon(PackedVector2Array([at, at + Vector2(0, 19), at + Vector2(5, 14.5), at + Vector2(13, 14)]), ON_PAPER)
	var font: Font = look.font(640)
	var text: String = tools.window.helper_name
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	on.draw_rect(Rect2(at + Vector2(13, 17), Vector2(wide + 14, 21)), ON_PAPER)
	on.draw_string(font, at + Vector2(20, 32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
