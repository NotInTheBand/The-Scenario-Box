extends RefCounted
## What the parts of the Gods Eye View screen share: small buttons, sheets, the sign of a unit, and how things are called.

const NEAR := "eye_near_"            # begins the name of a place that goes along with a unit (gods_eye/control.gd)

var look: RefCounted
var words_list := {}
var unit_types := {}
var units                              # gods_eye/units.gd, or null
var signs: RefCounted                  # symbols.gd of the editor, which draws the units
var picture := {}:
	set(now):
		picture = now
		if allowance != null:
			allowance.picture = now
var allowance: RefCounted              # allowance.gd: what the mission lets this player spend
var key := "F7"                        # leads in and out
var can_call := false                  # the mission has something that this player can call for
var next_step := Callable()              # of the first steps, for the line at the foot while their box has no room (desk.gd)
var actions := {}                      # what the mode can do, by name
var has_triggers := false              # that part is there


var _names := {}                       # what a title looks like once it is made harmless, because this is asked for every group


# --- What changes seldom, but is asked with every picture ---

## Like the ones in look.gd, but without making the same boxes again.
func choose_row(made: Button, yes: bool) -> void:
	if not made.has_meta("lit") or made.get_meta("lit") != yes:
		made.set_meta("lit", yes)
		look.choose_row(made, yes)


func light_chip(made: Button, on: bool) -> void:
	if not made.has_meta("lit") or made.get_meta("lit") != on:
		made.set_meta("lit", on)
		look.light_chip(made, on)


func _name(title: String) -> String:
	if not _names.has(title):
		if _names.size() > 1000:
			_names.clear()
		_names[title] = look.plain(title, 40)
	return _names[title]


## A dark sheet that lets nothing of the battle through where text stands.
func sheet(mark := Color.TRANSPARENT, padding := 14.0) -> PanelContainer:
	var made: PanelContainer = look.pane(padding, mark, Color(look.GLASS, 0.96))
	made.mouse_filter = Control.MOUSE_FILTER_STOP
	return made


## Small, for everything that isn't the one main thing. Tab reaches it, and a click leaves the keys with the camera (panel.gd).
func button(text: String, tip := "", on := false) -> Button:
	var made: Button = look.chip(text, on)
	made.text = ("✓  " if on else "") + text
	made.add_theme_font_override("font", look.font(560))
	made.add_theme_font_size_override("font_size", look.px(13))
	made.tooltip_text = tip
	# As large as when it can be pressed, so that nothing beside it moves.
	made.add_theme_stylebox_override("disabled", look.box(Color(1, 1, 1, 0.03), 12, 7))
	return made


## One of a few, side by side: [[value, text, tip], ...].
func choice(of: Array, now, done: Callable) -> HFlowContainer:
	var made: HFlowContainer = look.flow(4)
	for one in of:
		var b := button(one[1], one[2] if one.size() > 2 else "", same(one[0], now))
		b.set_meta("value", one[0])
		b.pressed.connect(func() -> void: done.call(one[0]))
		made.add_child(b)
	return made


static func same(a, b) -> bool:
	return typeof(a) == typeof(b) and a == b


## The mouse is held down on it. Whoever builds it anew now takes the button away under a click.
static func is_pressed(what: Control) -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and what.is_visible_in_tree() and what.get_global_rect().has_point(what.get_global_mouse_position())


## A line to search in, which Escape empties first.
func search(hint: String, changed: Callable) -> LineEdit:
	var made: LineEdit = look.field(hint, 60)
	made.add_theme_font_size_override("font_size", look.px(14))
	made.set_meta("search", true)
	made.text_changed.connect(changed)
	return made


func clear(what: Node) -> void:
	for child in what.get_children():
		what.remove_child(child)
		child.queue_free()


## Every word that was searched for is in it, in any order.
static func fits(text: String, wanted: String) -> bool:
	text = text.to_lower()
	return Array(wanted.to_lower().split(" ", false)).all(func(w: String) -> bool: return text.contains(w))


