extends VBoxContainer
## What can be brought into the battle: search, the side, how many, and one tile for each kind. A press takes it into the hand,
## and the next click on the ground puts it there. What was used last and what the host likes stands first.

signal said(message: Dictionary)

const RECENT := 4
const TIMES := [1, 2, 3, 5]

var kit: RefCounted
var hand: RefCounted
var settings: RefCounted
var search: LineEdit

var side := ""
var times := 1
var rides := false                     # men come in vehicles from the edge of the map
var leads := ""                        # who leads what comes, "" until it is chosen
var memory := {}                       # outlives this screen: recent, times, leads
var _recent := []
var _sides: Container
var _more: Container
var _list: VBoxContainer
var _built := []                       # what the tiles were made from
var _tiles := []                       # [button, units, and with limits: where its price stands, its words, what was shown]
var _none: Label                       # with limits: nothing is left to send


func _ready() -> void:
	_recent = memory.get("recent", [])
	times = memory.get("times", 1)
	rides = memory.get("rides", false)
	leads = memory.get("leads", "")
	add_theme_constant_override("separation", 10)
	var look: RefCounted = kit.look
	search = kit.search(look.say("eye.bring.search"), func(_t: String) -> void: _build())
	search.text_submitted.connect(func(_t: String) -> void: _take_first())
	add_child(search)
	_sides = look.column(6)
	add_child(_sides)
	_none = look.paragraph("", 5, 14, look.WARN)
	_none.set_meta("id", "limit.none")
	_none.hide()
	add_child(_none)
	var scroll: ScrollContainer = look.scroll()
	add_child(scroll)
	_list = look.column(4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_more = look.column(6)
	add_child(_more)


func fill(picture: Dictionary) -> void:
	var sides: Array = kit.allowance.sides(picture.get("sides", {}).keys()) if not kit.is_free() else picture.get("sides", {}).keys()
	if not side in sides:
		side = kit.own_side() if sides.is_empty() or kit.own_side() in sides else sides[0]
	var cards: Array = kit.kinds(side)
	if not kit.is_free():
		cards = cards.filter(func(c: Dictionary) -> bool: return kit.allowance.may_bring([c.unit], side))
	var now := [sides, side, cards, _likes(), {} if kit.is_free() else kit.allowance.limits()]
	if now != _built:
		_built = now.duplicate(true)
		_build()
	_mark()
	_show_prices()


func _likes() -> Array:
	return settings.value("eye_favourites") if settings != null else []


# --- The two rows of choices ---

func _choices() -> void:
	var look: RefCounted = kit.look
	kit.clear(_sides)
	kit.clear(_more)
	if _built[0].size() > 1 or kit.is_free():
		_sides.add_child(kit.choice(_built[0].map(func(s: String) -> Array: return [s, kit.side_name(s), look.say("eye.bring.side.tip")]), side, func(to: String) -> void:
			side = to
			_again()))
	_more.add_child(look.rule())
	var how: HFlowContainer = kit.choice(TIMES.map(func(n: int) -> Array: return [n, "×%d" % n]), times, func(to: int) -> void:
		times = to
		memory["times"] = to
		_again())
	_more.add_child(_named(look.say("eye.bring.times"), how))
	if kit.actions.has("arrive") and kit.may("arrive"):
		var b: Button = kit.check(look.say("eye.bring.rides"), rides, look.say("eye.bring.rides.tip"))
		b.set_meta("id", "rides")
		b.pressed.connect(func() -> void:
			rides = not rides
			memory["rides"] = rides
			_again())
		_more.add_child(b)
	if not kit.is_free():
		return                             # the mission says whom they belong to
	_more.add_child(_named(look.say("eye.bring.leads"), kit.choice(_leaders(), _leader(), func(to: String) -> void:
		leads = to
		memory["leads"] = to
		_again())))


func _named(text: String, what: Control) -> Control:
	var made: VBoxContainer = kit.look.column(4)
	made.add_child(kit.look.label(text, 13, kit.look.FAINT))
	made.add_child(what)
	return made


# A side that no player leads can't be handed to one.
func _leaders() -> Array:
	var out := []
	for who in ["player", "ai", "story"]:
		if who != "player" or kit.is_led(side):
			out.append([who, kit.look.say("eye.owner." + who), kit.look.say("eye.owner.%s.tip" % who)])
	return out


func _leader() -> String:
	# Whoever has no soldiers of their own wants to lead what they bring in. Otherwise it is there for the players.
	var who := leads if leads != "" else "player" if kit.has_team() else "story"
	return who if who != "player" or kit.is_led(side) else "ai"


# Something was changed: the tiles, and what is in the hand already.
func _again() -> void:
	var units := _held_units()
	fill(kit.picture)
	_choices()
	if not units.is_empty():
		_take(units)


# --- The tiles ---

func _build() -> void:
	if _built.is_empty():
		return
	_choices()
	search.visible = kit.is_free() or _built[2].size() > 8
	kit.clear(_list)
	_tiles = []
	var look: RefCounted = kit.look
	var all := {}
	for card in _built[2]:
		all[card.unit] = card
	var wanted := search.text.strip_edges()
	if wanted != "":
		var found: Array = all.values().filter(func(c: Dictionary) -> bool: return kit.fits(c.title + " " + c.unit, wanted))
		for one in _sets():
			if kit.fits(one.title, wanted):
				_add_set(one)
		for card in found:
			_add(card)
		if _tiles.is_empty():
			_list.add_child(look.paragraph(look.say("eye.bring.none", {"text": look.plain(wanted, 40)}), 3, 14, look.SOFT))
		return
	# What a mission allows is a short list, which needs neither favourites nor a search.
	var first: Array = _likes().filter(func(u) -> bool: return all.has(u)) if kit.is_free() else []
	for u in _recent if kit.is_free() else []:
		if not u in first and all.has(u):
			first.append(u)
	_group("eye.bring.first", first.map(func(u: String) -> Dictionary: return all[u]))
	_group("eye.bring.men", all.values().filter(func(c: Dictionary) -> bool: return not c.own and not c.vehicle))
	_group("eye.bring.vehicles", all.values().filter(func(c: Dictionary) -> bool: return not c.own and c.vehicle))
	_group("eye.bring.own", all.values().filter(func(c: Dictionary) -> bool: return c.own))
	if not _sets().is_empty():
		_list.add_child(look.gap(6))
		_list.add_child(look.group(look.say("eye.bring.sets")))
		for one in _sets():
			_add_set(one)


func _group(title: String, cards: Array) -> void:
	if cards.is_empty():
		return
	if _list.get_child_count() > 0:
		_list.add_child(kit.look.gap(6))
	_list.add_child(kit.look.group(kit.look.say(title)))
	for card in cards:
		_add(card)


func _add_set(one: Dictionary) -> void:
	var kinds: Array = one.units.map(func(u) -> String: return str(u).get_slice(":", 0))
	_tile(kit.look.plain(one.title, 40), one.units, kinds[0] if not kinds.is_empty() else "", str(one.get("off", "")), "")


func _add(card: Dictionary) -> void:
	_tile(card.title, [card.unit], card.unit, card.off, card.unit)


func _tile(title: String, units: Array, sign_: String, off: String, like: String) -> void:
	var look: RefCounted = kit.look
	var row: HBoxContainer = look.row(2)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(row)
	var made: Button = look.list_row(38.0)
	made.disabled = off != ""
	made.tooltip_text = off if off != "" else look.say("eye.bring.tile.tip")
	made.set_meta("id", "bring." + (like if like != "" else title))
	row.add_child(made)
	var inside: HBoxContainer = look.row(10)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 10
	inside.offset_right = -8
	made.add_child(inside)
	inside.add_child(kit.unit_sign(sign_, look.FAINT if off != "" else kit.side_colour(side), 18, side))
	var words: Label = look.label(title, 15, look.FAINT if off != "" else look.INK, 520)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inside.add_child(words)
	made.pressed.connect(func() -> void:
		var why: String = kit.allowance.check(_one(units)).why if not kit.is_free() else ""
		if why != "":
			hand.note.emit(why)            # grey, but it says why to whoever presses
		elif hand.held.get("a") == "place" and _is_held(units):
			hand.take({})
		else:
			_take(units))
	if like != "" and settings != null and kit.is_free():
		row.add_child(_star(like))
	var price: Control = null
	if not kit.is_free():
		price = look.row(8)
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(price)
	_tiles.append([made, units, price, words, null])


func _star(unit: String) -> Button:
	var on := unit in _likes()
	var made: Button = kit.button("", kit.look.say("eye.bring.like" if not on else "eye.bring.like_not"))
	made.set_meta("id", "like." + unit)
	made.custom_minimum_size.x = kit.look.px(30)
	var star := Star.new()
	star.on = on
	star.colour = kit.look.ACCENT if on else kit.look.FAINT
	star.set_anchors_preset(Control.PRESET_FULL_RECT)
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_child(star)
	made.pressed.connect(func() -> void:
		var now: Array = _likes().duplicate()
		if on:
			now.erase(unit)
		else:
			now.append(unit)
		settings.put("eye_favourites", now)
		fill(kit.picture))
	return made


class Star extends Control:
	var on := false
	var colour := Color.WHITE

	func _draw() -> void:
		var points := PackedVector2Array()
		for i in 11:
			points.append(size * 0.5 + Vector2.UP.rotated(TAU * i / 10.0) * (7.5 if i % 2 == 0 else 3.3))
		if on:
			draw_colored_polygon(points.slice(0, 10), colour)
		draw_polyline(points, colour, 1.2, true)


# --- Into the hand ---

func _take(units: Array) -> void:
	var several := []
	for i in times:
		several.append_array(units)
	var action := {"a": "place", "units": several, "side": side, "owner": _leader()}
	if rides and units.map(func(u: String) -> bool: return kit.is_vehicle(u)).count(true) in [0, units.size()]:
		action["rides"] = true          # the hand makes "arrive" of it, once it is known where
	elif hand.held.has("facing"):
		action["facing"] = hand.held.facing
	hand.take(action)
	if units.size() == 1:
		_recent.erase(units[0])
		_recent.push_front(units[0])
		_recent.resize(mini(_recent.size(), RECENT))
		memory["recent"] = _recent


# What is held, once and not as often as it comes.
func _held_units() -> Array:
	if hand.held.get("a") != "place":
		return []
	for t in _tiles:
		if _is_held(t[1]):
			return t[1]
	return []


func _is_held(units: Array) -> bool:
	var held: Array = hand.held.get("units", [])
	if units.is_empty() or held.size() % units.size() != 0:
		return false
	for i in held.size():
		if held[i] != units[i % units.size()]:
			return false
	return not held.is_empty()


# Enter in the search takes the first one that was found.
func _take_first() -> void:
	for t in _tiles:
		if not t[0].disabled and (kit.is_free() or kit.allowance.check(_one(t[1])).why == ""):
			search.release_focus()
			_take(t[1])
			return


func _mark() -> void:
	var on: bool = hand.held.get("a") == "place"
	for t in _tiles:
		kit.choose_row(t[0], on and _is_held(t[1]))


# Those of which every unit may come here.
func _sets() -> Array:
	return kit.sets() if kit.is_free() else kit.sets().filter(func(one: Dictionary) -> bool: return kit.allowance.may_bring(one.units, side) and not kit.allowance.is_too_many(one.units, side))


func _one(units: Array) -> Dictionary:
	return {"a": "place", "units": units, "side": side}


# With limits: what each costs, how many are left, or how long to wait. Only words change, so nothing goes away under the mouse.
func _show_prices() -> void:
	var look: RefCounted = kit.look
	var still = null if kit.is_free() else kit.allowance.nothing_left(kit.picture.get("sides", {}).keys())
	_none.visible = still != null
	if still != null:
		_none.text = look.say("eye.limit.none") if still.is_empty() else look.say("eye.limit.none.still", {"list": ", ".join(PackedStringArray(still))})
	for t in _tiles:
		if t[2] == null:
			continue
		var bill: Dictionary = kit.allowance.check(_one(t[1]))
		if bill == t[4]:
			continue
		t[4] = bill
		kit.clear(t[2])
		if bill.short != "" or bill.left >= 0:
			var says: Label = look.label(bill.short if bill.short != "" else look.say("eye.limit.uses", {"n": bill.left}), 13, look.WARN if bill.short != "" else look.SOFT)
			says.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t[2].add_child(says)
		if not bill.price.is_empty():
			t[2].add_child(kit.allowance.price_box(bill.price, bill.why != ""))
		t[3].add_theme_color_override("font_color", look.FAINT if bill.why != "" else look.INK)
		t[0].tooltip_text = bill.why if bill.why != "" else "\n".join(PackedStringArray([look.say("eye.bring.tile.tip"), kit.allowance.costs(bill)])).strip_edges()
