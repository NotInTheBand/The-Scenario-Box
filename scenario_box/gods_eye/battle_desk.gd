extends RefCounted
## The side of Gods Eye View that lies beside the battle: the one door for changes, for everybody who has the mode. It asks
## whether this person may do that now, does it, writes down what takes it back, and answers. It knows no window and no line:
## who asks is a number that somebody else has made sure of (0: whoever sits at the battle's own window). A helper of that
## person, such as an AI program, comes with its name instead. docs/gods-eye.md, "Several people".

const OWN := 0
const MOST_LOG := 60
const BACK_IN := 15        # looks, one each second: so long what somebody led in a saved battle waits for whoever has their seat now
const OFF := 15.0           # metres from where somebody can be put. More than that is outside of the map
const ENDS_RIDES := ["order", "own", "players", "board", "join", "split", "remove"]      # whoever is still riding in belongs to them then

signal told(who: int, message: Dictionary)      # for one person at another window: closed, note. As news: "eye.closed", "eye.note"
signal changed                                  # somebody did something: the boards needn't wait

var mode                                  # gods_eye/mode.gd
var history
var gate                                 # gate.gd: what other windows may ask for. Without it only the one at the battle can do anything
var counting                             # counting.gd: what is left where a scenario limits the mode
var log := []                             # {"t", "text"}: what everybody with the mode reads
var acting = OWN                          # who is changing something at this moment
var name_of: Callable                     # (who) -> name. This and the next two can be set. By themselves they say what the way says
var is_leader: Callable                   # (who) -> bool: decides what only one may, as the host of a match
var seat_of_person: Callable              # (who) -> seat, for everybody but OWN
var by_number := func(_number: int): return null                 # a number that is the same on every computer -> the man or vehicle
var waits := func(_who: int): return false                         # whether what somebody led still waits for them, because their line has only just dropped (absent.gd)
var changed_by := {}                       # who has changed something in this battle -> true, for the closing screen
var clean := func(text: String, most: int) -> String: return text.left(most)      # parcel.shown

var _actions: GDScript
var _people := {}                         # who -> what the way says about them
var _in := {}                             # who has it open at another window
var _busy := false
var _without := {}                        # who -> looks in a row at which they had no right to it
var _seats := []                          # of those who led something when the battle was saved: the first one is -1, the next -2
var _asked := {}                          # who -> the step about which they were asked whether to take it back all the same


func setup(mode_, actions: GDScript, history_) -> void:
	mode = mode_
	_actions = actions
	var gate_script = mode.load_part.call("gods_eye/gate.gd")
	if gate_script != null:
		gate = gate_script.new()
		var parcel = mode.load_part.call("send/parcel.gd")
		if parcel != null:
			clean = parcel.shown
		gate.setup(actions, clean, mode.battle.scenario)
	history = history_
	var counting_script = mode.load_part.call("gods_eye/counting.gd")
	if counting_script != null:
		counting = counting_script.new()
		counting.setup(mode)
	var people := _people              # and not `self`, or it would hold itself for ever
	name_of = func(who: int) -> String: return str(people.get(who, {}).get("name", "Player %d" % (who + 1)))
	is_leader = func(who: int) -> bool: return people.get(who, {}).get("leader", who == OWN) == true
	seat_of_person = func(who: int) -> String: return str(people.get(who, {}).get("seat", ""))
	history.groups_now = _groups_now.bind(mode)
	history.newest = _newest.bind(mode)


# Without `self`, or desk and history would hold each other for ever.
static func _groups_now(m) -> Dictionary:
	return m.units.numbers_now() if m.units != null and m.units.has_method("numbers_now") else {}


static func _newest(one: String, m) -> String:
	return m.units.hand.newest(one) if m.units != null and m.units.get("hand") != null else one


## In each step of the battle.
func tick(seconds: float) -> void:
	if gate != null:
		gate.tick(seconds)
	if counting != null:
		counting.tick(seconds)


