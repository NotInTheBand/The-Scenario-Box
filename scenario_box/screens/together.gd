extends CanvasLayer
## The window for playing together: the lobbies there are, choosing what to play in one of your own, and the lobby itself.
## It decides nothing. What the player does goes out through `said`, and `lobbies`, `room` and `out` say what to show:
## docs/messages.md, "Playing together". Everything others wrote comes in cut and cleaned, and only ever goes into labels.

signal said(message: Dictionary)

const SIDE_WIDE := 470.0
const LINES := 5
const KINDS := ["all", "together", "versus"]
const SORTS := ["people", "title", "short"]
const SURE := 5.0                    # seconds for the second press
const MOST_WORDS := 120              # the game cuts a line there

var look: RefCounted
var tips: RefCounted                 # about our mod manager
var roles: RefCounted                # roles.gd
var eye: RefCounted                  # eye_room.gd: Gods Eye View
var entries := []                    # what can be played, as on the Scenarios page
var wanted := []                     # pack and scenario that were chosen on the page
var _from := ""                      # the save from which the new lobby goes on, "" for the start
var blocked := ""                    # why there is no playing together at all

var _all: VBoxContainer
var _where := ""                     # list, pick, room, role
var _parts := {}                     # name -> [the box, what it shows now]
var _list := []
var _chosen := 0                     # a lobby's number for Steam, never shown
var _searching := false
var _find := ""
var _only := {"room": false, "no_password": false, "have": false, "no_eye": false}
var _side_kind := 0                 # in KINDS
var _sort := 0                      # in SORTS
var _removing := -1                 # the number of the person whose removal waits for a second press
var _picked := -1
var _kind := "everyone"
var with_eye := false                # the new lobby has Gods Eye View from the start
var _changing := false               # picking another scenario for a lobby that is open
var _view := {}
var _role := ""                      # whose page is open
var _over: Control                   # the sheet on which the host changes what somebody has
var _person := -1                    # and whose it is
var _opening := false
var _leaving := false               # the host's second press on Leave is awaited
var _note: Label
var _above: Label          # the same words over the buttons, where there is no room between them
var _calm := false                   # what it says is no trouble
var _write: LineEdit
var _eye_seen := []                 # what the question about Gods Eye View was about


func _ready() -> void:
	layer = 51
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(look.shade())
	_all = look.page_column()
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
	roles.begin(view)
	if _where == "role" and roles.named(view, _role).is_empty() or not _where in ["room", "role"] and not _changing:
		# What went wrong is still there on the new page, or a host whose battle didn't start would never read why.
		var before := _note.text if _note != null and not _calm else ""
		_show_room()
		note(before)
	fill()


## Shows anew whatever has changed.
func fill() -> void:
	if _where == "room":
		_fill_room()
	elif _where == "role":
		_fill_role()


## Not in a lobby any more, or not in one after all. `why` may be "".
func out(why: String) -> void:
	var was_opening := _opening
	_view = {}
	_changing = false
	_opening = false
	if _where in ["room", "role"] or not was_opening:
		show_list()
	note(why)


## `calm`: it only says what is going on. Everything else is something that didn't work.
func note(text: String, calm := false) -> void:
	_calm = calm
	if _note != null:
		_note.text = look.plain(text)
		_note.add_theme_color_override("font_color", look.SOFT if calm else look.WARN)
		_fit_note()


# --- The list -------------------------------------------------------------------------------------------

func show_list() -> void:
	var foot := _begin("list", "together.title")
	var untried: PanelContainer = look.told(look.WARN)
	untried.add_child(look.paragraph(look.say("together.untried"), 5, 15, look.INK))
	_all.add_child(untried)
	_all.add_child(look.gap(16))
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
	_name(again, "together.refresh")
	again.pressed.connect(_search)
	tools.add_child(again)
	var count: Label = look.label("", 14, look.FAINT)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tools.add_child(count)
	_parts["count"] = [count, null]
	_all.add_child(look.gap(10))
	var sieve := HFlowContainer.new()
	sieve.add_theme_constant_override("h_separation", 6)
	sieve.add_theme_constant_override("v_separation", 8)
	_all.add_child(sieve)
	for key in _only:
		sieve.add_child(_switch("together.only." + key, _only[key], func(on: bool) -> void:
			_only[key] = on
			_fill_list(), true))
	sieve.add_child(_turn("together.kind.", KINDS, _side_kind, func(at: int) -> void:
		_side_kind = at
		_fill_list()))
	sieve.add_child(_turn("together.sort.", SORTS, _sort, func(at: int) -> void:
		_sort = at
		_fill_list()))
	_all.add_child(look.gap(16))
	var middle := _middle()
	_box("rows", _scroll(middle))
	_box("lobby", _side(middle, "join"))
	_foot_button(foot, "page.back", func() -> void: said.emit({"m": "together_closed"}))
	_note_in(foot)
	var own: HBoxContainer = look.row()
	foot.add_child(own)
	_box("own", own)
	_fill_list()
	# The button may be a new one by then.
	focus_on.call_deferred("together.open" if blocked == "" else str(again.get_meta("id", "")))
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
			and (not _only.room or (l.state == "open" and l.people < l.seats)) and (not _only.no_password or not l.locked) and (not _only.have or l.have) and (not _only.no_eye or not l.get("eye", false)) \
			and (_side_kind == 0 or l.versus == (KINDS[_side_kind] == "versus")))
	# First those that wait and have room, then what already runs, then full ones, and last what can't be joined. Equal ones stay in Steam's order.
	var place := {}
	for i in out.size():
		place[out[i].lobby] = i
	var worth := func(l) -> Array:
		var by = [-l.people, l.title.to_lower(), l.minutes if l.minutes > 0 else 1000][_sort]
		var full: bool = l.people >= l.seats and l.seats > 0
		return [3 if not l.same_game or not l.box or l.removed else 2 if full else 1 if l.state != "open" else 0, by, place[l.lobby]]
	out.sort_custom(func(a, b): return worth.call(a) < worth.call(b))
	return out


