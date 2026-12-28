extends Node
## An AI program leads a side of the running battle for the host, or is its game master. docs/commander.md has the whole of it.
##
## It talks with the program through a folder on this PC (folder.gd). Every change goes through `act` of the mode, like the
## host's own, so whatever isn't allowed there isn't allowed here either. The host always goes first: what they led by hand is
## off limits, they can take back every step, hold everything up, or end it. When the program is silent, the game's own AI
## leads on.
##
## An ask is treated like a stranger's: only what tools know, with limits on everything. The answers never hold a player's name.

signal asked(answer: String)      # the others in the match were asked whether an AI may command, or why they couldn't be

const FOLDER := "user://scenario_box/commander"
const NAME := "AI commander"
const LOOK_EVERY := 0.1
const BEAT_EVERY := 2.0
const SILENT := 90.0             # seconds without an ask until the game's AI takes over
const LONGEST_WAIT := 45.0       # seconds. Most programs give up on a tool after 60
const NEVER := -1.0e9
const LINGER := 3.0              # seconds in which the last answer can still be fetched
const FIRE_EVERY := 20.0         # seconds of battle between two times artillery or an explosion
const OWN_MEN := 40.0            # metres around a shell in which none of its own side may be
const FAR_COVER := 150.0         # metres up to which battle_ground looks for cover
const MOST_WHO := 60
const MOST_STEPS := 60
const MOST_DEEP := 8             # own steps that use each other
const MOST_TEXT := 600
const PACES := [10.0, 20.0, 45.0]      # seconds between two answers with news, at least
const MEN := [50, 100, 200]
const ROLES := ["commander", "master"]
const ORDERS := ["move", "attack", "hold", "withdraw", "search", "patrol", "ride", "unload", "stop", "join"]
## What a commander may do with battle_change, and what they have to be allowed for it.
const FOR_COMMANDER := {"order": "", "clear_queue": "", "own": "", "side_ai": "", "place": "bring", "arrive": "bring", "copy": "bring", "refill": "bring", "heal": "bring", "board": "", "join": ""}
## What nobody but the host does: it is about their files, or stops the battle.
const HOST_ONLY := ["keep", "time"]
## Fields with which the mode itself says how something is taken back. The parts trust what stands in them, so no program may fill them in.
const OURS := ["was", "gone", "were", "names", "back", "again", "seat"]
## Steps that move or end somebody. Not with somebody whom a player leads.
const STEPS_FOR := ["order", "owner", "may_lead", "resume", "send", "put", "remove", "kill", "surrender", "protect"]
## What a commander can't say about units it brings in: whom they belong to, and what the mission knows and it doesn't.
const NOT_WITH_UNITS := ["order", "people", "players"]
const NO_MORE := "You may not command in this battle any more. Don't call battle_wait again."
const WAIT := "Your person wants a moment without changes. Nothing was changed. Say what you would do, and go on with battle_wait."
const GO_ON := "Go on with battle_wait."
const TELL_EVERY := 20.0         # seconds between two lines that it says to the host

var mode
var eyes: RefCounted
var orders: RefCounted           # commander_orders.gd: what it orders, now and for later
var folder := FOLDER
var on := false
var why := ""                    # why it couldn't begin, or ended
var role := "commander"
var sides := []
var may := {"bring": true, "fire": false}
var most := 100                  # men on its side, up to which it may bring more
var pace := 20.0
var wish := ""                   # what the host wants, in their words
var paused := false              # the host wants a moment without changes
var plan := ""
var steps := []                  # [{"n", "t", "text", "why", "undo", "action", "gone"}]
var theirs := {}                 # groups that the host or a player has taken by an order of their own
var led := {}                    # group -> who led it before the AI did: "player", "ai", "story" or "frozen"
var coming := {}                 # groups it brought that still ride in
var rules := {}                  # side -> {"men", "units", "at", "every", "next", "why"}: reinforcements that come by themselves

var _box: RefCounted
var _tools: RefCounted           # tools.gd, for the words
var _count := 0
var _wait := {}                  # {"file", "until", "from"}: the wait that isn't answered yet
var _answered := -1000.0         # when news was told last
var _heard := NEVER               # when the last ask came
var _silent := false
var _pressing := []              # lines from the host that go into the next answer
var _next_look := 0.0
var _next_beat := 0.0
var _next_sample := 0.0
var _last_fire := -1000.0
var _last := ""                  # what whoever asks after the end hears
var _names := 0                  # for the next group it brings in
var _last_tell := NEVER
var _over := 0.0                 # the time in which the last answer can still be fetched


func setup(mode_) -> void:
	mode = mode_
	process_mode = Node.PROCESS_MODE_ALWAYS
	eyes = mode.load_part.call("assistant/commander_eyes.gd").new()
	eyes.setup(self, mode)
	orders = mode.load_part.call("assistant/commander_orders.gd").new()
	orders.setup(self, mode)
	_box = mode.load_part.call("assistant/folder.gd").new()
	_box.setup(folder, mode.words_list, mode.load_part)
	mode.acted.connect(_host_did)
	mode.battle.player_ordered.connect(_player_did)
	set_process(false)


## A battle begins, or begins anew.
func begin() -> void:
	if on:
		_end("A new battle has begun, and your person hasn't given you a command in it yet.")
	steps = []
	theirs = {}
	led = {}
	rules = {}
	coming = {}
	orders.clear()
	plan = ""
	_names = 0


func let_go() -> void:
	if on or _over > 0.0:
		on = false
		_over = 0.0
		set_process(false)
		_box.end()


func is_master() -> bool:
	return role == "master"


func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0


# --- For the host ------------------------------------------------------------------------------------

