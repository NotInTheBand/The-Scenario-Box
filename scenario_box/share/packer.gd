extends RefCounted
## Makes the .zip that a maker shares, and the text for its page on Nexus Mods. It takes the files as they are in the folder, byte by
## byte: in a lobby the Box compares them, and the maker's own copy has to be the same as everybody else's.

const LEFT_OUT := ["dry"]                   # only for the maker
const HOW_TO := "HOW TO INSTALL.txt"
const BOX_PAGE := 0                         # The Scenario Box's own page on Nexus Mods. 0 until there is one
const MANAGER := "Defilade Mod Management"
const MANAGER_PAGE := 208
const SHORT := 250                          # letters of the short description on the page

var load_part: Callable
## What is wrong, as the end of a key in text/en.json ("map.share.why.<why>"), or "".
var why := ""


## What the maker should know before sharing: {"stops": how many scenarios can't be played, "all": how many there are, "hints": [...]}.
## `hints` are ends of keys in text/en.json ("map.share.hint.<hint>").
func look(reader) -> Dictionary:
	var checker = load_part.call("format/checker.gd").new()
	checker.setup(reader, load_part)
	checker.check()
	var card: Dictionary = load_part.call("share/shelf.gd").card(reader.folder)
	var stopped := 0
	var hints := []
	for n in reader.scenarios:
		var s: Dictionary = reader.scenarios[n]
		var map = s.get("map")
		var code = map.get("code") if map is Dictionary else ""
		if not checker.stops(n).is_empty() or str(code).begins_with("NOT-CHOSEN") or str(code) == "":
			stopped += 1
		if reader.words(s.get("about", "")).strip_edges() == "" and not "about" in hints:
			hints.append("about")
	if card.author == "":
		hints.append("author")
	if reader.scenarios.size() < _named(reader).size():
		stopped = maxi(stopped, 1)
	if not card.needs.is_empty():
		var pages = reader.pack.get("pages")
		hints.append("needs" if pages is Dictionary and card.needs.all(func(id): return pages.has(id)) else "needs_pages")
	if reader.files.keys().any(func(f): return f.get_extension() != "json"):
		hints.append("media")
	if reader.found.any(func(f): return f.get("goes_on", false)):
		hints.push_front("silent")
	return {"stops": stopped, "all": maxi(reader.scenarios.size(), 1), "hints": hints}


static func _named(reader) -> Array:
	var named = reader.pack.get("scenarios")
	return named if named is Array else []


## What only changes with the scenario itself, not with its version or the notes about it. So that the maker hears
## when they share something else under a number that people already have.
func print_of(reader) -> String:
	var lines := []
	for path in reader.files:
		if path != "mod.json" and path != "pack.json" and not path.get_slice("/", 0) in LEFT_OUT:
			lines.append("%s %s" % [path, FileAccess.get_sha256(reader.folder.path_join(path))])
	lines.sort()
	var pack: Dictionary = reader.pack.duplicate()
	for key in ["needs_box", "changes", "pages"]:
		pack.erase(key)
	lines.append(JSON.stringify(pack))
	return "\n".join(lines).sha256_text()


## The name of the file: hold_the_village-0.2.zip.
static func file_name(id: String, version: String) -> String:
	return "%s-%s.zip" % [id, version] if version != "" else id + ".zip"


## Writes the .zip and gives its path, or "" with `why`. The one that was there stays if this one doesn't come out whole.
func make(reader, to_folder: String) -> String:
	why = ""
	var card: Dictionary = load_part.call("share/shelf.gd").card(reader.folder)
	var id: String = reader.folder.trim_suffix("/").get_file()
	if not load_part.call("send/parcel.gd").is_name(id):
		return _no("id")
	var version: String = card.version if load_part.call("share/versions.gd").is_good(card.version) else ""
	if reader.found.any(func(f): return f.level == "error" and not f.file.get_extension() in ["json", ""]):
		return _no("files")
	var files := {}
	var paths: Array = reader.files.keys().filter(func(p): return not p.get_slice("/", 0) in LEFT_OUT)
	paths.append_array(_texts(reader.folder))
	paths.sort()
	for path in paths:
		var raw := FileAccess.get_file_as_bytes(reader.folder.path_join(path))
		if raw.is_empty() and FileAccess.get_size(reader.folder.path_join(path)) != 0:
			return _no("read")
		files["%s/%s" % [id, path]] = raw
	if not files.has("%s/mod.json" % id):
		return _no("mod")
	if not files.has("%s/%s" % [id, HOW_TO]):
		files["%s/%s" % [id, HOW_TO]] = how_to(reader, id).to_utf8_buffer()
	var path := to_folder.path_join(file_name(id, version))
	DirAccess.make_dir_recursive_absolute(to_folder)
	var part := path + ".part"
	var zip := ZIPPacker.new()
	if zip.open(part) != OK:
		return _no("write")
	var good := true
	for name in files:
		good = good and zip.start_file(name) == OK and zip.write_file(files[name]) == OK and zip.close_file() == OK
	good = zip.close() == OK and good
	good = good and _is_whole(part, files)
	if good:
		good = DirAccess.rename_absolute(part, path) == OK
	if not good:
		DirAccess.remove_absolute(part)
		return _no("write")
	return path


