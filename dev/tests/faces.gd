extends SceneTree
# Tests of the faces that come with the mod: the makers' list (scenario_box/art/faces.json), the people of the Demo Missions,
# and the switch that brings back the drawn figures. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/faces.gd

const HOME := "res://scenario_box"
const MOST := 45 * 1024             # bytes of one, as dev/art/finish.py has it

var bad := 0


func _initialize() -> void:
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "/text/en.json"))
	var files: RefCounted = load(HOME + "/screens/editor/files.gd").new()
	files.load_part = func(path: String) -> GDScript: return load(HOME.path_join(path))
	files.home = HOME
	var faces: Array = files.faces()
	var there := {}
	for f in faces:
		var bytes := FileAccess.get_file_as_bytes(HOME.path_join(f.file))
		var picture: Texture2D = files.face_picture(f.file)
		check(picture != null and picture.get_size() == Vector2(300, 360) and bytes.size() <= MOST, "%s is a face of the usual size" % f.file)
		check(picture != null and picture.get_image().detect_alpha() != Image.ALPHA_NONE, "%s has no background" % f.file)
		check(words.has("map.face." + f.name) and words.has("map.face.also." + f.name) and words.has("map.face.of." + f.of), "%s has its words" % f.name)
		check(not there.has(f.file) and not f.name in there.values(), "%s stands there once" % f.name)
		there[f.file] = f.name
	var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HOME + "/art/faces.json")) if FileAccess.file_exists(HOME + "/art/faces.json") else {"faces": []}
	check(listed.faces.size() == faces.size(), "every face of the list is there")
	# Whoever speaks in a Demo Mission can be found in the makers' list, and the switch gives back the figure.
	var look: RefCounted = load(HOME + "/screens/look.gd").new()
	look.art_home = HOME + "/art"
	var media: RefCounted = load(HOME + "/format/media.gd").new()
	var known := faces.map(func(f: Dictionary) -> String: return f.file.get_file())
	for pack in DirAccess.get_directories_at(HOME + "/examples"):
		var reader: RefCounted = load(HOME + "/format/reader.gd").new()
		reader.words_list = reader.read_words(HOME + "/format/words.json")
		check(reader.open(HOME.path_join("examples").path_join(pack)), "%s can be read" % pack)
		var used := {}
		for n in [""] + reader.scenarios.keys():
			var people: Variant = (reader.scenarios[n] if n != "" else reader.pack).get("people", {})
			for who in people:
				var file: Variant = people[who].get("picture")
				if not file is String:
					continue
				used[file] = true
				look.art = true
				check(look.face(media, reader, file) != null and file.get_file() in known, "%s in %s has a face from the list" % [who, pack])
				look.art = false
				check(look.face(media, reader, file) == null, "and without drawn pictures the figure of before")
		# A painted face beside a drawn one looks unfinished, so a mission has all of its faces or none.
		for n in reader.scenarios:
			var people: Dictionary = reader.pack.get("people", {}).merged(reader.scenarios[n].get("people", {}), true)
			var speak := {}
			_who_speaks(reader.scenarios[n], speak)
			var without := speak.keys().filter(func(who: String) -> bool: return people.has(who) and not people[who].has("picture"))
			check(without.is_empty() or without.size() == speak.keys().filter(func(who: String) -> bool: return people.has(who)).size(), "%s has a face for everybody or nobody, but none for %s" % [n, ", ".join(without)])
		for file in reader.files:
			check(file.get_extension() != "png" or used.has(file), "%s of %s is somebody's" % [file, pack])
	# A maker's own picture always stays.
	var own: RefCounted = load(HOME + "/format/reader.gd").new()
	own.words_list = own.read_words(HOME + "/format/words.json")
	check(own.open("res://test_scenarios/test_range") and look.face(media, own, "media/low.png") != null, "a picture out of another pack stays")
	print("%d faces, %d failed" % [faces.size(), bad])
	quit(mini(bad, 1))


func _who_speaks(value: Variant, into: Dictionary) -> void:
	if value is Dictionary and value.get("who") is String and value.has("say"):
		into[value.who] = true
	if value is Dictionary or value is Array:
		for one in value.values() if value is Dictionary else value:
			_who_speaks(one, into)


func check(good: bool, what: String) -> void:
	if not good:
		bad += 1
		print("FAILED  ", what)
