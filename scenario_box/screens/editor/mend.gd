extends RefCounted
## What mends a problem with one click. The checker says what is wrong, and for the usual mistakes it is plain what helps. Each
## way is one step that can be taken back, and never more than what its button says.

# What the checker says, or a part of it, and who offers something for it. What stands between quotes there is handed on.
const FOR := {
	"This group waits, but no event ever sends it.": "_nobody_sends",
	"An event sends this group, but it is there from the start.": "_comes_later",
	"The mission is won as soon as ": "_too_late",
	"This goal waits, but no event ever starts it.": "_nobody_starts",
	"An event starts this goal, but it is there from the start.": "_starts_at_once",
	"No event starts this talk.": "_nobody_plays",
	"No event leads to this ending.": "_no_way_there",
	"There is no sound file \"": "_other_file",
	"There is no picture \"": "_other_file",
	"Nothing ever plays this music.": "_no_music_yet",
	"Nothing ever plays this sound.": "_nobody_hears",
	"This event starts turned off, and nothing turns it on.": "_turned_off",
	"so it goes there in its own way and may leave again.": "_ai_holds",
	"may be dead by then. Say who speaks": "_may_be_dead",
	"belongs to another side.": "_other_side",
	"This seat has no group": "_leads_nobody",
	"isn't known here. It is kept but does nothing.": "_unknown_field",
	"Nothing can end this scenario: it has no goal": "_no_end",
	"Nobody says anything here.": "_first_line",
	"This doesn't reach far enough over the water": "_longer",
	"No road leads from the town": "_road_there",
	"This cuts through a road": "_gap",
	"This building stands ": "_free_spot",
	"This building is too close to ": "_free_spot",
	"This building is in the way of the starting place ": "_free_spot",
	"This stands in a building": "_free_spot",
	"This goes through a building": "_free_spot",
	"This is in the water": "_free_spot",
	"This town is too close to the edge": "_free_spot",
	" the map, which ends ": "_onto_map",
	" m are left of this hill, because": "_free_spot",
	"This hill lies on the plateau": "_free_spot",
	" m of room.": "_free_spot",                                      # a lake or marsh
	"This starting place is too close to the edge": "_onto_map",
	"The starting place \"": "_free_spot",
	"The town \"": "_free_spot",
	"over the edge of the plateau \"": "_cliff_away",
	"is too close to the plateau \"": "_cliff_away",
	"There is no river here, so there won't be a ford.": "_onto_river",
	"One end of this road leads nowhere.": "_join",
	"This plateau has no ramp": "_ramp",
	"in the middle of the land. Let it": "_to_the_edge",
	"The map needs a \"code\".": "_choose_map",
	"No map has been chosen yet.": "_choose_map",
	"doesn't look like a map code of the game": "_choose_map",
	"This event has no condition.": "_ask_when",
	"Nothing happens here.": "_ask_step",
	"This has to be an entry with { }.": "_fill_blank",
	" is missing here.": "_fill_blank",
	"This step needs ": "_fill_blank",
	"\" needs \"": "_fill_blank",
	"This condition needs ": "_fill_blank",
	"A repeating event needs \"rest\"": "_rest",
	"a \"wait_until\" without \"give_up\"": "_give_up",
	"never ends, so this waits for the longest time.": "_rounds",
	"No event ever finishes or fails this goal.": "_goal_done",
	"No event ever fails this goal, so everybody reaches it.": "_goal_fails",
	"No way to win was found.": "_no_end",
	"This side has no goal that counts": "_goal_for_side",
	"count down, so it never runs out.": "_counts_down",
	"isn't in any group here, so this never becomes true.": "_into_group",
	"is in no group, so nothing comes of this.": "_into_group",
	"waits, and no event ever sends it, so nothing comes of this.": "_send_named",
	"may be dead by then. Ask for": "_protect",
	"isn't a soldier. Add": "_soldier",
	"This does nothing, because only a soldier is on the field.": "_soldier_here",
	"Only somebody with \"soldier\": true has this.": "_soldier_here",
	"There are between 2 and": "_more_answers",
	"Exactly one choice needs \"otherwise\"": "_usual_answer",
	"There is no value called": "_make_value",
	"Nothing asks what was answered here": "_follows",
	"The players lose here because": "_show_time",
	"No event ever goes to the stage": "_stage_out",
	"There is no seat, so nobody could play.": "_first_role",
	"A group has between 1 and": "_alone_there",
	"Every side gets this, so the enemy does as well.": "_who_sees",
	"There is no ": "_choose_another",
	THEY_LEAVE: "_let_stay",
	DEAD_END: "_fail_without_them",
}
## What the editor finds by itself (`_mission_found` in `window.gd`): nobody is left at a goal.
const THEY_LEAVE := "The defenders of this place go for the enemy."
const DEAD_END := "Nothing happens when the group of this goal is lost."
const NO_WORDS := "Text is missing here."          # the checker's own words
const LATER := "1:00"
const SOON := "0:05"
const RAMP := 14.0
const REST := "0:30"
const PATIENT := "2:00"           # as long as a "wait_until" waits at most, if nobody said
const COUNTS := "3:00"

