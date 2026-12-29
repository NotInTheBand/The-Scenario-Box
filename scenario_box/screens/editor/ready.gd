extends RefCounted
## Ready-made triggers: what many missions need, as one sentence with a few blanks. What comes out are plain triggers, orders and
## areas in a folder of their own, so that a maker can read how it is done and change it.

## Each with its blanks: name -> [kind, the usual value]. The sentence is `map.ready.<name>.says`. Only `_make_<name>` knows
## what it becomes.
const ALL := {
	"waves": {"groups": ["groups", null], "place": ["place", null], "count": ["number", 1], "time": ["time", "4:00"]},
	"ambush": {"groups": ["groups", null], "place": ["place", null], "who": ["who", "player"]},
	"alarm": {"group": ["group", null], "groups": ["groups", null], "place": ["place", null]},
	"help": {"group": ["group", null], "groups": ["groups", null]},
	"chance": {"groups": ["groups", null], "place": ["place", null], "time": ["time", "5:00"]},
	"call_in": {"groups": ["groups", null], "text": ["text", null]},
	"shells": {"place": ["place", null], "count": ["number", 3], "time": ["time", "1:00"]},
	"smoke": {"place": ["place", null], "count": ["number", 3], "time": ["time", "1:00"]},
	"clock": {"what": ["text", null], "time": ["time", "10:00"], "ending": ["ending", "lost"]},
	"rescue": {"who": ["who", "player"], "person": ["person", null], "place": ["place", null]},
	"charge": {"who": ["who", "player"], "place": ["place", null], "time": ["time", "0:20"]},
	"exit": {"who": ["who", "player"], "place": ["place", null], "ending": ["ending", "won"]},
	"all_gone": {"groups": ["groups", null], "ending": ["ending", "won"]},
	"fight_music": {"who": ["who", "player"], "music": ["music", null], "time": ["time", "0:20"], "calm": ["music", "none"]},
	"warning": {"who": ["who", null], "place": ["place", null], "sound": ["sound", null]},
	"opening": {"time": ["time", "0:03"], "person": ["person", null], "text": ["text", null]},
	"question": {"time": ["time", "1:00"], "person": ["person", null], "text": ["text", null], "question": ["text", null], "first": ["text", null], "second": ["text", null]},
}
const REACH := 12                  # metres in which somebody is found
const HIDE := 20                   # metres around a group that lies in wait
const TRAP := 100                  # metres around those who lie in wait: whoever gets there is attacked
const THEIR_OWN := ""              # the place of an ambush that is made around those who lie in wait
const SPEAK := ["opening", "question"]
const FAR := "far away"          # nobody is in the mission yet, so somebody new speaks from there
const BEGIN := "0:20"
const NEW := ["new squads"]        # as the groups of waves: there are none yet, so `make` places some
const NEW_WAVES := 3
const FROM := [380.0, 460.0, 300.0]         # metres from the place at which new squads begin, the best first
const FROM_PLAYERS := 220.0        # metres at least between them and the players' soldiers
const AFTER_LAST := 90             # seconds for the last wave to come and be beaten
const FALLEN := "0:20"             # so long the attackers have to have the place to themselves
const IN_PLACE := 40.0            # metres. Players this close to the middle of the place stand in it
const APART := 90.0                # metres between two waves

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission

var which := "waves"
var values := {}                   # of the one that is shown
var _after := ""                   # the wave that new waves come after, "" for waves of their own
var _tell := false                 # players read of every wave
var _longer := true                # a goal to hold that place lasts until the last wave is there
var _lost := true                 # the attackers hold the place: the mission is lost
var _wins := true                  # all waves beaten: the mission is won
var _from := []                    # what was chosen when it was opened
var _on_map := false
var _sentence: Control
var _go: Button
var wrong := ""                    # why nothing could be made


func say(key: String, with := {}) -> String:
	return look.say("map.ready." + key, with)


func is_open() -> bool:
	return is_instance_valid(_sentence) and window._sheet != null and window._sheet.is_ancestor_of(_sentence)


## Those with a blank that this group or area can fill.
func fit_for(id: String) -> Array:
	var kinds: Array = ["groups", "group"] if mission.part_of(id) == "groups" else (["person"] if mission.part_of(id) == "people" else ["place"])
	if mission.part_of(id) == "groups" and mission.entry(id).get("people") is Array and not mission.entry(id).people.is_empty():
		kinds.append("person")
	return ALL.keys().filter(func(name: String) -> bool: return ALL[name].values().any(func(blank: Array) -> bool: return blank[0] in kinds))


## What is chosen on the map fills the first blanks that it fits.
func open(first := "") -> void:
	_from = desk.chosen.duplicate()
	_on_map = not window._mission_sheet.visible
	wrong = ""
	# The last one again, unless groups are chosen and it has no blank for them.
	if first == "" and _from.any(func(id: String) -> bool: return mission.part_of(id) == "groups") and not ALL[which].has("groups") and not ALL[which].has("group"):
		first = "waves"
	_begin(first if first != "" else which)
	_show()


