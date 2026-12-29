extends RefCounted
## Finds the folder in which Defilade keeps a player's things, so that a mission saved here is in the game's list as well.
## Nothing outside of its `scenario_box` is ever written.

const APP := "5246700"
const INSIDE := "Godot/app_userdata/Defilade"
const PROTON := "steamapps/compatdata/%s/pfx/drive_c/users/steamuser/AppData/Roaming" % APP
const STEAMS := [".local/share/Steam", ".steam/steam", ".var/app/com.valvesoftware.Steam/.local/share/Steam", "snap/steam/common/.local/share/Steam"]
const DATA := ["json", "ogg", "mp3", "wav", "qoa", "png"]     # as in reader.gd
const MOST_DEEP := 6

var game := ""                  # Defilade's folder, "" if there is none
var folder := ""                # where our missions, pieces and maps lie


## `given` is Defilade's folder, if whoever started us knows it: our mod manager (docs/manager.md).
## `system` and `around` (name -> value of an environment variable) are given by the tries.
func look(own: String, system := OS.get_name(), around := Callable(), given := "") -> void:
	game = ""
	var env := around if around.is_valid() else func(n: String) -> String: return OS.get_environment(n)
	given = given.replace("\\", "/").simplify_path()
	for place in ([given] if given.ends_with("/" + INSIDE) else []) + places(system, env):
		if DirAccess.dir_exists_absolute(place):
			game = place
			break
	folder = (game if game != "" else own).path_join("scenario_box")


## Where this pack lies in the maker's own missions, or "" if it is somebody else's.
func own_pack(pack: String, system := OS.get_name()) -> String:
	var mine := folder.path_join("mine")
	var from := pack.replace("\\", "/").simplify_path()
	var same := from.get_base_dir() == mine or system == "Windows" and from.get_base_dir().to_lower() == mine.to_lower()
	return mine.path_join(from.get_file()) if same else ""


static func places(system: String, env: Callable) -> Array:
	var home: String = env.call("HOME").replace("\\", "/")
	match system:
		"Windows":
			var data: String = env.call("APPDATA").replace("\\", "/")
			return [data.path_join(INSIDE)] if data != "" else []
		"macOS":
			return [home.path_join("Library/Application Support").path_join(INSIDE)] if home != "" else []
	var out := []
	for steam in STEAMS if home != "" else []:
		for library in _libraries(home.path_join(steam)):
			var place: String = library.path_join(PROTON).path_join(INSIDE)
			if not place in out:
				out.append(place)
	return out


# Steam can keep games on several disks, and lists them in a file of its own.
static func _libraries(steam: String) -> Array:
	var out := [steam]
	var list := steam.path_join("steamapps/libraryfolders.vdf")
	if FileAccess.file_exists(list) and FileAccess.get_size(list) < 1024 * 1024:
		var path := RegEx.create_from_string("\"path\"\\s+\"([^\"]+)\"")
		for found in path.search_all(FileAccess.get_file_as_string(list)):
			out.append(found.get_string(1).replace("\\\\", "/"))
	return out


# --- Missions made before the game's folder was there

## The missions in `own` that aren't in the folder of the game yet, by the names of their folders.
func left_behind(own: String) -> Array:
	var from := own.path_join("scenario_box/mine")
	if game == "" or not DirAccess.dir_exists_absolute(from):
		return []
	return Array(DirAccess.get_directories_at(from)).filter(func(n: String) -> bool:
		return FileAccess.file_exists(from.path_join(n).path_join("pack.json")) and not DirAccess.dir_exists_absolute(folder.path_join("mine").path_join(n)))


## Copies them. The ones here stay. Gives the names of those that couldn't be copied.
func bring(own: String, names: Array) -> Array:
	return names.filter(func(n: String) -> bool:
		var to := folder.path_join("mine").path_join(n)
		if _copy(own.path_join("scenario_box/mine").path_join(n), to + ".part", 0) and DirAccess.rename_absolute(to + ".part", to) == OK:
			return false
		return true)


static func _copy(from: String, to: String, deep: int) -> bool:
	var dir := DirAccess.open(from)
	if dir == null or deep > MOST_DEEP or DirAccess.make_dir_recursive_absolute(to) != OK:
		return false
	for n in dir.get_directories():
		if not dir.is_link(n) and not _copy(from.path_join(n), to.path_join(n), deep + 1):
			return false
	for n in dir.get_files():
		if n.get_extension() in DATA and not dir.is_link(n) and DirAccess.copy_absolute(from.path_join(n), to.path_join(n)) != OK:
			return false
	return true
