extends VBoxContainer
## The story by hand: words to the players, shells and smoke, a place to look at, and the goals.

signal said(message: Dictionary)

const EFFECTS := ["fire", "explode", "smoke", "look"]
const SIZES := ["small", "medium", "large"]

var kit: RefCounted
var hand: RefCounted

var to := "everyone"
var how := "card"
var size_ := "medium"
var text: LineEdit
var _words: VBoxContainer
var _first: Control                    # the words and all that belongs to them
var _priced := []                      # with limits: [button, action, entry]
var _effects: VBoxContainer
var _goals: VBoxContainer
var _keep: VBoxContainer
var _new_goal: LineEdit
var _goal_side := ""
var _others: Label                     # who doesn't get what is sent here
var _log: VBoxContainer
var _logged := []
var _title: LineEdit
var _send: Button
var _built := []


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	var look: RefCounted = kit.look
	var scroll: ScrollContainer = look.scroll()
	add_child(scroll)
	var all: VBoxContainer = look.column(14)
	all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(all)
	var first: VBoxContainer = look.column(7)
	all.add_child(first)
	_first = first
	first.add_child(look.group(look.say("eye.tell.title")))
	text = look.field(look.say("eye.tell.hint"), 200)
	text.add_theme_font_size_override("font_size", look.px(14))
	text.text_submitted.connect(func(_t: String) -> void: send())
	text.text_changed.connect(func(t: String) -> void: _send.disabled = t.strip_edges() == "")
	first.add_child(text)
	_others = look.paragraph("", 4, 13, look.WARN)
	first.add_child(_others)
	_words = look.column(7)
	first.add_child(_words)
	_send = kit.button(look.say("eye.tell.send"), look.say("eye.tell.send.tip"))
	_send.set_meta("id", "send")
	_send.disabled = true
	_send.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_send.pressed.connect(send)
	first.add_child(_send)
	_effects = look.column(7)
	all.add_child(_effects)
	_goals = look.column(7)
	all.add_child(_goals)
	_keep = look.column(7)
	all.add_child(_keep)
	_log = look.column(4)
	all.add_child(_log)


func fill(picture: Dictionary) -> void:
	_fill_others(picture)
	_fill_log(picture.get("log", []))
	_first.visible = kit.may("say")
	var goals: Dictionary = picture.get("goals", {}) if picture.get("goals") is Dictionary else {}
	var plain := {}
	for g in goals:
		plain[g] = [goals[g].get("text", g), goals[g].get("state", ""), goals[g].get("ends", {})]
	var held: Array = hand.held.get("steps", []) if hand.held.get("a") == "do" else []
	var now := [picture.get("sides", {}).keys(), picture.get("seats", {}), plain, held, picture.get("rights", {}), picture.get("off", {}), {} if kit.is_free() else kit.allowance.limits()]
	if now == _built:
		return _refresh_prices()
	_built = now.duplicate(true)
	_fill_words()
	_fill_effects(held)
	_fill_goals(plain)
	_fill_keep()
	_refresh_prices()


func _fill_words() -> void:
	var look: RefCounted = kit.look
	kit.clear(_words)
	var who := [["everyone", look.say("eye.tell.everyone")]]
	var seats: Dictionary = kit.picture.get("seats", {})
	# Sides that nobody plays hear nothing, so they aren't offered.
	var led := {}
	for s in seats:
		if seats[s].get("here", true):
			led[seats[s].get("side")] = true
	if led.size() > 1:
		for side in led:
			who.append([side, kit.side_name(str(side))])
	if seats.values().filter(func(s: Dictionary) -> bool: return s.get("here", true)).size() > 1:
		for s in seats:
			if seats[s].get("here", true):
				who.append([s, look.plain(seats[s].get("title", s), 24)])
	if not who.any(func(w: Array) -> bool: return w[0] == to):
		to = "everyone"
	if who.size() > 1:
		_words.add_child(kit.choice(who, to, func(now: String) -> void:
			to = now
			_fill_words()))
	_words.add_child(kit.choice([["card", look.say("eye.tell.card"), look.say("eye.tell.card.tip")], ["line", look.say("eye.tell.line"), look.say("eye.tell.line.tip")]], how, func(now: String) -> void:
		how = now
		_fill_words()))


func send() -> void:
	var words: String = text.text.strip_edges()
	if words == "":
		return
	hand.act({"a": "say", "text": words, "to": to, "how": how})
	text.clear()
	_send.disabled = true


