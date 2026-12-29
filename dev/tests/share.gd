extends SceneTree
# Tests of sharing: making the .zip, reading strangers' .zips, adding, updating, going back and removing. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/share.gd [-- a part of a test's name]
# Any script error counts as a failure. Godot's own complaints about damaged .zips are expected.

const HOME := "res://scenario_box/"
const PACK := "res://scenario_box/examples/cold_engine"
const HERE := "user://share_test"

class Catcher extends Logger:
	var errors := []
	func _log_error(_f, file, line, code, rationale, _e, _t, _b) -> void:
		if not file.begins_with("core/"):
			errors.append("%s:%d %s %s" % [file, line, code, rationale])

var catcher := Catcher.new()
var words := {}
var ran := 0
var bad := 0


func _initialize() -> void:
	OS.add_logger(catcher)
	words = part("format/reader.gd").read_words(HOME + "format/words.json")
	words["box_version"] = "0.1.0"
	var only := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (only.is_empty() or m.name.contains(only[0])):
			catcher.errors.clear()
			remove(HERE)
			DirAccess.make_dir_recursive_absolute(HERE)
			var before := bad
			call(m.name)
			for text in catcher.errors.slice(0, 5):
				check(false, "script error: " + text)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	remove(HERE)
	OS.remove_logger(catcher)
	print("%d checks, %d failed" % [ran, bad])
	quit(1 if bad > 0 else 0)


func part(path: String) -> GDScript:
	return load(HOME + path)


func check(good: bool, what: String) -> void:
	ran += 1
	if not good:
		bad += 1
		print("  FAIL: " + what)


func same(a, b, what: String) -> void:
	check(a == b, "%s: %s, and should be %s" % [what, str(a), str(b)])


func remove(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder):
		var dir := DirAccess.open(folder)
		dir.include_hidden = true
		for f in dir.get_files(): DirAccess.remove_absolute(folder + "/" + f)
		for d in dir.get_directories(): remove(folder + "/" + d)
		DirAccess.remove_absolute(folder)


func copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		put(to + "/" + f, FileAccess.get_file_as_bytes(from + "/" + f))
	for d in DirAccess.get_directories_at(from):
		copy(from + "/" + d, to + "/" + d)


func put(path: String, what) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(what if what is PackedByteArray else str(what).to_utf8_buffer())


func read(path: String):
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func change(path: String, what: Dictionary) -> void:
	put(path, JSON.stringify(read(path).merged(what, true)))


func shelf() -> RefCounted:
	var made = part("share/shelf.gd").new()
	made.load_part = part
	made.words_list = words
	made.home = HERE + "/box"
	return made


func packer() -> RefCounted:
	var made = part("share/packer.gd").new()
	made.load_part = part
	return made


func opened(folder: String) -> RefCounted:
	var made = part("format/reader.gd").new()
	made.words_list = words
	made.open(folder)
	return made


# A pack of a made-up maker, and its .zip. Its map isn't chosen, also once the example has one.
func made(id: String, version: String, author := "Ann", extra := {}, from := PACK) -> String:
	var folder := "%s/src/%s-%s-%s/%s" % [HERE, id, version, author, id]
	copy(from, folder)
	if from == PACK:
		change(folder + "/scenarios/cold_engine.json", {"map": {"code": "NOT-CHOSEN-YET", "game": "0.1.261"}})
	change(folder + "/mod.json", {"id": id, "name": "The " + id, "version": version, "author": author})
	change(folder + "/pack.json", {"note": version + author}.merged(extra))
	return folder


func zipped(folder: String) -> String:
	return packer().make(opened(folder), folder.get_base_dir())


# --- A .zip written by hand, for what no honest program writes. files: [[name, bytes, {what differs}]]

