extends CanvasLayer
## The window for playing together: the lobbies there are, choosing what to play in one of your own, and the lobby itself.
## It decides nothing. What the player does goes out through `said`, and `lobbies`, `room` and `out` say what to show:
## docs/messages.md, "Playing together". Everything others wrote comes in cut and cleaned, and only ever goes into labels.

signal said(message: Dictionary)

const SIDE_WIDE := 470.0
const LINES := 8
const KINDS := ["all", "together", "versus"]
const SORTS := ["people", "title", "short"]
const SURE := 5.0                    # seconds for the second press
const MOST_WORDS := 120              # the game cuts a line there

var look: RefCounted
var tips: RefCounted                 # about our mod manager
var entries := []                    # what can be played, as on the Scenarios page
var blocked := ""                    # why there is no playing together at all

var _all: VBoxContainer
var _where := ""                     # list, pick, room
var _parts := {}                     # name -> [the box, what it shows now]
var _list := []
var _chosen := 0                     # a lobby's number for Steam, never shown
var _searching := false
var _find := ""
var _only := {"room": false, "no_password": false, "have": false}
var _side_kind := 0                 # in KINDS
var _sort := 0                      # in SORTS
var _removing := -1                 # the number of the person whose removal waits for a second press
var _picked := -1
var _kind := "everyone"
var _changing := false               # picking another scenario for a lobby that is open
var _view := {}
var _opening := false
var _note: Label
var _write: LineEdit


func _ready() -> void:
	layer = 51
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.02, 0.025, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_all = look.column()
	_all.set_anchors_preset(Control.PRESET_FULL_RECT)
	_all.offset_left = look.EDGE
	_all.offset_right = -look.EDGE
	_all.offset_top = 56
	_all.offset_bottom = -34
	add_child(_all)
	if _where == "":
		show_list()


# --- What comes in ------------------------------------------------------------------------------------

## `list`: [{"lobby", "title", "host", "people", "seats", "about", "minutes", "versus", "state", "same_game", "locked", "removed", "box", "have", "needs"}]
func lobbies(list: Array) -> void:
	_list = list
	_searching = false
	if _where == "list":
		_fill_list()


func room(view: Dictionary) -> void:
	_view = view
	_opening = false
	if _where != "room" and not _changing:
		_show_room()
	if _where == "room":
		_fill_room()


## Not in a lobby any more, or not in one after all. `why` may be "".
func out(why: String) -> void:
	var was_opening := _opening
	_view = {}
	_changing = false
	_opening = false
	if _where == "room" or not was_opening:
		show_list()
	note(why)


func note(text: String) -> void:
	if _note != null:
		_note.text = look.plain(text)


# --- The list -------------------------------------------------------------------------------------------

func show_list() -> void:
	var foot := _begin("list", "together.title")
	var tools: HBoxContainer = look.row(14)
	_all.add_child(tools)
	var find := _field(look.say("together.find"), 60)
	find.custom_minimum_size.x = 340
	find.text = _find
	find.text_changed.connect(func(t: String) -> void:
		_find = t
		_fill_list())
	tools.add_child(find)
	var again: Button = look.button(look.say("together.refresh"))
	again.pressed.connect(_search)
	tools.add_child(again)
	var count: Label = look.label("", 14, look.FAINT)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tools.add_child(count)
	_parts["count"] = [count, null]
	_all.add_child(look.gap(10))
	var sieve := HFlowContainer.new()
	sieve.add_theme_constant_override("h_separation", 10)
	sieve.add_theme_constant_override("v_separation", 8)
	_all.add_child(sieve)
	for key in _only:
		sieve.add_child(_switch("together.only." + key, _only[key], func(on: bool) -> void:
			_only[key] = on
			_fill_list()))
	sieve.add_child(_turn("together.kind.", KINDS, _side_kind, func(at: int) -> void:
		_side_kind = at
		_fill_list()))
	sieve.add_child(_turn("together.sort.", SORTS, _sort, func(at: int) -> void:
		_sort = at
		_fill_list()))
	_all.add_child(look.gap(16))
	var middle := _middle()
	_box("rows", _scroll(middle))
	_box("lobby", _side(middle))
	_foot_button(foot, "page.back", func() -> void: said.emit({"m": "together_closed"}))
	_note_in(foot)
	var own := _foot_button(foot, "together.open", _show_pick)
	own.disabled = blocked != ""
	note(blocked)
	_fill_list()
	(own if not own.disabled else again).grab_focus.call_deferred()
	_search()