## From the screen.
func hear(message: Dictionary) -> void:
	match message.get("do"):
		"on":
			_choose(message)
			turn_on()
		"off":
			turn_off()
		"set":
			_choose(message)
		"pause":
			paused = message.get("on") == true
			if on:
				_pressing.append("Your person wants a moment without changes. Look and plan, but change nothing until they let you go on." if paused else "You may change things again.")
		"take_back":
			var done := _take_back(int(message.get("n", 0)))
			mode.told.emit({"m": "note", "text": done.text})
		"ask":
			if mode.rights != null and mode.rights.has_method("ask_commander"):
				asked.emit(mode.rights.ask_commander())
		"free":
			theirs = {}
			_pressing.append("Your person has given everybody of your side back into your hands.")


func _choose(message: Dictionary) -> void:
	if message.get("role") in ROLES and not on:
		role = message.role
	if message.get("sides") is Array and not on:
		sides = message.sides.filter(func(n): return mode.battle.scenario().get("sides", {}).has(n))
	for right in may:
		if message.get(right) is bool and message[right] != may[right]:
			may[right] = message[right]
			_pressing.append(_allowed_line())
	if message.get("most") in MEN and int(message.most) != most:
		most = int(message.most)
		_pressing.append(_allowed_line())
	if message.get("pace") is float or message.get("pace") is int:
		if float(message.pace) in PACES:
			pace = float(message.pace)
	if message.get("wish") is String:
		var now: String = message.wish.strip_edges().left(MOST_TEXT)
		if now != wish:
			wish = now
			_pressing.append("YOUR PERSON WANTS NOW: %s" % (wish if wish != "" else "nothing in particular any more. Lead as you think best"))
	if not on:
		_pressing = []


## "" or why it can't begin.
func turn_on() -> String:
	if on:
		return ""
	why = why_not()
	if why == "" and not is_master() and sides.is_empty():
		why = "Choose the side that the AI leads."
	if why == "":
		_box.at = folder
		var home: String = mode.home
		var about := FileAccess.get_file_as_string(home.path_join("assistant/commander.md"))
		var words := mode.load_part.call("assistant/tools.gd") as GDScript
		_tools = words.new()
		_tools.setup(null, mode.words_list, mode.load_part)
		_tools.guide = FileAccess.get_file_as_string(home.path_join("assistant-guide.md"))
		if not _box.begin({"battle_tools.json": FileAccess.get_file_as_string(home.path_join("assistant/battle_tools.json")), "CLAUDE.md": about, "AGENTS.md": about, "GUIDE.md": _tools.guide}):
			why = _box.why
	if why == "":
		why = mode.attend(true)
	if why != "":
		return why
	on = true
	paused = false
	_over = 0.0
	_wait = {}
	_heard = NEVER
	_silent = false
	_pressing = []
	_answered = -1000.0
	# Signs in at once. Otherwise the note of a game that crashed in the middle of a command would pass for another window.
	_box.beat({"battle": true})
	_next_beat = BEAT_EVERY
	_last_fire = -1000.0
	eyes.begin()
	set_process(true)
	return ""


## The host stops it.
func turn_off() -> void:
	if on:
		_end("Your person has ended your command. Thank you. Don't call battle_wait again, and tell them in a line or two how it went.")


# `last`: what the AI hears. Whatever it held goes on without it.
func _end(last: String) -> void:
	on = false
	if not mode.alone.call() and why_not() != "":
		last = NO_MORE
	var tally: String = eyes.tally()
	_hand_over()
	rules = {}
	coming = {}
	# Nobody hears anything of the battle after a yes was taken back.
	last += "" if last == NO_MORE or tally == "" else "\n%s The game's AI leads your groups on, or whoever had them before." % tally
	_last = last
	if not _wait.is_empty():
		_box.answer(_wait.file, {"ok": true, "text": last})
		_wait = {}
	for file in _box.waiting():
		if _box.clear_away(file):
			_box.answer(file, {"ok": false, "text": last})
	_over = LINGER
	mode.attend(false)


## Why no AI may command here, in words for the host. "" if it may.
func why_not() -> String:
	var now: Dictionary = mode.rights.now() if mode.rights != null else {}
	if now.get("commander", mode.alone.call()) != true:
		return "This scenario doesn't let an AI lead units and give orders." if mode.alone.call() else "With other players, an AI commands only once all of them have agreed to that."
	if is_master() and not mode.alone.call():
		return "With other players, an AI can lead a side, but not be the game master."
	for part in ["units", "control", "story"]:
		if mode.off.has(part):
			return str(mode.off[part])
	return mode.why_not()


func _can_ask() -> bool:
	return not on and mode.rights != null and mode.rights.now().get("can_ask_commander") == true


# With others in the match it only leads units and brings in more, because that is what they have agreed to.
func _may_fire() -> bool:
	return may.fire and mode.alone.call()


## For the picture on the screen.
func state() -> Dictionary:
	return {"on": on, "why": why, "role": role, "sides": sides, "bring": may.bring, "fire": may.fire, "most": most, "pace": pace, "wish": wish, "paused": paused, "plan": plan,
		"heard": _heard != NEVER, "silent": _silent, "waits": not _wait.is_empty(), "locked": theirs.size(), "can": why_not() if not on else "", "can_ask": _can_ask(), "alone": mode.alone.call(), "path": _box.path(),
		"steps": steps.slice(-12).map(func(x): return {"n": x.n, "t": x.t, "text": x.text, "why": x.why, "can": not x.gone and not x.undo.is_empty(), "gone": x.gone})}


# The host gave somebody an order of their own: from then on they lead them.
func _host_did(action: Dictionary) -> void:
	if not on:
		return
	for x in action.actions if action.a == "many" else [action]:
		if not x.a in ["order", "own", "put", "clear_queue", "board"]:
			continue
		for n in x.who:
			if x.a == "own" and x.owner in ["ai", "story"]:
				theirs.erase(n)
			else:
				_lock(n)


func _player_did(n: String) -> void:
	if on:
		_lock(n)


func _lock(n: String) -> void:
	theirs[n] = true
	led.erase(n)
	orders.forget([n])


# --- The folder -----------------------------------------------------------------------------------------

