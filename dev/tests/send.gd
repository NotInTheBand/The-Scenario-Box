extends SceneTree
# Host and players in one process, with a made-up line between them: 100 ms each way, 256 KB/s, everything arrives in order.
# How a scenario gets from a host to joining players. Needs only Godot, and says nothing about the real Steam:
#   godot --headless --no-header --path . --script dev/tests/send.gd [-- part of a test's name]

const STEP := 0.02
var box := "res://scenario_box"
var words := {}
var parcel_gd = load("res://scenario_box/send/parcel.gd")
var letters_gd = load("res://scenario_box/send/letters.gd")
var ok := 0
var bad := 0
var now := 0.0
var lines := {}        # [from, to] -> {"q": [[when, bytes]], "free": time}
var rate := 256.0 * 1024
var trip := 0.1
var cut := false
var home := ""
var checks := 0
var most_waiting := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	words = load(box + "/format/reader.gd").read_words(box + "/format/words.json")
	home = OS.get_temp_dir() + "/sending_%d" % OS.get_process_id()
	for m in get_method_list():
		if m.name.begins_with("test_") and (args.is_empty() or args[0] in m.name):
			lines = {}; now = 0.0; cut = false; rate = 256.0 * 1024; checks = 0; most_waiting = 0
			wipe(home)
			call(m.name)
	wipe(home)
	print("%d right, %d wrong" % [ok, bad])
	quit(1 if bad else 0)


func is_true(what: bool, text: String) -> void:
	if what: ok += 1
	else:
		bad += 1
		print("WRONG: ", get_stack()[1].function if get_stack().size() > 1 else "", ": ", text)


func wipe(folder: String) -> void:
	var d := DirAccess.open(folder)
	if d == null: return
	for n in d.get_files(): d.remove(n)
	for n in d.get_directories():
		if d.is_link(n): d.remove(n)
		else: wipe(folder + "/" + n)
	DirAccess.remove_absolute(folder)


func copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	var d := DirAccess.open(from)
	for n in d.get_files(): d.copy(from + "/" + n, to + "/" + n)
	for n in d.get_directories(): copy(from + "/" + n, to + "/" + n)


func store(own_home: String):
	var s = load("res://scenario_box/send/store.gd").new()
	s.parcels = parcel_gd; s.home = own_home
	return s


func open_pack(folder: String):
	var r = load(box + "/format/reader.gd").new()
	r.words_list = words
	r.open(folder)
	return r


func check(folder: String, scenario: String, absent := []) -> String:
	checks += 1
	var r = open_pack(folder)
	r.absent = absent
	var c = load(box + "/format/checker.gd").new()
	c.setup(r, func(p): return load(box + "/" + p))
	c.check()
	for f in r.found:
		if f.level == "error" and (not f.file.begins_with("scenarios/") or f.file.get_file().get_basename() == scenario):
			return "%s: %s" % [f.file, f.text]
	return "" if r.scenarios.has(scenario) else "no scenario"


func sender(from: int) -> Callable:
	return func(to: int, bytes: PackedByteArray) -> bool:
		var key := [from, to]
		var l: Dictionary = lines.get_or_add(key, {"q": [], "free": 0.0})
		l.free = maxf(l.free, now) + bytes.size() / rate
		most_waiting = maxi(most_waiting, int((l.free - now) * rate))
		if not cut: l.q.append([l.free + trip, bytes])
		return true


func giver(p: Dictionary, reader):
	var g = load("res://scenario_box/send/giver.gd").new()
	g.letters = letters_gd; g.post = sender(1)
	g.bytes_of_file = func(path): return reader.bytes(path)
	g.setup(p)
	return g


func taker(id := 2, own_home := ""):
	var t = load("res://scenario_box/send/taker.gd").new()
	t.letters = letters_gd; t.parcels = parcel_gd; t.check = check; t.post = sender(id); t.host = 1
	t.store = store(own_home if own_home != "" else home + "/player%d" % id)
	return t


func run(g, takers: Dictionary, seconds: float, until := Callable()) -> float:
	var from := now
	while now - from < seconds:
		now += STEP
		if g != null: g.tick(STEP)
		for id in takers: takers[id].tick(STEP)
		for key in lines:
			var q: Array = lines[key].q
			while not q.is_empty() and q[0][0] <= now:
				var b: PackedByteArray = q.pop_front()[1]
				if key[1] == 1 and g != null: g.hear(key[0], b)
				elif takers.has(key[1]): takers[key[1]].hear(key[0], b)
		if until.is_valid() and until.call(): break
	return now - from


# A pack like Night Bridge, with voices and pictures of made-up bytes.
func big_pack(voices: int, kb: int, version := "1.0", id := "night_bridge") -> String:
	var folder := home + "/host%s_%d/%s" % [version, voices, id]
	DirAccess.make_dir_recursive_absolute(folder.get_base_dir())
	copy("res://dev/tests/night_bridge", folder)
	var path := folder + "/scenarios/bridge.json"
	var s = JSON.parse_string(FileAccess.get_file_as_string(path))
	s["note"] = version
	var lines_: Array = s.talks.values()[0].lines
	DirAccess.make_dir_recursive_absolute(folder + "/media")
	for i in voices:
		var b := PackedByteArray(); b.resize(kb * 1024); b.fill(i + 1)
		var head := "OggS".to_ascii_buffer(); head.resize(29); head.append_array("vorbis".to_ascii_buffer()); head.append(0)
		for k in head.size(): b[k] = head[k]
		b.encode_u32(40, 44100)
		var f := FileAccess.open(folder + "/media/v%d.ogg" % i, FileAccess.WRITE); f.store_buffer(b); f.close()
		var l: Dictionary = lines_[0].duplicate(true); l["voice"] = "media/v%d.ogg" % i
		lines_.append(l)
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(s)); f.close()
	return folder


