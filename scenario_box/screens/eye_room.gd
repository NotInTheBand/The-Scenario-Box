extends RefCounted
## Gods Eye View in the window for playing together: the host switches it on and picks what it may do, everybody else reads
## that before the match and says yes or no. Decides nothing: what is pressed goes out through `win.said`.

var look: RefCounted
var win: CanvasLayer                 # together.gd
var key_name := "F7"                 # the key for Gods Eye View


## The host's part of the page.
func host(box: Control, v: Dictionary) -> void:
	var eye: Dictionary = v.eye
	box.add_child(look.gap(18))
	box.add_child(look.heading(look.say("together.eye.title"), look.FAINT))
	box.add_child(look.gap(6))
	if eye.may.is_empty():
		box.add_child(look.paragraph(look.say("together.eye.not_here"), 6, 14, look.SOFT))
		return
	# What is switched on stands apart from what the others are asked: as long as nobody has it, nobody is asked.
	var wants: Array = eye.get("wants", eye.on)
	var on: bool = not wants.is_empty()
	if not v.running:
		var switch: HFlowContainer = look.flow()
		box.add_child(switch)
		for yes in [false, true]:
			_chip(switch, "eye_on" if yes else "eye_off", look.say("together.eye.on" if yes else "together.eye.off"), on == yes, eye.may if yes else [])
	box.add_child(look.gap(6))
	box.add_child(look.paragraph(look.say("together.eye.host_on" if on else "together.eye.host_off"), 6, 14, look.SOFT))
	if not on:
		return
	box.add_child(look.gap(8))
	if v.running:
		what(look, box, eye, eye.who.filter(func(w): return w.named) if eye.has("who") else [])
		return
	if eye.get("others_too", false):
		_who_has_it(box, eye)
	var parts: HFlowContainer = look.flow()
	box.add_child(parts)
	for p in eye.may:
		# The last one can't be taken out, because that is what "Off" is for.
		var next: Array = eye.may.filter(func(x): return x in wants and x != p or x == p and not p in wants)
		_chip(parts, "eye_" + p, look.say("together.eye.part." + p), p in wants, next + wants.filter(func(x): return x == "commander") if not next.is_empty() else wants).tooltip_text = look.say("together.eye.does." + p)
	if "units" in wants and "control" in wants:
		var led: bool = "commander" in wants
		_chip(parts, "eye_commander", look.say("together.eye.part.commander"), led, wants.filter(func(x): return x != "commander") + ([] if led else ["commander"])).tooltip_text = look.say("together.eye.does.commander")
		if led:
			box.add_child(look.gap(6))
			box.add_child(look.paragraph(look.say("together.eye.does.commander"), 6, 14, look.SOFT))
	limits(look, box, eye.get("who", []).filter(func(w): return w.named))
	# Somebody can lead the evening from above and leave all roles to the others.
	var me := {}
	for p in v.people:
		me = p if p.me else me
	if not me.is_empty() and not v.seats.is_empty():
		box.add_child(look.gap(10))
		box.add_child(look.paragraph(look.say("together.eye.and_you"), 6, 14, look.SOFT))
		box.add_child(look.gap(6))
		var you: HFlowContainer = look.flow()
		box.add_child(you)
		for only in [false, true]:
			var made: Button = look.chip(look.say("together.eye.only_above" if only else "together.eye.play_too"), (me.seat == "") == only)
			win._name(made, "eye_only" if only else "eye_play")
			made.pressed.connect(func() -> void:
				if (me.seat == "") != only:
					win.said.emit({"m": "cast", "do": "give", "number": me.number, "seat": ""} if only else {"m": "cast", "do": "keep", "number": me.number, "on": false}))
			you.add_child(made)
	var why_not := {"open": [], "no": [], "no_box": []}
	for m in eye.missing:
		why_not[m.why].append(m.name)
	for why in why_not:
		if not why_not[why].is_empty():
			box.add_child(look.gap(8))
			box.add_child(look.paragraph(look.say("together.eye.waits." + why, {"names": ", ".join(why_not[why])}), 6, 14, look.WARN))
	if not why_not.no.is_empty():
		for s in v.seats.filter(func(s): return s.get("above", false) and not s.free):
			box.add_child(look.gap(8))
			box.add_child(look.paragraph(look.say("together.above.no.host", {"who": s.who, "role": s.name}), 6, 14, look.WARN))
	if eye.missing.is_empty() and not eye.on.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.paragraph(look.say("together.eye.all_agree"), 6, 14, look.GOOD))