# --- Sides ---

## Whether whoever sits here also leads soldiers. Not with a role that has none, or without a role at all.
func has_team() -> bool:
	return _has_side() and picture.get("only_above") != true


func _has_side() -> bool:
	return str(picture.get("own_side", "?")) != ""


## The side of whoever sits here. Without a team it is the first one that somebody plays, so that colours, lists and what is
## placed next begin with the players' side for them, too.
func own_side() -> String:
	var sides: Dictionary = picture.get("sides", {})
	if picture.has("own_side") and _has_side():
		return str(picture.own_side)
	for s in picture.get("seats", {}).values():
		if s.get("here", true) and sides.has(s.get("side", "")):
			return s.side
	return sides.keys()[0] if not sides.is_empty() else ""


## A side that players lead: the host's own, and with others also the one that somebody else leads.
func is_led(side: String) -> bool:
	return side == own_side() or picture.get("seats", {}).values().any(func(s: Dictionary) -> bool: return s.get("side") == side and s.get("here", true))


func side_colour(side: String) -> Color:
	return look.side_colour(side, own_side(), picture.get("sides", {}).keys())


func side_name(side: String) -> String:
	var known: Dictionary = picture.get("sides", {}).get(side, {})
	return look.plain(known.get("title", side.capitalize()), 24)


func groups_of(side: String) -> Array:
	var all: Dictionary = picture.get("groups", {})
	return all.keys().filter(func(n: String) -> bool: return all[n].get("side") == side)


# --- Units ---

## What stands before the colon: "rifles:8" is rifles.
static func kind_of(units) -> String:
	return str(units[0]).get_slice(":", 0) if units is Array and not units.is_empty() else ""


## The sign that is drawn for it: an own type has that of what it is made from.
func sign_of(kind: String) -> String:
	for i in 8:
		var own = unit_types.get(kind)
		if not own is Dictionary:
			break
		kind = str(own.get("mark", own.get("from", own.get("unit", ""))))
	return kind


func kind_name(kind: String) -> String:
	var own = unit_types.get(kind)
	if own is Dictionary:
		return look.plain(own.get("title", own.get("name", kind)), 40)
	return look.again(words_list.get("units", {}).get(kind, {}).get("says", kind))


func is_vehicle(kind: String) -> bool:
	return words_list.get("units", {}).get(sign_of(kind), {}).get("vehicle", false)


## Everything that can be brought in, the game's kinds first: [{unit, title, vehicle, own, off}]. `off` says why one can't be.
func kinds(side: String) -> Array:
	var out := []
	if units != null and units.has_method("cards"):
		for card in units.cards(side):
			out.append({"unit": str(card.unit), "title": _name(look.again(card.get("title", kind_name(str(card.unit))))), "vehicle": card.get("vehicle", false),
				"own": card.get("type", false), "off": str(card.get("off", ""))})
		# An own type without a name would be called like what it is made from.
		for one in out:
			if one.own and out.any(func(o: Dictionary) -> bool: return o.unit != one.unit and o.title == one.title):
				one["title"] = look.plain(one.unit.capitalize(), 40)
		return out
	for id in words_list.get("units", {}).keys() + unit_types.keys():
		out.append({"unit": id, "title": kind_name(id), "vehicle": is_vehicle(id), "own": unit_types.has(id), "off": ""})
	return out


## Several kinds that come together, such as a platoon: [{title, units}].
func sets() -> Array:
	return units.sets() if units != null and units.has_method("sets") else []


## A line from the mode, with groups called as the host knows them and not by the names in the file.
func told(text: String) -> String:
	if text.contains("\""):
		for n in picture.get("groups", {}):
			text = text.replace("\"%s\"" % n, group_name(n)).replace("\"%s\"" % picture.groups[n].get("title", ""), group_name(n))
	return look.plain(text, 200)


func group_name(name_: String) -> String:
	var g: Dictionary = picture.get("groups", {}).get(name_, {})
	var title := str(g.get("title", ""))
	return _name(title if title != "" else kind_name(kind_of(g.get("units"))))


