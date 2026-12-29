extends RefCounted
## Everything about the roles of a scenario in the window for playing together: the rows, what is said about one beside
## them, the whole page of a role, and the sheet on which the host changes what somebody has. Decides nothing: what is
## pressed goes out through `win.said`. All texts come from the maker of the scenario or from other players, so they only
## go into labels.

const FACE := 48.0
const SHORT := 28                  # so many letters fit into one line beside the roles, also in large text
const PARTS := [["troops", "ACCENT"], ["wins", "GOLD"], ["strong", "GOOD"], ["weak", "WARN"]]

var look: RefCounted
var portrait_script: GDScript
var picture: Callable                # (file) -> Texture2D or null
var win: CanvasLayer                 # together.gd
var chosen := ""                     # the role that is looked at, "" for one's own
var _mine_to_be := {}                # role -> {choice: answer}: picked before the role is taken
var _pictures := {}                  # file -> Texture2D or null, for the scenario `_of`
var _of := ""


func begin(v: Dictionary) -> void:
	if v.get("print", "") != _of:
		_of = v.get("print", "")
		_pictures = {}
		_mine_to_be = {}
		chosen = ""


static func mine(v: Dictionary) -> Dictionary:
	for s in v.seats:
		if s.mine:
			return s
	return {}


static func named(v: Dictionary, seat: String) -> Dictionary:
	for s in v.seats:
		if s.seat == seat:
			return s
	return {}


## The role that is shown beside the list.
func shown(v: Dictionary) -> Dictionary:
	var s := named(v, chosen)
	return s if not s.is_empty() else mine(v)


## Free for the player here, who would leave the role they have.
static func can_have(v: Dictionary, s: Dictionary) -> bool:
	return s.free and not v.running and not s.full


func take(s: Dictionary) -> void:
	var picks: Dictionary = _mine_to_be.get(s.seat, {})
	_mine_to_be.erase(s.seat)
	chosen = ""
	win.said.emit({"m": "sit", "seat": s.seat, "picks": picks})


# --- The list -----------------------------------------------------------------------------------------------

func row(v: Dictionary, s: Dictionary, who: Dictionary) -> Control:
	var made := _frame(66, s.seat == shown(v).get("seat", ""), look.ACCENT if s.mine else Color.TRANSPARENT)
	win._name(made, "role_" + s.seat)
	made.pressed.connect(func() -> void:
		chosen = s.seat
		win._fill_room())
	var line := _inside(made)
	line.add_child(face(s, v, FACE))
	# What one leads tells more than what kind of role it is.
	line.add_child(_two(s.name, 18, look.INK, s.troops if s.troops != "" else s.kind, look.FAINT, 300))
	if s.free:
		line.add_child(_two(look.say("together.free"), 17, look.FAINT, look.say("together.empty." + ("host" if s.get("for_host", false) else s.empty)), look.FAINT))
		if can_have(v, s):
			var get_: Button = look.button(look.say("together.sit_later" if v.get("begun", false) else "together.sit" if v.may_pick else "together.wish"))
			win._name(get_, "sit_" + s.seat)
			get_.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			get_.pressed.connect(func() -> void: take(s))
			line.add_child(get_)
		elif not v.running and not s.get("for_host", false):
			line.add_child(_middle(look.label(look.say("together.full"), 14, look.FAINT)))
	else:
		line.add_child(person(v, s, who))
		_change(line, v, who)
	return made


## Somebody without a role.
func without(v: Dictionary, who: Dictionary) -> Control:
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", look.box(Color(1, 1, 1, 0.03), 16, 8))
	var line: HBoxContainer = look.row(16)
	line.custom_minimum_size.y = look.px(46)
	back.add_child(line)
	line.add_child(person(v, {}, who))
	_change(line, v, who)
	return back


func person(v: Dictionary, s: Dictionary, who: Dictionary) -> Control:
	var facts := PackedStringArray()
	if who.get("me", false):
		facts.append(look.say("together.you"))
	var eye: String = win.eye.of_person(v, who)
	if eye != "":
		facts.append(eye)          # first, because a narrow row cuts off the end
	facts.append(win._state(who))
	for c in s.get("choices", []):
		for a in c.of:
			if a.answer == s.picks.get(c.choice):
				facts.append(a.name)
	if who.get("wish", "") != "":
		facts.append(look.say("together.would_like", {"role": who.wish}))
	elif s.get("kept", false) and v.role == "host":
		facts.append(look.say("together.kept"))
	var colour: Color = {"host": look.ACCENT, "no_box": look.WARN, "refused": look.WARN, "missing": look.WARN}.get(who.get("state", ""), look.GOOD if who.get("ready", false) else look.SOFT)
	return _two(who.get("name", s.get("who", "")), 18, look.INK, "  ·  ".join(facts), colour)