func test_small_pack() -> void:
	for n in ["cold_engine", "last_truck", "small_battles"]:
		lines = {}
		var r = open_pack(box + "/examples/" + n)
		var p: Dictionary = parcel_gd.list_of(r, r.scenarios.keys()[0])
		var g = giver(p, r)
		var t = taker()
		g.offer(2)
		run(g, {2: t}, 1.0)
		is_true(t.state == "offered" and g.guests[2].state == "asked", n + " is offered, not sent: " + t.state + t.why)
		is_true(not DirAccess.dir_exists_absolute(t._incoming()) and not DirAccess.dir_exists_absolute(t._kept()), "nothing on the disk before yes")
		t.yes()
		var took := run(g, {2: t}, 20.0, func(): return t.state != "getting")
		run(g, {2: t}, 1.0)
		is_true(t.state == "ready", n + " ready: " + t.state + " " + t.why)
		is_true(g.guests[2].state == "ready", "the host knows")
		print("  %s: %d KB, %.2f s" % [n, parcel_gd.bytes_of(p, false) / 1024, took])
		var again: Dictionary = parcel_gd.list_of(open_pack(t.folder), p.scenario)
		is_true(again.print == p.print, "the copy has the same fingerprint")
		var t2 = taker()
		t2.host = 1
		g.offer(2)
		run(g, {2: t2}, 1.0)
		is_true(t2.state == "ready", "the second time nothing is asked or sent")


func test_voices_come_later() -> void:
	var folder := big_pack(20, 300)
	var r = open_pack(folder)
	var p: Dictionary = parcel_gd.list_of(r, "bridge")
	is_true(parcel_gd.why_not(JSON.parse_string(JSON.stringify(p))) == "", "good parcel: " + parcel_gd.why_not(p))
	var g = giver(p, r); var t = taker()
	g.offer(2); run(g, {2: t}, 1.0); t.yes()
	var a := run(g, {2: t}, 60.0, func(): return t.state == "ready")
	is_true(t.state == "ready" and t.media_missing, "plays before the voices are there " + t.state + t.why)
	g.in_battle = true
	run(g, {2: t}, 3.0)
	var before: int = g.guests[2].sent
	run(g, {2: t}, 10.0)
	is_true(g.guests[2].sent == before, "no voices during a battle")
	g.in_battle = false
	var b := run(g, {2: t}, 120.0, func(): return not t.media_missing)
	is_true(not t.media_missing, "voices are there")
	is_true(most_waiting < 140 * 1024, "queue stays short: %d" % most_waiting)
	print("  6 MB of voices: playable after %.1f s, all after %.1f more; most waiting %d KB" % [a, b, most_waiting / 1024])


func test_without_voices() -> void:
	var r = open_pack(big_pack(3, 100)); var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var g = giver(p, r); var t = taker()
	g.offer(2); run(g, {2: t}, 1.0); t.yes(false); run(g, {2: t}, 10.0)
	is_true(t.state == "ready" and t.media_missing and not DirAccess.dir_exists_absolute(t.folder + "/media"), "no voices, as asked")
	t.leave(); t.host = 1; g.offer(2); run(g, {2: t}, 5.0)
	is_true(t.state == "ready" and t.media_missing and not DirAccess.dir_exists_absolute(t.folder + "/media"), "and none later without being asked")
	t.get_media(); run(g, {2: t}, 10.0)
	is_true(not t.media_missing and FileAccess.file_exists(t.folder + "/media/v2.ogg"), "until the player wants them")


func test_during_a_battle() -> void:
	var folder := big_pack(5, 300)
	var path := folder + "/text/en.json"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	for i in 700: d["filler%d" % i] = "x".repeat(400)
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	var r = open_pack(folder)
	var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var g = giver(p, r); var t = taker()
	g.in_battle = true
	g.offer(2); run(g, {2: t}, 1.0); t.yes()
	var took := run(g, {2: t}, 100.0, func(): return t.state == "ready")
	is_true(t.state == "ready", "joins during a battle " + t.why)
	var kbs: float = parcel_gd.bytes_of(p, false) / 1024.0 / took
	is_true(kbs < 36.0, "slow enough: %.0f KB/s" % kbs)
	print("  late: %d KB in %.1f s, %.0f KB/s, most waiting %d KB" % [parcel_gd.bytes_of(p, false) / 1024, took, kbs, most_waiting / 1024])


signal checked_now(outcome: String)

## A check takes as long as it needs (format/check_job.gd), and the line goes on meanwhile.
func test_check_takes_a_while() -> void:
	var r = open_pack(big_pack(4, 100))
	var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var given_up := [0]
	var slow := func(_folder, _scenario, _absent) -> String: return await checked_now
	var g = giver(p, r); var t = taker()
	t.check = slow
	t.stop_check = func() -> void: given_up[0] += 1
	g.offer(2); run(g, {2: t}, 1.0); t.yes()
	run(g, {2: t}, 10.0)
	is_true(t.state == "checking" and t.folder == "" and not DirAccess.dir_exists_absolute(t._kept()), "nothing is used before the check is done: " + t.state)
	is_true(t._early.size() > 0 and t._early_bytes <= t.MOST_EARLY, "voices that come meanwhile wait: %d bytes" % t._early_bytes)
	checked_now.emit("")
	run(g, {2: t}, 10.0)
	is_true(t.state == "ready" and not t.media_missing and t._early.is_empty() and t._tries == 0, "then all of them are taken, and none is asked for twice")
	# The player doesn't want to wait.
	t = taker(3); t.check = slow
	g.offer(3); run(g, {3: t}, 1.0); t.yes(); run(g, {3: t}, 10.0)
	t.stop_check = func() -> void: given_up[0] += 1
	var before: int = given_up[0]
	is_true(t.state == "checking", "checks again: " + t.state)
	t.no()
	is_true(t.state == "no" and given_up[0] == before + 1, "the player can stop it")
	checked_now.emit("")
	is_true(t.state == "no" and t.folder == "" and not DirAccess.dir_exists_absolute(t._kept()), "and an answer that comes late changes nothing")
	# The host picks another scenario, or the player leaves.
	t = taker(4); t.check = slow
	g.offer(4); run(g, {4: t}, 1.0); t.yes(); run(g, {4: t}, 10.0)
	is_true(t.state == "checking", "and again: " + t.state)
	t.leave()
	checked_now.emit("")
	is_true(t.state == "" and t.folder == "", "nor after the player left")
	# One that fails is thrown away.
	t = taker(5); t.check = slow
	g.offer(5); run(g, {5: t}, 1.0); t.yes(); run(g, {5: t}, 10.0)
	checked_now.emit("pack.json: wrong")
	is_true(t.state == "refused" and t.folder == "" and not DirAccess.dir_exists_absolute(t._incoming()), "one with mistakes is refused and deleted")


