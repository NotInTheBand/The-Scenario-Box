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
	["People play against each other, so there is only one level and this does nothing.", "one_level"],
	["Every side gets this, so the enemy does as well. Say for whom it is with \"%s\", or write \"%s\": \"everyone\".", "both_see"],
	["No group and no event asks for \"%s\", so it makes no difference what is picked.", "pick_for_nothing"],
	["Nobody plays on this side, so this changes nothing.", "nobody_there"],
	["This side has no goal that counts, so it wins only when the others fail or have nobody left.", "side_without_goal"],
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
	["Between 1 and %d people can hold a post, one after the other.", "post_people"],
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
	# Achievements
	["The title is missing here.", "achievement_title"],
	["Without \"about\" nobody reads what to do for this achievement.", "achievement_about"],
	["No event ever finishes the goal \"%s\", so nobody earns this.", "achievement_goal"],
	["Nobody can be this quick.", "achievement_time"],
	["This mission can't be played on this difficulty, so nobody earns this.", "achievement_level"],
	["Nothing gives this achievement. Say with which goal or ending it is earned, or award it in an event.", "achievement_never"],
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
	["The scenario plays \"%s\", but doesn't ask to take over the player's radio. So nobody hears it there.", "radio_unasked"],
	["The scenario has no music, so the player's radio would only fall silent.", "radio_silent"],
	["\"all\" means every sound. Give this another name.", "sound_all"],
	["Nobody hears \"%s\", because it has neither a \"kind\" nor \"carries\".", "sound_unheard"],
	["Whoever has this role hears the battle from the camera, because no \"person\" belongs to it.", "hear_from_nobody"],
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
# The same for what `format/map_check.gd` says about the land, with the words under map.land_problem. Sentences about how a file is
# written aren't here, because the editor writes it right.
const LAND := [
	# Things that were built
	["This crater is under a building.", "crater_house"],
	["This building stands in another building.", "house_in_house"],
	["This building stands in \"%s\".", "house_in"],
	["This building is too close to another building. Leave %s m between them.", "house_close"],
	["This building is too close to \"%s\". Leave %s m between them.", "house_close_to"],
	["This building stands on a road, or too close to one.", "house_road"],
	["This building stands in the water.", "house_water"],
	["This building stands on the edge of a plateau.", "house_cliff"],
	["This building stands in the way of a bridge.", "house_bridge"],
	["This building is in the way of the starting place \"%s\".", "house_start"],
	["Part of its yard is left out, because a building, a road or water is there.", "yard_cut"],
	["This building is taken away, so its \"damage\" does nothing.", "gone_damage"],
	["There is no building here, the nearest is %d m away.", "no_house_near"],
	["There is no building here.", "no_house"],
	["\"%s\" already changes this building.", "house_twice"],
	["Another building stood here when this was made. The map may have changed since.", "other_house"],
	["There is no water under this, so it is left out.", "bridge_dry"],
	["This doesn't reach far enough over the water, so it may be left out. Both ends need 14 m of dry ground.", "bridge_short"],
	["A building is in the way of this, so it is left out.", "bridge_house"],
	["The edge of a plateau is in the way of this, so it is left out.", "bridge_cliff"],
	["A trench is in the way of this, so it is left out.", "bridge_trench"],
	["Another bridge is in the way of this, so it is left out.", "bridge_bridge"],
	["A road crosses the river here and gets a bridge by itself, so this is left out.", "bridge_road"],
	["This goes through a building.", "work_house"],
	["This is in the water.", "work_water"],
	["This crosses the edge of a plateau. Dig above it or below it.", "work_cliff"],
	["This cuts through a road, so vehicles can't use it any more.", "work_road"],
	["This only holds on a fire trench, and none of yours is within %s m.", "needs_trench"],
	["This runs along another trench. Trenches may cross or meet, but not lie on each other.", "trench_on_trench"],
	["This stands in a building, so it is left out.", "prop_house"],
	["This goes through a building, so part of it is left out.", "prop_part_house"],
	["This is in the water, so it is left out.", "prop_water"],
	["This is in the water, so part of it is left out.", "prop_part_water"],
	["This stands on a road, and vehicles have to go around it.", "prop_road"],
	# Places and groups
	["This place lies outside the map, which ends %d m from the middle.", "place_outside"],
	["No building stands in \"%s\", so this never comes true.", "never_ruined"],
	["No building stands in \"%s\", so nothing comes down.", "no_ruin"],
	["This group stands outside the map, which ends %d m from the middle.", "group_outside"],
	["This group stands in the lake \"%s\".", "group_lake"],
	["This group stands in the marsh \"%s\", where vehicles don't get through.", "group_marsh"],
	["This group stands in the river.", "group_river"],
	["Point %d of this route lies in the lake \"%s\". Only helicopters get there.", "route_lake"],
	["Point %d of this route lies in the river. Only helicopters get there.", "route_river"],
	["Point %d lies outside the map, which ends %d m from the middle.", "point_outside"],
	["Point %d lies outside the map, which ends %d m from the middle, and what is built stays %d m away from the edge.", "point_edge"],
	["It lies outside the map, which ends %d m from the middle.", "it_outside"],
	["It lies outside the map, which ends %d m from the middle, and what is built stays %d m away from the edge.", "it_edge"],
	# Shapes
	["The outline crosses itself.", "crosses_itself"],
	["This is too small to be anything.", "too_small"],
	["It is only %s m long, and needs %d.", "too_short"],
	["It is %d m long, at most %d.", "too_long"],
	["It is %d m long. On a map of this size it can be %d.", "too_long_here"],
	["Ramp %d isn't on the edge of the plateau.", "ramp_off"],
	# Towns
	["This town is too close to the edge of the map. Its middle has to be %d m away from it.", "town_edge"],
	["Only one town can be within 40 m of the middle of the map.", "towns_middle"],
	["\"%s\" and \"%s\" are %d m apart. They need at least *", "towns_near"],
	["\"%s\" is %d m away. A town needs at least %d m to the next one.", "town_near"],
	["The river \"%s\" runs through the town \"%s\", or too close to it.", "river_town"],
	["The town \"%s\" and the plateau \"%s\" are in the same place. Towns lie on low ground.", "town_on_hill"],
	["The town \"%s\" is too close to the plateau \"%s\".", "town_hill"],
	["This town is too close to the river.", "town_river"],
	["This town is too close to the plateau \"%s\". Towns lie on low ground.", "this_town_hill"],
	# Rivers, lakes and fords
	["This river crosses itself.", "river_itself"],
	["This river begins in the middle of the land. Let it begin past the edge of the map.", "river_begins"],
	["This river ends in the middle of the land. Let it end past the edge of the map or in another river.", "river_ends"],
	["\"%s\" and \"%s\" cross. One river can only end in another.", "rivers_cross"],
	["Lakes and marshes cover more than half of the map. Use fewer, or make them smaller.", "much_water"],
	["A road runs into this lake, and no bridge leads over it.*", "road_lake"],
	["A road runs into this marsh, and no bridge leads over it.*", "road_marsh"],
	["There is no river here, so there won't be a ford. Move it onto the water.", "ford_dry"],
	["A bridge stands in this ford. Leave some room between them, or the way down to the water ends at the bridge.", "ford_bridge"],
	["This ford and \"%s\" are the same stretch of the river. One of them is enough.", "ford_twice"],
	# High ground
	["This plateau has no ramp, so nobody can get up.", "no_ramp"],
	["The edge of \"%s\" is too close to the edge of \"%s\" below it. It needs %d m, or the game cuts it back.", "levels_near"],
	["\"%s\" and \"%s\" touch each other.", "hills_touch"],
	["\"%s\" and \"%s\" lie on each other. Make one of them, or give the upper one the level 2.", "hills_lie"],
	["A plateau of level %d has to lie on one of level %d, with its whole outline.", "level_alone"],
	["A ramp to level %d is at most %d m wide.", "wide_ramp"],
	["There is no hill here. A hollow only takes away from hills, because the plain is the lowest ground there is.", "hollow_flat"],
	["Its sides would be too steep to walk up, so it gets lower or loses its round shape. With this width, %d m of height is good.", "hill_steep"],
	["Only %d of %d m are left of this hill, because *", "hill_left"],
	["This hill lies on the plateau \"%s\". The cliff still stands in the way there, so leave some room between them.", "hill_cliff"],
	["The river \"%s\" runs over the edge of the plateau \"%s\". The cliff would stand in its way.", "over_cliff"],
	["The road \"%s\" runs over the edge of the plateau \"%s\". The cliff would stand in its way.", "over_cliff"],
	["The river \"%s\" is too close to the plateau \"%s\". It needs %d m.", "near_cliff"],
	["The road \"%s\" is too close to the plateau \"%s\". It needs %d m.", "near_cliff"],
	["The river \"%s\" lies on the plateau \"%s\".", "river_on_hill"],
	# Where the sides begin
	["There are %d starting places. A map needs at least %d.", "few_starts"],
	["This starting place is too close to the edge of the map. It needs %d m.", "start_edge"],
	["The starting place \"%s\" is in the river \"%s\". It needs %d m.", "start_in_river"],
	["The starting place \"%s\" is too close to the river \"%s\". It needs %d m.", "near_cliff"],
	["The starting place \"%s\" is too close to the plateau \"%s\". It needs %d m.", "near_cliff"],
	["The starting place \"%s\" is on the plateau \"%s\". It has to be on low ground.", "start_on_hill"],
	["\"%s\" and \"%s\" are only %d m apart, so the fight begins at once.", "starts_near"],
	# Roads
	["One end of this road leads nowhere.", "road_end"],
	["No road leads from the town \"%s\" to the others.", "town_cut"],
	["No road leads from the starting place \"%s\" to the others.", "town_cut"],
	["This road crosses the river \"%s\" %d times.", "road_often"],
	["This road crosses the river \"%s\" twice in a short distance.", "road_twice"],
	["This bridge is too close to the edge of the map.", "bridge_edge"],
	["This road crosses the river \"%s\" where it meets another. Keep %d m away from there.", "road_fork"],
	# The map as a whole
	["All walls, fences and hedges together are %d m long, at most %d.", "much_wall"],
	["There are %d clearings, at most %d.", "much_clearing"],
	["There are %d bridges and causeways, at most %d.", "much_bridge"],
	["%d buildings have a yard, at most %d can.", "much_yard"],
	["All lines and outlines together have %d points, at most %d.", "much_points"],
	["There is so much in one place that it can't be checked. Spread it out, or use fewer lines and points.", "much_there"],
	["The fields are too large together for the corners they have. Use fewer, make them smaller, or draw them with fewer corners.", "much_field"],
	["The hills and what has to stay flat beside them are too much together, so %d of the hills are left out. Use fewer, or make them smaller.", "much_hill"],
	["This map looks different from when the scenario was made*", "map_changed"],
	# A lake or marsh beside something else
	["This lake is in the town \"%s\". It needs %d m of room.", "lake_in"],
	["This lake is too close to the town \"%s\". It needs %d m of room.", "lake_near"],
	["This lake is in the starting place \"%s\". It needs %d m of room.", "lake_in"],
	["This lake is too close to the starting place \"%s\". It needs %d m of room.", "lake_near"],
	["This lake is in the plateau \"%s\". It needs %d m of room.", "lake_in"],
	["This lake is too close to the plateau \"%s\". It needs %d m of room.", "lake_near"],
	["This marsh is in the town \"%s\". It needs %d m of room.", "marsh_in"],
	["This marsh is too close to the town \"%s\". It needs %d m of room.", "marsh_near"],
	["This marsh is in the starting place \"%s\". It needs %d m of room.", "marsh_in"],
	["This marsh is too close to the starting place \"%s\". It needs %d m of room.", "marsh_near"],
	["This marsh is in the plateau \"%s\". It needs %d m of room.", "marsh_in"],
	["This marsh is too close to the plateau \"%s\". It needs %d m of room.", "marsh_near"],
	["There are %d %s, at most %d.", "too_many"],
]
## What the checker calls something, where the editor has another word for it.
const KINDS := {"seat": "role", "event": "trigger", "place": "area", "group or side": "group or side", "goal that counts": "goal"}