var window: CanvasLayer
var mission: RefCounted:
	get: return window.mission


func say(key: String, values := {}) -> String:
	return window._say("mend." + key, values)


## [[words, what to do], ...] for something that the checker found. `raw` in it is what it said, before the window's own words.
func ways(f: Dictionary) -> Array:
	if f.has("test"):
		var plan: Dictionary = window.tests.without_lost(f.test)
		return [] if plan.is_empty() else [[say("out_of_test"), func() -> void:
			window.tests.keep(f.test, plan)
			window.tests_changed()
			window._tests_late = true]]          # and what is left of it is played again
	var raw := str(f.get("raw", ""))
	for part in FOR:
		if raw.contains(part):
			return call(FOR[part], f, raw.get_slice("\"", 1) if raw.count("\"") > 1 else "")
	return []


## A row of buttons for it, or null if nothing can be offered.
func buttons(f: Dictionary) -> Control:
	var some: Array = ways(f)
	if some.is_empty():
		return null
	var look: RefCounted = window.look
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	for way in some:
		var press: Button = window.parts.button(way[0], way[1])
		press.add_theme_font_size_override("font_size", look.px(13))
		for state in ["normal", "hover", "pressed", "focus"]:
			var small: StyleBoxFlat = press.get_theme_stylebox(state).duplicate()
			small.set_content_margin(SIDE_TOP, 2)
			small.set_content_margin(SIDE_BOTTOM, 2)
			small.set_content_margin(SIDE_LEFT, 8)
			small.set_content_margin(SIDE_RIGHT, 8)
			press.add_theme_stylebox_override(state, small)
		press.custom_minimum_size.y = 0
		row.add_child(press)
	return row


func _is_there(id: String) -> bool:
	return id != "" and mission.entry(id) is Dictionary


func _longer(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[window._say("one.reach_over"), func() -> void: window.desk.reach_over(id)]] if window.desk.entry(id) is Dictionary and window.desk.reach_over(id, true) else []


func _gap(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("gap"), func() -> void: window.desk.leave_gap(id)]] if window.desk.leave_gap(id, true) else []


func _road_there(_f: Dictionary, name: String) -> Array:
	var id := "country.towns." + name
	if not window.desk.entry(id) is Dictionary or window.desk.has_road(id):
		return []
	return [[window._say("one.lead_road"), func() -> void: window.desk.lead_road_to(id)]]


