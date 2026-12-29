extends PanelContainer
## What is known about the chosen ones and what can be done with them: who leads them, whether players may, copy, heal, remove.
## It is only there while something is chosen.

signal said(message: Dictionary)
signal reaches                         # it became higher or lower
signal when_something(who: Array)      # the host wants a trigger for these

const OWNERS := ["player", "ai", "story", "frozen"]
const MOST_QUEUED := 6                  # waiting orders that are named one by one
const SKILLS := ["green", "trained", "seasoned", "veteran", "elite"]
const MANY_MEN := 24                   # removing more than this asks first

var kit: RefCounted
var hand: RefCounted
var away := false                      # the host hides the panels

var _all: VBoxContainer
var _built := []
var _strength: Label
var _doing: VBoxContainer
var _was := []
var _remove: Button
var _name: LineEdit                    # while a group can be given a name
var _person: LineEdit                  # and one of its men
var _killer: Button
var _more := false                     # skill, name and the like are open
var _priced := []                      # with limits: [button, action, its words, its tip]


func _ready() -> void:
	var none := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", none)
	var sheet: PanelContainer = kit.sheet(kit.look.ACCENT)
	sheet.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(sheet)
	var scroll: ScrollContainer = kit.look.scroll()
	sheet.add_child(scroll)
	_all = kit.look.column(9)
	_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_all)
	# As high as what is in it, and no higher than the window. Below it the battle can be seen and clicked.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fit := func() -> void: scroll.custom_minimum_size.y = minf(_all.get_combined_minimum_size().y, size.y - 28.0)
	_all.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	resized.connect(fit, CONNECT_DEFERRED)
	_all.minimum_size_changed.connect(func() -> void: reaches.emit())
	visibility_changed.connect(func() -> void: reaches.emit())
	hide()


## How far down it reaches, in the window.
func lowest() -> float:
	return position.y + minf(_all.get_combined_minimum_size().y + 28.0, size.y) if visible else 0.0


func fill(picture: Dictionary) -> void:
	var all: Dictionary = picture.get("groups", {})
	var who: Array = hand.chosen
	visible = not who.is_empty() and not away
	if not visible:
		_built = []
		return
	var groups: Array = who.map(func(n: String) -> Dictionary: return all.get(n, {}))
	var now := [who.duplicate(), groups.map(func(g: Dictionary) -> Array: return [g.get("side"), g.get("title"), g.get("units"), g.get("owner"), g.get("players", true), g.get("seat"), int(g.get("hurt", 0)) > 0, int(g.get("men", 0)) < int(g.get("men_at_start", 0)), int(g.get("vehicles", 0)) < int(g.get("vehicles_at_start", 0)), g.get("skill"), g.get("safe"), g.get("people")]), _more, kit.is_free(),
		picture.get("seats", {}), picture.get("rights", {}), picture.get("off", {})]
	# Whoever is writing a name isn't interrupted because somebody was hit meanwhile.
	var writes: bool = [_name, _person].any(func(f) -> bool: return is_instance_valid(f) and f.has_focus()) and not _built.is_empty() and _built[0] == who
	if now != _built and not writes and not kit.is_pressed(self):
		_built = now.duplicate(true)
		_was = []
		_build(groups)
	_refresh(groups)


# The value all of them have, or null.
static func shared(groups: Array, key: String, otherwise = null):
	var first = groups[0].get(key, otherwise)
	return first if groups.all(func(g: Dictionary) -> bool: return g.get(key, otherwise) == first) else null