func test_five_players() -> void:
	var r = open_pack(big_pack(10, 200))
	var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var g = giver(p, r); var ts := {}
	for id in [2, 3, 4, 5, 6]:
		ts[id] = taker(id); g.offer(id)
	run(g, ts, 1.0)
	for id in ts: ts[id].yes()
	var took := run(g, ts, 120.0, func(): return ts.values().all(func(t): return t.state == "ready" and not t.media_missing))
	is_true(ts.values().all(func(t): return t.state == "ready" and not t.media_missing), "all five")
	print("  five players, 2 MB each: %.1f s" % took)


func test_line_breaks_and_resumes() -> void:
	var r = open_pack(big_pack(4, 300))
	var p: Dictionary = parcel_gd.list_of(r, "bridge")
	# The largest case: data itself is long.
	var g = giver(p, r); var t = taker()
	g.offer(2); run(g, {2: t}, 1.0); t.yes()
	run(g, {2: t}, 0.25)
	cut = true
	run(g, {2: t}, 5.0)
	cut = false
	run(g, {2: t}, 40.0, func(): return t.state == "ready")
	is_true(t.state == "ready", "goes on after a break: " + t.state + " " + t.why)
	var t3 = taker(3); g.offer(3); run(g, {3: t3}, 1.0); t3.yes()
	run(null, {3: t3}, 200.0)
	is_true(t3.state == "lost", "gives up when the host is gone: " + t3.state)


# What was on its way when a connection broke off doesn't come any more, although both are there again.
func test_lost_on_the_way() -> void:
	var folder := big_pack(3, 200, "5.0"); var r = open_pack(folder)
	var g = giver(parcel_gd.list_of(r, "bridge"), r); var t = taker(31)
	g.offer(31); cut = true; run(g, {31: t}, 3.0); cut = false
	run(g, {31: t}, 30.0)
	is_true(t.state == "offered", "an offer that got lost comes again: \"%s\"" % t.state)
	t.yes(true); run(g, {31: t}, 60.0, func(): return t.state == "ready")
	is_true(t.media_missing and not t._wanted.is_empty(), "ready, and the voices are on their way")
	cut = true; run(g, {31: t}, 5.0); cut = false
	run(g, {31: t}, 60.0)
	is_true(not t.media_missing, "they go on")
	folder = big_pack(3, 200, "5.1"); r = open_pack(folder); g = giver(parcel_gd.list_of(r, "bridge"), r); t = taker(32); g.offer(32)
	run(g, {32: t}, 5.0, func(): return t.state == "offered"); t.yes(true); run(g, {32: t}, 60.0, func(): return t.state == "ready")
	cut = true; run(g, {32: t}, 200.0); cut = false
	is_true(t.state == "ready" and t.media_missing and t._wanted.is_empty(), "without an answer the match still goes, and the voices can be asked for: " + t.state)
	t.get_media(); run(g, {32: t}, 30.0)
	is_true(not t.media_missing, "which works")


func test_host_changes_it() -> void:
	var r = open_pack(big_pack(3, 100, "1.0")); var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var r2 = open_pack(big_pack(3, 100, "1.1")); var p2: Dictionary = parcel_gd.list_of(r2, "bridge")
	is_true(p.print != p2.print, "another fingerprint")
	var g = giver(p, r); var t = taker()
	g.offer(2); run(g, {2: t}, 4.0); t.yes(); run(g, {2: t}, 10.0)
	var first: String = t.folder
	g.bytes_of_file = func(path): return r2.bytes(path)
	g.setup(p2)
	run(g, {2: t}, 10.0)
	is_true(t.state == "ready" and t.folder != first, "one yes is enough for this pack in this lobby: " + t.state)
	is_true(DirAccess.dir_exists_absolute(first), "the older copy is still there")
	t.leave(); t.host = 1; g.offer(2); run(g, {2: t}, 4.0)
	is_true(t.state == "ready", "known afterwards: %s %s" % [t.state, t.why])
	# Somebody changes the received copy: it is fetched anew, and only after a yes.
	var f := FileAccess.open(t.folder + "/scenarios/bridge.json", FileAccess.READ_WRITE); f.seek_end(); f.store_string(" "); f.close()
	t.leave(); t.host = 1; g.offer(2); run(g, {2: t}, 4.0)
	is_true(t.state == "offered", "a changed copy doesn't count: " + t.state)
	t.no(); run(g, {2: t}, 4.0)
	is_true(t.state == "no" and g.guests[2].state == "no", "no is no")