func _onto_map(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	if window.resize.is_too_far(id):
		return [] if window.desk.is_locked(id) else [[say("cut"), func() -> void: window.resize.cut(id)]]
	return _with_it(f, "one.onto_map", window.desk.bring_onto_map) if window.desk.way_onto_map(str(f.get("id", ""))) != Vector2.ZERO else []


func _onto_river(f: Dictionary, _name: String) -> Array:
	return _with_it(f, "one.onto_river", window.desk.ford_to_river) if not window.desk.map_data.land(window.desk.edits.scenario.get("map", {}), window.desk.survey).rivers.is_empty() else []


func _free_spot(f: Dictionary, _name: String) -> Array:
	if not window.desk.can_go_free(str(f.get("id", ""))):
		return []
	return _with_it(f, "one.free_spot" if window.desk.goes_free_with(str(f.id)).size() == 1 else "one.free_spot_all", func(id: String) -> void:
		if not window.desk.to_free_spot(id):
			window.desk.tell(window._say("one.no_free_spot")))


# A road or river stays as it was drawn. The high ground goes out of its way.
func _cliff_away(f: Dictionary, name: String) -> Array:
	if not f.id.get_slice(".", 1) in ["roads", "rivers"]:
		return _free_spot(f, name)
	var plateau := "country.plateaus." + str(f.raw).get_slice("the plateau \"", 1).get_slice("\"", 0)
	if not window.desk.entry(plateau) is Dictionary or window.desk.is_locked(plateau):
		return []
	return [[window._say("one.cliff_away"), func() -> void:
		if not window.desk.own("country.plateaus") or not window.desk.to_free_spot(plateau):
			window.desk.tell(window._say("one.no_free_spot"))]]


func _join(f: Dictionary, _name: String) -> Array:
	return _with_it(f, "one.join_road", window.desk.join_road) if window.desk.entry(str(f.get("id", ""))) is Dictionary and not window.desk.loose_ends(str(f.id)).is_empty() else []


func _ramp(f: Dictionary, _name: String) -> Array:
	return _with_it(f, "ramp.add", window.desk.add_ramp.bind(RAMP))


func _to_the_edge(f: Dictionary, _name: String) -> Array:
	return _with_it(f, "one.to_the_edge", window.desk.lead_to_edge)


# These change what is chosen, so that is chosen first. The maker sees at once what became of it.
func _with_it(f: Dictionary, key: String, how: Callable) -> Array:
	var id := str(f.get("id", ""))
	if not window.desk.entry(id) is Dictionary or window.desk.is_locked(id):
		return []
	return [[window._say(key), func() -> void:
		window.desk.choose([id])
		how.call(id)]]


func _let_stay(f: Dictionary, _name: String) -> Array:
	for one in window._details.mission_details.leavers():
		if one[0] == f.get("id"):
			return [[window._say("acts.let_stay"), window._details.mission_details.let_stay.bind(one[1])]]
	return []


func _fail_without_them(f: Dictionary, _name: String) -> Array:
	return [[window._say("goal.then_lost"), window.quick.fail_without_them.bind(f.id)]] if f.get("id") in window.quick.dead_ends() else []


func _nobody_sends(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	if not _is_there(id):
		return []
	return [[say("ask_when"), func() -> void: window.quick.ask_when(id)], [say("there_at_once"), func() -> void: mission.change(id, {"waits": null})],
		[say("trigger_sends"), func() -> void: _trigger("then.send", {"who": mission.title(id)}, LATER, {"send": mission.name_of(id)})]]


# A goal after the last one, so that the mission goes on: against those who come, or any other.
func _too_late(f: Dictionary, name: String) -> Array:
	var goal := "goals." + name
	var who := str(f.get("raw", "")).get_slice("\"", 3)
	if not _is_there(goal) or not _is_there("groups." + who):
		return []
	var beat := {"do": "destroy", "group": who, "after": name}
	var out := [[window.quick.text_for(beat), func() -> void: window.quick._new_goal(beat.duplicate(), true)]]
	var place: Variant = mission.entry(goal).get("place")
	if place is String and _is_there("places." + place) and str(mission.entry(goal).get("do")) != "hold":
		var hold := {"do": "hold", "place": place, "after": name}
		out.push_front([window.quick.text_for(hold), func() -> void: window.quick._new_goal(hold.duplicate(), true)])
	out.append([say("next_goal"), func() -> void: window.quick.ask_goal_after(goal)])
	return out


func _comes_later(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("comes_later"), func() -> void: mission.change(id, {"waits": true})]] if _is_there(id) else []


func _starts_at_once(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [] if not _is_there(id) else [[say("goal_waits"), func() -> void: mission.change(id, {"waits": true})]]


func _nobody_starts(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	if not _is_there(id):
		return []
	return [[say("goal_at_once"), func() -> void: mission.change(id, {"waits": null})],
		[say("ask_when"), func() -> void: window.quick.ask_when(id)]]


func _nobody_plays(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("trigger_plays"), func() -> void: _trigger("mend.talk_begins", {"what": mission.title(id)}, SOON, {"talk": mission.name_of(id)})]] if _is_there(id) else []


# Two players against each other. `key` is the field that says for whom it is: a talk's or a step's.
func _who_sees(f: Dictionary, key: String) -> Array:
	var id := str(f.get("id", ""))
	if not _is_there(id):
		return []
	var spot: String = window._step_of(str(f.get("spot", ""))) if mission.part_of(id) in ["events", "own_steps"] else ""
	var into := (spot + "." if spot != "" else "") + key
	return [[say("for_both"), func() -> void: mission.put_in(id, into, "everyone")]] \
		+ mission.led_by_players().map(func(side: String) -> Array: return [say("for_one", {"side": mission.title("sides." + side)}), func() -> void: mission.put_in(id, into, side)])


func _nobody_hears(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("sound_battle"), func() -> void: mission.change(id, {"for": "battle"})],
		[say("ask_when"), func() -> void: window._mission_sheet.around.play_when.call_deferred(id, window.quick._middle())]] if _is_there(id) else []


# Wherever the mission names the one that is missing. A queue can do without it, too.
func _other_file(f: Dictionary, file: String) -> Array:
	if file == "":
		return []
	var media: Control = window._mission_sheet.media
	var out := [[say("other_file"), func() -> void: media.choose_instead.call_deferred(file, window.quick._middle())]]
	var id := str(f.get("id", ""))
	var music: RefCounted = media.tab("music")
	var at: int = music.tracks(mission.entry(id)).find(file) if mission.part_of(id) == "music" and _is_there(id) else -1
	if at >= 0 and music.tracks(mission.entry(id)).size() > 1:
		out.append([media.say("queue.drop"), func() -> void: music.drop_track(id, at)])
	return out


# Only one piece begins with the battle, so that is offered while it is free.
func _no_music_yet(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	if not _is_there(id):
		return []
	var out := [[say("ask_when"), func() -> void: window.quick.ask_what_happens.call_deferred(window.quick._middle(), {"music": mission.name_of(id)})]]
	var media: GDScript = window._mission_sheet.media.get_script()
	if not mission.all_of("music").values().any(func(e: Variant) -> bool: return e is Dictionary and "battle" in media.moments_of(e)):
		out.push_front([say("sound_battle"), func() -> void: mission.change(id, {"for": "battle"})])
	else:
		out.push_front([window._say("ready.fight_music") + " …", func() -> void: window.ready_made.open.call_deferred("fight_music")])
	return out


func _take_out(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("delete"), func() -> void: mission.remove([id])]] if _is_there(id) else []


func _no_way_there(f: Dictionary, name: String) -> Array:
	var id := str(f.get("id", ""))
	return ([[window._say("ending.leads"), func() -> void: window.quick.ask_what_happens(window.quick._middle(), {"end": mission.name_of(id)})]] if _is_there(id) else []) + _take_out(f, name)


func _turned_off(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("turn_on"), func() -> void: mission.change(id, {"off": null})]] if _is_there(id) else []