func _build(groups: Array) -> void:
	var look: RefCounted = kit.look
	var who: Array = hand.chosen
	kit.clear(_all)
	_priced = []
	var side = shared(groups, "side")
	var head: HBoxContainer = look.row(10)
	_all.add_child(head)
	var title: String = kit.group_name(who[0]) if who.size() == 1 else look.say("eye.chosen.groups", {"count": who.size()})
	if who[0].begins_with("#") and who.size() == 1:
		title = look.say("eye.chosen.one_man")
	head.add_child(kit.unit_sign(kit.kind_of(groups[0].get("units")) if who.size() == 1 else "", kit.side_colour(str(side)) if side != null else look.SOFT, 22, str(side) if side != null else ""))
	head.add_child(look.paragraph(title, 2, 18, look.INK, 640))
	_strength = look.paragraph("", 3, 14, look.SOFT)
	_all.add_child(_strength)
	if side == null and hand.chosen_sides().size() > 1:
		var only: HFlowContainer = look.flow(4)
		_all.add_child(look.label(look.say("eye.chosen.both_sides"), 13, look.WARN))
		_all.add_child(only)
		for s in hand.chosen_sides():
			var b: Button = kit.button(look.say("eye.chosen.only", {"side": kit.side_name(s)}))
			b.set_meta("id", "only." + s)
			b.pressed.connect(func() -> void: hand.choose(hand.chosen.filter(func(n: String) -> bool: return kit.picture.groups.get(n, {}).get("side") == s)))
			only.add_child(b)
	_all.add_child(look.rule())
	_doing = look.column(4)
	_all.add_child(_doing)
	_build_control(groups, side)
	_build_units(groups)


func _build_control(groups: Array, side) -> void:
	if not kit.may("own"):
		return
	var look: RefCounted = kit.look
	_all.add_child(look.rule())
	var why: String = kit.why_not("control")
	if why != "":
		return _all.add_child(look.paragraph(why, 4, 13, look.FAINT))
	_all.add_child(look.heading(look.say("eye.chosen.led_by")))
	var owners := OWNERS.filter(func(o: String) -> bool: return o != "player" or kit.is_led(str(side)))
	_all.add_child(kit.choice(owners.map(func(o: String) -> Array: return [o, look.say("eye.owner." + o), look.say("eye.owner.%s.tip" % o)]), shared(groups, "owner", "story"), func(to: String) -> void:
		hand.act({"a": "own", "who": hand.chosen.duplicate(), "owner": to})))
	if kit.is_led(str(side)):
		_build_seats(groups, str(side))
		var may = shared(groups, "players", true)
		var b: Button = kit.check(look.say("eye.chosen.locked"), null if may == null else not may, look.say("eye.chosen.locked.tip"))
		b.set_meta("id", "lock")
		b.pressed.connect(lock)
		_all.add_child(b)
	if kit.has_triggers and kit.why_not("triggers") == "":
		var b: Button = kit.button(look.say("eye.chosen.trigger"), look.say("eye.chosen.trigger.tip"))
		b.set_meta("id", "trigger")
		b.pressed.connect(func() -> void: when_something.emit(hand.chosen.duplicate()))
		_all.add_child(b)


# To whom among several players. Alone there is nothing to choose.
func _build_seats(groups: Array, side: String) -> void:
	var look: RefCounted = kit.look
	var seats: Dictionary = kit.picture.get("seats", {})
	var here: Array = seats.keys().filter(func(s: String) -> bool: return seats[s].get("side") == side and seats[s].get("here", true))
	if here.size() < 2:
		return
	_all.add_child(look.label(look.say("eye.chosen.seat"), 13, look.FAINT))
	_all.add_child(kit.choice(here.map(func(s: String) -> Array: return [s, look.plain(seats[s].get("title", s), 24)]), shared(groups, "seat"), func(to: String) -> void:
		hand.act({"a": "own", "who": hand.chosen.duplicate(), "owner": "player", "seat": to})))