var _patterns := []
var _land := []


## [key, {"a": ..., "b": ..., "c": ...}] for a sentence of the checker, or [] if there is nothing better to say.
func on(text: String) -> Array:
	if _patterns.is_empty():
		for one in SAID:
			_patterns.append([RegEx.create_from_string(pattern(one[0])), one[1]])
	var said := _find(_patterns, text)
	if not said.is_empty():
		var values: Dictionary = said[1]
		for name in ["nothing_chosen", "gone"]:
			if said[0] == name:
				values.a = KINDS.get(values.a, values.a)
	return said


## The same for a sentence about the land. The names in it are those in the file.
func on_land(text: String) -> Array:
	if _land.is_empty():
		for one in LAND:
			_land.append([RegEx.create_from_string(pattern(one[0])), one[1]])
	return _find(_land, text)


static func _find(patterns: Array, text: String) -> Array:
	for one in patterns:
		var found: RegExMatch = one[0].search(text)
		if found == null:
			continue
		var values := {}
		for i in range(1, found.get_group_count() + 1):
			values["abc"[i - 1]] = found.get_string(i)
		return [one[1], values]
	return []


static func pattern(said: String) -> String:
	var out := ""
	for letter in said.trim_suffix("*"):
		out += "\\" + letter if letter in ".\\+*?()[]{}^$|" else letter
	return "^" + out.replace("%s", "(.*?)").replace("%d", "(\\d+)") + ("" if said.ends_with("*") else "$")
