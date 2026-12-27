extends RefCounted
## Placing and drawing on the flat map without a mouse. With a tool or a piece in hand the arrows move a cross over the map, with
## Shift further, and Enter does there what a click would do. Everything goes through `hand`, as if the mouse had done it, so
## whatever a tool learns works here, too.

const STEP := 8.0            # on the screen
const FAR := 6.0             # times as much with Shift
const EDGE := 60.0           # the map follows once the cross is this near its edge
const SAME := 4.0

var window: CanvasLayer
var on := false              # the cross leads, not the mouse
var _stays := false          # since the last Enter
var _mouse := Vector2.ZERO   # where that lay then


## The mouse is there. It leads again once it has moved: Godot also tells of one that lies still, when something changes below it.
func leave(there: Vector2) -> void:
	if on and there.distance_to(_mouse) > SAME:
		on = false
		window._show_hint()


## Is something in hand that a spot on the flat map is wanted for?
func _wants_spot() -> bool:
	return not window.is_in_3d() and not window._mission_sheet.visible and (window.desk.tool.layer != "" or not window.hand.placing.is_empty() or window.hand.measuring)


func arrow(way: Vector2, far: bool) -> bool:
	var hand: RefCounted = window.hand
	# What was just put down is moved with the arrows, until Enter goes on to the next one.
	if not _wants_spot() or not window.desk.chosen.is_empty() and hand.placing.is_empty() and hand.draft.is_empty():
		return false
	var view: Control = window.view
	_begin()
	var to: Vector2 = hand.pointer + way * STEP * (FAR if far else 1.0)
	var inside: Vector2 = to.clamp(Vector2(EDGE, EDGE), (view.size - Vector2(EDGE, EDGE)).max(Vector2(EDGE, EDGE)))
	if inside != to:
		view.pan(inside - to)
		hand._from += inside - to         # where a frame begins lies on the ground
	var moved := InputEventMouseMotion.new()
	moved.position = inside
	hand.input(moved)
	_stays = false
	return true


func enter() -> bool:
	var hand: RefCounted = window.hand
	# Whoever draws with the mouse ends the line with Enter.
	if not _wants_spot() or not on and not hand.draft.is_empty():
		return false
	if hand.placing.is_empty() and hand.draft.is_empty() and not window.desk.chosen.is_empty():
		window.desk.choose([])
		_begin()
		return true
	_begin()
	if hand.doing == "frame":
		_click(false)
		return true
	if hand.draft.size() > 1 and _stays:
		hand.finish_draft()
		return true
	_stays = true
	_click(true)
	# A frame stays open until the next Enter.
	if hand.doing != "frame":
		_click(false)
	return true


# From where the mouse is, or else from the middle of the map.
func _begin() -> void:
	window._work_in(window.view)
	if not on:
		on = true
		_mouse = window.view.get_local_mouse_position()
		if not window.desk.pointer_inside:
			window.hand.pointer = window.view.size * 0.5
		window._show_hint()
	window.desk.pointer_inside = true
	window.view.refresh_over()


func _click(down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	press.position = window.hand.pointer
	window.hand.input(press)


## What the arrows and Enter do now, as the key of a text.
func hint() -> String:
	if not on or not _wants_spot():
		return ""
	if not window.desk.chosen.is_empty() and window.hand.placing.is_empty() and window.hand.draft.is_empty():
		return "hint.aim_next"
	if window.hand.measuring or window.hand.placing.is_empty() and window.desk.tool_shape() in ["line", "area"]:
		return "hint.aim_line"
	return "hint.aim_frame" if window.hand.placing.is_empty() and window.desk.tool_shape() == "frame" else "hint.aim"


func draw(sheet: Control) -> void:
	if not on or not _wants_spot():
		return
	var at: Vector2 = window.hand.pointer
	for way in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		sheet.draw_line(at + way * 9.0, at + way * 27.0, Color.BLACK, 4.0)
		sheet.draw_line(at + way * 10.0, at + way * 26.0, Color.WHITE, 2.0)
