extends Node
## Gods Eye View: the host leaves their team for a moment and changes the running battle from above. This file goes in and
## out, asks whether it's allowed, and passes every change through one door, `act`, which also remembers how to take it back.
## What the changes do is in the other files of this folder. docs/gods-eye.md has the whole of it.

signal told(message: Dictionary)          # to the screen: opened, closed, picture, did, and what the view says
signal log_line(text: String)
signal acted(action: Dictionary)          # the host did this
signal showed(on: bool)                   # the mode is in use, or no longer. Joined players see a sign

const PICTURE_EVERY := 0.25
const ASK_EVERY := 1.0
const CALL_LEADS := 30.0                  # seconds of battle for which the key leads to whoever called
## The files of the mode. One that is missing, or misses something in the game, switches off only what it does.
const PARTS := {"units": "gods_eye/units.gd", "control": "gods_eye/control.gd", "story": "gods_eye/live_story.gd", "rights": "gods_eye/rights.gd", "keep": "gods_eye/keep.gd", "skirmish": "gods_eye/skirmish.gd", "view": "game/live_view.gd", "commander": "assistant/commander.gd"}
const FROM_VIEW := ["pointed", "clicked", "boxed", "dragged"]
const FOR_VIEW := ["chosen", "hold", "drop", "go", "keys", "hands", "glance", "spots"]

var battle: Node                          # game/battle.gd
var field: RefCounted
var load_part: Callable
var words_list := {}
var others := func(_units: int) -> Dictionary: return {}   # {"here", "late", "heavy", "calls", "muted"}, from online/gods_eye.gd
var take_call := func(_who: int) -> Dictionary: return {}      # from there, too: a player's call that the host looks after now
var mute := func(_who: int, _on: bool) -> void: pass
var alone := func() -> bool: return true  # nobody else is in this battle
var units
var control
var story
var rights
var skirmish                              # a normal skirmish that the Box didn't start
var api                                   # DefiladeSE's
var key := func() -> String: return ""   # the key that leads here
var commander                             # an AI program that leads a side for the host, through a folder on this PC
var keep                                  # writes down what the host built, and says what they did
var own_side := func() -> String: return ""   # the side the host leads
var only_above := func(_who) -> bool: return false      # whether somebody's role has a side, but nobody there to lead (`only_from_above` in online/cast.gd)
var settings: RefCounted
var home := ""                            # the folder of the mod
var view
var used := false                         # in this battle, by at least one change
var meanwhile := "go_on"                  # what the host's own team does: "go_on", "ai", "hold"
var without := []                         # parts that this program has no use for
var off := {}                             # part -> why it doesn't work
var desk                                  # battle_desk.gd: every change goes through it, also those of people at other windows

var _actions: GDScript
var _open := false
var _inside := false                      # the main screen shows the battle from above
var _window := false                      # the map is open in a window of its own
var _attended := false                    # an AI commander is at work, whatever the screens show
var _chosen := []
var _count := 0
var _next_picture := 0.0
var _for_view := {}               # the picture that the 3D view gets in the next frame
var _next_ask := 0.0
var _allowed := {}
var _paused := false                      # by us
var _triggers_at := -1.0            # the next look at the host's triggers; negative while the host isn't there
var _ticked := 0.0
var _next_look := 0.0
var _call := {}                          # who called last while the mode was closed, and "until" when the key leads there
var _hint := false                        # the player hasn't been told yet that this exists
var _covered := []                        # actions that give the host's own team back
var _looked_at := {}                      # group -> what the picture says about it
var _to_look_at := []                     # groups whose turn is still to come
var _kinds := []
var _touched := {}                        # groups the host changed by hand meanwhile


func setup(load_part_: Callable, battle_: Node, words_list_: Dictionary) -> bool:
	load_part = load_part_
	battle = battle_
	field = battle.field
	words_list = words_list_
	_actions = load_part.call("gods_eye/actions.gd")
	var desk_script = load_part.call("gods_eye/battle_desk.gd")
	var history = load_part.call("gods_eye/history.gd")
	if _actions == null or desk_script == null or history == null:
		return false
	desk = desk_script.new()
	desk.setup(self, _actions, history.new())
	for n in PARTS:
		if n in without:
			off[n] = "Not in this program."
			continue
		var script = load_part.call(PARTS[n])
		if not script is GDScript:
			off[n] = "This part isn't built yet."
			continue
		var part = script.new()
		set(n, part)
		if part is Node:
			add_child(part)
		if part.has_method("setup"):
			if n == "skirmish":
				part.setup(self, api)
			else:
				part.setup(self)
	if view != null and view.has_signal("said"):
		view.said.connect(_view_said)
	battle.told.connect(_battle_told)
	battle.ticked.connect(_battle_ticked)
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## The unit types of this scenario, as in its file.
func unit_types() -> Dictionary:
	return battle.scenario().get("unit_types", {})