func _ai_holds(_f: Dictionary, name: String) -> Array:
	var id := "groups." + name
	return [[say("triggers_lead", {"who": mission.title(id)}), func() -> void: mission.change(id, {"owner": "story"})]] if _is_there(id) else []


func _may_be_dead(_f: Dictionary, name: String) -> Array:
	var id := "people." + name
	if not _is_there(id):
		return []
	var out := [[say("cannot_die", {"who": mission.title(id)}), func() -> void: mission.change(id, {"protected": "full"})]]
	if mission.side_of(id) in mission.led_by_players():
		out.push_front([say("death_loses", {"who": mission.title(id)}), func() -> void: window.quick._new_goal({"do": "keep_alive", "person": name}, true)])
	var others: Array = mission.options("person").filter(func(one: Array) -> bool: return one[0] is String and one[0] != name and not one[0].begins_with("$"))
	if not others.is_empty():
		out.append([say("another_speaks"), func() -> void:
			window.blank.choose_from(window.quick._middle(), others, window._say("list.search"), func(who: String) -> void: mission.change(id, {"if_dead": who}))])
	return out


# Somebody of the one side in a group of the other.
func _other_side(f: Dictionary, name: String) -> Array:
	var id := "people." + name
	var group := str(f.get("id", ""))
	if not _is_there(id) or mission.part_of(group) != "groups" or not _is_there(group):
		return []
	var side: String = mission.side_of(group)
	return [[say("change_side", {"who": mission.title(id), "side": mission.title("sides." + side)}), func() -> void: mission.change(id, {"side": side})]] if side != "" else []


