extends VBoxContainer
## What happens by itself: the host makes triggers here in a few clicks, and sees, stops, sets off and changes those there are.
##
## Either a trigger is being made (`draft`, see gods_eye/quick.gd), and nothing else is shown, or there is the list.
## A blank of the sentence is filled right below it: from a few buttons, by writing, or by a click in the battle.

signal said(message: Dictionary)

const INSIDE := Color(0.075, 0.085, 0.1, 0.85)      # a shade lighter than the panel, also with strong contrast
const AROUND := [15, 30, 60, 120]            # metres
const TIMES := ["0:05", "0:15", "0:30", "1:00", "2:00", "5:00", "10:00"]
const AGAIN := [null, "0:10", "0:30", "1:00", "3:00"]
const HOW_MANY := [null, 2, 3, 5, 10]
const NUMBERS := [1, 2, 3, 5, 10, 20, 50]
## The usual conditions and steps (WHENS and THENS in quick.gd), as they stand on the screen.
const WHEN_GROUPS := {"units": ["sees", "shot_at", "half", "gone", "arrived", "low_ammo"], "else": ["enters", "later", "dead", "called", "done"]}
const THEN_GROUPS := {"units": ["attack", "move", "hold", "lie_in_wait", "fall_back", "search", "stop", "ai", "resupply"], "field": ["bring", "fire", "smoke"],
	"players": ["say", "card", "goal", "finish"], "course": ["wait", "end"]}
const FEW := 12                               # triggers in each list, before somebody asks for all
const ORDERS := ["attack", "move", "hold", "search", "patrol", "stop"]
const MOST := 60                             # rows of the list, and names to choose from
## Kinds of blanks that take a group, and whether a whole side will do.
const UNITS := {"group": false, "groups": false, "group_or_side": true, "who": true}
const NAMED := {"person": "people", "talk": "talks", "value": "values", "event": "events", "goal": "goals", "seat": "seats"}
## What a few clicks can't make: steps inside of steps, sums, and what needs an editor.
const NOT_HERE := ["steps", "condition", "conditions", "sum", "name", "path", "stage", "post", "own_step", "places", "anything", "yes_no"]
const NUMBERS_ONLY := ["show", "hide", "add", "ran_out"]
const NOT_ALONE := ["pick", "nearest"]        # they only find a group for the steps that follow

var kit: RefCounted
var hand: RefCounted
var look: RefCounted
var story                                    # gods_eye/live_story.gd, or null: says why a trigger waits
var quick: GDScript
var tell: RefCounted                         # story/tell.gd with the word list of quick.gd
var looks_at: Callable                       # where the middle of the view is: {"at": [x, z]}
var memory := {}                             # outlives this panel: half a trigger is still there after a look at the own team
var draft := {}                              # {} : none is being made
var editing := ""                            # the trigger that is being changed, or ""

var _spot := ""                              # the blank that is open: "do.0.place"
var _spot_kind := ""
var _asks := false                           # we wait for a click in the battle
var _more := ""                              # "when" or "do" while every word is offered, not only the usual ones
var _waits := false                          # for the answer to our action
var _why := ""
var _all: VBoxContainer
var _built = null
var _open := {}                              # triggers whose details are open
var _long := false                           # all of them, not only the first few
var _theirs := false                         # those of the scenario are shown as well
var _live := {}                              # name -> what changes in its row without building it anew
var _add: Button
var _spots := []                             # what the battle shows of the draft
var _names_one := false                      # somebody without a name gets one
var _called := ""                            # the name somebody just got, until they are there
var _called_for := ""                        # the blank they are meant for
var _goes_on := false                        # something was written, so Enter may lead on to the next button
var _had_keys := false                       # before the battle got them for a click
var _writes_in := ""                         # the blank that the field for writing belongs to


func _ready() -> void:
	look = kit.look
	add_theme_constant_override("separation", 0)
	tell.setup(quick.with_our_words(kit.words_list))
	tell.names = _name_of
	var scroll: ScrollContainer = look.scroll()
	add_child(scroll)
	_all = look.column(12)
	_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_all)


# Half a trigger from before the host looked after their team, if it's the same battle.
func _take_up_again(picture: Dictionary) -> void:
	var half = memory.get("draft")
	if not half is Array or not draft.is_empty():
		return
	memory.erase("draft")
	if half[2] <= picture.get("time", 0.0) and half[0].get("who", []).all(func(n: String) -> bool: return picture.get("groups", {}).has(n)):
		draft = half[0]
		editing = half[1]


func _exit_tree() -> void:
	if not draft.is_empty():
		memory["draft"] = [draft, editing, kit.picture.get("time", 0.0)]
	_show_spots([])


