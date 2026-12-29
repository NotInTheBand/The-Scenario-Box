extends RefCounted
## Before a skirmish alone against the AI: where the battle is going to run, and the player's choice about it. In this window
## Gods Eye View works. In a second program, as DefiladeSE can have it since 1.3.0, big battles look smoother, but nothing of
## ours reaches them. docs/gods-eye.md, "Alone, in the window or in a second program".
## The choice is one that DefiladeSE keeps for each mod, so its F9 menu shows the same.

const CHOICE := ["get_battle_process_mode", "set_battle_process_mode", "get_mod_battle_process_override", "set_mod_battle_process_override", "get_mods_needing_one_process", "get_game_split_default"]
const MOST_NAMES := 3

var normal: RefCounted               # game/normal.gd
var settings: RefCounted             # settings.gd, or null
var _api


func setup(normal_: RefCounted, api, settings_: RefCounted) -> void:
	normal = normal_
	_api = api
	settings = settings_


## Whether DefiladeSE lets the player choose at all: from 1.3.0 on, and only where the game itself has a second program.
func can_choose() -> bool:
	var se = _api.get_se() if _api != null else null
	return se != null and CHOICE.all(func(f: String) -> bool: return se.has_method(f)) and se.get_game_split_default()


## For the page on which a skirmish is started: {"state", "names", "can"}. {} on every other page.
## "window": it works. "held": it works, although the player chose the second program, because other mods (`names`) keep the
## battle here. "second": it doesn't, and "second_old" the same with an older DefiladeSE. "three": too many sides. "changed": the game is too new for us.
func look(works: bool) -> Dictionary:
	var page: Dictionary = normal.page()
	if page.is_empty():
		return {}
	if not works:
		return {"state": "changed", "names": "", "can": false}
	if page.sides > 2:
		return {"state": "three", "names": "", "can": false}
	var can: bool = can_choose() and not page.always_here
	if page.second and not page.always_here:
		return {"state": "second" if can else "second_old", "names": "", "can": can}
	if can and _api.get_se().get_mod_battle_process_override(_api.mod_id) == "works" and _api.get_se().get_battle_process_mode() == "auto":
		var names := _others()
		if not names.is_empty():
			return {"state": "held", "names": ", ".join(names.slice(0, MOST_NAMES)) + (" (+%d)" % (names.size() - MOST_NAMES) if names.size() > MOST_NAMES else ""), "can": true}
	return {"state": "window", "names": "", "can": can}


## What keeps the battle of a scenario in this window: "" for nothing, or the reason, for our notes. The player's choice in
## DefiladeSE counts, and so does another mod that hasn't said that it copes with a second program. The one for the Box itself is
## about Gods Eye View in a skirmish, so it doesn't count here.
func keeps_here() -> String:
	if not can_choose():
		return "This DefiladeSE or this game has no second program to choose."
	var mode: String = _api.get_se().get_battle_process_mode()
	if mode == "two":
		return ""
	if mode == "one":
		return "The player chose one program in DefiladeSE."
	if settings == null or not settings.value("two_programs"):
		return "One program is what everybody gets who hasn't chosen two."
	var names := _others(true)
	return "" if names.is_empty() else "These mods keep it in one program: " + ", ".join(names)


## The player's choice for all skirmishes alone from now on: with Gods Eye View, or in the second program.
func choose(view: bool) -> void:
	if not can_choose():
		return
	var se = _api.get_se()
	var mode: String = se.get_battle_process_mode()
	if view:
		se.set_mod_battle_process_override(_api.mod_id, "one")
		# "Always two" goes over what the mods say. It comes back with the other choice.
		if mode == "two":
			if settings != null:
				settings.put("eye_solo_two", true)
			se.set_battle_process_mode("auto")
		return
	se.set_mod_battle_process_override(_api.mod_id, "works")
	for id in se.get_mods_needing_one_process():
		if _is_only_a_pack(str(id)):
			se.set_mod_battle_process_override(str(id), "works")
	if settings != null and settings.value("eye_solo_two"):
		settings.put("eye_solo_two", false)
		se.set_battle_process_mode("two")
	elif mode == "one":
		se.set_battle_process_mode("auto")


# Who else keeps the battle in this window, by the names that players know.
func _others(but_packs := false) -> Array:
	var se = _api.get_se()
	return se.get_mods_needing_one_process().filter(func(id) -> bool: return str(id) != _api.mod_id and not (but_packs and _is_only_a_pack(str(id)))).map(func(id) -> String:
		var about = _mod(str(id)).get("manifest")
		var name_ = about.get("name") if about is Dictionary else null
		return (name_ if name_ is String and name_ != "" else str(id)).left(40))


func _mod(id: String) -> Dictionary:
	var all = _api.get_se().get("mods")
	var it = all.get(id) if all is Dictionary else null
	return it if it is Dictionary else {}


# Scenarios without a script or a file for the game can't mind where a battle runs, but nobody has said so for them.
func _is_only_a_pack(id: String) -> bool:
	var it := _mod(id)
	var about = it.get("manifest")
	if not about is Dictionary or not it.get("dir") is String or not FileAccess.file_exists(it.dir.path_join("pack.json")):
		return false
	var entry = about.get("entry", "main.gd")
	return entry is String and not FileAccess.file_exists(it.dir.path_join(entry)) and ["packs", "patches"].all(func(k: String) -> bool: return not about.has(k) or about[k] is Array and about[k].is_empty())