func _search() -> void:
	if blocked == "":
		_searching = true
		_fill_list()
		said.emit({"m": "find"})


func _shown() -> Array:
	var words := _find.to_lower().split(" ", false)
	var out := _list.filter(func(l):
		var text: String = (l.title + " " + l.host + " " + l.about).to_lower()
		return Array(words).all(func(w): return w in text) \
			and (not _only.room or (l.state == "open" and l.people < l.seats)) and (not _only.no_password or not l.locked) and (not _only.have or l.have) \
			and (_side_kind == 0 or l.versus == (KINDS[_side_kind] == "versus")))
	# Those that can't be joined come last, whatever the order. Equal ones stay in Steam's order.
	var place := {}
	for i in out.size():
		place[out[i].lobby] = i
	var worth := func(l) -> Array:
		var by = [-l.people, l.title.to_lower(), l.minutes if l.minutes > 0 else 1000][_sort]
		return [int(not l.same_game or not l.box or l.removed), by, place[l.lobby]]
	out.sort_custom(func(a, b): return worth.call(a) < worth.call(b))
	return out


func _fill_list() -> void:
	var rows := _shown()
	_parts.count[0].text = "" if _list.is_empty() else look.say("together.shown", {"shown": rows.size(), "all": _list.size()})
	if not rows.any(func(l): return l.lobby == _chosen):
		_chosen = rows[0].lobby if not rows.is_empty() else 0
	_put("rows", [rows, _searching and _list.is_empty(), _chosen], func(box: Control) -> void:
		if rows.is_empty():
			box.add_child(look.label(look.say("together.searching" if _searching else "together.none"), 19, look.INK, 560))
			box.add_child(look.gap(6))
			if not _searching:
				box.add_child(look.paragraph(look.say("together.none_help" if _list.is_empty() else "together.none_fits"), 4, 15, look.SOFT))
				if _list.is_empty() and blocked == "":
					box.add_child(look.gap(18))
					box.add_child(tips.line("lobbies"))
		for l in rows:
			var facts := PackedStringArray([look.say("together.by", {"host": l.host}), look.say("together.count", {"people": l.people, "seats": maxi(l.seats, l.people)}), look.say("together.state." + l.state)])
			if l.minutes > 0:
				facts.insert(2, look.say("page.minutes", {"count": l.minutes}))
			var made := _row(l.title, "   ·   ".join(facts), look.WARN if not l.same_game else look.FAINT, "locked" if l.locked else "")
			_name(made, "row%d" % l.lobby)
			if l.lobby == _chosen:
				made.add_theme_stylebox_override("normal", look.box(Color(1, 1, 1, 0.07)))
			made.focus_entered.connect(func() -> void: _choose(l.lobby))
			made.pressed.connect(func() -> void: _choose(l.lobby))
			box.add_child(made))
	var now := {}
	for l in rows:
		if l.lobby == _chosen:
			now = l
	_put("lobby", now, func(box: Control) -> void: _lobby(box, now))


func _choose(lobby: int) -> void:
	if lobby != _chosen:
		_chosen = lobby
		_fill_list()


func _lobby(box: Control, l: Dictionary) -> void:
	if l.is_empty():
		box.add_child(look.paragraph(look.say("together.what"), 8, 16, look.SOFT))
		return
	box.add_child(look.paragraph(l.title, 2, 28, look.INK, 660))
	box.add_child(look.label(look.say("together.by", {"host": l.host}), 15, look.GOLD, 520))
	if l.about != "":
		box.add_child(look.gap(10))
		box.add_child(look.paragraph(l.about, 5, 15, look.SOFT))
	box.add_child(look.gap(12))
	box.add_child(look.label(look.say("together.versus" if l.versus else "together.side_by_side"), 15, look.INK))
	box.add_child(look.label(look.say("together.count", {"people": l.people, "seats": maxi(l.seats, l.people)}), 15, look.INK))
	box.add_child(look.gap(12))
	for key in [["same_game", false, "together.advice.game_version"], ["box", false, "together.advice.box_rules"], ["locked", true, "together.locked"], ["removed", true, "together.removed"]]:
		if l[key[0]] == key[1]:
			box.add_child(look.paragraph(look.say(key[2]), 3, 14, look.WARN if key[0] != "locked" else look.SOFT))
			box.add_child(look.gap(6))
	if l.state != "open":
		box.add_child(look.paragraph(look.say("together.runs"), 3, 14, look.SOFT))
	box.add_child(look.paragraph(look.say("together.have" if l.have else "together.asks_first"), 3, 14, look.FAINT))
	var needs: Array = l.get("needs", [])
	if not needs.is_empty():
		box.add_child(look.gap(6))
		box.add_child(look.paragraph(look.say("together.needs", {"mods": ", ".join(needs.map(func(n): return n.id))}), 4, 14, look.SOFT))
	box.add_child(look.gap(16))
	var go: Button = look.button(look.say("together.join"), true)
	_name(go, "join")
	go.pressed.connect(_join)
	box.add_child(go)