## The land of this battle for a flat map: {"survey", "map"}, the second as in the scenario's file. Takes a moment.
func land() -> Dictionary:
	return {"survey": battle.maps.survey_now(), "map": battle.scenario().get("map", {})}


## The story engine of this battle, or null.
func engine():
	return battle.engine()


# Queues go on also while the mode is closed.
func _battle_ticked(time: float) -> void:
	var passed := time - _ticked
	_ticked = time
	# At the start a player needs the goal, not this.
	if _hint and time >= 90.0:
		_hint = false
		if not _open and _rights().on:
			told.emit({"m": "hint", "key": key.call()})
	if control != null and not off.has("control") and passed > 0.0:
		control.tick(passed)
		if units != null and not off.has("units"):
			units.tick()
	if passed > 0.0:
		desk.tick(passed)
		_look_for_a_no(passed)
	_look_at_triggers(time)


# Twice a second is soon enough to say that one of the host's triggers went off, and only while they look from above. What
# happened meanwhile isn't news any more, so the first look only counts.
func _look_at_triggers(time: float) -> void:
	if story == null or off.has("story") or not is_inside():
		_triggers_at = -1.0
		return
	if time < _triggers_at and time > _triggers_at - 1.0:
		return
	var went: Dictionary = story.went_off(_triggers_at < 0.0)
	_triggers_at = time + 0.5
	if not went.is_empty():
		told.emit({"m": "note", "who": went.who, "text": went.text, "good": true})


# Also while the mode is closed: whoever takes back their yes gets back what the host took from them. A moment later, because
# somebody who comes into the battle may only be counted as agreed after a look or two.
func _look_for_a_no(passed: float) -> void:
	_next_look -= passed
	if _next_look > 0.0:
		return
	_next_look = 1.0
	desk.look_at_rights()


# --- In and out --------------------------------------------------------------------------------

## Whether changes can be made: from inside, or only through the map in its own window while the host plays on.
func is_open() -> bool:
	return _open


## Whether the battle on the main screen is seen from above. Otherwise the host leads their team as always.
func is_inside() -> bool:
	return _inside


## Whether there is a battle in which the key means something.
func is_near() -> bool:
	return _open or battle.is_ == battle.Is.RUNNING or battle.is_ == battle.Is.IDLE and skirmish != null and skirmish.is_here()


## Why it can't be opened now, in words for the player. "" if it can.
func why_not() -> String:
	var foreign: bool = battle.is_ == battle.Is.IDLE and skirmish != null and skirmish.is_here()
	if battle.is_ != battle.Is.RUNNING and not foreign:
		return "Gods Eye View works once the battle has begun."
	_allowed = _rights()
	return "" if _allowed.on else str(_allowed.get("why", "Gods Eye View isn't allowed in this battle."))


## With `only_window` the main screen stays as it is: the host plays on, and the map in its own window is there for changes.
func open(only_window := false) -> String:
	if _open:
		return "" if only_window or _inside else _go_in()
	return _begin_to("window" if only_window else "inside")


# `what`: the reason to be open, "inside", "window" or "attended".
func _begin_to(what: String) -> String:
	var why := why_not()
	if why == "" and battle.is_ == battle.Is.IDLE:
		why = battle.adopt()          # a skirmish. From now on it's a battle like ours, only without a story
	if why != "":
		return why
	_look_for_missing()
	_open = true
	_next_ask = ASK_EVERY
	_next_picture = 0.0
	_touched = {}
	if what == "inside":
		why = _go_in()
		if why != "":
			_open = false
			return why
	_window = what == "window"
	_attended = what == "attended"
	set_process(true)
	showed.emit(true)
	told.emit({"m": "opened", "inside": _inside, "window": _window})
	_tell_picture()
	return ""


