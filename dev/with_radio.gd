extends Node
## Lets a try hear the Box through the real mod Defilade - Radio, without the game: a clone of its repository is enough. It opens only
## Radio's interface for other mods, behind a stand-in for the few things of DefiladeSE that both sides use.
##
##   var made = load(".../dev/with_radio.gd").new(); add_child(made)
##   var heard = made.start(<folder defilade_radio>, <path in the Box -> script>)      # as screens/heard.gd, or null
##
## `take_away` and `bring_back` are what a player does who switches Radio off and on.

var door: Node
var heard: RefCounted
var said := []                       # what either side wrote into the log
var _folder := ""
var _of_radio: OurApi
var _se: OurExtender


class OurExtender extends Node:
	var mods := {}
	var hears := []                  # [event, callable]


class OurApi extends RefCounted:
	var _se: OurExtender
	var _said: Array
	var mod_id := ""
	var mod_dir := ""
	var manifest := {"version": "0.1.0"}

	func get_se() -> Node: return _se
	func on(what: String, callback: Callable) -> void: _se.hears.append([what, callback])
	func emit(what: String, with: Variant = null) -> void:
		for one in _se.hears.duplicate():
			if one[0] == what and one[1].is_valid():
				one[1].call(with)
	func load_script(file: String) -> GDScript:
		var made := GDScript.new()
		made.source_code = FileAccess.get_file_as_string(mod_dir.path_join(file))
		return made if made.reload() == OK else null
	func is_in_match() -> bool: return false
	func notify(text: String, _kind := "info", _seconds := 3.0) -> void: _said.append(text)
	func log_info(text: String) -> void: _said.append(text)
	func log_warn(text: String) -> void: _said.append(text)
	func log_error(text: String) -> void: _said.append(text)


func start(folder: String, load_part: Callable) -> RefCounted:
	_folder = folder
	_se = OurExtender.new()
	add_child(_se)
	_of_radio = _api("defilade_radio", folder)
	bring_back()
	if door.broken != "":
		push_error("Radio can't be used, look at its file " + door.broken)
		return null
	heard = load_part.call("screens/heard.gd").new()
	heard.load_part = load_part
	heard.by_radio = true
	heard.radio = load_part.call("game/radio.gd").new()
	heard.radio.setup(_api("scenario_box", ""))
	return heard


func bring_back() -> void:
	door = _of_radio.load_script("api/door.gd").new()
	add_child(door)
	door.without_screen_too = true
	door.setup(_of_radio, "user://missions_by_radio.json")
	if door.broken == "":
		door.desk.rule = "always"        # nobody is asked in a try
		door.open()


func take_away() -> void:
	door.let_go()
	door.queue_free()


func _api(id: String, folder: String) -> OurApi:
	var made := OurApi.new()
	made._se = _se
	made._said = said
	made.mod_id = id
	made.mod_dir = folder
	var instance := Node.new()
	add_child(instance)
	_se.mods[id] = {"instance": instance, "api": made, "manifest": made.manifest, "status": "loaded"}
	return made