# Read back the way a player's Box does, so that a full disk is noticed here and not by them.
func _is_whole(path: String, files: Dictionary) -> bool:
	var zip = load_part.call("share/unzip.gd").new()
	if not zip.open(path) or zip.names.size() != files.size():
		return false
	var good: bool = files.keys().all(func(n): return zip.bytes(n) == files[n])
	zip.close()
	return good


# Texts beside the scenario, such as credits. The reader passes over them.
static func _texts(folder: String) -> Array:
	var dir := DirAccess.open(folder)
	return Array(dir.get_files()).filter(func(n): return (n.get_extension() in ["txt", "md"] or n == "LICENSE") and not dir.is_link(n) and FileAccess.get_size(folder.path_join(n)) <= 262144) if dir != null else []


func _no(what: String) -> String:
	why = what
	return ""


# --- Words for others. In English, because the pages are.

func how_to(reader, id: String) -> String:
	var card: Dictionary = load_part.call("share/shelf.gd").card(reader.folder)
	var out := "%s%s%s\nFor The Scenario Box, a mod for Defilade.\n\n" % [card.name if card.name != "" else id, " " + card.version if card.version != "" else "", ", by " + card.author if card.author != "" else ""]
	out += "You need Defilade, DefiladeSE (%s) and The Scenario Box%s" % [_address(3), " (%s)" % _address(BOX_PAGE) if BOX_PAGE > 0 else ""]
	for need in card.needs:
		out += ", and the mod \"%s\"" % need
	out += ".\n\nThere are three ways. One is enough.\n\n"
	out += "With %s (%s): drop the .zip onto its window, turn it on and press Play. You don't have to unpack it.\n" % [MANAGER, _address(MANAGER_PAGE)]
	out += "In the game: open Scenarios, press \"Add a scenario\" and choose the .zip.\n"
	out += "By hand: unpack the .zip and put the folder \"%s\" into Defilade's folder \"mods\", next to \"scenario_box\".\n\n" % id
	out += "You then find it in the game's main menu, under Scenarios.\n"
	return out


func _address(page: int) -> String:
	return load_part.call("format/library.gd").address(page)


## What several missions are about, in words that the maker has written already: the campaign's, or else those of the mission it
## begins with. "" if there are none.
func about_all(reader) -> String:
	var begins: Variant = reader.scenarios.keys()[0] if not reader.scenarios.is_empty() else null
	if reader.campaigns.size() == 1:
		var campaign: Dictionary = reader.campaigns.values()[0]
		var said: String = reader.words(campaign.get("about", "")).strip_edges()
		if said != "":
			return said
		var missions: Variant = campaign.get("missions")
		var first: Variant = missions.get(campaign.get("start")) if missions is Dictionary else null
		if first is Dictionary and reader.scenarios.has(first.get("scenario")):
			begins = first.scenario
	return reader.words(reader.scenarios[begins].get("about", "")).strip_edges() if begins != null else ""