func _begin(name: String) -> void:
	which = name
	values = {}
	var groups: Array = _from.filter(func(id: String) -> bool: return mission.part_of(id) == "groups").map(mission.name_of)
	# Whoever attacks isn't led by players. So their groups don't fill that blank, only "help" is for them, too.
	if not name in ["help", "call_in", "all_gone", "rescue", "charge"] and groups.any(func(n: String) -> bool: return mission.leader(mission.entry("groups." + n)) == "player"):
		groups = groups if ALL[name].has("group") else []
	elif groups.is_empty() and name in ["waves", "ambush", "alarm", "help", "call_in", "chance"]:
		groups = _idle()
	var areas: Array = _from.filter(func(id: String) -> bool: return mission.row_of(id) == "areas").map(mission.name_of)
	var people: Array = _from.filter(func(id: String) -> bool: return mission.part_of(id) == "people").map(mission.name_of)
	for n in groups if people.is_empty() else []:
		people += mission.entry("groups." + n).people if mission.entry("groups." + n).get("people") is Array else []
	# With one group of the enemy there is no question who it is. For waves it could just as well be the one that guards something.
	if groups.is_empty() and name in ["ambush", "all_gone"]:
		groups = mission.ids("groups").filter(func(id: String) -> bool: return mission.is_enemy(mission.side_of(id))).map(mission.name_of)
		groups = groups if groups.size() == 1 else []
	if areas.is_empty() and name == "ambush":
		areas = [THEIR_OWN]
	elif areas.is_empty() and mission.ids("areas").size() == 1:
		areas = [mission.name_of(mission.ids("areas")[0])]
	elif areas.is_empty() and name in ["waves", "alarm", "chance"]:
		areas = _where_players_are()
	if people.is_empty() and mission.ids("people").size() == 1:
		people = [mission.name_of(mission.ids("people")[0])]
	if name in SPEAK and mission.ids("people").is_empty():
		people = [FAR]
	for blank in ALL[which]:
		var kind: String = ALL[which][blank][0]
		var usual: Variant = ALL[which][blank][1]
		match kind:
			"groups": usual = groups if not groups.is_empty() else null
			"group": usual = groups[0] if groups.size() == 1 and not ALL[which].has("groups") else null
			"place": usual = areas[0] if not areas.is_empty() else null
			"person": usual = people[0] if not people.is_empty() else null
			"who":
				var led: Array = mission.led_by_players()
				usual = led[0] if not led.is_empty() else null
		values[blank] = usual
	if name == "fight_music":
		_music_for_both()
	if name == "warning":
		_warn_of_enemies(groups)
	if name == "clock":
		values["what"] = say("clock.left")
	# An enemy who gets there, or players who are gone, is what loses a mission.
	if name in ["exit", "all_gone"] and not groups.is_empty():
		var led: Array = mission.led_by_players()
		var ours: bool = mission.side_of("groups." + groups[0]) in led
		if name == "exit":
			values["who"] = groups[0]
		values["ending"] = "won" if ours == (name == "exit") else "lost"
	_after = ""
	if name == "waves":
		_tell = groups.is_empty()
		_longer = true
		if groups.is_empty():
			values["groups"] = NEW.duplicate()
		_wins = mission.ids("goals").is_empty()
		_lost = not mission.ids("triggers").any(func(id: String) -> bool: return JSON.stringify(mission.entry(id).get("do")).contains("\"end\":\"lost\""))
		_go_on_after(_last_wave())


# The area that enemies attack is mostly the one that players have to hold, or where they stand.
func _where_players_are() -> Array:
	for id in mission.ids("goals"):
		if mission.entry(id).get("do") in ["hold", "take"] and mission.entry(id).get("place") is String and mission.entry("places." + mission.entry(id).place) != null:
			return [mission.entry(id).place]
	for id in mission.ids("groups"):
		var at: Variant = mission.stands(id) if mission.leader(mission.entry(id)) == "player" else null
		for area in mission.ids("areas") if at is Vector2 else []:
			var middle: Variant = mission.stands(area)
			if middle is Vector2 and at.distance_to(middle) <= float(mission.entry(area).get("radius", 0)):
				return [mission.name_of(area)]
	return []


# The groups that come later and that nobody sends yet: whoever asks for a wave or an ambush means them.
func _idle() -> Array:
	return mission.ids("groups").filter(func(id: String) -> bool:
		var e: Variant = mission.entry(id)
		return e is Dictionary and mission._yes(e.get("waits")) and mission.leader(e) != "player" and not _is_sent(mission.name_of(id))).map(mission.name_of).slice(0, 12)


func _is_sent(n: String) -> bool:
	var all := [mission.all_of("events"), mission.all_of("own_steps")]
	return JSON.stringify(all).contains("\"send\":\"%s\"" % n) or _is_picked(all, n, 0)


# "Pick one of these by chance", which is sent afterwards by another name.
static func _is_picked(what: Variant, n: String, deep: int) -> bool:
	if deep > 24:
		return false
	if what is Array:
		return what.any(func(one: Variant) -> bool: return _is_picked(one, n, deep + 1))
	if what is Dictionary:
		return what.get("pick") is Array and n in what.pick or what.values().any(func(one: Variant) -> bool: return _is_picked(one, n, deep + 1))
	return false


# Whoever lies in wait or stands there to be freed has to be there. One that comes later and that nobody sends would never be seen.
func _is_there(n: String) -> void:
	if not _is_sent(n):
		mission.change("groups." + n, {"waits": null})