func _fill_effects(held: Array) -> void:
	var look: RefCounted = kit.look
	kit.clear(_effects)
	_priced = []
	if not kit.is_free():
		return _fill_few_effects(held)
	_effects.add_child(look.group(look.say("eye.effects")))
	if kit.why_not("effects") != "":
		_effects.add_child(look.paragraph(kit.why_not("effects"), 4, 13, look.FAINT))
		return
	var row: HFlowContainer = look.flow(5)
	_effects.add_child(row)
	for what in EFFECTS:
		var on: bool = not held.is_empty() and held[0].has(what)
		var b: Button = kit.button(look.say("eye.effect." + what), look.say("eye.effect.%s.tip" % what), on)
		b.set_meta("id", "effect." + what)
		b.pressed.connect(func() -> void: hand.take({} if on else _effect(what)))
		row.add_child(b)
	_effects.add_child(kit.choice(SIZES.map(func(s: String) -> Array: return [s, look.say("eye.size." + s)]), size_, func(now: String) -> void:
		size_ = now
		for what in ["fire", "explode"]:
			if not held.is_empty() and held[0].has(what):
				hand.take(_effect(what))
		_fill_effects(held)))
	_effects.add_child(look.paragraph(look.say("eye.effects.about"), 3, 13, look.FAINT))


# With limits: only what the mission has, as its maker wants it, with the price and what is left.
func _fill_few_effects(held: Array) -> void:
	var look: RefCounted = kit.look
	var all: Array = kit.allowance.effects()
	if all.is_empty():
		return
	_effects.add_child(look.group(look.say("eye.effects")))
	for entry in all:
		var action: Dictionary = kit.allowance.to_hold(entry)
		var on: bool = not held.is_empty() and held == action.steps
		var b: Button = kit.button(action.title, "", on)
		b.set_meta("id", "limit." + entry)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(func() -> void:
			var why: String = kit.allowance.check(_somewhere(action)).why
			if why != "":
				hand.note.emit(why)
			else:
				hand.take({} if on else action))
		_effects.add_child(b)
		_priced.append([b, action, b.text, look.say("eye.effect.%s.tip" % action.steps[0].keys()[0])])
	_effects.add_child(look.paragraph(look.say("eye.limit.effects.about"), 3, 13, look.FAINT))


# The action with a point, which only matters for what it costs.
func _somewhere(action: Dictionary) -> Dictionary:
	var step: Dictionary = action.steps[0].duplicate()
	for key in step:
		if step[key] is String and step[key] == hand.HERE:
			step[key] = [0.0, 0.0]
	return {"a": "do", "steps": [step]}


# What runs down and runs out. Only words change, so no button goes away under the mouse.
func _refresh_prices() -> void:
	for p in _priced:
		var bill: Dictionary = kit.allowance.check(_somewhere(p[1]))
		var tag: String = kit.allowance.tag_of(bill)
		var text: String = p[2] + ("   " + tag if tag != "" else "")
		if p[0].text != text:
			p[0].text = text
		p[0].tooltip_text = bill.why if bill.why != "" else p[3]
		p[0].add_theme_color_override("font_color", kit.look.FAINT if bill.why != "" else kit.look.INK)
	if not kit.is_free() and kit.may("say"):
		var tag: String = kit.allowance.tag({"a": "say", "text": ""})
		_send.text = kit.look.say("eye.tell.send") + ("   " + tag if tag != "" else "")


func _effect(what: String) -> Dictionary:
	var step := {what: hand.HERE}
	if what in ["fire", "explode"]:
		step["size"] = size_
	return {"a": "do", "steps": [step], "title": kit.look.say("eye.effect." + what)}


func _fill_goals(goals: Dictionary) -> void:
	var look: RefCounted = kit.look
	var written := _new_goal.text if _new_goal != null else ""
	var writing := _new_goal != null and _new_goal.has_focus()
	kit.clear(_goals)
	_new_goal = null
	var can_add: bool = kit.actions.has("goal") and kit.why_not("messages") == "" and kit.may("goal")
	if goals.is_empty() and not can_add:
		return
	_goals.add_child(look.group(look.say("eye.goals")))
	for g in goals:
		var state := str(goals[g][1])
		if state == "gone":
			continue
		_goals.add_child(look.paragraph(goals[g][0], 3, 14, look.INK if state == "open" else look.SOFT, 520))
		var row: HFlowContainer = look.flow(5)
		_goals.add_child(row)
		if state in ["done", "failed"]:
			row.add_child(look.label(look.say("eye.goal." + state), 13, look.GOOD if state == "done" else look.WARN))
			continue
		if not kit.is_free():
			continue
		for step: String in (["finish", "fail"] if state == "open" else ["start"]):
			var b: Button = kit.button(look.say("eye.goal." + step), look.say("eye.goal.%s.tip" % step))
			b.set_meta("id", "%s.%s" % [step, g])
			var ends := str(goals[g][2].get(step, "")) if goals[g].size() > 2 else ""
			var go := func() -> void: hand.act({"a": "do", "steps": [{step: g}]})
			b.pressed.connect(func() -> void:
				if step == "start":
					go.call()
				else:
					kit.sure(b, look.say("eye.goal.ends." + ends if ends != "" else "eye.sure"), go))
			row.add_child(b)
	if can_add:
		_add_goal_line(written, writing)