func _change(line: Control, v: Dictionary, who: Dictionary) -> void:
	if v.role != "host" or v.running or who.is_empty() or who.me and v.seats.is_empty():
		return
	var change: Button = look.button(look.say("together.change_role"))
	win._name(change, "change%d" % who.number)
	change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	change.pressed.connect(func() -> void: win.open_person(who.number))
	line.add_child(change)


# --- Beside the list -----------------------------------------------------------------------------------------

# What stands under one of `PARTS`. Whoever only looks from above leads nobody and can't win, so we say what they are there for.
func _part(s: Dictionary, part: String) -> String:
	if s[part] == "" and s.get("above", false) and part in ["troops", "wins"]:
		if part == "wins":
			return look.say("together.above.wins")
		return look.say("together.above.lead") if "units" in s.eye and "control" in s.eye else look.say("together.above.lead.few", {"parts": ", ".join(s.eye.map(func(p): return look.say("together.eye.part." + p)))})
	return s[part]


func brief(box: Control, v: Dictionary, s: Dictionary) -> void:
	var head: HBoxContainer = look.row(18)
	head.add_child(face(s, v, 84))
	head.add_child(_two(s.name, 23, look.INK, _kind_and_side(s), look.ACCENT))
	box.add_child(head)
	if not s.about.is_empty():
		box.add_child(look.gap(12))
		box.add_child(look.paragraph(s.about[0], 3, 15, look.SOFT))
	# What it is about at a glance: with whom, to what end, and what to do and to avoid.
	for p in PARTS:
		if _part(s, p[0]) != "":
			box.add_child(look.gap(9))
			box.add_child(look.heading(look.say("together.role." + p[0]), look.get(p[1])))
			box.add_child(look.gap(1))
			box.add_child(look.paragraph(_part(s, p[0]), 3 if s.get("above", false) else 2, 15, look.INK))
	_choices(box, v, s, 1)
	box.add_child(look.gap(14))
	var read: Button = look.button(look.say("together.read_role"))
	win._name(read, "read_role")
	read.pressed.connect(func() -> void: win.open_role(s.seat))
	box.add_child(read)
	if not s.free and not s.mine and v.role == "guest" and not v.running:
		box.add_child(look.gap(8))
		_take_button(box, s, "together.wish")


func _take_button(box: Control, s: Dictionary, key: String, main := false) -> void:
	var made: Button = look.button(look.say(key), main)
	win._name(made, "take_role")
	made.pressed.connect(func() -> void: take(s))
	box.add_child(made)


## Lines that belong above everything else: what the host did to one's own pick, or that the host does it all.
func told(box: Control, v: Dictionary) -> void:
	var host := ""
	for p in v.people:
		if p.state == "host":
			host = p.name
	var text := ""
	if v.given.size() == 2 and v.given[1] != "":
		text = look.say("together.given", {"host": host, "role": v.given[1], "wished": v.given[0]})
	elif v.get("moved", "") != "":
		text = look.say("together.moved", {"host": host, "role": v.moved})
	elif v.role == "guest" and v.by_host:
		text = look.say("together.host_gives", {"host": host})
	elif v.role == "guest" and not v.may_pick and not v.running:
		text = look.say("together.host_gave", {"host": host})
	elif v.role == "guest" and not v.running and mine(v).is_empty():
		var free: Array = v.seats.filter(func(s): return can_have(v, s))
		if free.size() == 1 and free[0].get("above", false):
			text = look.say("together.above.free", {"role": look.plain(free[0].name, 40)})
	elif v.role == "host" and not v.running and mine(v).is_empty():
		var offered: Array = v.seats.filter(func(s): return s.free and s.get("for_host", false) and s.get("above", false))
		if not offered.is_empty():
			text = look.say("together.above.offered", {"role": look.plain(offered[0].name, 40)})
	if text == "":
		return
	var back: PanelContainer = look.told()
	back.add_child(look.paragraph(text, 4, 15, look.INK))
	box.add_child(back)
	box.add_child(look.gap(16))