func _go_in() -> String:
	if view != null and not off.has("view"):
		var why := str(view.open())
		if why != "":
			return why
	_inside = true
	_cover(meanwhile)
	if is_processing():                    # from the window. Otherwise "opened" says it
		told.emit({"m": "inside", "on": true})
		_next_picture = 0.0
	if not _call.is_empty() and battle.time() <= _call.until and battle.time() > _call.until - CALL_LEADS - 1.0:      # and not one of the battle before
		_go_to_call(_call.who, false, _call.at)
	_call = {}
	return ""


## A player asks the host to look. Whoever is up here reads it with the rest, and otherwise the key leads there for a while.
func hear_call(message: Dictionary) -> void:
	if battle.is_ != battle.Is.RUNNING:
		return
	_call = {} if _inside else {"who": message.who, "at": message.get("at", []), "until": battle.time() + CALL_LEADS}
	told.emit(message.merged({"key": key.call()}))
	_next_picture = 0.0


# `at`: where to, if the call has left the list meanwhile.
func _go_to_call(who: int, stay := false, at := []) -> void:
	at = take(who).get("at", at)
	if not at.is_empty() and not stay:
		_tell_view({"m": "go", "at": at})
	_next_picture = 0.0


## Somebody looks after a player's call now: `by` is their name, "" for the host. {} if the call isn't there any more.
func take(who: int, by := "") -> Dictionary:
	var got: Dictionary = take_call.call(who, by) if take_call.get_argument_count() > 1 else take_call.call(who)
	if not got.is_empty():
		_next_picture = 0.0
		desk.changed.emit()
	return got


# Back to leading the team, at once.
func _go_out() -> void:
	_inside = false
	_pause(false)
	if view != null and not off.has("view"):
		view.close()
	if field.is_open():
		_cover("")


## Back to leading the team. With the map in its own window the mode stays on, unless `all`.
func leave(all := false) -> void:
	if all or not (_window or _attended) or not _inside:
		return close("", true)
	_go_out()
	told.emit({"m": "inside", "on": false})
	_next_picture = 0.0


## The map in its own window: opens or closes it, whatever the main screen shows. "" or why it can't be opened.
func beside(on: bool) -> String:
	if on and not _open:
		return open(true)
	if _open and on != _window:
		_set_window(on)
	return ""


## An AI commander begins its work, or ends it. While it works the mode stays on, also when the host leads their team and no
## screen of ours is open: for the others in a match that is the same thing as the host being up here. "" or why not.
func attend(on: bool) -> String:
	if on and not _open:
		return _begin_to("attended")
	_attended = on
	if not on and _open and not _inside and not _window:
		close()
	return ""


## The end of the mode. `why` is said to the player when it wasn't their own wish. Nothing here waits for a frame.
## `by_hand`: they left by themselves. Whoever leads no side then only watches, and hears how to come back up.
func close(why := "", by_hand := false) -> void:
	if not _open:
		return
	_open = false
	set_process(desk.anyone())
	if _inside:
		_go_out()
	# Whoever closes it from the map's own window: that window can't say any more that it is gone.
	if view != null and view.has_method("hands_off"):
		view.hands_off(false)
	_window = false
	_attended = false
	_chosen = []
	showed.emit(desk.anyone())
	told.emit({"m": "closed", "why": why}.merged({"watch": true} if by_hand and _leads_nobody(desk.OWN) else {}))


## The key was pressed. With Shift it opens the map in its own window, or closes it.
func toggle(with_window := false) -> void:
	if with_window and _open:
		return _set_window(not _window)
	if _inside:
		return leave()
	var why := open(with_window)
	if why != "":
		told.emit({"m": "refused", "why": why})


## The mod is being taken out while the game runs on.
func let_go() -> void:
	close()
	if commander != null:
		commander.let_go()
	if skirmish != null:
		skirmish.let_go()
	if view != null and view.has_method("let_go"):
		view.let_go()


# A battle that is over, or begins anew, leaves nothing to take back.
func _battle_told(message: Dictionary) -> void:
	match message.get("m"):
		"end", "left", "problem", "released":
			close("The battle is over." if message.m == "end" else "")
			desk.all_out("The battle is over.")
		"ready", "adopted", "continued":
			close()
			desk.all_out()
			desk.begin()
			_count = 0
			used = false
			_ticked = 0.0
			_hint = message.m == "ready"
			_look_for_missing()
			for part in [units, control, story, keep, commander]:
				if part != null and part.has_method("begin"):
					part.begin()
			if message.m == "continued":
				_ticked = battle.time()
				_load(message.get("above", {}))