# "Get", then "Not now": the first word doesn't count any longer, whatever the host offers next.
func test_no_takes_back_the_yes() -> void:
	var r = open_pack(big_pack(3, 100, "3.0")); var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var r2 = open_pack(big_pack(3, 100, "3.1")); var p2: Dictionary = parcel_gd.list_of(r2, "bridge")
	var g = giver(p, r); var t = taker()
	g.offer(2); run(g, {2: t}, 4.0); t.yes(); rate = 2048.0; run(g, {2: t}, 1.0)
	is_true(t.state == "getting", "on its way: " + t.state)
	t.no(); rate = 256.0 * 1024; lines = {}; run(g, {2: t}, 4.0)
	g.offer(2); run(g, {2: t}, 4.0)
	is_true(t.state == "offered", "the same one is asked about: " + t.state)
	g.bytes_of_file = func(path): return r2.bytes(path)
	t.no(); g.setup(p2); run(g, {2: t}, 4.0)
	is_true(t.state == "offered" and not DirAccess.dir_exists_absolute(t._incoming()), "a changed one, too: " + t.state)
	t.yes(); run(g, {2: t}, 10.0)
	is_true(t.state == "ready", "and a new yes counts: %s %s" % [t.state, t.why])


# A host may not keep the player's computer busy with offer after offer.
func test_too_many_offers() -> void:
	var a = open_pack(big_pack(1, 10, "8.0")); var b = open_pack(big_pack(1, 10, "8.1"))
	var offers := []
	for r in [a, b]:
		var p: Dictionary = parcel_gd.list_of(r, "bridge")
		offers.append(letters_gd.text({"m": "offer", "print": p.print, "parcel": p}))
	var t = taker(); var asked := [0]
	var have := func() -> Dictionary: asked[0] += 1; return {}
	for k in 600:
		t.hear(1, offers[k % 2], have); t.tick(0.02)
	is_true(asked[0] >= 4 and asked[0] <= 5, "looked at %d of 600 offers in 12 seconds" % asked[0])
	run(null, {2: t}, 4.0)
	is_true(t.parcel.print == letters_gd.read(offers[1]).print, "the newest one counts in the end")


func test_nasty_lists() -> void:
	var r = open_pack("res://dev/tests/night_bridge"); var good: Dictionary = JSON.parse_string(JSON.stringify(parcel_gd.list_of(r, "bridge")))
	is_true(parcel_gd.why_not(good) == "", "the good one")
	var h := "0".repeat(64)
	for path in ["../x.json", "text/../../x.json", "/etc/x.json", "C:/x.json", "\\\\server\\x.json", "text\\x.json", "text/con.json", "text/NUL.json", "text/com1.json", "scripts/x.json",
			"main.gd", "media/x.gd", "media/x.tres", "media/x.pck", "media/x.ogg.gd", "media/.ogg", "media/a /b.ogg", "media/a./b.ogg", "media/x.png\n.gd", "media/x.ogg\n", "text/x:y.json", "mod.json", "dry/x.json",
			"text/" + "a".repeat(200) + ".json", "text/x.JSON", "", "media/aux.b.ogg", "media/ü.ogg", "media/a/b/c/d/e.ogg", "TEXT/en.json", "text/EN.json", "user://x.json", "res://x.json"]:
		var p := good.duplicate(true)
		p.files.append([path, 10.0, h]); p.print = parcel_gd.fingerprint(p)
		is_true(parcel_gd.why_not(p) != "", "refused: " + JSON.stringify(path))
	var tries := {"id": ["../x", "con", 5, null, "a/b", "a\n", "x".repeat(60)], "title": [5, null, "x".repeat(100)], "print": ["x", null, h], "files": [null, {}, [1], [[1, 2, 3]], []], "needs": [null, ["../x"], [1]], "version": ["x\n", 3, null], "scenario": ["none", null], "parcel": [2, "1", null]}
	for key in tries:
		for v in tries[key]:
			var p := good.duplicate(true); p[key] = v
			is_true(parcel_gd.why_not(p) != "", "refused: %s = %s" % [key, str(v).left(30)])
	for size in [0, -1, 1.5, 1e18, INF, NAN, 3 * 1024 * 1024]:
		var p := good.duplicate(true); p.files[0][1] = size
		is_true(parcel_gd.why_not(p) != "", "size %s" % size)
	var many := good.duplicate(true)
	for i in 600: many.files.append(["media/f%d.png" % i, 10.0, h])
	is_true(parcel_gd.why_not(many) != "", "too many files")
	var heavy := good.duplicate(true)
	for i in 6: heavy.files.append(["media/f%d.ogg" % i, 12.0 * 1024 * 1024, h])
	is_true(parcel_gd.why_not(heavy) == "it is too large", "too heavy")
	is_true(parcel_gd.shown("a\u202eb\nc\u0007[b]d", 80) == "abc[b]d", "text is cleaned, codes stay visible as text")
	is_true(parcel_gd.shown("\u3164\u2800\u2003\u061c", 80) == "" and parcel_gd.shown("Bo\u3000B", 80) == "Bo B", "a name can't look like nothing")
	is_true(parcel_gd.shown("e\u0301" + "\u0302".repeat(30) + "x", 80) == "e\u0301\u0302x", "nor cover the lines above")


func test_yes_counts_for_what_was_on_the_screen() -> void:
	var r = open_pack(big_pack(2, 20)); var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var g = giver(p, r); var t = taker()
	g.offer(2); run(g, {2: t}, 1.0)
	t.yes(true, "0".repeat(64))
	is_true(t.state == "offered" and t._yes.is_empty(), "a yes to an offer from before counts for nothing: " + t.state)
	t.yes(true, t.parcel.print)
	is_true(t.state == "getting", "a yes to this one does: " + t.state)
	run(g, {2: t}, 5.0)


