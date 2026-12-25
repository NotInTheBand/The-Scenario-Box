extends Node
## How the land on the flat map looks: "drawing" (on paper), "game" (as Defilade's own small maps) or "field" (the real battlefield).
## The battlefield is there live while the maker looks at it from above, and otherwise as the picture that was taken the last time
## the map was open in 3D. This fetches that picture on another core and hands it to the map.

signal changed

const LOOKS := ["drawing", "game", "field"]

var view: Control                # map_view.gd
var small: Control               # the whole map in the corner of the 3D view, a map_view.gd as well
var symbols: RefCounted
var find: Callable               # map -> {"path", "country"}, or {}
var read: Callable               # path -> Image or null, on any core
var now := "game"
var live := false                # the battlefield itself lies behind the map

var _job := -1
var _box := {}                   # what the job brings
var _have := ""                  # path of the picture that the map has
var _next := {}


func choose(look: String) -> void:
	now = look if look in LOOKS else "game"
	_apply()


## Another map, or its land was drawn anew. Costs nothing unless the picture is wanted.
func ask(map: Dictionary) -> void:
	if not find.is_valid() or live or now != "field":
		return
	var found: Dictionary = find.call(map)
	if found.is_empty():
		_have = ""
		view.picture = null
		_apply()
	elif found.path == _have:
		view.picture_land = found.country
		_apply()
	elif _job >= 0:
		_next = found
	else:
		_fetch(found)


func has_picture() -> bool:
	return view.picture != null or _job >= 0


## The picture on the disk is a new one.
func forget() -> void:
	_have = ""


func _fetch(found: Dictionary) -> void:
	var box := {"path": found.path, "country": found.country}
	_box = box
	_next = {}
	var how := read
	_job = WorkerThreadPool.add_task(func() -> void: box["image"] = how.call(box.path))
	set_process(true)


func _ready() -> void:
	set_process(_job >= 0)


func _process(_seconds: float) -> void:
	if _job < 0 or not WorkerThreadPool.is_task_completed(_job):
		return
	_end()
	var image: Image = _box.get("image")
	_have = _box.path if image != null else ""
	view.picture = ImageTexture.create_from_image(image) if image != null else null
	view.picture_land = _box.country
	_box = {}
	if not _next.is_empty():
		_fetch(_next)
	_apply()


func _end() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	set_process(false)


func _exit_tree() -> void:
	_end()


func _apply() -> void:
	symbols.game_look = now != "drawing"
	view.on_ground = now == "field" and (live or view.picture != null)
	view.live = live
	view.refresh()
	if small != null:
		small.picture = view.picture
		small.picture_land = view.picture_land
		small.on_ground = now == "field" and view.picture != null
		if small.is_visible_in_tree():
			small.refresh()
	changed.emit()