## What a save of this battle has to remember of us. {} if nothing was changed. Steps back aren't kept.
func save() -> Dictionary:
	if not used:
		return {}
	var out := {"count": _count}
	for n in ["control", "keep", "story", "units"]:
		if get(n) != null:
			out[n] = get(n).save()
	if desk.counting != null:
		out["limits"] = desk.counting.save()
	return out


# The battle goes on from a save. The host's changes to the mission are there already. This comes from a file, so each part
# takes only what has the right shape.
func _load(saved: Dictionary) -> void:
	if saved.is_empty():
		return
	used = true
	_count = maxi(0, int(saved.count)) if saved.get("count") is int else 0
	for n in ["control", "keep", "story", "units"]:
		if get(n) != null and saved.get(n) is Dictionary:
			get(n).load_state(saved[n])
	if desk.counting != null and saved.get("limits") is Dictionary:
		desk.counting.load_state(saved.limits)


func _look_for_missing() -> void:
	for n in PARTS:
		var part = get(n)
		if part == null or not part.has_method("missing"):
			continue
		var lost: Array = part.missing()
		if lost.is_empty():
			off.erase(n)
		else:
			off[n] = "Defilade has changed, and this part needs an update of The Scenario Box."
			log_line.emit("Missing in this version of the game: " + ", ".join(lost))


# Asked anew each time, so that nobody's yes outlives them.
func _rights() -> Dictionary:
	if rights != null:
		return rights.now()
	if skirmish != null and skirmish.is_here():
		var why: String = skirmish.why()
		return {"on": why == "", "why": why, "may": _actions.RIGHTS if why == "" else [], "alone": alone.call()}
	if alone.call():
		return {"on": true, "why": "", "may": _actions.RIGHTS, "alone": true}
	return {"on": false, "why": "Gods Eye View only works alone for now.", "may": [], "alone": false}


# The host's own team while nobody leads it. "" gives everything back, as far as nobody touched it meanwhile: what the parts
# say about taking their own work back is enough for that.
func _cover(how: String) -> void:
	if control == null or off.has("control"):
		return
	var side: String = own_side.call()
	if how == "":
		var back := _covered
		_covered = []
		control.at_once(func() -> Array: return back.map(_covered_do))
	elif how == "ai" and side != "" and not control.side(side).ai:
		_covered = _covered_do({"a": "side_ai", "side": side, "on": true})
	elif how == "hold" and side != "":
		var who: Array = battle.scenario().get("groups", {}).keys().filter(func(n: String) -> bool:
			var g: Dictionary = battle.about(n)
			return not g.is_empty() and g.side == side and g.owner == "player" and g.men + g.vehicles > 0 and not _touched.has(n))
		if not who.is_empty():
			_covered = _covered_do({"a": "order", "who": who, "do": "stop"})
	battle.nudge()


func _covered_do(action: Dictionary) -> Array:
	if action.has("who") and action.who.any(func(n): return _touched.has(n)):
		return []
	var done = control.call("act_" + action.a, action) if control.has_method("act_" + action.a) else null
	return done.undo if done is Dictionary and done.get("ok", false) and done.get("undo") is Array else []


# --- Changes: the one door ---------------------------------------------------------------------

## Whether an action from a file has the right shape.
func is_action(action: Dictionary) -> bool:
	return _actions.wrong(action) == ""


## Does one thing. {"ok": true, "made", "text"} or {"ok": false, "why"}.
## `by` is a helper that does it for the host, such as an AI program. It stands in the log, and Undo of the host leaves it
## alone: the answer holds in `undo` what takes it back, for `take_back`. Everybody else goes through battle_desk.gd.
func act(action: Dictionary, by := "") -> Dictionary:
	return desk.act(desk.OWN if by == "" else by, action)


## Takes back one step that a helper did: `undo` as `act` gave it, and what it was.
func take_back(undo_: Array, text: String, action: Dictionary) -> Dictionary:
	return desk.take_back(undo_, text, action)


# In a skirmish the others have no screen of ours that could show it. Only what is for everybody, because everybody reads the chat.
func _say_aloud(action: Dictionary) -> void:
	for a in action.actions if action.a == "many" else [action]:
		if a.a == "say" and a.get("to", "everyone") == "everyone":
			skirmish.tell(a.text)


func _diary(action: Dictionary, done: Dictionary, by := "") -> void:
	if keep != null and not off.has("keep"):
		keep.did(action, done, battle.time(), by)


## By the host's own hand, so what covers for their team leaves these alone.
func touched(who: Array) -> void:
	for x in who:
		_touched[x] = true