func _join() -> void:
	if _chosen != 0 and not _opening:
		_opening = true
		note(look.say("together.joining"))
		said.emit({"m": "join", "lobby": _chosen})


# --- What to play ----------------------------------------------------------------------------------------

func _show_pick() -> void:
	var foot := _begin("pick", "together.pick")
	var middle := _middle()
	_box("rows", _scroll(middle))
	_box("scenario", _side(middle))
	_foot_button(foot, "page.back", _unpick)
	_note_in(foot)
	if not _changing:
		foot.add_child(_switch("together.only_invited", _kind == "invited", func(on: bool) -> void: _kind = "invited" if on else "everyone"))
	_foot_button(foot, "together.take" if _changing else "together.open_now", _open, true)
	var can := entries.filter(func(e): return (e.get("problems", []) as Array).is_empty())
	_picked = clampi(_picked, 0, can.size() - 1)
	_put("rows", can.size(), func(box: Control) -> void:
		if can.is_empty():
			box.add_child(look.paragraph(look.say("together.nothing_to_play"), 4, 16, look.SOFT))
		for i in can.size():
			var made := _row(can[i].title, can[i].get("group", ""), look.FAINT)
			_name(made, "row%d" % i)
			made.focus_entered.connect(func() -> void: _pick(can, i))
			made.pressed.connect(func() -> void: _pick(can, i))
			box.add_child(made))
	_pick(can, _picked)
	if _picked >= 0:
		_parts.rows[0].get_child(_picked).grab_focus.call_deferred()


func _pick(can: Array, i: int) -> void:
	_picked = i
	_put("scenario", i, func(box: Control) -> void:
		if i < 0:
			return
		box.add_child(look.paragraph(can[i].title, 2, 28, look.INK, 660))
		box.add_child(look.gap(6))
		box.add_child(look.paragraph(can[i].get("about", ""), 8, 16, look.SOFT))
		box.add_child(look.gap(14))
		box.add_child(look.paragraph(look.say("together.others_get_it"), 4, 14, look.FAINT)))


func _unpick() -> void:
	if _changing:
		_changing = false
		_show_room()
		_fill_room()
	else:
		show_list()


func _open() -> void:
	var can := entries.filter(func(e): return (e.get("problems", []) as Array).is_empty())
	if _picked < 0 or _picked >= can.size() or _opening:
		return
	if _changing:
		said.emit({"m": "choose", "pack": can[_picked].pack, "scenario": can[_picked].scenario})
		_unpick()
		return
	_opening = true
	note(look.say("together.opening"))
	said.emit({"m": "open", "pack": can[_picked].pack, "scenario": can[_picked].scenario, "kind": _kind})


# --- The lobby ----------------------------------------------------------------------------------------------

func _show_room() -> void:
	var foot := _begin("room", "")
	var middle := _middle()
	var left: VBoxContainer = look.column()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(left)
	_box("people", _scroll(left))
	left.add_child(look.gap(14))
	left.add_child(look.rule())
	left.add_child(look.gap(10))
	var lines: VBoxContainer = look.column(3)
	lines.custom_minimum_size.y = 22 * LINES
	lines.alignment = BoxContainer.ALIGNMENT_END
	left.add_child(lines)
	_box("lines", lines)
	left.add_child(look.gap(8))
	_write = _field(look.say("together.write"), MOST_WORDS)
	_write.text_submitted.connect(func(t: String) -> void:
		_write.clear()
		_write.edit.call_deferred()
		if t.strip_edges() != "":
			said.emit({"m": "say", "text": t.strip_edges()}))
	left.add_child(_write)
	_box("side", _side(middle))
	_foot_button(foot, "together.leave", func() -> void: said.emit({"m": "leave_lobby"}))
	_foot_button(foot, "together.invite", func() -> void: said.emit({"m": "invite"}))
	_foot_button(foot, "together.game_page", func() -> void: said.emit({"m": "game_page"})).tooltip_text = look.say("together.game_page_help")
	_note_in(foot)
	var right: HBoxContainer = look.row(14)
	foot.add_child(right)
	_box("go", right)