func raw_zip(path: String, files: Array) -> void:
	var out := PackedByteArray()
	var list := PackedByteArray()
	for f in files:
		var odd: Dictionary = f[2] if f.size() > 2 else {}
		var name: PackedByteArray = f[0].to_utf8_buffer()
		var data: PackedByteArray = f[1].to_utf8_buffer() if f[1] is String else f[1]
		var at := out.size()
		var sizes := [odd.get("crc", crc(data)), odd.get("packed", data.size()), odd.get("size", data.size())]
		var head := PackedByteArray()
		head.resize(30)
		head.encode_u32(0, 0x04034b50)
		for i in 3: head.encode_u32(14 + i * 4, sizes[i])
		head.encode_u16(8, odd.get("method", 0))
		head.encode_u16(26, name.size())
		out.append_array(head + name + data)
		var entry := PackedByteArray()
		entry.resize(46)
		entry.encode_u32(0, 0x02014b50)
		entry[5] = 3
		entry.encode_u16(8, odd.get("flags", 0))
		entry.encode_u16(10, odd.get("method", 0))
		for i in 3: entry.encode_u32(16 + i * 4, sizes[i])
		entry.encode_u16(28, name.size())
		entry.encode_u32(38, odd.get("mode", 0x81a4) << 16)
		entry.encode_u32(42, odd.get("at", at))
		list.append_array(entry + name)
	var end := PackedByteArray()
	end.resize(22)
	end.encode_u32(0, 0x06054b50)
	end.encode_u16(8, files.size())
	end.encode_u16(10, files.size())
	end.encode_u32(12, list.size())
	end.encode_u32(16, out.size())
	put(path, out + list + end)


func crc(data: PackedByteArray) -> int:
	var c := 0xffffffff
	for b in data:
		c ^= b
		for i in 8:
			c = (c >> 1) ^ (0xedb88320 if c & 1 else 0)
	return c ^ 0xffffffff


func plain_pack(id := "camp", under := "camp/") -> Array:
	var out := []
	for f in ["mod.json", "pack.json", "scenarios/cold_engine.json", "text/en.json"]:
		var text := FileAccess.get_file_as_string(PACK + "/" + f)
		out.append([under + f, text.replace("\"id\": \"cold_engine\"", "\"id\": \"%s\"" % id)])
	return out


# What the shelf says about one .zip written by hand: the reason, or "" if it takes it.
func says(files: Array) -> String:
	raw_zip(HERE + "/odd.zip", files)
	var found: Dictionary = shelf().look([HERE + "/odd.zip"], [], [])
	return found.wrong[0].why if not found.wrong.is_empty() else "" if found.packs.size() == 1 else "nothing"


# --- Versions

func test_versions() -> void:
	var v := part("share/versions.gd")
	for pair in [["0.10", "0.9"], ["1.0.1", "1.0"], ["2", "1.9.9"], ["1.0", "1.0-beta"], ["v1.1", "1.0"]]:
		same(v.compare(pair[0], pair[1]), 1, "%s after %s" % pair)
		same(v.compare(pair[1], pair[0]), -1, "%s before %s" % [pair[1], pair[0]])
	for pair in [["1.0", "1.0.0"], ["x", "1.0"], ["", ""], [null, 3], ["1..2", "1.0"], ["99999999999999999999", "1"]]:
		same(v.compare(pair[0], pair[1]), 0, "nobody can tell %s and %s apart" % pair)
	for pair in [["0.1", "0.2"], ["1.0.9", "1.0.10"], ["1", "1.1"], ["1.0-beta", "1.0"], ["what", "0.1"]]:
		same(v.next(pair[0]), pair[1], "the step after " + pair[0])


# --- Making the file

func test_the_file_is_what_the_maker_has() -> void:
	var folder := made("camp", "0.3")
	put(folder + "/dry/mine.json", "{}")
	put(folder + "/.DS_Store", "x")
	put(folder + "/CREDITS.txt", "Thanks")
	var path := zipped(folder)
	same(path.get_file(), "camp-0.3.zip", "its name")
	var zip = part("share/unzip.gd").new()
	check(zip.open(path), "it can be read")
	var names: Array = zip.names.keys()
	names.sort()
	same(names, ["camp/CREDITS.txt", "camp/HOW TO INSTALL.txt", "camp/media/haven.png", "camp/media/ilva.png", "camp/media/roan.png", "camp/media/tomas.png",
		"camp/mod.json", "camp/pack.json", "camp/scenarios/cold_engine.json", "camp/text/en.json"], "what is in it")
	same(zip.bytes("camp/pack.json"), FileAccess.get_file_as_bytes(folder + "/pack.json"), "byte for byte")
	var usual := ZIPReader.new()
	check(usual.open(path) == OK and usual.read_file("camp/pack.json") == zip.bytes("camp/pack.json"), "other programs read the same")
	# In a lobby the host's own folder and a guest's download have to be the same.
	var s := shelf()
	var to: String = s.add(s.look([path], [], []).packs[0])
	var parcels := part("send/parcel.gd")
	same(parcels.list_of(opened(to), "cold_engine").print, parcels.list_of(opened(folder), "cold_engine").print, "one fingerprint for maker and player")