## Something was changed in this battle, whoever did it.
func was_used() -> void:
	if not used:
		used = true
		showed.emit(desk.anyone())


## The screens hear of it at once and not with the next turn.
func look_soon() -> void:
	_next_picture = 0.0
	_looked_at = {}


func _no(why: String) -> Dictionary:
	return {"ok": false, "why": why}


## Whether a change is under way. What the battle says meanwhile comes before the change is written down.
func is_busy() -> bool:
	return desk.is_busy()


func undo() -> Dictionary:
	return desk.turn(desk.OWN)


func redo() -> Dictionary:
	return desk.turn(desk.OWN, true)


## Only for somebody who is alone. The desk has asked for that.
func pause(on: bool) -> Dictionary:
	_pause(on)
	return {"ok": true, "text": "", "undo": null}


func _pause(on: bool) -> void:
	if on == _paused:
		return
	_paused = on
	get_tree().paused = on


## A name for something the host makes. `kind` is "group", "event", "place".
func new_name(kind := "group") -> String:
	while true:
		_count += 1
		var n := "eye_%s_%d" % [kind, _count]
		if ["groups", "events", "places", "goals", "talks", "people"].all(func(part): return not battle.scenario().get(part, {}).has(n)):
			return n
	return ""


# --- Messages ----------------------------------------------------------------------------------

## From the screen.
func hear(message: Dictionary) -> void:
	if not _open:
		return
	match message.get("m"):
		"act":
			var action = message.get("action")
			_answer(act(action) if action is Dictionary else _no("There is no such action."), message)
		"undo":
			_answer(undo(), message)
		"redo":
			_answer(redo(), message)
		"commander":
			if commander != null and not off.has("commander"):
				commander.hear(message)
				_next_picture = 0.0
		"meanwhile":
			if message.get("how") in ["go_on", "ai", "hold"]:
				meanwhile = message.how
				if _inside:
					_cover("")
					_cover(meanwhile)
				_next_picture = 0.0
		"close":
			leave(message.get("all", false) == true)
		"inside":
			if not _inside:
				_go_in()
		"window":
			_set_window(message.get("on", false) == true)
		"call_go":
			_go_to_call(int(message.get("who", -1)), message.get("stay", false) == true)
		"call_mute":
			mute.call(int(message.get("who", -1)), message.get("on", true) == true)
			_next_picture = 0.0
		"chosen":
			_chosen = message.get("who", [])
			_tell_view(message)
		_:
			if message.get("m") in FOR_VIEW:
				_tell_view(message)


# The map in its own window. The screen draws it, and closing it while the host plays ends the mode.
func _set_window(on: bool) -> void:
	_window = on
	if not on and not _inside and not _attended:
		return close("", true)
	told.emit({"m": "window", "on": on})


func _tell_view(message: Dictionary) -> void:
	if (_inside or message.get("m") in ["go", "hands"]) and view != null and not off.has("view"):
		view.hear(message)


func _view_said(message: Dictionary) -> void:
	if message.get("m") == "close":
		leave()
	elif _inside and message.get("m") in FROM_VIEW:
		told.emit(message)


func _answer(done: Dictionary, message: Dictionary) -> void:
	if not _open:
		return
	told.emit({"m": "did", "n": message.get("n", 0), "ok": done.ok, "text": done.get("text", ""), "why": done.get("why", ""), "made": done.get("made", [])})
	_tell_picture()


func _process(seconds: float) -> void:
	if battle.is_ != battle.Is.RUNNING or not field.is_open():
		close()
		return desk.all_out("The battle is over.")
	_look_at_some(seconds)
	if not _open:                          # only others have it open, at their windows
		return
	_next_ask -= seconds
	if _next_ask <= 0.0:
		_next_ask = ASK_EVERY
		_allowed = _rights()
		if not _allowed.on:
			return close(str(_allowed.get("why", "")))
		if not _allowed.get("alone", false):
			_pause(false)                  # somebody came in
	if not _for_view.is_empty():
		_tell_view(_for_view)
		_for_view = {}
	_next_picture -= seconds
	if _next_picture <= 0.0:
		_tell_picture(false)


# In a big battle, looking at every group takes several milliseconds. So each frame looks at a few of them, and the next
# picture is made from that. After something was changed, all of them are looked at once.
func _look_at_some(seconds: float) -> void:
	var all: Dictionary = battle.scenario().get("groups", {})
	if _to_look_at.is_empty():
		_to_look_at = all.keys()
	for i in ceili(all.size() * seconds / PICTURE_EVERY):
		if _to_look_at.is_empty():
			return
		var n: String = _to_look_at.pop_back()
		if all.has(n):
			_looked_at[n] = _about(n)