func _process(seconds: float) -> void:
	if _over > 0.0:
		_over -= seconds
		if _over <= 0.0 and not on:
			_box.end()
	if not on:
		if _over <= 0.0:
			set_process(false)
			return
		for file in _box.waiting():          # sent before it could know of the end
			if _box.clear_away(file):
				_box.answer(file, {"ok": false, "text": _last})
		return
	if not mode.is_open():
		return _end("The battle is over, or you may not command in it any more. Don't call battle_wait again.")
	_next_beat -= seconds
	if _next_beat <= 0.0:
		if _box.is_taken_over():
			why = "Another window of the game uses the AI commander's folder now."
			on = false
			_hand_over()
			mode.attend(false)
			return
		if why_not() != "":
			return _end(NO_MORE)
		_next_beat = BEAT_EVERY
		_box.beat({"battle": true})
	_next_sample -= seconds
	if _next_sample <= 0.0:
		_next_sample = 1.0
		eyes.sample()
		_look_who_came()
		orders.tick()
		_keep_up()
		_look_for_silence()
		_look_for_news()
		if not on:
			return
	_next_look -= seconds
	if _next_look > 0.0:
		return
	_next_look = LOOK_EVERY
	for file in _box.waiting().slice(0, 3):
		var ask: Dictionary = _box.read(file)
		if ask.is_empty() or not _box.clear_away(file):
			continue
		if why_not() != "":            # asked anew each time: a yes can be taken back at any moment
			_box.answer(file, {"ok": false, "text": NO_MORE})
			return _end(NO_MORE)
		_heard = _clock()
		if _silent:
			_silent = false
			_pressing.append("You were silent for a while, so the game's AI took over your groups. An order from you takes a group back.")
		if not ask.with is Dictionary:
			_box.answer(file, {"ok": false, "text": "\"with\" has entries with names, inside { }."})
		elif ask.tool == "battle_wait":
			_begin_wait(file, ask.with)
		else:
			var answer := use(ask.tool, ask.with)
			if not _pressing.is_empty() and ask.tool != "battle_look":
				answer.text = "\n".join(_pressing) + "\n\n" + answer.text
			_pressing = []
			_box.answer(file, answer)
		if not on:
			return


func _begin_wait(file: String, with: Dictionary) -> void:
	if not _wait.is_empty():
		_box.answer(_wait.file, {"ok": true, "text": "You wait somewhere else already, so this wait is over."})
	var seconds = with.get("seconds", 30)
	var long: float = clampf(float(seconds) if seconds is float or seconds is int else 30.0, minf(pace, LONGEST_WAIT), LONGEST_WAIT)
	_wait = {"file": file, "until": _clock() + long}


func _look_for_news() -> void:
	if _wait.is_empty():
		return
	if why_not() != "":
		return _end(NO_MORE)
	var now := _clock()
	_heard = now
	var late: bool = now >= _wait.until
	if not late and _pressing.is_empty():
		if now - _answered < pace or not eyes.news()[1]:
			return
	var out := _pressing.duplicate()
	_pressing = []
	var news: Array = eyes.news(true)[0]
	if news.is_empty() and out.is_empty():
		out.append("Nothing new.")
	out.append_array(news)
	out.append(eyes.short())
	out.append(GO_ON)
	_answered = now
	var file: String = _wait.file
	_wait = {}
	_box.answer(file, {"ok": true, "text": eyes.cut(out)})


# Without a word from the AI nobody should stand around. What it had said about reinforcements goes on.
func _look_for_silence() -> void:
	if _silent or _heard == NEVER or _clock() - _heard < SILENT:
		return
	_silent = true
	orders.clear()
	var many := _hand_over()
	mode.told.emit({"m": "note", "text": "The AI commander is silent. The game's own AI leads on." if many > 0 else "The AI commander is silent."})


# Whoever still does what the AI said, or stands where it left them, goes back to a player or on to the game's AI.
func _hand_over() -> int:
	if not mode.is_open():
		return 0
	var to := {"player": [], "ai": []}
	for n in led:
		var g: Dictionary = eyes.group(n)
		if rides_in(n):
			continue                     # the ride goes on, and then they are led like the others of their side
		if theirs.has(n) or g.is_empty() or g.men + g.vehicles == 0 or not g.owner in ["story", "frozen"]:
			continue
		to["player" if led[n] == "player" or is_players(n) else "ai"].append(n)
	led = {}
	var many := 0
	for owner in to:
		if not to[owner].is_empty() and mode.act({"a": "own", "who": to[owner], "owner": owner}, NAME).ok:
			many += to[owner].size()
	return many


# --- The tools -------------------------------------------------------------------------------------------

## {"ok", "text"}.
func use(tool: String, with: Dictionary) -> Dictionary:
	match tool:
		"battle_look":
			return _yes(eyes.look(with.get("all") is bool and with.all))
		"battle_order":
			return orders.give(with)
		"battle_lead":
			return _lead(with)
		"battle_bring":
			return _bring(with)
		"battle_keep_up":
			return _rule(with)
		"battle_fire":
			return _fire(with)
		"battle_plan":
			return _write_plan(with)
		"battle_ground":
			return _ground(with)
		"battle_change":
			return _change(with)
		"battle_take_back":
			if paused:                    # the host themselves can do it all the same, see `hear`
				return _no(WAIT)
			var n = with.get("step", 0)
			return _take_back(int(n) if n is float or n is int else 0)
		"battle_words":
			return _words(with)
	return _no("There is no tool called \"%s\"." % tool.left(40))


## What stands at the top of battle_look: what the host wants, what is allowed, and the plan.
func wants(all: bool) -> Array:
	var out := ["YOUR PERSON WANTS: %s" % (wish if wish != "" else "nothing in particular. Make it a good, believable battle")]
	if all:
		out.append(_allowed_line())
	if paused:
		out.append("They have asked for a moment without changes. Look and plan, but change nothing yet.")
	if plan != "" and all:
		out.append("YOUR PLAN: " + plan)
	out.append_array(orders.lines())
	for side in rules:
		out.append("STANDING RULE for %s: fewer than %d men bring %s, at most every %d s." % [side, rules[side].men, ", ".join(rules[side].units), rules[side].every])
	return out