func _fill_room() -> void:
	var v := _view
	_parts.title[0].text = look.plain(v.title)
	_put("people", [v.people, v.seats, v.running, v.can_remove, _removing], func(box: Control) -> void: _people(box, v))
	_put("lines", v.lines, func(box: Control) -> void:
		for l in v.lines.slice(-LINES):
			var line: Label = look.label("%s:  %s" % [l[0], l[1]], 15, look.SOFT)
			line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			box.add_child(line))
	_put("side", [v.about, v.question, v.advice, v.mods, v.door, v.can_media, v.role], func(box: Control) -> void: _side_of_room(box, v))
	_put("go", [v.role, v.ready, v.running, v.state, v.can_go_in], func(box: Control) -> void:
		if v.role == "host":
			var other: Button = look.button(look.say("together.change"))
			_name(other, "change")
			other.disabled = v.running
			other.pressed.connect(func() -> void:
				_changing = true
				_show_pick())
			box.add_child(other)
			var go: Button = look.button(look.say("together.start"), true)
			_name(go, "start")
			go.disabled = v.running
			go.pressed.connect(func() -> void:
				note("")
				said.emit({"m": "start_together"}))
			box.add_child(go)
		elif v.can_go_in:
			var back: Button = look.button(look.say("together.go_in"), true)
			_name(back, "go_in")
			back.pressed.connect(func() -> void: said.emit({"m": "go_in"}))
			box.add_child(back)
		else:
			var ready_: Button = look.button(look.say("together.not_ready" if v.ready else "together.ready"), not v.ready)
			_name(ready_, "ready")
			ready_.pressed.connect(func() -> void: said.emit({"m": "ready_mark", "on": not v.ready}))
			box.add_child(ready_))


func _people(box: Control, v: Dictionary) -> void:
	box.add_theme_constant_override("separation", 4)
	var by_name := {}
	var side := ""
	for s in v.seats:
		if s.side != side:
			side = s.side
			box.add_child(look.gap(8))
			box.add_child(look.heading(s.side_name, look.GOLD.lerp(look.FAINT, 0.35)))
		var who := {}
		for p in v.people:
			if p.seat == s.seat:
				who = p
		by_name[who.get("number", -1)] = true
		box.add_child(_seat(s, who, v))
	var others: Array = v.people.filter(func(p): return not by_name.has(p.number))
	if not others.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.heading(look.say("together.no_seat"), look.FAINT))
		for p in others:
			box.add_child(_seat({"name": "", "free": false}, p, v))


func _seat(s: Dictionary, who: Dictionary, v: Dictionary) -> Control:
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", look.box(Color(1, 1, 1, 0.07 if who.get("me", false) else 0.03), 16, 8))
	var line: HBoxContainer = look.row(16)
	line.custom_minimum_size.y = 40
	back.add_child(line)
	var name_: Label = look.label(who.get("name", look.say("together.free") if s.free else ""), 18, look.INK if not who.is_empty() else look.FAINT, 560)
	name_.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(name_)
	if s.name != "":
		var what: Label = look.label(s.name, 14, look.FAINT)
		what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		what.custom_minimum_size.x = 170
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(what)
	if s.free and who.is_empty() and not v.running:
		var last: HBoxContainer = look.row()
		last.custom_minimum_size.x = 190 if v.can_remove else 210
		line.add_child(last)
		var take: Button = look.button(look.say("together.sit"))
		_name(take, "sit_" + s.seat)
		take.pressed.connect(func() -> void: said.emit({"m": "sit", "seat": s.seat}))
		last.add_child(take)
		if v.can_remove:
			line.add_child(_away())
		return back
	var state: Label = look.label(_state(who), 14, {"ready": look.GOOD, "host": look.GOLD, "no_box": look.WARN, "refused": look.WARN, "missing": look.WARN}.get(who.get("state", ""), look.SOFT))
	state.custom_minimum_size.x = 190 if v.can_remove else 210
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(state)
	if v.can_remove:
		line.add_child(_away(who))
	return back