func _leads_nobody(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	if not _is_there(id):
		return []
	var side := str(mission.entry(id).get("side", ""))
	var theirs: Array = mission.ids("groups").filter(func(g: String) -> bool: return mission.side_of(g) == side and mission.leader(mission.entry(g)) != "player")
	return [[say("lead_them", {"side": mission.title("sides." + side)}), func() -> void:
		mission._as_one(window._say("do.change"), func() -> void:
			for g in theirs:
				mission.change(g, {"owner": null, "seat": mission.name_of(id)}))]] if not theirs.is_empty() else []


func _unknown_field(f: Dictionary, name: String) -> Array:
	var id := str(f.get("id", ""))
	var spot := str(f.get("spot", ""))
	var here: Variant = mission.at_spot(mission.entry(id), spot) if _is_there(id) else null
	if not here is Dictionary or not here.has(name):
		return []
	return [[say("take_out"), func() -> void:
		var whole: Dictionary = mission.entry(id).duplicate(true)
		mission.at_spot(whole, spot).erase(name)
		mission.put(id, whole)]]


func _no_end(_f: Dictionary, _name: String) -> Array:
	return [[say("add_goal"), func() -> void: window.quick.ask_goal()]]


func _goal_for_side(f: Dictionary, _name: String) -> Array:
	var side: String = mission.name_of(str(f.get("where", "")))
	return [[say("goal_for_side", {"side": mission.title("sides." + side)}), func() -> void: window.quick.ask_goal(window.quick._middle(), "", "", false, side)]] if side in mission.led_by_players() else []


func _first_line(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("first_line"), func() -> void:
		window.choose_thing(id)
		window.quick.next_line(id, -1)]] if mission.part_of(id) == "talks" and _is_there(id) else []


# A trigger that is whole from the start. When it runs is a guess, so it opens to be changed.
func _trigger(named: String, values: Dictionary, after: String, step: Dictionary) -> void:
	window.quick._new_trigger(window._say(named, values).left(48), {"after": after}, step)


func _choose_map(_f: Dictionary, _name: String) -> Array:
	return [[say("choose_map"), func() -> void: window.open_picker()]]


# --- Triggers

func _is_trigger(f: Dictionary) -> bool:
	return mission.part_of(str(f.get("id", ""))) == "events" and _is_there(str(f.id))