## For the page on Nexus Mods: {"name", "summary", "description" (with its [b] and [list]), "version", "changes"}.
func page(reader) -> Dictionary:
	var card: Dictionary = load_part.call("share/shelf.gd").card(reader.folder)
	var id: String = reader.folder.trim_suffix("/").get_file()
	var name: String = card.name if card.name != "" else id
	var about := []
	for n in reader.scenarios:
		var s: Dictionary = reader.scenarios[n]
		about.append({"title": _line(reader.words(s.get("title", n))), "about": _plain(reader.words(s.get("about", ""))), "facts": _facts(s)})
	var first: String = about[0].about if not about.is_empty() else ""
	var out := "[b]%s[/b]\n\n" % _line(name)
	if about.size() > 1 and card.about != "":
		first = _plain(card.about)
		# The words of one of the missions stand there again below.
		if not about.any(func(one: Dictionary) -> bool: return one.about == first):
			out += first + "\n\n"
	if about.size() == 1:
		out += "%s\n\n%s" % [first, about[0].facts + "\n\n" if about[0].facts != "" else ""]
	else:
		for one in about:
			out += "[b]%s[/b]\n%s%s\n\n" % [one.title, one.about, "\n" + one.facts if one.facts != "" else ""]
	out += "[size=4][b]What you need[/b][/size]\n[list]\n[*]Defilade on Steam\n[*][url=https://www.%s]Defilade Script Extender (DefiladeSE)[/url]\n[*]%s\n" % [_address(3), "[url=https://www.%s]The Scenario Box[/url]" % _address(BOX_PAGE) if BOX_PAGE > 0 else "The Scenario Box"]
	var library: GDScript = load_part.call("format/library.gd")
	for need in card.needs:
		var number: int = library.page_number(reader, need)
		out += "[*][url=https://www.%s]%s[/url]\n" % [_address(number), _line(need)] if number > 0 else "[*]%s\n" % _line(need)
	out += "[/list]\n[size=4][b]How to install[/b][/size]\nYou don't have to unpack the file. Either way, you then find it in the main menu, under Scenarios.\n\n"
	out += "[b]With [url=https://www.%s]%s[/url][/b]\n[list=1]\n[*]Drop the file onto its window, or press [b]Add mods[/b] there.\n[*]Turn it on and press [b]Play[/b].\n[/list]\n" % [_address(MANAGER_PAGE), MANAGER]
	out += "[b]In the game[/b]\n[list=1]\n[*]Open [b]Scenarios[/b] and press [b]Add a scenario[/b].\n[*]Choose the file.\n[/list]\n"
	out += "[b]By hand[/b]\nUnpack the file and put the folder [b]%s[/b] into Defilade's folder [b]mods[/b].\n\n" % id
	out += "To update, add the new file the same way. Your progress stays.\n\n"
	out += "This scenario holds only data: text%s. No program code.\n" % (", sounds and pictures" if reader.files.keys().any(func(f): return f.get_extension() != "json") else "")
	var shelf = load_part.call("share/shelf.gd").new()
	shelf.load_part = load_part
	var changes := ""
	for one in shelf.news(reader):
		changes += "%s\n%s\n\n" % [one.version, _plain(one.text)]
	return {"name": _line(name), "summary": _short(first), "description": out, "version": card.version, "changes": changes.strip_edges()}


## The same as one text, to copy or to keep beside the .zip.
func page_text(reader) -> String:
	var p := page(reader)
	var out := "NAME\n%s\n\nSHORT DESCRIPTION\n%s\n\nVERSION\n%s\n\nDESCRIPTION\n%s" % [p.name, p.summary, p.version, p.description]
	return out + ("\nCHANGES\n%s\n" % p.changes if p.changes != "" else "")


static func _facts(s: Dictionary) -> String:
	var out := []
	if s.get("minutes") is float and s.minutes >= 1:
		out.append("About %d minutes." % int(s.minutes))
	var seats: int = s.seats.size() if s.get("seats") is Dictionary else 1
	out.append("For one player." if seats <= 1 else "Up to %d players." % mini(seats, 6))
	return " ".join(out)


# Square brackets are commands on that page.
static func _plain(text: String) -> String:
	return text.replace("[", "(").replace("]", ")").strip_edges()


static func _line(text: String) -> String:
	return _plain(text).replace("\n", " ")


## One line for places with little room: the page's short description and mod.json.
static func short_of(text: String) -> String:
	return _short(text)


static func _short(text: String) -> String:
	var one := _line(text)
	if one.length() <= SHORT:
		return one
	var cut := one.left(SHORT - 3)
	return (cut.left(cut.rfind(" ")) if cut.contains(" ") else cut) + "..."
