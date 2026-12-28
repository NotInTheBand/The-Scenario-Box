extends RefCounted
## What lies over the editor (a question, a sheet, the maps to choose from, the first page, the guide) can be used without a
## mouse: Tab and Shift+Tab go from one thing to the next and stay inside, the arrows go to the neighbour, Enter
## presses, Page up and down turn what is longer.
##
## Buttons of the editor take no focus, so that its keys go on working after a click. So one gets it only for as long as the
## keys are on it.
##
## F4 does the same for the panels of the editor itself: it leads from the map to the right one, the lists on the left, the tools
## and the bar at the top, and back to the map.

const SIDES := {KEY_LEFT: SIDE_LEFT, KEY_RIGHT: SIDE_RIGHT, KEY_UP: SIDE_TOP, KEY_DOWN: SIDE_BOTTOM}

var part: Control            # the panel of the editor that has the keys, null for the map
var _place := 0              # where they were in it: what they pressed may be built anew


## True if the key led somewhere. `over` is what lies on top.
func key(over: Control, event: InputEventKey) -> bool:
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	if event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		return _turn_page(over, -1 if event.keycode == KEY_PAGEUP else 1)
	if event.keycode != KEY_TAB and not SIDES.has(event.keycode):
		return false
	var all := in_reach(over)
	if all.is_empty():
		return false
	var now: Control = over.get_viewport().gui_get_focus_owner()
	if now != null and not over.is_ancestor_of(now):
		now = null
	if event.keycode == KEY_TAB:
		var at := all.find(now)
		if at < 0:
			_go(all[-1] if event.shift_pressed else all[0])
		else:
			_go(all[posmod(at + (-1 if event.shift_pressed else 1), all.size())])
		return true
	# In a line of text the arrows to the side move between the letters, and in a longer text all of them do. A slider moves.
	if now is TextEdit or now is Range or now is LineEdit and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		return false
	if now == null:
		_go(all[0])
		return true
	var next := _beside(now, all, SIDES[event.keycode])
	if next != null:
		_go(next)
	return true


## The keys go on to the next of these panels, or back to the one before. After the last one they belong to the map again.
func go_round(panels: Array, back := false) -> void:
	var there := panels.filter(func(c: Control) -> bool: return c.is_visible_in_tree() and not in_reach(c).is_empty())
	if back:
		there.reverse()
	var at := there.find(part) + 1
	leave()
	if at < there.size():
		part = there[at]
		_go(in_reach(part)[0])


func leave() -> void:
	if part != null and is_instance_valid(part):
		var now: Control = part.get_viewport().gui_get_focus_owner()
		if now != null and part.is_ancestor_of(now):
			now.release_focus()
	part = null
	_place = 0


## True if the key counts for the panel that has the keys. Enter and what is typed go on to the button or field that has them.
func in_part(event: InputEventKey, writing: bool) -> bool:
	if not part.is_visible_in_tree():
		leave()
		return false
	var now: Control = part.get_viewport().gui_get_focus_owner()
	var led: bool = event.keycode == KEY_TAB or SIDES.has(event.keycode)
	if now == null and (led or event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]):
		# What had them is gone. They go on from what stands there now.
		var all := in_reach(part)
		if not all.is_empty():
			_go(all[mini(_place, all.size() - 1)])
			if not (event.keycode == KEY_TAB):
				return true
	var good := key(part, event)
	now = part.get_viewport().gui_get_focus_owner()
	if now != null and part.is_ancestor_of(now):
		_place = maxi(in_reach(part).find(now), 0)
	return good or led and not writing


## The keys go to this one, which stands in their panel, wherever what they pressed has gone.
func go(to: Variant) -> void:
	if part == null or not is_instance_valid(to) or not to.is_inside_tree():
		return
	_go(to)
	_place = maxi(in_reach(part).find(to), 0)


## Gives this one the focus without showing it, so that Enter presses it.
func ready(button: Control, seen := false) -> void:
	_take(button, not seen)