## How difficult it will be. The host picks, the others read it.
func level(box: Control, v: Dictionary) -> void:
	box.add_child(look.gap(18))
	box.add_child(look.heading(look.say("level.title"), look.FAINT))
	box.add_child(look.gap(6))
	if v.role == "host" and not v.running and v.get("saved", {}).is_empty():
		var made: HFlowContainer = look.levels(v.levels, v.level, func(to: String) -> void: win.said.emit({"m": "level", "level": to}))
		for b in made.get_children():
			win._name(b, "level_" + b.get_meta("level"))
		box.add_child(made)
	else:
		box.add_child(look.label(look.say("level." + v.level), 17, look.INK))
	box.add_child(look.gap(4))
	box.add_child(look.paragraph(look.level_help(v.level, v.get("levels_say")), 3, 14, look.SOFT))


## The lobby goes on from a save. The host may still begin from the start.
func saved(box: Control, v: Dictionary) -> void:
	box.add_child(look.heading(look.say("together.saved"), look.ACCENT))
	box.add_child(look.gap(4))
	box.add_child(look.paragraph(look.say("together.saved_help", {"time": look.clock(v.saved.time)}), 5, 15, look.INK))
	if v.role == "host" and not v.running:
		box.add_child(look.gap(8))
		var made: Button = look.button(look.say("together.saved_not"))
		win._name(made, "from_start")
		made.pressed.connect(func() -> void: win.said.emit({"m": "from_start"}))
		box.add_child(made)
	box.add_child(look.gap(18))


func who_picks(box: Control, v: Dictionary) -> void:
	box.add_child(look.gap(18))
	box.add_child(look.heading(look.say("together.who_picks"), look.FAINT))
	box.add_child(look.gap(6))
	for by_host in [false, true]:
		var made := _answer(look.say("together.picks.host" if by_host else "together.picks.all"), look.say("together.picks.host_help" if by_host else "together.picks.all_help"), v.by_host == by_host, 1)
		win._name(made, "picks_host" if by_host else "picks_all")
		made.pressed.connect(func() -> void: win.said.emit({"m": "who_picks", "by_host": by_host}))
		box.add_child(made)
		box.add_child(look.gap(6))
	if not v.get("played", false):
		turn(box, v)


## The button that turns the roles for another round. After a match it stands on top, before that with the other choices.
func turn(box: Control, v: Dictionary) -> void:
	if v.get("turns", "") == "":
		return
	var made: Button = look.button(look.say("together.turn." + v.turns))
	win._name(made, "turn")
	made.pressed.connect(func() -> void: win.said.emit({"m": "cast", "do": "turn"}))
	box.add_child(made)
	box.add_child(look.gap(4))
	box.add_child(look.paragraph(look.say("together.turn.%s_help" % v.turns), 2, 13, look.SOFT))
	if v.get("played", false):
		box.add_child(look.gap(16))


# What can be picked inside of a role. `beside`: how many answers go into one line.
func _choices(box: Control, v: Dictionary, s: Dictionary, beside: int, give := -1) -> void:
	for c in s.choices:
		box.add_child(look.gap(14))
		box.add_child(look.heading(c.name, look.FAINT))
		box.add_child(look.gap(6))
		var grid := GridContainer.new()
		grid.columns = beside
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 6)
		box.add_child(grid)
		var now: String = _mine_to_be.get(s.seat, {}).get(c.choice, s.picks.get(c.choice, "")) if s.free else s.picks.get(c.choice, "")
		var long: bool = beside > 1 or c.of.any(func(a: Dictionary) -> bool: return a.about.length() > SHORT)
		for a in c.of:
			var made := _answer(a.name, a.about, a.answer == now, 2 if long else 1)
			win._name(made, "pick_%s_%s_%s" % [s.seat, c.choice, a.answer])
			made.disabled = v.running or not s.mine and not s.free and give < 0
			made.pressed.connect(func() -> void: _pick(s, c.choice, a.answer, give))
			grid.add_child(made)