## "6 of 8 men", "2 vehicles".
func strength(g: Dictionary) -> String:
	var out := PackedStringArray()
	var most := int(g.get("men_at_start", 0))
	if int(g.get("vehicles_at_start", g.get("vehicles", 0))) > 0:
		out.append(count("vehicles", int(g.get("vehicles", 0)), int(g.get("vehicles_at_start", 0))))
	elif most > 0:
		out.append(count("men", int(g.get("men", 0)), most))
	return ", ".join(out)


func count(what: String, now: int, most: int) -> String:
	if now < most:
		return look.say("eye.%s_of" % what, {"now": now, "most": most})
	return look.say("eye.%s" % (what if now != 1 else "one_" + what), {"now": now})


## An order as a few words: "Attack", "Go there".
func order_name(order) -> String:
	if not order is Dictionary or order.is_empty():
		return look.say("eye.no_order")
	var what := str(order.get("do", ""))
	if what == "arrive":
		return look.say("eye.order.arrive")
	if what == "wait":
		return look.say("eye.wait", {"seconds": int(order.get("seconds", 0))})
	var says := str(look.words.get("eye.order." + what, words_list.get("orders", {}).get(what, {}).get("menu", what)))
	if what == "hold" and order.get("quiet") is bool and order.quiet:
		says = look.say("eye.order.quiet")
	# Where to, if that place has a name, or whom it is about.
	var where = order.get("place", order.get("along"))
	var near = order.get("near", where.trim_prefix(NEAR) if where is String and where.begins_with(NEAR) else "")
	if near is String and picture.get("groups", {}).has(near):
		return look.say("eye.order_to", {"what": says, "place": group_name(near)})
	if where is String and where != "" and not where.begins_with("eye_"):
		says = look.say("eye.order_to", {"what": says, "place": look.plain(where.capitalize(), 40)})
	return says


## "" if the host may do this now, or why not.
func why_not(right: String) -> String:
	if right == "":
		return ""
	# What can't be done in this version, by the part that would do it.
	var off = picture.get("off", {}).get("story" if right in ["triggers", "effects", "messages"] else right)
	if off != null and str(off) != "":
		return look.plain(off, 200)
	var may = picture.get("rights", {}).get("may")
	return "" if not may is Array or right in may else look.say("eye.may_not." + right)


## Whether this action exists for whoever looks from above. With limits only what the mission lists does, and the rest isn't shown.
func may(action: String) -> bool:
	return allowance == null or allowance.may(action)


## No limits: everything that the rights allow.
func is_free() -> bool:
	return allowance == null or not allowance.is_on()


## [men, vehicles] that "rifles:8" stands for, as `count` in gods_eye/units.gd.
func count_unit(unit: String) -> Array:
	var word := unit.get_slice(":", 0)
	var number := int(unit.get_slice(":", 1)) if ":" in unit else 0
	var one: Dictionary = words_list.get("units", {}).get(word, unit_types.get(word, {}))
	if is_vehicle(word):
		return [0, maxi(1, number)]
	return [number if number > 0 else int(one.get("men", words_list.get("units", {}).get(sign_of(word), {}).get("men", 1))), 0]


## The sign of a unit in a small box, in the colour of its side.
## `side` is whose it is, for players who don't go by colours.
func unit_sign(kind: String, colour: Color, high := 20.0, side := "") -> Control:
	var made := UnitSign.new()
	made.kind = sign_of(kind)
	made.colour = colour
	made.signs = signs
	made.pointed = look.shapes and side != "" and side != own_side()
	made.custom_minimum_size = Vector2(look.px(high) * 1.5, look.px(high))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class UnitSign extends Control:
	var kind := ""
	var colour := Color.WHITE
	var signs: RefCounted
	var pointed := false

	func _draw() -> void:
		var box := Rect2(Vector2.ONE, (size - Vector2(2, 2)).max(Vector2.ZERO))
		if pointed:
			box = box.grow_individual(-box.size.y * 0.3, 0, -box.size.y * 0.3, 0)
			var around: PackedVector2Array = signs.frame(box, true)
			draw_colored_polygon(around.slice(0, -1), Color(colour, 0.16))
			signs.unit(self, kind, box, colour)
			draw_polyline(around, colour, 1.6, true)
			return
		draw_rect(box, Color(colour, 0.16))
		signs.unit(self, kind, box, colour)
		draw_rect(box, colour, false, 1.6)