## With every picture. What is on the screen is built anew only if something in it is another.
func fill(picture: Dictionary) -> void:
	_forget_the_click()
	_take_up_again(picture)
	var now: Array
	if draft.is_empty():
		var rows := {}
		var events: Dictionary = picture.get("events", {})
		for n in events:
			var e: Dictionary = events[n]
			rows[n] = [e.get("name"), e.get("then")] + ([e.get("state"), e.get("runs"), e.get("why", "")] if _open.has(n) else [])     # `_refresh` does the rest
		now = [[_open.duplicate(), _theirs, _long], rows, hand.chosen.duplicate()]
	else:
		now = [[draft.duplicate(true), _spot, _more, _asks, _why], picture.get("groups", {}).keys() if UNITS.has(_spot_kind) else [], picture.get("goals", {}).keys() if _spot_kind == "goal" else [], hand.chosen.duplicate() if _spot_kind == "person" else [], _names_one]
	# What only the battle has changed waits until the mouse is let go. Otherwise the button under it would be another one.
	if now != _built and not (_built != null and now[0] == _built[0] and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		_built = now
		_show_spots(_marked().map(func(p: Array) -> Dictionary: return {"at": [p[0], p[1]], "radius": float(p[2]) if p.size() > 2 else 10.0, "says": _spot_name(p).left(1).to_upper() + _spot_name(p).substr(1)}))
		_build()
	_refresh()


# --- For the panel -------------------------------------------------------------------------------

## The host pressed "When something happens ..." on units, or on a place.
func begin(who: Array, at = null) -> void:
	_leave()
	if at is Array:
		draft = quick.empty(_about(who, at))
		draft.when = quick.when_of("enters", _about(who, at))
		draft.when.enters = [at[0], at[1], 30]
	fill(kit.picture)


func busy() -> bool:
	return not draft.is_empty()


## Escape: the open blank first, then the whole draft.
func step_back() -> bool:
	if draft.is_empty():
		return false
	if _spot != "" or _more != "":
		_close_blank()
	else:
		_leave()
	fill(kit.picture)
	return true


## The click that `pick` asked for.
func picked(at: Array, who: Array) -> void:
	_asks = false
	_goes_on = _had_keys
	if draft.is_empty() or _spot == "":
		return
	if UNITS.has(_spot_kind):
		if not who.is_empty():
			_fill_blank(who[0])
	elif _spot_kind == "place" and not who.is_empty() and _spot.begins_with("do.") and not _spot.ends_with(".at"):
		_fill_blank(quick.NEAR + who[0])       # a click on units means them, not the ground under them
	elif _spot_kind == "place" and at.size() == 2:
		var was = _value()
		var spot := [snappedf(at[0], 0.1), snappedf(at[1], 0.1)]
		# Units come in at a point. Everything else has a width.
		_fill_blank(spot if _spot.ends_with(".at") else spot + [was[2] if was is Array and was.size() > 2 else AROUND[1]])


## The mode's answer to what we asked for last.
func answered(message: Dictionary) -> void:
	if not _waits:
		return
	_waits = false
	if message.get("ok", false):
		_leave()
		_goes_on = false
	else:
		_why = str(message.get("why", ""))
	fill(kit.picture)


# --- The places of a draft, which the battle shows with the same numbers -------------------------

func _marked() -> Array:
	var out := []
	if not draft.is_empty():
		for entry in [draft.when] + draft.do:
			for v in entry.values():
				if v is Array and v.size() > 1 and not v[0] is String and not v in out:
					out.append(v)
	return out


func _spot_name(p: Array) -> String:
	var all := _marked()
	return look.say("eye.trigger.place") if all.size() < 2 else look.say("eye.trigger.place_number", {"number": all.find(p) + 1})


func _show_spots(now: Array) -> void:
	if now != _spots:
		_spots = now
		said.emit({"m": "spots", "of": now})


# --- Drafts --------------------------------------------------------------------------------------

func _about(who: Array, at = null) -> Dictionary:
	var sides: Array = kit.picture.get("sides", {}).keys()
	var players: String = kit.own_side()
	var against := func(side: String) -> String:
		for s in sides:
			if s != side:
				return s
		return side
	who = who.filter(func(n: String) -> bool: return kit.picture.get("groups", {}).has(n))
	# Without units the host most likely wants something for the players to run into.
	var own: String = kit.picture.groups[who[0]].side if not who.is_empty() else against.call(players)
	return {"who": who, "at": at, "own": own, "others": against.call(own), "players": players}


func _take(made: Dictionary) -> void:
	draft = made
	editing = ""
	_why = ""
	_more = ""
	_next_blank()


func _leave() -> void:
	draft = {}
	editing = ""
	_why = ""
	_waits = false
	_close_blank()


func _close_blank() -> void:
	if _asks and hand.held.get("a") == "pick":
		hand.take({})
	_asks = false
	_names_one = false
	_spot = ""
	_spot_kind = ""
	_more = ""


# Whoever put the click away with the right button doesn't want to be waited for.
func _forget_the_click() -> void:
	if _asks and hand.held.get("a") != "pick":
		_asks = false


# Leads from blank to blank, so that a ready-made trigger is a press, a click or two, and Add.
func _next_blank() -> void:
	_close_blank()
	for spot in quick.missing(draft):
		if spot.contains("."):
			return _open_blank(spot)


func _open_blank(spot: String) -> void:
	_close_blank()
	_spot = spot
	_spot_kind = _kind_of_spot(spot)
	# Of a place nothing is likelier than a click.
	if _spot_kind == "place" and _value() == null:
		_ask_for_click()


func _ask_for_click() -> void:
	# The keys go to the battle for this one place, and come back afterwards.
	var focus := get_viewport().gui_get_focus_owner()
	_had_keys = _had_keys or focus != null and is_ancestor_of(focus)
	_asks = true            # before the hand has it, because the panel is built anew then
	said.emit({"m": "pick", "kind": "unit" if UNITS.has(_spot_kind) else "point", "text": _click_what()})


# What the click is for, because a wave asks for two in a row.
func _click_what() -> String:
	if UNITS.has(_spot_kind):
		return look.say("eye.trigger.click_unit")
	var key := "eye.trigger.click." + _spot.get_slice(".", _spot.get_slice_count(".") - 1)
	var text: String = look.say(key)
	return text if text != key else look.say("eye.trigger.click_place")


func _entry(spot := _spot) -> Dictionary:
	var at := spot.split(".")
	if at[0] == "do":
		return draft.do[int(at[1])] if int(at[1]) < draft.do.size() else {}
	var entry = draft.when
	for key in at.slice(1, at.size() - 1):
		entry = entry[int(key)] if entry is Array else entry.get(key, {})
	return entry


func _value():
	return _entry().get(_spot.get_slice(".", _spot.get_slice_count(".") - 1))


func _kind_of_spot(spot: String) -> String:
	var part := "steps" if spot.begins_with("do.") else "conditions"
	var entry := _entry(spot)
	return tell.fields(tell.word_of(entry, part), part, entry).get(spot.get_slice(".", spot.get_slice_count(".") - 1), "text")


func _fill_blank(value, stay := false) -> void:
	var spot := _spot
	_entry()[spot.get_slice(".", spot.get_slice_count(".") - 1)] = [value] if _spot_kind == "groups" and value is String else value
	if spot.ends_with(".do"):                  # only "stop" needs no place
		if value == "stop":
			_entry().erase("place")
		elif not _entry().has("place"):
			_entry()["place"] = null
	if spot.begins_with("when."):
		quick.fit(draft, kit.picture.get("sides", {}).keys())
	_why = ""
	if not stay:
		_next_blank()
	fill(kit.picture)


func _submit() -> void:
	if not quick.missing(draft).is_empty() or _waits:
		return
	_close_blank()
	_waits = true
	said.emit({"m": "act", "action": quick.action(draft, kit.picture.get("groups", {}), editing, _led(), float(kit.picture.get("time", 0.0)))})


func _led() -> Array:
	return kit.picture.get("sides", {}).keys().filter(func(s: String) -> bool: return kit.picture.sides[s].get("led_by") == "players")


# --- What is on the screen -------------------------------------------------------------------------

func _build() -> void:
	# A choice can still come in after the battle and this panel are gone.
	if not is_inside_tree(): return
	var focus := get_viewport().gui_get_focus_owner()
	var id = focus.get_meta("id", "") if focus != null and is_ancestor_of(focus) else ""
	# The battle goes on while somebody writes. Half a text stays, although a unit was lost meanwhile.
	var half := [focus.text, focus.caret_column, _writes_in] if id == "write" else []
	kit.clear(_all)
	_live = {}
	_add = null
	if draft.is_empty():
		_build_new()
		_build_list()
	else:
		_build_draft()
	if not half.is_empty() and half[2] == _spot and get_viewport().gui_get_focus_owner() is LineEdit:
		var field: LineEdit = get_viewport().gui_get_focus_owner()
		field.text = half[0]
		field.caret_column = half[1]
	# Whoever goes through this with the keyboard stays where they were, unless the battle needs the keys for a place.
	elif not get_viewport().gui_get_focus_owner() is LineEdit and not _asks and (id != "" or _goes_on):
		_focus_near(id)
	_goes_on = false


# What had the keys may be gone, because it was pressed. Then what is likely next gets them.
func _focus_near(id: String) -> void:
	_had_keys = _asks      # whoever flies to the place first gets them back after it
	var all := _all.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return not b.disabled)
	var likely := [id, "where_i_look", "fill.", "when.", "add", ""]
	if draft.is_empty():
		likely = [id, "ready.", ""]
	if id == "":
		likely.pop_front()
	for wanted in likely:
		for b in all:
			var its := str(b.get_meta("id", ""))
			if its == wanted and wanted != "" or wanted == "" or wanted.ends_with(".") and its.begins_with(wanted) and (its != "when.other"):
				b.grab_focus()
				return