func test_nasty_host() -> void:
	var r = open_pack(big_pack(1, 50)); var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var wire := func(t, d: PackedByteArray, from := 1): t.hear(from, d)
	# Pieces nobody asked for, before and after the offer, and from somebody else.
	var t = taker()
	wire.call(t, letters_gd.piece(1, 0, 0, "x".to_utf8_buffer()))
	wire.call(t, letters_gd.text({"m": "offer", "parcel": p}), 9)
	is_true(t.state == "", "only the lobby's owner is heard")
	wire.call(t, letters_gd.text({"m": "offer", "parcel": p}))
	wire.call(t, letters_gd.piece(1, 0, 0, "x".to_utf8_buffer()))
	is_true(t.state == "offered" and not DirAccess.dir_exists_absolute(t.home), "nothing is saved before yes")
	# Other bytes than promised.
	t.yes()
	var i: int = t._wanted[0]
	var b := PackedByteArray(); b.resize(int(p.files[i][1])); b.fill(65)
	for at in range(0, b.size(), 16384): wire.call(t, letters_gd.piece(t._ask_number, i, at, b.slice(at, at + 16384)))
	is_true(t.state == "refused" and not DirAccess.dir_exists_absolute(t._incoming()), "wrong bytes: " + t.why)
	# Longer than promised.
	t = taker(); wire.call(t, letters_gd.text({"m": "offer", "parcel": p})); t.yes()
	i = t._wanted[0]
	for k in 100:
		if t.state == "getting": wire.call(t, letters_gd.piece(t._ask_number, i, t._at, b.slice(0, 16384) if b.size() >= 16384 else b + b))
	is_true(t.state == "refused", "too long: " + t.why)
	# A scenario with a mistake in it.
	var folder := big_pack(0, 0, "9.9")
	var path := folder + "/scenarios/bridge.json"
	var s = JSON.parse_string(FileAccess.get_file_as_string(path)); s.groups.values()[0]["units"] = ["death_star"]
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(s)); f.close()
	var r2 = open_pack(folder); var p2: Dictionary = parcel_gd.list_of(r2, "bridge")
	var g = giver(p2, r2); t = taker(); g.offer(2); run(g, {2: t}, 1.0); t.yes(); run(g, {2: t}, 5.0)
	is_true(t.state == "refused" and g.guests[2].state == "refused" and not DirAccess.dir_exists_absolute(t._kept()), "the player's own checker decides: " + t.why)
	# A program that calls itself a voice.
	folder = big_pack(1, 5, "8.8"); f = FileAccess.open(folder + "/media/v0.ogg", FileAccess.READ_WRITE); f.store_string("MZ\u0001\u0001"); f.close()
	r2 = open_pack(folder); p2 = parcel_gd.list_of(r2, "bridge"); g = giver(p2, r2); t = taker(); g.offer(2); run(g, {2: t}, 1.0); t.yes(); run(g, {2: t}, 5.0)
	is_true(t.state == "ready" and t.media_missing and not FileAccess.file_exists(t.folder + "/media/v0.ogg"), "a false voice is left out, the match goes on: " + t.state)
	# A picture that says it is enormous.
	is_true(not _picture_ok(t, 20000, 10) and not _picture_ok(t, 0, 10) and not _picture_ok(t, 0xffffffff, 1) and _picture_ok(t, 800, 600), "size of pictures")
	# Noise.
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	t = taker(); g.offer(2)
	for k in 3000:
		var n := PackedByteArray(); n.resize(rng.randi_range(0, 60))
		for m in n.size(): n[m] = rng.randi() % 256
		if n.size() > 0: n[0] = rng.randi_range(0, 3)
		t.hear(1, n); g.hear(2, n)
	is_true(t.state == "", "noise changes nothing")
	var odd: Dictionary = letters_gd.read(letters_gd.text({"m": "x", "title": "Brücke 橋 🌉"}))
	is_true(odd.get("title") == "Brücke 橋 🌉", "every language gets through: %s" % str(odd))
	is_true(letters_gd.read(("\u0001" + "[".repeat(100000)).to_utf8_buffer()) == {}, "deep nesting")
	is_true(letters_gd.read(letters_gd.text({"m": "x", "a": "y".repeat(200000)})) == {}, "too long a message")
	is_true(letters_gd.read(("\u0001" + '{"m":"x","a":"' + "]".repeat(900) + '","b":' + "[".repeat(900) + "]".repeat(900) + "}").to_utf8_buffer()) == {}, "deep nesting behind brackets in a text")
	is_true(letters_gd.read(letters_gd.text({"m": "x", "a": "[[[[[[[[[[\\\"[[[[[[[[["})).get("a", "").length() == 21, "brackets in a text are only letters")
	# A list with more in it than belongs there.
	var more: Dictionary = p.duplicate(true); more["extra"] = "x".repeat(1000)
	t = taker(); wire.call(t, letters_gd.text({"m": "offer", "parcel": more}))
	is_true(t.state == "offered" and not t.parcel.has("extra"), "what doesn't belong in the list is left out")


func test_own_pack_with_a_mistake() -> void:
	var folder := big_pack(1, 5)
	var path := folder + "/scenarios/bridge.json"
	var s = JSON.parse_string(FileAccess.get_file_as_string(path)); s.groups.values()[0]["units"] = ["death_star"]
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(s)); f.close()
	var p: Dictionary = parcel_gd.list_of(open_pack(folder), "bridge")
	var t = taker(); t.hear(1, letters_gd.text({"m": "offer", "parcel": p}), func(): return {p.print: folder})
	is_true(t.state == "offered", "a pack of one's own that the checker refuses isn't ready: " + t.state)