# Whom the host has given it, one name beside the other, and the roles that bring it along.
func _who_has_it(box: Control, eye: Dictionary) -> void:
	box.add_child(look.paragraph(look.say("together.eye.who"), 6, 14, look.SOFT))
	box.add_child(look.gap(6))
	var chips: HFlowContainer = look.flow()
	box.add_child(chips)
	for w in eye.who:
		_give(chips, "eye_who_%d" % w.number, called(look, w), w.named, {"number": w.number, "on": not w.named})
	var others: Array = eye.roles.filter(func(r): return not r.maker)
	var by_maker: Array = eye.roles.filter(func(r): return r.maker)
	if not by_maker.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.paragraph(look.say("together.eye.role_maker", {"roles": names(look, by_maker)}), 6, 14, look.SOFT))
	if not others.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.paragraph(look.say("together.eye.who_roles"), 6, 14, look.SOFT))
		box.add_child(look.gap(6))
		var roles_: HFlowContainer = look.flow()
		box.add_child(roles_)
		for r in others:
			_give(roles_, "eye_role_" + r.seat, look.plain(r.name, 40), r.on, {"seat": r.seat, "on": not r.on})
	var named: Array = eye.who.filter(func(w): return w.named)
	if named.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.paragraph(look.say("together.eye.nobody"), 6, 14, look.WARN))
	elif not only_host(eye):
		box.add_child(look.gap(8))
		_see(look, box, named)
	box.add_child(look.gap(12))
	box.add_child(look.paragraph(look.say("together.eye.what"), 6, 14, look.SOFT))
	box.add_child(look.gap(6))


func _give(into: Control, id: String, text: String, on: bool, about: Dictionary) -> void:
	var made: Button = look.chip(text, on)
	win._name(made, id)
	made.pressed.connect(func() -> void: win.said.emit({"m": "eye_who"}.merged(about)))
	into.add_child(made)


static func names(look_: RefCounted, of: Array) -> String:
	return ", ".join(of.map(func(x): return look_.plain(x.name, 40)))


## Somebody's name, and whether that is whoever sits here.
static func called(look_: RefCounted, w: Dictionary) -> String:
	return look_.say("together.eye.me", {"name": look_.plain(w.name, 40)}) if w.me else look_.plain(w.name, 40)


## Whether the question is only about the host, as it mostly is.
static func only_host(eye: Dictionary) -> bool:
	return eye.get("who", []).filter(func(w): return w.named).all(func(w): return w.host)


# Whoever plays against somebody and sees everybody, said in the colour of a warning.
static func _see(look_: RefCounted, box: Control, named: Array) -> void:
	for w in named.filter(func(w): return w.how in ["against", "above"] and not w.me):
		var role: String = look_.plain(str(w.get("role", "")), 40) if w.how == "above" else ""
		box.add_child(look_.paragraph(look_.say("together.eye.they_" + w.how + ("" if role == "" else ".role"), {"who": look_.plain(w.name, 40), "side": w.side_name, "role": role}), 6, 14, look_.WARN if w.how == "against" else look_.SOFT))


## Who would have it, for whoever has to agree: what each may do, if that isn't the same for all, and what matters about them.
## `of`: as `who` in the view of the lobby.
static func people(look_: RefCounted, box: Control, of: Array, all_parts := []) -> void:
	for w in of if all_parts.is_empty() or of.any(func(w): return w.parts != all_parts) else []:
		var text: String = look_.say("together.eye.one", {"name": called(look_, w), "parts": ", ".join(w.parts.map(func(p): return look_.say("together.eye.part." + p)))})
		box.add_child(look_.paragraph(text, 6, 15, look_.INK))
	_see(look_, box, of)