## A thin bar for how much of something is used. It says so in words beside it, so the colour isn't needed.
func room(now: float, most: float, warn: float) -> Control:
	var made := Room.new()
	made.share = clampf(now / maxf(most, 1.0), 0.0, 1.0)
	made.colour = look.WARN if now >= warn else look.ACCENT
	made.custom_minimum_size = Vector2(56, 5)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class Room extends Control:
	var share := 0.0
	var colour := Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.16))
		draw_rect(Rect2(0, 0, size.x * share, size.y), colour)


## For what can't be taken back, or hits many at once: the first press asks, the second within a few seconds does it.
func sure(b: Button, ask: String, done: Callable) -> void:
	if b.has_meta("asked"):
		done.call()
		return
	var was := b.text
	b.set_meta("asked", true)
	b.text = ask
	b.add_theme_color_override("font_color", look.WARN)
	var again: WeakRef = weakref(b)
	b.get_tree().create_timer(3.5 * look.pace).timeout.connect(func() -> void:
		var there = again.get_ref()
		if there != null:
			there.remove_meta("asked")
			there.text = was
			there.add_theme_color_override("font_color", look.INK))


## With several players: whose group this is. "" alone, and for groups that nobody leads.
func led_by(g: Dictionary) -> String:
	var seats: Dictionary = picture.get("seats", {})
	var here: Array = seats.keys().filter(func(s: String) -> bool: return seats[s].get("side") == g.get("side") and seats[s].get("here", true))
	if here.size() < 2 or g.get("owner") != "player" or not g.get("seat") in here:
		return ""
	return look.plain(seats[g.seat].get("title", g.seat), 24)


## What a group is about, in a few words: what holds it back first, then its order.
func doing(g: Dictionary) -> String:
	if g.get("owner") == "frozen":
		return look.say("eye.owner.frozen")
	if g.get("owner") == "ai" and not (g.get("order") is Dictionary and g.order.get("do") == "arrive"):
		return look.say("eye.led_by_ai")
	var queue: Array = g.get("queue", []) if g.get("queue") is Array else []
	return order_name(g.get("order")) + (look.say("eye.and_more", {"count": queue.size()}) if not queue.is_empty() else "")


## A box to tick, with its words beside it. `on` null: some have it and some don't.
func check(text: String, on, tip := "") -> Button:
	var made: Button = look.list_row(34.0)
	made.tooltip_text = tip
	var inside: HBoxContainer = look.row(10)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 10
	inside.offset_right = -8
	made.add_child(inside)
	var box := Tick.new()
	box.on = on
	box.colour = look.ACCENT if on != false else look.SOFT
	box.custom_minimum_size = Vector2(look.px(17), look.px(17))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(box)
	var words: Label = look.paragraph(text, 2, 14, look.INK, 520)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(words)
	# Two lines of words need more room than one.
	words.resized.connect(func() -> void: made.custom_minimum_size.y = maxf(look.px(34), words.get_minimum_size().y + 14.0))
	return made


class Tick extends Control:
	var on = false
	var colour := Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ONE, (size - Vector2(2, 2)).max(Vector2.ZERO)), colour, false, 1.6)
		if on == null:
			draw_line(size * Vector2(0.28, 0.5), size * Vector2(0.72, 0.5), colour, 2.2)
		elif on:
			draw_polyline(PackedVector2Array([size * Vector2(0.24, 0.52), size * Vector2(0.43, 0.72), size * Vector2(0.78, 0.28)]), colour, 2.2, true)
