extends VBoxContainer
## Who is in the battle: every group in a list, by side, with what it does. A click chooses it, a second one leads the camera there.

signal said(message: Dictionary)
signal wants_commander(side: String)      # the sheet for the AI commander

const AIMS := ["goals", "enemies", "here"]
const MOST := 80                       # rows. The search finds the rest

var kit: RefCounted
var hand: RefCounted
var search: LineEdit

var _list: VBoxContainer
var _order := []                       # the names in the order of the rows, to see when it changes
var _rows := {}                        # name -> {button, title, under, sign, was}
var _more: Label
var _led := []                         # what the rows about the AI were made from


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var look: RefCounted = kit.look
	search = kit.search(look.say("eye.here.search"), func(_t: String) -> void: fill(kit.picture))
	add_child(search)
	var scroll: ScrollContainer = look.scroll()
	add_child(scroll)
	_list = look.column(3)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_more = look.paragraph("", 2, 13, look.FAINT)
	add_child(_more)


func fill(picture: Dictionary) -> void:
	var all: Dictionary = picture.get("groups", {})
	var sides: Array = picture.get("sides", {}).keys()
	var own: String = kit.own_side()
	sides.sort_custom(func(a: String, b: String) -> bool: return a == own and b != own)
	var order := []
	var left_out := 0
	for side in sides:
		var names: Array = kit.groups_of(side).filter(func(n: String) -> bool: return _says(all[n], n))
		if names.is_empty():
			continue
		order.append("side:" + side)
		for n in names:
			if order.size() < MOST:
				order.append(n)
			else:
				left_out += 1
	var led: Array = [sides.map(func(s: String) -> Array: return [picture.sides[s].get("ai", false), picture.sides[s].get("aim", "")]), kit.why_not("control"), _command(), kit.may("side_ai")]
	if order != _order or led != _led:
		_order = order
		_led = led
		_build(all)
	for n in _rows:
		_refresh(n, all[n])
	_more.visible = left_out > 0 or order.is_empty()
	_more.text = kit.look.say("eye.here.more", {"count": left_out}) if left_out > 0 else kit.look.say("eye.here.none" if search.text == "" else "eye.here.not_found")


func _says(g: Dictionary, n: String) -> bool:
	if search.text.strip_edges() == "":
		return true
	return kit.fits("%s %s %s %s %s %s" % [kit.led_by(g), kit.group_name(n), kit.kind_name(kit.kind_of(g.get("units"))), kit.side_name(str(g.get("side", ""))), kit.order_name(g.get("order")), kit.look.say("eye.owner." + str(g.get("owner", "story")))], search.text)


func _build(all: Dictionary) -> void:
	var look: RefCounted = kit.look
	kit.clear(_list)
	_rows = {}
	for n in _order:
		if n.begins_with("side:"):
			if _list.get_child_count() > 0:
				_list.add_child(look.gap(8))
			_list.add_child(look.heading(kit.side_name(n.trim_prefix("side:")), kit.side_colour(n.trim_prefix("side:"))))
			if kit.why_not("control") == "" and kit.may("side_ai"):
				_list.add_child(_led_by(n.trim_prefix("side:")))
			continue
		var made: Button = look.list_row(46.0)
		made.set_meta("id", "here." + n)
		made.tooltip_text = look.say("eye.here.tip")
		var inside: HBoxContainer = look.row(10)
		inside.set_anchors_preset(Control.PRESET_FULL_RECT)
		inside.offset_left = 10
		inside.offset_right = -8
		made.add_child(inside)
		inside.add_child(kit.unit_sign(kit.kind_of(all[n].get("units")), kit.side_colour(str(all[n].get("side", ""))), 18, str(all[n].get("side", ""))))
		var both: VBoxContainer = look.column(0)
		both.alignment = BoxContainer.ALIGNMENT_CENTER
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inside.add_child(both)
		var title: Label = look.label(kit.group_name(n), 14, look.INK, 560)
		var under: Label = look.label("", 12, look.SOFT, 460)
		for l in [title, under]:
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			both.add_child(l)
		made.pressed.connect(_pressed.bind(n))
		_list.add_child(made)
		_rows[n] = {"button": made, "title": title, "under": under, "was": []}


# A whole side in the hands of the game's AI, and what it goes for.
func _led_by(side: String) -> Control:
	var look: RefCounted = kit.look
	var made: VBoxContainer = look.column(4)
	var now: Dictionary = kit.picture.get("sides", {}).get(side, {})
	var on: bool = now.get("ai", false)
	var b: Button = kit.check(look.say("eye.side_ai"), on, look.say("eye.side_ai.tip"))
	b.set_meta("id", "ai." + side)
	b.pressed.connect(func() -> void: hand.act({"a": "side_ai", "side": side, "on": not on}))
	made.add_child(b)
	if on:
		made.add_child(kit.choice(AIMS.map(func(a: String) -> Array: return [a, look.say("eye.aim." + a), look.say("eye.aim.%s.tip" % a)]), str(now.get("aim", "goals")), func(to: String) -> void:
			hand.act({"a": "side_ai", "side": side, "on": true, "aim": to})))
	var command := _command()
	if not command.is_empty():
		var led: bool = command[0] and (command[1] == "master" or side in command[2])
		var c: Button = kit.button(look.say("eye.commander.row." + (("silent" if command[4] else "here" if command[3] else "waiting") if led else "off")), look.say("eye.commander.row.tip"), led)
		c.set_meta("id", "commander." + side)
		c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		c.pressed.connect(func() -> void: wants_commander.emit(side))
		made.add_child(c)
	return made


# What the rows say about an AI program that commands. [] where there is no such part.
func _command() -> Array:
	var now: Dictionary = kit.picture.get("commander", {})
	return [] if now.is_empty() else [now.on, now.role, now.sides, now.heard, now.silent]


func _refresh(n: String, g: Dictionary) -> void:
	var row: Dictionary = _rows[n]
	var is_chosen: bool = n in hand.chosen
	var now := [kit.group_name(n), " · ".join([kit.strength(g), kit.led_by(g), kit.doing(g)].filter(func(t: String) -> bool: return t != "")), is_chosen]
	if now == row.was:
		return
	row.was = now
	row.title.text = now[0]
	row.under.text = now[1]
	kit.look.choose_row(row.button, is_chosen)


func _pressed(n: String) -> void:
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL):
		if n in hand.chosen:
			hand.choose(hand.chosen.filter(func(m: String) -> bool: return m != n))
		else:
			hand.choose([n], true)
	elif hand.chosen == [n]:
		said.emit({"m": "go", "who": [n]})
	else:
		hand.choose([n])