func test_a_file_that_is_not_allowed_is_not_packed() -> void:
	var folder := made("camp", "0.3")
	put(folder + "/main.gd", "extends Node")
	var p := packer()
	same(p.make(opened(folder), HERE), "", "no file")
	same(p.why, "files", "the reason")


func test_the_text_for_the_page() -> void:
	var folder := made("camp", "0.3", "Ann", {"changes": {"0.2": "A [b]bridge[/b].", "0.3": "More trucks.", "x": 3}, "pages": {"winter": 57}})
	change(folder + "/mod.json", {"depends": ["scenario_box", "winter", "ro]ads"]})
	var page: Dictionary = packer().page(opened(folder))
	check(page.description.contains("defilade/mods/57]winter[/url]") and page.description.contains("[*]ro)ads\n"), "the mods it needs, with a page where there is one")
	same(page.changes, "0.3\nMore trucks.\n\n0.2\nA (b)bridge(/b).", "what is new, the newest first, and nobody's own commands")
	check(page.summary != "" and page.summary.length() <= 250, "a short description")
	var at: int = page.description.find("Defilade Mod Management")
	check(at > 0 and at < page.description.find("Add a scenario") and at < page.description.find("[b]camp[/b]"), "the mod manager comes first, then the game, then by hand")
	for need in ["mods/208", "drop the .zip", "Add a scenario", "\"camp\" into Defilade's folder \"mods\""]:
		check(packer().how_to(opened(folder), "camp").contains(need), "the text in the .zip has every way: " + need)


func test_what_a_pack_of_several_is_about() -> void:
	var folder := made("camp", "0.3", "Ann")
	var one: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/cold_engine.json"))
	FileAccess.open(folder + "/scenarios/second.json", FileAccess.WRITE).store_string(JSON.stringify(one))
	change(folder + "/pack.json", {"scenarios": ["cold_engine", "second"]})
	change(folder + "/mod.json", {"description": "A scenario for The Scenario Box."})
	var plain: Dictionary = packer().page(opened(folder))
	change(folder + "/mod.json", {"description": "Two nights [at] the river."})
	var said: Dictionary = packer().page(opened(folder))
	same(said.summary, "Two nights (at) the river.", "what the maker said about all of it")
	check(said.description.begins_with("[b]") and said.description.contains("\n\nTwo nights (at) the river.\n\n") and plain.summary != said.summary, "and at the top of the page")
	# The maker's own words, wherever they stand already.
	var other: Dictionary = one.duplicate(true)
	other["about"] = "The second night."
	FileAccess.open(folder + "/scenarios/second.json", FileAccess.WRITE).store_string(JSON.stringify(other))
	var first: String = opened(folder).words(opened(folder).scenarios.cold_engine.about).strip_edges()
	check(first != "", "the example says what it is about")
	same(packer().about_all(opened(folder)), first, "without a campaign the first mission speaks for all")
	DirAccess.make_dir_absolute(folder + "/campaigns")
	var campaign := {"format": 1, "title": "Camp", "start": "b", "missions": {"b": {"scenario": "second", "next": []}, "a": {"scenario": "cold_engine", "next": []}}}
	FileAccess.open(folder + "/campaigns/camp.json", FileAccess.WRITE).store_string(JSON.stringify(campaign))
	change(folder + "/pack.json", {"campaigns": ["camp"]})
	same(packer().about_all(opened(folder)), "The second night.", "with one, the mission it begins with")
	change(folder + "/mod.json", {"description": "The second night."})
	same(packer().page(opened(folder)).description.count("The second night."), 1, "which the page doesn't say twice")
	for odd in [{"start": 4}, {"start": "none"}, {"missions": []}, {"missions": {"b": 1}}, {"about": 3}]:
		FileAccess.open(folder + "/campaigns/camp.json", FileAccess.WRITE).store_string(JSON.stringify(campaign.merged(odd, true)))
		packer().about_all(opened(folder))
	campaign["about"] = "Two nights by the river."
	FileAccess.open(folder + "/campaigns/camp.json", FileAccess.WRITE).store_string(JSON.stringify(campaign))
	same(packer().about_all(opened(folder)), "Two nights by the river.", "or the campaign's own words")