## All that would be possible: what those may do for whom the maker has set no limits, and then each of the others by themselves.
static func what(look_: RefCounted, box: Control, eye: Dictionary, named: Array) -> void:
	var free := named.filter(func(w): return w.get("limits") == null)
	if free.size() == named.size():
		if not only_host(eye):
			people(look_, box, named, eye.on)
			box.add_child(look_.gap(8))
		list(look_, box, eye.on)
		return
	_see(look_, box, named)
	box.add_child(look_.gap(8))
	if not free.is_empty():
		var parts: Array = eye.on.filter(func(p): return free.any(func(w): return p in w.parts))
		for w in free:
			box.add_child(look_.paragraph(look_.say("together.eye.one", {"name": called(look_, w), "parts": ", ".join(w.parts.map(func(p): return look_.say("together.eye.part." + p)))}), 6, 15, look_.INK))
		list(look_, box, parts)
	limits(look_, box, named)


## What each may do for whom the maker has set limits, and how much they have.
static func limits(look_: RefCounted, box: Control, named: Array) -> void:
	for w in named.filter(func(w): return w.get("limits") != null):
		box.add_child(look_.gap(6))
		box.add_child(look_.paragraph(look_.say("together.eye.limits.who" if not w.limits.is_empty() else "together.eye.limits.unread", {"name": called(look_, w), "parts": ", ".join(w.parts.map(func(p): return look_.say("together.eye.part." + p)))}), 6, 15, look_.INK))
		for d in w.limits.get("do", []):
			var text: String = look_.say("together.eye.limits.do." + d.do)
			if d.name == "" and d.do == "bring":
				text = look_.say("together.eye.limits.do.bring.some")
			elif d.name != "" and d.name != text:              # "Smoke: Smoke" says nothing more
				text = look_.say("together.eye.limits.named", {"name": look_.plain(d.name, 40), "what": text})
			for more in (["once"] if d.most == 1 else ["times"] if d.most >= 0 else []) + (["places"] if d.places else []):
				text = look_.say("together.eye.limits." + more, {"what": text, "n": d.most})
			_line(look_, box, text)
		if "commander" in w.parts:
			_line(look_, box, look_.say("together.eye.does.commander"))
		var have: Array = w.limits.get("have", []).map(func(h): return look_.say("together.eye.limits.back" if h.each > 0.0 else "together.eye.limits.have", {"name": look_.plain(h.name, 30), "n": h.start, "each": String.num(h.each, 1).trim_suffix(".0"), "most": h.most}))
		if not have.is_empty():
			box.add_child(look_.gap(4))
			box.add_child(look_.paragraph(look_.say("together.eye.limits", {"list": ", ".join(have)}), 6, 14, look_.INK))


## What the host does while none of those is there who should have it: only if the host isn't one of them.
static func instead(look_: RefCounted, box: Control, eye: Dictionary, host_name: String) -> void:
	if not only_host(eye) and not eye.who.any(func(w): return w.host and w.named):
		box.add_child(look_.gap(6))
		box.add_child(look_.paragraph(look_.say("together.eye.instead", {"host": host_name}), 6, 14, look_.SOFT))


## Whether the player here is the only one who has it, by a role that is about nothing else. Nobody asks them whether they want
## it without: they would take another role.
func is_all_mine(v: Dictionary) -> bool:
	var named: Array = v.eye.get("who", []).filter(func(w): return w.named)
	return named.size() == 1 and named[0].me and v.seats.any(func(s): return s.get("mine", false) and s.get("above", false))


## Then they read about the role first.
func comes_after_role(v: Dictionary, shown: Dictionary) -> bool:
	return shown.get("mine", false) and is_all_mine(v) and not v.eye.get("refused", false)