# The last column on the host's page, the same width in every row.
func _away(who := {}) -> Control:
	var box: HBoxContainer = look.row()
	box.custom_minimum_size.x = 215
	box.alignment = BoxContainer.ALIGNMENT_END
	if not who.is_empty() and not who.me:
		var sure: bool = _removing == who.number
		var away: Button = look.button(look.say("together.remove_sure" if sure else "together.remove"))
		_name(away, "remove%d" % who.number)
		away.tooltip_text = look.say("together.remove_help")
		away.pressed.connect(func() -> void: _remove(who.number))
		box.add_child(away)
	return box


# Twice, so that nobody is removed by a slip.
func _remove(number: int) -> void:
	if _removing == number:
		_removing = -1
		said.emit({"m": "remove", "number": number})
	else:
		_removing = number
		get_tree().create_timer(SURE).timeout.connect(func() -> void:
			if is_inside_tree() and _removing == number:
				_removing = -1
				if _where == "room":
					_fill_room())
	if _where == "room":
		_fill_room()


func _state(who: Dictionary) -> String:
	if who.is_empty():
		return ""
	if who.state == "getting":
		return look.say("together.person.getting", {"percent": int(who.share * 100.0)}) if who.share > 0.0 else look.say("together.person.getting_some")
	if who.state == "ready" and who.ready:
		return look.say("together.person.wants")
	return look.say("together.person." + who.state)


func _side_of_room(box: Control, v: Dictionary) -> void:
	if v.door:
		_say_with(box, "together.door", look.WARN, [["together.game_page", {"m": "game_page"}, true]])
		return
	if not v.question.is_empty():
		_question(box, v.question)
	else:
		box.add_child(look.paragraph(v.about, 6, 16, look.SOFT))
		if v.can_media:
			box.add_child(look.gap(10))
			_say_with(box, "together.without_media", look.SOFT, [["together.get_media", {"m": "get_media"}, false]])
	if not v.advice.is_empty():
		box.add_child(look.gap(18))
		box.add_child(look.heading(look.say("together.advice"), look.WARN))
		box.add_child(look.gap(4))
		for a in v.advice.slice(0, 5):
			box.add_child(look.paragraph(look.say(a[0], a[1]), 4, 14, look.INK))
			box.add_child(look.gap(4))
	_mods(box, v.mods)


func _question(box: Control, q: Dictionary) -> void:
	box.add_child(look.label(look.say("together.question." + q.state), 22, look.INK, 660))
	box.add_child(look.gap(6))
	box.add_child(look.label(q.title, 16, look.GOLD, 520))
	var facts := PackedStringArray()
	if q.data > 0:
		facts.append(look.say("together.question.size", {"data": _size(q.data)}) if q.media == 0 else look.say("together.question.sizes", {"data": _size(q.data), "media": _size(q.media)}))
	if q.have != "":
		facts.append(look.say("together.question.other_version", {"mine": q.have, "theirs": q.version}) if q.version != "" else look.say("together.question.other_copy", {"mine": q.have}))
	if q.why != "":
		facts.append(look.say("together.question.why", {"why": q.why}))
	if not q.needs.is_empty():
		facts.append(look.say("together.question.needs", {"mods": ", ".join(q.needs)}))
	if q.state in ["offered", "no"]:
		facts.append(look.say("together.question.safe"))
	if q.state == "missing":
		facts.append(look.say("together.question.by_hand", {"host": q.host}))
	for f in facts:
		box.add_child(look.gap(6))
		box.add_child(look.paragraph(f, 4, 14, look.SOFT))
	if not q.needs.is_empty():
		box.add_child(look.gap(10))
		box.add_child(tips.line("question", true))
	if q.state in ["offered", "no", "lost"]:
		box.add_child(look.gap(14))
		var answers: VBoxContainer = look.column(8)
		box.add_child(answers)
		_answer(answers, "together.get", {"m": "get", "media": true}, true)
		if q.media > 0:
			_answer(answers, "together.get_without", {"m": "get", "media": false})
		if q.state == "offered":
			_answer(answers, "together.get_not", {"m": "get_not"})