# Opens the trigger as sentences, because a blank can be filled there, and goes on once it's there.
func _in_trigger(id: String, spot: String, how: Callable) -> void:
	window.choose_thing(id, spot)
	if window._mission_sheet.view == "script":
		window._mission_sheet.show_as("lines")
	how.call_deferred()


func _ask_when(f: Dictionary, _name: String) -> Array:
	return [[say("choose_when"), func() -> void: _in_trigger(f.id, "when", func() -> void: window._mission_sheet.begin(f.id))]] if _is_trigger(f) else []


func _ask_step(f: Dictionary, _name: String) -> Array:
	if not _is_trigger(f):
		return []
	var list := str(f.get("spot", ""))
	var out := [[say("choose_step"), func() -> void: _in_trigger(f.id, "", func() -> void: window._mission_sheet.add_step(list, 0, window.quick._middle()))]]
	if list == "do":
		out.append([say("delete"), func() -> void: mission.remove([f.id])])
	return out


# Only where the sentence really has an empty blank at this place.
func _fill_blank(f: Dictionary, _name: String) -> Array:
	if not _is_trigger(f):
		return []
	var spot: String = window._step_of(str(f.get("spot", "")))
	if spot == "" or window._mission_sheet == null:
		return []
	return [[say("choose_now"), func() -> void: _in_trigger(f.id, spot, func() -> void: window._mission_sheet.next_blank(spot))]]


func _rest(f: Dictionary, _name: String) -> Array:
	if not _is_trigger(f):
		return []
	return [[say("rest"), func() -> void: mission.put_in(f.id, "repeat.rest", REST)],
		[say("only_once"), func() -> void: mission.change(f.id, {"repeat": null})]]


func _give_up(f: Dictionary, _name: String) -> Array:
	return [[say("give_up"), func() -> void:
		var whole: Dictionary = mission.entry(f.id).duplicate(true)
		_end_waits(whole.get("do"), 0)
		mission.put(f.id, whole)]] if _is_trigger(f) else []


func _end_waits(steps: Variant, deep: int) -> void:
	for step in steps if steps is Array and deep < 12 else []:
		if not step is Dictionary:
			continue
		if step.has("wait_until") and not step.has("give_up"):
			step["give_up"] = PATIENT
		for inner in ["then", "else", "do"]:
			_end_waits(step.get(inner), deep + 1)


func _rounds(f: Dictionary, _name: String) -> Array:
	var spot := str(f.get("spot", ""))
	var order: Variant = mission.at_spot(mission.entry(f.id), spot) if _is_trigger(f) else null
	if not order is Dictionary or not order.has("do"):
		return []
	return [[say("rounds"), func() -> void: mission.put_in(f.id, spot + ".rounds", 2)],
		[say("dont_wait"), func() -> void: mission.put_in(f.id, spot + ".and_wait", null)]]


func _stage_out(_f: Dictionary, name: String) -> Array:
	var out := [[say("ask_when"), func() -> void: window.quick.ask_when("stages." + name)]]
	if mission.uses_stage(name).is_empty():
		out.append([say("take_out"), func() -> void: mission.set_stages(mission.stages().filter(func(one: Variant) -> bool: return one != name))])
	return out


# --- Goals and values

func _goal_done(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("trigger_finishes"), func() -> void: _open_trigger("then.finish", {"goal": mission.title(id)}, {"finish": mission.name_of(id)})]] if _is_there(id) else []


func _goal_fails(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("trigger_fails"), func() -> void: _open_trigger("then.fail", {"goal": mission.title(id)}, {"fail": mission.name_of(id)})]] if _is_there(id) else []


func _counts_down(_f: Dictionary, name: String) -> Array:
	return [[say("counts_down"), func() -> void: _trigger("then.countdown", {"value": mission.title("values." + name)}, SOON, {"countdown": name, "for": COUNTS})]] if _is_there("values." + name) else []