func _fill_list() -> void:
	var rows := _shown()
	# Without a lobby to join, opening one is what there is to do.
	_put("own", _list.is_empty(), func(box: Control) -> void:
		var open: Button = look.button(look.say("together.open"), _list.is_empty())
		_name(open, "together.open")
		open.disabled = blocked != ""
		open.pressed.connect(_show_pick)
		box.add_child(open))
	_parts.count[0].text = look.say("together.searching") if _searching and not _list.is_empty() else "" if _list.is_empty() else look.say("together.shown", {"shown": rows.size(), "all": _list.size()})
	if not rows.any(func(l): return l.lobby == _chosen):
		_chosen = rows[0].lobby if not rows.is_empty() else 0
	_put("rows", [rows, _searching and _list.is_empty(), _chosen], func(box: Control) -> void:
		if rows.is_empty():
			if blocked != "":
				box.add_child(look.empty(look.say("together.not_now"), blocked))
			elif _searching:
				box.add_child(look.empty(look.say("together.searching"), "", true))
			elif not _list.is_empty():
				box.add_child(look.empty(look.say("page.nothing_found"), look.say("together.none_fits")))
			else:
				var none: VBoxContainer = look.empty(look.say("together.none"), look.say("together.none_help"))
				box.add_child(none)
				box.add_child(tips.line("lobbies"))
		for l in rows:
			var facts := PackedStringArray([look.say("together.by", {"host": l.host}), look.say("together.count", {"people": l.people, "seats": maxi(l.seats, l.people)}), look.say("together.state." + l.state)])
			if l.minutes > 0:
				facts.insert(2, look.say("page.minutes", {"count": l.minutes}))
			if l.get("eye", false):
				facts.append(look.say("together.eye.title"))
			var made := _row(l.title, "   ·   ".join(facts), look.FAINT, "locked" if l.locked else "")
			if not l.same_game or not l.box:
				var why: Label = look.label(look.say("together.other_short"), 14, look.WARN)
				why.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
				why.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				why.grow_vertical = Control.GROW_DIRECTION_BOTH
				why.offset_right = -18
				made.add_child(why)
				made.get_child(0).offset_right = -why.get_minimum_size().x - 32
			_name(made, "row%d" % l.lobby)
			look.choose_row(made, l.lobby == _chosen)
			made.focus_entered.connect(func() -> void: _choose(l.lobby))
			made.pressed.connect(func() -> void: _choose(l.lobby))
			_on_double(made, func() -> void:
				_choose(l.lobby)
				_join())
			box.add_child(made))
	var now := {}
	for l in rows:
		if l.lobby == _chosen:
			now = l
	_put("lobby", now, func(box: Control) -> void: _lobby(box, now))
	_put("join", now.is_empty(), func(box: Control) -> void:
		if now.is_empty():
			return
		box.add_child(look.gap(4))
		var go: Button = look.button(look.say("together.join"), true)
		_name(go, "join")
		go.pressed.connect(_join)
		box.add_child(go))


func _choose(lobby: int) -> void:
	if lobby != _chosen:
		_chosen = lobby
		_fill_list()