func _about(n: String) -> Dictionary:
	var g: Dictionary = battle.about(n)
	if g.is_empty():
		return g
	if control != null and not off.has("control"):
		g.merge(control.about(n), true)
	if units != null and not off.has("units"):
		g.merge(units.about(n), true)
	g["by_host"] = n.begins_with("eye_")
	return g


func _tell_picture(anew := true) -> void:
	_next_picture = PICTURE_EVERY
	var message := {"m": "picture", "picture": picture(anew), "anew": anew}
	told.emit(message)
	if anew:
		_for_view = {}
		_tell_view(message)
	else:
		_for_view = message            # its turn comes in the next frame, so that no single one has the work of both


# --- What there is -----------------------------------------------------------------------------

# Whether they have no men of their own to go back to, also with a role on a side.
func _leads_nobody(who) -> bool:
	return (own_side.call() if who is int and who == desk.OWN else desk.side_of(who)) == "" or only_above.call(who)


## Everything the screen shows, as plain data. Without `anew`, groups are as they were within the last quarter of a second.
## `who`: for whom, by their number (battle_desk.gd). Only what is one's own differs: rights, side, and what can be taken back.
func picture(anew := true, who := 0) -> Dictionary:
	var s: Dictionary = battle.scenario()
	var own: bool = who == desk.OWN
	var may: Dictionary = _allowed if own else desk.rights_of(who)
	var steps: Dictionary = desk.steps_of(who)
	if anew:
		_looked_at = {}
	var out := {"groups": {}, "events": {}, "places": s.get("places", {}).duplicate(true), "goals": {}, "sides": {}, "own_side": own_side.call() if own else desk.side_of(who), "only_above": _leads_nobody(who), "kinds": [], "seats": {}, "limits": {},
		"chosen": _chosen if own else [], "undo": steps.undo, "redo": steps.redo, "undo_step": steps.undo_step, "redo_step": steps.redo_step,
		"paused": _paused, "alone": may.get("alone", false), "skirmish": battle.is_adopted(), "inside": _inside if own else true, "window": _window if own else false, "meanwhile": meanwhile if own else "go_on", "rights": may, "off": off, "time": battle.time(), "log": desk.log.slice(-20)}
	if own and desk.counting != null:              # another window works it out from "eye.mine" (far.gd)
		var limits: Dictionary = desk.counting.of(who)
		if not limits.is_empty():
			out["allowance"] = load_part.call("gods_eye/pieces.gd").allowance(limits, desk.counting.mine(who), battle.words)
	for p in out.places.values():
		if p.has("name"):
			p.name = battle.words(p.name)          # a text of the scenario may stand for it
	for side in s.get("sides", {}):
		out.sides[side] = {"men": 0, "vehicles": 0, "ai": false, "led_by": s.sides[side].get("led_by", "ai")}
	for n in s.get("groups", {}):
		if not _looked_at.has(n):
			_looked_at[n] = _about(n)
		var g: Dictionary = _looked_at[n]
		if g.is_empty():
			continue
		out.groups[n] = g
		if out.sides.has(g.side):
			out.sides[g.side].men += g.men
			out.sides[g.side].vehicles += g.vehicles
	if own and commander != null and not off.has("commander"):
		out["commander"] = commander.state()
	out["others"] = others.call(out.sides.values().reduce(func(sum, side): return sum + side.men + side.vehicles, 0))
	if not own:
		out.others.erase("muted")              # the host's own business
	if units != null and not off.has("units"):
		if anew or _kinds.is_empty():
			_kinds = units.kinds()
		out.kinds = _kinds
		out.limits = units.limits()
	if control != null and not off.has("control"):
		for side in out.sides:
			out.sides[side].merge(control.side(side), true)
	if story != null and not off.has("story"):
		out.events = story.events()
		var spots: Dictionary = story.spots()
		for n in spots:
			if out.places.has(n):
				out.places[n]["says"] = spots[n]
		out.goals = story.goals()
	for n in s.get("seats", {}):
		out.seats[n] = {"side": s.seats[n].get("side", ""), "title": battle.words(s.seats[n].get("name", n)), "here": battle.seat_is_taken(n)}
	return out