func _pick(s: Dictionary, choice: String, answer: String, give: int) -> void:
	if give >= 0:
		win.said.emit({"m": "cast", "do": "pick", "number": give, "choice": choice, "answer": answer})
	elif s.mine:
		win.said.emit({"m": "sit", "seat": s.seat, "picks": s.picks.merged({choice: answer}, true)})
	else:
		_mine_to_be[s.seat] = _mine_to_be.get(s.seat, {}).merged({choice: answer}, true)
		win.fill()


## What decides how a part looks that shows a role, besides the view.
func state() -> Array:
	return [chosen, _mine_to_be]


# --- A role in full -------------------------------------------------------------------------------------------

func page_left(box: Control, v: Dictionary, s: Dictionary) -> void:
	box.add_child(face(s, v, 280))
	if v.seats.size() < 2:
		return
	box.add_child(look.gap(18))
	box.add_child(look.heading(look.say("together.other_roles"), look.FAINT))
	box.add_child(look.gap(6))
	for o in v.seats:
		if o.seat != s.seat:
			var made := _frame(48, false, Color.TRANSPARENT)
			win._name(made, "other_" + o.seat)
			made.pressed.connect(func() -> void: win.open_role(o.seat))
			var line := _inside(made, 8)
			line.add_child(face(o, v, 36))
			line.add_child(_two(o.name, 15, look.INK, "", look.FAINT))
			box.add_child(made)


func page(box: Control, v: Dictionary, s: Dictionary) -> void:
	var kind: Label = look.label(_kind_and_side(s), 17, look.ACCENT, 520)
	kind.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(kind)
	for a in s.about:
		box.add_child(look.gap(12))
		box.add_child(look.paragraph(a, 12, 17, look.SOFT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 20)
	box.add_child(look.gap(22))
	box.add_child(grid)
	for p in PARTS:
		if _part(s, p[0]) != "":
			var part: VBoxContainer = look.column(5)
			part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			part.add_child(look.heading(look.say("together.role." + p[0]), look.get(p[1])))
			part.add_child(look.paragraph(_part(s, p[0]), 6, 17, look.INK))
			grid.add_child(part)
	_choices(box, v, s, 3)


func page_foot(box: Control, v: Dictionary, s: Dictionary) -> void:
	if s.mine:
		box.add_child(_middle(look.label(look.say("together.is_yours"), 16, look.ACCENT)))
	elif can_have(v, s):
		_take_button(box, s, "together.take_later" if v.get("begun", false) else "together.take_role" if v.may_pick else "together.wish", true)
	elif s.free:
		box.add_child(_middle(look.label(look.say("together.full"), 16, look.FAINT)))
	else:
		box.add_child(_middle(look.label(look.say("together.has_it", {"name": s.who}), 16, look.SOFT)))


# --- The host changes something ----------------------------------------------------------------------------------

func change(box: Control, v: Dictionary, who: Dictionary, sure: bool) -> void:
	box.add_child(look.label(who.name, 26, look.INK, 660))
	var s := named(v, who.seat)
	if who.wish != "":
		box.add_child(look.label(look.say("together.would_like", {"role": who.wish}), 15, look.ACCENT))
	box.add_child(look.gap(16))
	var both: HBoxContainer = look.row(36)
	box.add_child(both)
	var can: bool = who.state != "no_box" and not v.seats.is_empty()
	if can:
		var left: VBoxContainer = look.column(4)
		left.custom_minimum_size.x = 430
		both.add_child(left)
		left.add_child(look.heading(look.say("together.give"), look.FAINT))
		left.add_child(look.gap(4))
		for o in v.seats:
			_give_row(left, v, o, who)
		var none := _frame(46, who.seat == "", look.ACCENT if who.seat == "" else Color.TRANSPARENT)
		win._name(none, "give_none")
		none.pressed.connect(func() -> void: win.said.emit({"m": "cast", "do": "give", "number": who.number, "seat": ""}))
		_inside(none, 10).add_child(_two(look.say("together.no_role"), 15, look.INK, "", look.FAINT))
		left.add_child(none)
	var right: VBoxContainer = look.column(0)
	right.custom_minimum_size.x = 380
	both.add_child(right)
	if can and not s.is_empty():
		_choices(right, v, s, 1, who.number)
	if can and not who.me:
		right.add_child(look.gap(14))
		var keep: Button = win._switch("together.keep", s.get("kept", false), func(on: bool) -> void: win.said.emit({"m": "cast", "do": "keep", "number": who.number, "on": on}))
		keep.tooltip_text = look.say("together.keep_help")
		right.add_child(keep)
		right.add_child(look.gap(4))
		right.add_child(look.paragraph(look.say("together.keep_help"), 3, 13, look.FAINT))
	if can and v.eye.get("others_too", false) and not v.eye.get("wants", []).is_empty():
		for w in v.eye.who:
			if w.number == who.number:
				right.add_child(look.gap(16))
				var eye: Button = look.button(look.say("together.above.take" if w.named else "together.above.give"))
				win._name(eye, "eye_of_%d" % who.number)
				eye.pressed.connect(func() -> void: win.said.emit({"m": "eye_who", "number": who.number, "on": not w.named}))
				right.add_child(eye)
	if not can:
		right.add_child(look.paragraph(look.say("together.no_role_for"), 4, 15, look.SOFT))
	if v.can_remove and not who.me:
		right.add_child(look.gap(16))
		var away: Button = look.button(look.say("together.remove_sure" if sure else "together.remove_long"))
		win._name(away, "remove%d" % who.number)
		away.add_theme_color_override("font_color", look.THEIRS)
		away.pressed.connect(func() -> void: win._remove(who.number))
		right.add_child(away)
		right.add_child(look.gap(4))
		right.add_child(look.paragraph(look.say("together.remove_help"), 3, 13, look.FAINT))


func _give_row(into: Control, v: Dictionary, o: Dictionary, who: Dictionary) -> void:
	var has: bool = o.seat == who.seat
	var made := _frame(46, has, look.ACCENT if has else Color.TRANSPARENT)
	win._name(made, "give_" + o.seat)
	var full: bool = o.free and o.full and who.seat == ""
	made.disabled = full
	made.pressed.connect(func() -> void: win.said.emit({"m": "cast", "do": "give", "number": who.number, "seat": o.seat}))
	var line := _inside(made, 10)
	line.add_child(face(o, v, 34))
	line.add_child(_two(o.name, 15, look.INK, "", look.FAINT))
	var what: Label = look.label(look.say("together.has_now") if has else look.say("together.full") if full else look.say("together.free") if o.free \
		else look.say("together.swap" if who.seat != "" else "together.take_from", {"name": o.who}), 13, look.GOOD if o.free and not full else look.FAINT)
	what.custom_minimum_size.x = 130
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_middle(what))
	into.add_child(made)