func _lobby(box: Control, l: Dictionary) -> void:
	if l.is_empty():
		box.add_child(look.heading(look.say("together.how"), look.ACCENT))
		box.add_child(look.gap(6))
		for i in 3:
			var step: HBoxContainer = look.row(12)
			var number: Label = look.label(str(i + 1), 16, look.ACCENT, 640)
			number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			step.add_child(number)
			var words: Label = look.paragraph(look.say("together.how_%d" % (i + 1)), 5, 16, look.INK)
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			step.add_child(words)
			box.add_child(step)
			box.add_child(look.gap(8))
		box.add_child(look.paragraph(look.say("together.what"), 8, 14, look.FAINT))
		_suggest(box)
		return
	box.add_child(look.paragraph(l.title, 2, 28, look.INK, 660))
	box.add_child(look.label(look.say("together.by", {"host": l.host}), 15, look.ACCENT, 520))
	if l.about != "":
		box.add_child(look.gap(10))
		box.add_child(look.paragraph(l.about, 5, 15, look.SOFT))
	box.add_child(look.gap(12))
	box.add_child(look.label(look.say("together.versus" if l.versus else "together.side_by_side"), 15, look.INK))
	box.add_child(look.label(look.say("together.count", {"people": l.people, "seats": maxi(l.seats, l.people)}), 15, look.INK))
	for side in l.get("roles", []):
		box.add_child(look.gap(10))
		box.add_child(look.heading(side.side, look.FAINT))
		box.add_child(look.gap(3))
		for one in side.roles:
			var line: HBoxContainer = look.row(10)
			var name_: Label = look.label(one.name, 15, look.FAINT if one.taken else look.INK)
			name_.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(name_)
			line.add_child(look.label(look.say("together.taken" if one.taken else "together.free"), 14, look.FAINT if one.taken else look.GOOD))
			box.add_child(line)
	box.add_child(look.gap(12))
	for key in [["same_game", false, "together.advice.game_version"], ["box", false, "together.advice.box_rules"], ["locked", true, "together.locked"], ["removed", true, "together.removed"]]:
		if l[key[0]] == key[1]:
			box.add_child(look.paragraph(look.say(key[2]), 3, 14, look.WARN if key[0] != "locked" else look.SOFT))
			box.add_child(look.gap(6))
	if l.state != "open":
		box.add_child(look.paragraph(look.say("together.runs"), 3, 14, look.SOFT))
	if l.get("saved", -1) >= 0:
		box.add_child(look.paragraph(look.say("together.saved_in_list", {"time": look.clock(l.saved)}), 3, 14, look.SOFT))
		box.add_child(look.gap(6))
	if l.get("eye", false):
		box.add_child(look.paragraph(look.say("together.eye.in_list"), 4, 14, look.SOFT))
		box.add_child(look.gap(6))
	box.add_child(look.paragraph(look.say("together.have" if l.have else "together.asks_first"), 3, 14, look.FAINT))
	var needs: Array = l.get("needs", [])
	if not needs.is_empty():
		box.add_child(look.gap(6))
		box.add_child(look.paragraph(look.say("together.needs", {"mods": ", ".join(needs.map(func(n): return n.id))}), 4, 14, look.SOFT))


# What was made for several, for whoever would rather begin than search. One press leads to its page with "Open the lobby".
func _suggest(box: Control) -> void:
	var good := _can_be_opened().filter(_for_several).slice(0, 3)
	if good.is_empty() or blocked != "":
		return
	box.add_child(look.gap(18))
	box.add_child(look.heading(look.say("together.for_several"), look.ACCENT))
	box.add_child(look.gap(6))
	for e in good:
		var made := _row(e.title, look.facts(e, true), look.FAINT)
		_name(made, "suggest." + e.scenario)
		made.pressed.connect(func() -> void:
			wanted = [e.pack, e.scenario]
			_picked = -1
			_show_pick())
		box.add_child(made)
		box.add_child(look.gap(4))


func _join() -> void:
	if _chosen != 0 and not _opening:
		_opening = true
		note(look.say("together.joining"), true)
		said.emit({"m": "join", "lobby": _chosen})


# --- What to play ----------------------------------------------------------------------------------------

## The page on which a lobby is opened, with this save chosen.
func pick_save(pack: String, scenario: String, slot: String) -> void:
	wanted = [pack, scenario]
	_picked = -1
	_show_pick()
	if _picked >= 0 and _saves_of(_can_be_opened()[_picked]).any(func(one): return one.slot == slot):
		_choose_from(slot)


# The saves from which a lobby can go on, the newest first.
func _saves_of(entry: Dictionary) -> Array:
	return entry.get("saved", {}).get("all", []).filter(func(one): return one.get("for_lobby", false))


func _choose_from(slot: String) -> void:
	_from = slot
	_pick(_can_be_opened(), _picked)


func _show_pick() -> void:
	_from = ""
	# The mission for one that was played last isn't what a lobby is opened for.
	var several := _can_be_opened().filter(_for_several)
	if not _changing and not several.is_empty() and not several.any(func(e): return [e.pack, e.scenario] == wanted):
		wanted = [several[0].pack, several[0].scenario]
	var foot := _begin("pick", "together.pick")
	var middle := _middle()
	_box("rows", _scroll(middle))
	_box("scenario", _side(middle))
	_foot_button(foot, "page.back", _unpick)
	_note_in(foot)
	if not _changing:
		foot.add_child(_switch("together.only_invited", _kind == "invited", func(on: bool) -> void: _kind = "invited" if on else "everyone", true))
		foot.add_child(_switch("together.eye.open_with", with_eye, func(on: bool) -> void:
			with_eye = on
			_pick(_can_be_opened(), _picked), true))
		for one in foot.get_children().slice(-2):
			one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_foot_button(foot, "together.take" if _changing else "together.open_now", _open, true)
	_fill_pick()


## More packs are checked. What was picked stays picked.
func renew(list: Array) -> void:
	var can := _can_be_opened()
	if _where == "pick" and _picked >= 0 and _picked < can.size():
		wanted = [can[_picked].pack, can[_picked].scenario]
	entries = list
	if _where == "pick" and not _opening:
		_picked = -1
		for part in ["rows", "scenario"]:
			_parts[part][1] = null
		_fill_pick()


func _can_be_opened() -> Array:
	var can := entries.filter(func(e): return (e.get("problems", []) as Array).is_empty())
	# What was made for several comes first. Whoever opens a lobby isn't looking for a mission for one.
	return can.filter(_for_several) + can.filter(func(e): return not _for_several(e))