# A value that a text already names, as a number.
func _make_value(_f: Dictionary, name: String) -> Array:
	if mission.free_name("values", name) != name:
		return []
	# Whoever turns it on, or only asks whether it is on, means a switch.
	var all := JSON.stringify(mission.edits.scenario)
	var is_switch: bool = all.contains('"set":"%s","to":true' % name) or all.contains('"set":"%s","to":false' % name) or all.contains('{"value":"%s"}' % name)
	return [[say("make_switch" if is_switch else "make_value", {"name": name}), func() -> void: mission.add("values", {"type": "switch", "start": false} if is_switch else {"type": "number", "start": 0}, name)]]


const KIND_OF := {"groups": "group", "places": "place", "goals": "goal", "talks": "talk", "people": "person", "seats": "seat", "endings": "ending", "achievements": "achievement"}

## The id of what a problem misses, such as "groups.trucks", or "".
func lost_by(f: Dictionary) -> String:
	var raw := str(f.get("raw", ""))
	if not raw.begins_with("There is no ") or not raw.contains(" called \""):
		return ""
	var name := raw.get_slice("\"", 1)
	for m in mission.edits.mentions.of(mission.edits.scenario):
		if str(m.to).get_slice(".", 1) == name and KIND_OF.has(str(m.to).get_slice(".", 0)) and not _is_there(m.to):
			return m.to
	return ""


# Something was deleted, and others still name it. Another one takes its place everywhere, or they go, too.
func _choose_another(f: Dictionary, _name: String) -> Array:
	var lost := lost_by(f)
	if lost == "":
		return []
	var part := lost.get_slice(".", 0)
	var out := []
	if not mission.options(KIND_OF[part]).is_empty():
		out.append([say("another"), func() -> void:
			window.blank.ask(window.quick._middle(), KIND_OF[part], null, func(now: Variant) -> void:
				var count: int = mission.edits.point_to(lost, part + "." + str(now)) if now is String else 0
				if count > 0:
					window.toast(say("another_done", {"count": count}) if count > 1 else say("another_done_one")))])
	var plan: Dictionary = window.late.call("with_it").new().plan(mission.edits.scenario, [lost], mission.edits.mentions, window.desk.map_data)
	var goes := []
	if plan.steps > 0:
		goes.append(say("steps_one") if plan.steps == 1 else say("steps", {"count": plan.steps}))
	if not plan.gone.is_empty():
		goes.append(window.desk.title_of(plan.gone[0]) if plan.gone.size() == 1 else say("things", {"count": plan.gone.size()}))
	if not goes.is_empty():
		out.append([say("take_with", {"what": ", ".join(goes)}), window._remove_with_it.bind([], plan)])
	return out


func _first_role(_f: Dictionary, _name: String) -> Array:
	return [[say("first_role"), func() -> void: window.new_entry("seats")]]


# --- Groups and people

func _send_named(f: Dictionary, name: String) -> Array:
	return _nobody_sends({"id": "groups." + name} if _is_there("groups." + name) else f, "")


func _into_group(_f: Dictionary, name: String) -> Array:
	var id := "people." + name
	if not _is_there(id):
		return []
	var side: String = mission.side_of(id)
	var some: Array = mission.options("group").filter(func(one: Array) -> bool: return one[0] is String and _is_there("groups." + one[0]) and (side == "" or mission.side_of("groups." + one[0]) == side))
	if some.is_empty():
		return []
	return [[say("into_group", {"who": mission.title(id)}), func() -> void:
		window.blank.choose_from(window.quick._middle(), some, window._say("list.search"), func(group: String) -> void:
			mission._as_one(window._say("do.change_one", {"what": mission.title(id)}), func() -> void:
				var there: Variant = mission.entry("groups." + group).get("people")
				mission.change("groups." + group, {"people": (there if there is Array else []) + [name]})
				mission.change(id, {"soldier": true})))]]


func _protect(_f: Dictionary, name: String) -> Array:
	var id := "people." + name
	return [[say("cannot_die", {"who": mission.title(id)}), func() -> void: mission.change(id, {"protected": "full"})]] if _is_there(id) else []