# New waves come after this one, against the same place.
func _go_on_after(wave: String) -> void:
	_after = wave
	if wave == "":
		return
	for n in _sent_by(wave):
		var order: Variant = mission.entry("groups." + n).get("order")
		if order is Dictionary and order.get("place") is String and mission.entry("places." + order.place) != null:
			values["place"] = order.place


# The groups that a trigger sends and that are still there.
func _sent_by(trigger: String) -> Array:
	var steps: Variant = mission.entry("events." + trigger).get("do")
	if not steps is Array:
		return []
	return steps.filter(func(step: Variant) -> bool: return step is Dictionary and step.get("send") is String and mission.entry("groups." + step.send) != null).map(func(step: Dictionary) -> String: return step.send)


# The last wave that was made here and still sends somebody, "" for none.
func _last_wave() -> String:
	var all := _waves()
	return all[-1] if not all.is_empty() else ""


func _waves() -> Array:
	return _in_folder().filter(func(n: String) -> bool: return not _sent_by(n).is_empty())


func _in_folder() -> Array:
	return mission.ids("triggers").filter(func(id: String) -> bool: return mission.same_text(mission.entry(id).get("folder"), say("waves"))).map(mission.name_of)


# The trigger that ends the mission once these waves are beaten, "" for none.
func _end_of_waves(last: Array) -> String:
	for n in _in_folder():
		var e: Dictionary = mission.entry("events." + n)
		if JSON.stringify(e.get("do")).contains('"end"') and last.any(func(group: String) -> bool: return {"gone": group} in _parts(e.get("when"))):
			return n
	return ""


func _parts(when: Variant) -> Array:
	return when.all if when is Dictionary and when.get("all") is Array else [when]


func _show() -> void:
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(say("title"), "")
	all.custom_minimum_size.x = minf(920.0, window._root.size.x - 90.0)
	var both: HBoxContainer = look.row(22)
	all.add_child(both)
	var names: VBoxContainer = look.column(2)
	names.custom_minimum_size.x = 270
	# On a small screen there isn't room for all of them.
	var shown: ScrollContainer = look.scroll()
	shown.add_child(names)
	both.add_child(shown)
	var group := ButtonGroup.new()
	for name in ALL:
		var one: Button = parts.toggle(say(name), group, parts.icons.READY[name] if parts.icons != null and parts.icons.on() else "")
		one.alignment = HORIZONTAL_ALIGNMENT_LEFT
		one.button_pressed = name == which
		one.set_meta("ready", name)
		one.pressed.connect(func() -> void:
			_begin(name)
			_fill())
		names.add_child(one)
		if name == which:
			shown.ensure_control_visible.call_deferred(one)
	shown.custom_minimum_size = Vector2(282, minf(names.get_combined_minimum_size().y, window._root.size.y - 170.0))
	var right: VBoxContainer = look.column(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(right)
	_sentence = look.column(10)
	_sentence.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_sentence)
	var foot: HBoxContainer = look.row(8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(parts.button(look.say("map.pick.cancel"), window._drop_sheet))
	_go = parts.main_button(say("go"), make)
	foot.add_child(_go)
	all.add_child(foot)
	_fill()


# The sentence with its blanks, and below it what comes of it.
func _fill() -> void:
	parts.clear(_sentence)
	var next: Button = null
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 8)
	flow.custom_minimum_size.y = 96
	_sentence.add_child(flow)
	for piece in say(which + ".says").split("{"):
		var rest: String = piece
		if piece.contains("}"):
			var blank: String = piece.get_slice("}", 0)
			rest = piece.get_slice("}", 1)
			var bit := {"spot": blank, "field": blank, "kind": ALL[which].get(blank, ["text"])[0], "value": values.get(blank)}
			if blank == "groups" and _is_new():
				bit["shown"] = say("waves.new", {"count": NEW_WAVES * maxi(int(values.count), 1)})
			elif bit.value is Array and bit.value.size() > 3:
				bit["shown"] = say("many", {"count": bit.value.size()})
			elif bit.kind == "place" and window.parts.same(bit.value, THEIR_OWN):
				bit["shown"] = say("ambush.around")
			elif bit.kind == "person" and window.parts.same(bit.value, FAR):
				bit["shown"] = look.say("map.talk.far_away")
			var chip: Button = window.blank.chip(bit, func(at: Button) -> void: _ask(blank, at.get_global_rect()), 16)
			if bit.has("shown") and not (blank == "groups" and _is_new()):
				chip.tooltip_text = look.plain(window.tell.value_text(bit.kind, bit.value), 600)
			if next == null and bit.value == null:
				next = chip
			# A full stop or a comma stays with its blank.
			var close: HBoxContainer = look.row(1)
			close.add_child(chip)
			flow.add_child(close)
			if rest.left(1) in [".", ","]:
				close.add_child(look.label(rest.left(1), 16, look.INK))
				rest = rest.substr(1)
		for word in rest.split(" ", false):
			var label: Label = look.label(word, 16, look.INK)
			label.custom_minimum_size.y = 28
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			flow.add_child(label)
	if which == "waves":
		_sentence.add_child(parts.choice([[true, say("waves.place_new")], [false, say("waves.from_map")]], _is_new(), func(now: bool) -> void:
			values["groups"] = NEW.duplicate() if now else (_idle() if not _idle().is_empty() else null)
			_fill.call_deferred()))
	if which == "waves" and _last_wave() != "":
		var last := _last_wave()
		_sentence.add_child(parts.choice([[last, say("waves.after", {"what": mission.title("events." + last)})], ["", say("waves.alone")]], _after, func(now: String) -> void:
			_go_on_after(now)
			_fill.call_deferred()))
	if which == "waves" and (_after == "" or _end_of_waves(_sent_by(_after)) == ""):
		var ends: HBoxContainer = look.row(8)
		ends.add_child(look.label(say("waves.beaten_then"), 14, look.SOFT))
		ends.add_child(parts.choice([[true, say("waves.won")], [false, say("waves.nothing")]], _wins, func(now: bool) -> void: _wins = now, true))
		_sentence.add_child(ends)
	if which in ["ambush", "alarm", "chance"] and values.get("groups") == null and not mission.ids("groups").any(func(id: String) -> bool: return mission.is_enemy(mission.side_of(id))):
		var nobody: HBoxContainer = look.row(10)
		nobody.add_child(look.label(say("nobody"), 14, look.WARN))
		nobody.add_child(parts.button(look.say("map.next.do_theirs"), func() -> void:
			window._drop_sheet()
			window.first_steps.do_it("theirs")))
		_sentence.add_child(nobody)
	if which == "waves":
		var told: HBoxContainer = look.row(8)
		told.add_child(look.label(say("waves.tell"), 14, look.SOFT))
		told.add_child(parts.choice([[true, say("waves.tell_yes")], [false, say("waves.nothing")]], _tell, func(now: bool) -> void: _tell = now, true))
		_sentence.add_child(told)
		var short := _too_short()
		if not short.is_empty():
			_sentence.add_child(look.paragraph(say("waves.too_short", {"goal": mission.title("goals." + short[0]), "time": str(mission.entry("goals." + short[0])["for"]), "last": look.clock(_last_comes())}), 4, 14, look.WARN))
			_sentence.add_child(parts.choice([[true, say("waves.longer", {"time": look.clock(_until_the_last())})], [false, say("waves.leave_time")]], _longer, func(now: bool) -> void: _longer = now, true))
	if which == "waves" and _after == "":
		var falls: HBoxContainer = look.row(8)
		falls.add_child(look.label(say("waves.falls"), 14, look.SOFT))
		falls.add_child(parts.choice([[true, say("waves.lost")], [false, say("waves.nothing")]], _lost, func(now: bool) -> void: _lost = now, true))
		_sentence.add_child(falls)
	if wrong != "":
		_sentence.add_child(look.paragraph(wrong, 4, 14, look.WARN))
	var about := which + ".about"
	if _is_new():
		about = "waves.about_new"
	elif which == "charge" and values.place is String and desk.is_on_bridge("places." + values.place):
		about = "charge.about_bridge"
	_sentence.add_child(look.paragraph(say(about), 6, 13, look.SOFT))
	_go.disabled = values.values().has(null)
	_wait_for_enter.call_deferred(next if next != null else _go)