## A new battle.
func begin() -> void:
	if gate != null:
		gate.begin()
	history.begin()
	if counting != null:
		counting.begin()
	_asked = {}
	_without = {}
	_seats = []
	_people.clear()                       # they come again at once, maybe with another seat
	changed_by = {}
	log = []


func is_busy() -> bool:
	return _busy


## Whether anybody has the mode open.
func anyone() -> bool:
	return mode.is_open() or not _in.is_empty()


func is_in(who: int) -> bool:
	return mode.is_open() if who == OWN else _in.has(who)


# --- On the way between windows and battle (online/way_battle.gd) --------------------------------

## The door "eye": way.door("eye", desk.door). `who` is made by the battle: {"who", "seat", "name", "leader", "own"}.
func door(who: Dictionary, what: String, with: Dictionary, _ticket = null) -> Dictionary:
	_met(who)
	return hear(int(who.who), what.trim_prefix("eye."), with)


## Two boards. "eye": today's picture, which screens/gods_eye/pieces.gd cuts into entries. "eye.mine": what is one's own.
func board(who: Dictionary) -> Dictionary:
	_met(who)
	return mode.picture(false, int(who.who))


func mine(who: Dictionary) -> Dictionary:
	_met(who)
	var may := rights_of(int(who.who))
	var limits: Dictionary = counting.mine(int(who.who)) if counting != null else {}
	return ({"limits": limits} if not limits.is_empty() else {}).merged({"rights": {"on": may.on, "why": str(may.get("why", "")), "may": may.may, "leader": who.get("leader") == true, "side": side_of(int(who.who))}, "steps": steps_of(int(who.who))})


## Who gets these boards at this moment.
func may(who: Dictionary) -> bool:
	_met(who)
	return is_in(int(who.who)) and rights_of(int(who.who)).on


# They stay known when they have left, because their steps have their name.
func _met(who: Dictionary) -> void:
	_people[int(who.who)] = who


# --- Requests from a window ----------------------------------------------------------------------

## A request, as another window sends it: "in", "out", "act", "undo", "redo", "take_back", "fits", "idle", "why_not". Everything in
## `with` may be anything. Always an answer: {"ok": true, ...} or {"ok": false, "code", "why"}. What it cost the battle comes out of
## the purse of whoever asked (gate.gd), also if it was refused.
func hear(who: int, what: String, with: Dictionary) -> Dictionary:
	if who == OWN:
		return _hear(who, what, with)
	if gate == null:
		return _no("Only the host can use Gods Eye View in this battle.", "not_yours")
	if not what in ["in", "out"] and not is_leader.call(who) and gate.left(who) <= 0.0:
		return _no("The battle is still busy with what you asked for. Try again in a moment.", "busy")
	var from := Time.get_ticks_usec()
	var out := _hear(who, what, with)
	gate.took(_person(who), (Time.get_ticks_usec() - from) / 1000000.0)
	return out


# As the gate wants to know them.
func _person(who: int) -> Dictionary:
	return {"who": who, "seat": seat_of(who), "side": side_of(who), "leader": is_leader.call(who)}


