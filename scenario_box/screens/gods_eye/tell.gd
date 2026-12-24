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
var _effects: VBoxContainer
var _goals: VBoxContainer
var _keep: VBoxContainer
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
	first.add_child(look.group(look.say("eye.tell.title")))
	text = look.field(look.say("eye.tell.hint"), 200)
	text.add_theme_font_size_override("font_size", look.px(14))
	text.text_submitted.connect(func(_t: String) -> void: send())
	text.text_changed.connect(func(t: String) -> void: _send.disabled = t.strip_edges() == "")
	first.add_child(text)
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


func fill(picture: Dictionary) -> void:
	var goals: Dictionary = picture.get("goals", {}) if picture.get("goals") is Dictionary else {}
	var plain := {}
	for g in goals:
		plain[g] = [goals[g].get("text", g), goals[g].get("state", "")]
	var held: Array = hand.held.get("steps", []) if hand.held.get("a") == "do" else []
	var now := [picture.get("sides", {}).keys(), picture.get("seats", {}), plain, held, picture.get("rights", {}), picture.get("off", {})]
	if now == _built:
		return
	_built = now.duplicate(true)
	_fill_words()
	_fill_effects(held)
	_fill_goals(plain)
	_fill_keep()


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
	if seats.size() > 1:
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


func _effect(what: String) -> Dictionary:
	var step := {what: hand.HERE}
	if what in ["fire", "explode"]:
		step["size"] = size_
	return {"a": "do", "steps": [step], "title": kit.look.say("eye.effect." + what)}


func _fill_goals(goals: Dictionary) -> void:
	var look: RefCounted = kit.look
	kit.clear(_goals)
	if goals.is_empty():
		return
	_goals.add_child(look.group(look.say("eye.goals")))
	for g in goals:
		var state := str(goals[g][1])
		_goals.add_child(look.paragraph(goals[g][0], 3, 14, look.INK if state == "open" else look.SOFT, 520))
		var row: HFlowContainer = look.flow(5)
		_goals.add_child(row)
		if state in ["done", "failed"]:
			row.add_child(look.label(look.say("eye.goal." + state), 13, look.GOOD if state == "done" else look.WARN))
			continue
		for step in (["finish", "fail"] if state == "open" else ["start"]):
			var b: Button = kit.button(look.say("eye.goal." + step), look.say("eye.goal.%s.tip" % step))
			b.set_meta("id", "%s.%s" % [step, g])
			var go := func() -> void: hand.act({"a": "do", "steps": [{step: g}]})
			b.pressed.connect(func() -> void:
				if step == "start":
					go.call()
				else:
					kit.sure(b, look.say("eye.sure"), go))
			row.add_child(b)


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
