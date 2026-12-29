extends RefCounted
## The line to Defilade Mod Management, our mod manager. docs/manager.md says what goes over it.
## Everything here works without the manager: then nobody writes these files, and nothing is missing.
## Other mods can write here too. So nothing that is read here does more than open a page or start a search.

const HOME := "user://scenario_box/manager"
const RULES := 1
const PAGE := "nexusmods.com/defilade/mods/208"
const KNOWN_FOR := 90 * 86400         # seconds without a sign of the manager until it counts as gone
const FRESH := 600                    # a wish older than this is forgotten
const MOST := 64 * 1024               # bytes of a file
const MOST_MODS := 10                 # that a lobby names
const MOST_NEEDS := 700               # letters of all of them

var home := HOME
var version := ""                     # the manager's, "" if there is none
var tips := true                      # the player wants to hear about it

var _last := 0.0                      # the wish that was done last


func _init(folder := HOME) -> void:
	home = folder
	look()


## Whether the manager is there, and whether tips are wanted.
func look() -> void:
	var there := _read("manager.json")
	var age := _now() - _number(there.get("at"))
	version = str(there.version).left(20) if there.get("version") is String and age < KNOWN_FOR and age > -86400 else ""
	tips = _read("tips.json").get("on") != false


func is_there() -> bool:
	return version != ""


func want_tips(yes: bool) -> void:
	tips = yes
	_write("tips.json", {"on": yes})


## What the player asked for in the manager, once: {"what": "scenario", "pack", "scenario"}, {"what": "edit", "pack", "scenario", "mine"}, {"what": "lobbies"} or {"what": "find"}. {} for nothing.
func wish() -> Dictionary:
	if not FileAccess.file_exists(home.path_join("wish.json")):
		return {}
	var w := _read("wish.json")
	DirAccess.remove_absolute(home.path_join("wish.json"))
	var at := _number(w.get("at"))
	# If the file can't be deleted, it still counts only once.
	if at == _last or absf(_now() - at) > FRESH:
		return {}
	_last = at
	if w.get("what") in ["lobbies", "find"]:
		return {"what": w.what}
	if w.get("what") == "scenario" and w.get("pack") is String and w.get("scenario") is String:
		return {"what": "scenario", "pack": w.pack, "scenario": w.scenario}
	if w.get("what") == "edit" and w.get("pack") is String and w.get("scenario") is String:
		return {"what": "edit", "pack": w.pack, "scenario": w.scenario, "mine": w.get("mine") is bool and w.mine}
	return {}


## The lobbies there are, as room.listed gives them. Without names of people and without Steam's numbers.
func tell_lobbies(list: Array) -> void:
	if not is_there():
		return
	_write("lobbies.json", {"rules": RULES, "at": _now(), "lobbies": list.map(func(l): return {"title": l.title, "about": l.about, "minutes": l.minutes, "people": l.people, "seats": l.seats,
		"versus": l.versus, "state": l.state, "locked": l.locked, "same_game": l.same_game, "have": l.have, "needs": l.get("needs", [])})})


## A list of mods as the manager reads it, also from a Discord message. `mods`: [[id, name, version, ...]] in load order.
static func list_text(title: String, mods: Array) -> String:
	var out := "```\nDefilade mod list \"%s\": %s, in load order\n" % [_word(title, 60), "1 mod" if mods.size() == 1 else "%d mods" % mods.size()]
	var i := 0
	for m in mods:
		# An id with such letters can't be written in a list.
		if _word(m[0], 100) != m[0] or m[0] == "":
			continue
		i += 1
		out += "%d. %s | %s | %s | no link\n" % [i, _or_unknown(_word(m[1], 80)), _or_unknown(_word(m[2], 40)), m[0]]
	return out + "To use it, copy all of this and choose Preset, Paste a list in Defilade Mod Management (%s)\n```" % PAGE


## The mods a scenario needs, for the lobby: "winter:57,roads". `page_of`: (id) -> number of its page on Nexus Mods, or 0.
static func needs_text(ids: Array, page_of: Callable) -> String:
	var out := PackedStringArray()
	for id in ids.slice(0, MOST_MODS):
		if _is_id(str(id)):
			var page := int(page_of.call(str(id)))
			out.append("%s:%d" % [id, page] if page > 0 else str(id))
	while ",".join(out).length() > MOST_NEEDS:
		out.remove_at(out.size() - 1)
	return ",".join(out)


## The same from a stranger's lobby: [{"id", "page"}]. What isn't right is left out.
static func needs_of(text: String) -> Array:
	var out := []
	if text.length() > MOST_NEEDS:
		return out
	for part in text.split(",", false).slice(0, MOST_MODS):
		var page := part.get_slice(":", 1) if ":" in part else ""
		if _is_id(part.get_slice(":", 0)):
			out.append({"id": part.get_slice(":", 0), "page": page.to_int() if page.is_valid_int() and page.length() < 8 and page.to_int() > 0 else 0})
	return out


## The page a mod was downloaded from, which the manager notes in the mod's folder. 0 if nobody knows.
static func page_in(folder: String) -> int:
	var path := folder.path_join("dmm-source.json")
	var page := _number(_dictionary(path).get("mod_id"))
	return int(page) if page > 0.0 and page < 1e7 else 0


static func _is_id(id: String) -> bool:
	return id != "" and id.length() <= 64 and not id.contains(",") and not id.contains(":") and _word(id, 64) == id


# One line without the letters that a list uses itself, or that nobody sees.
static func _word(text: String, most: int) -> String:
	var out := ""
	for c in text:
		var u := c.unicode_at(0)
		if u < 32 or (u >= 0x7f and u < 0xa0) or (u >= 0x200b and u <= 0x200f) or (u >= 0x2028 and u <= 0x202e) or (u >= 0x2060 and u <= 0x206f) or u == 0xfeff:
			continue
		out += {"|": "/", "`": "'", "\"": "'"}.get(c, c)
	return out.strip_edges().left(most).strip_edges()


static func _or_unknown(text: String) -> String:
	return text if text != "" else "?"


static func _number(x: Variant) -> float:
	return float(x) if (x is float or x is int) and is_finite(float(x)) else 0.0


static func _now() -> float:
	return floorf(Time.get_unix_time_from_system())


func _read(file: String) -> Dictionary:
	return _dictionary(home.path_join(file))


static func _dictionary(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST:
		return {}
	var json := JSON.new()
	return json.data if json.parse(f.get_as_text()) == OK and json.data is Dictionary else {}


func _write(file: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(home)
	var f := FileAccess.open(home.path_join(file + ".part"), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	DirAccess.rename_absolute(home.path_join(file + ".part"), home.path_join(file))