func _for_several(entry: Dictionary) -> bool:
	return int(entry.get("seats", 1)) > 1


func _fill_pick() -> void:
	var can := _can_be_opened()
	for i in can.size():
		if _picked < 0 and [can[i].pack, can[i].scenario] == wanted:
			_picked = i
	var picked := clampi(_picked, 0, can.size() - 1)
	_picked = picked
	_put("rows", can.size(), func(box: Control) -> void:
		if can.is_empty():
			box.add_child(look.empty(look.say("together.nothing_to_play"), look.say("together.nothing_to_play_help")))
		var several := can.filter(_for_several).size()
		for i in can.size():
			if several > 0 and several < can.size() and i in [0, several]:
				if i > 0:
					box.add_child(look.gap(10))
				box.add_child(look.heading(look.say("together.for_several" if i == 0 else "together.for_one"), look.FAINT))
				box.add_child(look.gap(4))
			var made := _row(can[i].title, look.facts(can[i]) if not can[i].get("players", []).is_empty() else can[i].get("group", ""), look.FAINT)
			_name(made, "row%d" % i)
			made.focus_entered.connect(func() -> void: _pick(can, i))
			made.pressed.connect(func() -> void: _pick(can, i))
			_on_double(made, func() -> void:
				_pick(can, i)
				_open())
			box.add_child(made)
		var still := entries.filter(func(e): return e.get("checking", "stopped") != "stopped").size()
		if still > 0:
			box.add_child(look.gap(10))
			box.add_child(look.paragraph(look.say("together.still_one" if still == 1 else "together.still", {"count": still}), 2, 14, look.FAINT))
		var others := entries.size() - can.size() - still
		if others > 0:
			box.add_child(look.gap(10))
			box.add_child(look.paragraph(look.say("together.cant_one" if others == 1 else "together.cant", {"count": others}), 2, 14, look.FAINT)))
	_pick(can, picked)           # a list that came anew may have given the focus to another row meanwhile
	if _picked >= 0:
		_parts.rows[0].get_children().filter(func(b): return b is Button)[_picked].grab_focus.call_deferred()


func _pick(can: Array, i: int) -> void:
	var rows: Array = _parts.rows[0].get_children().filter(func(b): return b is Button)
	if _picked >= 0 and _picked < rows.size():
		look.choose_row(rows[_picked], false)
	if i >= 0 and i < rows.size():
		look.choose_row(rows[i], true)
	_picked = i
	var some: Array = _saves_of(can[i]) if i >= 0 and i < can.size() else []
	if not some.any(func(one): return one.slot == _from):          # each scenario has its own
		_from = ""
	_put("scenario", [i, with_eye, _from, some], func(box: Control) -> void:
		if i < 0:
			return
		box.add_child(look.paragraph(can[i].title, 2, 28, look.INK, 660))
		box.add_child(look.gap(6))
		var facts: String = look.facts(can[i])
		if facts != "":
			box.add_child(look.paragraph(facts, 2, 14, look.ACCENT, 520))
			box.add_child(look.gap(6))
		box.add_child(look.paragraph(can[i].get("about", ""), 8, 16, look.SOFT))
		if not can[i].get("roles", []).is_empty():
			box.add_child(look.gap(16))
			look.add_roles(box, can[i], 8, true)
		if not some.is_empty():
			box.add_child(look.gap(16))
			box.add_child(look.heading(look.say("together.from"), look.FAINT))
			box.add_child(look.gap(6))
			_from_row(box, "", look.say("together.from_start"), "")
			for one in some:
				var facts_ := PackedStringArray([look.say("saves.time", {"time": look.clock(one.time)}), look.say("page.one_player") if one.people <= 1 else look.say("page.exactly", {"most": one.people})])
				if one.level in ["easy", "normal", "hard"]:
					facts_.append(look.say("level." + one.level))
				_from_row(box, one.slot, look.say("saves.saved", {"when": look.when(one.made)}), "   ·   ".join(facts_))
		var above: bool = with_eye and not _changing and not can[i].get("no_eye", false)
		if can[i].get("seats", 0) == 1:
			box.add_child(look.gap(14))
			box.add_child(look.paragraph(look.say("together.one_role_above" if above else "together.one_role"), 4, 14, look.SOFT if above else look.WARN))
		if with_eye and not _changing and not above:
			box.add_child(look.gap(14))
			box.add_child(look.paragraph(look.say("together.eye.not_with_this"), 4, 14, look.WARN))
		box.add_child(look.gap(14))
		box.add_child(look.paragraph(look.say("together.others_get_it"), 4, 14, look.FAINT)))


func _from_row(box: Control, slot: String, title: String, under: String) -> void:
	var made := _row(title, under, look.FAINT)
	_name(made, "from." + slot)
	look.choose_row(made, slot == _from)
	made.pressed.connect(_choose_from.bind(slot))
	box.add_child(made)


func _unpick() -> void:
	if _changing:
		_changing = false
		_show_room()
		_fill_room()
	else:
		show_list()