func _allowed_line() -> String:
	var yes := ["lead your groups"]
	var no := []
	(yes if may.bring else no).append("bring in units" + (", up to %d men on a side" % most if may.bring else ""))
	(yes if mode.alone.call() else no).append("use smoke")
	(yes if _may_fire() else no).append("use artillery and explosions")
	return "YOU MAY: %s.%s" % ["; ".join(yes), " YOU MAY NOT: %s." % "; ".join(no) if not no.is_empty() else ""]


# A line for the next answer.
func tell_later(text: String) -> void:
	_pressing.append(text)


func _write_plan(with: Dictionary) -> Dictionary:
	var out := []
	if with.get("plan") is String:
		plan = _text(with, "plan")
		out.append("Written down. Your person can read it.")
	var line: String = _text(with, "tell").replace("\n", " ").left(160)
	if line != "":
		if _clock() - _last_tell < TELL_EVERY:
			return _no("You have just told them something. Wait a little with the next line." + (" The plan is written down." if not out.is_empty() else ""))
		_last_tell = _clock()
		mode.told.emit({"m": "note", "text": "AI commander: " + line})
		out.append("Your person sees the line now.")
	return _yes(" ".join(out)) if not out.is_empty() else _no("Give \"plan\", \"tell\" or both.")


## Whether somebody brings this group in and it isn't out yet.
func rides_in(n: String) -> bool:
	return mode.units != null and mode.units.has_method("rides_in") and mode.units.rides_in(n)


# Whoever it brought in and has got out stays there until it says something, instead of running off into the fight.
func _look_who_came() -> void:
	for n in coming.keys():
		var g: Dictionary = eyes.group(n)
		if g.is_empty() or g.men == 0 or theirs.has(n):
			coming.erase(n)
		elif not rides_in(n) and (not mode.units.has_method("told_for_later") or mode.units.told_for_later(n).is_empty()):
			coming.erase(n)
			var has: bool = mode.control.has_order(n)
			if not has and not _silent and not mode.control.is_ai(eyes.groups()[n].side):
				mode.act({"a": "order", "who": [n], "do": "hold", "at": g.at}, NAME)
			eyes.came(n, not has)


func _yes(text: String) -> Dictionary:
	return {"ok": true, "text": text}


func _no(text: String) -> Dictionary:
	return {"ok": false, "text": text}


static func _text(with: Dictionary, field: String) -> String:
	return with[field].strip_edges().left(MOST_TEXT) if with.get(field) is String else ""


# One action, or several, as one step that the host sees and can take back. `says`: what they read about it, if not what the parts say.
func _do(actions: Array, reason: String, says := "") -> Dictionary:
	if paused:
		return _no(WAIT)
	var before := {}
	for a in actions:
		for n in a.get("who", []) if a.a in ["order", "own", "clear_queue", "board"] else []:
			before[n] = str(eyes.group(n).get("owner", ""))
	var action: Dictionary = actions[0] if actions.size() == 1 else {"a": "many", "actions": actions}
	var done: Dictionary = mode.act(action, NAME)
	if not mode.is_open():
		return _no("You may not command in this battle any more.")         # why may hold names of players
	if not done.ok and not done.get("partly", false):
		return _no("That didn't work, and nothing was changed: %s" % eyes.quoted(done.why))
	for n in before:
		if not led.has(n):
			led[n] = before[n] if before[n] != "" else "ai"
	for n in done.get("made", []):
		if not led.has(n):
			led[n] = str(eyes.group(n).get("owner", "ai"))
	_count += 1
	var text: String = says if says != "" else done.get("text", "")
	steps.append({"n": _count, "t": mode.battle.time(), "text": text, "why": reason, "undo": done.undo if done.get("undo") is Array else [], "action": action, "gone": false})
	steps = steps.slice(-MOST_STEPS)
	# The host reads it as it is. In what the AI reads, names from the scenario have to stay inside of quotes.
	var out := "Step %d: %s." % [_count, eyes.quoted(text)] if says == "" else "Step %d is given." % _count
	if not done.get("made", []).is_empty():
		out += " Groups: %s." % ", ".join(done.made.filter(func(n): return not eyes.is_taxi(n)))
	if not done.ok:
		out += " The rest didn't work: %s" % eyes.quoted(done.why)
	return _yes(out)


func _take_back(n: int) -> Dictionary:
	for i in range(steps.size() - 1, -1, -1):
		var step: Dictionary = steps[i]
		if step.n != n and (n != 0 or step.gone or step.undo.is_empty()):
			continue
		if step.gone or step.undo.is_empty():
			return _no("Step %d can't be taken back." % step.n)
		# The orders of somebody whom the host has taken over meanwhile stay as they are.
		var undo: Array = step.undo.filter(func(x): return not x.get("who", []).any(func(m): return theirs.has(m) or mode.battle.is_anothers(m)))
		if undo.is_empty():
			return _no("Step %d can't be taken back: your person or another player leads them now." % step.n)
		var done: Dictionary = mode.take_back(undo, step.text, step.action)
		if not done.ok:
			return _no("Step %d can't be taken back: %s" % [step.n, eyes.quoted(done.why)])
		step.gone = true
		orders.forget(_who_in(step.action))
		_pressing.append("Step %d was taken back: %s" % [step.n, eyes.quoted(step.text)])
		return _yes("Step %d is taken back: %s" % [step.n, eyes.quoted(step.text)])
	return _no("There is no such step.")


static func _who_in(action: Dictionary) -> Array:
	var out := []
	for a in action.actions if action.a == "many" else [action]:
		out.append_array(a.get("who", []))
	return out


# --- Who it may lead ----------------------------------------------------------------------------------