func test_what_the_maker_hears_before() -> void:
	var folder := made("camp", "0.3", "")
	change(folder + "/mod.json", {"depends": ["scenario_box", "winter"]})
	var about: Dictionary = packer().look(opened(folder))
	same([about.stops, about.all], [1, 1], "it has no map yet")
	same(about.hints, ["author", "needs_pages", "media"], "the hints")
	var before: String = packer().print_of(opened(folder))
	change(folder + "/mod.json", {"version": "0.4"})
	change(folder + "/pack.json", {"changes": {"0.4": "x"}, "needs_box": "0.1"})
	same(packer().print_of(opened(folder)), before, "another number alone is no change")
	change(folder + "/scenarios/cold_engine.json", {"minutes": 3})
	check(packer().print_of(opened(folder)) != before, "another scenario is")


# --- Strangers' files

func test_hostile_and_odd_zips() -> void:
	same(says(plain_pack()), "", "an honest one, only stored")
	same(says(plain_pack("camp", "")), "", "without a folder of its own")
	same(says(plain_pack("camp", "a/b/camp/")), "", "deep inside")
	same(says(plain_pack("camp", "camp\\").map(func(f): return [f[0].replace("/", "\\"), f[1]])), "", "with the \\ of some Windows programs")
	same(says(plain_pack() + [["__MACOSX/camp/._pack.json", "x"], ["camp/.DS_Store", "x"], ["camp/Thumbs.db", "x"], ["readme.txt", "x"]]), "", "with what Mac and Windows leave")
	for name in ["../evil.json", "camp/../../evil.json", "/evil.json", "C:/evil.json", "camp/text/..\\..\\evil.json", "", "//server/share/x.json"]:
		same(says(plain_pack() + [[name, "{}"]]), "names", "a path that leads out: \"%s\"" % name)
	same(says(plain_pack() + [["camp/PACK.json", "{}"]]), "names", "two files that are one on Windows")
	for name in ["main.gd", "x.pck", "x.dll", "x.tscn", "x.res", "media/x.exe", "x"]:
		same(says(plain_pack() + [["camp/" + name, "x"]]), "code", "a file that isn't data: " + name)
	for name in ["text/con.json", "text/a .json", "media/x\u202e.png", "text/.hidden.json"]:
		same(says(plain_pack() + [["camp/" + name, "{}"]]), "file_name", "a name that some computer can't have: " + name)
	same(says(plain_pack() + [["camp/media", "/etc", {"mode": 0xa1ff}]]), "links", "a link")
	same(says(plain_pack() + [["camp/text/x.json", "{}", {"flags": 1}]]), "locked", "a password")
	same(says(plain_pack() + [["camp/text/x.json", "{}", {"method": 14}]]), "method", "packed in a way we don't know")
	same(says(plain_pack() + [["camp/text/x.json", "{}", {"crc": 5}]]), "damaged", "a wrong check sum")
	same(says(plain_pack() + [["camp/text/x.json", "{}", {"packed": 99999999}]]), "damaged", "longer than the file")
	same(says(plain_pack() + [["camp/text/x.json", "{}", {"at": 99999999}]]), "damaged", "a place behind the end")
	same(says(plain_pack() + [["camp/text/x.json", "{}", {"size": 4000000000, "method": 8}]]), "file_large", "a huge file")
	same(says([["winter/mod.json", "{}"], ["winter/main.gd", "x"]]), "a_mod", "a normal mod")
	same(says([["camp.zip", "x"]]), "zip_in_zip", "a packed one inside")
	same(says([["holiday.png", "x"]]), "no_scenario", "something else")
	same(says(plain_pack("scenario_box")), "ours", "our own name")
	var box := [["scenario_box/mod.json", "{\"id\": \"scenario_box\"}"], ["scenario_box/main.gd", "x"], ["README.txt", "x"]] + plain_pack("starters", "scenario_box/starters/")
	for top in ["", "scenario_box/"]:
		raw_zip(HERE + "/odd.zip", box.map(func(f): return [f[0].trim_prefix(top), f[1]]))
		var found: Dictionary = shelf().look([HERE + "/odd.zip"], [], [])
		same([found.packs, found.wrong.map(func(w): return w.why)], [[], ["the_box"]], "the Box itself is named, and nothing inside of it is offered")
	raw_zip(HERE + "/odd.zip", box + plain_pack())
	var both: Dictionary = shelf().look([HERE + "/odd.zip"], [], [])
	same([both.packs.map(func(p): return p.id), both.wrong.map(func(w): return w.why)], [["camp"], ["the_box"]], "a scenario beside it still is")
	same(says(plain_pack("CON!", "CON!/")), "", "a name that can't be used gives way to the file's")
	same(DirAccess.get_files_at(HERE), PackedStringArray(["odd.zip"]), "nothing was written elsewhere")
	for text in ["", "PK", "x".repeat(70000)]:
		put(HERE + "/odd.zip", text)
		same(shelf().look([HERE + "/odd.zip"], [], []).wrong[0].why, "no_zip", "no .zip at all")
	same(shelf().look([HERE + "/a.rar", HERE + "/b.txt", HERE + "/gone.zip"], [], []).wrong.map(func(w): return w.why), ["other_archive", "no_zip", "unreadable"], "other files")


