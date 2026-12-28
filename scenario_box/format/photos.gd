extends RefCounted
## Pictures of battlefields from straight above (game/photo.gd), beside the copies of maps in atlas.gd and with the same rules: they
## come from the game, stay on the player's own PC, and never go into a pack, a pull request or a lobby. The World Editor shows
## them, too. Other programs can write in the folder, so a file's size is read before anything is made of it.

const MOST := 30                 # of them. The oldest go first
const MOST_BYTES := 12 * 1024 * 1024
const MOST_ACROSS := 4096
const GOOD := 0.85

var atlas: RefCounted            # atlas.gd, which names the files and has the land that was on a map

var _busy := {}                  # path -> number of the job that writes it


func folder() -> String:
	return atlas.home.path_join("pictures")


func has(map: Dictionary) -> bool:
	var name: String = atlas.name_of(map)
	return name == "" or _busy.has(name) or FileAccess.file_exists(_path(name))


## Written on another core, because packing takes about a second.
func keep(map: Dictionary, picture: Image) -> void:
	var name: String = atlas.name_of(map)
	if name == "" or picture == null or DirAccess.make_dir_recursive_absolute(folder()) != OK:
		return
	var path := _path(name)
	_busy[name] = WorkerThreadPool.add_task(func() -> void:
		var bytes := picture.save_webp_to_buffer(true, GOOD)
		var f := FileAccess.open(path + ".part", FileAccess.WRITE)
		if f != null:
			f.store_buffer(bytes)
			var good := f.get_error() == OK
			f.close()
			if good:
				DirAccess.rename_absolute(path + ".part", path))
	_make_room(path.get_file())
	# A job that nobody asks about keeps its script, and the game crashes over that as it closes.
	while _busy.has(name):
		await Engine.get_main_loop().process_frame
		if _busy.has(name) and WorkerThreadPool.is_task_completed(_busy[name]):
			WorkerThreadPool.wait_for_task_completion(_busy[name])
			_busy.erase(name)


## Waits for what is still being written.
func finish() -> void:
	for name in _busy:
		WorkerThreadPool.wait_for_task_completion(_busy[name])
	_busy = {}


## The picture that shows most of this map: {"path", "country"}. `country` is the land it shows, or {} if nobody knows. Without one
## of exactly this land it is the newest with the same code. {} if there is none.
func find(map: Dictionary) -> Dictionary:
	finish()
	var name: String = atlas.name_of(map)
	if name == "":
		return {}
	if not FileAccess.file_exists(_path(name)):
		var others := _files().filter(func(f: Array) -> bool: return f[1].get_slice("_", 0).get_basename() == map.code \
			and atlas.map_data.across_of(atlas.of_name(f[1].get_basename() + ".json")) == atlas.map_data.across_of(map))
		if others.is_empty():
			return {}
		name = others[0][1].get_basename() + ".json"
	return {"path": _path(name), "country": atlas.of_name(name).get("country", {})}


## Null if the file isn't a picture that we would have made. Any core may ask.
static func read(path: String) -> Image:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST_BYTES or f.get_length() < 30:
		return null
	var bytes := f.get_buffer(f.get_length())
	# The head of such a file: RIFF, its length, WEBP, VP8, a length, three bytes, a mark of three bytes, then width and height.
	if bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 16).get_string_from_ascii() != "WEBPVP8 ":
		return null
	var wide := bytes.decode_u16(26) & 0x3fff
	if wide != bytes.decode_u16(28) & 0x3fff or wide < 64 or wide > MOST_ACROSS:
		return null
	var out := Image.new()
	if out.load_webp_from_buffer(bytes) != OK or out.get_width() != wide:
		return null
	out.generate_mipmaps()
	return out


func _path(name: String) -> String:
	return folder().path_join(name.get_basename() + ".webp")


# [[date, name], ...], the newest first.
func _files() -> Array:
	var out := []
	var dir := DirAccess.open(folder()) if DirAccess.dir_exists_absolute(folder()) else null
	for n in dir.get_files() if dir != null else PackedStringArray():
		if n.get_extension() == "webp" and atlas.is_name(n.get_basename() + ".json") and not dir.is_link(n):
			out.append([FileAccess.get_modified_time(folder().path_join(n)), n])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or a[0] == b[0] and a[1] < b[1])
	return out


func _make_room(but: String) -> void:
	for f in _files().filter(func(f: Array) -> bool: return f[1] != but).slice(MOST - 1):
		DirAccess.remove_absolute(folder().path_join(f[1]))