func _soldier(_f: Dictionary, name: String) -> Array:
	return _soldier_here({"id": "people." + name}, "")


func _soldier_here(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("soldier", {"who": mission.title(id)}), func() -> void: mission.change(id, {"soldier": true})]] if mission.part_of(id) == "people" and _is_there(id) else []


# --- What players are asked

func _answers(f: Dictionary) -> Variant:
	var id := str(f.get("id", ""))
	return mission.at_spot(mission.entry(id), "then_ask.choices") if mission.part_of(id) == "talks" and _is_there(id) else null


func _more_answers(f: Dictionary, _name: String) -> Array:
	var now: Variant = _answers(f)
	if not now is Array or now.size() > 1:
		return []
	return [[say("add_answers"), func() -> void:
		var all: Array = now.duplicate(true)
		while all.size() < 2:
			all.append({"say": window._say("yes" if all.is_empty() else "no")})
		mission.put_in(f.id, "then_ask.choices", _last_is_usual(all))]]


func _usual_answer(f: Dictionary, _name: String) -> Array:
	var now: Variant = _answers(f)
	return [[say("last_answer"), func() -> void: mission.put_in(f.id, "then_ask.choices", _last_is_usual(now.duplicate(true)))]] if now is Array and now.size() > 1 and now[-1] is Dictionary else []


static func _last_is_usual(all: Array) -> Array:
	for one in all:
		if one is Dictionary:
			one.erase("otherwise")
	all[-1]["otherwise"] = true
	return all


func _follows(f: Dictionary, _name: String) -> Array:
	var now: Variant = _answers(f)
	var out := []
	for i in mini(now.size(), 4) if now is Array else 0:
		var says: String = mission.read(str(now[i].get("say", ""))) if now[i] is Dictionary else ""
		if says != "":
			out.append([say("follows", {"answer": window.look.plain(says, 24)}), func() -> void: window.quick.when_answered(f.id, i, window.quick._middle())])
	return out


# A countdown beside the goals that runs out in the same moment.
func _show_time(f: Dictionary, _name: String) -> Array:
	if not _is_trigger(f):
		return []
	var when: Variant = mission.entry(f.id).get("when")
	if not when is Dictionary or not when.get("after") is String:
		return []
	return [[say("show_time"), func() -> void:
		mission._as_one(say("show_time"), func() -> void:
			var value: String = mission.name_of(mission.add("values", {"type": "number", "start": 0}, "time_left"))
			var begins := {"after": "0:00"}
			if when.has("since"):
				begins["since"] = when.since
			mission.add("events", {"name": say("time_left"), "when": begins, "do": [{"countdown": value, "for": when.after}, {"show": value, "text": say("time_left"), "like": "time"}]}, say("time_left")))]]


# A trigger whose When only the maker can know. It opens there.
func _open_trigger(named: String, values: Dictionary, step: Dictionary) -> void:
	var words: String = window._say(named, values).left(48)
	var id: String = mission.add("events", {"name": words, "do": [step]}, words)
	if id != "":
		_in_trigger(id, "when", func() -> void: window._mission_sheet.begin(id))


# A group with nobody but people with names: as many men as there are of them, as when one is placed on the map.
func _alone_there(f: Dictionary, _name: String) -> Array:
	var who: Variant = mission.entry(str(f.get("id", ""))).get("people") if _is_there(str(f.get("id", ""))) else null
	if not who is Array or who.is_empty() or not who.all(func(p: Variant) -> bool: return p is String and _is_there("people." + p)):
		return []
	return [[say("alone") if who.size() == 1 else say("alone_many"), func() -> void:
		mission._as_one(say("alone"), func() -> void:
			for p in who:
				mission.change("people." + p, {"soldier": true})
			mission.change(str(f.id), {"units": ["rifles:%d" % who.size()]}))]]
