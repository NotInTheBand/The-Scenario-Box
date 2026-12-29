extends Node
## The editor of The Scenario Box as a program of its own (docs/world-editor.md). It runs the same window as the game does,
## out of `scenario_box/`, and answers it in the game's place. It never starts another program and never goes online.

const REST := 0.3                    # seconds without another change before the land is built again

var editor: Node
var walk: Node
var stand_in: Node
var land: RefCounted                 # view/land.gd
var home := preload("res://home.gd").new()
var own := ""                        # our own folder, for what isn't in the game's
var box := "res://scenario_box"
var options := {}

var _scripts := {}
var _tries: RefCounted
var _words := {}
var _land_changed := false
var _people_changed := false
var _rest := 0.0


func _ready() -> void:
	set_process(false)
	get_window().min_size = Vector2i(1024, 600)
	for part in OS.get_cmdline_user_args():
		var both := part.split("=", true, 1)            # a folder can have another "=" in its name
		options[both[0].trim_prefix("--")] = both[1] if both.size() > 1 else ""
	if options.has("box"):
		box = options.box
	own = options.get("own", OS.get_user_data_dir())
	# With --home the game's folder is a made-up one, or missing. The tries use it.
	home.look(own, OS.get_name(), Callable() if not options.has("home") else func(n: String) -> String: return options.home if n in ["HOME", "APPDATA"] else "", options.get("data", ""))
	if not start():
		OS.alert("A part of the World Editor is missing or broken. Download it again.", "World Editor")
		return get_tree().quit(1)
	editor.closed.connect(get_tree().quit)
	editor.open()
	if options.has("check"):
		_tries = preload("res://self_check.gd").new()
		_tries.run(self, options.check)
		return
	if options.has("pack"):
		await _open_wanted(options.pack, options.get("scenario", ""))
	else:
		_offer_to_bring()
	if options.has("try") and ResourceLoader.exists("res://tries.gd"):
		_tries = load("res://tries.gd").new()
		_tries.run(self, options.try)


func start() -> bool:
	var words: Variant = _json(box.path_join("text/en.json"))
	var ours: Variant = _json("res://words.json")
	var list: Variant = _json(box.path_join("format/words.json"))
	if not (words is Dictionary and ours is Dictionary and list is Dictionary) or _part("screens/look.gd") == null:
		return false
	_words = words.merged(ours, true)
	_words["map.saved.done"] = _say("saved.with_game" if home.game != "" else "saved.no_game")
	_words["map.start.about"] = _say("start.about") + "\n" + _where()
	var look: RefCounted = _part("screens/look.gd").new()
	look.words = _words
	look.art_home = box.path_join("art")
	editor = _part("screens/editor/editor.gd").new()
	add_child(editor)
	editor.home = box
	# Our own first, then the campaign, then all other Demo Missions.
	var packs := Array(DirAccess.get_directories_at(box.path_join("examples"))).filter(func(n: String) -> bool: return n != "last_truck" and FileAccess.file_exists(box.path_join("examples/%s/pack.json" % n)))
	editor.examples = ["res://example", box.path_join("examples/last_truck")] + packs.map(func(n: String) -> String: return box.path_join("examples").path_join(n))
	var folder: String = home.folder
	editor.folders = {"mine": folder.path_join("mine"), "pieces": folder.path_join("pieces"), "assistant": folder.path_join("assistant"), "kept": own.path_join("scenario_box/autosave")}
	if not editor.setup(_part, look, list) or not editor.load_all():
		return false
	stand_in = preload("res://stand_in.gd").new()
	stand_in.map_data = editor.map_data()
	stand_in.atlas = _part("format/atlas.gd").new()
	stand_in.atlas.setup(editor.map_data(), folder.path_join("maps"))
	editor.makes_land = true
	editor.photos = _part("format/photos.gd").new()
	editor.photos.atlas = stand_in.atlas
	stand_in.own_land = _part("edit/own_land.gd").new()
	stand_in.own_land.map_data = editor.map_data()
	stand_in.own_land.checker = _part("format/map_check.gd").new()
	stand_in.own_land.checker.setup(editor.map_data())
	stand_in.say = _say
	add_child(stand_in)
	var field: Node = preload("res://view/field.gd").new()
	add_child(field)
	walk = _part("game/walk.gd").new()
	add_child(walk)
	if not walk.setup(_part, field, editor.map_data(), func(_sides: Dictionary) -> Dictionary: return {}, field):
		return false
	stand_in.walk = walk
	land = walk.land
	land.look_at_map = _look_at_map
	land.things = func() -> Array: return editor.window.desk.things().filter(func(t: Array) -> bool: return t[1] in ["groups", "places"])
	land.name_of = func(id: String) -> String: return editor.window.desk.title_of(id)
	land.side_colour = func(side: Variant) -> Color: return editor.window.symbols.side_colour(side)
	land.units_of = _units_of
	editor.said.connect(_said)
	stand_in.told.connect(editor.hear)
	walk.told.connect(_walk_told)
	return true


