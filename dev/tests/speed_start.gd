extends SceneTree
# What players wait for outside of battles: the mod at the start of the game, the Scenarios page with many packs, and the
# check before a battle. Needs only Godot:
#   godot --headless --no-header --path . --script dev/tests/speed_start.gd
# The limits are in milliseconds and a third above what it took in December 2026. pace.gd fits them to the computer.
# Raise one only with a reason in the commit. Four of the 20 packs are the whole campaign, which is also the longest check.

const HOME := "res://scenario_box/"
const PACKS := ["res://scenario_box/examples/last_truck", "res://scenario_box/examples/cold_engine", "res://scenario_box/examples/small_battles",
	"res://test_scenarios/test_range", "res://dev/tests/night_bridge"]
const LIMITS := {"loading the mod": 560, "the rest at the main menu": 580, "loading the editor": 820, "the page with 20 packs": 480, "the same page again": 90, "the longest check": 210}


## What DefiladeSE gives the mod, as far as loading needs it.
class Api:
	var mod_dir := "res://scenario_box"
	var tree: SceneTree
	func get_tree() -> SceneTree: return tree
	func get_game() -> Node: return null
	func load_json(path: String, otherwise: Variant) -> Variant:
		var data = JSON.parse_string(FileAccess.get_file_as_string(mod_dir.path_join(path)))
		return otherwise if data == null else data
	func load_script(path: String) -> GDScript:
		var made := GDScript.new()
		made.source_code = FileAccess.get_file_as_string(mod_dir.path_join(path))
		return made if made.reload() == OK else null


func _init() -> void:
	quit(2)                 # a mistake that stops this function counts
	var slowness: float = load("res://dev/tests/pace.gd").slowness()
	var took := {}
	var api := Api.new()
	api.tree = self
	var words: Dictionary = load(HOME + "format/reader.gd").read_words(HOME + "format/words.json")
	var bad := 0
	for turn in 3:           # the best of three, because the computer has other things to do as well
		var box = load(HOME + "main.gd").new()
		box.api = api
		var loaded := [false]
		_time(took, "loading the mod", func() -> void: loaded[0] = box._load_parts())
		if not loaded[0]:
			print("FAIL   the parts of the mod don't load")
			quit(1)
			return
		# What the mod loads while the main menu stands there, one part in a frame.
		var rest: Array = box._later
		_time(took, "the rest at the main menu", func() -> void: loaded[0] = rest.all(func(path: String) -> bool: return box._part(path) != null))
		if not loaded[0]:
			print("FAIL   a part that is loaded later doesn't load")
			quit(1)
			return
		_time(took, "loading the editor", func() -> void: loaded[0] = box.editor.load_all())
		if not loaded[0]:
			print("FAIL   the parts of the editor don't load")
			quit(1)
			return
		for part in [box.screens, box.battle, box.walk, box.menu, box.editor, box.online, box]:
			part.free()
		var library = load(HOME + "format/library.gd").new()
		library.load_part = func(path): return load(HOME + path)
		library.words_list = words
		library.patience = 60000
		var folders := []
		for i in 20:
			folders.append({"folder": PACKS[i % PACKS.size()], "name": "Pack %d" % i})
		_time(took, "the page with 20 packs", func() -> void: library.entries(folders, []))
		_time(took, "the same page again", func() -> void: library.entries(folders, []))
		for folder in PACKS:
			_time(took, "check " + folder, func() -> void:
				var reader = load(HOME + "format/reader.gd").new()
				reader.words_list = words
				reader.open(folder)
				var checker = load(HOME + "format/checker.gd").new()
				checker.setup(reader, func(path): return load(HOME + path))
				checker.check())
	took["the longest check"] = PACKS.map(func(f): return took["check " + f]).max()
	for what in LIMITS:
		var limit: float = LIMITS[what] * maxf(slowness, 0.5)
		var good: bool = took[what] <= limit
		print("%s  %s: %.0f ms (limit %.0f)" % ["ok   " if good else "FAIL ", what, took[what], limit])
		bad += int(not good)
	quit(1 if bad else 0)


func _time(took: Dictionary, what: String, does: Callable) -> void:
	var from := Time.get_ticks_usec()
	does.call()
	took[what] = minf(took.get(what, INF), (Time.get_ticks_usec() - from) / 1000.0)