func _build_units(groups: Array) -> void:
	var look: RefCounted = kit.look
	_all.add_child(look.rule())
	var row: HFlowContainer = look.flow(5)
	_all.add_child(row)
	var able: bool = kit.why_not("units") == ""
	var hurt: bool = groups.any(func(g: Dictionary) -> bool: return int(g.get("hurt", 0)) > 0)
	var lost: bool = groups.any(func(g: Dictionary) -> bool: return int(g.get("men", 0)) < int(g.get("men_at_start", 0)) or int(g.get("vehicles", 0)) < int(g.get("vehicles_at_start", 0)))
	for one in [["go", go_there, true], ["copy", copy, able], ["heal", _heal, able and hurt], ["refill", _refill, able and lost], ["remove", remove, able]]:
		var b: Button = kit.button(look.say("eye.chosen." + one[0]), look.say("eye.chosen.%s.tip" % one[0]))
		b.set_meta("id", one[0])
		b.visible = (one[0] != "refill" or kit.actions.has("refill")) and (one[0] == "go" or kit.may(one[0]))
		if b.visible and one[0] != "go" and not kit.is_free():
			_priced.append([b, one[0], b.text, b.tooltip_text])
		b.disabled = not one[2]
		b.pressed.connect(one[1])
		row.add_child(b)
		if one[0] == "remove":
			_remove = b
	if hand.chosen.size() > 1 and able and kit.may("join") and hand.chosen_sides().size() == 1:
		var b: Button = kit.button(look.say("eye.chosen.join"), look.say("eye.chosen.join.tip"))
		b.set_meta("id", "join")
		b.pressed.connect(func() -> void: hand.act({"a": "join", "who": hand.chosen.duplicate()}))
		row.add_child(b)
	if able and kit.may("change") and kit.actions.has("change"):
		var b: Button = kit.button(look.say("eye.chosen.less" if _more else "eye.chosen.more"), look.say("eye.chosen.more.tip"), _more)
		b.set_meta("id", "more")
		b.pressed.connect(func() -> void:
			_more = not _more
			fill(kit.picture))
		row.add_child(b)
		if _more:
			_build_change(groups)


# What they are like: skill, whether anything can kill them, ammunition, and a name that everybody reads.
func _build_change(groups: Array) -> void:
	var look: RefCounted = kit.look
	var change := func(what: Dictionary) -> void: hand.act({"a": "change", "who": hand.chosen.duplicate()}.merged(what))
	_all.add_child(look.rule())
	if groups.any(func(g: Dictionary) -> bool: return int(g.get("men", 0)) > 0):
		_all.add_child(look.heading(look.say("eye.chosen.skill")))
		_all.add_child(kit.choice(SKILLS.map(func(s: String) -> Array: return [s, look.say("eye.skill." + s)]), shared(groups, "skill"), func(to: String) -> void: change.call({"skill": to})))
	var safe = shared(groups, "safe", false)
	var b: Button = kit.check(look.say("eye.chosen.safe"), safe, look.say("eye.chosen.safe.tip"))
	b.set_meta("id", "safe")
	b.pressed.connect(func() -> void: change.call({"safe": safe != true}))
	_all.add_child(b)
	var row: HFlowContainer = look.flow(5)
	_all.add_child(row)
	var men: bool = groups.any(func(g: Dictionary) -> bool: return int(g.get("men", 0)) > 0)
	var single: bool = hand.chosen.all(func(n: String) -> bool: return n.begins_with("#"))
	for one in [["ammo", func() -> void: change.call({"ammo": true}), men], ["board", _board, men], ["split", _split, single], ["kill", _kill, true]]:
		if not one[2]:
			continue
		var made: Button = kit.button(look.say("eye.chosen." + one[0]), look.say("eye.chosen.%s.tip" % one[0]))
		made.set_meta("id", one[0])
		made.pressed.connect(one[1])
		row.add_child(made)
		if one[0] == "kill":
			_killer = made
	_name = null
	_person = null
	if hand.chosen.size() != 1:
		return
	if not single:
		_name = _write("name", func(text: String) -> void: change.call({"name": text}))
	if men and kit.has_triggers:
		_person = _write("person", func(text: String) -> void: hand.act({"a": "person", "who": hand.chosen.duplicate(), "name": text}))