# --- Pieces ---------------------------------------------------------------------------------------------------------

## The maker's picture, the face of a person, or the sign of what the role leads.
func face(s: Dictionary, v: Dictionary, side: float) -> Control:
	# Whoever only looks from above has no side: nobody's enemy, and for them the first side has the friendly colour.
	var sides := []
	for one in v.seats:
		if not one.side in sides and not one.get("above", false):
			sides.append(one.side)
	var ours: String = mine(v).get("side", "")
	if not ours in sides and not sides.is_empty():
		ours = sides[0]
	var tone: Color = look.SOFT if s.get("above", false) else look.side_colour(s.side, ours, sides)
	var seen: Texture2D = _picture(s.picture)
	var made: Control
	if seen != null or s.face:
		made = portrait_script.new()
		made.look = look
		made.person = {"picture": seen, "colour": tone, "called": s.name}
	else:
		made = Sign.new()
		made.unit = s.unit
		made.tone = tone
	made.custom_minimum_size = Vector2(side, side)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func _picture(file: String) -> Texture2D:
	if file == "" or not picture.is_valid():
		return null
	if not _pictures.has(file):
		_pictures[file] = picture.call(file)
	return _pictures[file]


func _kind_and_side(s: Dictionary) -> String:
	return "  ·  ".join([s.kind, s.side_name].filter(func(t): return t != ""))


func _two(first: String, big: int, colour: Color, second: String, colour2: Color, wide := 0.0) -> Control:
	var made: VBoxContainer = look.column(1)
	made.alignment = BoxContainer.ALIGNMENT_CENTER
	made.custom_minimum_size.x = wide
	if wide == 0.0:
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for w in [[first, big, colour, 560], [second, 13, colour2, 480]]:
		if w[0] != "":
			var l: Label = look.label(w[0].replace("\n", " "), w[1], w[2], w[3])
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			made.add_child(l)
	return made


func _middle(what: Control) -> Control:
	what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return what