# The same scripts as in the game, compiled from text like there. Two of them need the game, so we have our own.
func _part(path: String) -> GDScript:
	match path:
		"game/land.gd":
			return preload("res://view/land.gd")
		"game/war.gd":
			return preload("res://view/war.gd")
	if not _scripts.has(path):
		var made := GDScript.new()
		made.source_code = FileAccess.get_file_as_string(box.path_join(path))
		_scripts[path] = made if made.source_code != "" and made.reload() == OK else null
	return _scripts[path]


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


func _say(key: String, values := {}) -> String:
	return str(_words.get(key, key)).format(values)


# --- Where things are kept

func _where() -> String:
	if home.game == "":
		return _say("start.no_game")
	var atlas: RefCounted = _part("format/atlas.gd").new()
	atlas.home = home.folder.path_join("maps")
	var there: String = atlas.made_by().get("box", "")
	var here := str(_json(box.path_join("mod.json")).get("version", ""))
	return _say("start.game") if there in ["", here] else _say("start.other_version", {"there": there, "here": here})


# Missions from before Defilade was on this PC. The game only shows what is in its own folder.
func _offer_to_bring() -> void:
	var left: Array = home.left_behind(own)
	if left.is_empty():
		return
	editor.window.ask_people(_say("bring.title"), _say("bring.text", {"count": left.size()}), [
		[_say("bring.yes"), func() -> void:
			var lost: Array = home.bring(own, left)
			editor.window.show_start()
			if not lost.is_empty():
				editor.window.toast(_say("bring.lost", {"what": ", ".join(lost)}), 10.0)],
		[_say("bring.no"), Callable()]])


# Our mod manager starts us with a scenario. One of the maker's own opens as it is, any other as a copy.
func _open_wanted(pack: String, scenario: String) -> void:
	# The map is made as large as its place, which it only has once the window was drawn.
	for i in 3:
		await get_tree().process_frame
	var mine: String = home.own_pack(pack)
	editor.open_file(mine if mine != "" else pack.replace("\\", "/").simplify_path(), scenario, mine == "")


func _how_to_play() -> void:
	var w: CanvasLayer = editor.window
	var saved: bool = w.is_saved()
	var text := _say("play.first_save") if not saved else ""
	text += _say("play.with_game" if home.game != "" else "play.no_game", {"name": w.files.words(w.desk.edits.scenario.get("title", ""))})
	var answers := [[w._say("close"), Callable()]]
	if not saved:
		answers.push_front([w._say("top.save"), w.save])
	w.ask_people(_say("play.title"), text, answers)


# --- The 3D view

func _said(message: Dictionary) -> void:
	if message.m == "play":
		return _how_to_play()
	if message.m == "walk":
		var edits: RefCounted = editor.edits()
		walk.use(edits, editor.stage())
		if not edits.changed.is_connected(_changed):
			edits.changed.connect(_changed)
	stand_in.hear(message)