## A small file that says it is small but holds much more.
func test_a_bomb_stays_small() -> void:
	var much := PackedByteArray()
	much.resize(50000000)
	var packed := much.compress(FileAccess.COMPRESSION_GZIP)
	packed = packed.slice(10, packed.size() - 8)
	raw_zip(HERE + "/odd.zip", plain_pack() + [["camp/text/x.json", packed, {"method": 8, "size": 1000}]])
	same(shelf().look([HERE + "/odd.zip"], [], []).wrong[0].why, "damaged", "more than it said")


## A small .zip whose list names the same bytes many times, one with far too many packs, and one that is too much in one go.
func test_a_small_zip_takes_no_room_and_no_time() -> void:
	var zeros := PackedByteArray()
	zeros.resize(20 * 1024 * 1024)
	var gz := zeros.compress(FileAccess.COMPRESSION_GZIP)
	var sum := {"method": 8, "size": zeros.size(), "crc": gz.decode_u32(gz.size() - 8)}
	var packed := gz.slice(10, gz.size() - 8)
	var files := plain_pack()
	var at := 0
	for f in files:
		at += 30 + f[0].to_utf8_buffer().size() + f[1].to_utf8_buffer().size()
	files.append(["camp/media/a.ogg", packed, sum])
	for i in 5:
		files.append(["camp/media/b%d.ogg" % i, "", sum.merged({"at": at, "packed": packed.size()})])
	same(says(files), "damaged", "files that share their bytes")
	files = []
	for name in ["one", "two"]:
		files.append_array(plain_pack(name, name + "/"))
		for i in 8:
			files.append(["%s/media/a%d.ogg" % [name, i], packed, sum])
	raw_zip(HERE + "/odd.zip", files)
	var s := shelf()
	s.look_into([HERE + "/odd.zip"], [], [])
	same([s._looked.packs.map(func(p): return p.id), s._looked.wrong.map(func(x): return x.why)], [["one"], ["too_many"]], "320 MB in one go: the first fits, the other is for later")
	s.stop_looking()
	files = []
	for i in 4000:
		files.append(["p%d/pack.json" % i, "{}"])
	raw_zip(HERE + "/odd.zip", files)
	var from := Time.get_ticks_msec()
	s.look_into([HERE + "/odd.zip"], [], [])
	var took := Time.get_ticks_msec() - from
	check(took < 1500, "4,000 packs take %d ms" % took)
	same([s._looked.packs.size(), s._looked.wrong.back().why], [20, "too_many"], "and 20 of them are looked at")
	s.stop_looking()


## Honest .zips damaged at random: a reason or a pack, but no script error and nothing outside.
func test_damaged_zips() -> void:
	var whole := FileAccess.get_file_as_bytes(zipped(made("camp", "0.3")))
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var taken := 0
	for i in 400:
		var b := whole.duplicate()
		for k in dice.randi_range(1, 4):
			# Mostly in the list at the end, which decides everything.
			b[dice.randi_range(0 if dice.randf() < 0.3 else b.size() - 700, b.size() - 1)] = dice.randi() & 255
		put(HERE + "/odd.zip", b.slice(0, dice.randi_range(1, b.size())) if dice.randf() < 0.1 else b)
		taken += shelf().look([HERE + "/odd.zip"], [], []).packs.size()
	same(Array(DirAccess.get_directories_at(HERE)), ["box", "src"], "nothing outside")
	check(taken > 0 and taken < 400, "some were still good (%d)" % taken)


# --- On the shelf