func _write(what: String, done: Callable) -> LineEdit:
	var made: LineEdit = kit.look.field(kit.look.say("eye.chosen." + what), 40)
	made.set_meta("id", what)
	made.tooltip_text = kit.look.say("eye.chosen.%s.tip" % what)
	made.text_submitted.connect(func(text: String) -> void:
		made.release_focus()
		made.clear()
		done.call(text.strip_edges()))
	_all.add_child(made)
	return made


# What changes all the time in a battle. It only changes words, so nothing under the mouse is ever built anew.
func _refresh(groups: Array) -> void:
	var look: RefCounted = kit.look
	var men := 0
	var vehicles := 0
	var hurt := 0
	for g in groups:
		men += int(g.get("men", 0))
		vehicles += int(g.get("vehicles", 0))
		hurt += int(g.get("hurt", 0))
	var facts := PackedStringArray()
	if groups.size() == 1:
		facts.append(kit.side_name(str(groups[0].get("side", ""))))
		if kit.strength(groups[0]) != "":
			facts.append(kit.strength(groups[0]))
	else:
		facts.append(kit.count("men", men, men))
		if vehicles > 0:
			facts.append(kit.count("vehicles", vehicles, vehicles))
	if hurt > 0:
		facts.append(look.say("eye.hurt", {"count": hurt}))
	for g in groups:
		for n in g.people if g.get("people") is Dictionary else {}:
			facts.append(look.plain(g.people[n], 40))
	_strength.text = " · ".join(facts)
	for one in _priced:
		var bill: Dictionary = kit.allowance.check({"a": one[1], "who": hand.chosen})
		var tag: String = kit.allowance.tag_of(bill)
		var text: String = one[2] + ("   " + tag if tag != "" else "")
		if one[0].text != text:
			one[0].text = text
		one[0].tooltip_text = bill.why if bill.why != "" else one[3]
		one[0].add_theme_color_override("font_color", look.FAINT if bill.why != "" else look.INK)
	var now := groups.map(func(g: Dictionary) -> Array: return [g.get("order"), g.get("queue"), g.get("owner"), g.get("why")])
	if now == _was:
		return
	_was = now.duplicate(true)
	kit.clear(_doing)
	if groups.size() > 1:
		var what := {}
		for g in groups:
			what[kit.doing(g)] = int(what.get(kit.doing(g), 0)) + 1
		for text in what:
			_doing.add_child(look.paragraph("%d × %s" % [what[text], text], 2, 14, look.INK))
	else:
		if str(groups[0].get("why", "")) != "":
			_doing.add_child(look.paragraph(groups[0].why, 3, 13, look.SOFT))
		_doing.add_child(look.paragraph(look.say("eye.chosen.now", {"what": kit.doing(groups[0].merged({"queue": []}, true))}), 2, 14, look.INK, 560))
		var queue = groups[0].get("queue", [])
		var more: int = queue.size() - MOST_QUEUED if queue is Array else 0
		for i in mini(queue.size(), MOST_QUEUED) if queue is Array else 0:
			_doing.add_child(_waiting(i, queue))
		if more > 0:
			_doing.add_child(look.label(look.say("eye.chosen.more_orders", {"count": more}), 13, look.FAINT))
	if kit.why_not("control") != "" or not kit.may("order"):
		return
	var row: HFlowContainer = look.flow(5)
	_doing.add_child(row)
	if groups.any(func(g: Dictionary) -> bool: return g.get("order") is Dictionary and not g.order.is_empty()):
		var wait: Button = kit.button(look.say("eye.chosen.wait"), look.say("eye.chosen.wait.tip"))
		wait.set_meta("id", "wait")
		wait.pressed.connect(func() -> void: hand.act({"a": "order", "who": hand.chosen.duplicate(), "do": "wait", "seconds": 30, "queue": true}))
		row.add_child(wait)
	if groups.any(func(g: Dictionary) -> bool: return int(g.get("men", 0)) > 0):
		var waits: bool = groups.all(func(g: Dictionary) -> bool: return g.get("order") is Dictionary and g.order.get("quiet") == true and g.get("sprung") != true)      # after an ambush they can lie in wait anew
		var lie: Button = kit.button(look.say("eye.chosen.fire" if waits else "eye.chosen.quiet"), look.say("eye.chosen.fire.tip" if waits else "eye.chosen.quiet.tip"))
		lie.set_meta("id", "quiet")
		lie.pressed.connect(func() -> void: hand.act({"a": "order", "who": hand.chosen.duplicate(), "do": "hold", "quiet": not waits}))
		row.add_child(lie)
	if groups.any(func(g: Dictionary) -> bool: return g.get("queue") is Array and not g.queue.is_empty()):
		var b: Button = kit.button(look.say("eye.chosen.clear"), look.say("eye.chosen.clear.tip"))
		b.set_meta("id", "clear")
		b.pressed.connect(func() -> void: hand.act({"a": "clear_queue", "who": hand.chosen.duplicate()}))
		row.add_child(b)