# Enter goes on: to the first empty blank, and with none left it makes the trigger.
func _wait_for_enter(on: Variant) -> void:
	if is_instance_valid(on) and on.is_inside_tree() and is_open() and not window.blank.is_open():
		# Whoever goes on with Enter sees which blank is next, as with Tab.
		window.by_keys.ready(on, _by_enter)
	_by_enter = false


func _ask(blank: String, near: Rect2) -> void:
	window.blank.ask(near, ALL[which][blank][0], values[blank] if not (blank == "groups" and _is_new()) else null, func(now: Variant) -> void:
		_by_enter = Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)
		wrong = ""
		values[blank] = now if not now is Array or not now.is_empty() else null
		# For a click on the map this window has gone. It comes back with the answer.
		if is_open():
			_fill()
		else:
			_show(), false, [], "speaker" if which in SPEAK and blank == "person" else "")


## Writes it all as one step for undo.
func make() -> void:
	if values.values().has(null):
		return
	var before: int = mission.ids("triggers").size()
	var goals: int = mission.ids("goals").size()
	wrong = ""
	_asked = ""
	var new := _is_new()
	mission._as_one(say(which), func() -> void:
		if _is_new():
			var placed := _new_squads("places." + str(values.place), NEW_WAVES, maxi(int(values.count), 1))
			if placed.is_empty():
				wrong = say("waves.no_room")
				return
			values["groups"] = placed
		for n in values.get("groups", []):
			if mission.entry("groups." + str(n)) == null:
				wrong = look.say("map.blank.nothing")
				return
		var there: Array = mission.ids("triggers")
		call("_make_" + which)
		# One trigger alone needs no folder that is called like it. Later waves look for theirs.
		var fresh: Array = mission.ids("triggers").filter(func(id: String) -> bool: return not id in there)
		if fresh.size() == 1 and which != "waves":
			mission.change(fresh[0], {"folder": null}))
	var made: int = mission.ids("triggers").size() - before
	# What was filled in stays while something is in the way.
	if wrong != "" or made <= 0:
		if new:
			values["groups"] = NEW.duplicate()
		window.toast(wrong if wrong != "" else desk.edits.why)
		if is_open():
			_fill()                       # the line at the bottom lies behind this window
		return
	window._drop_sheet()
	if _asked != "":
		# What comes of each answer is said right there.
		desk.choose([_asked])
		window.toast(say("question.made"), 8.0)
		return
	if not _on_map:
		desk.choose([])
		desk.take_layer("triggers")
	goals = mission.ids("goals").size() - goals
	if new:
		window.toast(say("made_squads", {"squads": values.groups.size(), "count": made}), 6.0)
		return
	window.toast(say("made_goals", {"count": goals}) if made == 1 and goals > 1 else say("made_one" if made == 1 else "made", {"count": made}), 5.0)