func test_add_update_go_back_remove() -> void:
	var s := shelf()
	var first: Dictionary = s.look([zipped(made("camp", "0.9"))], [], [])
	same([first.wrong, first.packs.size(), first.packs[0].change, first.packs[0].titles], [[], 1, "new", ["Cold Engine"]], "a new one")
	var at: String = s.add(first.packs[0])
	same(at, HERE + "/box/added/camp", "where it lies")
	same(s.look([zipped(made("camp", "0.9"))], [], []).packs[0].change, "same", "the same once more")
	same(s.look([zipped(made("camp", "0.9", "Ann", {"harmless_mods": []}))], [], []).packs[0].change, "changed", "other files under the same number")
	var next: Dictionary = s.look([zipped(made("camp", "0.10", "ann", {"changes": {"0.10": "A bridge", "0.9": "Old"}}))], [], []).packs[0]
	same([next.change, next.had.version, next.news], ["newer", "0.9", [{"version": "0.10", "text": "A bridge"}]], "a newer one, and only what is new since then")
	s.add(next)
	same([s.card(at).version, s.before("camp")], ["0.10", "0.9"], "updated")
	same(s.look([zipped(made("camp", "0.9"))], [], []).packs[0].change, "older", "the old file again")
	check(s.back("camp"), "going back")
	same([s.card(at).version, s.before("camp")], ["0.9", "0.10"], "and forward again is possible")
	check(s.remove("camp"), "removing")
	same([s.ids(), s.places([])], [[], []], "nothing left on the page")
	check(s.back("camp") and s.ids() == ["camp"], "and back")
	same(s.places([])[0].added, {"before": ""}, "nothing older is left then")
	for id in ["", "..", "../..", "nobody"]:
		check(not s.remove(id) and not s.back(id), "nothing happens for \"%s\"" % id)


func test_two_makers_with_one_name() -> void:
	var s := shelf()
	s.add(s.look([zipped(made("camp", "0.9"))], [], []).packs[0])
	var other: Dictionary = s.look([zipped(made("camp", "0.1", "Bob"))], [], []).packs[0]
	same(other.change, "other", "it is told")
	same(s.add(other, true), HERE + "/box/added/camp_2", "both are kept")
	var newer: Dictionary = s.look([zipped(made("camp", "0.2", "Bob"))], [], []).packs[0]
	same([newer.change, newer.to], ["newer", "camp_2"], "an update finds the right one")


func test_with_the_mods_folder() -> void:
	var s := shelf()
	var mods := HERE + "/mods"
	copy(made("camp", "0.5"), mods + "/camp")
	var from_mods := [{"folder": mods + "/camp", "name": "Camp"}]
	var pack: Dictionary = s.look([zipped(made("camp", "0.4"))], from_mods, []).packs[0]
	same([pack.change, pack.had.place], ["older", "mods"], "older than the one in the mods folder")
	s.add(s.look([zipped(made("camp", "0.6"))], from_mods, []).packs[0])
	same(s.places(from_mods).map(func(p): return p.folder), [HERE + "/box/added/camp"], "the newer one counts")
	same(s.card(mods + "/camp").version, "0.5", "the mods folder stays as it was")
	change(mods + "/camp/mod.json", {"version": "0.7"})
	same(s.places(from_mods).map(func(p): return p.folder), [mods + "/camp"], "also when it is the other one")
	# What somebody put there without unpacking it, or one folder too deep.
	s.remove("camp")
	DirAccess.copy_absolute(zipped(made("ford", "0.1")), mods + "/ford-0.1.zip")
	put(mods + "/holiday.zip", "x")
	copy(made("hill", "0.1"), mods + "/hill-0.1/hill")
	same(s.waiting([mods, HERE + "/nowhere"]), [mods + "/ford-0.1.zip", mods + "/hill-0.1/hill"], "what waits there")
	var found: Dictionary = s.look(s.waiting([mods]), from_mods, [])
	same(found.packs.map(func(p): return p.id), ["ford", "hill"], "both can be added, also from a folder")
	for p in found.packs:
		s.add(p)
	same(s.waiting([mods]), [], "then nothing waits any more")