var _has_told_guess := false      # once is enough


func _walk_told(message: Dictionary) -> void:
	set_process(walk.is_open())
	editor.hear(message)
	if message.m == "walking" and not _has_told_guess and not _guesses(stand_in.survey_of(editor.edits().scenario.map)).is_empty():
		_has_told_guess = true
		editor.hear({"m": "problem", "text": _say("walk.guessed")})


func _changed(ids: Array) -> void:
	for id: String in ids:
		if id.begins_with("country.") or id.begins_with("map"):
			_land_changed = true
		elif not id.get_slice(".", 0) in land.LAYERS:
			_people_changed = true
	_rest = REST


func _process(seconds: float) -> void:
	if not walk.is_open():
		return set_process(false)
	land.show_names(editor.window.desk.work == "map" and not editor.window.flat)
	land.part_names(get_viewport().get_camera_3d())
	_rest -= seconds
	if _rest > 0.0:
		return
	if _land_changed:
		land.build_land()
		walk._eye.half = land.scenery.half           # the map may have another size now
	if _land_changed or _people_changed:
		land.show_people()
	_land_changed = false
	_people_changed = false


func _look_at_map() -> Dictionary:
	var survey: Dictionary = stand_in.survey_of(editor.edits().scenario.map)
	return {"survey": survey, "guesses": _guesses(survey),
		"relief": editor.map_data().relief_of(editor.edits().scenario.map, survey), "fords": editor.map_data().fords_of(editor.edits().scenario.map, survey)}


# Pale houses for towns that only the game can fill: rows along the streets that a town could have.
func _guesses(survey: Dictionary) -> Array:
	var out := []
	var towns: Dictionary = stand_in.unseen_towns(survey)
	var map_data: RefCounted = editor.map_data()
	var ways := []
	for layer in ["roads", "rivers"]:
		for one in survey.country[layer].values():
			ways.append([map_data.points_of("country." + layer, one), 8.0 if layer == "roads" else map_data.width_of("country.rivers", one) * 0.5 + 6.0])
	for one in survey.country.get("lakes", {}).values():
		var line: PackedVector2Array = map_data.points_of("country.lakes", one)
		ways.append([line if line.size() > 1 else PackedVector2Array([line[0], line[0] + Vector2(1, 0)]), map_data.width_of("country.lakes", one) * 0.5 + 6.0])
	for n in towns:
		var at: Vector2 = map_data.point(towns[n].at)
		var radius: float = minf(map_data.width_of("country.towns", towns[n]) * 0.5, 250.0)
		var dice := RandomNumberGenerator.new()
		dice.seed = hash(n)
		for x in range(-int(radius / 16.0), int(radius / 16.0) + 1):
			for z in range(-int(radius / 24.0), int(radius / 24.0) + 1):
				var p := at + Vector2(x * 16.0, z * 24.0)
				var size := [dice.randi_range(8, 12), dice.randi_range(7, 10)]
				var floors := dice.randi_range(1, 2)
				if p.distance_to(at) < radius - 5.0 and dice.randf() < 0.8 and ways.all(func(w: Array) -> bool: return map_data.distance_to_line(w[0], p) > w[1] + 5.0):
					out.append({"at": [p.x, p.y], "size": size, "floors": floors, "facing": 0, "kind": "house"})
	return out


# How many men and vehicles a group has. The map's picture of it only knows the first kind.
func _units_of(id: String) -> Dictionary:
	var mission: RefCounted = editor.window.mission
	var entry: Variant = mission.entry(id)
	var out := {"men": 0, "vehicles": 0}
	for unit in entry.units.slice(0, 40) if entry is Dictionary and entry.get("units") is Array else []:
		if mission.is_vehicle(unit):
			out.vehicles += 1
		else:
			out.men += mission.men_in(unit)
	return {"men": mini(out.men, 120), "vehicles": out.vehicles}