func _hear(who: int, what: String, with: Dictionary) -> Dictionary:
	if what == "out":
		go_out(who)
		return {"ok": true}
	if mode.battle.is_ != mode.battle.Is.RUNNING:
		return _no("There is no battle now.", "over")
	var may := rights_of(who)
	if not may.on:
		go_out(who, str(may.get("why", "")))
		return _no(str(may.get("why", "")), "not_yours")
	if what == "in":
		if who != OWN and not _in.has(who):
			_in[who] = true
			mode.set_process(true)
			mode.showed.emit(true)
		return {"ok": true, "may": may.may}
	if not is_in(who):
		return _no("Gods Eye View isn't open.", "not_yours")
	match what:
		"act":
			var action = with.get("action")
			if who == OWN:
				return _outside(act(who, action)) if action is Dictionary else _no("There is no such action.", "wrong")
			var said: Dictionary = gate.look(_person(who), action, may.may)
			return _outside(act(who, _taken_in(said.action))) if said.ok else said
		"undo", "redo":
			return _outside(turn(who, what == "redo", _whole(with.get("step")), with.get("anyway") == true))
		"take_back":
			if not is_leader.call(who):
				return _no("Only the host can take back what somebody else did.", "not_yours")
			return _outside(take_back_step(who, _whole(with.get("step")), with.get("anyway") == true))
		"fits":
			if mode.units == null or not "units" in may.may or not _actions.is_list(with.get("units")) or not with.get("side") is String or not _actions.is_point(with.get("at")) \
					or not mode.battle.scenario().get("sides", {}).has(with.side):
				return _no("There is no such question.", "wrong")
			return {"ok": true, "fits": mode.units.fits(with.units, with.side, with.at)}
		"call_go":                 # a player's call for help: whoever is first looks after it
			if not (with.get("who") is int or with.get("who") is float):
				return _no("There is no such question.", "wrong")
			var call_: Dictionary = mode.take(_whole(with.who), _name(who))
			return {"ok": true, "at": call_.get("at", [])} if not call_.is_empty() else _no("Somebody else is looking after this call already.", "gone")
		"idle":
			return {"ok": true, "idle": mode.units.idle()} if mode.units != null and "units" in may.may else _no("There is no such question.", "wrong")
		"why_not":
			var n = with.get("event")
			if mode.story == null or not n is String or not mode.story.events_of_the_scenario().has(n):
				return _no("This trigger isn't there any more.", "gone")
			return {"ok": true, "why_not": mode.story.why_not(n)}
	return _no("There is no such question.", "no_door")


static func _whole(v) -> int:
	return int(v) if (v is int or v is float) and is_finite(v) and absf(v) < 1e9 else 0


# What another window hears. Whatever takes a step back stays here: a changed copy of it would be a way around every check.
static func _outside(done: Dictionary) -> Dictionary:
	var out := {"ok": done.ok, "text": done.get("text", ""), "why": done.get("why", ""), "made": done.get("made", [])}
	for key in ["code", "since", "step", "partly"]:
		if done.has(key):
			out[key] = done[key]
	if not done.ok and not out.has("code"):
		out["code"] = "no"
	return out


# The numbers that are the same everywhere become the battle's own. Only after the gate, which lets none of those through.
func _taken_in(x, key := ""):
	if x is Dictionary:
		var out := {}
		for k in x:
			out[k] = _taken_in(x[k], k)
		return out
	if x is Array:
		return x.map(func(v): return _taken_in(v, key))
	if x is String and x.begins_with("@") and key in ["who", "vehicle", "near"]:
		var number: String = x.substr(1)
		var one = by_number.call(int(number)) if number.is_valid_int() and number.length() < 10 else null
		return mode.units.hand.number(one) if is_instance_valid(one) and mode.units != null else "#0"
	return x


## Somebody leaves the view, or can't have it open now. `why` is for them. What they led stays as it is.
func go_out(who: int, why := "") -> void:
	if who == OWN:
		return mode.close(why)
	_asked.erase(who)
	if not _in.erase(who):
		return
	if why != "":
		told.emit(who, {"m": "closed", "why": why})
	mode.showed.emit(anyone())
	mode.set_process(anyone())


func all_out(why := "") -> void:
	for who in _in.keys():
		go_out(who, why)


## Somebody has the mode no longer, for good: it was taken from them, or they have left. What they led goes back at once. What
## they placed stays, and so do their steps, in case they come back.
func lost(who: int, why := "") -> void:
	go_out(who, why)
	_without.erase(who)
	if _leads():
		mode.control.give_back_from(who)


func _leads() -> bool:
	return mode.control != null and not mode.off.has("control") and mode.control.has_method("give_back_from")