# "" or why it may not touch this group.
func _barred(n) -> String:
	if not n is String or not eyes.groups().has(n):
		return "There is no group called \"%s\". battle_look lists them." % str(n).left(40)
	if not is_master() and not eyes.groups()[n].side in sides:
		return "%s isn't on your side." % n if eyes.spotted.has(eyes.real(n)) else "There is no group called \"%s\". battle_look lists them." % n.left(40)
	if theirs.has(n):
		return "Your person leads %s now, so leave it to them." % n
	if mode.battle.is_anothers(n):
		return "Another player leads %s, so leave it to them." % n
	if is_master() and is_players(n):
		return ("%s is on the way to a player, so leave it alone." if mode.units.rides_for(n) == "player" else "A player leads %s, so leave it to them.") % n
	return ""


func _who(v) -> String:
	if not v is Array or v.is_empty() or v.size() > MOST_WHO:
		return "\"who\" is a list of groups, such as [\"east_1\"]."
	for n in v:
		var no := _barred(n)
		if no != "":
			return no
	return ""


## Whether a player leads it, may at any moment, or will once it has ridden in.
func is_players(n: String) -> bool:
	return mode.units.rides_for(n) == "player" or eyes.group(n).get("owner") == "player" or mode.control.about(n).get("players") == true


# {"side"} or {"why"}
func _side(with: Dictionary) -> Dictionary:
	var all: Array = mode.battle.scenario().sides.keys() if is_master() else sides
	if with.has("side"):
		return {"side": with.side} if with.side in all else {"why": "You can choose from: %s." % ", ".join(all)}
	return {"side": all[0]} if all.size() == 1 else {"why": "Say for which side: %s." % ", ".join(all)}


func _is_point(v) -> bool:
	return mode._actions.is_point(v)


# --- Orders -------------------------------------------------------------------------------------------

func _is_target(n: String) -> bool:
	return is_master() or eyes.groups()[n].side in sides or eyes.spotted.has(n)


func _lead(with: Dictionary) -> Dictionary:
	if with.has("who"):
		var no := _who(with.who)
		return _no(no) if no != "" else _do([{"a": "own", "who": with.who, "owner": "ai"}], _text(with, "why"))
	var side := _side(with)
	if side.has("why"):
		return _no(side.why)
	if not with.get("aim") in ["goals", "enemies", "here", "stop"]:
		return _no("\"aim\" is one of: goals, enemies, here, stop.")
	if is_master() and mode.battle.scenario().sides[side.side].get("led_by") == "players":
		return _no("Players lead %s, so leave it to them." % side.side)
	var action := {"a": "side_ai", "side": side.side, "on": with.aim != "stop"}
	if action.on:
		action["aim"] = with.aim
	var done := _do([action], _text(with, "why"))
	if done.ok:
		_spare_theirs(side.side)
	return done


# The AI of a side takes whoever stands free there. Not those whom the host leads by hand.
func _spare_theirs(side: String) -> void:
	var back: Array = theirs.keys().filter(func(n): return eyes.groups().get(n, {}).get("side") == side and eyes.group(n).get("owner") == "ai")
	if not back.is_empty():
		mode.act({"a": "own", "who": back, "owner": "story"}, NAME)


# --- Bringing in --------------------------------------------------------------------------------------------

func _bring(with: Dictionary) -> Dictionary:
	var side := _side(with)
	if side.has("why"):
		return _no(side.why)
	if not _is_point(with.get("at")):
		return _no("\"at\" is a point such as [120, -340].")
	if with.get("how", "drive") not in ["drive", "place"]:
		return _no("\"how\" is drive or place.")
	var action := {"a": "arrive" if with.get("how", "drive") == "drive" else "place", "side": side.side, "units": with.get("units"), "at": with.at}
	var no := _may_bring(action)
	if no == "":
		no = _give_name(action, with.get("name", ""))
	return _no(no) if no != "" else _came_in(action, _do([action], _text(with, "why")))


# Short names that say something, because the AI reads and writes them all the time. "" or why not.
func _give_name(action: Dictionary, wanted) -> String:
	if not wanted is String or wanted != "" and not wanted.is_valid_ascii_identifier() or wanted.length() > 24:
		return "\"name\" is one word of letters, digits and _, such as \"reserve_2\"."
	var n: String = mode.units.OURS + wanted.to_lower().trim_prefix(mode.units.OURS)
	if wanted == "":
		_names += 1
		while eyes.groups().has("%snew_%d" % [mode.units.OURS, _names]):
			_names += 1
		n = "%snew_%d" % [mode.units.OURS, _names]
	elif eyes.groups().has(n) or eyes.groups().has(n + "_ride"):
		return "There is or was a group called \"%s\". Choose another name." % n
	if action.a == "arrive":
		action["names"] = [n, n + "_ride"]
	else:
		action["name"] = n
	return ""


func _came_in(action: Dictionary, done: Dictionary) -> Dictionary:
	if done.ok and action.a == "arrive":
		coming[action.names[0]] = true
	return done


# "" or why these may not come. Also for those in battle_change. `with_them`: side -> men who come in the same step.
func _may_bring(action: Dictionary, with_them := {}) -> String:
	if not may.bring:
		return "Your person doesn't want you to bring in units. Work with those that are there."
	var side: String = str(action.get("side", ""))
	var spots := []                  # [who, side, where they appear]
	if action.a in ["place", "arrive"]:
		if not is_master() and not side in sides:
			return "%s isn't your side." % side.left(40)
		var n: Dictionary = mode.units.count(action.get("units"))
		if n.has("why"):
			return n.why
		with_them[side] = with_them.get(side, 0) + n.men
		if action.a == "place" or action.has("from"):
			spots.append(["", side, action.at if action.a == "place" else action["from"]])
	else:
		for n in action.who:
			side = eyes.groups()[n].side
			var g: Dictionary = eyes.group(n)
			with_them[side] = with_them.get(side, 0) + (int(g.get("men", 0)) if action.a == "copy" else maxi(0, int(g.get("men_at_start", 0)) - int(g.get("men", 0))))
			spots.append(["", side, action.at] if action.a == "copy" else [n + ": ", side, g.get("at")])
	var no := _too_many(with_them)
	return no if no != "" else _would_be_seen(spots)


