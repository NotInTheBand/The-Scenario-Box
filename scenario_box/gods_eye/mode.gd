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
const MOST_BACK := 200                    # steps that can be taken back
const MOST_LOG := 60
const ENDS_RIDES := ["order", "own", "players", "board", "join", "split", "remove"]      # whoever is still riding in belongs to the host then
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
var settings: RefCounted
var home := ""                            # the folder of the mod
var view
var used := false                         # in this battle, by at least one change
var meanwhile := "go_on"                  # what the host's own team does: "go_on", "ai", "hold"
var off := {}                             # part -> why it doesn't work

var _actions: GDScript
var _open := false
var _inside := false                      # the main screen shows the battle from above
var _window := false                      # the map is open in a window of its own
var _attended := false                    # an AI commander is at work, whatever the screens show
var _back := []                           # {"text", "actions"}: what takes each step back, the last one at the end
var _forth := []
var _log := []
var _chosen := []
var _count := 0
var _next_picture := 0.0
var _for_view := {}               # the picture that the 3D view gets in the next frame
var _next_ask := 0.0
var _allowed := {}
var _paused := false                      # by us
var _busy := false
var _triggers_at := -1.0            # the next look at the host's triggers; negative while the host isn't there
var _ticked := 0.0
var _next_look := 0.0
var _call := {}                          # who called last while the mode was closed, and "until" when the key leads there
var _without := 0                         # looks in a row at which the others didn't agree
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
	if _actions == null:
		return false
	for n in PARTS:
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
	if _next_look > 0.0 or not control.holds_something():
		return
	_next_look = 1.0
	_without = _without + 1 if not _rights().on else 0
	if _without >= 3:
		_without = 0
		control.give_all_back()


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
	at = take_call.call(who).get("at", at)
	if not at.is_empty() and not stay:
		_tell_view({"m": "go", "at": at})
	_next_picture = 0.0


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
		return close()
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
func close(why := "") -> void:
	if not _open:
		return
	_open = false
	set_process(false)
	if _inside:
		_go_out()
	# Whoever closes it from the map's own window: that window can't say any more that it is gone.
	if view != null and view.has_method("hands_off"):
		view.hands_off(false)
	_window = false
	_attended = false
	_chosen = []
	showed.emit(false)
	told.emit({"m": "closed", "why": why})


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
		"ready", "adopted", "continued":
			close()
			_back = []
			_forth = []
			_log = []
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
## `by` is who does it, if it isn't the host. It stands in the log, and Undo of the host leaves it alone: the answer holds in
## `undo` what takes it back, for `take_back`.
func act(action: Dictionary, by := "") -> Dictionary:
	if not _open:
		return _no("Gods Eye View isn't open.")
	if _busy:                      # a part has to use its own functions, or taking back would lose track
		return _no("Something else is being changed.")
	var wrong: String = _actions.wrong(action)
	if wrong != "":
		return _no(wrong)
	_allowed = _rights()
	if not _allowed.on:
		close(str(_allowed.get("why", "")))
		return _no(str(_allowed.get("why", "")))
	for right in _actions.rights_for(action):
		if not right in _allowed.may:
			return _no("This battle doesn't allow that.")
	_busy = true
	var done := _many(action) if action.a == "many" else _one(action)
	_busy = false
	if done.ok and battle.is_adopted() and skirmish != null:
		_say_aloud(action)
	_keep(done, _back if by == "" else [], by)
	if done.ok or done.get("partly", false):
		if by == "":
			_forth = []
			acted.emit(action)
		_diary(action if done.ok else {"a": "many", "actions": action.actions.slice(0, done.good)}, done, by)
	return done


## Takes back one step that somebody else than the host did: `undo` as `act` gave it, and what it was.
func take_back(undo_: Array, text: String, action: Dictionary) -> Dictionary:
	var step := [{"text": text, "actions": undo_}]
	var done := _take_back(step, [], "Taken back: %s", "")
	if done.ok and keep != null and not off.has("keep"):
		keep.took_back(action)
	return done


# In a skirmish the others have no screen of ours that could show it. Only what is for everybody, because everybody reads the chat.
func _say_aloud(action: Dictionary) -> void:
	for a in action.actions if action.a == "many" else [action]:
		if a.a == "say" and a.get("to", "everyone") == "everyone":
			skirmish.tell(a.text)


func _diary(action: Dictionary, done: Dictionary, by := "") -> void:
	if keep != null and not off.has("keep"):
		keep.did(action, done, battle.time(), by)


func _one(action: Dictionary) -> Dictionary:
	if action.a == "time":
		return _time(action.paused)
	var n: String = _actions.LIST[action.a].part
	if get(n) == null or off.has(n):
		return _no(off.get(n, "This part isn't there."))
	if action.a in ["order", "clear_queue", "unqueue", "own", "players"] and units != null and not off.has("units") and not off.has("control"):
		var parts: Array = units.apart(action)
		if not parts.is_empty():
			return _both(parts)
		var later = units.after_the_ride(action)
		if later != null:
			return later
	var rides: Array = units.take_over(action.get("who", []) + [action.get("vehicle", "")]) if action.a in ENDS_RIDES and units != null and not off.has("units") else []
	var done = get(n).call("act_" + action.a, action) if get(n).has_method("act_" + action.a) else null
	if not rides.is_empty() and (not done is Dictionary or not done.get("ok", false)):
		units.ride_on(rides)
	if not done is Dictionary:
		return _no("This doesn't work yet.")
	if done.get("ok", false):
		if not rides.is_empty():
			done["ended"] = rides.map(func(x): return x[3])       # for a kept scenario
		battle.nudge()
		for x in action.get("who", []):
			_touched[x] = true
	return done