## Asked once a second, also while the view is closed: whoever has no right to it any more leaves it at once. What they led goes
## back a moment later, because somebody who comes into the battle may only be counted as agreed after a look or two.
func look_at_rights() -> void:
	var holders: Array = mode.control.holders() if _leads() else []
	for who in holders.filter(func(x): return x < 0):
		_look_for_seat(who)
	for who in _in.keys() + holders.filter(func(x): return x >= 0 and not _in.has(x)):
		var may := rights_of(who)
		if may.on:
			_without.erase(who)
			continue
		if who != OWN:                       # the mode sees to that itself
			go_out(who, str(may.get("why", "")))
			if waits.call(who):              # they may be back in a moment. If not, `lost` comes.
				_without.erase(who)
				continue
		_without[who] = _without.get(who, 0) + 1
		if _without[who] >= 3:
			_without.erase(who)
			if who in holders:
				mode.control.give_back_from(who)


# --- After loading. A save knows no persons, only seats ---

## Stands for whoever has this seat now, until `look_at_rights` has found them.
func whoever_has(seat: String) -> int:
	if not seat in _seats:
		_seats.append(seat)
	return -1 - _seats.find(seat)


# It becomes theirs if they may lead from above. If nobody comes for it, it goes back to whoever led it before.
func _look_for_seat(who: int) -> void:
	var seat := seat_of(who)
	for x in [OWN] + _people.keys():
		if seat != "" and seat_of(x) == seat:
			var may := rights_of(x)
			if may.on and "control" in may.may:
				_without.erase(who)
				return mode.control.hand_over(who, x)
	_without[who] = _without.get(who, 0) + 1
	if _without[who] >= BACK_IN:
		_without.erase(who)
		mode.control.give_back_from(who)


## Asked anew each time, so that nobody's yes outlives them.
func rights_of(who) -> Dictionary:
	if who is String or who == OWN:
		return mode._rights()
	if mode.rights == null or mode.rights.get_method_argument_count("now") == 0:
		return {"on": false, "why": "Only the host can use Gods Eye View in this battle.", "may": [], "alone": false}
	var may: Dictionary = mode.rights.now(who)
	return may.merged({"alone": false}, true)


## The seat of somebody, and their side. "" if they have none.
func seat_of(who) -> String:
	if who is String or who == OWN:
		return str(mode.battle._start.get("seat", ""))
	if who < 0:
		return _seats[-1 - who] if -who <= _seats.size() else ""
	return seat_of_person.call(who)


func side_of(who) -> String:
	return str(mode.battle.scenario().get("seats", {}).get(seat_of(who), {}).get("side", ""))


## For everybody who has it open.
func note_all(message: Dictionary) -> void:
	for who in _in:
		told.emit(who, message)
	if mode.is_open():
		mode.told.emit(message)


## A line for whoever gave an order, wherever they sit.
func note(who, message: Dictionary) -> void:
	if who is int and who != OWN:
		if _in.has(who):
			told.emit(who, message)
	else:
		mode.told.emit(message)


# --- Changes: the one door -------------------------------------------------------------------------