func _mods(box: Control, m: Dictionary) -> void:
	if m.differs.is_empty():
		return
	box.add_child(look.gap(18))
	box.add_child(look.heading(look.say("together.mods"), look.FAINT))
	box.add_child(look.gap(4))
	box.add_child(look.paragraph(look.say("together.mods.differ", {"names": ", ".join(m.differs)}), 3, 14, look.SOFT))
	if not m.shared:
		box.add_child(look.gap(6))
		box.add_child(look.paragraph(look.say("together.mods.wants" if not m.wants.is_empty() else "together.mods.ask", {"names": ", ".join(m.wants)}), 4, 14, look.FAINT))
		box.add_child(look.gap(8))
		_answer(box, "together.mods.show", {"m": "compare_mods"})
	elif m.with.is_empty():
		box.add_child(look.paragraph(look.say("together.mods.waiting"), 3, 14, look.FAINT))
	for w in m.with:
		for d in w.list.slice(0, 12):
			box.add_child(look.paragraph(look.say("together.mods." + d.kind, {"name": w.name, "mod": d.name, "mine": d.mine, "theirs": d.theirs}), 2, 14, look.INK))
		if w.list.size() > 12:
			box.add_child(look.label(look.say("page.more_problems", {"count": w.list.size() - 12}), 14, look.FAINT))
		box.add_child(look.gap(8))
		var copy: Button = look.button(look.say("together.mods.copy", {"name": w.name}))
		_name(copy, "copy_mods")
		copy.pressed.connect(func() -> void:
			said.emit({"m": "copy_mods", "name": w.name, "list": w.all})
			note(look.say("together.mods.copied")))
		box.add_child(copy)
	if not m.with.is_empty():
		box.add_child(look.gap(12))
		box.add_child(tips.line("mods", true))


# --- Parts ------------------------------------------------------------------------------------------------------

func _begin(where: String, title: String) -> Control:
	_where = where
	for child in _all.get_children():
		_all.remove_child(child)
		child.queue_free()
	_parts = {}
	_write = null
	var head: Label = look.label(look.say(title) if title != "" else "", 36, look.INK, 700, 1)
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_all.add_child(head)
	_parts["title"] = [head, null]
	_all.add_child(look.gap(22))
	var foot: HBoxContainer = look.row(14)
	_all.add_child(foot)
	return foot


func _middle() -> HBoxContainer:
	var made: HBoxContainer = look.row(48)
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_all.add_child(made)
	_all.add_child(look.gap(20))
	return made