func _open() -> void:
	var can := _can_be_opened()
	if _picked < 0 or _picked >= can.size() or _opening:
		return
	if _changing:
		said.emit({"m": "choose", "pack": can[_picked].pack, "scenario": can[_picked].scenario, "slot": _from})
		_unpick()
		return
	_opening = true
	note(look.say("together.opening"), true)
	said.emit({"m": "open", "pack": can[_picked].pack, "scenario": can[_picked].scenario, "kind": _kind, "eye": with_eye, "slot": _from})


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
	_box("side", _side(middle, "answers"))
	# At the top, because it's about the scenario and not about a role.
	var brief: HBoxContainer = look.row()
	brief.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_parts.corner[0].get_parent().add_child(brief)
	_box("briefing", brief)
	_leaving = false
	_foot_button(foot, "together.leave", _leave)
	_foot_button(foot, "together.invite", func() -> void: said.emit({"m": "invite"}))
	_foot_button(foot, "together.game_page", func() -> void: said.emit({"m": "game_page"})).tooltip_text = look.say("together.game_page_help")
	_note_in(foot)
	var right: HBoxContainer = look.row(14)
	foot.add_child(right)
	_box("go", right)


## Back from something that lay over the window.
func focus_on(id: String) -> void:
	for b in _all.find_children("*", "Button", true, false):
		if b.get_meta("id", "") == id:
			b.grab_focus()
			return
	_focus_first()


func _fill_room() -> void:
	var v := _view
	_parts.title[0].text = look.plain(v.title)
	var counts := PackedStringArray()
	if not v.seats.is_empty():
		counts.append(look.say("together.roles_taken", {"taken": v.seats.filter(func(s): return not s.free).size(), "all": v.seats.size()}))
	var guests: Array = v.people.filter(func(p): return not p.state in ["host", "no_box"])
	var late: Array = guests.filter(func(p): return not p.ready or p.state != "ready")
	if not guests.is_empty() and not v.running:
		counts.append(look.say("together.all_ready") if late.is_empty() else look.say("together.waits_you") if late.any(func(p): return p.me) else look.say("together.waits_one" if late.size() == 1 else "together.waits_more", {"name": late[0].name, "count": late.size() - 1}))
	_parts.corner[0].text = "   ·   ".join(counts)
	_put("people", [v.people, v.seats, v.running, v.get("begun", false), v.may_pick, v.role, v.eye.on.is_empty(), v.eye.get("who", []), roles.chosen], func(box: Control) -> void: _people(box, v))
	_put("briefing", v.get("can_brief", false), func(box: Control) -> void:
		if v.get("can_brief", false):
			var read: Button = look.button(look.say("together.briefing"))
			_name(read, "briefing")
			read.pressed.connect(func() -> void: said.emit({"m": "read_briefing", "seat": roles.shown(_view).get("seat", "")}))
			box.add_child(read))
	_put("lines", v.lines, func(box: Control) -> void:
		# Only as high as what was said, so that a small window with large text has more room for the roles.
		box.custom_minimum_size.y = (look.px(15) + 7) * mini(v.lines.size(), LINES)
		for l in v.lines.slice(-LINES):
			var line: Label = look.label("%s:  %s" % [l[0], l[1]], 15, look.SOFT)
			line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			box.add_child(line))
	_put("side", [v.about, v.question, v.advice, v.mods, v.door, v.can_media, v.role, v.seats, v.given, v.by_host, v.may_pick, v.running, v.levels, v.level, v.eye, v.ready, v.get("saved", {}), v.get("travels", false), roles.state()], func(box: Control) -> void: _side_of_room(box, v))
	var asked: Dictionary = {} if v.door else v.question
	_put("answers", asked, func(box: Control) -> void: _answers(box, asked))
	# A new question may not hide above what was being read: whoever agrees has to have seen it.
	var asks: bool = v.role == "guest" and not v.eye.on.is_empty() and (v.eye.mine == "" or v.eye.holds)
	if asks and _eye_seen != [v.eye.on, v.eye.plays, v.eye.get("who", [])]:
		(func() -> void: _parts.side[0].get_parent().scroll_vertical = 0).call_deferred()
	_eye_seen = [v.eye.on, v.eye.plays, v.eye.get("who", [])] if asks else []
	# Without the scenario nobody can play along, so getting it comes first.
	var fetches: bool = str(v.question.get("state", "")) in ["offered", "no", "lost", "missing", "refused", "checking"]
	_put("go", [v.role, v.ready, v.running, v.state, v.can_go_in, v.eye, v.door, fetches, late.is_empty()], func(box: Control) -> void:
		if v.role == "host":
			var other: Button = look.button(look.say("together.change"))
			_name(other, "change")
			other.disabled = v.running
			other.pressed.connect(func() -> void:
				_changing = true
				_show_pick())
			box.add_child(other)
			var go: Button = look.button(look.say("together.eye.start_without" if not v.running and not v.eye.missing.is_empty() else "together.start" if v.running or late.is_empty() else "together.start_anyway"), late.is_empty())
			_name(go, "start")
			go.disabled = v.running
			go.pressed.connect(func() -> void:
				note("")
				said.emit({"m": "start_together"}))
			box.add_child(go)
		elif v.eye.holds:
			var agree: Button = look.button(look.say("together.eye.agree_join"), true)
			_name(agree, "eye_agree")
			agree.pressed.connect(func() -> void: said.emit(eye.to({"m": "eye_answer", "yes": true}, v.eye)))
			box.add_child(agree)
		elif v.can_go_in:
			var back: Button = look.button(look.say("together.go_in"), true)
			_name(back, "go_in")
			back.pressed.connect(func() -> void: said.emit({"m": "go_in"}))
			box.add_child(back)
		else:
			# Both answers stand side by side, and neither of them can be scrolled away.
			if not v.eye.on.is_empty() and not v.ready and not eye.is_all_mine(v):
				var without: Button = look.button(look.say("together.eye.ready_without"))
				_name(without, "ready_without")
				without.disabled = v.door
				without.pressed.connect(func() -> void: said.emit(eye.to({"m": "ready_mark", "on": true, "eye": false}, v.eye)))
				box.add_child(without)
			var ready_: Button = look.button(look.say("together.not_ready" if v.ready else "together.ready" if v.eye.on.is_empty() else "together.eye.ready_with"), not v.ready and not fetches)
			_name(ready_, "ready")
			ready_.disabled = v.door and not v.eye.on.is_empty()
			ready_.pressed.connect(func() -> void: said.emit(eye.to({"m": "ready_mark", "on": not v.ready, "eye": not v.eye.on.is_empty()}, v.eye)))
			box.add_child(ready_))
	_fill_person()