## Does one thing. {"ok": true, "made", "text", "undo"} or {"ok": false, "code", "why"}.
func act(who, action: Dictionary) -> Dictionary:
	if not (mode.is_open() if who is String else is_in(who)):
		return _no("Gods Eye View isn't open.", "not_yours")
	if _busy:                      # a part has to use its own functions, or taking back would lose track
		return _no("Something else is being changed.", "busy")
	var wrong: String = _actions.wrong(action)
	if wrong != "":
		return _no(wrong, "wrong")
	var may := rights_of(who)
	if not may.on:
		go_out(OWN if who is String else who, str(may.get("why", "")))
		return _no(str(may.get("why", "")), "not_yours")
	for right in _actions.rights_for(action):
		if not right in may.may:
			return _no("This battle doesn't allow that.", "not_yours")
	if not who is String and who != OWN and _is_off_the_map(action):     # the window at the battle and its helpers get the nearest place, as ever
		return _no("This place is outside of the map.")
	var paid := {}
	if counting != null and not counting.of(who).is_empty():
		paid = counting.look(who, action)
		if paid.why != "":
			return _no(paid.why)
		action = paid.action
	if not who is String:
		_asked.erase(who)
	_begin(who)
	var done := _many(action, may) if action.a == "many" else _one(action, may)
	if not paid.is_empty() and done.get("partly", false):      # with limits all of it is done, or nothing
		_do_all(done.undo, may)
		done = _no(done.why)
	_end()
	if not paid.is_empty() and done.ok:
		counting.did(paid, done)
		if who is String and done.has("paid"):
			done["undo"] = null                # a helper takes back by itself, and nobody would see what that gives back
	if done.ok and mode.battle.is_adopted() and mode.skirmish != null:
		mode._say_aloud(action)
	if done.ok or done.get("partly", false):
		_write_down(done, who)
		if not who is String:
			done["step"] = history.did(who, action, done.get("made", []), done.get("undo"), done.get("text", ""))
			if done.has("paid"):
				counting.is_step(done.step, done.paid)
			mode.acted.emit(action)
		mode._diary(action if done.ok else {"a": "many", "actions": action.actions.slice(0, done.good)}, done, _tag(who))
	return done


# Right at the edge the parts move it inwards a little by themselves.
func _is_off_the_map(action: Dictionary) -> bool:
	if action.a == "many":
		return action.actions.any(_is_off_the_map)
	var field = mode.battle.field
	for key in ["at", "from", "against"]:
		var at = action.get(key)
		if at is Array and field.has_method("inside"):
			var there := Vector3(at[0], 0, at[1])
			var off: Vector3 = (there - field.inside(there)).abs()
			if maxf(off.x, off.z) > OFF:
				return true
	return false


func _begin(who) -> void:
	_busy = true
	acting = who


func _end() -> void:
	_busy = false
	acting = OWN


# How the diary (keep.gd) tells people apart.
static func _tag(who) -> String:
	return who if who is String else "" if who == OWN else str(who)


func _name(who) -> String:
	return who if who is String else "" if who == OWN else clean.call(name_of.call(who), 40)


func _one(action: Dictionary, may := {}) -> Dictionary:
	if action.a == "time":
		return mode.pause(action.paused) if may.get("alone", false) else _no("With other players the battle can't be paused.")
	var n: String = _actions.LIST[action.a].part
	if mode.get(n) == null or mode.off.has(n):
		return _no(mode.off.get(n, "This part isn't there."))
	var units = mode.units if mode.units != null and not mode.off.has("units") else null
	if action.a in ["order", "clear_queue", "unqueue", "own", "players"] and units != null and not mode.off.has("control"):
		var parts: Array = units.apart(action)
		if not parts.is_empty():
			return _both(parts, may)
		var later = units.after_the_ride(action)
		if later != null:
			return later
	var rides: Array = units.take_over(action.get("who", []) + [action.get("vehicle", "")]) if action.a in ENDS_RIDES and units != null else []
	var part = mode.get(n)
	var done = part.call("act_" + action.a, action) if part.has_method("act_" + action.a) else null
	if not rides.is_empty() and (not done is Dictionary or not done.get("ok", false)):
		units.ride_on(rides)
	if not done is Dictionary:
		return _no("This doesn't work yet.")
	if done.get("ok", false):
		if not rides.is_empty():
			done["ended"] = rides.map(func(x): return x[3])       # for a kept scenario
		mode.battle.nudge()
		if acting is String or acting == OWN:
			mode.touched(action.get("who", []))
	return done