# `more`: side -> men who are to come.
func _too_many(more: Dictionary) -> String:
	for side in more:
		var there: int = eyes.men_of(side)
		if more[side] > 0 and there + more[side] > most:
			return "There are %d men on that side, and with these it would be more than the %d your person allows." % [there, most]
	return ""


func _would_be_seen(spots: Array) -> String:
	for x in spots:
		if _is_point(x[2]) and mode.units.is_seen(x[2], x[1]):
			return x[0] + "A player would see them appear out of nothing there. Let them drive in, or choose a spot out of sight."
	return ""


# Groups that steps send in, now or in a trigger. The same limits hold for them. When a trigger goes off nobody knows yet, so
# there only those count whom it sends itself, and who sees them then isn't asked.
func _may_send(a: Dictionary, with_them: Dictionary) -> String:
	var new = a.get("with", {}).get("groups", {})
	for n in new:
		if eyes.groups().has(n):
			return "There is or was a group called \"%s\". Choose another name." % n
	var steps_ = a.get("steps", []) if a.a == "do" else a.event.get("do", []) if a.get("event") is Dictionary else []
	var more := {} if a.a == "trigger" else with_them
	var spots := []
	var counted := {}
	for step in _sends_in(steps_):
		# A blank may be any group that the steps speak of.
		for n in [step.send] if step.send is String and not step.send.left(1) in ["$", "="] else new.keys() + _named_in(steps_):
			var g = new.get(n, eyes.groups().get(n))
			if not g is Dictionary or counted.has(n) or not new.has(n) and eyes.group(n).get("men", 0) > 0:      # there already
				continue
			counted[n] = true
			var side := str(g.get("side", ""))
			more[side] = more.get(side, 0) + int(mode.units.count(g.get("units", [])).get("men", 0))
			var at = step.get("at", g.get("at"))
			if at is String and mode.battle.scenario().get("places", {}).get(at) is Dictionary:
				var there: Vector3 = mode.battle.place_at(at)
				at = [there.x, there.z] if there.is_finite() else null
			spots.append([n + ": ", side, at.slice(0, 2) if at is Array else at])
	if a.a == "trigger":
		return "This trigger would bring in more than the %d men your person allows on a side." % most if more.values().any(func(men): return men > most) else ""
	var no := _too_many(more)
	return no if no != "" else _would_be_seen(spots)


# Every step that sends somebody in, wherever it stands. All go into one list, `out`, because lists joined at every level
# take a mod manager that reads this code in advance far too long. The same goes for _named_in below.
func _sends_in(v, deep := 0, out := []) -> Array:
	if v is Dictionary:
		if v.has("send"):
			out.append(v)
		if deep < MOST_DEEP:
			_sends_in(_own_step(v).get("do"), deep + 1, out)
	for x in v if v is Array else v.values() if v is Dictionary else []:
		if x is Array or x is Dictionary:
			_sends_in(x, deep, out)
	return out


func _rule(with: Dictionary) -> Dictionary:
	var side := _side(with)
	if side.has("why"):
		return _no(side.why)
	var men = with.get("men")
	if not (men is float or men is int):
		return _no("\"men\" is a number.")
	if men <= 0:
		rules.erase(side.side)
		return _yes("Nobody comes by themselves any more.")
	if not may.bring:
		return _no("Your person doesn't want you to bring in units.")
	var units = with.get("units", ["rifles:8"])
	var n: Dictionary = mode.units.count(units)
	if n.has("why") or n.vehicles > 0:
		return _no(n.get("why", "Only men can come by themselves. Bring vehicles with battle_bring."))
	if with.has("at") and not _is_point(with.at):
		return _no("\"at\" is a point such as [120, -340].")
	var every = with.get("every", 120)
	rules[side.side] = {"men": mini(int(men), most), "units": units, "at": with.get("at", []), "every": clampf(float(every) if every is float or every is int else 120.0, 30.0, 3600.0), "next": 0.0, "why": _text(with, "why"), "last": eyes.middle_of(side.side)}
	return _yes("From now on, whenever %s has fewer than %d men, %s come, at most every %d s, also while you are silent. Your person allows up to %d men there." % [side.side, rules[side.side].men, ", ".join(units), rules[side.side].every, most])


func _keep_up() -> void:
	if paused or not may.bring:
		return
	for side in rules:
		var rule: Dictionary = rules[side]
		var middle: Array = eyes.middle_of(side)
		if not middle.is_empty():
			rule.last = middle
		var at: Array = rule.at if not rule.at.is_empty() else rule.last
		if mode.battle.time() < rule.next or at.is_empty() or eyes.men_of(side) >= rule.men:
			continue
		rule.next = mode.battle.time() + rule.every
		var action := {"a": "arrive", "side": side, "units": rule.units, "at": at}
		var no := _may_bring(action)
		if no == "":
			no = _give_name(action, "")
		var done := _no(no) if no != "" else _came_in(action, _do([action], rule.why if rule.why != "" else "The standing rule for reinforcements"))
		if not on or not mode.is_open():
			return
		if not done.ok and rule.get("said") != done.text:
			rule["said"] = done.text
			_pressing.append("The reinforcements for %s didn't come. %s" % [side, done.text])


# --- Shells and smoke -----------------------------------------------------------------------------------------

func _fire(with: Dictionary) -> Dictionary:
	var kind = with.get("kind")
	if not kind in ["artillery", "explosion", "smoke"]:
		return _no("\"kind\" is artillery, explosion or smoke.")
	if not _is_point(with.get("at")):
		return _no("\"at\" is a point such as [120, -340].")
	if kind != "smoke":
		if not _may_fire():
			return _no("Your person doesn't want you to use artillery or explosions.")
		if mode.battle.time() - _last_fire < FIRE_EVERY:
			return _no("The guns need a moment. Try again in %d s." % ceili(FIRE_EVERY - mode.battle.time() + _last_fire))
		for n in eyes.ours() if not is_master() else []:
			var at = eyes.group(n).get("at")
			if at != null and Vector2(at[0], at[1]).distance_to(Vector2(with.at[0], with.at[1])) < OWN_MEN:
				return _no("Your own %s stands there." % n)
	elif not mode.alone.call():
		return _no("With other players in the battle you only lead units and bring in more.")
	var step := {{"artillery": "fire", "explosion": "explode", "smoke": "smoke"}[kind]: with.at}
	if kind != "smoke" and with.has("size"):
		if not with.size in ["small", "medium", "large"]:
			return _no("\"size\" is small, medium or large.")
		step["size"] = with.size
	if kind != "explosion" and (with.get("seconds") is float or with.get("seconds") is int):
		var long := clampi(int(with.seconds), 5, 60)
		step["for"] = "%d:%02d" % [long / 60, long % 60]
	var done := _do([{"a": "do", "steps": [step]}], _text(with, "why"))
	if done.ok and kind != "smoke":
		_last_fire = mode.battle.time()
	return done


