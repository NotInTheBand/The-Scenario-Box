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
	var on: bool = not eye.on.is_empty()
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
		list(look, box, eye.on)
		return
	var parts: HFlowContainer = look.flow()
	box.add_child(parts)
	for p in eye.may:
		# The last one can't be taken out, because that is what "Off" is for.
		var next: Array = eye.may.filter(func(x): return x in eye.on and x != p or x == p and not p in eye.on)
		_chip(parts, "eye_" + p, look.say("together.eye.part." + p), p in eye.on, next + eye.on.filter(func(x): return x == "commander") if not next.is_empty() else eye.on).tooltip_text = look.say("together.eye.does." + p)
	if "units" in eye.on and "control" in eye.on:
		var led: bool = "commander" in eye.on
		_chip(parts, "eye_commander", look.say("together.eye.part.commander"), led, eye.on.filter(func(x): return x != "commander") + ([] if led else ["commander"])).tooltip_text = look.say("together.eye.does.commander")
		if led:
			box.add_child(look.gap(6))
			box.add_child(look.paragraph(look.say("together.eye.does.commander"), 6, 14, look.SOFT))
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
	var names := {"open": [], "no": [], "no_box": []}
	for m in eye.missing:
		names[m.why].append(m.name)
	for why in names:
		if not names[why].is_empty():
			box.add_child(look.gap(8))
			box.add_child(look.paragraph(look.say("together.eye.waits." + why, {"names": ", ".join(names[why])}), 6, 14, look.WARN))
	if eye.missing.is_empty():
		box.add_child(look.gap(8))
		box.add_child(look.paragraph(look.say("together.eye.all_agree"), 6, 14, look.GOOD))


## What somebody who joined reads, above everything else.
func guest(box: Control, v: Dictionary) -> void:
	var eye: Dictionary = v.eye
	if eye.on.is_empty() or v.running or eye.in_match == "off":
		return
	var host_name := ""
	for p in v.people:
		if p.state == "host":
			host_name = p.name
	var back: PanelContainer = look.told()
	box.add_child(back)
	box.add_child(look.gap(16))
	var all: VBoxContainer = look.column()
	back.add_child(all)
	all.add_child(look.heading(look.say("together.eye.title"), look.ACCENT))
	all.add_child(look.gap(4))
	if eye.mine != "" and v.ready and not eye.holds:
		all.add_child(look.paragraph(look.say("together.eye.said_" + eye.mine, {"host": host_name}), 6, 15, look.INK))
		return
	all.add_child(look.paragraph(look.say("together.eye.runs" if eye.holds else "together.eye.would", {"host": host_name}), 6, 16, look.INK))
	if eye.get("again", false) and not eye.holds:
		all.add_child(look.gap(4))
		all.add_child(look.paragraph(look.say("together.eye.again"), 6, 14, look.WARN))
	all.add_child(look.gap(6))
	list(look, all, eye.on)
	all.add_child(look.gap(6))
	all.add_child(plays(look, eye, host_name))
	all.add_child(look.gap(6))
	all.add_child(look.paragraph(look.say("together.eye.stay_out" if eye.holds else "together.eye.your_word", {"key": key_name}), 6, 14, look.SOFT))


## What matters most for fairness: whether the one above everybody also plays against somebody.
static func plays(look_: RefCounted, eye: Dictionary, host_name: String) -> Label:
	var how: String = eye.get("plays", {}).get("how", "with")
	return look_.paragraph(look_.say({"against": "together.eye.against", "above": "together.eye.master"}.get(how, "together.eye.sees"), {"host": host_name, "side": eye.get("plays", {}).get("side_name", "")}), 6, 14, look_.WARN if how == "against" else look_.SOFT)


## Said in a row beside the name of somebody.
func of_person(v: Dictionary, who: Dictionary) -> String:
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
		var line: HBoxContainer = look_.row(8)
		var dot: Label = look_.label("•", 14, look_.ACCENT)
		dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(dot)
		line.add_child(look_.paragraph(look_.say("together.eye.does." + p), 6, 14, look_.INK))
		box.add_child(line)
