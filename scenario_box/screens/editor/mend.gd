extends RefCounted
## What mends a problem with one click. The checker says what is wrong, and for the usual mistakes it is plain what helps. Each
## way is one step that can be taken back, and never more than what its button says.

# What the checker says, or a part of it, and who offers something for it. What stands between quotes there is handed on.
const FOR := {
	"This group waits, but no event ever sends it.": "_nobody_sends",
	"An event sends this group, but it is there from the start.": "_comes_later",
	"The mission is won as soon as ": "_too_late",
	"This goal waits, but no event ever starts it.": "_nobody_starts",
	"No event starts this talk.": "_nobody_plays",
	"No event leads to this ending.": "_take_out",
	"Nothing ever plays this music.": "_take_out",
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
	"One end of this road leads nowhere.": "_join",
	"This plateau has no ramp": "_ramp",
	"in the middle of the land. Let it": "_to_the_edge",
}
const LATER := "1:00"
const SOON := "0:05"
const RAMP := 14.0

var window: CanvasLayer
var mission: RefCounted:
	get: return window.mission


func say(key: String, values := {}) -> String:
	return window._say("mend." + key, values)


## [[words, what to do], ...] for something that the checker found. `raw` in it is what it said, before the window's own words.
func ways(f: Dictionary) -> Array:
	var raw := str(f.get("raw", ""))
	for part in FOR:
		if raw.contains(part):
			return call(FOR[part], f, raw.get_slice("\"", 1) if raw.count("\"") > 1 else "")
	return []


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


func _free_spot(f: Dictionary, _name: String) -> Array:
	return _with_it(f, "one.free_spot", func(id: String) -> void:
		if not window.desk.to_free_spot(id):
			window.desk.tell(window._say("one.no_free_spot")))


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


func _nobody_starts(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	if not _is_there(id):
		return []
	return [[say("goal_at_once"), func() -> void: mission.change(id, {"waits": null})],
		[say("trigger_starts"), func() -> void: _trigger("then.start", {"goal": mission.title(id)}, LATER, {"start": mission.name_of(id)})]]


func _nobody_plays(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("trigger_plays"), func() -> void: _trigger("mend.talk_begins", {"what": mission.title(id)}, SOON, {"talk": mission.name_of(id)})]] if _is_there(id) else []


func _take_out(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("delete"), func() -> void: mission.remove([id])]] if _is_there(id) else []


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


func _first_line(f: Dictionary, _name: String) -> Array:
	var id := str(f.get("id", ""))
	return [[say("first_line"), func() -> void:
		window.choose_thing(id)
		window.quick.next_line(id, -1)]] if mission.part_of(id) == "talks" and _is_there(id) else []


# A trigger that is whole from the start. When it runs is a guess, so it opens to be changed.
func _trigger(named: String, values: Dictionary, after: String, step: Dictionary) -> void:
	window.quick._new_trigger(window._say(named, values).left(48), {"after": after}, step)