func _people(box: Control, v: Dictionary) -> void:
	box.add_theme_constant_override("separation", 4)
	var seated := {}
	var side := ""
	var above: Array = v.seats.filter(func(s): return s.get("above", false))
	if not above.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.group(look.say("together.above")))
	for s in above + v.seats.filter(func(s): return not s.get("above", false)):
		if s.side != side:
			side = s.side
			box.add_child(look.gap(8))
			box.add_child(look.group(s.side_name))
		var who := {}
		for p in v.people:
			if p.seat == s.seat:
				who = p
				seated[p.number] = true
		box.add_child(roles.row(v, s, who))
	var others: Array = v.people.filter(func(p): return not seated.has(p.number))
	if not others.is_empty():
		box.add_child(look.gap(8))
		if not v.seats.is_empty():
			box.add_child(look.heading(look.say("together.no_seat"), look.FAINT))
		for p in others:
			box.add_child(roles.without(v, p))


# If the host goes, the lobby closes for everyone in it. So then it takes a second press.
func _leave() -> void:
	if _leaving or _view.get("role") != "host" or _view.people.size() < 2:
		said.emit({"m": "leave_lobby"})
		return
	_say_leave(true)
	get_tree().create_timer(SURE).timeout.connect(func() -> void:
		if is_inside_tree() and _leaving:
			_say_leave(false))


func _say_leave(sure: bool) -> void:
	_leaving = sure
	_fit_note()
	for b in _all.find_children("*", "Button", true, false):
		if b.get_meta("id", "") == "together.leave":
			b.text = look.say("together.leave_sure" if sure else "together.leave").to_upper()
		elif b.get_meta("id", "") in ["together.invite", "together.game_page"]:
			b.visible = not sure           # the question is longer than its button was


# --- A role in full, and the host's sheet ---------------------------------------------------------------------

func open_role(seat: String) -> void:
	close_person()
	_role = seat
	var foot := _begin("role", "")
	var middle := _middle()
	var left := _scroll(middle)
	left.get_parent().size_flags_horizontal = Control.SIZE_FILL
	left.get_parent().custom_minimum_size.x = 300
	_box("others", left)
	_box("role", _scroll(middle))
	_foot_button(foot, "together.to_lobby", _to_lobby).grab_focus.call_deferred()
	_note_in(foot)
	var right: HBoxContainer = look.row(14)
	foot.add_child(right)
	_box("go", right)
	_fill_role()


func _fill_role() -> void:
	var v := _view
	var s: Dictionary = roles.named(v, _role)
	_parts.title[0].text = look.plain(s.name)
	_put("others", [v.seats, _role], func(box: Control) -> void: roles.page_left(box, v, s))
	_put("role", [s, v.may_pick, v.running, v.get("begun", false), roles.state()], func(box: Control) -> void: roles.page(box, v, s))
	_put("go", [s, v.may_pick, v.running, v.get("begun", false), roles.state()], func(box: Control) -> void: roles.page_foot(box, v, s))


func _to_lobby() -> void:
	_show_room()
	_fill_room()


func open_person(number: int) -> void:
	close_person()
	_person = number
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_over)
	var dim: ColorRect = look.shade(look.SHEET)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close_person())
	_over.add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.add_child(middle)
	var pane: PanelContainer = look.pane(32, look.ACCENT, Color(look.GLASS, 0.98))
	middle.add_child(pane)
	var all: VBoxContainer = look.column(0)
	pane.add_child(all)
	var body := _scroll(all)
	_box("person", body)
	all.add_child(look.gap(20))
	var close: Button = look.button(look.say("together.done"), true)
	_name(close, "done")
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(close_person)
	all.add_child(close)
	# The keys stay on the sheet, too.
	_all.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_fill_person()
	if _over != null:
		close.grab_focus()