# The same for those who ride in and for the others. If the others can't do it, nobody does.
func _both(parts: Array, may: Dictionary) -> Dictionary:
	var done := _one(parts[-1], may)
	if parts.size() == 1 or not done.get("ok", false):
		return done
	var more := _one(parts[0], may)
	if not more.get("ok", false):
		return done
	for key in ["made", "undo", "ended"]:
		if done.get(key) is Array or more.get(key) is Array:
			done[key] = (more[key] if more.get(key) is Array else []) + (done[key] if done.get(key) is Array else [])
	done["text"] = ". ".join([done.get("text", ""), more.get("text", "")].filter(func(x): return x != ""))
	return done


# What came before a failure stays, and can be taken back like the whole.
func _many(action: Dictionary, may: Dictionary) -> Dictionary:
	var undo = []
	var made := []
	var ended := []
	var good := 0
	var why := ""
	for x in action.actions:
		var done := _one(x, may)
		if not done.ok:
			why = done.why
			break
		good += 1
		made.append_array(done.get("made", []))
		ended.append_array(done.get("ended", []))
		if done.get("undo") is Array:
			undo = done.undo + undo
	if good == 0:
		return _no(why)
	return {"ok": why == "", "partly": why != "", "good": good, "why": why, "made": made, "undo": undo, "ended": ended, "text": action.get("text", "%d changes" % good)}


static func _no(why: String, code := "no") -> Dictionary:
	return {"ok": false, "why": why, "code": code}


# For the log that everybody with the mode reads.
func _write_down(done: Dictionary, who) -> void:
	changed_by[OWN if who is String else who] = true
	if done.get("text", "") != "":
		mode.was_used()
		_say_in_log(done.text, who)
	mode.look_soon()
	changed.emit()


func _say_in_log(text: String, who) -> void:
	var name_ := _name(who)
	log.append({"t": mode.battle.time(), "text": text if name_ == "" else "%s: %s" % [name_, text]})
	log = log.slice(-MOST_LOG)


# --- Taking back ------------------------------------------------------------------------------------

## The texts of what this person would take back and do again: {"undo", "redo", "undo_step", "redo_step"}.
func steps_of(who: int) -> Dictionary:
	var back: Dictionary = history.next(who)
	var forth: Dictionary = history.next(who, true)
	return {"undo": back.get("text", ""), "redo": forth.get("text", ""), "undo_step": back.get("n", 0), "redo_step": forth.get("n", 0)}


## The own last step. With `step` only if it is still that one. If somebody else has changed the same thing since, the first
## answer says who, and nothing is done without `anyway`. That a second press means it is asked here, too, for windows that
## don't send it: whoever was asked about a step and does nothing else in between has said so.
func turn(who: int, again := false, step := 0, anyway := false) -> Dictionary:
	var one: Dictionary = history.next(who, again)
	if one.is_empty():
		return _no("There is nothing to do again." if again else "There is nothing to take back.", "gone")
	if step != 0 and one.n != step:
		return _no("That isn't your last step any more.", "gone")
	return _turn_round(who, one, anyway or step == 0 and _asked.get(who, 0) == one.n)


## Any step, whoever did it. For the leader of the battle.
func take_back_step(who: int, step: int, anyway := false) -> Dictionary:
	var one: Dictionary = history.step(step)
	if one.is_empty() or one.undone:
		return _no("That can't be taken back any more.", "gone")
	return _turn_round(who, one, anyway)