# --- The land ---------------------------------------------------------------------------------------------------

func _ground(with: Dictionary) -> Dictionary:
	if not _is_point(with.get("at")) or with.has("to") and not _is_point(with.to):
		return _no("\"at\" and \"to\" are points such as [120, -340].")
	var reach = with.get("reach", 150)
	var far: float = clampf(float(reach), 10.0, 600.0) if reach is float or reach is int else 150.0
	var at := Vector2(with.at[0], with.at[1])
	var ground: RefCounted = eyes.ground()
	if with.has("to"):
		return _yes(ground.sees(at, Vector2(with.to[0], with.to[1])))
	return _yes(eyes.cut(ground.around(at, far) + _cover_around(at, minf(far, FAR_COVER)) + (ground.view(at, maxf(far, 300.0)) if with.get("view") is bool and with.view else [])))


# The best spots for a squad. The plan of the land knows houses and woods, but no rocks, walls and single trees.
func _cover_around(at: Vector2, far: float) -> Array:
	if not mode.control.knows_cover():
		return []
	var found: Array = mode.control.most_cover(mode.battle.cover_near(Vector3(at.x, 0.0, at.y), far), at, 8, 5)
	if found.is_empty():
		return ["Cover for a squad: none within %d m" % far]
	return ["Cover for a squad: at " + ", ".join(found.map(func(p): return "[%d, %d]" % [roundi(p.x), roundi(p.y)]))]


# --- Everything else ----------------------------------------------------------------------------------------------

func _change(with: Dictionary) -> Dictionary:
	var actions = with.get("actions")
	if not actions is Array or actions.is_empty() or actions.size() > 60:
		return _no("\"actions\" is a list of 1 to 60 actions. battle_words with \"actions\" has them.")
	var with_them := {}
	var named := []
	for a in actions:
		var no: String = mode._actions.wrong(a, true)
		if no == "":
			no = _why_not_this(a, with_them)
		if no == "" and a.a in ["place", "split"] and a.has("name"):
			no = _give_name(a, a.name)            # never one that is there already: they would take its entry over
			if no == "" and a.name in named:
				no = "Two groups can't both be called \"%s\"." % a.name
			named.append(a.name)
		if no != "":
			return _no("Nothing was changed. %s" % no)
	return _do(actions, _text(with, "why"))


func _why_not_this(a: Dictionary, with_them := {}) -> String:
	if a.a in HOST_ONLY:
		return "\"%s\" is only for your person." % a.a
	for field in OURS:
		if a.has(field):
			return "\"%s\" isn't for you." % field
	if not is_master():
		if not FOR_COMMANDER.has(a.a):
			return "\"%s\" isn't for the commander of a side. You may use: %s." % [a.a, ", ".join(FOR_COMMANDER.keys())]
		if a.a == "side_ai" and not a.side in sides:
			return "%s isn't your side." % a.side
		if a.get("near", "") != "" and not eyes.groups().get(a.near, {}).get("side") in sides:
			return "You can't follow \"%s\". Send them to where it was seen." % a.near
		if a.has("place") and not eyes.places().has(a.place) or a.has("along"):
			return "There is no place called \"%s\"." % a.get("place", a.get("along"))
		if a.a == "heal" and not mode.alone.call():
			return "With other players in the battle you only lead units and bring in more."
		if FOR_COMMANDER[a.a] != "" and not may.bring:
			return "Your person doesn't want you to bring in units, heal them or fill them up."
		for field in NOT_WITH_UNITS if a.a == "place" else []:
			if a.has(field):
				return "\"%s\" isn't for the commander of a side. Bring them in first, then lead them with battle_order." % field
		if a.get("owner") == "player":
			return "Only your person gives groups to players."
	for n in a.get("who", []):
		var no := _barred(n)
		if no != "":
			return no
	if a.has("vehicle") and _barred(a.vehicle) != "":
		return _barred(a.vehicle)
	if a.a == "side_ai" and mode.battle.scenario().sides.get(a.side, {}).get("led_by") == "players" and is_master():
		return "Players lead %s, so leave it to them." % a.side
	if a.a in ["place", "arrive", "copy", "refill"]:
		var no := _may_bring(a, with_them)
		if no != "":
			return no
	if not _may_fire() and _holds_steps(a, ["explode", "fire", "collapse", "lay_mines"]):
		return "Your person doesn't want you to use artillery or explosions."
	if not may.bring and (_holds_steps(a, ["send"]) or a.get("with", {}).has("groups")):
		return "Your person doesn't want you to bring in units."
	if a.a in ["do", "trigger"]:
		var no := _may_send(a, with_them)
		if no != "":
			return no
	for n in a.get("with", {}).get("people", {}):
		if _groups_of(n).any(func(g): return _barred(g) != ""):
			return "%s is somebody you don't lead, so leave them as they are." % n
	return _touches_theirs(a)