func _frame(high: float, on: bool, edge: Color) -> Button:
	var made: Button = look.list_row(high)
	look.choose_row(made, on, edge)
	return made


func _inside(made: Button, edge := 16.0) -> HBoxContainer:
	var line: HBoxContainer = look.row(16)
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.offset_left = edge
	line.offset_right = -edge
	made.add_child(line)
	return line


# One answer of several, with a frame around the one that counts.
func _answer(title: String, about: String, on: bool, lines: int) -> Button:
	var made := _frame(58 if lines == 1 else 82, on, Color.TRANSPARENT)
	for x in ["normal", "hover", "pressed", "disabled"]:
		var b: StyleBoxFlat = made.get_theme_stylebox(x)
		b.bg_color = Color(look.ACCENT, 0.1) if on else b.bg_color
		b.set_border_width_all(1)
		b.border_color = look.ACCENT if on else look.LINE
	var line := _inside(made)
	var both: VBoxContainer = look.column(1)
	both.alignment = BoxContainer.ALIGNMENT_CENTER
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(both)
	var first: Label = look.label(title.replace("\n", " "), 16, look.INK, 560)
	first.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	both.add_child(first)
	if about != "":
		both.add_child(look.paragraph(about, lines, 13, look.SOFT))
	return made


# A frame as on a military map, with a sign for the first unit of the role.
class Sign extends Control:
	var unit := ""
	var tone := Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.075, 0.09, 0.105).lerp(tone, 0.12))
		var w := size.x * 0.68
		var h := w * 0.62
		var at := (size - Vector2(w, h)) * 0.5
		var pen := maxf(1.6, size.x / 34.0)
		var a := at
		var b := at + Vector2(w, 0)
		var c := at + Vector2(w, h)
		var d := at + Vector2(0, h)
		var m := size * 0.5
		draw_rect(Rect2(at, Vector2(w, h)), tone, false, pen, true)
		if unit in ["rifles", "mg", "snipers", "apc", "ifv"]:
			draw_line(a, c, tone, pen, true)
			draw_line(b, d, tone, pen, true)
		if unit in ["tank", "apc", "ifv"]:
			var round_ := PackedVector2Array()
			for i in 33:
				round_.append(m + Vector2(cos(i * TAU / 32) * w * 0.32, sin(i * TAU / 32) * h * 0.27))
			draw_polyline(round_, tone, pen, true)
		match unit:
			"recon":
				draw_line(d, b, tone, pen, true)
			"at":
				draw_polyline([d, m + Vector2(0, -h * 0.5), c], tone, pen, true)
			"medic":
				draw_line(m - Vector2(w * 0.5, 0), m + Vector2(w * 0.5, 0), tone, pen, true)
				draw_line(m - Vector2(0, h * 0.5), m + Vector2(0, h * 0.5), tone, pen, true)
			"mortar":
				draw_arc(m + Vector2(0, h * 0.2), h * 0.12, 0, TAU, 20, tone, pen, true)
				draw_line(m + Vector2(0, h * 0.08), m - Vector2(0, h * 0.3), tone, pen, true)
			"engineers":
				draw_polyline([m + Vector2(-w * 0.24, h * 0.18), m + Vector2(-w * 0.24, -h * 0.18), m + Vector2(w * 0.24, -h * 0.18), m + Vector2(w * 0.24, h * 0.18)], tone, pen, true)
				draw_line(m - Vector2(0, h * 0.18), m + Vector2(0, h * 0.18), tone, pen, true)
			"truck":
				for x in [-0.2, 0.2]:
					draw_arc(m + Vector2(w * x, h * 0.1), h * 0.14, 0, TAU, 20, tone, pen, true)
			"artillery":
				draw_circle(m, h * 0.15, tone, true, -1, true)
			"air_defence":
				draw_arc(m + Vector2(0, h * 0.5), h * 0.6, PI * 1.18, PI * 1.82, 20, tone, pen, true)
			"gunship", "helicopter":
				for way in [-1.0, 1.0]:
					draw_polyline([m, m + Vector2(way * w * 0.28, -h * 0.18), m + Vector2(way * w * 0.28, h * 0.18), m], tone, pen, true)
			"":
				draw_circle(m - Vector2(0, h * 0.14), h * 0.13, tone, true, -1, true)
				draw_arc(m + Vector2(0, h * 0.32), h * 0.24, PI, TAU, 16, tone, pen, true)