func test_nasty_player() -> void:
	var r = open_pack(big_pack(1, 50)); var p: Dictionary = parcel_gd.list_of(r, "bridge")
	var g = giver(p, r); g.offer(2)
	var whole := 0
	for f in p.files: whole += f[1]
	for files in [null, "x", [-1], [999], [1.5], [0, 0], ["../../x"], range(1000)]:
		g.hear(2, letters_gd.text({"m": "want", "print": p.print, "ask": 1, "files": files}))
		is_true(g.guests[2].queue.is_empty(), "refused: %s" % str(files).left(20))
	g.hear(7, letters_gd.text({"m": "want", "print": p.print, "ask": 1, "files": [0]}))
	is_true(not g.guests.has(7), "a stranger gets nothing")
	var all := range(p.files.size())
	for k in range(1, 20):
		g.hear(2, letters_gd.text({"m": "want", "print": p.print, "ask": k, "files": all}))
	is_true(g.guests[2].fetched <= whole * 3, "at most three times")
	g.hear(2, letters_gd.text({"m": "got", "print": p.print, "ask": g.guests[2].ask, "bytes": 1e12}))
	is_true(g.guests[2].got == 0, "can't claim more than was sent")
	run(g, {}, 5.0)
	is_true(g.guests[2].sent <= g.WINDOW + 16384, "who doesn't answer gets no more than the window: %d" % g.guests[2].sent)


func test_largest() -> void:
	# What the largest parcel costs in time on this computer, in one go.
	var folder := big_pack(8, 4000)
	var r = open_pack(folder)
	var a := Time.get_ticks_msec(); var p: Dictionary = parcel_gd.list_of(r, "bridge"); var b := Time.get_ticks_msec()
	var j := JSON.stringify(p); parcel_gd.why_not(JSON.parse_string(j)); var c := Time.get_ticks_msec()
	check(folder, "bridge"); var d := Time.get_ticks_msec()
	print("  %d MB: list %d ms, judging it %d ms, checker %d ms" % [parcel_gd.bytes_of(p, true) >> 20, b - a, c - b, d - c])
	var g = giver(p, r); var t = taker(); g.offer(2); run(g, {2: t}, 1.0); t.yes()
	var worst := 0
	var from := now
	while (t.state != "ready" or t.media_missing) and now - from < 400.0:
		var m := Time.get_ticks_usec(); run(g, {2: t}, STEP * 0.9); worst = maxi(worst, Time.get_ticks_usec() - m)
	is_true(t.state == "ready" and not t.media_missing, "largest arrives " + t.state + t.why)
	print("  arrives in %.0f s; longest single step %.1f ms" % [now - from, worst / 1000.0])


func _picture_ok(t, wide: int, high: int) -> bool:
	var b := PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13]); b.append_array("IHDR".to_ascii_buffer())
	for n in [wide, high]:
		for k in [24, 16, 8, 0]: b.append((n >> k) & 255)
	b.resize(60)
	var f := FileAccess.open(home + "/p.bin", FileAccess.WRITE); f.store_buffer(b); f.close()
	return t._looks_right(home + "/p.bin", "png")



# One made-up Steam for each computer. `net` joins them.
class FakeSteam extends Object:
	signal network_connection_status_changed(handle, info, old)
	var me := 0
	var net := {}            # id -> FakeSteam
	var calls := []
	var ends := {}           # handle -> {"to", "handle", "state", "box", "listen"}
	var listens := {}
	var flags := 16
	var next := 100
	func createListenSocketP2P(port: int, options: Dictionary): calls.append(["listen", options]); next += 1; listens[port] = next; return next
	func closeListenSocket(_h): listens = {}
	func connectP2P(id: int, port: int, options: Dictionary):
		calls.append(["connect", options]); next += 1; ends[next] = {"to": id, "handle": 0, "state": 1, "box": [], "listen": 0}
		var there = net.get(id)
		if there != null and there.listens.has(port):
			there.next += 1; ends[next].handle = there.next
			there.ends[there.next] = {"to": me, "handle": next, "state": 1, "box": [], "listen": there.listens[port]}
			there.network_connection_status_changed.emit(there.next, there.getConnectionInfo(there.next), 0)
		return next
	func acceptConnection(h): ends[h].state = 3; net[ends[h].to].ends[ends[h].handle].state = 3; return 1
	func closeConnection(h, _a, _b, _c):
		if ends.has(h) and ends[h].handle != 0 and net[ends[h].to].ends.has(ends[h].handle): net[ends[h].to].ends[ends[h].handle].state = 4
		ends.erase(h)
	func getConnectionInfo(h): return {"identity": ends[h].to, "connection_state": ends[h].state, "listen_socket": ends[h].listen, "info_flags": flags} if ends.has(h) else {}
	func sendMessageToConnection(h, bytes, _f): net[ends[h].to].ends[ends[h].handle].box.append({"payload": bytes, "identity": 5}); return {"result": 1}
	func receiveMessagesOnConnection(h, most): var b: Array = ends[h].box.slice(0, most); ends[h].box = ends[h].box.slice(most); return b