# --- What each one becomes -----------------------------------------------------------------------

func _trigger(name: String, when: Dictionary, steps: Array, more := {}) -> String:
	var id: String = mission.add("events", {"name": name.left(48), "folder": say(which), "when": when, "do": steps}.merged(more), name)
	return mission.name_of(id) if id != "" else ""


# The steps that end the mission. Players have to know what they win by: without any goal so far they get this one.
func _ending(how: Variant, goal: String) -> Array:
	var steps := [{"end": how}]
	if how is String and how == "won" and mission.ids("goals").is_empty() and mission.led_by_players().size() == 1:
		var made: String = mission.add("goals", {"do": "story", "text": goal.left(120)}, goal.left(48))
		if made != "":
			steps.push_front({"finish": mission.name_of(made)})
	return steps


func _title(group: String) -> String:
	return mission.title("groups." + group)


# These groups wait beside the field until a trigger sends them, and then attack the place.
func _wait_to_attack(groups: Array) -> void:
	for n in groups:
		mission.change("groups." + n, {"waits": true, "owner": "story", "seat": null, "order": {"do": "attack", "place": values.place}})


# When the last wave comes at the latest, in seconds.
func _last_comes() -> int:
	var count: int = NEW_WAVES if _is_new() else ceili(values.groups.size() / float(maxi(int(values.count), 1)))
	return _seconds(BEGIN) + _seconds(values.time) * (count - 1)


# With some time to beat it, in whole minutes.
func _until_the_last() -> int:
	return ceili((_last_comes() + AFTER_LAST) / 60.0) * 60


# Goals to hold the place that are reached before the last wave has come. Not for waves after others: nobody knows when those end.
func _too_short() -> Array:
	if _after != "" or not values.groups is Array or not values.place is String or _seconds(values.time) < 0 or not (values.count is int or values.count is float):
		return []
	return mission.all_of("goals").keys().filter(func(n: String) -> bool:
		var goal: Variant = mission.entry("goals." + n)
		return goal is Dictionary and goal.get("do") == "hold" and window.parts.same(goal.get("place"), values.place) and _seconds(goal.get("for")) >= 0 and _seconds(goal["for"]) <= _last_comes())


# "1:30" as seconds, or -1 for a blank or a sum.
static func _seconds(time: Variant) -> int:
	if time is float or time is int:
		return int(time)
	if not time is String or not time.contains(":") or not time.replace(":", "").is_valid_int():
		return -1
	return int(time.get_slice(":", 0)) * 60 + int(time.get_slice(":", 1))


func _make_waves() -> void:
	if _longer:
		for n in _too_short():
			mission.change("goals." + n, {"for": look.clock(_until_the_last())})
	var end := _end_of_waves(_sent_by(_after)) if _after != "" else ""
	var gone: Array = values.groups.map(func(n: String) -> Dictionary: return {"gone": n})
	_make_each_wave()
	if end != "":
		mission.change("events." + end, {"when": {"all": _parts(mission.entry("events." + end).when) + gone}})
	# With nothing to do yet, players get to read what it is about.
	var goal := ""
	if _wins and mission.ids("goals").is_empty() and _after == "":
		var text: String = look.say("map.goal.as.hold", {"what": mission.title("places." + str(values.place))})
		goal = mission.name_of(mission.add("goals", {"do": "story", "text": text}, text))
	if end == "" and _wins:
		_trigger(say("waves.beaten"), gone[0] if gone.size() == 1 else {"all": gone}, ([{"finish": goal}] if goal != "" else []) + [{"end": "won"}])
	if _lost and _after == "":
		var side: String = mission.side_of("groups." + str(values.groups[0]))
		_trigger(say("waves.has_fallen", {"place": mission.title("places." + str(values.place))}), {"holds": values.place, "side": side}, ([{"fail": goal}] if goal != "" else []) + [{"end": "lost"}], {"stays_true": FALLEN})


## Where the places of a list begin: beside the players' soldiers if waves are to attack, because that is mostly what they defend.
func nearest_to(otherwise: Vector2) -> Vector2:
	if is_open() and which == "waves":
		for id in mission.ids("groups"):
			if mission.side_of(id) in mission.led_by_players() and mission.stands(id) is Vector2:
				return mission.stands(id)
	return otherwise


func _is_new() -> bool:
	return which == "waves" and values.get("groups") is Array and values.groups == NEW


# Rifle squads for so many waves, on the enemy's side of the place, out of sight if the map allows it. Their names, or none if
# there is no way to the place from anywhere.
func _new_squads(place: String, waves: int, at_once: int) -> Array:
	var made := []
	if not mission.entry(place) is Dictionary:
		return made
	var side := _attackers()
	var to: Vector2 = desk.hold_of(place)
	var first: int = _waves().size() + 1 if _after != "" else 1
	var spots := _where_they_come_from(to, side, waves)
	for n in spots.size():
		var at: Vector2 = spots[n]
		var beside: Vector2 = to.direction_to(at).orthogonal() * 30.0
		for i in at_once:
			var p: Vector2 = at + beside * ((i + 1) / 2) * (1 if i % 2 else -1)
			var called: String = say("waves.squad", {"number": n + first})
			var id: String = mission.add("groups", {"side": side, "units": ["rifles"], "at": [roundi(p.x), roundi(p.y)],
				"name": called + mission.free_name("groups", called).trim_prefix(mission.as_name(called, "group")).replace("_", " ")}, called)
			if id == "":
				return []
			made.append(mission.name_of(id))
	return made