# Steps can stand in a trigger, and inside of other steps. Triggers may ask about a player's men, but not order them about.
# `blanks`: blank -> which groups and sides it may stand for. The steps fill in what they name on the way.
func _touches_theirs(v, blanks := {}, deep := 0) -> String:
	if v is Array:
		for x in v:
			var no := _touches_theirs(x, blanks, deep)
			if no != "":
				return no
	elif v is Dictionary:
		if v.has("when"):
			var some := _named_in(v["when"])
			blanks["it"] = some if not some.is_empty() else eyes.groups().keys()
			blanks["seen"] = blanks.it
		for key in ["each", "nearest", "pick"]:
			if v.has(key) and v.get("as") is String:
				blanks[v["as"]] = blanks.get(v["as"], []) + _may_be(v[key], blanks)
		if v.get("let") is String:
			blanks[v.let] = blanks.get(v.let, []) + _may_be(v.get("to"), blanks)
		for key in v:
			for n in _may_be(v[key], blanks) if key in STEPS_FOR else []:
				for g in _groups_of(n):
					if _barred(g) != "":
						return _barred(g)
				if mode.battle.scenario().get("sides", {}).get(n, {}).get("led_by") == "players":
					return "Players lead %s, so leave it to them." % n
			var no := _touches_theirs(v[key], blanks, deep)
			if no != "":
				return no
		var own := _own_step(v)
		if not own.is_empty():
			if deep >= MOST_DEEP:
				return "These steps use each other too deeply."
			var filled := {}
			for b in own.get("blanks", {}):
				filled[b] = _may_be(v.get(b), blanks)
			return _touches_theirs(own.get("do"), filled, deep + 1)
	return ""


# The group of this name, or the ones in which somebody of the story with this name is.
func _groups_of(n) -> Array:
	if eyes.groups().has(n):
		return [n]
	return eyes.groups().keys().filter(func(g): return n in eyes.groups()[g].get("people", []))


# The groups and sides that a value of a step may stand for: a name, a blank, or a list of them. What nobody can tell
# beforehand, such as a blank that nothing has filled or a sum, may be anybody.
func _may_be(v, blanks: Dictionary) -> Array:
	if v is String:
		return blanks.get(v.substr(1), eyes.groups().keys()) if v.begins_with("$") else eyes.groups().keys() if v.begins_with("=") else [v]
	var out := []
	if v is Array:
		for x in v:
			out.append_array(_may_be(x, blanks))
	elif v is Dictionary and v.get("of") is String:
		var of := _may_be(v.of, blanks)
		out = eyes.groups().keys().filter(func(n): return eyes.groups()[n].side in of or n in of)
	elif v is Dictionary and v.get("list") is String:
		var list = mode.battle.scenario().get("lists", {}).get(v.list)
		out = _may_be(list, {}) if list is Array else []
	return out


# Every group and side that a condition names.
func _named_in(v, out := []) -> Array:
	if v is String and (eyes.groups().has(v) or mode.battle.scenario().get("sides", {}).has(v)):
		out.append(v)
	elif v is Array or v is Dictionary:
		if v is Dictionary and (v.has("of") or v.has("list")):
			out.append_array(_may_be(v, {}))
		for x in v if v is Array else v.values():
			_named_in(x, out)
	return out


# The own step that this one uses, or {}. The Box's ready-made ones are in a scenario only once something uses them.
func _own_step(step: Dictionary) -> Dictionary:
	if not step.get("use") is String:
		return {}
	var own = mode.battle.scenario().get("own_steps", {}).get(step["use"], mode.words_list.get("ready", {}).get("own_steps", {}).get(step["use"]))
	return own if own is Dictionary else {}


func _holds_steps(v, words: Array, deep := 0) -> bool:
	if v is Array:
		return v.any(func(x): return _holds_steps(x, words, deep))
	if v is Dictionary:
		return v.keys().any(func(k): return k in words or _holds_steps(v[k], words, deep)) or deep < MOST_DEEP and _holds_steps(_own_step(v).get("do"), words, deep + 1)
	return false


func _words(with: Dictionary) -> Dictionary:
	if with.get("about") is String and with.about.strip_edges().to_lower() == "units":
		var measured := FileAccess.get_file_as_string(mode.home.path_join("assistant/units.md"))
		return _yes(measured if measured != "" else "Nobody has measured yet how units fare against each other.")
	if with.get("about") is String and with.about.strip_edges().to_lower() == "actions":
		var out := ["What battle_change knows. A \"?\" means that it may be left out."]
		for n in mode._actions.LIST:
			if n in HOST_ONLY or n == "many" or not is_master() and not FOR_COMMANDER.has(n):
				continue
			var fields: Dictionary = mode._actions.LIST[n]["with"]
			out.append("%s: %s" % [n, ", ".join(fields.keys().filter(func(f): return not f in OURS and (is_master() or not f in NOT_WITH_UNITS or n != "place")).map(func(f): return "%s (%s)" % [f, fields[f]]))])
		return _yes("\n".join(out) + "\n\n" + (ACTIONS if is_master() else FOR_SIDE))
	var said: Dictionary = _tools.use("words", with)
	if not with.has("about"):
		said.text += " And \"actions\", for battle_change, and \"units\", for what does well against what."
	return said


const FOR_SIDE := """Such as:
{"a": "refill", "who": ["east_1"]} brings new men for the fallen, where no player sees it. {"a": "heal", "who": [...]} makes them well and fills up their magazines.
Groups are joined with battle_order: "do": "join"."""

const ACTIONS := """Such as:
{"a": "refill", "who": ["east_1"]} brings new men for the fallen. {"a": "heal", "who": [...]} makes them well.
{"a": "change", "who": ["east_1"], "skill": "elite", "ammo": true} changes how good they are, and fills up ammunition.
{"a": "say", "text": "Tanks from the north!", "how": "card"} tells every player something.
{"a": "goal", "goal": {"text": "Hold the bridge", "side": "west", "do": "story"}} gives players a goal.
{"a": "place_mark", "name": "ford", "place": {"at": [120, -340], "radius": 30}} makes a place for triggers.
{"a": "trigger", "name": "ambush", "event": {"when": {"enters": "ford", "who": "west"}, "do": [{"order": "east_1", "do": "attack", "place": "ford"}]}} waits for something.
{"a": "do", "steps": [{"card": "It begins."}]} does steps at once.
battle_words with a word, such as "enters", explains it."""