func test_steam_line() -> void:
	var gd = load("res://scenario_box/send/steam_line.gd")
	is_true(gd.missing(null) == ["Steam"] and gd.missing(self).size() == 9, "says what is missing")
	var a := FakeSteam.new(); var b := FakeSteam.new(); var c := FakeSteam.new()
	a.me = 76561190000000001; b.me = 76561190000000002; c.me = 76561190000000003
	var net := {a.me: a, b.me: b, c.me: c}
	for s in net.values(): s.net = net
	is_true(gd.missing(a).is_empty(), "nothing missing")
	var host = gd.new(); var guest = gd.new(); var stranger = gd.new(); var at_host := []; var at_guest := []
	host.may_talk = func(id): return id == b.me
	guest.may_talk = func(id): return id == a.me
	stranger.may_talk = func(_id): return true
	host.heard = func(from, bytes): at_host.append([from, bytes])
	guest.heard = func(from, bytes): at_guest.append([from, bytes])
	guest.open(b, true); host.open(a, false); stranger.open(c, false)
	host.call_player(c.me); host.call_player(b.me); stranger.call_player(b.me)
	for k in 5: host.tick(0.1); guest.tick(0.1); stranger.tick(0.1)
	is_true(a.calls == [["connect", {104: 0}]] and b.calls == [["listen", {104: 0}]], "both ends ask for relays only, and the host calls nobody else")
	var x := PackedByteArray([1, 2])
	is_true(host.post(b.me, x) and guest.post(a.me, x) and not host.post(c.me, x) and not stranger.post(b.me, x), "only the two can talk")
	host.tick(0.1); guest.tick(0.1)
	is_true(at_host == [[b.me, x]] and at_guest == [[a.me, x]], "arrives, with the right sender: %s %s" % [at_host, at_guest])
	b.network_connection_status_changed.emit(7, {"identity": a.me, "listen_socket": 3, "connection_state": 1}, 0)
	is_true(guest._lines[a.me].handle != 7, "a connection of the game isn't touched")
	a.flags = 0; host.tick(0.1)
	is_true(not host.post(b.me, x), "nothing goes over a line that isn't relayed")
	a.flags = 16; host.tick(0.1)
	guest.leave(a.me); host.tick(0.1)
	is_true(not host.post(b.me, x), "hung up")
	for k in 60: host.tick(0.1); guest.tick(0.1)
	is_true(host.post(b.me, x), "the host calls again")
	host.close(); guest.close(); stranger.close()
	is_true(a.ends.is_empty() and a.network_connection_status_changed.get_connections().is_empty(), "all closed")
	for s in net.values(): s.free()


func received(s, id: String, days_ago: int, kb := 10) -> String:
	var p := {"parcel": 1, "id": id, "scenario": "bridge", "title": id, "version": "1", "needs": [], "files": [
		["pack.json", 10, "a".repeat(64)], ["scenarios/bridge.json", kb * 1024 % 2000000 + 1, id.sha256_text()]]}
	for i in kb / 4096: p.files.append(["media/v%d.ogg" % i, 4 * 1024 * 1024, "b".repeat(64)])
	p["print"] = parcel_gd.fingerprint(p)
	var key: String = p.print.left(16)
	put(s.home + "/received/%s/%s/pack.json" % [key, id], "{}")
	put(s.home + "/received/%s/%s/scenarios/bridge.json" % [key, id], "{}")
	s.came(p)
	s._change(key, "came", s._now() - days_ago * 86400)
	return key


func put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(text); f.close()


func test_store() -> void:
	var s = store(home + "/shelf")
	is_true(s.list().is_empty() and s.clean_up().is_empty(), "nothing there yet")
	var fresh := received(s, "fresh", 1); var old := received(s, "old", 31); var kept := received(s, "kept", 90); var again := received(s, "again", 40); var busy := received(s, "busy", 50)
	s.keep(kept, true); s.played(again)
	put(home + "/shelf/mine/me/pack.json", "{}"); put(home + "/shelf/received/other/x.json", "{}"); put(home + "/outside/a.json", "{}")
	is_true(s.list().map(func(e): return e.id) == ["again", "fresh", "old", "busy", "kept"], "newest first: %s" % [s.list().map(func(e): return e.id)])
	is_true(s.clean_up([busy]) == ["old"], "only the old one goes")
	is_true(s.list().size() == 4 and not DirAccess.dir_exists_absolute(home + "/shelf/received/" + old), "gone from the disk")
	is_true(FileAccess.file_exists(home + "/shelf/mine/me/pack.json") and FileAccess.file_exists(home + "/shelf/received/other/x.json"), "what isn't ours stays")
	var note := home + "/shelf/received/%s/parcel.json" % fresh
	var p: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(note)).parcel
	s.keep(fresh, true); s.came(p)
	is_true(s.list().filter(func(e): return e.key == fresh)[0].keep, "still kept when it comes again")
	for bad_note in ["", "{", "[]", "{\"parcel\": 5}", FileAccess.get_file_as_string(home + "/shelf/received/%s/parcel.json" % kept)]:
		put(note, bad_note)
		is_true(s.list().size() == 3 and s.clean_up([busy]).is_empty(), "a damaged note isn't shown and does no harm")
	var link := DirAccess.open(home + "/shelf/received/" + kept)
	link.create_link(home + "/outside", "kept/way_out")
	s.delete(kept); s.delete("../../outside"); s.throw_away(s.home, home + "/outside"); s.throw_away(s.home, s.home + "/received/../../outside")
	is_true(FileAccess.file_exists(home + "/outside/a.json") and not DirAccess.dir_exists_absolute(home + "/shelf/received/" + kept), "a link isn't followed")
	DirAccess.open(home + "/shelf/received").create_link(home + "/outside", "0123456789abcdef")
	s.delete("0123456789abcdef")
	is_true(FileAccess.file_exists(home + "/outside/a.json") and not DirAccess.open(home + "/shelf/received").is_link("0123456789abcdef"), "nor one in place of a pack")
	put(home + "/shelf/incoming/00112233445566ff/x/pack.json", "{}"); put(home + "/shelf/incoming/abc.part", "")
	s.clean_up()
	is_true(FileAccess.file_exists(home + "/shelf/incoming/abc.part") and DirAccess.dir_exists_absolute(home + "/shelf/incoming/00112233445566ff"), "what is still coming stays for a day")
	s.delete_all()
	is_true(s.list().is_empty(), "all gone")