# A goal that wasn't in the scenario. The host decides when it is done.
func _add_goal_line(written: String, writing: bool) -> void:
	var look: RefCounted = kit.look
	_new_goal = look.field(look.say("eye.goal.new.hint"), 120)
	_new_goal.add_theme_font_size_override("font_size", look.px(14))
	_new_goal.text = written
	_goals.add_child(_new_goal)
	var sides := {}
	for s in kit.picture.get("seats", {}).values():
		sides[str(s.get("side", ""))] = true
	if not sides.has(_goal_side):
		_goal_side = kit.own_side()
	if sides.size() > 1:
		_goals.add_child(kit.choice(sides.keys().map(func(s: String) -> Array: return [s, kit.side_name(s)]), _goal_side, func(now: String) -> void:
			_goal_side = now
			_built = []))
	var b: Button = kit.button(look.say("eye.goal.new"), look.say("eye.goal.new.tip"))
	b.set_meta("id", "goal.new")
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.disabled = written.strip_edges() == ""
	_goals.add_child(b)
	var add := func(_text := "") -> void:
		var words: String = _new_goal.text.strip_edges()
		if words != "":
			hand.act({"a": "goal", "goal": {"text": words, "side": _goal_side, "do": "story"}})
			_new_goal.clear()
			b.disabled = true
	_new_goal.text_changed.connect(func(t: String) -> void: b.disabled = t.strip_edges() == "")
	_new_goal.text_submitted.connect(add)
	b.pressed.connect(add)
	if writing:
		_new_goal.grab_focus()
		_new_goal.caret_column = written.length()


# With others in the battle: who doesn't see messages, or gets them late.
func _fill_others(picture: Dictionary) -> void:
	var look: RefCounted = kit.look
	var others = picture.get("others")
	var late: Array = others.get("late", []) if others is Dictionary else []
	var out := PackedStringArray()
	if picture.get("skirmish", false) and not picture.get("alone", false):
		out.append(look.say("eye.tell.only_box"))
	if not late.is_empty():
		out.append(look.say("eye.tell.late", {"who": ", ".join(PackedStringArray(late.slice(0, 5).map(func(n) -> String: return look.plain(n, 24))))}))
	_others.text = " ".join(out)
	_others.visible = not out.is_empty()


# What was changed from here, the newest first.
func _fill_log(all) -> void:
	var now: Array = all.slice(-8) if all is Array else []
	if now == _logged:
		return
	_logged = now.duplicate(true)
	var look: RefCounted = kit.look
	kit.clear(_log)
	if now.is_empty():
		return
	_log.add_child(look.group(look.say("eye.log")))
	now.reverse()
	for x in now:
		_log.add_child(look.paragraph("%s  %s" % [look.clock(float(x.get("t", 0.0))), kit.told(str(x.get("text", "")))], 2, 13, look.SOFT))


# What was built here can become a scenario of the host's own.
func _fill_keep() -> void:
	var look: RefCounted = kit.look
	if kit.picture.get("off", {}).has("keep"):
		return kit.clear(_keep)
	if _keep.get_child_count() > 0:
		return                         # a name may be half written
	_keep.add_child(look.group(look.say("eye.keep")))
	_title = look.field(look.say("eye.keep.hint"), 60)
	_title.add_theme_font_size_override("font_size", look.px(14))
	_keep.add_child(_title)
	var row: HFlowContainer = look.flow(5)
	_keep.add_child(row)
	for how_ in ["start", "now"]:
		var b: Button = kit.button(look.say("eye.keep." + how_), look.say("eye.keep.%s.tip" % how_))
		b.set_meta("id", "keep." + how_)
		b.pressed.connect(func() -> void: hand.act({"a": "keep", "how": how_, "title": _title.text.strip_edges()}))
		row.add_child(b)
	_keep.add_child(look.paragraph(look.say("eye.keep.about"), 3, 13, look.FAINT))