func _fill_person() -> void:
	if _over == null:
		return
	var who := {}
	for p in _view.people:
		if p.number == _person:
			who = p
	if who.is_empty() or _view.running or _view.role != "host":
		close_person()
		return
	_put("person", [who, _view.seats, _view.can_remove, _removing, _view.eye], func(box: Control) -> void: roles.change(box, _view, who, _removing == _person))
	# As high as it needs, as long as that fits into the window.
	var scroll: ScrollContainer = _parts.person[0].get_parent()
	var need: Vector2 = _parts.person[0].get_combined_minimum_size()
	scroll.custom_minimum_size = Vector2(need.x + 12, minf(need.y, get_viewport().get_visible_rect().size.y - 260))


func close_person() -> void:
	if _over == null:
		return
	_over.queue_free()
	_over = null
	_parts.erase("person")
	_removing = -1
	_all.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	for b in _all.find_children("*", "Button", true, false):
		if b.get_meta("id", "") == "change%d" % _person:
			b.grab_focus()
			return
	_focus_first()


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
	if v.get("travels", false) and not v.running:
		box.add_child(look.paragraph(look.say("together.travels", {"title": v.title}), 5, 16, look.ACCENT))
		box.add_child(look.gap(14))
	var later: bool = v.role == "guest" and v.question.is_empty() and eye.comes_after_role(v, roles.shown(v))
	if v.role == "guest" and not later:
		eye.guest(box, v)
	if not v.get("saved", {}).is_empty() and not v.running:
		roles.saved(box, v)
	if not v.question.is_empty():
		_question(box, v.question)
	else:
		roles.told(box, v)
		if v.role == "host" and v.get("played", false):
			roles.turn(box, v)
		if v.role == "host":
			_advice(box, v)
		var s: Dictionary = roles.shown(v)
		if s.is_empty():
			box.add_child(look.paragraph(v.about, 6, 16, look.SOFT))
		else:
			roles.brief(box, v, s)
			if later:
				box.add_child(look.gap(18))
				eye.guest(box, v)
			if v.about != "":
				box.add_child(look.gap(18))
				box.add_child(look.heading(look.say("together.scenario"), look.FAINT))
				box.add_child(look.gap(3))
				box.add_child(look.paragraph(v.about, 3, 14, look.SOFT))
		if v.can_media:
			box.add_child(look.gap(10))
			_say_with(box, "together.without_media", look.SOFT, [["together.get_media", {"m": "get_media"}, false]])
	if v.role != "host":
		_advice(box, v)
	if not v.levels.is_empty():
		roles.level(box, v)
	if v.role == "host":
		eye.host(box, v)
	if v.role == "host" and not v.running and v.seats.size() > 1:
		roles.who_picks(box, v)
	_mods(box, v.mods)


# What becomes of a role without a player stands in its row already.
static func _is_in_row(a: Array) -> bool:
	return a[0] in ["together.advice.empty_ai", "together.advice.empty_leave_out", "together.advice.empty_other"]


func _advice(box: Control, v: Dictionary) -> void:
	if v.advice.all(_is_in_row):
		return
	box.add_child(look.gap(18 if v.role != "host" else 0))
	box.add_child(look.heading(look.say("together.advice"), look.WARN))
	box.add_child(look.gap(4))
	for a in v.advice.filter(func(a: Array) -> bool: return not _is_in_row(a)).slice(0, 5):
		box.add_child(look.paragraph(look.say(a[0], a[1]), 4, 14, look.INK))
		box.add_child(look.gap(4))
	box.add_child(look.gap(14 if v.role == "host" else 0))


func _question(box: Control, q: Dictionary) -> void:
	box.add_child(look.label(look.say("together.question." + q.state), 22, look.INK, 660))
	box.add_child(look.gap(6))
	box.add_child(look.label(q.title, 16, look.ACCENT, 520))
	var facts := PackedStringArray()
	if q.data > 0:
		facts.append(look.say("together.question.size", {"data": _size(q.data)}) if q.media == 0 else look.say("together.question.sizes", {"data": _size(q.data), "media": _size(q.media)}))
	if q.have != "":
		facts.append(look.say("together.question.other_version", {"mine": q.have, "theirs": q.version}) if q.version != "" else look.say("together.question.other_copy", {"mine": q.have}))
	if q.why != "":
		facts.append(look.say("together.question.why", {"why": q.why}))
	if not q.needs.is_empty():
		facts.append(look.say("together.question.needs", {"mods": ", ".join(q.needs)}))
	if q.state == "checking":
		facts.append(look.say("together.question.checking_help"))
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


