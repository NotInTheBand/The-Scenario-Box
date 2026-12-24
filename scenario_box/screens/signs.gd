extends CanvasLayer
## The names above people of the story while a battle runs. Which ones, and for whom, comes from the game layer
## as `sign`. Where somebody is, `where` is asked in every frame, on the player's own computer.

const HEAD := 2.3            # metres above the ground
const NEAR := 60.0           # from here on a sign gets smaller, until it is FAR away
const FAR := 260.0
const SMALLEST := 0.8
const JUMP := 12.0           # metres. Whoever moves further at once didn't walk, so the sign jumps as well
const WIDEST := 280.0
const GAP := 3.0

var look: RefCounted
## ("person", name) -> [x, y, z], or null while there is nobody.
var where: Callable

var _signs := {}             # name -> {"sign", "for": {who sees it: true}, "at": Vector3 or null, "lift"}


func _ready() -> void:
	# Behind all that the game shows on the screen, and before the battle.
	layer = -1
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the camera has moved.
	process_priority = 1000


## `to`: for whom it is. The same person can have one for the own side and one for the enemy.
func turn_on(who: String, words: String, colour: Color, to: String) -> void:
	if not _signs.has(who):
		var made := Sign.new()
		made.colour = colour
		made.glass = look.GLASS
		var text: Label = look.label(words, 14, look.INK, 620)
		# A label that may be cut says it needs no room.
		var wide: float = text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		text.custom_minimum_size.x = ceilf(minf(wide + 1.0, WIDEST))
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		made.add_child(text)
		made.modulate.a = 0.0
		made.hide()
		add_child(made)
		_signs[who] = {"sign": made, "for": {}, "at": null, "lift": 0.0}
	_signs[who]["for"][to] = true


func turn_off(who: String, to: String) -> void:
	if not _signs.has(who):
		return
	_signs[who]["for"].erase(to)
	if _signs[who]["for"].is_empty():
		_signs[who].sign.queue_free()
		_signs.erase(who)


func _process(seconds: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var seen := []
	for who in _signs:
		var s: Dictionary = _signs[who]
		var spot = where.call("person", who) if where.is_valid() else null
		if camera == null or not spot is Array or spot.size() != 3:
			s.sign.hide()
			s.at = null
			continue
		var at := Vector3(spot[0], spot[1] + HEAD, spot[2])
		# A man moves in steps of the battle, the camera in every frame. This takes the jerks out.
		s.at = at if s.at == null or s.at.distance_to(at) > JUMP else s.at.lerp(at, 1.0 - exp(-14.0 * seconds))
		if camera.is_position_behind(s.at):
			s.sign.hide()
			continue
		seen.append([camera.global_position.distance_to(s.at), camera.unproject_position(s.at), s])
	# The nearest keeps its place, the others make way upwards.
	seen.sort_custom(func(a, b): return a[0] < b[0])
	var taken: Array[Rect2] = []
	var window := get_viewport().get_visible_rect()
	for x in seen:
		var s: Dictionary = x[2]
		var made: Sign = s.sign
		var size: float = remap(clampf(x[0], NEAR, FAR), NEAR, FAR, 1.0, SMALLEST)
		var wide: Vector2 = made.get_combined_minimum_size() * size
		var place := Rect2(x[1] - Vector2(wide.x * 0.5, wide.y + Sign.TIP * size), wide)
		if not window.grow(20.0).intersects(place):
			made.hide()
			continue
		var lift := 0.0
		for other in taken:
			var here := Rect2(place.position - Vector2(0, lift), place.size)
			if here.grow(GAP).intersects(other):
				lift = place.end.y - other.position.y + GAP
		var is_new := not made.visible
		s.lift = lift if is_new else lerpf(s.lift, lift, 1.0 - exp(-12.0 * seconds))
		# Counted with where it will come to rest, so that two don't push each other to and fro.
		taken.append(Rect2(place.position - Vector2(0, lift), place.size))
		# Nearer ones lie on top, so that no line crosses a name.
		made.z_index = -taken.size()
		taken.sort_custom(func(a, b): return a.position.y > b.position.y)
		if is_new:
			made.modulate.a = 0.0
			made.show()
		made.modulate.a = 1.0 if look.calm else move_toward(made.modulate.a, 1.0, seconds * 4.0)
		made.stem = s.lift / size
		made.scale = Vector2(size, size)
		made.position = (place.position - Vector2(0, s.lift)).round()


class Sign extends PanelContainer:
	const TIP := 7.0
	var colour := Color.WHITE
	var glass := Color.BLACK
	var stem := 0.0:         # how far it had to make way
		set(value):
			if absf(value - stem) > 0.2:
				stem = value
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var free := StyleBoxEmpty.new()
		free.content_margin_left = 9
		free.content_margin_right = 9
		free.content_margin_top = 3
		free.content_margin_bottom = 5
		add_theme_stylebox_override("panel", free)

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(glass, 0.86))
		draw_rect(Rect2(0, size.y - 2, size.x, 2), colour)
		var middle := size.x * 0.5
		if stem > 1.0:
			draw_line(Vector2(middle, size.y), Vector2(middle, size.y + stem), Color(colour, 0.7), 1.5, true)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(middle - 5, size.y), Vector2(middle + 5, size.y), Vector2(middle, size.y + TIP - 1)]), colour)