## Whoever unpacks by hand often leaves the .zip beside the folder. That was told at every opening of the page, for ever.
func test_nothing_waits_that_is_there_already() -> void:
	var s := shelf()
	var mods := HERE + "/mods"
	copy(made("camp", "0.5"), mods + "/camp")
	var from_mods := [{"folder": mods + "/camp", "name": "Camp"}]
	DirAccess.copy_absolute(zipped(made("camp", "0.5")), mods + "/camp-0.5.zip")
	same(s.waiting([mods], from_mods), [], "a .zip beside its own unpacked folder")
	same(s.waiting([mods]), [mods + "/camp-0.5.zip"], "without the folder it waits")
	DirAccess.copy_absolute(zipped(made("camp", "0.6")), mods + "/camp-0.6.zip")
	same(s.waiting([mods], from_mods), [mods + "/camp-0.6.zip"], "and so does a newer one")
	copy(made("hill", "0.1"), mods + "/hill-0.1/hill")
	same(s.waiting([mods], from_mods + [{"folder": mods + "/hill-0.1/hill", "name": "Hill"}]), [mods + "/camp-0.6.zip"], "one that works although it lies too deep")
	remove(mods)
	DirAccess.make_dir_recursive_absolute(mods)
	raw_zip(mods + "/The Scenario Box.zip", [["scenario_box/mod.json", "{\"id\": \"scenario_box\"}"], ["scenario_box/main.gd", "x"]] + plain_pack("night", "scenario_box/examples/night/"))
	same(s.waiting([mods]), [], "the Box's own download")


## A folder in mods can be called anything. An update went to a place of the same name then, where nobody ever looked.
func test_a_folder_in_mods_with_another_name() -> void:
	for name in ["camp-0.5", "Camp", "camp (1)"]:
		var s := shelf()
		remove(HERE + "/box")
		remove(HERE + "/mods")
		var there: String = HERE + "/mods/" + name
		copy(made("camp", "0.5"), there)
		var from_mods := [{"folder": there, "name": "Camp"}]
		var pack: Dictionary = s.look([zipped(made("camp", "0.6"))], from_mods, []).packs[0]
		same(pack.change, "newer", "an update of the one in \"%s\"" % name)
		same(s.add(pack), HERE + "/box/added/camp", "it lies where it is found")
		same(s.places(from_mods).map(func(p): return p.folder), [HERE + "/box/added/camp"], "and it is the only one on the page")
		same(s.look([zipped(made("camp", "0.6"))], from_mods, []).packs[0].change, "same", "then it is there")
		change(there + "/mod.json", {"version": "0.7"})
		same(s.places(from_mods).map(func(p): return p.folder), [there], "a newer one in mods counts, as always")
		# Somebody else's with the same id stays where it is.
		change(there + "/mod.json", {"version": "0.5"})
		s.remove("camp")
		s.add(s.look([zipped(made("camp", "0.1", "Bob"))], [], []).packs[0])
		same(s.places(from_mods).size(), 2, "two makers, two scenarios")
		s.add(s.look([zipped(made("camp", "0.6"))], from_mods, []).packs[0])
		same([s.card(HERE + "/box/added/camp").author, s.card(HERE + "/box/added/camp_2").version, s.places(from_mods).size()], ["Bob", "0.6", 2], "the update goes beside Bob's")


## "Nothing that you had was changed" has to be true when the disk says no.
func test_a_failed_update_changes_nothing() -> void:
	var s := shelf()
	for v in ["0.1", "0.2"]:
		s.add(s.look([zipped(made("camp", v))], [], []).packs[0])
	var next: Dictionary = s.look([zipped(made("camp", "0.3"))], [], []).packs[0]
	remove(next.folder)                                      # so that it can't be moved in
	same(s.add(next), "", "it can't be added")
	same([s.card(HERE + "/box/added/camp").version, s.before("camp")], ["0.2", "0.1"], "this one and the one before are as they were")
	s.remove("camp")
	next = s.look([zipped(made("camp", "0.3"))], [], []).packs[0]
	remove(next.folder)
	same([s.add(next), s.ids(), s.before("camp")], ["", [], "0.2"], "what was removed doesn't come back by itself")


## A damaged download and its fresh one, dropped together.
func test_nothing_of_a_damaged_one_gets_into_a_good_one() -> void:
	raw_zip(HERE + "/broken.zip", plain_pack() + [["camp/text/old.json", "{}"], ["camp/text/x.json", "{}", {"crc": 5}]])
	raw_zip(HERE + "/good.zip", plain_pack())
	var found: Dictionary = shelf().look([HERE + "/broken.zip", HERE + "/good.zip"], [], [])
	same([found.wrong.map(func(w): return w.why), found.packs.size()], [["damaged"], 1], "one is damaged, the other is good")
	check(not FileAccess.file_exists(found.packs[0].folder + "/text/old.json"), "and holds only its own files")