func _press_button(text: String, tip: String, id: String, done: Callable, on := false) -> Button:
	var b: Button = kit.button(text, tip, on)
	b.set_meta("id", id)
	b.pressed.connect(func() -> void:
		done.call()
		fill(kit.picture))
	return b


func _build_new() -> void:
	var who: Array = _about(hand.chosen).who
	var about := _about(who)
	var part: VBoxContainer = look.column(7)
	_all.add_child(part)
	part.add_child(look.group(look.say("eye.trigger.ready")))
	if not who.is_empty():
		part.add_child(look.paragraph(look.say("eye.trigger.for", {"who": kit.group_name(who[0])}) if who.size() == 1 else look.say("eye.trigger.for_each", {"count": who.size()}), 2, 13, look.SOFT))
	var row: HFlowContainer = look.flow(5)
	part.add_child(row)
	for id in quick.READY:
		if (quick.READY[id].needs == "who") != who.is_empty():
			row.add_child(_press_button(look.say("eye.trigger.ready." + id), look.say("eye.trigger.ready.%s.tip" % id), "ready." + id, func() -> void: _take(quick.ready_one(id, about))))
	if who.is_empty():
		part.add_child(look.paragraph(look.say("eye.trigger.choose_units"), 3, 13, look.FAINT))
	part.add_child(_press_button(look.say("eye.trigger.new"), look.say("eye.trigger.new.tip"), "new", func() -> void: _take(quick.empty(about))))


# --- A draft: a sentence with blanks ----------------------------------------------------------------