# An order that waits, and the button that takes it out again.
func _waiting(i: int, queue: Array) -> Control:
	var row := HBoxContainer.new()
	var what: Label = kit.look.label("%d.  %s" % [i + 1, kit.order_name(queue[i])], 13, kit.look.SOFT)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(what)
	if kit.why_not("control") == "" and kit.may("unqueue") and kit.actions.has("unqueue"):
		var away: Button = kit.button("✕", kit.look.say("eye.chosen.unqueue"))
		away.set_meta("id", "unqueue.%d" % i)
		var behind := queue.size() - 1 - i
		away.pressed.connect(func() -> void: hand.act({"a": "unqueue", "who": hand.chosen.duplicate(), "behind": behind}))
		row.add_child(away)
	return row


# --- What the keys do as well ---

func go_there() -> void:
	said.emit({"m": "go", "who": hand.chosen.duplicate()})


func copy() -> void:
	if kit.why_not("units") == "" and kit.may("copy"):
		hand.take({"a": "copy", "who": hand.chosen.duplicate()})


func _heal() -> void:
	hand.act({"a": "heal", "who": hand.chosen.duplicate()})


func _board() -> void:
	hand.take({"a": "order", "do": "ride", "now": true, "who": hand.chosen.duplicate()})


func _split() -> void:
	hand.act({"a": "split", "who": hand.chosen.duplicate()})


func _kill() -> void:
	kit.sure(_killer, kit.look.say("eye.chosen.kill.sure"), func() -> void: hand.act({"a": "kill", "who": hand.chosen.duplicate()}))


func _refill() -> void:
	hand.act({"a": "refill", "who": hand.chosen.duplicate()})


## Players may lead them again if none may, or else none of them any more. Only on the side that players lead.
func lock() -> void:
	var groups: Array = hand.chosen.map(func(n: String) -> Dictionary: return kit.picture.get("groups", {}).get(n, {}))
	if kit.why_not("control") == "" and kit.may("players") and hand.chosen_sides().all(kit.is_led):
		hand.act({"a": "players", "who": hand.chosen.duplicate(), "on": shared(groups, "players", true) == false})


## Few are gone at once, because undo brings them back. Many ask first: a slip shouldn't empty half the battlefield.
func remove() -> void:
	if kit.why_not("units") != "" or not kit.may("remove"):
		return
	var men := 0
	for n in hand.chosen:
		men += int(kit.picture.get("groups", {}).get(n, {}).get("men", 0))
	var go := func() -> void: hand.act({"a": "remove", "who": hand.chosen.duplicate()})
	# The mission may wait for something that these do, or for their end.
	var needed: Array = hand.chosen.filter(func(n: String) -> bool: return kit.units != null and kit.units.has_method("is_needed") and kit.units.is_needed(n))
	if not needed.is_empty() and is_visible_in_tree():
		kit.sure(_remove, kit.look.say("eye.chosen.remove.needed"), go)
	elif (men > MANY_MEN or hand.chosen.size() > 3) and is_visible_in_tree():
		kit.sure(_remove, kit.look.say("eye.chosen.remove.sure", {"count": hand.chosen.size()}), go)
	else:
		go.call()
