extends SceneTree
# The files that go between The Scenario Box and Defilade Mod Management, our mod manager (docs/manager.md).
# Needs only Godot, no manager:
#   godot --headless --no-header --path . --script dev/tests/manager.gd

var link: GDScript = load("res://scenario_box/manager/link.gd")
var home := ""
var ok := 0
var bad := 0


func _init() -> void:
	home = OS.get_temp_dir() + "/manager_%d" % OS.get_process_id()
	for m in get_method_list():
		if m.name.begins_with("test_"):
			wipe()
			call(m.name)
	wipe()
	print("%d right, %d wrong" % [ok, bad])
	quit(1 if bad else 0)


func is_true(what: bool, text: String) -> void:
	if what: ok += 1
	else:
		bad += 1
		print("WRONG: ", text)


func wipe() -> void:
	if not DirAccess.dir_exists_absolute(home): return
	for n in DirAccess.get_files_at(home): DirAccess.remove_absolute(home + "/" + n)
	DirAccess.remove_absolute(home)


func put(file: String, what: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(home)
	var f := FileAccess.open(home + "/" + file, FileAccess.WRITE)
	f.store_string(what if what is String else JSON.stringify(what)); f.close()


func now() -> float: return floorf(Time.get_unix_time_from_system())


func test_without_the_manager() -> void:
	var l = link.new(home)
	is_true(not l.is_there() and l.tips and l.wish() == {}, "nothing is there, and nothing is missing")
	l.tell_lobbies([])
	is_true(not DirAccess.dir_exists_absolute(home), "no file without a manager to read it")
	l.want_tips(false)
	is_true(not link.new(home).tips, "tips stay hidden")
	l.want_tips(true)
	is_true(link.new(home).tips, "and come back")


func test_who_is_there() -> void:
	for t in [[{"version": "0.6.1", "at": now()}, true], [{"version": "0.6.1", "at": now() - 91 * 86400}, false], [{"version": "0.6.1", "at": now() + 9e6}, false],
			[{"version": 6, "at": now()}, false], [{"version": "0.6.1", "at": "today"}, false], [[1], false], ["{", false], ["", false], [{"version": "0.6.1"}, false]]:
		put("manager.json", t[0])
		is_true(link.new(home).is_there() == t[1], "there or not: %s" % [t])


func test_wishes() -> void:
	var l = link.new(home)
	# One moment for all three: two wishes with the same time count as one.
	var begun: float = now()
	put("wish.json", {"what": "scenario", "pack": "p", "scenario": "s", "at": begun})
	is_true(l.wish() == {"what": "scenario", "pack": "p", "scenario": "s"} and l.wish() == {} and not FileAccess.file_exists(home + "/wish.json"), "a wish counts once")
	for w in [{"what": "lobbies", "at": begun - 1}, {"what": "find", "at": begun - 2}]:
		put("wish.json", w)
		is_true(l.wish() == {"what": w.what}, "wish: %s" % w)
	for t in [[true, true], [false, false], ["yes", false], [null, false]]:
		begun -= 3
		put("wish.json", {"what": "edit", "pack": "p", "scenario": "s", "mine": t[0], "at": begun})
		is_true(l.wish() == {"what": "edit", "pack": "p", "scenario": "s", "mine": t[1]}, "edit: %s" % [t])
	for w in [{"what": "edit", "pack": "p", "at": now()}, {"what": "find", "at": now() - 700}, {"what": "find"}, {"what": "quit", "at": now()}, {"what": "scenario", "pack": 1, "scenario": "s", "at": now()}, {"what": ["find"], "at": now()}, "nonsense", "x".repeat(70000)]:
		put("wish.json", w)
		is_true(l.wish() == {}, "not a wish: %s" % str(w).left(60))


func test_lobbies() -> void:
	put("manager.json", {"version": "0.6.1", "at": now()})
	var lobby := {"lobby": 109775240000000000, "host": "Mira", "title": "The last truck", "about": "x", "minutes": 20, "people": 2, "seats": 3, "versus": false, "state": "open", "locked": true, "same_game": true, "removed": false, "box": true, "have": false, "needs": [{"id": "roads", "page": 7}]}
	link.new(home).tell_lobbies([lobby])
	var text := FileAccess.get_file_as_string(home + "/lobbies.json")
	var d: Dictionary = JSON.parse_string(text)
	is_true(d.rules == 1 and absf(d.at - now()) < 5 and d.lobbies.size() == 1 and d.lobbies[0].title == "The last truck" and d.lobbies[0].needs[0].page == 7 and d.lobbies[0].minutes == 20, "what the manager gets: %s" % d)
	is_true(not "Mira" in text and not "10977524" in text, "nobody's name and no number of Steam's")


func test_needs() -> void:
	var page := func(id: String) -> int: return {"winter": 57}.get(id, 0)
	is_true(link.needs_text(["winter", "roads", "a:b", "a,b", "", "a\nb"], page) == "winter:57,roads", "written: %s" % link.needs_text(["winter", "roads", "a:b"], page))
	is_true(link.needs_of("winter:57,roads") == [{"id": "winter", "page": 57}, {"id": "roads", "page": 0}] and link.needs_of("") == [], "read")
	is_true(link.needs_text(range(30).map(func(i): return "m".repeat(60) + str(i)), page).length() <= 700, "never too long for a lobby")
	is_true(link.needs_of("a:-5,b:1e5,c:99999999999,d:7x,e:0,f:12").map(func(n): return n.page) == [0, 0, 0, 0, 0, 12], "only real numbers of pages")
	is_true(link.needs_of("x,".repeat(5000)) == [] and link.needs_of("x,".repeat(50)).size() == 10, "a stranger can't make it long")


func test_list() -> void:
	var text: String = link.list_text("Bo`s\n|list", [["winter", "Winter | vehicles", "1.2", "aa"], ["roads", "", "", ""], ["b|d", "x", "1", ""]])
	is_true("1. Winter / vehicles | 1.2 | winter | no link\n2. ? | ? | roads | no link\n" in text and not "3. " in text, "in the form that the manager reads: " + text)
	is_true(text.count("```") == 2 and text.count("`") == 6, "nobody breaks out of the block")


func test_page() -> void:
	put("dmm-source.json", {"mod_id": 57})
	is_true(link.page_in(home) == 57, "the page a mod came from")
	for x in [{"mod_id": "57"}, {"mod_id": -1}, {}, [], "x"]:
		put("dmm-source.json", x)
		is_true(link.page_in(home) == 0, "no page: %s" % [x])
	is_true(link.page_in(home + "/nowhere") == 0, "no folder")