func _attackers() -> String:
	var led: Array = mission.led_by_players()
	var sides: Array = mission.all_of("sides").keys()
	for side in sides:
		if not side in led:
			return side
	return sides[-1] if not sides.is_empty() else ""


# One spot for each wave. They come from where the enemy starts on this map, or from beyond the place as the players see it.
func _where_they_come_from(to: Vector2, side: String, waves: int) -> Array:
	var ours := []
	for id in mission.ids("groups"):
		if mission.side_of(id) != side and mission.stands(id) is Vector2:
			ours.append(mission.stands(id))
	var from := Vector2.ZERO - to
	if not ours.is_empty():
		from = to - ours.reduce(func(sum: Vector2, p: Vector2) -> Vector2: return sum + p, Vector2.ZERO) / ours.size()
	# Players who stand in the place itself give no direction. Then they come from the start that is farthest from there.
	var stands_in_it := from.length() < IN_PLACE
	for id in desk.ids("country.starts"):
		var way: Vector2 = desk.hold_of(id) - to
		if desk.entry(id) is Dictionary and desk.entry(id).get("side") == side:
			from = way
			break
		if stands_in_it and way.length() > from.length():
			from = way
	if from.length() < 1.0:
		from = Vector2.RIGHT
	var spots := []
	for far in FROM:
		for i in 24:
			var way := from.rotated(TAU * i / 24.0).normalized()
			spots.append([absf(from.angle_to(way)) + absf(far - FROM[0]) / 200.0, to + way * far])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var half: float = desk.map_data.half_of(desk.edits.scenario.get("map", {}), desk.survey)
	desk._know_ground()
	spots = spots.filter(func(one: Array) -> bool:
		var p: Vector2 = one[1]
		return maxf(absf(p.x), absf(p.y)) < half - 20.0 and not ours.any(func(q: Vector2) -> bool: return q.distance_to(p) < FROM_PLAYERS) and desk.street.check.has_room(Rect2(p, Vector2.ZERO).grow(4.0)))
	var seen: Callable = window.eyes.seen_from([to] + ours.slice(0, 6))
	desk.read_ways()
	var out := []
	# Out of sight first. On an open plain there is nothing to hide behind, and they come all the same.
	for hidden in [true, false]:
		for one in spots:
			var p: Vector2 = one[1]
			if out.size() < waves and not (hidden and seen.call(p)) and not out.any(func(q: Vector2) -> bool: return q.distance_to(p) < APART) and not desk.by_road.around(p, to).is_empty():
				out.append(p)
	return out


func _make_each_wave() -> void:
	_wait_to_attack(values.groups)
	var before := _after
	var last := _sent_by(_after) if _after != "" else []
	var first: int = _waves().size() + 1 if _after != "" else 1
	var size := maxi(int(values.count), 1)
	for i in range(0, values.groups.size(), size):
		var wave: Array = values.groups.slice(i, i + size)
		var when := {"after": BEGIN}
		if before != "":
			var weak: Array = last.map(func(n: String) -> Dictionary: return {"half": n})
			when = {"any": [weak[0] if weak.size() == 1 else {"all": weak}, {"after": values.time, "since": before}]}
		var steps := wave.map(func(n: String) -> Dictionary: return {"send": n})
		if _tell:
			steps.append({"card": say("wave", {"number": i / size + first}), "sub": say("waves.they_attack", {"place": mission.title("places." + str(values.place))})})
		before = _trigger(say("wave", {"number": i / size + first}), when, steps)
		last = wave
		if before == "":
			return


func _make_ambush() -> void:
	var place: String = values.place
	if place == THEIR_OWN:
		# In the middle between them, and as wide as they stand apart.
		var stand: Array = values.groups.map(func(n: String) -> Variant: return mission.stands("groups." + n)).filter(func(at: Variant) -> bool: return at is Vector2)
		if stand.is_empty():
			wrong = look.say("map.blank.nothing")
			return
		var mid := Vector2.ZERO
		for at in stand:
			mid += at / stand.size()
		var wide: float = stand.map(func(at: Vector2) -> float: return at.distance_to(mid)).max() + TRAP
		var name: String = say("ambush.place", {"who": _title(values.groups[0])})
		place = mission.name_of(mission.add("places", {"name": name, "at": [roundf(mid.x), roundf(mid.y)], "radius": roundf(wide)}, name))
	for n in values.groups:
		var at: Variant = mission.stands("groups." + n)
		var fields := {"owner": "story", "seat": null}
		if at is Vector2:
			var hide: String = mission.add("places", {"name": say("hides", {"who": _title(n)}), "at": [roundf(at.x), roundf(at.y)], "radius": HIDE}, say("hides", {"who": _title(n)}))
			if hide != "":
				fields["order"] = {"do": "hold", "place": mission.name_of(hide), "quiet": true}
		mission.change("groups." + n, fields)
		_is_there(n)
	_trigger(say("ambush"), {"enters": place, "who": values.who}, values.groups.map(func(n: String) -> Dictionary: return {"order": n, "do": "attack", "place": place}))