# They stay in view however long the question above is.
func _answers(box: Control, q: Dictionary) -> void:
	if q.get("state", "") in ["offered", "no", "lost"]:
		box.add_child(look.gap(4))
		_answer(box, "together.get" if q.needs.is_empty() else "together.get_only", {"m": "get", "media": true, "to": q.print}, true)
		if q.media > 0:
			_answer(box, "together.get_without", {"m": "get", "media": false, "to": q.print})
		if q.state == "offered":
			_answer(box, "together.get_not", {"m": "get_not"})
	elif q.get("state", "") == "checking":
		box.add_child(look.gap(4))
		_answer(box, "together.get_not", {"m": "get_not"})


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
	close_person()
	_where = where
	for child in _all.get_children():
		_all.remove_child(child)
		child.queue_free()
	_parts = {}
	_write = null
	# In a lobby the title is the scenario's, so the line above says where one is.
	var top: HBoxContainer = look.head(look.say(title) if title != "" else "", look.say("together.over." + where) if where != "list" else "")
	var head: Label = top.get_meta("title")
	_all.add_child(top)
	var corner: Label = look.label("", 16, look.SOFT)
	corner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(corner)
	_parts["title"] = [head, null]
	_parts["corner"] = [corner, null]
	_all.add_child(look.gap(22))
	# In large text or another language, the last buttons go into a second row.
	var foot: HFlowContainer = look.flow(14)
	foot.last_wrap_alignment = FlowContainer.LAST_WRAP_ALIGNMENT_END
	_all.add_child(foot)
	return foot


func _middle() -> HBoxContainer:
	var made: HBoxContainer = look.row(48)
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_all.add_child(made)
	_all.add_child(look.gap(20))
	return made


func _scroll(into: Control) -> VBoxContainer:
	var scroll: ScrollContainer = look.scroll()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(scroll)
	var made: VBoxContainer = look.column(2)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(made)
	return made


# `below`: what stays in view under it while the rest scrolls, for its buttons.
func _side(into: Control, below := "") -> VBoxContainer:
	var pane: PanelContainer = look.pane(26)
	pane.custom_minimum_size.x = SIDE_WIDE
	into.add_child(pane)
	if below == "":
		return _scroll(pane)
	var both: VBoxContainer = look.column(0)
	pane.add_child(both)
	var made := _scroll(both)
	var foot: VBoxContainer = look.column(8)
	both.add_child(foot)
	_box(below, foot)
	return made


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
	for b in (_all if _over == null else _over).find_children("*", "Button", true, false):
		if not b.disabled and b.is_visible_in_tree():
			b.grab_focus()
			return


static func _name(what: Control, id: String) -> void:
	what.set_meta("id", id)


func _row(title: String, under: String, colour: Color, sign_ := "") -> Button:
	var made: Button = look.list_row()
	var both: VBoxContainer = look.two_lines(title, under + ("   ·   " + look.say("together.locked_short") if sign_ == "locked" else ""), colour)
	both.set_anchors_preset(Control.PRESET_FULL_RECT)
	both.offset_left = 16
	both.offset_right = -14
	made.add_child(both)
	return made


# On the press itself, because choosing a row builds the list anew between two clicks.
func _on_double(row: Button, does: Callable) -> void:
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
			does.call_deferred())


func _field(hint: String, most: int) -> LineEdit:
	return look.field(hint, most)


func _switch(key: String, on: bool, changed_: Callable, small := false) -> Button:
	var made: Button = look.chip("") if small else look.button("")
	_name(made, key)
	made.toggle_mode = true
	made.button_pressed = on
	var words := func(yes: bool) -> void:
		made.text = (("✓  " if yes else "") + look.say(key)).to_upper()
		if small:
			look.light_chip(made, yes)
	words.call(on)
	made.toggled.connect(func(yes: bool) -> void:
		words.call(yes)
		changed_.call(yes))
	return made


# A button that goes through a few choices.
func _turn(key: String, choices: Array, at: int, changed_: Callable) -> Button:
	var made: Button = look.chip(look.say(key + choices[at]) + "  ›")
	look.light_chip(made, at != 0)
	_name(made, key)
	var now := [at]
	made.pressed.connect(func() -> void:
		now[0] = (now[0] + 1) % choices.size()
		made.text = look.say(key + choices[now[0]]).to_upper() + "  ›"
		look.light_chip(made, now[0] != 0)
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
	_above = look.paragraph("", 3, 14, look.WARN)
	_above.hide()
	_all.add_child(_above)
	_all.move_child(foot, -1)
	_note.resized.connect(_fit_note)


# What went wrong has to be readable, also in a small window with large text.
func _fit_note() -> void:
	if _above == null or not is_instance_valid(_above):
		return
	var wide: float = _note.get_theme_font("font").get_string_size(_note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _note.get_theme_font_size("font_size")).x
	var fits := wide <= maxf(_note.size.x, 1.0) * 1.7           # two lines, which never fill up
	_above.visible = not fits and not _leaving
	_above.text = _note.text
	_above.add_theme_color_override("font_color", _note.get_theme_color("font_color"))
	_note.self_modulate.a = 1.0 if fits and not _leaving else 0.0      # it still keeps the others at the right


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
	if not visible or not event is InputEventKey or not event.pressed:
		return
	var at := get_viewport().gui_get_focus_owner()
	# As on the page: Enter on a row takes it.
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and at is Button and str(at.get_meta("id", "")).begins_with("row") and _where in ["list", "pick"]:
		get_viewport().set_input_as_handled()
		if not event.echo:
			if _where == "list":
				_join()
			else:
				_open()
		return
	if event.keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if at is LineEdit:
		_focus_first()
	elif _over != null:
		close_person()
	elif _where == "role":
		_to_lobby()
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