func _scroll(into: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	into.add_child(scroll)
	var made: VBoxContainer = look.column(2)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(made)
	return made


func _side(into: Control) -> VBoxContainer:
	var pane: PanelContainer = look.pane(26)
	pane.custom_minimum_size.x = SIDE_WIDE
	into.add_child(pane)
	return _scroll(pane)


func _box(name_: String, box: Control) -> void:
	_parts[name_] = [box, null]


# Builds a part anew, but only if what it shows has changed. So nobody loses their place by news about others.
func _put(name_: String, what: Variant, build: Callable) -> void:
	var part: Array = _parts[name_]
	if part[1] != null and part[1][0] == what:
		return
	var before := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var had := str(before.get_meta("id", "")) if before != null and part[0].is_ancestor_of(before) else ""
	part[1] = [what.duplicate(true) if what is Array or what is Dictionary else what]
	for child in part[0].get_children():
		part[0].remove_child(child)
		child.queue_free()
	build.call(part[0])
	if had != "":
		for b in part[0].find_children("*", "Button", true, false):
			if b.get_meta("id", "") == had and not b.disabled:
				b.grab_focus()
				return
		# What had the focus is gone. The keys still need a place to go on from.
		_focus_first()


func _focus_first() -> void:
	for b in _all.find_children("*", "Button", true, false):
		if not b.disabled and b.is_visible_in_tree():
			b.grab_focus()
			return


static func _name(what: Control, id: String) -> void:
	what.set_meta("id", id)


func _row(title: String, under: String, colour: Color, sign_ := "") -> Button:
	var made := Button.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.custom_minimum_size.y = 62
	made.clip_contents = true
	made.add_theme_stylebox_override("normal", look.box(Color(1, 1, 1, 0.02)))
	made.add_theme_stylebox_override("hover", look.box(Color(1, 1, 1, 0.05)))
	made.add_theme_stylebox_override("pressed", look.box(Color(1, 1, 1, 0.08)))
	var focus: StyleBoxFlat = look.box(Color(1, 1, 1, 0.08))
	focus.border_width_left = 2
	focus.border_color = look.GOLD
	made.add_theme_stylebox_override("focus", focus)
	var both: VBoxContainer = look.column(1)
	both.set_anchors_preset(Control.PRESET_FULL_RECT)
	both.offset_left = 16
	both.offset_right = -14
	both.alignment = BoxContainer.ALIGNMENT_CENTER
	made.add_child(both)
	var words := [[title, 19, look.INK, 560], [under + ("   ·   " + look.say("together.locked_short") if sign_ == "locked" else ""), 13, colour, 480]]
	for w in words:
		var l: Label = look.label(w[0], w[1], w[2], w[3])
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		both.add_child(l)
	return made


func _field(hint: String, most: int) -> LineEdit:
	var made := LineEdit.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.placeholder_text = hint
	made.max_length = most
	made.context_menu_enabled = false
	made.add_theme_font_override("font", look.font())
	made.add_theme_font_size_override("font_size", 16)
	made.add_theme_color_override("font_color", look.INK)
	made.add_theme_color_override("font_placeholder_color", look.FAINT)
	made.add_theme_stylebox_override("normal", look.box(Color(1, 1, 1, 0.06), 14, 11))
	var focus: StyleBoxFlat = look.box(Color.TRANSPARENT, 14, 11)
	focus.set_border_width_all(1)
	focus.border_color = look.GOLD
	made.add_theme_stylebox_override("focus", focus)
	return made


func _switch(key: String, on: bool, changed_: Callable) -> Button:
	var made: Button = look.button("")
	_name(made, key)
	made.toggle_mode = true
	made.button_pressed = on
	var words := func(yes: bool) -> void: made.text = (("✓  " if yes else "") + look.say(key)).to_upper()
	words.call(on)
	made.toggled.connect(func(yes: bool) -> void:
		words.call(yes)
		changed_.call(yes))
	return made


# A button that goes through a few choices.
func _turn(key: String, choices: Array, at: int, changed_: Callable) -> Button:
	var made: Button = look.button(look.say(key + choices[at]))
	_name(made, key)
	var now := [at]
	made.pressed.connect(func() -> void:
		now[0] = (now[0] + 1) % choices.size()
		made.text = look.say(key + choices[now[0]]).to_upper()
		changed_.call(now[0]))
	return made


func _foot_button(foot: Control, key: String, pressed: Callable, main := false) -> Button:
	var made: Button = look.button(look.say(key), main)
	_name(made, key)
	made.pressed.connect(pressed)
	foot.add_child(made)
	_all.move_child(foot, -1)
	return made


func _note_in(foot: Control) -> void:
	_note = look.paragraph("", 2, 14, look.WARN)
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_note)


func _answer(box: Control, key: String, message: Dictionary, main := false) -> void:
	var made: Button = look.button(look.say(key), main)
	_name(made, key)
	made.pressed.connect(func() -> void: said.emit(message))
	box.add_child(made)


func _say_with(box: Control, key: String, colour: Color, answers: Array) -> void:
	box.add_child(look.paragraph(look.say(key), 5, 16, colour))
	box.add_child(look.gap(12))
	for a in answers:
		_answer(box, a[0], a[1], a[2])


static func _size(bytes: int) -> String:
	return "%d KB" % maxi(1, roundi(bytes / 1024.0)) if bytes < 1024 * 1024 else "%.1f MB" % (bytes / 1048576.0)


# --- Keys ----------------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	var at := get_viewport().gui_get_focus_owner()
	if at is LineEdit:
		_focus_first()
	elif _where == "pick":
		_unpick()
	elif _where == "list":
		said.emit({"m": "together_closed"})
	else:
		# Escape doesn't throw anybody out of a lobby. It only goes to the button that does.
		for b in _all.find_children("*", "Button", true, false):
			if b.get_meta("id", "") == "together.leave":
				b.grab_focus()


# What none of our controls wanted may not reach the menu behind us.
func _unhandled_key_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()