func _make_alarm() -> void:
	_wait_to_attack(values.groups)
	_trigger(say("alarm.name", {"who": _title(values.group)}), {"notices": values.group}, values.groups.map(func(n: String) -> Dictionary: return {"send": n}))


func _make_help() -> void:
	for n in values.groups:
		mission.change("groups." + n, {"waits": true})
	_trigger(say("help.name", {"who": _title(values.group)}), {"half": values.group}, values.groups.map(func(n: String) -> Dictionary: return {"send": n}))


# What players call for stands on a button. They press it when they need it.
func _make_call_in() -> void:
	for n in values.groups:
		mission.change("groups." + n, {"waits": true})
	_trigger(values.text, {"called": values.text}, values.groups.map(func(n: String) -> Dictionary: return {"send": n}))


func _make_shells() -> void:
	_on_call({"fire": values.place})


func _make_smoke() -> void:
	_on_call({"smoke": values.place, "for": "0:40"})


func _on_call(step: Dictionary) -> void:
	var text: String = say(which + ".call", {"what": mission.title("places." + values.place)})
	var id := _trigger(text, {"called": text}, [step])
	var most := maxi(int(values.count), 1)
	if id != "" and most > 1:
		mission.change("events." + id, {"repeat": {"rest": values.time, "most": most}})


func _make_chance() -> void:
	_wait_to_attack(values.groups)
	_trigger(say("chance"), {"after": values.time}, [{"pick": values.groups.duplicate(), "only": "waiting", "as": "chosen"}, {"send": "$chosen"}])


func _make_clock() -> void:
	var left: String = mission.name_of(mission.add("values", {"type": "number", "start": 0}, values.what))
	if left == "":
		return
	_trigger(say("clock.begins"), {"after": "0:01"}, [{"countdown": left, "for": values.time}, {"show": left, "text": values.what, "like": "time"}])
	_trigger(say("clock.ends"), {"ran_out": left}, _ending(values.ending, look.say("map.goal.as.hold_out")))


func _make_exit() -> void:
	_trigger(say("exit"), {"enters": values.place, "who": values.who}, _ending(values.ending, look.say("map.goal.as.reach", {"what": mission.title("places." + values.place)})))


# Whoever is rescued stands still and can't be hurt until somebody comes. Then a player leads them.
func _make_rescue() -> void:
	var group: String = mission.name_of(mission.group_with(values.person))
	if group == "":
		wrong = say("rescue.no_group", {"who": mission.title("people." + values.person)})
		return
	var side: String = values.who if values.who in desk.symbols.sides else mission.side_of("groups." + str(values.who))
	var some: Array = [values.who]
	if side == values.who:
		# "Somebody of the side" counts players' groups that are placed later, too, and not whoever waits there. But where others of
		# the side wait beside them, those would free them at once. Then the players' groups are named one by one.
		var others: Array = mission.ids("groups").map(mission.name_of).filter(func(n: String) -> bool: return n != group and mission.side_of("groups." + n) == side)
		var ours: Array = others.filter(func(n: String) -> bool: return mission.leader(mission.entry("groups." + n)) == "player")
		if ours.size() < others.size():
			some = ours
		if some.is_empty():
			wrong = say("rescue.nobody")
			return
	var who: String = mission.title("people." + values.person)
	var near: String = mission.name_of(mission.add("places", {"name": say("rescue.near", {"who": who}), "around": values.person, "radius": REACH}, say("rescue.near", {"who": who})))
	mission.change("people." + values.person, {"soldier": true, "side": side, "protected": "full"})
	mission.change("groups." + group, {"side": side, "owner": "frozen", "prisoner": true, "seat": null, "order": null})
	_is_there(group)
	var free: String = mission.name_of(mission.add("goals", {"do": "story", "side": side, "text": say("rescue.free", {"who": who})}, "free " + who))
	var bring: String = mission.name_of(mission.add("goals", {"do": "reach", "side": side, "group": group, "place": values.place, "share": "all", "waits": true, "text": look.say("map.goal.as.bring", {"who": who, "what": mission.title("places." + values.place)})}, "bring " + who))
	mission.add("goals", {"do": "keep_alive", "side": side, "person": values.person, "text": look.say("map.goal.as.keep_alive", {"what": who})}, who + " lives")
	var comes: Array = some.map(func(n: String) -> Dictionary: return {"enters": near, "who": n})
	_trigger(say("rescue.free", {"who": who}), comes[0] if comes.size() == 1 else {"any": comes}, [{"protect": values.person, "how": "no"},
		{"owner": group, "to": "player", "seat": mission.first_seat(side)}, {"finish": free}, {"start": bring}])