## Makes something anew with `fill` while the keys are on a part of it. Afterwards they are on the same one, or on what stands in its
## place now, or each press would send them back to the top.
func keep(over: Control, fill: Callable) -> void:
	var now: Control = over.get_viewport().gui_get_focus_owner() if over.is_inside_tree() else null
	if now == null or not over.is_ancestor_of(now) or now is OptionButton and now.get_popup().visible:
		fill.call()
		return
	var is_ := _sign(now)
	var before := in_reach(over)
	var at := before.find(now)
	var like := before.slice(0, maxi(at, 0)).filter(func(c: Control) -> bool: return _sign(c) == is_).size()
	var column: int = now.caret_column if now is LineEdit else 0
	fill.call()
	if at < 0 or over.get_viewport().gui_get_focus_owner() != null:
		return
	var after := in_reach(over)
	if after.is_empty():
		return
	var same := after.filter(func(c: Control) -> bool: return _sign(c) == is_)
	var from_end := before.size() - at
	var place := at if at < from_end else after.size() - from_end      # what is near the foot stays near it
	var to: Control = same[mini(like, same.size() - 1)] if not same.is_empty() else after[clampi(place, 0, after.size() - 1)]
	_take(to, false)
	if to is LineEdit:
		to.caret_column = column


# By which something is known again. What stands in a list of choices changes with the choice.
func _sign(c: Control) -> Array:
	return [c.get_class(), c.tooltip_text, c.text if c is Button and not c is OptionButton else ""]


## Everything in there that can be pressed or filled in, in the order in which it stands.
func in_reach(over: Control) -> Array:
	return over.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
		if not c.is_visible_in_tree() or c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			return false
		return c is BaseButton and not c.disabled or c is LineEdit and c.editable and not c.get_parent() is SpinBox or c is TextEdit and c.editable or c is Slider)


# In the largest part that can be scrolled: that is what people read.
func _turn_page(over: Control, way: int) -> bool:
	var all := over.find_children("*", "ScrollContainer", true, false).filter(func(c: Control) -> bool: return c.is_visible_in_tree())
	if all.is_empty():
		return false
	all.sort_custom(func(a: Control, b: Control) -> bool: return a.size.x * a.size.y > b.size.x * b.size.y)
	all[0].scroll_vertical += int(way * all[0].size.y * 0.85)
	return true


## The nearest one on that side. What lies straight ahead counts more than what is only a little nearer.
func _beside(now: Control, all: Array, side: int) -> Control:
	var from: Rect2 = now.get_global_rect()
	var best: Control = null
	var least := INF
	for c in all:
		if c == now:
			continue
		var to: Rect2 = c.get_global_rect()
		var ahead := 0.0
		var aside := 0.0
		match side:
			SIDE_LEFT: ahead = from.position.x - to.end.x
			SIDE_RIGHT: ahead = to.position.x - from.end.x
			SIDE_TOP: ahead = from.position.y - to.end.y
			SIDE_BOTTOM: ahead = to.position.y - from.end.y
		if ahead < -4.0:
			continue
		if side in [SIDE_LEFT, SIDE_RIGHT]:
			aside = maxf(maxf(to.position.y - from.end.y, from.position.y - to.end.y), 0.0)
		else:
			aside = maxf(maxf(to.position.x - from.end.x, from.position.x - to.end.x), 0.0)
		var far := ahead + aside * 3.0
		if far < least:
			least = far
			best = c
	return best


func _go(c: Control) -> void:
	_take(c, false)
	if c is LineEdit:
		c.select_all()
	var above := c.get_parent()
	while above != null and not above is ScrollContainer:
		above = above.get_parent()
	if above != null:
		above.ensure_control_visible(c)


func _take(c: Control, quietly: bool) -> void:
	if c.focus_mode != Control.FOCUS_ALL:
		var was := c.focus_mode
		c.focus_mode = Control.FOCUS_ALL
		c.focus_exited.connect(func() -> void: c.set_deferred("focus_mode", was), CONNECT_ONE_SHOT)
	c.grab_focus(quietly)