func _build_draft() -> void:
	var about := _about(draft.get("who", []) if not draft.get("who", []).is_empty() else hand.chosen)
	var when: VBoxContainer = look.column(7)
	_all.add_child(when)
	var head: HBoxContainer = look.row(6)
	when.add_child(head)
	var title: Label = look.group(look.say("eye.trigger.when"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if draft.when.is_empty():
		_offer(when, "when", about, WHEN_GROUPS, func(id: String) -> Dictionary: return quick.when_of(id, about))
	else:
		head.add_child(_small_button("✕", "eye.trigger.other_when", "when.other", func() -> void:
			draft.when = {}
			_close_blank()))
		_sentence(when, tell.condition(draft.when, "when"), "when.")
	if not draft.when.is_empty():
		var then: VBoxContainer = look.column(7)
		_all.add_child(then)
		then.add_child(look.group(look.say("eye.trigger.then")))
		for i in draft.do.size():
			var line: HBoxContainer = look.row(4)
			then.add_child(line)
			var words: VBoxContainer = look.column(6)
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(words)
			_sentence(words, tell.step(draft.do[i], "do.%d" % i), "do.%d." % i)
			var x := _small_button("✕", "eye.trigger.not_this", "do.%d.away" % i, func() -> void:
				draft.do.remove_at(i)
				_close_blank())
			x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			line.add_child(x)
		if draft.do.is_empty() or _more == "do":
			_offer(then, "do", about, THEN_GROUPS, func(id: String) -> Dictionary: return quick.then_of(id, about))
		elif _spot == "":
			then.add_child(_press_button(look.say("eye.trigger.and_then"), look.say("eye.trigger.and_then.tip"), "and_then", func() -> void: _more = "do"))
	if not draft.do.is_empty():
		var often: VBoxContainer = look.column(7)
		_all.add_child(often)
		often.add_child(look.group(look.say("eye.trigger.often")))
		often.add_child(kit.choice(AGAIN.map(func(t) -> Array: return [t, look.say("eye.trigger.once") if t == null else look.say("eye.trigger.again", {"time": t})]), draft.again, func(t) -> void:
			draft.again = t
			fill(kit.picture)))
		if draft.again != null:
			often.add_child(kit.choice(HOW_MANY.map(func(n) -> Array: return [n, look.say("eye.trigger.most.any") if n == null else look.say("eye.trigger.most", {"count": n})]), draft.get("most"), func(n) -> void:
				draft["most"] = n
				fill(kit.picture)))
		if draft.again != null and draft.do.any(func(step: Dictionary) -> bool: return step.has("bring") or step.has("send")):
			often.add_child(look.paragraph(look.say("eye.trigger.again_units"), 3, 13, look.FAINT))
		if quick.leads_players(draft, kit.picture.get("groups", {}), _led()):
			var whose: VBoxContainer = look.column(7)
			_all.add_child(whose)
			whose.add_child(look.group(look.say("eye.trigger.lead")))
			whose.add_child(kit.choice([[true, look.say("eye.trigger.lead.yes"), look.say("eye.trigger.lead.yes.tip")], [false, look.say("eye.trigger.lead.no"), look.say("eye.trigger.lead.no.tip")]], draft.get("lead", true), func(yes: bool) -> void:
				draft.lead = yes
				fill(kit.picture)))
	if _why != "":
		_all.add_child(look.paragraph(_why, 6, 14, look.WARN))
	var row: HFlowContainer = look.flow(6)
	_all.add_child(row)
	_add = _press_button(look.say("eye.trigger.add" if editing == "" else "eye.trigger.change_it"), "", "add", _submit, false)
	look.light_chip(_add, true)
	_add.disabled = not quick.missing(draft).is_empty()
	_add.tooltip_text = look.say("eye.trigger.blanks_left") if _add.disabled else look.say("eye.trigger.add.tip")
	row.add_child(_add)
	row.add_child(_press_button(look.say("eye.trigger.never_mind"), look.say("eye.trigger.never_mind.tip"), "leave", _leave))


func _small_button(text: String, tip: String, id: String, done: Callable) -> Button:
	var made := _press_button(text, look.say(tip), id, done)
	made.add_theme_font_size_override("font_size", look.px(11))
	return made


## The usual ones as buttons, and behind "More" everything the scenario editor knows, as far as a few blanks are enough.
func _offer(to: VBoxContainer, part: String, about: Dictionary, usual: Dictionary, make: Callable) -> void:
	var put := func(entry: Dictionary) -> void:
		if draft.get("who", []).is_empty():        # begun without units, which were chosen meanwhile
			draft["who"] = about.who
		if part == "when":
			draft.when = entry
			quick.fit(draft, kit.picture.get("sides", {}).keys())
		else:
			draft.do.append(entry)
		_next_blank()
	var row: HFlowContainer
	for title in usual:
		to.add_child(look.label(look.say("eye.trigger.group." + title), 13, look.FAINT))
		row = look.flow(5)
		to.add_child(row)
		for id in usual[title]:
			row.add_child(_press_button(look.say("eye.trigger.%s.%s" % [part, id]), "", "%s.%s" % [part, id], func() -> void: put.call(make.call(id))))
	if _more != part + ".all":
		row.add_child(_press_button(look.say("eye.trigger.more"), look.say("eye.trigger.more.tip"), part + ".more", func() -> void: _more = part + ".all"))
		return
	var words := "conditions" if part == "when" else "steps"
	var under := {}
	# Those above aren't offered twice. An order and handing over have more to them than the buttons there.
	var there: Array = (quick.WHENS if part == "when" else quick.THENS).values().map(func(entry: Dictionary) -> String: return entry.keys()[0])
	for word in tell.about_all(words):
		if word in there and not word in ["order", "owner"]:
			continue
		var told: Dictionary = tell.about(word, words)
		if word in NOT_ALONE or not _has_what_it_needs(word) or told.get("soon", false) or not told.has("menu") or not told.has("takes") or tell.needed(word, words).any(func(f: String) -> bool: return tell.fields(word, words)[f] in NOT_HERE) or told.has("one_of") and not "at_most" in told.one_of:
			continue
		under.get_or_add(str(told.get("under", "")), []).append(word)
	for title in under:
		to.add_child(look.label(title, 13, look.FAINT))
		var more: HFlowContainer = look.flow(5)
		to.add_child(more)
		for word in under[title]:
			more.add_child(_press_button(str(tell.about(word, words).menu), str(tell.about(word, words).get("says", "")).replace("`", ""), "%s.all.%s" % [part, word], func() -> void:
				var entry := {}
				for f in tell.needed(word, words):
					entry[f] = null
				if tell.about(word, words).has("one_of"):
					entry["at_most"] = null
				put.call(entry)))


## Words and blanks in lines, and below them what the open blank can be filled with.
func _sentence(to: VBoxContainer, told: Dictionary, own: String) -> void:
	var row: HFlowContainer = look.flow(4)
	row.add_theme_constant_override("v_separation", 5)
	to.add_child(row)
	for bit in told.bits:
		if bit.has("text"):
			for word in str(bit.text).split(" ", false):
				var l: Label = look.label(word, 15, look.SOFT)
				l.custom_minimum_size.y = look.px(26)
				l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				row.add_child(l)
			continue
		row.add_child(_chip(bit))
	if _spot.begins_with(own):
		var box: PanelContainer = look.pane(10, look.ACCENT, INSIDE)
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		to.add_child(box)
		var inside: VBoxContainer = look.column(7)
		box.add_child(inside)
		_fill_options(inside)


func _chip(bit: Dictionary) -> Button:
	var empty: bool = bit.value == null and not bit.has("usual")
	var made: Button = kit.button(_empty_text(bit.kind) if empty else _shown(bit), look.say("eye.trigger.blank.tip"))
	made.clip_text = false
	made.set_meta("id", "blank." + str(bit.spot))
	made.add_theme_font_size_override("font_size", look.px(14))
	var colour: Color = look.WARN if empty else look.ACCENT if not bit.kind in UNITS and bit.kind != "side" else _colour_of(bit.value)
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = look.box(Color(colour, 0.12 if state == "normal" else 0.22), 8, 3)
		box.set_border_width_all(2 if str(bit.spot) == _spot else 1)
		box.border_color = colour
		made.add_theme_stylebox_override(state, box)
	made.pressed.connect(func() -> void:
		if _spot == str(bit.spot):
			_close_blank()
		else:
			_open_blank(str(bit.spot))
		fill(kit.picture))
	return made


func _colour_of(value) -> Color:
	var side = value if kit.picture.get("sides", {}).has(value) else kit.picture.get("groups", {}).get(value, {}).get("side", "")
	if value is String and value == quick.THEM and not draft.get("who", []).is_empty():
		side = kit.picture.get("groups", {}).get(draft.who[0], {}).get("side", "")
	return kit.side_colour(side) if side != "" else look.ACCENT


func _empty_text(kind: String) -> String:
	var key := "map.blank." + kind
	var text: String = look.say(key)
	return look.say("eye.trigger.fill") if text == key else text


func _shown(bit: Dictionary) -> String:
	if bit.value is Array and bit.kind == "place" and bit.value.size() < 3:
		return _spot_name(bit.value)
	if bit.value is Array and bit.kind == "place":
		return look.say("eye.trigger.marked", {"place": _spot_name(bit.value), "metres": int(bit.value[2]) if bit.value.size() > 2 else AROUND[1]})
	if bit.value is String and bit.value == quick.THEM:
		return look.say("eye.trigger.each")
	return look.plain(tell.shown(bit).strip_edges(), 40)


# What people read for a name in a sentence. The mission's own names come from the mode's picture.
func _name_of(kind: String, value) -> String:
	if value is String:
		if kind != "text" and value.begins_with(quick.NEAR):
			return look.say("eye.trigger.near", {"who": kit.group_name(value.trim_prefix(quick.NEAR))})
		if kit.picture.get("groups", {}).has(value):
			return kit.group_name(value)
		if kit.picture.get("sides", {}).has(value):
			return kit.side_name(value)
		if kind in ["person", "who"] and story != null and story.people().has(value):
			return look.plain(story.people()[value].name, 40)
		if kind == "goal":
			return look.plain(kit.picture.get("goals", {}).get(value, {}).get("text", value), 40)
		if kind == "place":
			var p = kit.picture.get("places", {}).get(value, {})
			return look.say("eye.trigger.marked", {"place": look.say("eye.trigger.place"), "metres": int(p.get("radius", AROUND[1]))}) if value.begins_with("eye_") else look.plain(p.get("name", value.capitalize()), 40)
		if kind == "units" or kit.words_list.get("units", {}).has(value):
			return kit.kind_name(value.get_slice(":", 0))
		if kind == "order":
			return str(kit.words_list.get("orders", {}).get(value, {}).get("menu", value)).to_lower()
		if kind == "hearer" and value == "everyone":
			return look.say("eye.tell.everyone")
	return look.plain(str(value).replace("_", " ") if kind != "text" else "“%s”" % value, 60)


# --- Filling a blank --------------------------------------------------------------------------------

func _fill_options(to: VBoxContainer) -> void:
	var kind := _spot_kind
	var now = _value()
	if kind == "place":
		return _place_options(to, now)
	if _spot.ends_with(".send"):
		return _waiting_options(to, now)
	if UNITS.has(kind):
		return _unit_options(to, now, UNITS[kind])
	if kind == "units":
		return _kind_options(to, now)
	if kind in ["text", "number", "percent"] or kind == "time":
		return _written(to, kind, now)
	var of := []
	if kind.contains("|"):
		var part := "steps" if _spot.begins_with("do.") else "conditions"
		var says: Dictionary = tell.about(tell.word_of(_entry(), part), part).get("shown", {}).get(_spot.get_slice(".", _spot.get_slice_count(".") - 1), {})
		of = Array(kind.split("|")).map(func(v: String) -> Array: return [v, str(says.get(v, v)) if str(says.get(v, v)) != "" else v])
	elif kind == "side" or kind == "hearer":
		of = kit.picture.get("sides", {}).keys().map(func(s: String) -> Array: return [s, kit.side_name(s)])
		if kind == "hearer":
			of.push_front(["everyone", look.say("eye.tell.everyone")])
	elif kind == "order":
		of = ORDERS.map(func(o: String) -> Array: return [o, _name_of("order", o)])
	elif kind == "owner":
		var whose = _entry().get("owner")
		var them: Array = draft.get("who", []) if whose is String and whose == quick.THEM else [whose] if whose is String else []
		var theirs := them.all(func(n: String) -> bool: return kit.picture.get("groups", {}).get(n, {}).get("side") in _led())
		of = ["ai", "story", "player", "frozen"].filter(func(o: String) -> bool: return o != "player" or theirs).map(func(o: String) -> Array: return [o, look.say("eye.owner." + o), look.say("eye.owner.%s.tip" % o)])
	elif kind == "size":
		of = ["small", "medium", "large"].map(func(s: String) -> Array: return [s, look.say("eye.size." + s)])
	elif kind == "ending":
		of = [["won", look.say("eye.trigger.won")], ["lost", look.say("eye.trigger.lost")]]
	elif kind == "goal":
		var goals: Dictionary = kit.picture.get("goals", {})
		of = goals.keys().filter(func(g: String) -> bool: return not goals[g].get("state") in ["gone", "done", "failed"]).map(func(g: String) -> Array: return [g, _name_of("goal", g)])
	elif kind == "person":
		of = _people_here()
		if of.is_empty() or _names_one:
			return _name_somebody(to)
		to.add_child(_choices(of.slice(0, MOST), now, _fill_blank))
		to.add_child(_press_button(look.say("eye.trigger.name_one"), look.say("eye.trigger.name_one.tip"), "name_one", func() -> void: _names_one = true))
		return
	elif kind == "music":
		of = [["none", look.say("eye.trigger.silence")]] + _of_the_scenario("music").keys().map(func(n: String) -> Array: return [n, n.replace("_", " ")])
	elif kind in ["sound", "sound_or_all"]:
		of = ([["all", look.say("eye.trigger.all_sounds")]] if kind == "sound_or_all" else []) + _of_the_scenario("sounds").keys().map(func(n: String) -> Array: return [n, n.replace("_", " ")])
	elif NAMED.has(kind) and story != null:
		var all := _of_the_scenario(NAMED[kind])
		# Only numbers can be shown and added to.
		var numbers: bool = kind == "value" and NUMBERS_ONLY.any(func(w: String) -> bool: return _spot.ends_with("." + w))
		of = all.keys().filter(func(n: String) -> bool: return not numbers or all[n].get("type") == "number").map(func(n: String) -> Array: return [n, _name_of(kind, n)])
	elif kit.words_list.get(kind + "s") is Dictionary:
		of = kit.words_list[kind + "s"].keys().map(func(n: String) -> Array: return [n, n.replace("_", " ")])
	if of.is_empty():
		to.add_child(look.paragraph(look.say("eye.trigger.none_there"), 3, 13, look.WARN))
		return
	to.add_child(_choices(of.slice(0, MOST), now, _fill_blank))


# Music, sounds, and numbers that are counted, have to be in the scenario.
func _has_what_it_needs(word: String) -> bool:
	if word in ["music", "next_track", "music_loudness"]:
		return not _of_the_scenario("music").is_empty()
	if word in ["sound", "stop_sound"]:
		return not _of_the_scenario("sounds").is_empty()
	return not word in NUMBERS_ONLY or _of_the_scenario("values").values().any(func(v) -> bool: return v is Dictionary and v.get("type") == "number")


func _of_the_scenario(part: String) -> Dictionary:
	var all = story.scenario().get(part, {}) if story != null else {}
	return all if all is Dictionary else {}


# Units that the maker has planned, and that haven't come yet.
func _waiting_options(to: VBoxContainer, now) -> void:
	var there: Dictionary = story.waiting_groups() if story != null else {}
	if there.is_empty():
		to.add_child(look.paragraph(look.say("eye.trigger.nobody_waits"), 4, 13, look.WARN))
		return
	to.add_child(_choices(there.keys().slice(0, MOST).map(func(n: String) -> Array: return [n, there[n]]), now, _fill_blank))


# Those of the story who stand on the field. A voice on the radio can't fall.
func _people_here() -> Array:
	var people: Dictionary = story.people() if story != null else {}
	return people.keys().filter(func(n: String) -> bool: return people[n].here).map(func(n: String) -> Array: return [n, _name_of("person", n)])


# Somebody of the chosen unit becomes a person of the story, whom a trigger can wait for.
func _name_somebody(to: VBoxContainer) -> void:
	var who: Array = hand.chosen.slice(0, 1)
	if who.is_empty():
		to.add_child(look.paragraph(look.say("eye.trigger.name_whom"), 4, 13, look.ACCENT))
		return
	to.add_child(look.paragraph(look.say("eye.trigger.name_in", {"who": kit.group_name(who[0])}), 3, 13, look.FAINT))
	_written(to, "text", null, func(text: String) -> void:
		_names_one = false
		said.emit({"m": "act", "action": {"a": "person", "who": who, "name": text}})
		_called = text
		_called_for = _spot
		if not _take_called():
			fill(kit.picture))


# In a window without the battle, whoever just got a name is there a moment later. By then the player may be at another blank.
func _take_called() -> bool:
	if _called == "" or story == null:
		return false
	if _spot != _called_for:
		_called = ""
		return false
	var people: Dictionary = story.people()
	for n in people:
		if people[n].here and people[n].name == _called:
			_called = ""
			_fill_blank(n)
			return true
	return false


func _choices(of: Array, now, done: Callable) -> HFlowContainer:
	var made: HFlowContainer = kit.choice(of, now, done)
	for b in made.get_children():
		b.set_meta("id", "fill." + str(b.get_meta("value")))
		b.text = look.plain(b.text, 44)
	return made


func _click_button(to: VBoxContainer, what: String) -> void:
	to.add_child(_press_button(look.say(what), look.say(what + ".tip"), "pick", func() -> void:
		if _asks:
			_asks = false
			hand.take({})
		else:
			_ask_for_click(), _asks))
	if _asks:
		to.add_child(look.paragraph(_click_what(), 2, 13, look.ACCENT))


func _place_options(to: VBoxContainer, now) -> void:
	_click_button(to, "eye.trigger.on_map")
	# For whoever plays without a mouse, and for whoever is there already.
	var there: Dictionary = looks_at.call() if looks_at.is_valid() else {}
	if there.get("at") is Array:
		to.add_child(_press_button(look.say("eye.trigger.where_i_look"), look.say("eye.trigger.where_i_look.tip"), "where_i_look", func() -> void:
			var now_at: Dictionary = looks_at.call()
			if now_at.get("at") is Array:
				picked(now_at.at, [])))
	if now is Array and not _spot.ends_with(".at"):
		to.add_child(look.label(look.say("eye.trigger.how_wide"), 13, look.FAINT))
		to.add_child(_choices(AROUND.map(func(r: int) -> Array: return [r, "%d m" % r]), int(now[2]) if now.size() > 2 else AROUND[1], func(r: int) -> void: _fill_blank([now[0], now[1], r], true)))
	var of := []
	# Units come in at one point, so not where somebody moves about.
	var moves: Array = []
	if _spot.ends_with(".at"):
		var all: Dictionary = story.scenario().get("places", {}) if story != null else {}
		moves = all.keys().filter(func(n: String) -> bool: return all[n].has("around"))
		if draft.when.has("enters"):
			of.append(["$there", look.say("eye.trigger.there")])
	elif _spot.begins_with("do."):
		if draft.when.has("notices"):
			of.append(["$seen_at", look.say("eye.trigger.seen_at")])
		if draft.when.has("enters"):
			of.append(["$there", look.say("eye.trigger.there")])
		if quick.knows_where(draft.when, kit.picture.get("sides", {}).keys()):
			of.append(["$where_they_are", look.say("eye.trigger.where_they_are")])
	var places: Dictionary = kit.picture.get("places", {})
	for p in places:
		if not p.begins_with("eye_") and not p in moves and places[p].has("at") and of.size() < MOST:
			of.append([p, _name_of("place", p)])
	if not of.is_empty():
		to.add_child(_choices(of, now, _fill_blank))


func _unit_options(to: VBoxContainer, now, sides: bool) -> void:
	_click_button(to, "eye.trigger.on_unit")
	var of := []
	if draft.get("who", []).size() > 1:
		of.append([quick.THEM, look.say("eye.trigger.each_of", {"count": draft.who.size()})])
	if _spot.begins_with("do.") and draft.when.has("notices"):
		of.append(["$it", look.say("eye.trigger.who_saw")])
	if sides:
		for s in kit.picture.get("sides", {}):
			of.append([s, look.say("eye.trigger.anybody", {"side": kit.side_name(s)})])
	var groups: Dictionary = kit.picture.get("groups", {})
	# Those of the unit's own side first, then the others.
	var names: Array = hand.chosen.filter(func(n: String) -> bool: return groups.has(n))
	for side in kit.picture.get("sides", {}):
		names.append_array(kit.groups_of(side).filter(func(n: String) -> bool: return not n in names))
	if _spot_kind == "who":
		of.append_array(_people_here().slice(0, 12))
	for n in names.slice(0, 12):
		of.append([n, kit.group_name(n)])
	to.add_child(_choices(of, now, _fill_blank))


func _kind_options(to: VBoxContainer, now) -> void:
	var side := str(_entry().get("side", ""))
	var have: Array = now if now is Array else [now] if now != null else []
	var mine: HFlowContainer = look.flow(4)
	to.add_child(mine)
	for i in have.size():
		mine.add_child(_press_button("%s  ✕" % kit.kind_name(kit.kind_of([have[i]])), look.say("eye.trigger.not_this"), "have.%d" % i, func() -> void:
			var left := have.duplicate()
			left.remove_at(i)
			_entry()["bring"] = left if not left.is_empty() else null))
	to.add_child(look.label(look.say("eye.trigger.add_units"), 13, look.FAINT))
	var row: HFlowContainer = look.flow(4)
	to.add_child(row)
	for k in kit.kinds(side).slice(0, MOST):
		if k.off == "":
			row.add_child(_press_button(k.title, "", "kind." + k.unit, func() -> void:
				if have.size() < 12:
					_entry()["bring"] = have + [k.unit]))
	to.add_child(_press_button(look.say("eye.trigger.that_is_all"), "", "that_is_all", _next_blank))


func _written(to: VBoxContainer, kind: String, now, then := _fill_blank) -> void:
	var field: LineEdit = look.field(look.say("map.blank.write_%s" % ("number" if kind == "percent" else kind)), 200 if kind == "text" else 8)
	field.add_theme_font_size_override("font_size", look.px(14))
	field.text = str(now) if now != null else ""
	field.set_meta("id", "write")
	var wrong: Label = look.paragraph("", 2, 13, look.WARN)
	wrong.hide()
	var done := func(text: String) -> void:
		var value = read(kind, text)
		if value == null:
			wrong.text = look.say("map.blank.not_time" if kind == "time" else "map.blank.not_number") if kind != "text" else look.say("eye.trigger.write_something")
			wrong.show()
		else:
			get_viewport().gui_release_focus()
			_goes_on = true
			then.call(value)
	field.text_submitted.connect(done)
	to.add_child(field)
	to.add_child(wrong)
	if kind != "text":
		to.add_child(_choices((TIMES if kind == "time" else NUMBERS).map(func(v) -> Array: return [v, str(v)]), now, _fill_blank))
	var ok := _press_button(look.say("eye.trigger.ok"), "", "write.ok", func() -> void: pass)
	ok.pressed.connect(func() -> void: done.call(field.text))
	to.add_child(ok)
	_writes_in = _spot
	field.grab_focus()
	field.caret_column = field.text.length()
	field.select_all()                     # to write something else, or to go on with the arrow keys


## What somebody wrote, as a scenario has it, or null.
static func read(kind: String, text: String):
	text = text.strip_edges()
	if kind == "text":
		return text if text != "" else null
	if kind == "time":
		var parts := text.replace(".", ":").split(":")
		if parts.size() > 2 or not Array(parts).all(func(p: String) -> bool: return p.is_valid_int() and int(p) >= 0):
			return null
		var seconds := int(parts[-1]) + (int(parts[0]) * 60 if parts.size() == 2 else 0)
		return "%d:%02d" % [seconds / 60, seconds % 60] if seconds > 0 and seconds <= 6000 else null
	return int(text) if text.is_valid_int() and int(text) >= 0 else null


# --- The list ---------------------------------------------------------------------------------------

func _build_list() -> void:
	var events: Dictionary = kit.picture.get("events", {})
	var mine: Array = events.keys().filter(func(n: String) -> bool: return events[n].get("by_host", false))
	var theirs: Array = events.keys().filter(func(n: String) -> bool: return not events[n].get("by_host", false))
	mine.reverse()
	# Whoever chooses units wants to know what is waiting for them, also of the scenario's own.
	var about: Array = (mine + theirs).filter(func(n: String) -> bool: return hand.chosen.any(func(g: String) -> bool: return quick.names(_event_of(n, events[n]), g)))
	if not about.is_empty():
		var first: VBoxContainer = look.column(4)
		_all.add_child(first)
		first.add_child(look.group(look.say("eye.trigger.about")))
		_rows(first, about, events)
		mine = mine.filter(func(n: String) -> bool: return not n in about)
		theirs = theirs.filter(func(n: String) -> bool: return not n in about)
	var list: VBoxContainer = look.column(4)
	_all.add_child(list)
	if about.is_empty() or not mine.is_empty():
		list.add_child(look.group(look.say("eye.trigger.yours" if about.is_empty() else "eye.trigger.others")))
	if mine.is_empty() and about.is_empty():
		list.add_child(look.paragraph(look.say("eye.trigger.none"), 3, 13, look.FAINT))
	_rows(list, mine, events)
	if theirs.is_empty():
		return
	var other: VBoxContainer = look.column(4)
	_all.add_child(other)
	other.add_child(_press_button(look.say("eye.trigger.hide_theirs" if _theirs else "eye.trigger.show_theirs", {"count": theirs.size()}), look.say("eye.trigger.theirs.tip"), "theirs", func() -> void: _theirs = not _theirs))
	if _theirs:
		_rows(other, theirs, events)


# The first few, and the rest on request. Dozens of rows would hold up the battle each time the list changes.
func _rows(to: VBoxContainer, names: Array, events: Dictionary) -> void:
	for n in names if _long else names.slice(0, FEW):
		to.add_child(_row(n, events[n]))
	if names.size() > FEW:
		to.add_child(_press_button(look.say("eye.trigger.fewer") if _long else look.say("eye.trigger.all", {"count": names.size()}), "", "long", func() -> void: _long = not _long))


func _row(n: String, e: Dictionary) -> Control:
	var both: VBoxContainer = look.column(4)
	var made: Button = look.list_row(50.0)
	made.set_meta("id", "trigger." + n)
	made.tooltip_text = look.plain(_in_a_sentence(e), 400)
	if _open.has(n):
		look.choose_row(made, true)
	made.pressed.connect(func() -> void:
		var was := _open.has(n)
		_open.clear()                          # one at a time, or the list gets long
		if not was:
			_open[n] = true
		fill(kit.picture))
	both.add_child(made)
	var inside: VBoxContainer = look.column(1)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 10
	inside.offset_right = -8
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	made.add_child(inside)
	# Of what only waits for a time, it says more what will happen.
	var head := str(e.get("then" if _is_timer(e) else "when", ""))
	var first: Label = look.label(look.plain(head.left(1).to_upper() + head.substr(1), 200), 14, look.INK, 540)
	first.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inside.add_child(first)
	var second: Label = look.label("", 12, look.FAINT)
	second.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inside.add_child(second)
	_live[n] = {"state": second}
	if _open.has(n):
		both.add_child(_details(n, e))
	return both


static func _is_timer(e: Dictionary) -> bool:
	return str(e.get("when", "")).left(1).is_valid_int()


func _in_a_sentence(e: Dictionary) -> String:
	return look.say("eye.trigger.sentence_later" if _is_timer(e) else "eye.trigger.sentence", {"when": e.get("when", ""), "then": e.get("then", "")})


func _event_of(n: String, e: Dictionary):
	return e.event if e.has("event") else story.events_of_the_scenario().get(n) if story != null else null


func _details(n: String, e: Dictionary) -> Control:
	var box: PanelContainer = look.pane(10, Color.TRANSPARENT, INSIDE)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var all: VBoxContainer = look.column(6)
	box.add_child(all)
	all.add_child(look.paragraph(_in_a_sentence(e), 8, 14, look.SOFT))
	var why: VBoxContainer = look.column(3)
	all.add_child(why)
	_live[n]["why"] = why
	var row: HFlowContainer = look.flow(5)
	all.add_child(row)
	var act := func(action: Dictionary) -> Callable:
		return func() -> void: said.emit({"m": "act", "action": action})
	row.add_child(_press_button(look.say("eye.trigger.run"), look.say("eye.trigger.run.tip"), "run." + n, act.call({"a": "run", "event": n})))
	if e.get("state") == "running":
		row.add_child(_press_button(look.say("eye.trigger.stop"), look.say("eye.trigger.stop.tip"), "stop." + n, act.call({"a": "stop", "event": n})))
	if e.get("state") in ["off", "done"]:
		row.add_child(_press_button(look.say("eye.trigger.on"), look.say("eye.trigger.on.tip"), "on." + n, act.call({"a": "listen", "event": n, "on": true})))
	else:
		row.add_child(_press_button(look.say("eye.trigger.off"), look.say("eye.trigger.off.tip"), "off." + n, act.call({"a": "listen", "event": n, "on": false})))
	var there := _where(_event_of(n, e))
	if not there.is_empty():
		row.add_child(_press_button(look.say("eye.trigger.go"), look.say("eye.trigger.go.tip"), "go." + n, func() -> void: said.emit(there)))
	if e.get("by_host", false):
		if _can_change(e.get("event", {})):
			row.add_child(_press_button(look.say("eye.trigger.change"), look.say("eye.trigger.change.tip"), "change." + n, func() -> void:
				draft = quick.draft_of(e.event, story.scenario() if story != null else {}, float(kit.picture.get("time", 0.0)))
				editing = n
				_close_blank()))
			row.add_child(_press_button(look.say("eye.trigger.copy"), look.say("eye.trigger.copy.tip"), "copy." + n, func() -> void:
				_take(quick.draft_of(e.event, story.scenario() if story != null else {}, float(kit.picture.get("time", 0.0))))))
		row.add_child(_press_button(look.say("eye.trigger.away"), look.say("eye.trigger.away.tip"), "away." + n, act.call({"a": "trigger", "name": n, "event": null})))
	return box


# What leads the camera to where a trigger waits, or to where something will happen. {} if it's nowhere.
func _where(x) -> Dictionary:
	if x is String:
		var g = kit.picture.get("groups", {}).get(x)
		if g is Dictionary and g.get("at") is Array and g.get("men", 0) + g.get("vehicles", 0) > 0:
			return {"m": "go", "who": [x]}
		var p = kit.picture.get("places", {}).get(x)
		return {"m": "go", "at": [p.at[0], p.at[-1]]} if p is Dictionary and p.get("at") is Array and p.at.size() > 1 else {}
	if x is Dictionary:
		x = [x.get("when"), x.get("do")] if x.has("when") else x.values()
	for one in x if x is Array else []:
		var found := _where(one)
		if not found.is_empty():
			return found
	return {}


# Steps inside of steps have no place in one sentence.
static func _can_change(event: Dictionary) -> bool:
	return event.get("when") is Dictionary and event.get("do") is Array and not ["all", "any", "not"].any(func(w: String) -> bool: return event.when.has(w)) \
		and event.do.all(func(step) -> bool: return step is Dictionary and not step.values().any(func(v) -> bool: return v is Dictionary or v is Array and v.any(func(x) -> bool: return x is Dictionary)))


# What changes all the time, such as how long something still takes, goes into the rows that are there.
func _refresh() -> void:
	if _take_called():
		return
	var events: Dictionary = kit.picture.get("events", {})
	for n in _live:
		if not events.has(n):
			continue
		var e: Dictionary = events[n]
		var state := str(e.get("state", ""))
		var text: String = look.say("eye.trigger.state." + state)
		if state == "running" and float(e.get("left", 0.0)) > 0.0:
			text = look.say("eye.trigger.state.running_left", {"time": look.clock(e.left)})
		elif state in ["waiting", "resting"]:
			if float(e.get("left", 0.0)) > 0.0:
				text = look.say("eye.trigger.state.waiting_left", {"time": look.clock(e.left)})
			if int(e.get("runs", 0)) > 0:
				text = look.say("eye.trigger.state.ran" if not e.has("most") else "eye.trigger.state.ran_of", {"state": text, "count": int(e.runs), "most": int(e.get("most", 0))})
		var tone: Color = {"running": look.GOOD, "waiting": look.ACCENT, "resting": look.ACCENT, "off": look.WARN}.get(state, look.FAINT)
		_live[n].state.text = "%s  ·  %s" % [text, look.plain(e.get("when" if _is_timer(e) else "then", ""), 120)]
		_live[n].state.add_theme_color_override("font_color", tone)
		if _live[n].has("why"):
			_refresh_why(n, e)


func _refresh_why(n: String, e: Dictionary) -> void:
	var why: VBoxContainer = _live[n].why
	var lines := []
	# A time has its countdown above.
	if e.get("state") in ["waiting", "resting"] and story != null and not _is_timer(e):
		for c in story.why_not(n).slice(0, 8):
			var text := str(c.text)
			if c.get("have") is float or c.get("have") is int:
				text += "  (%s)" % (look.say("eye.trigger.have", {"have": roundi(c.have), "need": roundi(c.need)}) if c.get("need") is float or c.get("need") is int else str(roundi(c.have)))
			lines.append([("✓  " if c.met else "○  ") + text, look.GOOD if c.met else look.SOFT])
	if why.get_meta("lines", [null]) == lines:
		return
	why.set_meta("lines", lines)
	kit.clear(why)
	for l in lines:
		why.add_child(look.paragraph(l[0], 3, 13, l[1]))