func test_store_too_much() -> void:
	var s = store(home + "/shelf")
	for i in 20: received(s, "p%d" % i, i, 30 * 1024)
	var gone: Array = s.clean_up()
	var left := 0
	for e in s.list(): left += e.bytes
	is_true(left <= s.MOST_BYTES and left > s.MOST_BYTES - 40 * 1024 * 1024 and gone.has("p19") and not gone.has("p0"), "oldest first until it fits: %d MB, %s" % [left / 1048576, gone])


func test_sending_no_and_too_large() -> void:
	var folder := big_pack(2, 60, "7.1")
	var r = open_pack(folder)
	is_true(parcel_gd.why_not_send(r, parcel_gd.list_of(r, "bridge")) == "", "may be sent")
	is_true(told(folder).is_empty(), "no warning: %s" % [told(folder)])
	var pack: Dictionary = r.pack.duplicate(true)
	for answer in ["no", "yes", "maybe", 5]:
		pack["sending"] = answer
		put(folder + "/pack.json", JSON.stringify(pack))
		r = open_pack(folder)
		is_true((parcel_gd.why_not_send(r, parcel_gd.list_of(r, "bridge")) == "") == (not answer is String or answer != "no"), "sending %s" % answer)
		is_true((not check(folder, "bridge").begins_with("pack.json")) == (answer is String and answer != "maybe"), "the checker on %s: %s" % [answer, check(folder, "bridge")])
	var c = load(box + "/format/checker.gd")
	is_true([c.SEND_DATA_FILES, c.SEND_MEDIA_FILES, c.SEND_DATA, c.SEND_MEDIA, c.SEND_EACH] == [parcel_gd.MOST_DATA_FILES, parcel_gd.MOST_MEDIA_FILES, parcel_gd.MOST_DATA, parcel_gd.MOST_MEDIA, parcel_gd.MOST_OF], "checker and sending have the same limits")
	folder = big_pack(6, 12000, "7.2")
	r = open_pack(folder)
	is_true(told(folder).size() == 1 and "70.3 MB of voices" in told(folder)[0], "too much is a warning: %s" % [told(folder)])
	var p: Dictionary = parcel_gd.list_of(r, "bridge")
	is_true(parcel_gd.why_not_send(r, p) == "" and parcel_gd.left_out(r, "bridge") == ["media/v0.ogg"] and p.files.filter(func(f): return f[0].begins_with("media/")).size() == 5, "it goes out without as many as don't fit: %s" % [parcel_gd.left_out(r, "bridge")])
	folder = big_pack(1, 13000, "7.3")
	is_true(told(folder).size() == 1 and "media/v0.ogg has 12.7 MB" in told(folder)[0], "one that is too large: %s" % [told(folder)])
	r = open_pack(folder); p = parcel_gd.list_of(r, "bridge")
	is_true(parcel_gd.why_not_send(r, p) == "" and parcel_gd.left_out(r, "bridge") == ["media/v0.ogg"] and not p.files.any(func(f): return f[0].begins_with("media/")), "it stays at home, and the scenario goes out")


func told(folder: String) -> Array:
	var r = open_pack(folder)
	var c = load(box + "/format/checker.gd").new()
	c.setup(r, func(p): return load(box + "/" + p))
	c.check()
	return r.found.filter(func(f): return "to joining players" in f.text and f.level == "warning").map(func(f): return f.text)


# What came from a host stands on the page like any other scenario, also while its voices are missing.
func test_on_the_page() -> void:
	var folder := big_pack(2, 60, "7.4")
	var r = open_pack(folder)
	var g = giver(parcel_gd.list_of(r, "bridge"), r); var t = taker()
	g.offer(2)
	run(g, {2: t}, 3.0)
	t.yes(false)
	run(g, {2: t}, 10.0)
	var lib = load(box + "/format/library.gd").new()
	lib.load_part = func(p): return load(box + "/" + p)
	lib.words_list = words; lib.progress_file = home + "/progress.json"
	var got: Array = lib.entries(t.store.list(), [])
	var e: Array = got.filter(func(x): return x.scenario == "bridge")
	is_true(t.state == "ready" and e.size() == 1 and not e[0].problems.any(func(x): return "media" in x or "sound" in x), "shown without its voices: %s" % [got])
	t.store.keep(t.store.list()[0].key, true)
	t.leave(); t.host = 1; g.offer(2)
	run(g, {2: t}, 3.0)
	is_true(t.state == "ready" and t.store.list()[0].keep, "the second time without a question")


func test_music_goes_along() -> void:
	var r = open_pack(box + "/../test_scenarios/test_range")
	var paths: Array = parcel_gd.list_of(r, "sound_check").files.map(func(f): return f[0])
	is_true(["calm.ogg", "tense.ogg", "low.ogg", "high.ogg", "low.png", "high.png"].all(func(f): return "media/" + f in paths), "music, voices and faces: %s" % [paths])
	is_true(not parcel_gd.list_of(r, r.scenarios.keys().filter(func(n): return n != "sound_check")[0]).files.any(func(f): return f[0].begins_with("media/")), "but only with the scenario that has them")


func test_media_elsewhere() -> void:
	var folder := big_pack(1, 20, "7.5")
	DirAccess.rename_absolute(folder + "/media/v0.ogg", folder + "/v0.ogg")
	var path := folder + "/scenarios/bridge.json"
	put(path, FileAccess.get_file_as_string(path).replace("media/v0.ogg", "v0.ogg"))
	var r = open_pack(folder)
	is_true(parcel_gd.why_not_send(r, parcel_gd.list_of(r, "bridge")) == "v0.ogg isn't in the folder \"media\"", "the host hears it before anybody fetches it: %s" % parcel_gd.why_not_send(r, parcel_gd.list_of(r, "bridge")))
	is_true(told(folder).size() == 1, "and its maker: %s" % [told(folder)])
