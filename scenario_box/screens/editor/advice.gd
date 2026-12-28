extends RefCounted
## What the checker finds, said to somebody who makes a mission in the editor: what happens to the players, then what to do about
## it. The checker itself speaks to people who write the file, and its sentences stay as they are for them. `mend.gd` has the
## buttons that go with it.
##
## A new sentence in the checker needs nothing here, but it reads better with a line. `dev/tests/advice.gd` finds a line
## whose sentence is gone from the checker.

# [what the checker says, the words in en.json under map.problem]. %s is a name and becomes {a}, the next one {b}, then {c}.
const SAID := [
	["This has to be an entry with { }.", "empty"],
	["The map needs a \"code\".", "no_map"],
	["No map has been chosen yet.", "no_map"],
	["\"%s\" doesn't look like a map code of the game. Take one that the game shows for a map.", "odd_map"],
	# Players and sides
	["This seat has no group, so its player has nobody to lead.", "no_group"],
	["People lead both sides, so there is only one level and this does nothing.", "one_level"],
	["Both sides get this, so the enemy does as well. Say for whom it is with \"%s\", or write \"%s\": \"everyone\".", "both_see"],
	["No group and no event asks for \"%s\", so it makes no difference what is picked.", "pick_for_nothing"],
	["Nobody plays on this side, so this changes nothing.", "nobody_there"],
	["This side has no goal that counts, so it wins only when the other side fails or has nobody left.", "side_without_goal"],
	# Groups and people
	["This group waits, but no event ever sends it.", "never_sent"],
	["\"%s\" waits, and no event ever sends it, so nothing comes of this.", "about_never_sent"],
	["\"%s\" is in no group, so nothing comes of this.", "about_nobody"],
	["\"%s\" isn't in any group here, so this never becomes true.", "about_nobody"],
	["An event sends this group, but it is there from the start. Add \"waits\": true.", "not_waiting"],
	["There are more people (%d) than men in this group (%d).", "too_many_people"],
	["\"%s\" belongs to another side.", "other_side"],
	["This group has only vehicles, so no man in it becomes \"%s\". Put them into a group with men, or give them a \"class\".", "only_vehicles"],
	["\"%s\" never gets an order, so this never becomes true.", "no_order"],
	["The game's AI leads \"%s\", so it goes there in its own way and may leave again. To stay, it needs the \"owner\" \"story\".", "ai_holds"],
	["\"%s\" may be dead by then. Say who speaks instead with \"if_dead\"; as it is, the line is left out.", "speaker_dead"],
	["\"%s\" may be dead by then. Ask for \"not\" \"dead\" first, or protect them with \"protected\": \"full\".", "may_be_dead"],
	["A group has between 1 and %d units.", "no_units"],
	["\"%s\" isn't a soldier. Add \"soldier\": true to the person.", "no_soldier"],
	["This does nothing, because only a soldier is on the field. Add \"soldier\": true.", "only_a_voice"],
	["Only somebody with \"soldier\": true has this. Otherwise it does nothing.", "only_a_voice"],
	["Nobody in this unit has a launcher, so this does nothing.", "no_launcher"],
	["\"%s\" begins frozen, and frozen men notice nothing.", "frozen"],
	["Both are on the side \"%s\". Only enemies are noticed.", "own_side"],
	["To belong to a player, the group needs a \"seat\", or \"players\": true on a side that players lead.", "no_player"],
	# Goals and the end
	["\"%s\" may be missing, because it depends on what a player picks. Then nobody can do this goal.", "goal_group_missing"],
	["\"%s\" is already in this place when the battle begins, so the goal is done at once.", "goal_at_once"],
	["No way to win was found.", "no_win"],
	["Nothing can end this scenario: it has no goal that counts, and no event that ends it.", "no_end"],
	["Nothing can end this scenario: it ends by events, but no event has an \"end\" step.", "no_end_step"],
	["This goal waits, but no event ever starts it.", "goal_never_opens"],
	["An event starts this goal, but it is there from the start. Add \"waits\": true.", "goal_not_waiting"],
	["No event ever finishes or fails this goal.", "goal_open"],
	["No event ever fails this goal, so everybody reaches it.", "goal_never_fails"],
	["No event leads to this ending.", "ending_never"],
	["The players lose here because %s are over, and no \"countdown\" shows it.", "hidden_deadline"],
	# Triggers
	["This event has no condition. Add \"when\".", "no_when"],
	["Nothing happens here.", "no_step"],
	["This event starts turned off, and nothing turns it on.", "stays_off"],
	["A repeating event needs \"rest\", the time between two runs.", "no_rest"],
	["This event repeats, but only when its steps are through, and a \"wait_until\" without \"give_up\" can hold them up for ever. Add \"give_up\".", "holds_up"],
	["These rounds run without a pause, and that makes more than %d steps in one moment. Then all events are stopped. Put a \"wait\" among the steps, or take fewer rounds.", "too_fast"],
	["Nobody set this event off, so nobody can tell the others. It needs a \"when\" about a group.", "warn_by_nobody"],
	["A patrol without \"rounds\" never ends, so this waits for the longest time.", "endless_patrol"],
	["No event ever goes to the stage \"%s\".", "stage_never"],
	["No event ever lets \"%s\" count down, so it never runs out.", "never_counts"],
	["This is never reached, because \"%s\" stands before it. It has to be the last step.", "after_the_end"],
	["\"%s\" isn't known here. It is kept but does nothing.", "unknown"],
	# Talks, texts and music
	["Nobody says anything here.", "no_line"],
	["No event starts this talk.", "talk_never"],
	["Text is missing here.", "no_text"],
	["There are between 2 and %d choices.", "answers"],
	["Nothing asks what was answered here, so it makes no difference.", "answers_unheard"],
	["Exactly one choice needs \"otherwise\": true, for when nobody answers.", "no_usual"],
	["Somebody speaks here, but there is no \"text\" to read for those who play without sound.", "only_voice"],
	["There is no sound file %s in this pack.", "no_sound_file"],
	["There is no picture %s in this pack.", "no_picture_file"],
	["Nothing ever plays this music.", "music_never"],
	["Nothing ever plays this sound.", "sound_never"],
	["\"all\" means every sound. Give this another name.", "sound_all"],
	["\"pause_up_to\" is shorter than \"pause\".", "sound_pause"],
	["\"%s\" already plays then, so this isn't heard.", "music_twice"],
	["\"%s\" stays as it is here. Values are only filled in during the battle.", "value_too_early"],
	["There is no value called \"%s\", so \"%s\" stays as it is.", "no_value"],
	["\"%s\" is a switch, and that says nothing in a text. Use a number or a word.", "switch_in_text"],
	["Players never see this name, only the text of a \"mark\".", "name_unseen"],
	["Above a soldier the game shows only letters, digits, spaces, dots, hyphens and apostrophes. \"%s\" appears without the rest.", "odd_letters"],
	["This text has %d letters, at most %d.", "long_text"],
	# Names that were chosen, or weren't
	["The blank \"%s\" isn't filled in.", "empty"],
	["The %s is missing here.", "nothing_chosen"],
	["There is no %s called \"%s\".*", "gone"],
	["This has to be the name of %s %s, not %s.*", "wrong_kind"],
	["\"%s\" is a path. Here it needs a place with \"at\".", "way_for_area"],
	["\"%s\" is a single place. Here it needs one with \"path\".", "area_for_way"],
	["\"%s\" has no vehicle to ride in.", "no_vehicle"],
	["\"%s\" has no \"seat\", so it can't be handed to a player.", "no_role"],
	["\"%s\" has no conditions in it.", "no_condition"],
	["This step needs \"%s\".", "needs"],
	["This %s needs %s.", "needs_one"],
	["\"%s\" needs %s.", "needs_one"],
]
## What the checker calls something, where the editor has another word for it.
const KINDS := {"seat": "role", "event": "trigger", "place": "area", "group or side": "group or side", "goal that counts": "goal"}

var _patterns := []


## [key, {"a": ..., "b": ..., "c": ...}] for a sentence of the checker, or [] if there is nothing better to say.
func on(text: String) -> Array:
	if _patterns.is_empty():
		for one in SAID:
			_patterns.append([RegEx.create_from_string(pattern(one[0])), one[1]])
	for one in _patterns:
		var found: RegExMatch = one[0].search(text)
		if found == null:
			continue
		var values := {}
		for i in range(1, found.get_group_count() + 1):
			values["abc"[i - 1]] = found.get_string(i)
		for name in ["nothing_chosen", "gone"]:
			if one[1] == name:
				values.a = KINDS.get(values.a, values.a)
		return [one[1], values]
	return []


static func pattern(said: String) -> String:
	var out := ""
	for letter in said.trim_suffix("*"):
		out += "\\" + letter if letter in ".\\+*?()[]{}^$|" else letter
	return "^" + out.replace("%s", "(.*?)").replace("%d", "(\\d+)") + ("" if said.ends_with("*") else "$")