func _turn_round(by: int, one: Dictionary, anyway: bool) -> Dictionary:
	if not is_in(by) or _busy:
		return _no("Gods Eye View isn't open.", "not_yours")
	var again: bool = one.undone
	var may := rights_of(by)
	if not may.on or one.back.any(func(x): return _actions.rights_for(x, not again).any(func(right): return not right in may.may)):
		return _no("This battle doesn't allow that.", "not_yours")
	var since: Array = history.since(one).filter(func(x): return x.who != by)
	if not since.is_empty() and not anyway:
		_asked[by] = one.n
		var names := since.map(func(x): return "The host" if x.who == OWN else _name(x.who))
		return _no("%s changed this after you. Once more does it all the same." % " and ".join(names), "no").merged({"step": one.n, "since": since.map(func(x): return {"who": x.who, "thing": x.thing, "what": x.what})})
	_asked.erase(by)
	var is_paid: bool = counting != null and counting.is_paid(one.n)
	if is_paid:
		var why: String = counting.stays(one.n)
		if why != "":
			return _no(why)
	_begin(by)
	var got := _do_all(one.back, may)
	if is_paid:
		got.turned = []                    # doing it again would be for nothing
		if got.why == "":
			counting.gave_back(one.n)
	_end()
	mode.look_soon()
	changed.emit()
	var out := _after(got, one.text, "Done again: %s" if again else "Taken back: %s")
	if not got.rest.is_empty() and not one.tried:
		if got.good == 0:
			history.left_over(one.n, got.rest)
			return _no("%s Make room and try it again." % got.why)
		history.turned_round(one.n, got.turned, by, not since.is_empty())
		history.rest_of(one, got.rest)
	elif got.good == 0:
		history.left_over(one.n, [])
		return _no(got.why if again else "That can't be taken back any more. " + got.why, "gone")
	else:
		history.turned_round(one.n, got.turned, by, not since.is_empty())
	_say_in_log(out.text, by)
	if one.action.is_empty():            # the rest of a step that the diary has already
		pass
	elif by == one.who:
		mode._diary({"a": "redo" if again else "undo"}, out, _tag(by))
	elif mode.keep != null and not mode.off.has("keep"):
		mode.keep.took_back(one.action, _tag(one.who))
	return out


## For a helper, which remembers its steps itself: does `actions`, as `act` gave them in `undo`.
func take_back(actions: Array, text: String, action: Dictionary) -> Dictionary:
	if not mode.is_open() or _busy:
		return _no("Gods Eye View isn't open.", "not_yours")
	if actions.is_empty():
		return _no("There is nothing to take back.", "gone")
	var may := rights_of(OWN)
	if not may.on or actions.any(func(x): return _actions.rights_for(x, true).any(func(right): return not right in may.may)):
		return _no("This battle doesn't allow that.", "not_yours")
	_begin("")
	var got := _do_all(actions, may)
	_end()
	mode.look_soon()
	changed.emit()
	if got.good == 0:
		return _no(("%s Make room and try it again." if not got.rest.is_empty() else "%s") % got.why)
	var out := _after(got, text, "Taken back: %s")
	_say_in_log(out.text, OWN)
	if mode.keep != null and not mode.off.has("keep"):
		mode.keep.took_back(action)
	return out


func _after(got: Dictionary, text: String, say: String) -> Dictionary:
	return {"ok": true, "why": got.why, "text": say % text, "made": got.made}


# What takes something back is made of the same actions, and says itself how it is taken back in turn: `turned`. `rest` is what may
# work in a moment, and what builds on it.
func _do_all(actions: Array, may: Dictionary) -> Dictionary:
	var out := {"good": 0, "why": "", "turned": [], "made": [], "rest": []}
	var answers := _one_by_one(actions, may)
	for i in answers.size():
		var done: Dictionary = answers[i]
		if done.ok:
			out.good += 1
			out.made.append_array(done.get("made", []))
			if done.get("undo") is Array:
				out.turned = done.undo + out.turned
			continue
		if done.get("later", false) or not out.rest.is_empty():
			out.rest.append(actions[i])
		if out.why == "":
			out.why = done.why                 # the battle went on, and some of it may be gone
	return out


# The answers of all of them. What only tells groups something goes in one go as far as it stands together.
func _one_by_one(actions: Array, may: Dictionary) -> Array:
	var out := []
	var together := []
	for x in actions + [null]:
		if x != null and mode.control != null and not mode.off.has("control") and _actions.LIST[x.a].part == "control":
			together.append(x)
			continue
		if not together.is_empty():
			var now := together
			out.append_array(mode.control.at_once(func() -> Array: return now.map(func(y): return _one(y, may))))
			together = []
		if x != null:
			out.append(_one(x, may))
	return out