# The same for those who ride in and for the others. If the others can't do it, nobody does.
func _both(parts: Array) -> Dictionary:
	var done := _one(parts[-1])
	if parts.size() == 1 or not done.get("ok", false):
		return done
	var more := _one(parts[0])
	if not more.get("ok", false):
		return done
	for key in ["made", "undo", "ended"]:
		if done.get(key) is Array or more.get(key) is Array:
			done[key] = (more[key] if more.get(key) is Array else []) + (done[key] if done.get(key) is Array else [])
	done["text"] = ". ".join([done.get("text", ""), more.get("text", "")].filter(func(x): return x != ""))
	return done


# What came before a failure stays, and can be taken back like the whole.
func _many(action: Dictionary) -> Dictionary:
	var undo = []
	var made := []
	var ended := []
	var good := 0
	var why := ""
	for x in action.actions:
		var done := _one(x)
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


func _no(why: String) -> Dictionary:
	return {"ok": false, "why": why}


# Writes down what was done, and in `where` how to take it back.
func _keep(done: Dictionary, where: Array, by := "") -> void:
	if not done.ok and not done.get("partly", false):
		return
	if done.get("text", "") != "":
		if not used:
			used = true
			showed.emit(_open)
		_log.append({"t": battle.time(), "text": done.text if by == "" else "%s: %s" % [by, done.text]})
		_log = _log.slice(-MOST_LOG)
	if done.get("undo") is Array and not done.undo.is_empty():
		where.append({"text": done.get("text", ""), "actions": done.undo})
		if where.size() > MOST_BACK:
			where.pop_front()
	_next_picture = 0.0


## Whether a change is under way. What the battle says meanwhile comes before the change is written down.
func is_busy() -> bool:
	return _busy


func undo() -> Dictionary:
	return _take_back(_back, _forth, "Taken back: %s", "undo")


func redo() -> Dictionary:
	return _take_back(_forth, _back, "Done again: %s", "redo")


# What takes something back is made of the same actions, and says itself how it is taken back in turn.
func _take_back(from: Array, to: Array, say: String, which: String) -> Dictionary:
	if not _open or _busy:
		return _no("Gods Eye View isn't open.")
	if from.is_empty():
		return _no("There is nothing to take back." if is_same(from, _back) else "There is nothing to do again.")
	_allowed = _rights()
	var step: Dictionary = from.back()
	if not _allowed.on or step.actions.any(func(x): return _actions.rights_for(x, which != "redo").any(func(right): return not right in _allowed.may)):
		return _no("This battle doesn't allow that.")
	from.pop_back()
	_busy = true
	var turned := []
	var made := []
	var why := ""
	var good := 0
	var rest := []                    # what may work in a moment, and what builds on it
	var answers := _one_by_one(step.actions)
	for i in answers.size():
		var done: Dictionary = answers[i]
		if not done.ok and (done.get("later", false) or not rest.is_empty()):
			rest.append(step.actions[i])
		if done.ok:
			good += 1
			made.append_array(done.get("made", []))
			if done.get("undo") is Array:
				turned = done.undo + turned
		else:
			why = done.why if why == "" else why      # the battle went on, and some of it may be gone
	_busy = false
	_next_picture = 0.0
	if not rest.is_empty() and not step.get("tried", false):
		from.append({"text": step.text, "actions": rest, "tried": true})
		if good == 0:
			return _no("%s Make room and try it again." % why)
	if good == 0:
		return _no("That can't be taken back any more. " + why if is_same(from, _back) else why)
	if not turned.is_empty():
		to.append({"text": step.text, "actions": turned})
	_log.append({"t": battle.time(), "text": say % step.text})
	var all := {"ok": true, "why": why, "text": say % step.text, "made": made}
	if which != "":
		_diary({"a": which}, all)
	return all


# The answers of all of them. What only tells groups something goes in one go as far as it stands together.
func _one_by_one(actions: Array) -> Array:
	var out := []
	var together := []
	for x in actions + [null]:
		if x != null and control != null and not off.has("control") and _actions.LIST[x.a].part == "control":
			together.append(x)
			continue
		if not together.is_empty():
			var now := together
			out.append_array(control.at_once(func() -> Array: return now.map(_one)))
			together = []
		if x != null:
			out.append(_one(x))
	return out


func _time(paused: bool) -> Dictionary:
	if not _allowed.get("alone", false):
		return _no("With other players the battle can't be paused.")
	_pause(paused)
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
		return close()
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
		return close()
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
	_look_at_some(seconds)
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

## Everything the screen shows, as plain data. Without `anew`, groups are as they were within the last quarter of a second.
func picture(anew := true) -> Dictionary:
	var s: Dictionary = battle.scenario()
	if anew:
		_looked_at = {}
	var out := {"groups": {}, "events": {}, "places": s.get("places", {}).duplicate(true), "goals": {}, "sides": {}, "own_side": own_side.call(), "kinds": [], "seats": {}, "limits": {},
		"chosen": _chosen, "undo": _back.back().text if not _back.is_empty() else "", "redo": _forth.back().text if not _forth.is_empty() else "",
		"paused": _paused, "alone": _allowed.get("alone", false), "skirmish": battle.is_adopted(), "inside": _inside, "window": _window, "meanwhile": meanwhile, "rights": _allowed, "off": off, "time": battle.time(), "log": _log.slice(-20)}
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
	if commander != null and not off.has("commander"):
		out["commander"] = commander.state()
	out["others"] = others.call(out.sides.values().reduce(func(sum, side): return sum + side.men + side.vehicles, 0))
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