func test_what_is_missing_or_too_new() -> void:
	var s := shelf()
	var folder := made("camp", "0.3", "Ann", {"needs_box": "99.0", "pages": {"winter": 57}})
	change(folder + "/mod.json", {"depends": ["scenario_box", "winter"]})
	var pack: Dictionary = s.look([folder], [], []).packs[0]
	same([pack.newer_box, pack.problems, pack.lacks], ["", [], ["winter"]], "made with a newer Box, and still fine")
	change(folder + "/scenarios/cold_engine.json", {"weather_machine": {"on": true}, "goals": 3})
	pack = s.look([folder], [], []).packs[0]
	same(pack.newer_box, "99.0", "made with a newer Box, and it matters")
	var lib = part("format/library.gd").new()
	lib.load_part = part
	lib.words_list = words
	lib.progress_file = HERE + "/progress.json"
	var e: Dictionary = lib.entries([{"folder": folder, "name": "Camp"}], [])[0]
	check(e.problems.size() == 2 and e.problems[0].contains("99.0") and e.problems[1].contains("defilade/mods/57"), "the page says the same, and where the mod is: " + str(e.problems))
	same([e.version, e.by], ["0.3", "Ann"], "version and maker")


## A big one is checked beside the game, and whoever doesn't want to wait can stop it.
func test_a_big_one_does_not_stop_the_game() -> void:
	var folder := made("big", "0.1")
	var many := {}
	for i in 150:
		many["more_%d" % i] = {"when": {"after": "0:10"}, "do": range(150).map(func(_k): return {"show": "x", "at": [0, 0]})}
	change(folder + "/scenarios/cold_engine.json", {"events": many})
	var big := zipped(folder)
	var small := zipped(made("camp", "0.1"))
	var s := shelf()
	s.look([small], [], [])                                  # loads the scripts
	# The computer has other things to do as well, and one long pause of its own isn't ours. What ours takes comes every time,
	# so the best of three counts, as in pace.gd.
	var best := 1000000
	var found := {}
	for go in 3:
		var from := Time.get_ticks_msec()
		s.look_into([big, small], [], [])
		var longest := Time.get_ticks_msec() - from
		var looks := 0
		found = {}
		while found.is_empty() and Time.get_ticks_msec() - from < 60000:
			var now := Time.get_ticks_msec()
			found = s.found()
			longest = maxi(longest, Time.get_ticks_msec() - now)
			looks += 1
			OS.delay_msec(1)
		check(looks > 20, "it takes a while: %d looks, %d ms" % [looks, Time.get_ticks_msec() - from])
		best = mini(best, longest)
		if best < 300:
			break
	check(best < 300, "no frame waits for it: %d ms" % best)
	same(found.packs.map(func(p): return [p.id, p.titles.size()]), [["big", 1], ["camp", 1]], "both were looked at")
	same(s.found(), {}, "and the answer comes once")
	# Somebody else's file, dropped while the big one is being checked.
	s.look_into([big], [], [])
	same(s.found(), {}, "still busy")
	found = s.look([small], [], [])
	same(found.packs.map(func(p): return p.id), ["camp"], "only the new one is told")
	check(s.add(found.packs[0]) != "", "and can be added")
	s.look_into([big], [], [])
	s.found()
	s.stop_looking()
	same([s.found(), s.ids()], [{}, ["camp"]], "stopped, and nothing came of it")
	while not s._ending.is_empty():
		OS.delay_msec(1)
		s.found()
	s.clean_up()
	same(Array(DirAccess.get_directories_at(HERE + "/box/adding")), [], "nothing of it stays")


func test_cleaning_up() -> void:
	var s := shelf()
	s.add(s.look([zipped(made("camp", "0.1"))], [], []).packs[0])
	s.remove("camp")
	s.clean_up()
	same(s.before("camp"), "0.1", "it stays for some time")
	put(HERE + "/box/replaced/since.json", JSON.stringify({"camp": Time.get_unix_time_from_system() - 31 * 86400}))
	s.clean_up()
	same(s.before("camp"), "", "and goes after a month")
	s.look([zipped(made("ford", "0.1"))], [], [])
	s.clean_up()
	same(Array(DirAccess.get_directories_at(HERE + "/box/adding")), [], "what was only looked at goes at once")