## What somebody who joined reads, above everything else.
func guest(box: Control, v: Dictionary) -> void:
	var eye: Dictionary = v.eye
	if eye.on.is_empty() or v.running or eye.in_match == "off":
		return
	var host_name := ""
	for p in v.people:
		if p.state == "host":
			host_name = p.name
	var they := not only_host(eye)
	var named: Array = eye.get("who", []).filter(func(w): return w.named)
	var others: Array = named.filter(func(w): return not w.me)
	var mine := {}
	for s in v.seats:
		mine = s if s.mine else mine
	var back: PanelContainer = look.told()
	box.add_child(back)
	box.add_child(look.gap(16))
	var all: VBoxContainer = look.column()
	back.add_child(all)
	all.add_child(look.heading(look.say("together.eye.title"), look.ACCENT))
	all.add_child(look.gap(4))
	if they and others.size() < named.size():
		# Whoever has it themselves isn't asked about it like about a stranger.
		var alone: bool = mine.get("only_above", mine.get("above", false))
		all.add_child(look.paragraph(look.say("together.above.yours" if alone else "together.above.yours.team", {"key": key_name}), 6, 16, look.INK))
		if eye.get("refused", false):
			all.add_child(look.gap(4))
			all.add_child(look.paragraph(look.say("together.above.no", {"role": look.plain(mine.name, 40)}) if alone else look.say("together.above.no.team"), 6, 14, look.WARN))
		elif eye.mine == "":
			all.add_child(look.gap(4))
			all.add_child(look.paragraph(look.say("together.above.first", {"key": key_name}), 6, 14, look.SOFT))
		all.add_child(look.gap(8))
	if eye.mine != "" and v.ready and not eye.holds:
		all.add_child(look.paragraph(look.say("together.eye.they_said_yes" if they and eye.mine == "yes" else "together.eye.said_" + eye.mine, {"host": host_name, "names": names(look, named)}), 6, 15, look.INK))
		return
	var own := they and others.size() < named.size()
	if own and others.is_empty():
		all.add_child(look.paragraph(look.say("together.above.you_can"), 6, 16, look.INK))
	else:
		all.add_child(look.paragraph(look.say(("together.eye.they_run" if they else "together.eye.runs") if eye.holds else "together.eye.they_would" if they else "together.eye.would", {"host": host_name, "names": names(look, others)}), 6, 16, look.INK))
	if eye.get("again", false) and not eye.holds:
		all.add_child(look.gap(4))
		all.add_child(look.paragraph(look.say("together.eye.again"), 6, 14, look.WARN))
	all.add_child(look.gap(6))
	what(look, all, eye, named)
	all.add_child(look.gap(6))
	if they:
		if not others.is_empty():
			all.add_child(look.paragraph(look.say("together.eye.they_see", {"names": names(look, others)}), 6, 14, look.SOFT))
		instead(look, all, eye, host_name)
	else:
		all.add_child(plays(look, eye, host_name))
	all.add_child(look.gap(6))
	all.add_child(look.paragraph(look.say("together.eye.stay_out" if eye.holds else "together.eye.your_word.own" if own else "together.eye.your_word", {"key": key_name}), 6, 14, look.SOFT))


## What matters most for fairness: whether the one above everybody also plays against somebody.
static func plays(look_: RefCounted, eye: Dictionary, host_name: String) -> Label:
	var how: String = eye.get("plays", {}).get("how", "with")
	var role := ""
	for w in eye.get("who", []):
		role = look_.plain(str(w.get("role", "")), 40) if w.host else role
	return look_.paragraph(look_.say({"against": "together.eye.against", "above": "together.eye.master" if role == "" else "together.eye.master.role"}.get(how, "together.eye.sees"), {"role": role, "host": host_name, "side": eye.get("plays", {}).get("side_name", "")}), 6, 14, look_.WARN if how == "against" else look_.SOFT)


## Said in a row beside the name of somebody.
func of_person(v: Dictionary, who: Dictionary) -> String:
	if not only_host(v.eye) and v.eye.who.any(func(w): return w.named and w.number == who.get("number")):
		return look.say("together.above.has")
	return look.say("together.eye.person_no") if not v.eye.on.is_empty() and who.get("eye", "") == "no" else ""


func _chip(into: Control, id: String, text: String, on: bool, next: Array) -> Button:
	var made: Button = look.chip(text, on)
	win._name(made, id)
	made.pressed.connect(func() -> void: win.said.emit({"m": "eye_parts", "parts": next}))
	into.add_child(made)
	return made


## An answer goes with the question that was on the screen.
static func to(message: Dictionary, eye: Dictionary) -> Dictionary:
	return message.merged({"to": eye.question}) if eye.has("question") else message


## What the host could do, one thing in each line.
static func list(look_: RefCounted, box: Control, parts: Array) -> void:
	for p in parts:
		_line(look_, box, look_.say("together.eye.does." + p))


static func _line(look_: RefCounted, box: Control, text: String) -> void:
	var line: HBoxContainer = look_.row(8)
	var dot: Label = look_.label("•", 14, look_.ACCENT)
	dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(dot)
	line.add_child(look_.paragraph(text, 6, 14, look_.INK))
	box.add_child(line)