# The button is there while they are in the place. The goal is reached once the buildings there are down, whoever did it, and
# where none stand once it has gone up.
func _make_charge() -> void:
	var what := {"what": mission.title("places." + values.place)}
	var side: String = values.who if values.who in desk.symbols.sides else mission.side_of("groups." + str(values.who))
	# The houses at its ends aren't what the charge is for.
	var bridge: bool = desk.is_on_bridge("places." + values.place)
	var falls: bool = not bridge and desk.has_building("places." + values.place)
	var goal := {"do": "story", "text": say("charge.goal", what), "place": values.place}
	if mission.led_by_players().size() > 1:
		goal["side"] = side
	var made: String = mission.name_of(mission.add("goals", goal, goal.text))
	var left: String = mission.name_of(mission.add("values", {"type": "number", "start": 0}, say("charge.left")))
	if made == "" or left == "":
		return
	_trigger(goal.text, {"all": [{"enters": values.place, "who": values.who}, {"called": say("charge.call", what)}]}, [
		{"countdown": left, "for": values.time}, {"show": left, "text": say("charge.left"), "like": "time"}, {"wait_until": {"ran_out": left}},
		{"hide": left}] + ([{"explode": values.place, "size": "large"}, {"wait": "0:01"}] if bridge else []) + [{"explode": values.place, "size": "large"}, {"collapse": values.place} if falls else {"finish": made}])
	if falls:
		_trigger(say("charge.down", what), {"ruined": values.place}, [{"finish": made}])


# What is in the battle from its start is for the quiet, and of the others the one whose name says so is for the fight.
func _music_for_both() -> void:
	var all: Array = mission.ids_of("music").map(mission.name_of)
	var quiet: Array = all.filter(func(n: String) -> bool: return JSON.stringify(mission.entry("music." + n).get("for")).contains("\"battle\""))
	var others: Array = all.filter(func(n: String) -> bool: return not n in quiet)
	if not quiet.is_empty():
		values["calm"] = quiet[0]
	var meant: Array = others.filter(func(n: String) -> bool: return Array(say("fight_music.names").split(" ")).any(func(word: String) -> bool: return (n + " " + mission.title("music." + n)).to_lower().contains(word)))
	if not meant.is_empty() or others.size() == 1:
		values["music"] = meant[0] if not meant.is_empty() else others[0]
	for id in desk.chosen:
		if mission.part_of(id) == "music" and not mission.name_of(id) in quiet:
			values["music"] = mission.name_of(id)


func _warn_of_enemies(groups: Array) -> void:
	var sides: Array = mission.ids("groups").map(mission.side_of).filter(mission.is_enemy)
	values["who"] = groups[0] if groups.size() == 1 else (sides[0] if not sides.is_empty() else null)
	var all: Array = mission.ids_of("sounds").map(mission.name_of)
	var free: Array = all.filter(func(n: String) -> bool: return not mission.entry("sounds." + n).has("for"))
	values["sound"] = free[0] if free.size() == 1 else null
	for id in desk.chosen:
		if mission.part_of(id) == "sounds":
			values["sound"] = mission.name_of(id)


# The wait at the end keeps somebody who walks along the edge from beginning it again and again.
func _make_warning() -> void:
	var there := {"enters": values.place, "who": values.who}
	var id := _trigger(say("warning.name", {"what": mission.title("sounds." + values.sound), "where": mission.title("places." + values.place)}), there, [
		{"sound": values.sound, "at": values.place}, {"while": there.duplicate(), "do": [{"wait_until": {"not": there.duplicate()}, "give_up": "5:00"}]}, {"stop_sound": values.sound, "at": values.place, "fade": "0:03"}, {"wait": "0:10"}])
	if id != "":
		mission.change("events." + id, {"repeat": {"rest": "0:01"}})


# A lull doesn't end it: only after `time` without a shot at them.
func _make_fight_music() -> void:
	var shot := {"shot_at": values.who}
	var id := _trigger(say("fight_music"), shot, [{"music": values.music}, {"while": shot.duplicate(), "do": [
		{"wait_until": {"not": shot.duplicate()}, "give_up": "5:00"}, {"wait_until": shot.duplicate(), "give_up": values.time}]}, {"music": values.calm, "fade": "0:05"}])
	if id != "":
		mission.change("events." + id, {"repeat": {"rest": "0:01"}})


func _make_all_gone() -> void:
	var gone: Array = values.groups.map(func(n: String) -> Dictionary: return {"gone": n})
	_trigger(say("all_gone"), gone[0] if gone.size() == 1 else {"all": gone}, _ending(values.ending, look.say("map.goal.as.destroy", {"what": ", ".join(values.groups.map(_title))})))


func _speaker() -> Variant:
	return mission.far_away(desk.side) if values.person == FAR else values.person


func _make_question() -> void:
	var name: String = window.scripts.sheets.name_from(values.question)
	_asked = mission.add_talk({"kind": "story", "lines": [{"who": _speaker(), "say": values.text}]}, name)
	if _asked == "":
		return
	window.quick.ask_players(_asked)
	mission.put_in(_asked, "then_ask.text", values.question)
	mission.put_in(_asked, "then_ask.choices.0.say", values.first)
	mission.put_in(_asked, "then_ask.choices.1.say", values.second)
	_trigger(mission.title(_asked), {"after": values.time}, [{"talk": mission.name_of(_asked)}])

var _by_enter := false              # the last blank was filled with the keyboard
var _asked := ""                   # the talk with the question that was just made


func _make_opening() -> void:
	var who: Variant = _speaker()
	var talk: String = mission.name_of(mission.add("talks", {"kind": "story", "lines": [{"who": who, "say": values.text}]}, say("opening")))
	if talk != "":
		_trigger(say("opening"), {"after": values.time}, [{"talk": talk}])
