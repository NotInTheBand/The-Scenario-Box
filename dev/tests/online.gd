extends SceneTree
# What happens in a lobby of ours, with several computers in one process, a made-up lobby and a made-up Steam between them.
# Needs only Godot, and says nothing about the real Steam or the game. The lobby part itself (game/lobby.gd) needs the game
# or a stand-in, so it isn't tried here:
#   godot --headless --no-header --path . --script dev/tests/online.gd [-- part of a test's name]

const STEP := 0.05
const HOST := 76561190000000001
var words := {}
var home := ""
var ok := 0
var bad := 0
var all := {}          # id -> Computer
var meeting: Meeting
var steams := {}       # id -> FakeSteam


func _init() -> void:
	words = part("format/reader.gd").read_words("res://scenario_box/format/words.json")
	home = OS.get_temp_dir() + "/online_%d" % OS.get_process_id()
	var args := OS.get_cmdline_user_args()
	for m in get_method_list():
		if m.name.begins_with("test_") and (args.is_empty() or args[0] in m.name):
			wipe(home)
			meeting = Meeting.new()
			all = {}
			call(m.name)
			for c in all.values():
				c.room.leave()
			for s in steams.values():
				s.free()
			steams = {}
	wipe(home)
	print("%d right, %d wrong" % [ok, bad])
	quit(1 if bad else 0)


func part(path: String): return load("res://scenario_box/" + path)


func is_true(what: bool, text: String) -> void:
	if what: ok += 1
	else:
		bad += 1
		print("WRONG: ", get_stack()[1].function if get_stack().size() > 1 else "", ": ", text)


func wipe(folder: String) -> void:
	var d := DirAccess.open(folder)
	if d == null: return
	for n in d.get_files(): d.remove(n)
	for n in d.get_directories(): wipe(folder + "/" + n)
	DirAccess.remove_absolute(folder)


func put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(text); f.close()


func copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	var d := DirAccess.open(from)
	for n in d.get_files(): d.copy(from + "/" + n, to + "/" + n)
	for n in d.get_directories(): copy(from + "/" + n, to + "/" + n)


# --- Made up ------------------------------------------------------------------------------------------------

## What everybody in the lobby sees.
class Meeting:
	var data := {}
	var members := {}            # id -> {"name", "seat", "marks", "ready"}
	var owner := 0
	var lines := []
	var state := "open"
	var out := []                # ids that the game doesn't let in


## game/lobby.gd as the room knows it.
class FakeLobby:
	signal changed
	var m: Meeting
	var my := 0
	var api
	var writes := 0
	func me(): return my
	func host(): return m.owner
	func i_am_host(): return my == m.owner
	func people(): return m.members.keys().map(func(id): return {"id": id, "name": m.members[id].name, "seat": m.members[id].seat, "ready": m.members[id].ready})
	func lets_in(id): return m.members.has(id) and not id in m.out
	func at_the_door(): return my in m.out
	## Steam brings news late, and only the newest version of each player's marks: [shortest, longest] seconds between two looks.
	var slow := []
	var _old := {}               # id -> marks as they were seen last
	var _news := {}              # id -> seconds until they are seen anew
	func pass_time(seconds):
		for id in m.members if not slow.is_empty() else {}:
			_news[id] = _news.get(id, 0.0) - seconds
			if _news[id] <= 0.0:
				_news[id] = randf_range(slow[0], slow[1])
				_old[id] = m.members[id].marks.duplicate()
	func mark(key): return m.data.get(key, "")
	func set_mark(key, value):
		if i_am_host(): m.data[key] = value
	func mark_of(id, key): return (_old.get(id, {}) if not slow.is_empty() and id != my else m.members.get(id, {}).get("marks", {})).get(key, "")
	func set_my_mark(key, value):
		if not m.members.has(my): return
		if mark_of(my, key) != value: writes += 1
		m.members[my].marks[key] = value
	func seats(): return ["w1", "w2", "w3", "e1", "e2", "e3"]
	func take_seat(seat):
		if not m.members.values().any(func(p): return p.seat == seat): m.members[my].seat = seat
	var removes := []
	func can_go_in(): return not i_am_host() and lets_in(my) and m.state in ["ready", "playing"]
	func can_remove(): return i_am_host() and m.state == "open"
	func remove(id): removes.append(id); m.members.erase(id); return ""
	func set_ready(yes): m.members[my].ready = yes
	func lines(): return m.lines
	func say(text): m.lines.append([m.members[my].name, text])
	func state(): return m.state
	func same_game(): return true
	func still_ours(): return true
	func steam(): return api
	var places := 0
	func open(marks, places_): m.data = marks; m.owner = my; places = places_
	func set_places(places_): places = places_
	var waited := -1
	var team_for := Callable()
	var sides := 0
	func start_match(others, team_for_, sides_ := 2): sides = sides_; waited = others; team_for = team_for_; m.state = "starting"; return ""
	func reopen(): m.state = "open"


class FakeSteam extends Object:
	signal network_connection_status_changed(handle, info, old)
	var me := 0
	var net := {}
	var ends := {}
	var listens := {}
	var next := 100
	var sent := {}           # to -> bytes
	func createListenSocketP2P(port: int, _options: Dictionary): next += 1; listens[port] = next; return next
	func closeListenSocket(_h): listens = {}
	func connectP2P(id: int, port: int, _options: Dictionary):
		next += 1; ends[next] = {"to": id, "handle": 0, "state": 1, "box": [], "listen": 0}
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
	func getConnectionInfo(h): return {"identity": ends[h].to, "connection_state": ends[h].state, "listen_socket": ends[h].listen, "info_flags": 16} if ends.has(h) else {}
	func sendMessageToConnection(h, bytes, _f): sent[ends[h].to] = sent.get(ends[h].to, 0) + bytes.size(); net[ends[h].to].ends[ends[h].handle].box.append({"payload": bytes}); return {"result": 1}
	func receiveMessagesOnConnection(h, most): var b: Array = ends[h].box.slice(0, most); ends[h].box = ends[h].box.slice(most); return b


class Computer:
	var id := 0
	var room
	var lobby: FakeLobby
	var steam: FakeSteam
	var said := []
	var times := []
	var packs := []          # folders of installed packs


func open_pack(folder: String):
	var r = part("format/reader.gd").new()
	r.words_list = words
	r.open(folder)
	return r


func check(folder: String, scenario: String, absent := []) -> String:
	var r = open_pack(folder)
	r.absent = absent
	var c = part("format/checker.gd").new()
	c.setup(r, func(p): return part(p))
	c.check()
	for f in r.found:
		if c.keeps_from_playing(f): return f.text
	return "" if r.scenarios.has(scenario) else "no scenario"


func computer(id: int, name_: String, mods := []) -> Computer:
	var c := Computer.new()
	c.id = id
	c.steam = FakeSteam.new(); c.steam.me = id; steams[id] = c.steam; c.steam.net = steams
	c.lobby = FakeLobby.new(); c.lobby.m = meeting; c.lobby.my = id; c.lobby.api = c.steam
	var r = part("online/room.gd").new()
	c.room = r
	r.lobby = c.lobby
	r.letters = part("send/letters.gd"); r.parcels = part("send/parcel.gd")
	r.line = part("send/steam_line.gd").new()
	r.giver = part("send/giver.gd").new(); r.giver.letters = r.letters
	r.taker = part("send/taker.gd").new(); r.taker.letters = r.letters; r.taker.parcels = r.parcels; r.taker.check = check
	r.taker.store = part("send/store.gd").new(); r.taker.store.parcels = r.parcels; r.taker.store.home = home + "/%d" % id
	r.notes = part("online/notes.gd").new(); r.notes.lobby = c.lobby; r.notes.letters = r.letters; r.notes.clock = func(t, speed): c.times.append([t, speed])
	r.cast = part("online/cast.gd").new()
	r.eye = part("gods_eye/agreement.gd").new(); r.eye.lobby = c.lobby; r.eye.known = part("gods_eye/rights.gd").PARTS; r.eye_of = part("gods_eye/rights.gd").allowed
	part("gods_eye/rights.gd").limits = part("gods_eye/limits.gd"); r.eye_limits = part("gods_eye/rights.gd").told
	r.same = part("online/same.gd").new(); r.same.begin(mods)
	r.manager = part("manager/link.gd"); r.page_of = func(id: String) -> int: return 57 if id == "winter" else 0
	r.open_pack = open_pack
	r.mine_with = func(pack_id): return c.packs.filter(func(f): return f.get_file() == pack_id)
	r.sides_of = part("game/battle.gd").teams_of
	r.box_version = "0.1.0"
	r.said.connect(func(m): c.said.append(m))
	all[id] = c
	return c


func come_in(c: Computer, name_: String, box := true) -> void:
	meeting.members[c.id] = {"name": name_, "seat": "", "marks": {}, "ready": false}
	if box: c.room.enter()


func pass_time(seconds: float, until := Callable()) -> void:
	var t := 0.0
	while t < seconds and not (until.is_valid() and until.call()):
		t += STEP
		for c in all.values():
			c.lobby.pass_time(STEP)
			if meeting.members.has(c.id): c.room.tick(STEP)


func hosted(folder := "res://dev/tests/night_bridge", mods := []) -> Computer:
	var h := computer(HOST, "Host", mods)
	h.room.open(folder, "bridge")
	come_in(h, "Ana")
	pass_time(0.2)
	return h


func person(c: Computer, name_: String) -> Dictionary:
	for p in c.room.view().people:
		if p.name == name_: return p
	return {}


# --- Tests -----------------------------------------------------------------------------------------------------

func test_the_whole_way() -> void:
	var h := hosted()
	is_true(meeting.data.sbx == "1" and meeting.data.sbx_id == "night_bridge" and meeting.data.sbx_print.length() == 16 and meeting.data.sbx_open == "", "marks for the list: %s" % meeting.data)
	is_true(h.room.view().role == "host" and h.room.view().seats.size() > 0 and h.room.seat_of(HOST) != "", "the host sits in a seat of the scenario")
	var g := computer(2, "Bo"); come_in(g, "Bo")
	pass_time(6.0)
	var q: Dictionary = g.room.view().question
	is_true(q.get("state") == "offered" and q.data > 1000 and q.host == "Ana" and q.title == h.room.view().title, "asked before anything is fetched: %s" % q)
	is_true(person(h, "Bo").state == "asked" and h.room.view().advice.any(func(a): return a[0] == "together.advice.waiting_one"), "the host sees who isn't ready, as advice")
	g.room.taker.yes()
	pass_time(10.0)
	is_true(g.room.taker.state == "ready" and g.room.pack != "" and g.room.scenario == "bridge" and g.room.view().question.is_empty(), "it is here: %s %s" % [g.room.taker.state, g.room.taker.why])
	is_true(person(h, "Bo").state == "ready" and g.room.seat_of(2) != "" and g.room.seat_of(2) != g.room.seat_of(HOST), "and Bo has a seat of their own")
	is_true(meeting.members[2].ready and not person(h, "Bo").ready, "the game may start at any time, and 'ready' stays Bo's own word")
	g.room.set_ready(true); pass_time(1.0)
	is_true(person(h, "Bo").ready, "ready is shown to the host")
	is_true(h.room.start() == "" and h.said.back().m == "play_host" and h.said.back().seats == [g.room.seat_of(2)] and h.lobby.waited == 1, "the host starts: %s" % [h.said])
	meeting.state = "ready"; g.room.match_open(); pass_time(1.0)
	is_true(g.said.back() == {"m": "play_guest", "pack": g.room.pack, "scenario": "bridge", "seat": g.room.seat_of(2)}, "and Bo follows: %s" % [g.said])
	var count := g.said.size(); pass_time(2.0)
	is_true(g.said.size() == count, "only once")
	h.room.match_over(); g.room.match_over(); pass_time(1.0)
	is_true(meeting.state == "open" and not h.room.running and g.said.size() == count, "back in the lobby afterwards")


# --- Roles ---

# A host and others who have the scenario of dev/tests/roles, with `more` roles added.
func ridge(names: Array, more := {}) -> Array:
	var folder := home + "/ridge/roles"
	copy(ProjectSettings.globalize_path("res://dev/tests/roles"), folder)
	var file := folder + "/scenarios/ridge.json"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	s.seats.merge(more)
	for seat in more.values(): s.sides[seat.side]["led_by"] = "players"
	if s.sides.east.led_by == "players": s.goals.take_ridge["side"] = "west"
	put(file, JSON.stringify(s, "", false))
	var h := computer(HOST, "Host")
	h.room.open(folder, "ridge"); come_in(h, "Mira"); pass_time(0.2)
	var out := [h]
	for i in names.size():
		var g := computer(i + 2, names[i]); g.packs = [folder]; come_in(g, names[i]); out.append(g); pass_time(6.0)
	return out


func role_in(c: Computer, seat: String) -> Dictionary:
	return c.room.view().seats.filter(func(x): return x.seat == seat)[0]


func test_picking_a_role() -> void:
	var all_ := ridge(["Oskar"], {"tanks": {"side": "west", "name": "Tank platoon", "if_empty": "ai"}, "voss": {"side": "east", "name": "Colonel Voss"}})
	var h: Computer = all_[0]; var g: Computer = all_[1]
	is_true(h.room.seat_of(HOST) == "commander" and h.room.seat_of(2) == "voss" and g.room.seat_of(2) == "voss", "everybody has a role at first, on the side with fewer people")
	g.room.sit("scouts"); pass_time(2.0)
	var r := role_in(g, "commander")
	is_true(r.name == "Commander Riker" and r.kind == "Character" and r.about.size() == 2 and r.who == "Mira" and r.face and r.empty == "ai", "all about a role: %s" % r)
	is_true(r.choices.size() == 1 and r.choices[0].name == "Riker brings" and r.choices[0].of[0] == {"answer": "medic", "name": "A second medic", "about": "More of the wounded come back."} and r.picks == {"brings": "medic"}, "with its choice: %s" % [r])
	is_true(role_in(g, "scouts").troops == "Rifle squad" and role_in(g, "scouts").unit == "rifles", "troops from its groups if the maker wrote nothing: %s" % role_in(g, "scouts").troops)
	g.room.sit("tanks"); pass_time(2.0)
	is_true(h.room.seat_of(2) == "tanks" and g.room.seat_of(2) == "tanks" and role_in(h, "tanks").who == "Oskar" and role_in(h, "scouts").free, "a free one")
	g.room.sit("commander", {"brings": "gun"}); pass_time(2.0)
	is_true(g.room.seat_of(2) == "tanks" and person(h, "Oskar").wish == "Commander Riker", "one that is taken stays with whoever has it, and the wish is shown")
	h.room.sit("voss"); pass_time(2.0)
	is_true(h.room.seat_of(HOST) == "voss" and meeting.members[HOST].seat.begins_with("e") and meeting.members[2].seat.begins_with("w"), "the game's seats follow the side: %s" % [meeting.members])
	g.room.sit("commander", {"brings": "gun"}); pass_time(2.0)
	is_true(g.room.seat_of(2) == "tanks", "the same wish again is no new one")
	g.room.sit("commander", {"brings": "engineers"}); pass_time(2.0)
	is_true(g.room.seat_of(2) == "commander" and role_in(h, "commander").picks.brings == "engineers", "with what they picked inside of it")
	var list: Array = h.room.listed([{"lobby": 1, "host": "Mira", "people": 2, "state": "open", "same_game": true, "locked": false, "removed": false, "marks": meeting.data}])
	is_true(list[0].roles == [{"side": "West", "roles": [{"name": "Commander Riker", "taken": true}, {"name": "The Quiet Ones", "taken": false}, {"name": "Tank platoon", "taken": false}]}, {"side": "East", "roles": [{"name": "Colonel Voss", "taken": true}]}], "roles in the list: %s" % [list[0].get("roles")])
	is_true(h.room.start() == "" and h.said.back().chosen == {"brings": "engineers"} and h.said.back().seat == "voss" and h.said.back().seats == ["commander"], "into the battle with it: %s" % h.said.back())
	g.room.sit("tanks"); meeting.members[2].marks["sbx_wish"] = g.room.cast.wish("tanks", {}); pass_time(3.0)
	is_true(h.room.seat_of(2) == "commander", "nothing changes once it has begun")
	h.room.match_over(); g.room.match_over(); pass_time(2.0)
	is_true(h.room.seat_of(HOST) == "voss", "the roles stay for another round")


# The host opens a lobby from a save. What a save is, only main.gd knows: here it is made up.
func test_from_a_save() -> void:
	var all_ := ridge(["Oskar"], {"tanks": {"side": "west", "name": "Tank platoon", "if_empty": "leave_out"}})
	var h: Computer = all_[0]; var g: Computer = all_[1]
	var there := {"a": {"slot": "a", "time": 125.4, "level": "hard", "seats": ["commander"]}, "b": {"slot": "b", "time": 300.0, "level": "", "seats": ["commander", "tanks"]}}
	h.room.saved_of = func(_folder, _name, slot): return there.get(slot, {})
	is_true(h.room.view().saved.is_empty() and meeting.data.sbx_saved == "", "from the start at first")
	h.room.choose(h.room.pack, "ridge", "gone")
	is_true(h.said.back() == {"m": "problem", "text": "The saved battle isn't there any more."} and h.room.view().saved.is_empty(), "one that is gone")
	h.room.choose(h.room.pack, "ridge", "a"); pass_time(1.0)
	is_true(h.room.view().saved == {"time": 125} and g.room.view().saved == {"time": 125} and h.room.seat_of(2) != "", "everybody sees it, and the roles stay: %s" % [g.room.view().saved])
	is_true(h.room.view().seats.all(func(s): return s.choices.is_empty()) and g.room.view().seats.all(func(s): return s.choices.is_empty()), "what was picked inside of a role stays as saved")
	h.room.set_level("easy")
	is_true(h.room.level != "easy" and meeting.data.sbx_level == "hard", "and so does the difficulty")
	g.room.sit("tanks"); pass_time(1.0)
	is_true(h.room.view().advice.any(func(a): return a[0] == "together.advice.not_in_save" and a[1].names == "Tank platoon"), "the host reads that these men aren't there: %s" % [h.room.view().advice])
	g.room.set_ready(true); pass_time(1.0)
	is_true(h.room.start() == "" and h.said.back().slot == "a", "the battle hears which save")
	h.room.saved_in("b"); h.room.match_over(); g.room.match_over(); pass_time(1.0)
	is_true(h.room.view().saved == {"time": 300} and meeting.data.sbx_level == "normal" and not h.room.view().advice.any(func(a): return a[0] == "together.advice.not_in_save"), "saved in the match: the next one goes on from there")
	there.erase("b")
	is_true(h.room.start() == "The saved battle isn't there any more." and not h.room.running and h.room.view().saved.is_empty(), "deleted meanwhile")
	h.room.choose(h.room.pack, "ridge", "a"); g.room.from_the_start(); is_true(not h.room.view().saved.is_empty(), "only the host decides")
	h.room.from_the_start(); pass_time(1.0)
	is_true(g.room.view().saved.is_empty() and h.room.start() == "" and h.said.back().slot == "", "from the start after all")
	h.room.match_over(); g.room.match_over()
	for odd in ["x", "-5", "99999999", "1.5"]:
		meeting.data["sbx_saved"] = odd
		is_true(g.room.view().saved.get("time", 0) >= 0, "a stranger's mark: %s" % odd)
	h.room.choose(h.room.pack, "ridge", "a"); h.room.leave(); is_true(h.room._saved.is_empty(), "nothing stays after the lobby")


func test_another_round_the_other_way_round() -> void:
	var seats := {"voss": {"side": "east", "name": "Colonel Voss"}}
	var all_ := ridge(["Oskar"], seats)
	var h: Computer = all_[0]; var g: Computer = all_[1]
	is_true(h.room.view().turns == "sides" and g.room.view().turns == "", "one against one, and only the host turns them")
	g.room.cast_do({"do": "turn"}); pass_time(1.0)
	is_true(h.room.seat_of(HOST) == "commander", "a guest can't")
	h.room.cast_do({"do": "turn"}); pass_time(2.0)
	is_true(h.room.seat_of(HOST) == "voss" and g.room.seat_of(2) == "commander" and meeting.members[HOST].seat.begins_with("e") and meeting.members[2].seat.begins_with("w"), "both have gone over, also in the game: %s" % [meeting.members])
	is_true(g.room.view().moved == "Commander Riker" and h.room.view().moved == "", "whoever was moved is told")
	pass_time(3.0)
	is_true(h.room.seat_of(HOST) == "voss" and h.room.cast.may_pick(2, HOST), "it stays so, and everybody may still pick")
	h.room.cast_do({"do": "turn"}); pass_time(2.0)
	is_true(h.room.seat_of(HOST) == "commander" and h.room.seat_of(2) == "voss", "and back again")
	is_true(g.room.view().moved == "Colonel Voss" and not h.room.view().played, "told again")
	g.room.sit("scouts"); pass_time(2.0)
	is_true(g.room.seat_of(2) == "scouts" and g.room.view().moved == "", "a role of one's own choice is no news")
	g.room.sit("voss"); pass_time(2.0)
	h.room.start(); h.room.cast_do({"do": "turn"})
	is_true(h.room.seat_of(HOST) == "commander" and h.room.view().turns == "", "not during a match")
	h.room.match_over(); g.room.match_over(); pass_time(2.0)
	is_true(h.room.view().played and h.room.view().turns == "sides", "and offered again after it")
	# The rules by themselves: a side of one against three, all six, and all on one side.
	var cast = part("online/cast.gd").new()
	var full := {}
	for n in ["a1", "a2", "a3", "b1", "b2", "b3"]:
		full[n] = {"side": n[0], "name": n}
	var put := func(who: Dictionary) -> void:
		cast.begin({"seats": full}, {"a": 0, "b": 1}, "x")
		for n in who:
			cast._put(n, who[n], {})
	var now := func() -> Dictionary:
		var out := {}
		for n in full:
			if cast.roles.has(n):
				out[n] = cast.roles[n].id
		return out
	put.call({"a1": 1, "b1": 2, "b2": 3, "b3": 4})
	var been := {}
	for i in 4:
		been[now.call().a1] = true
		cast.turn()
	is_true(been.size() == 4 and now.call() == {"a1": 1, "b1": 2, "b2": 3, "b3": 4}, "one against three: everybody is the one once")
	put.call({"a1": 1, "a2": 2, "a3": 3, "b1": 4, "b2": 5, "b3": 6}); cast.turn()
	is_true(now.call() == {"a1": 4, "a2": 5, "a3": 6, "b1": 1, "b2": 2, "b3": 3}, "three against three go over, too: %s" % [now.call()])
	put.call({"a1": 1, "a3": 2}); cast.turn()
	is_true(now.call() == {"b1": 1, "b2": 2}, "two against the AI go over together: %s" % [now.call()])
	put.call({"a1": 1}); cast.turn()
	is_true(cast.turns() == "" and now.call() == {"a1": 1}, "nobody to change with")
	# Four sides with two roles each.
	full.clear()
	for n in ["a1", "a2", "b1", "b2", "c1", "c2", "d1", "d2"]:
		full[n] = {"side": n[0], "name": n}
	put = func(who: Dictionary) -> void:
		cast.begin({"seats": full}, {"a": 0, "b": 1, "c": 2, "d": 3}, "x")
		for n in who:
			cast._put(n, who[n], {})
	put.call({"a1": 1, "b1": 2, "c1": 3, "d1": 4})
	been = {}
	for i in 4:
		been[now.call().a1] = true
		cast.turn()
	is_true(been.size() == 4 and now.call() == {"a1": 1, "b1": 2, "c1": 3, "d1": 4}, "everyone for themselves: each has been everywhere: %s" % [now.call()])
	put.call({"a1": 1, "a2": 2, "c1": 3, "c2": 4}); cast.turn()
	is_true(now.call() == {"b1": 1, "b2": 2, "d1": 3, "d2": 4}, "two teams of four go on to the next side: %s" % [now.call()])
	put.call({"a1": 1, "b1": 2, "b2": 3}); cast.turn()
	is_true(now.call().size() == 3 and now.call() == {"a1": 3, "b1": 1, "b2": 2}, "uneven: from role to role: %s" % [now.call()])


func test_how_difficult() -> void:
	var all_ := ridge(["Oskar"])
	var h: Computer = all_[0]; var g: Computer = all_[1]
	is_true(h.room.view().levels == ["easy", "normal", "hard"] and g.room.view().level == "normal", "normal at first: %s" % [g.room.view().level])
	h.room.set_level("hard"); g.room.set_level("easy"); h.room.set_level("brutal"); pass_time(1.0)
	is_true(h.room.view().level == "hard" and g.room.view().level == "hard", "only the host picks it")
	is_true(g.room.view().levels_say == {}, "without a sentence the screens say what they always do")
	for c in [h, g]:
		c.room._reader.scenarios[c.room.scenario]["difficulty"] = {"says": {"hard": "Six more come"}}
	is_true(g.room.view().levels_say == {"hard": "Six more come"}, "what is different on a level is said to everybody: %s" % [g.room.view().levels_say])
	meeting.data["sbx_level"] = "x".repeat(5000); pass_time(1.0)
	is_true(g.room.view().level == "normal", "nothing odd is shown")
	is_true(h.room.start() == "" and h.said.back().chosen.difficulty == "hard", "into the battle with it: %s" % h.said.back())
	h.room.set_level("easy")
	is_true(h.room.level == "hard", "and it stays")


func test_the_level_a_scenario_begins_with() -> void:
	var all_ := ridge(["Oskar"])
	var h: Computer = all_[0]; var g: Computer = all_[1]
	var folder: String = h.room.pack
	var asked := []
	h.room.level_for = func(of: String, which: String, r) -> String: asked.append([of, which, r.scenarios.has(which)]); return "easy"
	h.room.choose(folder, "ridge"); pass_time(1.0)
	is_true(asked == [[folder, "ridge", true]], "whoever knows is asked for this scenario: %s" % [asked])
	is_true(h.room.view().level == "easy" and g.room.view().level == "easy", "and everybody sees that level")
	h.room.set_level("hard"); pass_time(1.0)
	is_true(g.room.view().level == "hard", "the host can pick another one")
	is_true(h.room.start() == "" and h.said.back().chosen.difficulty == "hard", "which counts in the battle")
	h.room.match_over()
	h.room.level_for = func(_of: String, _which: String, _r) -> String: return "normal"
	h.room.choose(folder, "ridge"); pass_time(1.0)
	is_true(h.room.role == "host" and g.room.role != "" and g.room.view().level == "normal", "after a match the host can choose the next one, and all are still there")


func test_the_host_decides() -> void:
	var all_ := ridge(["Oskar", "Ines"], {"tanks": {"side": "west", "name": "Tank platoon"}, "voss": {"side": "east", "name": "Colonel Voss"}})
	var h: Computer = all_[0]; var g: Computer = all_[1]; var i: Computer = all_[2]
	is_true(h.room.seat_of(2) == "voss" and h.room.seat_of(3) == "scouts", "the sides fill evenly")
	i.room.sit("tanks"); pass_time(2.0); g.room.sit("scouts"); pass_time(2.0)
	var oskar: int = person(h, "Oskar").number
	is_true(h.room.cast_do({"do": "give", "number": oskar, "seat": "tanks"}) == "", "gives"); pass_time(2.0)
	is_true(h.room.seat_of(2) == "tanks" and h.room.seat_of(3) == "scouts" and i.room.seat_of(3) == "scouts", "two swap")
	is_true(g.room.view().given == ["The Quiet Ones", "Tank platoon"] and not g.room.view().may_pick and i.room.view().given == ["Tank platoon", "The Quiet Ones"], "both are told: %s" % [g.room.view().given])
	g.room.sit("voss"); pass_time(2.0)
	is_true(h.room.seat_of(2) == "tanks" and person(h, "Oskar").wish == "Colonel Voss" and g.room.view().given == [], "a wish doesn't undo it")
	h.room.cast_do({"do": "keep", "number": oskar, "on": false}); pass_time(2.0)
	g.room.sit("voss", {}); g.room.sit("scouts"); pass_time(2.0); g.room.sit("voss"); pass_time(2.0)
	is_true(h.room.seat_of(2) == "voss" and g.room.view().may_pick, "until they may pick again")
	h.room.cast_do({"do": "give", "number": oskar, "seat": ""}); pass_time(2.0)
	is_true(h.room.seat_of(2) == "" and g.room.seat_of(2) == "" and not g.room.view().may_pick and h.room.view().advice.any(func(a): return a[0] == "together.advice.no_seat"), "without a role")
	h.room.cast_do({"do": "give", "number": oskar, "seat": "commander"}); pass_time(2.0)
	is_true(h.room.seat_of(2) == "commander" and h.room.seat_of(HOST) == "tanks", "and the host's own, too. Whoever loses one gets a free one on the same side")
	h.room.cast_do({"do": "pick", "number": oskar, "choice": "brings", "answer": "gun"}); pass_time(1.0)
	g.room.sit("commander", {"brings": "engineers"}); pass_time(2.0)
	is_true(role_in(g, "commander").picks.brings == "gun", "also what is inside of it")
	h.room.pick_by_host(true); pass_time(1.0)
	i.room.sit("tanks"); pass_time(2.0)
	is_true(i.room.view().by_host and not i.room.view().may_pick and h.room.seat_of(3) == "scouts" and person(h, "Ines").wish == "Tank platoon", "only the host gives out roles")
	g.room.cast_do({"do": "give", "number": person(g, "Ines").number, "seat": "tanks"}); g.room.pick_by_host(false); pass_time(1.0)
	is_true(h.room.seat_of(3) == "scouts" and h.room.view().by_host, "and nobody else")
	meeting.members.erase(3); pass_time(1.0)
	is_true(role_in(h, "scouts").free, "somebody who leaves makes room")


func test_players_on_both_sides() -> void:
	var folder := home + "/mill/two_sides"
	copy(ProjectSettings.globalize_path("res://dev/tests/two_sides"), folder)
	var h := computer(HOST, "Host"); h.room.open(folder, "mill"); come_in(h, "Mira"); pass_time(1.0)
	var told := func() -> Array: return h.room.view().advice.map(func(a): return a[0])
	is_true("together.advice.empty_ai" in told.call() and not "together.advice.empty_side" in told.call(), "the AI plays an empty side")
	var g := computer(2, "Bo"); g.packs = [folder]; come_in(g, "Bo"); pass_time(6.0)
	is_true(h.room.seat_of(HOST) == "hale" and g.room.seat_of(2) == "voss", "two people play against each other")
	is_true(meeting.data.sbx_kind == "versus" and meeting.members[2].seat.begins_with("e"), "also for the list and the game: %s" % [meeting.members[2]])
	is_true(h.room.start() == "" and h.lobby.waited == 1 and h.said.back().seat == "hale" and h.said.back().seats == ["voss"], "both are waited for")
	h.room.match_over(); g.room.match_over(); pass_time(1.0)
	var file := folder + "/scenarios/mill.json"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	s.seats.voss.if_empty = "guns"; s.seats["guns"] = {"side": "east", "name": "Guns", "if_empty": "leave_out"}
	put(file, JSON.stringify(s, "", false)); h.room.choose(folder, "mill"); pass_time(8.0)
	is_true(not "together.advice.empty_side" in told.call(), "somebody is there")
	meeting.members.erase(2); pass_time(2.0)
	is_true(h.room.view().advice.has(["together.advice.empty_side", {"side": "East"}]), "a side that would be empty: %s" % [h.room.view().advice])


# Two scenarios of a pack have the same fingerprint and may have roles of the same name. A wish is for one of them.
func test_roles_of_another_scenario_of_the_pack() -> void:
	var all_ := ridge(["Oskar"], {"tanks": {"side": "west", "name": "Tank platoon"}})
	var h: Computer = all_[0]; var g: Computer = all_[1]
	var folder := home + "/ridge/roles"
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/pack.json"))
	pack.scenarios.append("valley"); put(folder + "/pack.json", JSON.stringify(pack, "", false))
	put(folder + "/scenarios/valley.json", FileAccess.get_file_as_string(folder + "/scenarios/ridge.json"))
	h.room.choose(folder, "ridge"); g.packs = []; pass_time(12.0); g.room.taker.yes(); pass_time(12.0)
	g.room.sit("tanks"); pass_time(2.0)
	is_true(g.room.seat_of(2) == "tanks", "wished for in the first: %s" % g.room.seat_of(2))
	h.room.choose(folder, "valley"); pass_time(12.0)
	is_true(g.room.scenario == "valley" and g.room.seat_of(2) == "scouts" and h.room.seat_of(2) == "scouts", "and not taken along into the second: %s %s" % [g.room.scenario, h.room.seat_of(2)])
	is_true(meeting.members[2].seat.begins_with("w"), "with a seat of the game")


# Any number on a side: the role decides where somebody plays, not one of the game's six seats.
func test_more_than_three_on_a_side() -> void:
	var more := {}
	for n in ["a", "b", "c"]: more[n] = {"side": "west", "name": n.to_upper()}
	var all_ := ridge(["Bo", "Cy", "Di"], more)
	var h: Computer = all_[0]
	is_true(h.lobby.places == 6 and meeting.data.sbx_seats == "5", "places for five roles and one who leads from above: %s" % h.lobby.places)
	meeting.members[4].seat = "e1"               # the game gives the fourth whatever is free
	pass_time(1.0)
	is_true(not h.room.view().advice.any(func(a): return "place" in a[0]), "nothing to complain about: %s" % [h.room.view().advice])
	is_true(h.room.start() == "" and h.lobby.waited == 3, "the match waits for all three: %s" % h.lobby.waited)
	is_true([HOST, 2, 3, 4].all(func(id): return h.lobby.team_for.call(id) == 0), "and all four are on one side")
	is_true(h.said.back().seats.size() == 3 and not "" in h.said.back().seats, "each with a role: %s" % [h.said.back()])
	is_true(h.lobby.team_for.call(99) == 0, "somebody without a role watches where people play")
	# The rules by themselves, with twelve roles: seven against one, and an eleventh who wants to play.
	var cast = part("online/cast.gd").new()
	var seats := {}
	for i in 12: seats["r%d" % i] = {"side": "a" if i != 11 else "b", "name": "R"}
	cast.begin({"seats": seats}, {"a": 0, "b": 1}, "x")
	for i in 8: cast.look({}, 1, i)
	var people := {}
	for i in 8: people[i + 1] = "" if i < 7 else "x;r11"
	cast.by_host = true; cast.look(people, 1, 20.0); cast.give(8, "r11")
	for i in range(1, 7): cast.give(i + 1, "r%d" % i)
	is_true(cast.roles.keys().filter(func(n): return cast.team_of(n) == 0).size() == 7 and cast.role_of(8) == "r11", "seven against one: %s" % [cast.roles.keys()])
	is_true(cast.team_to_watch(1) == 1 and cast.team_to_watch(-1) == 0, "whoever watches does so on a side where somebody plays")
	cast.turn(); cast.turn()
	is_true(cast.roles.size() == 8, "nobody loses their role in another round")
	for i in [9, 10]: is_true(cast.give(i, "r%d" % (i - 2)), "room for ten")
	is_true(not cast.give(11, "r9") and cast.role_of(11) == "" and cast.has_room("r9", 10), "but not for more, and whoever has a role can take another")
	var other = part("online/cast.gd").new()
	other.begin({"seats": seats}, {"a": 0, "b": 1}, "x"); other.read(cast.text())
	is_true(other.roles.size() == 10 and other.text() == cast.text(), "everybody reads the same ten")
	is_true(part("online/cast.gd").read_list(cast.list_text(Dictionary(seats.keys().reduce(func(d, n): d[n] = [seats[n].side, n]; return d, {}))), part("send/parcel.gd").shown)[0].roles.size() == 11, "and the list of lobbies shows all roles")


# What the host's computer tells the game about who plays where, with a made-up session and lobby of the game.
func test_the_sides_of_a_match() -> void:
	var net := GDScript.new()
	net.source_code = "extends RefCounted\nsignal peers_changed\nstatic var session = null\nstatic var hosting := false\nvar clients := {}\nvar my_team := -1\nvar my_force := 7\nvar human_sides := []\nvar side_forces := []\nvar host_versus := true\nfunc stop(_why := \"\") -> void:\n\tclients = {}\n\thuman_sides = []\n\thosting = false\n\tpeers_changed.emit()\nstatic func is_host() -> bool: return hosting\nstatic func is_client() -> bool: return false\n"
	net.reload()
	var s = net.new(); net.set("session", s)
	var lobby = part("game/lobby.gd").new()
	lobby.field = MadeUpGame.new(); lobby.field.net = net
	lobby._lb = MadeUpLobby.new(); lobby._link = MadeUpLobby.new()
	lobby.ours = 5; lobby._owner = 1; lobby._link.my_id = 1
	lobby._lb.members = {1: {}, 2: {}, 3: {}, 4: {}}
	is_true(lobby.start_match(3, func(_id): return 0) == "" and s.my_team == 0 and s.my_force == 0 and s.human_sides == [true, false] and not s.host_versus, "four against the AI: %s" % [s.human_sides])
	net.set("hosting", true)
	# The game put the fourth on the AI's side, and a fifth, who has no seat, on none.
	s.clients = {10: {"steam_id": 4, "team": 1, "force": 0}, 11: {"steam_id": 5, "team": -1, "force": 0}, 12: {"team": -1}}
	s.human_sides = [true, true]; s.peers_changed.emit()
	is_true(s.clients[10].team == 0 and s.clients[11].team == 0 and s.human_sides == [true, false], "everybody on the side of their role, and the AI keeps its own: %s" % [s.clients])
	is_true(s.clients[12].team == -1, "whoever the game doesn't know yet is left alone")
	lobby.end_match()
	is_true(s.my_team == -1 and s.my_force == 7 and s.human_sides == [] and s.host_versus, "afterwards all is as it was")
	s.clients = {10: {"steam_id": 4, "team": 1, "force": 0}}; s.peers_changed.emit()
	is_true(s.clients[10].team == 1 and s.peers_changed.get_connections().is_empty(), "and a match of the game's own is none of our business")
	is_true(lobby.start_match(1, func(id): return 0 if id == 1 else 1) == "" and s.human_sides == [true, true] and s.host_versus, "one against three")
	lobby.end_match()
	lobby.set_places(9); lobby.set_places(9)
	is_true(lobby._link.limits == [[5, 9]], "the lobby holds as many as the scenario needs: %s" % [lobby._link.limits])
	lobby._lb.free(); lobby._link.free(); lobby._lb = null; lobby._link = null
	net.set("session", null)
	lobby.field.net_game.free(); lobby.free()


class MadeUpGame:
	var net: GDScript
	var net_game := MadeUpMatch.new()
	func script(_path: String) -> GDScript: return net
	func game(): return self


class MadeUpMatch extends Node:
	var _lobby_seats_wanted := 0
	var _lobby_host_pending := false
	func _check_schema(): pass


class MadeUpLobby extends Node:
	signal ready_to_join
	var members := {}
	var my_id := 0
	var limits := []
	func can_start(): return ""
	func start(): return ""
	func set_member_limit(id, n): limits.append([id, n])


func test_full_sides_and_hostile_marks() -> void:
	var more := {}
	for n in ["a", "b", "c"]: more[n] = {"side": "west", "name": n.to_upper()}
	var all_ := ridge(["Bo", "Cy", "Di"], more)
	var h: Computer = all_[0]; var d: Computer = all_[3]
	is_true([HOST, 2, 3, 4].all(func(id): return h.room.seat_of(id) != "") and not role_in(h, "c").full, "four on a side, and room for more")
	h.room.cast_do({"do": "give", "number": person(h, "Di").number, "seat": ""}); pass_time(1.0)
	var before: String = meeting.data.sbx_cast
	var key: String = "%s.%s" % [meeting.data.sbx_print, meeting.data.sbx_scenario]
	for text in ["", ";", "x;a", "%s;nobody" % key, "%s;" % key, "|".repeat(5000), "%s;commander=1;brings=gun" % key, "0000000000000000;c"]:
		meeting.members[2].marks["sbx_wish"] = text; pass_time(1.2)
		is_true(meeting.data.sbx_cast == before, "a wish that makes no sense: %s" % text.left(40))
	var p := key
	for text in ["", "x|a=2", p, p + "|a", p + "|nobody=2|a=x", p + "|a=2|a=3|b=2", p + "|a=1|b=2|c=3|commander=4", p + "|commander=2;brings=nonsense;x=y", "|".repeat(9000)]:
		d.room.cast.read(text)
		is_true(d.room.cast.roles.size() <= 4 and d.room.cast.roles.values().all(func(x): return x.id > 0) and d.room.view().has("seats"), "a cast that makes no sense: %s" % text.left(40))
	d.room.cast.read(p + "|a=2|a=3|b=2")
	is_true(d.room.cast.roles.keys() == ["a"], "nobody has two, and no role has two")
	var list = part("online/cast.gd")
	for text in ["", "[", "{}", "[1]", "[[1,2]]", "[[\"W\",[1,\"\",\"+A\"]]]", "[[\"W\",[]],[],[],[]]", "[".repeat(1400)]:
		is_true(list.read_list(text, part("send/parcel.gd").shown).size() <= 2, "a list that makes no sense")
	# Another wish every moment: at most one a second is looked at.
	h.room.cast_do({"do": "give", "number": person(h, "Cy").number, "seat": ""}); pass_time(1.0)
	var changes := 0
	for k in 40:
		meeting.members[2].marks["sbx_wish"] = h.room.cast.wish(["c", "b"][k % 2], {})
		var was: String = meeting.data.sbx_cast
		h.room._next = 0.0; pass_time(0.1); changes += int(meeting.data.sbx_cast != was)
	is_true(changes <= 6, "too many wishes: %d" % changes)


# Alone against the AI: what the other side says to its own men is none of the player's business.
func test_alone_only_the_own_side_is_heard() -> void:
	var story: GDScript = part("online/story.gd")
	var seats := {"host": {"side": "west"}, "mate": {"side": "west"}, "foe": {"side": "east"}}
	for x in [["everyone", true], ["west", true], ["host", true], ["mate", true], ["east", false], ["foe", false]]:
		is_true(story.is_for_side({"m": "line", "to": x[0]}, seats, "host") == x[1], "a line for %s" % x[0])
	is_true(story.is_for_side({"m": "end"}, seats, "host"), "what names nobody is for all")
	is_true(story.is_for_side({"m": "line", "to": "east"}, {}, ""), "without seats everything is shown")


func test_late_and_not_ready() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0)
	is_true(h.room.start() == "" and h.lobby.waited == 0 and h.said.back().seats.is_empty(), "nobody can hold the host up, and nobody is waited for")
	meeting.state = "ready"; g.room.match_open(); pass_time(3.0)
	is_true(g.said.is_empty(), "Bo doesn't go in without the scenario")
	g.room.taker.yes(); pass_time(30.0)
	is_true(g.said.is_empty() and no_line(h) and no_line(g), "and nothing is sent during the match")
	is_true(g.room.taker.state == "getting" and g.room.view().advice.any(func(a): return a[0] == "together.advice.after_match"), "Bo is told when it comes: %s" % [g.room.view().advice])
	h.room.match_over(); pass_time(12.0)
	is_true(g.room.taker.state == "ready", "and it comes by itself afterwards: " + g.room.taker.state)
	is_true(g.said.is_empty() and not g.room.running, "without going into a match that is long over: %s" % [g.said])


func test_late_with_the_scenario() -> void:
	var h := hosted()
	h.room.start(); meeting.state = "ready"
	var g := computer(2, "Bo"); g.packs = ["res://dev/tests/night_bridge"]; come_in(g, "Bo"); g.room.match_open(); pass_time(2.0)
	is_true(g.said.back().get("m") == "play_guest" and g.said.back().scenario == "bridge" and no_line(g) and no_line(h), "who has it already comes into the running match, without a connection of ours")


# Whoever is in the lobby while the match runs without them picks a role for the next one.
func test_a_role_for_after_the_match() -> void:
	var all_ := ridge(["Oskar"], {"voss": {"side": "east", "name": "Colonel Voss"}}); var h: Computer = all_[0]
	is_true(not all_[1].room.view().begun and not h.room.view().begun, "nothing has begun")
	h.room.want_eye(["units"]); pass_time(1.0)
	all_[1].room.set_ready(true, true); pass_time(1.0)
	h.room.start(); meeting.state = "ready"; all_[1].room.match_open(); pass_time(2.0)
	var i := computer(3, "Ines"); i.packs = [home + "/ridge/roles"]; come_in(i, "Ines"); i.room.match_open(); pass_time(3.0)
	is_true(i.room.view().begun and not i.room.running and not h.room.view().begun and not all_[1].room.view().begun, "whoever still has to answer reads that it has begun: %s" % [i.said])
	var free: Array = i.room.view().seats.filter(func(s): return s.free and not s.full)
	is_true(not free.is_empty(), "with a role left")
	i.room.sit(free[0].seat); pass_time(2.0)
	is_true(i.room.seat_of(3) == "", "it isn't theirs in this match")
	h.room.match_over(); all_[1].room.match_over(); meeting.state = "open"; pass_time(4.0)
	is_true(i.room.seat_of(3) == free[0].seat and not i.room.view().begun, "but after it: %s" % [i.room.seat_of(3)])


# They have it only from this host. After a crash of the game the lobby is new for them, and nothing can be sent.
func test_back_with_what_was_received() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(10.0)
	is_true(g.room.scenario == "bridge" and "/received/" in g.room.pack, "it came in the lobby: " + g.room.pack)
	h.room.start(); meeting.state = "ready"; g.room.match_open(); pass_time(2.0)
	is_true(g.said.back().get("m") == "play_guest", "and they play")
	for changed in [false, true]:
		g.room.leave(); meeting.members.erase(2); pass_time(2.0)
		g = computer(2, "Bo")
		if changed:
			var file: String = g.room.taker.store.list()[0].folder + "/scenarios/bridge.json"
			put(file, FileAccess.get_file_as_string(file) + "\n")
		come_in(g, "Bo"); g.room.match_open(); pass_time(3.0)
		if not changed:
			is_true(not g.said.is_empty() and g.said.back().get("m") == "play_guest" and g.said.back().scenario == "bridge" and no_line(g), "and come back into the running match with it")
		else:
			is_true(not g.said.any(func(m): return m.get("m") == "play_guest"), "but not with one that was changed on the disk")


signal checked_now(outcome: String)

# The check of a big pack takes a while, and the match may begin meanwhile.
func test_a_long_check_before_a_match() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); g.room.taker.check = func(_folder, _scenario, _absent) -> String: return await checked_now
	come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(10.0)
	is_true(g.room.taker.state == "checking" and g.room.pack == "" and g.room.reader() == null and g.room.view().question.get("state") == "checking", "nothing of it is used before: %s" % [g.room.view().question])
	is_true(person(h, "Bo").state == "checking", "the host sees that it is being checked: " + person(h, "Bo").state)
	is_true(h.room.start() == "" and h.said.back().seats.is_empty(), "and doesn't wait for it")
	meeting.state = "ready"; g.room.match_open(); pass_time(3.0)
	is_true(g.said.is_empty(), "Bo doesn't go in before the check is done")
	checked_now.emit(""); pass_time(2.0)
	is_true(g.said.size() == 1 and g.said[0].m == "play_guest" and g.said[0].seat != "" and g.said[0].seat == h.room.seat_of(2), "then with the role that the host gave: %s" % [g.said])


# The same for a pack that the player has already, without a connection of ours.
func test_a_long_check_of_an_own_pack() -> void:
	hosted()
	var g := computer(2, "Bo"); g.packs = ["res://dev/tests/night_bridge"]; g.lobby.api = null
	g.room.taker.check = func(_folder, _scenario, _absent) -> String: return await checked_now
	come_in(g, "Bo"); pass_time(3.0)
	is_true(g.room.pack == "" and meeting.members[2].marks.sbx_state == "checking" and g.room.view().question.is_empty(), "not used before, and not called missing: %s" % [meeting.members[2].marks])
	checked_now.emit(""); pass_time(1.0)
	is_true(g.room.pack == "res://dev/tests/night_bridge" and g.room.scenario == "bridge" and meeting.members[2].marks.sbx_state == "ready", "used afterwards")


func no_line(c: Computer) -> bool:
	return c.steam.ends.is_empty() and c.steam.listens.is_empty() and c.steam.network_connection_status_changed.get_connections().is_empty()


# --- Gods Eye View ---

func told_why(c: Computer) -> String: return c.room.eye_rights().why


func test_eye_is_agreed_on() -> void:
	var all_ := ridge(["Oskar", "Ines"], {"tanks": {"side": "west", "name": "Tank platoon"}})
	var h: Computer = all_[0]; var o: Computer = all_[1]; var i: Computer = all_[2]
	is_true(h.room.view().eye.on == [] and h.room.view().eye.may.size() == 5 and o.room.view().eye.on == [] and o.room.view().eye.may == [], "off at first, and the scenario allows it")
	o.room.set_ready(true); pass_time(1.0)
	is_true(person(h, "Oskar").ready, "ready without it")
	o.room.want_eye(["units"]); meeting.members[2].marks["sbx_eye"] = "1.x;units"; pass_time(1.0)
	is_true(h.room.view().eye.on == [] and i.room.view().eye.on == [], "a guest can't switch it on")
	h.room.want_eye(["messages", "units", "nonsense"]); pass_time(1.0)
	is_true(o.room.view().eye.on == ["units", "messages"] and i.room.view().eye.on == ["units", "messages"], "everybody sees what it may do: %s" % [o.room.view().eye])
	is_true(not person(h, "Oskar").ready and not o.room.view().ready, "and whoever was ready has to say so again")
	is_true(h.room.view().eye.missing == [{"name": "Oskar", "why": "open"}, {"name": "Ines", "why": "open"}], "the host sees who hasn't agreed")
	o.room.set_ready(true, true); i.room.set_ready(true, false); pass_time(1.0)
	is_true(person(h, "Oskar").ready and person(h, "Oskar").eye == "yes" and person(h, "Ines").ready and person(h, "Ines").eye == "no" and h.room.view().eye.missing == [{"name": "Ines", "why": "no"}], "ready with it and without it")
	h.room.start(); pass_time(1.0)
	is_true(meeting.data.sbx_eye_on == "0" and "Ines" in told_why(h) and not "Oskar" in told_why(h), "one no is enough, and says whose: " + told_why(h))
	meeting.state = "ready"; o.room.match_open(); i.room.match_open(); pass_time(2.0)
	is_true(o.said.back().m == "play_guest" and i.said.back().m == "play_guest", "nobody is kept out of a battle without it")
	for c in all_: c.room.match_over()
	pass_time(4.0)
	is_true(meeting.data.sbx_eye_on == "", "over with the match")
	i.room.set_ready(true, true); pass_time(1.0)
	h.room.start(); pass_time(1.0)
	is_true(told_why(h) == "" and h.room.eye_rights().may == ["units", "messages"], "everybody agreed: " + told_why(h))
	is_true(told_why(o) != "" and o.room.ask_eye([]) != "", "never for a guest")
	meeting.state = "ready"; o.room.match_open(); i.room.match_open(); pass_time(2.0)
	is_true(o.said.back().m == "play_guest" and told_why(h) == "", "in the battle")
	h.room.want_eye(["units", "control"]); pass_time(1.0)
	is_true(o.room.view().eye.on == ["units", "messages"], "and nothing can be added during it")
	meeting.members[3].marks["sbx_eye_ok"] = "no." + meeting.data.sbx_eye; pass_time(1.0)
	is_true("Ines" in told_why(h), "a yes that is taken back ends it at once")


func test_eye_and_who_comes_later() -> void:
	var all_ := ridge(["Oskar"]); var h: Computer = all_[0]; var o: Computer = all_[1]
	h.room.want_eye(["units"]); pass_time(1.0); o.room.set_ready(true, true); pass_time(1.0)
	h.room.start(); meeting.state = "ready"; o.room.match_open(); pass_time(2.0)
	is_true(told_why(h) == "", "on")
	var t := computer(9, "Tariq"); t.packs = [home + "/ridge/roles"]; come_in(t, "Tariq"); t.room.match_open(); pass_time(4.0)
	is_true(t.said.is_empty() and t.room.view().eye.holds and told_why(h) == "", "whoever comes later is asked before they go in, and disturbs nobody meanwhile")
	t.room.answer_eye(false); pass_time(2.0)
	is_true(t.said.is_empty() and told_why(h) == "", "a no keeps only them out")
	t.room.answer_eye(true); pass_time(2.0)
	is_true(t.said.back().m == "play_guest" and told_why(h) == "", "a yes lets them in: %s" % [t.said])
	var s := computer(10, "Kim"); come_in(s, "Kim", false); pass_time(2.0)
	is_true(told_why(h) == "", "somebody whose marks haven't come yet doesn't throw the host out"); pass_time(6.0)
	is_true("Kim" in told_why(h), "somebody without the Box can't be asked, so it is off while they are there")
	meeting.members.erase(10); pass_time(1.0)
	is_true(told_why(h) == "", "and back when they have gone")
	o.room.answer_eye(false); pass_time(1.0)
	is_true("Oskar" in told_why(h) and not "Tariq" in told_why(h) and meeting.data.sbx_eye_on == "0", "a yes can be taken back in the battle: " + told_why(h))
	o.room.answer_eye(true); pass_time(1.0)
	is_true(told_why(h) == "" and meeting.data.sbx_eye_on == "1", "and given again, by themselves")
	o.room.answer_eye(false); pass_time(1.0)
	is_true(h.room.ask_eye(["units"]) != "", "and the host doesn't ask at once whether they mean it")
	for k in 3:
		pass_time(125.0)
		is_true(h.room.ask_eye(["units"]) == "", "but later"); pass_time(1.0)
		o.room.answer_eye(false); pass_time(1.0)
	pass_time(125.0)
	is_true("enough" in h.room.ask_eye(["units"]) and o.room.view().eye.in_match == "off", "three times at most")


func test_eye_belongs_to_the_scenario() -> void:
	var all_ := ridge(["Oskar"]); var h: Computer = all_[0]; var o: Computer = all_[1]
	var folder := home + "/ridge/roles"
	h.room.want_eye(["units", "effects"]); pass_time(1.0); o.room.set_ready(true, true); pass_time(1.0)
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/ridge.json"))
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/pack.json"))
	pack.scenarios = ["ridge", "valley", "closed"]; put(folder + "/pack.json", JSON.stringify(pack, "", false))
	s.gods_eye = ["units", "messages"]; put(folder + "/scenarios/valley.json", JSON.stringify(s, "", false))
	s.gods_eye = "no"; put(folder + "/scenarios/closed.json", JSON.stringify(s, "", false))
	h.room.choose(folder, "valley"); pass_time(1.0)
	is_true(o.room.view().eye.on == ["units"] and person(h, "Oskar").eye == "" and not person(h, "Oskar").ready, "another scenario is another question, and allows less: %s" % [o.room.view().eye])
	h.room.choose(folder, "closed"); pass_time(1.0)
	is_true(o.room.view().eye.on == [] and h.room.view().eye.may == [], "or nothing")
	h.room.want_eye(["units"]); pass_time(1.0)
	is_true(o.room.view().eye.on == [], "whatever the host wants")
	h.room.choose(folder, "ridge"); pass_time(1.0)
	is_true(o.room.view().eye.on == ["units"], "what they wanted last is back")


func test_eye_asked_in_the_battle() -> void:
	var all_ := ridge(["Oskar"]); var h: Computer = all_[0]; var o: Computer = all_[1]
	h.room.start(); meeting.state = "ready"; o.room.match_open(); pass_time(2.0)
	is_true(told_why(h) != "" and h.room.eye_rights().can_ask, "not switched on in the lobby")
	is_true(h.room.ask_eye(["units"]) == "" and h.room.ask_eye(["units"]) != "", "asks, once"); pass_time(1.0)
	is_true(o.room.view().eye.in_match == "asked" and o.room.view().eye.mine == "" and told_why(h) != "", "not before the answer")
	o.room.answer_eye(false); pass_time(1.0)
	is_true("Oskar" in told_why(h) and h.room.ask_eye(["units"]) != "", "a no holds, and nobody is pestered: " + told_why(h))
	pass_time(125.0)
	is_true(h.room.ask_eye(["units"]) == "", "later once more"); pass_time(1.0)
	is_true(o.room.view().eye.mine == "", "an old no doesn't answer it"); o.room.answer_eye(true); pass_time(1.0)
	is_true(told_why(h) == "" and h.room.eye_rights().may == ["units"], "yes")
	h.room.match_over(); o.room.match_over(); pass_time(4.0); h.room.start(); o.room.match_open(); pass_time(2.0)
	is_true(told_why(h) == "", "it stays for the next round, as in the lobby")


func test_eye_a_friend_right_after_a_yes() -> void:
	var all_ := ridge(["Oskar"]); var h: Computer = all_[0]; var o: Computer = all_[1]
	h.room.others_too = true; o.room.others_too = true
	h.room.start(); meeting.state = "ready"; o.room.match_open(); pass_time(2.0)
	is_true(h.room.ask_eye([]) == "", "the host asks in the battle"); pass_time(1.0)
	o.room.answer_eye(true); pass_time(1.0)
	is_true(told_why(h) == "" and h.room.give_eye(number_in(h, "Oskar"), true) != "", "everybody said yes, and nobody is asked twice in a breath")
	pass_time(6.0)
	is_true(h.room.give_eye(number_in(h, "Oskar"), true) == "", "a friend can be named soon"); pass_time(1.0)
	is_true(o.room.view().eye.in_match == "asked" and o.room.view().eye.mine == "", "and is asked about")
	o.room.answer_eye(false); pass_time(1.0)
	is_true(told_why(h) == "" and h.room.give_eye(number_in(h, "Oskar"), true) != "", "after a no the host has to wait, and keeps what they had")


func test_eye_and_an_ai() -> void:
	var all_ := ridge(["Oskar", "Ines"]); var h: Computer = all_[0]; var o: Computer = all_[1]; var i: Computer = all_[2]
	var rights = part("gods_eye/rights.gd").new(); rights.online = AiLink.new(); rights.online.room = h.room
	rights.scenario_now = func() -> Dictionary: return {"name": "x"}
	h.room.want_eye(["units", "commander"]); pass_time(1.0)
	is_true(h.room.view().eye.on == ["units"], "an AI needs units and orders")
	h.room.want_eye(["units", "control"]); pass_time(1.0)
	for g in [o, i]: g.room.set_ready(true, true)
	pass_time(1.0)
	h.room.want_eye(["units", "control", "commander"]); pass_time(1.0)
	is_true("commander" in o.room.view().eye.on and o.room.view().eye.mine == "" and o.room.view().eye.again, "it's a new question, and names it")
	h.room.want_eye(["units", "control"]); pass_time(1.0)
	for g in [o, i]: g.room.set_ready(true, true)
	pass_time(1.0); h.room.start(); meeting.state = "ready"; o.room.match_open(); i.room.match_open(); pass_time(2.0)
	var now: Dictionary = rights.now()
	is_true(now.on and not now.commander and now.can_ask_commander and now.may == ["units", "control"], "agreed, but not to an AI")
	is_true(rights.ask_commander() == "", "asked in the battle"); pass_time(1.0)
	now = rights.now()
	is_true(now.on and not now.commander and not now.can_ask_commander and o.room.view().eye.more and o.room.view().eye.mine == "", "the rest goes on meanwhile")
	o.room.answer_eye(true); pass_time(1.0); i.room.answer_eye(false); pass_time(1.0)
	now = rights.now()
	is_true(now.on and not now.commander and meeting.data.sbx_eye_on == "1" and o.room.view().eye.mine == "yes" and i.room.view().eye.mine == "yes", "one no, and all is as before")
	is_true(rights.ask_commander() != "", "not again at once"); pass_time(125.0)
	is_true(rights.ask_commander() == "", "but later"); pass_time(1.0)
	for g in [o, i]: g.room.answer_eye(true)
	pass_time(1.0); now = rights.now()
	is_true(now.on and now.commander and now.may == ["units", "control"], "everybody said yes")
	i.room.answer_eye(false); pass_time(1.0); now = rights.now()
	is_true(not now.on and not now.commander, "taken back, it's all off")
	h.room.match_over(); o.room.match_over(); i.room.match_over(); pass_time(1.0)
	h.room.want_eye(h.room.eye.may); pass_time(1.0)
	is_true(h.room.view().eye.on.size() == 5, "all of it is without an AI")
	rights.online = null
	is_true(rights.now().commander, "alone nobody has to agree")
	rights.scenario_now = func() -> Dictionary: return {"gods_eye": ["units", "messages"]}
	is_true(not rights.now().commander, "but the maker can be against it")


class AiLink extends RefCounted:
	var room
	func is_playing() -> bool: return room.running
	func eye_rights(who := 0) -> Dictionary: return room.eye_rights(who)
	func ask_eye(parts: Array) -> String: return room.ask_eye(parts)


func test_eye_only_from_above() -> void:
	var all_ := ridge(["Oskar"]); var h: Computer = all_[0]; var o: Computer = all_[1]
	h.room.want_eye(["units"]); pass_time(1.0)
	var me: int = h.room.view().people.filter(func(p): return p.me)[0].number
	h.room.cast_do({"do": "give", "number": me, "seat": ""}); pass_time(3.0)
	is_true(h.room.seat_of(HOST) == "" and o.room.seat_of(HOST) == "", "the host has no role, and stays without")
	is_true(not h.room.view().advice.any(func(a): return a[0] == "together.advice.no_seat"), "which is meant so")
	o.room.sit("commander"); o.room.set_ready(true, true); pass_time(2.0)
	is_true(h.room.seat_of(2) == "commander", "so their role is free for others: %s" % [h.room.seat_of(2)])
	h.room.start(); pass_time(1.0)
	is_true(h.said.back().m == "play_host" and h.said.back().seat == "" and told_why(h) == "", "it begins so")
	h.room.match_over(); o.room.match_over(); pass_time(4.0)
	h.room.cast_do({"do": "keep", "number": me, "on": false}); pass_time(3.0)
	is_true(h.room.seat_of(HOST) != "", "and a role again if they like")


# Agreeing to somebody who only leads from above isn't agreeing to an opponent who sees everything.
func test_eye_when_the_host_takes_a_side() -> void:
	var all_ := ridge(["Oskar"], {"voss": {"side": "east", "name": "Colonel Voss"}, "guns": {"side": "east", "name": "Guns"}}); var h: Computer = all_[0]; var o: Computer = all_[1]
	var me: int = h.room.view().people.filter(func(p): return p.me)[0].number
	var give := func(seat: String) -> void: h.room.cast_do({"do": "give", "number": me, "seat": seat}); pass_time(1.0)
	give.call(""); h.room.want_eye(["units"]); pass_time(1.0)
	o.room.sit("commander"); o.room.set_ready(true, true); pass_time(1.0)
	is_true(o.room.view().eye.plays.how == "above" and h.room.view().eye.missing.is_empty(), "agreed to a host without a role")
	give.call("voss")
	var v: Dictionary = o.room.view()
	is_true(v.eye.mine == "" and not v.ready and v.eye.plays == {"how": "against", "side": "east", "side_name": "East"}, "the host takes a side against them, so they are asked anew: %s" % [v.eye])
	is_true(h.room.view().eye.missing.size() == 1 and v.eye.again, "the host reads that, and they read why they are asked")
	var late := computer(5, "Late"); come_in(late, "Late"); pass_time(1.0)
	is_true(late.room.view().seats.is_empty() and late.room.view().eye.plays.how == "against", "also somebody who hasn't got the scenario yet reads it: %s" % [late.room.view().eye])
	o.room.set_ready(true, true); pass_time(1.0)
	give.call("guns")
	is_true(o.room.view().ready and o.room.view().eye.mine == "yes", "another role on the same side changes nothing")
	give.call(""); give.call("voss")
	is_true(o.room.view().eye.mine == "", "stepping back and taking it up again does: every text they read belongs to one question")
	o.room.set_ready(true, true); pass_time(1.0)
	give.call("commander")
	is_true(o.room.view().eye.mine == "", "so does the other side")
	var old: String = o.room.view().eye.question
	h.room.want_eye(["units", "effects"])
	o.room.set_ready(true, true, old); pass_time(1.0)
	is_true(o.room.view().eye.mine == "" and not o.room.view().ready, "a yes pressed while the question changed doesn't count for the new one")
	o.room.set_ready(true, true, o.room.view().eye.question); pass_time(1.0)
	is_true(o.room.view().eye.mine == "yes" and o.room.view().ready, "and the next one does")
	give.call(""); o.room.set_ready(true, true); pass_time(1.0)
	h.room.cast_do({"do": "give", "number": me, "seat": "voss"}); h.room.start(); pass_time(1.0)
	is_true(h.said.back().get("m") != "play_host" or told_why(h) != "", "a side taken in the moment of the start doesn't slip through")


# A role from above that is meant for the host is offered to them, and nobody has it before they take it.
func test_eye_is_only_offered_to_the_host() -> void:
	var cast = part("online/cast.gd").new()
	cast.begin({"seats": {"god": {"name": "God", "gods_eye": "yes", "host": true}, "a": {"side": "west"}, "b": {"side": "west"}}}, {"west": 0}, "p"); cast.others_above = true
	cast.look({1: "", 2: ""}, 1, 0.0)
	is_true(cast.role_of(1) == "a" and cast.role_of(2) == "b", "the host has a role like everybody: %s" % [cast.roles])
	cast.look({1: "", 2: cast.wish("god", {})}, 1, 5.0)
	is_true(cast.role_of(2) == "b", "a friend can't take it by themselves")
	cast.look({1: cast.wish("god", {}), 2: cast.wish("b", {})}, 1, 10.0)
	is_true(cast.role_of(1) == "god", "the host can")
	is_true(cast.give(2, "god") and cast.role_of(2) == "god", "and can give it away")


func test_eye_makes_two_of_a_mission_for_one() -> void:
	var h := computer(HOST, "Host"); h.room.open("res://scenario_box/examples/small_battles", "ambush", "everyone", true); come_in(h, "Mira"); pass_time(0.6)
	var o := computer(2, "Oskar"); o.packs = ["res://scenario_box/examples/small_battles"]; come_in(o, "Oskar"); pass_time(6.0)
	is_true(h.room.seat_of(HOST) != "" and h.room.seat_of(2) == "", "one role, and the host has it")
	h.room.cast_do({"do": "give", "number": h.room.view().people.filter(func(p): return p.me)[0].number, "seat": ""}); pass_time(4.0)
	is_true(h.room.seat_of(HOST) == "" and h.room.seat_of(2) != "", "the host leaves it, so the other gets it")
	o.room.set_ready(true, true); pass_time(1.0); h.room.start(); pass_time(1.0)
	is_true(h.said.back().get("m") == "play_host" and h.said.back().seats.size() == 1 and told_why(h) == "", "and they begin, one of them from above: %s" % [h.said.back()])


func number_in(c: Computer, name_: String) -> int: return person(c, name_).number


func eye_of(c: Computer, name_: String) -> Dictionary:
	for w in c.room.view().eye.who:
		if w.name == name_: return w
	return {}


## With `others_too`, as it will be once joined players can use it.
func ridge_for_all(names: Array, more := {}) -> Array:
	var all_ := ridge(names, more)
	for c in all_: c.room.others_too = true
	return all_


func begin_all(all_: Array) -> void:
	all_[0].room.start(); meeting.state = "ready"
	for c in all_.slice(1): c.room.match_open()
	pass_time(2.0)


func test_eye_for_a_player() -> void:
	var all_ := ridge_for_all(["Oskar", "Ines"], {"voss": {"side": "east", "name": "Colonel Voss"}}); var h: Computer = all_[0]; var o: Computer = all_[1]; var i: Computer = all_[2]
	h.room.want_eye(["units", "control", "commander"]); pass_time(1.0)
	o.room.set_ready(true, true); i.room.set_ready(true, true); pass_time(1.0)
	var before: String = meeting.data.sbx_eye
	o.room.give_eye(number_in(o, "Oskar"), true); pass_time(1.0)
	is_true(meeting.data.sbx_eye == before, "nobody gives it to themselves")
	is_true(h.room.give_eye(number_in(h, "Oskar"), true) == "", "the host gives it to a player"); pass_time(1.0)
	is_true(i.room.view().eye.mine == "" and i.room.view().eye.again and not i.room.view().ready, "that is a new question for everybody")
	is_true(eye_of(i, "Oskar").on and eye_of(i, "Oskar").parts == ["units", "control"] and eye_of(i, "Mira").parts == ["units", "control", "commander"] and eye_of(i, "Ines").is_empty(), "with their name, and without the host's AI: %s" % [i.room.view().eye.who])
	is_true(eye_of(h, "Ines") != {} and not eye_of(h, "Ines").on, "the host sees who else could have it")
	o.room.set_ready(true, true); i.room.set_ready(true, true); pass_time(1.0)
	begin_all(all_)
	is_true(h.room.eye_rights(2) == {"why": "", "seat": h.room.seat_of(2), "may": ["units", "control"], "of_role": [], "can_ask": false} and h.room.eye_rights(3).may == [] and h.room.eye_rights(3).why != "", "in the battle they have it, and nobody else: %s" % [h.room.eye_rights(3)])
	is_true(o.room.eye_rights().why == "" and i.room.eye_rights().why != "" and h.room.eye_rights(77).why != "", "their own window knows that, too")
	h.room.give_eye(number_in(h, "Oskar"), false)
	is_true(h.room.eye_rights(2).may == [] and "taken" in h.room.eye_rights(2).why, "taken back, it is gone at once"); pass_time(1.0)
	is_true("taken" in told_why(o) and told_why(h) == "" and i.room.view().eye.mine == "yes" and not eye_of(i, "Oskar").on, "they read why, the host goes on, and nobody was asked")
	is_true(h.room.give_eye(number_in(h, "Oskar"), true) == "" and h.room.eye_rights(2).why == "", "and given back without asking, because all had agreed to them")
	h.room.give_eye(number_in(h, "Mira"), false); pass_time(1.0)
	is_true(told_why(h) != "" and h.room.eye_rights(2).why == "" and h.room.eye_is_on(), "a host can give it away altogether")
	is_true(h.room.give_eye(number_in(h, "Mira"), true) == "" and told_why(h) == "", "and have it again")
	is_true(h.room.give_eye(number_in(h, "Ines"), true) == "", "somebody new is asked about"); pass_time(1.0)
	is_true(o.room.view().eye.more and o.room.view().eye.mine == "" and h.room.eye_rights(3).may == [] and h.room.eye_rights(2).why == "" and told_why(o) == "", "and meanwhile all is as before")
	i.room.answer_eye(true); o.room.answer_eye(false); pass_time(1.0)
	is_true(h.room.eye_rights(3).may == [] and h.room.eye_rights(2).why == "" and told_why(h) == "" and i.room.view().eye.mine == "yes", "also after a no")
	pass_time(125.0)
	is_true(h.room.give_eye(number_in(h, "Ines"), true) == "", "later once more"); pass_time(1.0)
	i.room.answer_eye(true); o.room.answer_eye(true); pass_time(1.0)
	is_true(h.room.eye_rights(3).may == ["units", "control"] and told_why(i) == "", "a yes from everybody: %s" % [h.room.eye_rights(3)])
	o.room.answer_eye(false); pass_time(1.0)
	is_true(told_why(h) != "" and h.room.eye_rights(3).may == [] and h.room.eye_rights(2).may == [], "a yes taken back ends it for all of them")
	o.room.answer_eye(true); pass_time(1.0)
	i.room.match_over(); i.room.leave(); meeting.members.erase(3); pass_time(1.0)
	is_true(h.room.eye_rights(3).may == [] and h.room.eye_rights(2).why == "", "whoever is gone has nothing")
	h.room.match_over(); o.room.match_over(); pass_time(4.0)
	is_true(eye_of(h, "Oskar").on and o.room.view().eye.mine == "yes", "it stays for the next round, and fewer people are no new question")


# From one map to the next in the same pack: `travel` in room.gd does it in this order.
func on_to(h: Computer, folder: String, to: String, roles: Dictionary) -> void:
	h.room.eye.sets_out()
	h.room.choose(folder, to)
	for id in roles: h.room.cast.give(id, roles[id])
	h.room._look()
	h.room.eye.arrives()
	pass_time(1.0)


func test_eye_goes_on_to_the_next_map() -> void:
	var all_ := ridge_for_all(["Oskar"], {"voss": {"side": "east", "name": "Colonel Voss"}}); var h: Computer = all_[0]; var o: Computer = all_[1]
	var folder := home + "/ridge/roles"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/ridge.json"))
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/pack.json"))
	pack.scenarios = ["ridge", "valley", "closed"]; put(folder + "/pack.json", JSON.stringify(pack, "", false))
	put(folder + "/scenarios/valley.json", JSON.stringify(s, "", false))
	s.gods_eye = ["units"]; put(folder + "/scenarios/closed.json", JSON.stringify(s, "", false))
	h.room.want_eye(["units", "control"]); h.room.give_eye(number_in(h, "Oskar"), true); pass_time(1.0)
	o.room.set_ready(true, true); pass_time(1.0)
	var asked: String = meeting.data.sbx_eye
	var roles := {HOST: h.room.seat_of(HOST), 2: h.room.seat_of(2)}
	is_true(o.room.view().eye.mine == "yes" and not o.room.view().travels, "a yes before the first map")
	on_to(h, folder, "valley", roles)
	is_true(h.room.scenario == "valley" and meeting.data.sbx_eye == asked and h.room.eye.answer_of(2) == "yes" and eye_of(o, "Oskar").on, "the same people with the same: the yes goes on")
	pass_time(3.0)
	is_true(meeting.data.sbx_eye == asked, "and stays")
	on_to(h, folder, "closed", roles)
	is_true(meeting.data.sbx_eye != asked and "closed" in meeting.data.sbx_eye and h.room.eye.answer_of(2) == "", "something else on that map is a new question: %s" % [meeting.data.sbx_eye])
	o.room.set_ready(true, true); pass_time(1.0)
	on_to(h, folder, "valley", {HOST: roles[2], 2: roles[HOST]})
	is_true("valley" in meeting.data.sbx_eye and h.room.eye.answer_of(2) == "", "so are other sides")
	o.room.set_ready(true, true); pass_time(1.0)
	asked = meeting.data.sbx_eye
	h.room.choose(folder, "ridge"); pass_time(1.0)
	is_true(meeting.data.sbx_eye != asked and h.room.eye.answer_of(2) == "", "and a map that the host picks by hand")
	o.room.set_ready(true, true); pass_time(1.0)
	on_to(h, folder, "valley", {HOST: h.room.seat_of(HOST), 2: h.room.seat_of(2)})
	is_true(h.room.eye.answer_of(2) == "yes", "from there on again")
	h.room.give_eye(number_in(h, "Mira"), false); h.room.want_eye(["units"]); pass_time(1.0)
	is_true("valley" in meeting.data.sbx_eye and h.room.eye.answer_of(2) == "", "what changes afterwards is asked for the new map: %s" % [meeting.data.sbx_eye])
	# Somebody less needs no new yes, and what was taken stays taken. Whoever is new has said nothing yet, so it is off.
	h.room.want_eye(["units", "control"]); h.room.give_eye(number_in(h, "Mira"), true); pass_time(1.0)
	o.room.set_ready(true, true); pass_time(1.0)
	asked = meeting.data.sbx_eye
	h.room._eye_say[HOST] = false
	on_to(h, folder, "valley", {HOST: h.room.seat_of(HOST), 2: h.room.seat_of(2)})
	is_true(meeting.data.sbx_eye == asked and h.room.eye.answer_of(2) == "yes" and not eye_of(o, "Mira").on and eye_of(o, "Oskar").on, "somebody less needs no new yes")
	on_to(h, folder, "ridge", {HOST: h.room.seat_of(HOST), 2: h.room.seat_of(2)}); pass_time(1.0)
	is_true(not eye_of(o, "Mira").on and h.room.eye.answer_of(2) == "yes", "and what was taken stays taken on the map after it")
	var i := computer(3, "Ines"); i.packs = [folder]; i.room.others_too = true; come_in(i, "Ines"); pass_time(4.0)
	on_to(h, folder, "valley", {HOST: h.room.seat_of(HOST), 2: h.room.seat_of(2)}); pass_time(2.0)
	is_true(h.room.eye.answer_of(3) == "" and h.room.eye.why_not({2: "Oskar", 3: "Ines"}, 2) != "", "somebody new has agreed to nothing, so it waits for them")
	meeting.data.sbx_trip = "1"
	is_true(o.room.view().travels, "the others read that it goes on by itself")


# The checker doesn't know limits yet, so they are put into the scenarios here, on every computer.
func test_eye_with_limits() -> void:
	var all_ := ridge_for_all(["Oskar"], {"voss": {"side": "east", "name": "Colonel Voss"}}); var h: Computer = all_[0]; var o: Computer = all_[1]
	var folder := home + "/ridge/roles"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/ridge.json"))
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/pack.json"))
	pack.scenarios = ["ridge", "valley", "closed"]; put(folder + "/pack.json", JSON.stringify(pack, "", false))
	for n in ["valley", "closed"]: put(folder + "/scenarios/%s.json" % n, JSON.stringify(s, "", false))
	var little := {"resources": {"infantry": {"name": "Infantry", "each_minute": 0}}, "can": {"squads": {"do": "bring", "units": ["rifles"], "costs": {"infantry": 1}, "for_each": "man", "places": ["pass"]}, "smoke": {"do": "smoke", "most": 2}}}
	var much: Dictionary = little.duplicate(true); much.can.smoke.most = 9
	var start := {"valley": 60, "closed": 90}
	for c in all_:
		c.room.eye_role = part("gods_eye/rights.gd").of_role
		c.room.open_pack = func(f):
			var r = open_pack(f)
			for n in r.scenarios if r != null else {}:
				r.scenarios[n].gods_eye = little
				r.scenarios[n].seats.voss.gods_eye = much
				r.scenarios[n].get_or_add("values", {}).infantry = {"type": "number", "start": start.get(n, 60), "least": 0, "most": 100}
			return r
		c.room._reader = c.room.open_pack.call(folder); c.room._cast_is = []
	pass_time(1.0)
	h.room.want_eye(["units", "effects", "control"]); h.room.give_eye(number_in(h, "Oskar"), true); h.room.give_eye(number_in(h, "Mira"), false)
	on_to(h, folder, "valley", {HOST: "scouts", 2: "truck"}); pass_time(4.0)
	o.room.set_ready(true, true); pass_time(1.0)
	var w := eye_of(o, "Oskar")
	is_true(w.on and w.parts == ["units", "effects"], "only the parts that the limits need: %s" % [w])
	is_true(w.limits != null and w.limits.do.size() == 2 and w.limits.do[1].most == 2 and w.limits.do[0].places and w.limits.have[0].name == "Infantry" and w.limits.have[0].start == 60, "and what they are, in the question: %s" % [w.limits])
	is_true(h.room.eye.answer_of(2) == "yes", "a yes to that")
	var asked: String = meeting.data.sbx_eye
	on_to(h, folder, "ridge", {HOST: "scouts", 2: "truck"}); pass_time(1.0)
	is_true(meeting.data.sbx_eye == asked and h.room.eye.answer_of(2) == "yes", "the same limits go on to the next map")
	on_to(h, folder, "closed", {HOST: "scouts", 2: "truck"}); pass_time(1.0)
	is_true(meeting.data.sbx_eye != asked and h.room.eye.answer_of(2) == "", "30 men more at the start are a new question")
	o.room.set_ready(true, true); pass_time(1.0); asked = meeting.data.sbx_eye
	h.room.cast.give(2, "voss"); pass_time(1.0)
	is_true(eye_of(o, "Oskar").parts == ["units", "effects"] and eye_of(o, "Oskar").limits.do[1].most == 9 and h.room.eye.answer_of(2) == "", "with the same parts, but more of them, a yes to the smaller limits doesn't count: %s" % [meeting.data.sbx_eye])
	o.room.set_ready(true, true); pass_time(1.0)
	begin_all(all_)
	is_true(h.room.eye_rights(2).why == "" and h.room.eye_rights(2).seat == "voss", "in the battle they have it: %s" % [h.room.eye_rights(2)])
	h.room._reader.scenarios.closed.seats.voss.gods_eye = little
	is_true(h.room.eye_rights(2).why != "", "never with other limits than the agreed ones")
	h.room._reader.scenarios.closed.seats.voss.gods_eye = much
	var here: Dictionary = h.room.eye.who(h.room.eye.agreed_to())
	is_true(here.keys() == [2] and here[2].limits.length() == 12, "the question holds a mark of them")
	o.room._reader = null
	is_true(o.room._limits_in_words(2, here[2]) == {} and o.room._limits_in_words(2, {"limits": ""}) == null, "without the scenario one reads that there are limits")


# The host stands in for somebody with limits: with theirs, or they could do more than anybody agreed to.
func test_eye_limits_of_whoever_is_away() -> void:
	var all_ := ridge_for_all(["Oskar"]); var h: Computer = all_[0]
	var one: RefCounted = h.room.eye
	one.known = part("gods_eye/rights.gd").PARTS; one.may = one.known
	one.begin(one.known, "x"); one._wanted = ["units", "control"]
	one.give_to({2: {"side": "", "role": ["units"], "limits": "abcabcabcabc"}}, "")
	meeting.data.sbx_eye_on = "1"; one._alone = 99.0
	h.room.role = "host"; h.room.running = true
	h.room.eye_limits = func(_s, seat): return {"print": "abcabcabcabc"} if seat == h.room.seat_of(2) else {}
	var here: Dictionary = h.room._in_it(); here.erase(2)
	is_true(one.stands_in({}), "nobody of them is there")
	is_true(one.who(one.question())[2] == {"side": "", "parts": ["units"], "limits": "abcabcabcabc"}, "read back: %s" % [one.question()])
	if h.room._in_it().is_empty():
		is_true(h.room.eye_rights(HOST).may == ["units"] and h.room.eye_rights(HOST).seat == h.room.seat_of(2), "then theirs count: %s" % [h.room.eye_rights(HOST)])
	else:
		is_true(false, "somebody is still in it: %s" % [h.room._in_it()])


func test_eye_for_a_role() -> void:
	# The checker still refuses a word that isn't built to its end ("soon"). Here it counts already, only in this test.
	var word: Dictionary = words.parts.seats.fields.get("gods_eye", {}); var soon = word.get("soon"); word.erase("soon")
	_eye_for_a_role()
	if soon != null: word["soon"] = soon


func _eye_for_a_role() -> void:
	var god := {"god": {"side": "west", "name": "God", "gods_eye": ["units", "messages"]}, "voss": {"side": "east", "name": "Colonel Voss"}}
	var all_ := ridge(["Oskar", "Ines"], god); var h: Computer = all_[0]; var o: Computer = all_[1]; var i: Computer = all_[2]
	for c in all_: c.room.eye_role = part("gods_eye/rights.gd").of_role
	pass_time(1.0)
	is_true(meeting.data.sbx_eye == "", "while only the host can have it, a role changes nothing")
	h.room.leave(); o.room.leave(); i.room.leave(); all = {}; meeting = Meeting.new()
	all_ = ridge_for_all([], god); h = all_[0]; h.room.eye_role = part("gods_eye/rights.gd").of_role
	h.room.choose(home + "/ridge/roles", "ridge"); h.room._cast_is = []; h.room.eye.begin([], ""); pass_time(1.0)
	is_true(h.room.view().eye.switched and h.room.view().eye.on == [], "a scenario with a role for it begins with it switched on, but nobody has that role: %s" % [h.room.view().eye])
	o = computer(2, "Oskar"); o.packs = [home + "/ridge/roles"]; come_in(o, "Oskar"); o.room.others_too = true; pass_time(6.0)
	o.room.sit("god"); pass_time(2.0)
	is_true(eye_of(o, "Oskar").on and eye_of(o, "Oskar").parts == ["units", "messages"] and o.room.view().eye.who.size() == 1 and o.room.view().eye.plays.how == "none", "whoever has the role has it, and nobody else: %s" % [o.room.view().eye])
	o.room.sit("scouts"); pass_time(2.0)
	is_true(meeting.data.sbx_eye == "" and o.room.view().eye.on == [], "without it no longer: %s" % meeting.data.sbx_eye)
	h.room.give_eye_to_role("scouts", true); pass_time(1.0)
	is_true(eye_of(o, "Oskar").on and eye_of(o, "Oskar").parts == ["units", "messages"], "a role that the host marks")
	h.room.give_eye(number_in(h, "Oskar"), false); pass_time(1.0)
	is_true(o.room.view().eye.on == [], "the host's word about somebody goes first")
	h.room.give_eye_to_role("scouts", false); h.room.give_eye_to_role("scouts", true); pass_time(1.0)
	is_true(eye_of(o, "Oskar").on, "until they say otherwise")
	o.room.set_ready(true, true); pass_time(1.0)
	begin_all([h, o])
	is_true(h.room.eye_rights(2).may == ["units", "messages"] and told_why(h) != "", "while they are there, the host hasn't got it")
	for t in 40: h.room.battle_goes_on(500.0 + t * 0.5)
	is_true(told_why(h) != "", "however long that is")
	o.room.match_over(); pass_time(3.0)
	for t in 28: h.room.battle_goes_on(520.0 + t * 0.5)
	for t in 100: h.room.battle_goes_on(533.5)
	h.room.battle_goes_on(20.0)
	is_true(not 2 in h.room.in_battle() and told_why(h) != "" and h.room.eye_rights().may.is_empty(), "nor for the first moments without them, in a pause, or when the clock is set: %s" % [h.room.eye_rights()])
	for t in 6: h.room.battle_goes_on(20.0 + t * 0.5)
	is_true(told_why(h) == "", "but after a while")
	h.room.eye._alone = 0.0
	o.room.leave(); meeting.members.erase(2); pass_time(1.0); h.room.battle_goes_on(23.0)
	is_true(told_why(h) == "" and h.room.eye_rights().may == ["units", "messages"], "without them the host stands in, as all agreed to: %s" % [h.room.eye_rights()])
	h.room.match_over(); pass_time(1.0)
	h.room.want_eye([]); pass_time(1.0)
	is_true(meeting.data.sbx_eye == "" and not h.room.view().eye.switched, "off is off for all")


func test_eye_role_from_above() -> void:
	var cast: RefCounted = part("online/cast.gd").new()
	var god := {"seats": {"god": {"name": "God", "gods_eye": "yes"}, "a": {"side": "west"}, "b": {"side": "east"}}}
	cast.begin(god, {"west": 0, "east": 1}, "p"); cast.others_above = true
	cast.look({1: "", 2: "", 3: ""}, 1, 0.0)
	is_true(cast.role_of(1) == "a" and cast.role_of(2) == "b" and cast.role_of(3) == "", "nobody is God without having asked")
	cast.look({1: "", 2: "", 3: cast.wish("god", {})}, 1, 5.0)
	is_true(cast.role_of(3) == "god" and cast.turns() == "sides", "but whoever asks is, and nobody counts them")
	cast.turn()
	is_true(cast.role_of(1) == "b" and cast.role_of(2) == "a" and cast.role_of(3) == "god", "they stay up there when the sides are swapped")
	cast.give(2, "")
	is_true(cast.team_to_watch(-1) == 1, "and they watch on a side where somebody plays")
	cast.others_above = false; cast.begin(god, {"west": 0, "east": 1}, "p")
	cast.look({1: "", 2: cast.wish("god", {})}, 1, 0.0)
	is_true(cast.role_of(2) != "god", "with the switch off only the host can be")
	god.seats.god.host = true; cast.others_above = true; cast.begin(god, {"west": 0, "east": 1}, "p")
	cast.look({2: cast.wish("god", {}), 1: ""}, 1, 0.0)
	is_true(not cast.roles.has("god") and cast.role_of(1) != "" and cast.role_of(2) != "", "one that is the host's is only offered to them: %s" % [cast.roles])
	# Their view opens by itself only if nobody waits for their orders: with a side, that depends on whose the men are.
	var held := {"seats": {"god": {"side": "west", "gods_eye": "yes"}, "a": {"side": "west"}, "up": {"gods_eye": "yes"}}, "groups": {"men": {"side": "west", "seat": "a"}, "help": {"side": "west", "owner": "story"}, "they": {"side": "east"}}}
	is_true(cast.only_from_above(held, "god") and cast.only_from_above(held, "up") and not cast.only_from_above(held, "a"), "a God of the west whose men are all somebody else's is only up there")
	for own in [{"seat": "god"}, {"owner": "player"}, {"owner": "ai", "players": true}]:
		held.groups.own = {"side": "west"}.merged(own)
		is_true(not cast.only_from_above(held, "god"), "but not with men to lead: %s" % own)
	var eye: RefCounted = part("online/gods_eye.gd").new(); eye.battle = {"shades": ShadesNoted.new()}
	eye.begin(god, "a"); eye.tick_guest(0.1); var below: int = eye.battle.shades.looks
	eye.begin(god, "god"); eye.tick_guest(0.1)
	is_true(below == 1 and eye.battle.shades.looks == 1, "from above no unit has the colour of somebody else's")


# With the desk of a battle that others use, too: who is up there, who changed something, and from whom it is taken.
func test_eye_desk_of_others() -> void:
	var o: Node = part("online/online.gd").new(); var mode := ModeWithDesk.new()
	var signs := []
	o.room = {"parcels": part("send/parcel.gd")}
	o.story = StoryNoted.new(); o.story.signs = signs
	o.eye = part("online/gods_eye.gd").new(); o.eye.story = o.story
	o.eye.host_name = func() -> String: return "Mira"
	o.eye.name_of = func(id: int) -> String: return {22: "Oskar", 33: "Tariq"}[id]
	o._eye_mode = mode
	o._eye_showed(true)
	is_true(signs.back().on and not signs.back().has("names"), "without a way to know people it is the host, as today")
	mode.open = false; o.number_in_battle = func(id: int) -> int: return {22: 1, 33: -1}[id]
	mode.desk.up = [1]; o._eye_showed(true)
	is_true(signs.back().get("names") == ["Oskar"], "a friend is up there, and the host isn't: %s" % [signs.back()])
	is_true(o.helped_by().is_empty(), "nobody has changed anything yet")
	mode.desk.changed_by = {0: true}
	is_true(o.helped_by().is_empty(), "the host alone is named as before")
	mode.desk.changed_by = {0: true, 1: true}
	is_true(o.helped_by() == ["Mira", "Player 1"], "all who changed something: %s" % [o.helped_by()])
	mode.desk.up = []; o._eye_showed(false)
	is_true(not signs.back().on, "and down again")
	o._eye_is_lost(33); o._eye_is_lost(0); o._eye_is_lost(22)
	is_true(mode.desk.gone == [1], "only whoever is in the battle loses what they led: %s" % [mode.desk.gone])
	mode.free(); is_true(o.helped_by().is_empty(), "nor does it trip when the mode is gone")
	o.free()


class ModeWithDesk extends Node:
	var open := true
	var used := false
	var desk := DeskNoted.new()
	func is_open() -> bool: return open


class DeskNoted extends RefCounted:
	var up := []
	var gone := []
	var changed_by := {}
	var name_of := func(who: int) -> String: return "Player %d" % who
	func is_in(who: int) -> bool: return who in up
	func lost(who: int, _why := "") -> void: gone.append(who)


class StoryNoted extends RefCounted:
	var signs := []
	func tells() -> bool: return true
	func present() -> Dictionary: return {22: "a", 33: "b"}
	func pass_on(message: Dictionary) -> void: signs.append(message)


class ShadesNoted extends RefCounted:
	var looks := 0
	func tick(_seconds: float, _is_not_mine: Callable) -> void: looks += 1
	func let_go() -> void: pass


# A few evenings in which everybody presses whatever there is, in any order and with Steam's delays. Whenever the host has it,
# everybody in the battle has said yes, to just these parts and to the side that the host plays for.
func test_eye_never_without_a_yes() -> void:
	seed(2412)
	var had := 0; var wrong := []; var asked_again := 0; var meanwhile := 0
	var others_had := 0; var wrong_people := []
	for evening in 10:
		for c in all.values(): c.room.leave()
		all = {}; meeting = Meeting.new()
		var for_all := evening >= 6
		var all_: Array = (ridge_for_all if for_all else ridge).call(["Oskar", "Ines"], {"voss": {"side": "east", "name": "Colonel Voss"}, "guns": {"side": "east", "name": "Guns"}})
		var h: Computer = all_[0]
		var parts: Array = h.room.eye.known + ["commander"]
		var meant := {}                    # id -> {question: what they had before them when they said yes to it}
		var no := {}                       # id -> when they said no. With a slow Steam the host hears it up to 2 seconds later
		var time := 0.0
		for c in all.values(): c.lobby.slow = [0.2, 2.0] if evening % 2 == 1 else []
		for i in 160:
			var g: Computer = all_[randi_range(1, 2)]
			var here: bool = meeting.members.has(g.id)
			match randi_range(0, 11):
				0: h.room.want_eye(parts.filter(func(_p): return randf() < 0.7))
				1, 2: h.room.cast_do({"do": "give", "number": h.room.view().people.filter(func(p): return p.me)[0].number, "seat": ["", "commander", "voss", "guns", "scouts"].pick_random()})
				3, 4, 5:
					if here:
						var v: Dictionary = g.room.view().eye
						var yes := randf() < 0.85
						if v.again: asked_again += 1
						# Now and then the host changes something while they press.
						if randf() < 0.2:
							h.room.want_eye(parts.slice(0, randi_range(1, 6)))
						if g.room.running: g.room.answer_eye(yes, v.question)
						else: g.room.set_ready(true, yes, v.question)
						if v.question != g.room.eye.question() and yes: continue
						if yes: meant.get_or_add(g.id, {})[v.question] = [v.on.duplicate(), v.plays.side]
						else: meant.get_or_add(g.id, {}).erase(v.question); no[g.id] = time
				6: if here: g.room.sit(["commander", "voss", "guns", "scouts"].pick_random())
				7, 8:
					if not h.room.running and h.room.start() == "":
						meeting.state = "ready"
						for x in [all_[1], all_[2]]:
							if meeting.members.has(x.id): x.room.match_open()
				9: if h.room.running: h.room.ask_eye(parts if randf() < 0.7 else ["units"])
				10:
					if h.room.running and randf() < 0.5:
						h.room.match_over()
						for x in [all_[1], all_[2]]:
							if x.room.role != "": x.room.match_over()
				11:
					if randf() < 0.3:
						if here: g.room.leave(); meeting.members.erase(g.id); meant.erase(g.id)
						else: come_in(g, "Again")
			var took := 0
			if for_all and randf() < 0.25:
				var to: Array = h.room.view().people.filter(func(p): return p.name != "Mira" or randf() < 0.3)
				if not to.is_empty():
					var one: Dictionary = to.pick_random(); var on := randf() < 0.6
					h.room.give_eye(one.number, on)
					if not on: took = h.room._numbers.find_key(one.number)
				if randf() < 0.3: h.room.give_eye_to_role(["commander", "voss"].pick_random(), randf() < 0.6)
			for step in randi_range(1, 8):
				if step > 0:
					pass_time(STEP)
					time += STEP
				for id in [2, 3] if for_all and h.room.running else []:
					var may: Array = h.room.eye_rights(id).may
					if may.is_empty(): continue
					others_had += 1
					var asked_: String = h.room.eye.agreed_to()
					if id == took or not id in h.room.in_battle() or h.room.eye.who(asked_).get(id, {}).get("parts", []) != may:
						wrong_people.append([evening, i, id, "has it", may, asked_])
					for x in h.room.in_battle():
						var yes_to: Array = meant.get(x, {}).get(asked_, [])
						if yes_to.is_empty() and not (evening % 2 == 1 and time - no.get(x, -9.0) < 2.5):
							wrong_people.append([evening, i, id, "without a yes of", x, asked_])
				if not h.room.running or told_why(h) != "" or h.room.eye.granted().is_empty():
					continue
				had += 1
				if h.room.eye.is_more(): meanwhile += 1
				var asked_for: String = h.room.eye._before if h.room.eye.is_more() else h.room.eye.question()
				var plays: Dictionary = h.room._host_plays()
				for id in h.room.in_battle():
					var said: Array = meant.get(id, {}).get(asked_for, [])
					if said.is_empty() and evening % 2 == 1 and time - no.get(id, -9.0) < 2.5:
						continue
					if said.is_empty() or said[0] != h.room.eye_rights().may or plays.side != "" and said[1] != plays.side:
						wrong.append([evening, i, id, said, h.room.eye_rights().may, plays.side])
	is_true(wrong_people.is_empty() and others_had > 50, "nor has a player it without that (%d): %s" % [others_had, wrong_people.slice(0, 3)])
	is_true(had > 50 and asked_again > 5 and meanwhile > 0, "the host had it now and then, others were asked again, or for more: %d, %d, %d" % [had, asked_again, meanwhile])
	is_true(wrong.is_empty(), "never without a yes to just that: %d times, first %s" % [wrong.size(), wrong.slice(0, 3)])


func test_eye_from_the_start_and_odd_marks() -> void:
	var h := computer(HOST, "Host"); h.room.open("res://dev/tests/night_bridge", "bridge", "everyone", true); come_in(h, "Ana"); pass_time(0.6)
	is_true(h.room.view().eye.on.size() == 5, "opened with it")
	var row := {"lobby": 1, "host": "Ana", "people": 1, "state": "open", "same_game": true, "locked": false, "removed": false, "marks": meeting.data}
	is_true(h.room.listed([row])[0].eye, "and the list says so")
	for text in ["", ";", ";;;", "x", "1.a;nonsense", ";" + "units,".repeat(9000), "units", "\n;\n"]:
		var parts: Array = h.room.eye.read(text)
		is_true(parts.size() <= 1 and (text.length() > 100 or parts.is_empty()), "a mark that makes no sense: %s" % text.left(20))
	h.room.start(); pass_time(1.0)
	is_true(told_why(h) == "", "nobody else there, nobody to ask")


# Two computers in a match.
func in_a_match() -> Array:
	var h := hosted()
	var g := computer(2, "Bo"); g.packs = ["res://dev/tests/night_bridge"]; come_in(g, "Bo"); pass_time(5.0)
	is_true(not no_line(h) and not no_line(g), "a connection while everybody is in the lobby")
	h.room.start()
	is_true(no_line(h), "the host closes it before the match")
	meeting.state = "ready"; pass_time(1.0)
	is_true(no_line(g), "and the guest before going in")
	g.room.match_open(); pass_time(2.0)
	h.said.clear(); g.said.clear()
	return [h, g]


func test_no_line_in_a_match() -> void:
	var both := in_a_match(); var h: Computer = both[0]; var g: Computer = both[1]
	h.room.match_over(); pass_time(10.0)
	is_true(h.steam.ends.is_empty() and no_line(g), "the host is back, but doesn't call somebody who is still in the match")
	g.room.match_over(); pass_time(2.0)
	is_true(no_line(g), "nor right after it")
	pass_time(8.0)
	is_true(g.room.line._lines.get(HOST, {}).get("open", false) and h.room.line._lines[2].open, "then it opens again")
	h.lobby.start_match(0, h.room.team_for); pass_time(1.0)
	is_true(no_line(h) and no_line(g), "a match that began in another way closes it as well")


func test_a_broken_off_scenario_goes_on() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0)
	g.room.taker.yes(); g.room.tick(STEP); h.room.tick(STEP)
	is_true(g.room.taker.state == "getting", "on its way")
	h.room.start(); pass_time(100.0)
	is_true(g.room.taker.state == "getting", "a long match is no reason to give up")
	h.room.match_over(); pass_time(10.0)
	is_true(g.room.taker.state == "ready", "the rest comes afterwards: " + g.room.taker.state)


func heard(c: Computer) -> Array:
	return c.said.filter(func(m): return m.m == "heard").map(func(m): return m.message)


func test_notes() -> void:
	var both := in_a_match(); var h: Computer = both[0]; var g: Computer = both[1]
	var long := {"m": "story", "show": {"m": "ask", "choices": range(40).map(func(k): return "\u6f22\n\"%d " % k + "\u6f22".repeat(500))}}
	var sent := []
	for k in 300:
		var message: Dictionary = {"m": "story", "show": {"m": "card", "text": "Nr. %d \u00e4" % k}} if k != 150 else long
		while not h.room.notes.post(2, message): pass_time(STEP)
		sent.append(message)
		if k == 100: is_true(g.room.notes.post(HOST, {"m": "answer", "do": "choice", "ask": 1, "choice": 2}), "an answer in between")
	pass_time(10.0)
	is_true(heard(g) == sent, "everything arrives, once and in order: %d" % heard(g).size())
	is_true(heard(h) == [{"m": "answer", "do": "choice", "ask": 1.0, "choice": 2.0}] and h.said.back().from == 2, "answers too")
	is_true(meeting.members.values().all(func(p): return p.marks.values().all(func(v): return v.to_utf8_buffer().size() < 8192)), "no note is longer than Steam takes")
	var before := [h.lobby.writes, g.lobby.writes]; pass_time(8.0)
	is_true(before == [h.lobby.writes, g.lobby.writes], "nothing is written when nothing is new")
	for k in 200: h.room.notes.post(2, {"m": "story", "show": {"m": "card", "text": str(k)}}); pass_time(STEP)
	is_true(h.lobby.writes - before[0] <= 22, "at most two versions a second: %d in ten" % (h.lobby.writes - before[0]))
	# In again, in the same match.
	g.room.match_over(); g.said.clear(); g.room.match_open(); pass_time(2.0)
	h.said.clear(); pass_time(2.0); g.said.clear()
	g.room.notes.post(HOST, {"m": "answer", "do": "here"}); h.room.notes.post(2, {"m": "story", "show": {"m": "card", "text": "anew"}}); pass_time(2.0)
	is_true(heard(g).size() == 1 and heard(g)[0].show.text == "anew" and heard(h) == [{"m": "answer", "do": "here"}], "whoever comes in again begins anew: %s %s" % [heard(g), heard(h)])
	# The last words still arrive, and nothing of this match counts in the next one.
	h.room.notes.post(2, {"m": "story", "show": {"m": "end", "result": "won"}}); h.room.match_over(); pass_time(1.0)
	is_true(heard(g).back().show.m == "end", "the end arrives although the host is out already")
	g.room.match_over(); pass_time(8.0); h.said.clear(); g.said.clear()
	h.room.start(); meeting.state = "ready"; g.room.match_open(); pass_time(3.0)
	is_true(heard(g).is_empty() and heard(h).is_empty() and h.room.notes._lines.has(2), "an old note says nothing in a new match")
	meeting.members.erase(2); pass_time(1.0)
	is_true(not h.room.notes.post(2, {"m": "story"}), "nothing for somebody who left")


func test_in_again() -> void:
	var both := in_a_match(); var h: Computer = both[0]; var g: Computer = both[1]
	is_true(h.room.in_battle() == [2] and not g.room.view().can_go_in, "Bo is in the battle")
	g.room.match_over(); pass_time(6.0)
	is_true(h.room.in_battle() == [] and g.said.is_empty() and g.room.view().can_go_in, "out, still in the lobby, and not pulled in again")
	is_true(no_line(g) and no_line(h), "without a connection of ours")
	g.room.go_in(); pass_time(2.0)
	is_true(g.said.map(func(m): return m.m) == ["play_guest"] and h.room.in_battle() == [2], "in again: %s" % [g.said])


func test_clock() -> void:
	var both := in_a_match(); var h: Computer = both[0]; var g: Computer = both[1]
	var state := [0.0, 0.0, 0.0]     # time, what the guest shows, largest difference
	var go := func(seconds: float, speed: float) -> void:
		for k in int(seconds / STEP):
			state[0] += STEP * speed; h.room.notes.set_time(state[0]); g.times.clear()
			pass_time(STEP)
			if not g.times.is_empty(): state[1] = g.times.back()[0]; g.set_meta("speed", g.times.back()[1])
			else: state[1] += STEP * g.get_meta("speed", 0.0)
			state[2] = maxf(state[2], absf(state[0] - state[1]))
	go.call(5.0, 1.0); state[2] = 0.0
	var before := h.lobby.writes
	go.call(30.0, 1.0)
	is_true(h.lobby.writes - before <= 4 and state[2] < 0.6, "a steady clock needs few words: %d, %.2f" % [h.lobby.writes - before, state[2]])
	for speed in [0.0, 1.0, 0.4, 3.0, 0.0]: go.call(8.0, speed)
	is_true(state[2] < 3.2 and absf(state[0] - state[1]) < 0.6, "pause, slow and fast: at most %.2f wrong, and right again" % state[2])


func test_hostile_notes() -> void:
	var both := in_a_match(); var h: Computer = both[0]; var g: Computer = both[1]
	var name: String = h.room.notes._lines[2].name
	var key := "sbx_note2"
	for text in ["x", name, name + " 0", name + " 0 1", name + " -1 -5\n.{}", name + " 999999999 1", name + " 0 1\n.{\"m\":5}", name + " 0 1\n.[[[[[[[[[[[[", name + " 0 5\n.{\"m\":\"story\"}",
			name + " 0 99999999999999999999\n.{\"m\":\"story\"}", name + " 0 1\n" + "+".repeat(9000), "\n\n\n", name + " 0 2\n.{\"m\":\"mods\",\"list\":[]}"]:
		for k in 3:
			meeting.members[HOST].marks[key] = text; g.room.notes.tick(STEP, [HOST])
			meeting.members[2].marks["sbx_note"] = text; h.room.notes.tick(STEP, [2])
	is_true(heard(g).is_empty() and heard(h).is_empty(), "nonsense says nothing: %s %s" % [heard(g), heard(h)])
	for k in range(3, 400):
		meeting.members[HOST].marks[key] = "%s 0 %d\n+%s" % [name, k, "x".repeat(6000)]; g.room.notes.tick(STEP, [HOST])
	is_true(g.room.notes._lines[HOST].part.length() <= 128 * 1024, "a message without an end doesn't fill the memory")
	for text in ["x", "%s nan 1" % h.room.notes._run, "%s 1e30 1" % h.room.notes._run, "%s 5" % h.room.notes._run, "0 5 1"]:
		g.times.clear(); meeting.members[HOST].marks["sbx_clock"] = text; g.room.notes.tick(STEP, [HOST])
		is_true(g.times.is_empty(), "no such time: " + text)
	var x := computer(3, "Eve"); come_in(x, "Eve"); g.said.clear()
	meeting.members[3].marks["sbx_note2"] = name + " 0 1\n.{\"m\":\"story\"}"; meeting.members[3].marks["sbx_note"] = name + " 0 1\n.{\"m\":\"story\"}"
	pass_time(1.0)
	is_true(heard(g).is_empty(), "another guest can't tell the story")


func test_no_box() -> void:
	var h := hosted()
	var g := computer(2, "Cy"); come_in(g, "Cy", false)
	meeting.members[2].marks = {}
	pass_time(3.0)
	is_true(meeting.lines.is_empty(), "their mark may still come")
	pass_time(10.0)
	is_true(meeting.lines.size() == 1 and h.steam.sent.is_empty() and h.steam.ends.is_empty(), "one line in the chat, and no contact")
	is_true(person(h, "Cy").state == "no_box" and h.room.view().advice.any(func(a): return a[0] == "together.advice.no_box" and a[1].names == "Cy"), "the host is told")
	is_true(h.room.start() == "", "and may start")


func test_who_the_game_keeps_out() -> void:
	var h := hosted()
	var g := computer(2, "Di"); meeting.out = [2]; come_in(g, "Di")
	pass_time(8.0)
	is_true(h.steam.sent.is_empty() and not h.room.giver.guests.has(2) and g.room.view().door, "nothing is sent to somebody at the door")
	meeting.out = []; pass_time(3.0)
	is_true(g.room.taker.state == "offered", "but as soon as the game lets them in")
	meeting.out = [2]; pass_time(1.0)
	var sent: int = h.steam.sent[2]
	g.room.taker.yes(); pass_time(5.0)
	is_true(h.steam.sent[2] == sent, "and nothing any more once removed")


func test_guests_dont_talk_to_each_other() -> void:
	hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo")
	var x := computer(3, "Eve"); come_in(x, "Eve")
	pass_time(5.0)
	is_true(not g.room.may_talk(3) and g.room.may_talk(HOST) and x.steam.sent.get(2, 0) == 0, "only with the host")
	x.room.line._lines[2] = {"handle": 0, "open": false, "again": 0.0}
	pass_time(5.0)
	is_true(not g.steam.ends.values().any(func(e): return e.to == 3), "a call from another guest isn't taken")


func test_another_scenario() -> void:
	var folder := home + "/night_bridge"
	copy("res://dev/tests/night_bridge", folder)
	var h := hosted(folder)
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
	var first: String = g.room.pack
	var s = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/bridge.json")); s["note"] = "changed"
	put(folder + "/scenarios/bridge.json", JSON.stringify(s))
	is_true(h.room.start() != "" and not h.room.running, "a changed file goes to the others first")
	pass_time(10.0)
	is_true(g.room.pack != first and g.room.pack != "" and h.room.start() == "", "then it starts")


func test_opening_twice() -> void:
	var h := hosted(); pass_time(1.0)
	h.room.open("res://dev/tests/waves", open_pack("res://dev/tests/waves").scenarios.keys()[0])
	is_true(h.room.pack == "res://dev/tests/night_bridge" and h.room.scenario == "bridge", "a lobby that is open keeps its scenario: %s" % h.room.pack)


func test_already_here() -> void:
	hosted()
	var g := computer(2, "Bo"); g.packs = ["res://dev/tests/night_bridge"]; come_in(g, "Bo"); pass_time(5.0)
	is_true(g.room.taker.state == "ready" and g.room.pack == "res://dev/tests/night_bridge", "no question when it is installed already")


# The host's copy lacks a recording and its music. One player has both files, another gets the pack from the host.
func test_the_host_lacks_sounds() -> void:
	var theirs := home + "/theirs/night_bridge"; var hosts := home + "/hosts/night_bridge"
	copy(ProjectSettings.globalize_path("res://dev/tests/night_bridge"), theirs)
	var file := theirs + "/scenarios/bridge.json"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	s["music"] = {"calm": {"files": ["media/calm.ogg", "media/night.ogg"], "for": "battle"}}
	s.talks["lost"] = {"lines": [{"who": "hale", "say": "Hello.", "voice": "media/hello.ogg"}]}
	put(file, JSON.stringify(s, "", false))
	copy(theirs, hosts)
	copy(ProjectSettings.globalize_path("res://test_scenarios/test_range/media"), theirs + "/media")
	var sound: String = Array(DirAccess.get_files_at(theirs + "/media")).filter(func(n): return n.ends_with(".ogg"))[0]
	for n in ["calm", "night", "hello"]:
		DirAccess.copy_absolute(theirs + "/media/" + sound, theirs + "/media/%s.ogg" % n)
	var h := hosted(hosts)
	var has := computer(2, "Bo"); has.packs = [theirs]; come_in(has, "Bo")
	var gets := computer(3, "Cy"); come_in(gets, "Cy")
	pass_time(6.0)
	is_true(has.room.taker.state == "ready" and has.room.pack == theirs, "whoever has the sounds plays with their own copy: %s %s" % [has.room.taker.state, has.room.taker.why])
	gets.room.taker.yes()
	pass_time(10.0)
	is_true(gets.room.taker.state == "ready" and gets.room.pack != "", "and the pack of the host is good without them: %s %s" % [gets.room.taker.state, gets.room.taker.why])
	is_true(h.room.start() == "" and h.said.back().m == "play_host", "the host starts: %s" % [h.said])
	meeting.state = "ready"; has.room.match_open(); gets.room.match_open(); pass_time(1.0)
	is_true(has.said.back().m == "play_guest" and has.said.back().pack == theirs and gets.said.back().m == "play_guest", "and both follow")


# A long one, or one that was saved without any packing.
func test_a_song_too_large_to_send() -> void:
	var hosts := home + "/singer/night_bridge"
	copy(ProjectSettings.globalize_path("res://dev/tests/night_bridge"), hosts)
	copy(ProjectSettings.globalize_path("res://test_scenarios/test_range/media"), hosts + "/media")
	var song := FileAccess.open(hosts + "/media/calm.ogg", FileAccess.READ_WRITE)
	song.seek(13 * 1024 * 1024); song.store_8(0); song.close()
	var file := hosts + "/scenarios/bridge.json"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	s["music"] = {"calm": {"files": ["media/calm.ogg", "media/tense.ogg"], "for": "battle"}}
	put(file, JSON.stringify(s, "", false))
	var h := hosted(hosts)
	is_true(not h.room.view().advice.any(func(a): return a[0] == "together.advice.left_out"), "alone in the lobby there is nothing to say about it")
	var g := computer(2, "Bo"); come_in(g, "Bo")
	pass_time(6.0); g.room.taker.yes(); pass_time(20.0)
	is_true(h.room.view().advice.has(["together.advice.left_out", {"count": 1, "first": "calm.ogg"}]), "the host hears what isn't sent: %s" % [h.room.view().advice])
	is_true(g.room.taker.state == "ready" and FileAccess.file_exists(g.room.pack + "/media/tense.ogg") and not FileAccess.file_exists(g.room.pack + "/media/calm.ogg"), "everything else arrives, and is good without it: %s %s" % [g.room.taker.state, g.room.taker.why])
	is_true(h.room.start() == "", "the host starts")
	meeting.state = "ready"; g.room.match_open(); pass_time(1.0)
	is_true(g.said.back().m == "play_guest", "and the other comes along")


# The scenario is there long before its song. The host hears of it, because nothing is sent during a match.
func test_a_song_on_its_way() -> void:
	var hosts := home + "/long_song/night_bridge"
	copy(ProjectSettings.globalize_path("res://dev/tests/night_bridge"), hosts)
	copy(ProjectSettings.globalize_path("res://test_scenarios/test_range/media"), hosts + "/media")
	var song := FileAccess.open(hosts + "/media/calm.ogg", FileAccess.READ_WRITE)
	song.seek(3 * 1024 * 1024); song.store_8(0); song.close()
	var file := hosts + "/scenarios/bridge.json"
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	s["music"] = {"calm": {"files": ["media/calm.ogg", "media/tense.ogg"], "for": "battle"}}
	put(file, JSON.stringify(s, "", false))
	var h := hosted(hosts)
	var g := computer(2, "Bo"); come_in(g, "Bo")
	pass_time(6.0); g.room.taker.yes(); pass_time(8.0)
	is_true(g.room.taker.state == "ready" and FileAccess.file_exists(g.room.pack + "/media/tense.ogg") and not FileAccess.file_exists(g.room.pack + "/media/calm.ogg"), "the small ones come first: %s" % g.room.taker.state)
	is_true(h.room.view().advice.has(["together.advice.sounds_coming", {"names": "Bo"}]), "the host hears that a song is on its way: %s" % [h.room.view().advice])
	pass_time(20.0)
	is_true(FileAccess.file_exists(g.room.pack + "/media/calm.ogg") and not h.room.view().advice.any(func(a): return a[0] == "together.advice.sounds_coming"), "until it is there")


func test_without_steams_functions() -> void:
	var h := computer(HOST, "Host"); h.lobby.api = null
	h.room.open("res://dev/tests/night_bridge", "bridge"); come_in(h, "Ana")
	var g := computer(2, "Bo"); g.lobby.api = null; come_in(g, "Bo")
	var x := computer(3, "Fi"); x.lobby.api = null; x.packs = ["res://dev/tests/night_bridge"]; come_in(x, "Fi")
	pass_time(3.0)
	is_true(g.room.view().question.get("state") == "missing" and g.room.view().question.title != "", "which one to get by hand")
	is_true(x.room.pack != "" and x.room.scenario == "bridge" and person(h, "Fi").state == "ready" and person(h, "Bo").state == "missing", "and it works for those who have it: %s" % [x.room.view().people])
	g.packs = x.packs; g.room.look_anew(); pass_time(3.0)
	is_true(g.room.scenario == "bridge" and person(h, "Bo").state == "ready", "put into the mods folder meanwhile, it is found without leaving the lobby")


func test_mods() -> void:
	put(home + "/a/main.gd", "one"); put(home + "/a/readme.txt", "x"); put(home + "/b/main.gd", "two"); put(home + "/c/main.gd", "three")
	var mod := func(id, version, folder): return {"id": id, "name": id.to_upper(), "version": version, "folder": home + "/" + folder}
	var h := hosted("res://dev/tests/night_bridge", [mod.call("x", "1", "a"), mod.call("y", "1", "b")])
	var same_ := computer(2, "Bo", [mod.call("y", "1", "b"), mod.call("x", "1", "a")]); come_in(same_, "Bo")
	var other := computer(3, "Cy", [mod.call("z", "2", "b"), mod.call("x", "1", "c")]); come_in(other, "Cy")
	pass_time(4.0)
	is_true(h.room.view().mods.differs == ["Cy"], "differs, and says who: %s" % h.room.view().mods)
	is_true(h.room.view().mods.with.is_empty() and other.room.view().mods.with.is_empty(), "no list before both said yes")
	other.room.share_mods(); pass_time(3.0)
	is_true(h.room.view().mods.with.is_empty() and h.room._their_mods.is_empty(), "one yes isn't enough")
	h.room.share_mods(); pass_time(3.0)
	var list: Array = h.room.view().mods.with[0].list if not h.room.view().mods.with.is_empty() else []
	var kinds := {}
	for d in list: kinds[d.id] = d.kind
	is_true(kinds == {"x": "changed", "y": "extra", "z": "missing"}, "what differs: %s" % [list])
	is_true(not other.room.view().mods.with.is_empty(), "on both sides")
	is_true(h.room.view().mods.with[0].all == [["z", "Z", "2"], ["x", "X", "1"]], "all of theirs in load order, to copy: %s" % [h.room.view().mods.with[0]])
	put(home + "/a/readme.txt", "changed")
	var s = part("online/same.gd").new(); s.begin([mod.call("x", "1", "a"), mod.call("y", "1", "b")])
	while not s.done: s.step()
	is_true(s.code == h.room.same.code, "a readme changes nothing")
	for x in [null, 5, [1], [["a", "b", "c"]], [["", "b", "c", "d"]], [["a", "b", "c", 4]], [["a", "b".repeat(100), "c", "d"]]]:
		is_true(s.read(x).is_empty(), "nonsense: %s" % [x])


# Only game/lobby.gd's way out of a match, with a made-up connection.
func test_the_connection_ends_with_the_match() -> void:
	var net := GDScript.new()
	net.source_code = "extends RefCounted\nsignal peers_changed\nstatic var session = null\nstatic var role := 0\nvar stops := 0\nvar my_team := 0\nfunc stop(_why := \"\") -> void:\n\tstops += 1\n\trole = 0\nstatic func is_host() -> bool: return role == 1\nstatic func is_client() -> bool: return role == 2\n"
	net.reload()
	var session = net.new()
	net.set("session", session)
	var lobby = part("game/lobby.gd").new()
	lobby.field = MadeUpField.new()
	lobby.field.net = net
	for role in [1, 2]:
		net.set("role", role)
		session.stops = 0
		lobby.end_match()
		is_true(session.stops == 0 and net.get("role") == role, "a match that isn't ours is left alone")
		lobby._connected = true
		lobby.end_match()
		is_true(session.stops == 1 and net.get("role") == 0, "ours is closed, also when the lobby is gone")
		net.set("role", role)
		lobby.end_match()
		is_true(session.stops == 1, "and only once")
	net.set("role", 0)
	lobby._connected = true
	lobby.end_match()
	is_true(session.stops == 1 and not lobby._connected, "nothing is closed if the match never opened")
	session.my_team = 1
	lobby._connected = true
	lobby._before = {"my_team": 0}
	lobby.end_match()
	is_true(session.my_team == 0 and lobby._before.is_empty(), "and the side noted for it goes")
	session.my_team = 1
	lobby.end_match()
	is_true(session.my_team == 1, "but only once")
	net.set("session", null)
	lobby.free()


class MadeUpField:
	var net: GDScript
	func script(_path: String) -> GDScript: return net
	func game(): return null


func test_leaving() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0)
	meeting.members.erase(2); g.room.leave(); pass_time(1.0)
	is_true(not h.room.giver.guests.has(2) and h.room.line._lines.is_empty() and h.steam.ends.is_empty() and g.steam.listens.is_empty(), "all connections are closed")
	is_true(g.room.view().is_empty() and h.room.view().people.size() == 1, "and gone from the list")
	come_in(g, "Bo"); pass_time(8.0)
	is_true(g.room.taker.state == "offered", "and back again: " + g.room.taker.state)
	h.room.leave()
	is_true(h.steam.network_connection_status_changed.get_connections().is_empty() and h.room.view().is_empty(), "nothing stays behind")


func test_hostile_marks() -> void:
	var h := hosted()
	var g := computer(2, "[b]x[/b]\u202e" + "n".repeat(900)); come_in(g, "[b]x[/b]\u202e" + "n".repeat(900))
	meeting.lines = [["a\u202e".repeat(300), "b\n".repeat(5000)], "nonsense", [1], [1, 2]]
	pass_time(2.0)
	var v: Dictionary = h.room.view()
	is_true(v.people.all(func(p): return p.name.length() <= 40 and not "\u202e" in p.name) and v.lines.size() == 2 and v.lines[0][1].length() <= 200, "names and lines are cut and cleaned")
	is_true(not JSON.stringify(v).contains("7656119"), "no Steam numbers for the window")
	for marks in [{"sbx": "1:" + "9".repeat(5000), "sbx_state": "../x", "sbx_ready": "yes", "sbx_mods": "z".repeat(5000)}, {"sbx": ""}, {"sbx": "2:x"}]:
		meeting.members[2].marks = marks; h.room._look(); v = h.room.view()
		is_true(v.people[1].state in ["coming", "no_box"] and not v.people[1].ready, "nonsense from a guest: %s" % [v.people[1]])
	for data in [{}, {"sbx_id": "../../x", "sbx_title": "t".repeat(9000), "sbx_print": "x"}, {"sbx_id": "con", "sbx_title": "\u202e", "sbx_print": "a".repeat(16)}]:
		meeting.data = data; g.room.taker.leave(); g.room.taker.host = HOST; g.lobby.api = null; g.room._look(); v = g.room.view()
		is_true(v.title.length() <= 80 and g.room.pack == "", "nonsense from a host")


func test_removing() -> void:
	var h := hosted(); var g := computer(2, "Bo"); come_in(g, "Bo"); var x := computer(3, "Eve"); come_in(x, "Eve"); pass_time(2.0)
	is_true(h.room.view().can_remove and not g.room.view().can_remove, "only the host removes")
	var bo: int = person(h, "Bo").number; var eve: int = person(h, "Eve").number
	meeting.members.erase(2); pass_time(1.0)
	is_true(person(h, "Eve").number == eve and h.room.remove(bo) == "" and h.lobby.removes.is_empty(), "a click on somebody who just left hits nobody else")
	h.room.remove(person(h, "Ana").number); g.room.remove(eve); h.room.remove(77)
	is_true(h.lobby.removes.is_empty(), "never the host, nobody unknown, and not by a guest")
	h.room.remove(eve); pass_time(1.0)
	is_true(h.lobby.removes == [3] and person(h, "Eve").is_empty() and h.steam.ends.is_empty(), "gone, and so is the connection")
	h.room.start()
	is_true(not h.room.view().can_remove, "not during a match")


func test_listed() -> void:
	var h := hosted(); var row := {"lobby": 5, "host": "Ana", "people": 1, "state": "open", "same_game": true, "locked": false, "removed": false, "marks": meeting.data.duplicate()}
	var l: Dictionary = h.room.listed([row])[0]
	is_true(l.about.length() > 5 and not l.about.begins_with("@") and l.minutes == 20, "what it is about, and how long: %s" % l)
	row.marks.merge({"sbx_about": "\u202e" + "x".repeat(9000), "sbx_minutes": "-99999999999999999999"}, true); l = h.room.listed([row])[0]
	is_true(l.about.length() <= 300 and not "\u202e" in l.about and l.minutes == 0, "a stranger's words are cut and cleaned")
	is_true(l.needs == [], "it needs no other mod")
	row.marks.sbx_needs = "winter:57,../../x,roads:abc,b[i]d"; l = h.room.listed([row])[0]
	is_true(l.needs == [{"id": "winter", "page": 57}, {"id": "roads", "page": 0}], "the mods it needs, and nothing else: %s" % [l.needs])
	h.room._parcel.needs = ["winter", "roads"]
	is_true(h.room._marks().sbx_needs == "winter:57,roads", "the host names them")
	row.marks.erase("sbx_about"); row.marks.erase("sbx_minutes"); row.marks.erase("sbx_needs")
	is_true(h.room.listed([row])[0].about == "", "a lobby without them")


func test_quiet() -> void:
	hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(10.0)
	var before := g.lobby.writes
	pass_time(20.0)
	is_true(g.lobby.writes == before, "marks are written only when they change")


# The game may open the match while somebody still has to give the password, or something else is missing for it.
func test_match_opens_while_at_the_door() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); g.packs = ["res://dev/tests/night_bridge"]; meeting.out = [2]; come_in(g, "Bo"); pass_time(2.0)
	h.room.start(); meeting.state = "ready"; g.room.match_open(); pass_time(2.0)
	is_true(g.said.is_empty() and not g.room.running, "nobody sets off at a closed door: %s" % [g.said])
	meeting.out = []; pass_time(2.0)
	is_true(g.said.map(func(m): return m.m) == ["play_guest"], "but goes in as soon as the game lets them")


func test_start_right_after_a_change() -> void:
	var folder := home + "/night_bridge"
	copy("res://dev/tests/night_bridge", folder)
	var h := hosted(folder)
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
	is_true(person(h, "Bo").state == "ready", "Bo has the first version")
	var s = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/bridge.json")); s["note"] = "changed"
	put(folder + "/scenarios/bridge.json", JSON.stringify(s))
	h.room.start()
	is_true(h.room.start() == "" and h.lobby.waited == 0, "who has only the version from before isn't waited for: %d" % h.lobby.waited)
	meeting.state = "ready"; g.room.match_open(); pass_time(3.0)
	is_true(g.said.is_empty(), "and doesn't go into a match with another scenario: %s" % [g.said])
	h.room.match_over(); pass_time(15.0)
	is_true(person(h, "Bo").state == "ready" and h.room.start() == "" and h.lobby.waited == 1, "the new one comes afterwards")


# Both have the same fingerprint, because every .json of a pack goes along.
func test_another_scenario_of_the_same_pack() -> void:
	var folder := home + "/night_bridge"
	copy("res://dev/tests/night_bridge", folder)
	for installed in [false, true]:
		meeting = Meeting.new(); all = {}
		var h := hosted(folder)
		var g := computer(2, "Bo"); g.packs = [folder] if installed else []; come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
		is_true(g.room.scenario == "bridge", "first the one: " + g.room.scenario)
		h.room.choose(folder, "long_way"); pass_time(8.0)
		is_true(g.room.scenario == "long_way" and person(h, "Bo").state == "ready", "then the other one (installed: %s): %s" % [installed, g.room.scenario])
		h.room.start()
		meeting.state = "ready"; g.room.match_open(); pass_time(2.0)
		is_true(g.said.back().get("scenario") == "long_way", "with the same scenario on both sides: %s" % [g.said])
		for c in all.values(): c.room.leave()


## From one map to the next by itself, everybody in their role, with what goes along.
func test_travelling() -> void:
	var folder := home + "/night_bridge"
	copy("res://dev/tests/night_bridge", folder)
	var h := hosted(folder)
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
	h.room.travel(folder, "long_way", {}); pass_time(20.0)
	var first: Dictionary = h.said.back()
	is_true(first.m == "play_host" and first.scenario == "long_way" and h.room.running, "it begins by itself: %s" % [first])
	h.room.match_over(); g.room.match_over(); pass_time(1.0)
	var roles := [h.room.seat_of(1), h.room.seat_of(2)]
	h.room.cast.give(2, roles[0]); pass_time(1.0)
	roles = [h.room.seat_of(1), h.room.seat_of(2)]
	is_true(h.room.start() == "", "a match")
	h.room.match_over(); g.room.match_over()
	h.room.travel(folder, "long_way", {"carry": {"m": {"x": 1}}})
	is_true(h.room.is_travelling() and not h.room.running, "on the way")
	pass_time(1.0)
	is_true(not h.room.running, "not before the lines are open again")
	pass_time(8.0)
	is_true(h.room.running and h.said.back().along == {"carry": {"m": {"x": 1}}} and not h.room.is_travelling(), "with what goes along: %s" % [h.said.back()])
	is_true([h.room.seat_of(1), h.room.seat_of(2)] == roles, "everybody in their role: %s" % [roles])
	h.room.match_over(); g.room.match_over(); pass_time(1.0)
	is_true(h.room.start() == "" and h.said.back().along == {}, "only once")
	h.room.match_over(); g.room.match_over()
	h.room.travel(folder, "long_way", {"carry": {}}); h.room.choose(folder, "bridge"); pass_time(10.0)
	is_true(not h.room.running and not h.room.is_travelling(), "the host chooses something else on the way")
	h.room.travel(folder, "nothing", {"carry": {}}); pass_time(10.0)
	is_true(not h.room.running and h.said.back().m == "problem", "a map that isn't there")
	g.room.travel(folder, "long_way", {}); is_true(not g.room.is_travelling(), "only the host")
	h.room.travel(folder, "long_way", {}); h.room.leave(); is_true(not h.room.is_travelling(), "nothing stays after the lobby")


# Whoever isn't back after a minute is no reason to wait.
func test_travelling_without_somebody() -> void:
	var folder := home + "/night_bridge"
	copy("res://dev/tests/night_bridge", folder)
	var h := hosted(folder)
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
	meeting.members[2].sbx_state = "checking"
	g.room.lobby.set_my_mark("sbx_state", "checking")
	h.room.travel(folder, "long_way", {})
	h.room._people[2].state = "checking"
	h.room._trip.left = 0.01
	h.room._rest = 0.0
	h.room._travel_on(0.02)
	is_true(h.room.running and h.said.back().seats == [], "without them: %s" % [h.said.back()])


func test_seat_for_another_scenario() -> void:
	var folder := home + "/night_bridge"
	copy("res://dev/tests/night_bridge", folder)
	var h := hosted(folder)
	var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
	var s = JSON.parse_string(FileAccess.get_file_as_string(folder + "/scenarios/bridge.json")); s["note"] = "changed"
	put(folder + "/scenarios/bridge.json", JSON.stringify(s))
	meeting.members[2].seat = "e3"
	h.room.choose(folder, "bridge"); pass_time(15.0)
	is_true(g.room.taker.state == "ready" and g.room.seat_of(2) != "", "everybody gets a seat of the new scenario: %s" % meeting.members[2].seat)


# A connection may break off in the lobby. What was on its way then is lost.
func test_a_connection_that_breaks_off() -> void:
	var h := hosted()
	var g := computer(2, "Bo"); come_in(g, "Bo")
	var cut := func() -> void:
		for e in g.steam.ends.values(): e.box.clear()
		for e in g.steam.ends.keys(): g.steam.closeConnection(e, 0, "", false)
	for k in 200:
		if h.steam.sent.get(2, 0) > 0: break
		g.room.tick(STEP); h.room.tick(STEP)
	is_true(g.steam.ends.values().any(func(e): return not e.box.is_empty()), "the offer is on its way")
	cut.call(); pass_time(60.0)
	is_true(g.room.taker.state == "offered", "the question comes again: \"%s\"" % g.room.taker.state)
	g.room.taker.yes(); pass_time(5.0, func(): return h.steam.sent.get(2, 0) > 6000)
	cut.call(); pass_time(60.0)
	is_true(g.room.taker.state == "ready", "and the scenario goes on: \"%s\"" % g.room.taker.state)
	pass_time(60.0); var sent: int = h.steam.sent[2]; pass_time(60.0)
	is_true(h.steam.sent[2] == sent, "then it's quiet")


# Five guests at once, and the host's marks together stay below what Steam takes for one member.
func test_notes_for_five() -> void:
	var h := hosted(); var guests := []
	for id in range(2, 7):
		var g := computer(id, "G%d" % id); g.packs = ["res://dev/tests/night_bridge"]; come_in(g, "G%d" % id); guests.append(g)
	pass_time(3.0); h.room.start(); meeting.state = "ready"
	for g in guests: g.room.match_open()
	pass_time(3.0)
	for g in guests: g.said.clear()
	var most := 0; var sent := 0
	for k in 60:
		for g in guests:
			if h.room.notes.post(g.id, {"m": "story", "show": {"m": "card", "text": "%d " % k + "x".repeat(590)}}): sent += 1
		pass_time(STEP)
		most = maxi(most, meeting.members[HOST].marks.values().reduce(func(sum, v): return sum + v.length(), 0))
	for k in 400:
		pass_time(STEP)
		most = maxi(most, meeting.members[HOST].marks.values().reduce(func(sum, v): return sum + v.length(), 0))
	is_true(most < 8192, "all of the host's marks together: %d" % most)
	is_true(guests.reduce(func(sum, g): return sum + heard(g).size(), 0) == sent and sent > 50, "and everything arrives: %d" % sent)


# Steam brings the notes late and leaves versions out, and guests come and go. What the others see has to be the same in the end.
func test_slow_steam() -> void:
	for lap in 6:
		seed(100 + lap)
		wipe(home); meeting = Meeting.new(); all = {}
		var h := hosted(); var guests := []
		for id in [2, 3]:
			var g := computer(id, "G%d" % id); g.packs = ["res://dev/tests/night_bridge"]; come_in(g, "G%d" % id); guests.append(g)
		pass_time(3.0); h.room.start(); meeting.state = "ready"
		for c in all.values(): c.lobby.slow = [0.2, 1.0 + lap]
		var told := []; var goals := {}
		var story = a_story(); story.post = h.room.notes.post; story.seat_of = func(id): return {2: "left", 3: "right"}[id]
		story.picture = func(): return goals.values()
		h.room.said.connect(func(m): if m.m == "heard": story.hear(m.from, m.message))
		for g in guests:
			g.set_meta("sees", {}); g.set_meta("here", false); g.set_meta("order", [])
			var theirs = a_story(HOST); theirs.post = g.room.notes.post; g.set_meta("story", theirs)
			g.room.said.connect(func(m):
				if m.m == "play_guest": g.set_meta("here", false); g.get_meta("sees").clear(); g.get_meta("order").clear()
				elif m.m == "heard": theirs.hear(m.from, m.message))
			theirs.show.connect(func(m):
				if m.m == "goal": g.get_meta("sees")[m.goal] = float(m.have)
				elif m.m == "card": g.get_meta("order").append(int(m.text)))
			g.room.match_open()
		var t := 0.0
		for k in 1600:
			t += STEP
			if k < 1200 and k % 7 == 0:
				var n := "goal_%d" % (randi() % 5)
				goals[n] = {"m": "goal", "to": "everyone", "goal": n, "state": "open", "have": k}
				story.pass_on(goals[n])
				told.append(k); story.pass_on({"m": "card", "to": "everyone", "text": str(k)})
			for g in guests:
				if g.room.running and not g.get_meta("here"): g.set_meta("here", g.get_meta("story").here())
				if k < 1000 and randf() < 0.002 and g.room.running: g.room.match_over()
				elif not g.room.running and randf() < 0.02 and g.room.can_go_in(): g.room.go_in()
			story.tick_host(STEP, t, h.room.in_battle())
			pass_time(STEP)
		for g in guests:
			var now := {}
			for n in goals: now[n] = float(goals[n].have)
			is_true(g.get_meta("sees") == now, "lap %d: the same goals: %s %s" % [lap, g.get_meta("sees"), now])
			var order: Array = g.get_meta("order")
			is_true(order == told.slice(told.size() - order.size()), "lap %d: every card since they came in, once and in order: %d of %d" % [lap, order.size(), told.size()])
		for c in all.values(): c.room.leave()


class Errors extends Logger:
	var texts := []
	func _log_error(_f, file, line, code, rationale, _e, type, _b): if type == ERROR_TYPE_SCRIPT or type == ERROR_TYPE_ERROR: texts.append("%s:%d %s %s" % [file, line, code, rationale])


# Somebody who changed their copy of the Box may put anything anywhere. A wrong kind of value stops nothing here.
# Another player may keep our computer busy, but never make the game stand still.
func test_flood() -> void:
	var h := hosted(); var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(6.0)
	var end: int = h.room.line._lines[2].handle
	for i in 40: g.room.line.post(HOST, h.room.letters.text({"m": "state", "state": "x".repeat(100000)}))
	h.room.tick(STEP)
	var left: int = h.steam.ends[end].box.size()
	is_true(left >= 30, "long messages wait for the next frames: %d of 40 left" % left)
	pass_time(3.0)
	is_true(h.steam.ends[end].box.is_empty(), "and all are read in the end")


func test_an_older_version_is_read_once() -> void:
	var h := hosted(); var g := computer(2, "Bo"); var mine := home + "/old/night_bridge"
	copy(ProjectSettings.globalize_path("res://dev/tests/night_bridge"), mine)
	put(mine + "/text/en.json", '{"a": "b"}'); put(mine + "/mod.json", '{"id": "night_bridge", "version": "0.9"}')
	g.packs = [mine]; come_in(g, "Bo"); pass_time(6.0)
	var opened := [0]
	g.room.open_pack = func(folder): opened[0] += 1; return open_pack(folder)
	is_true(g.room.view().question.have == "0.9" and h.room.view().role == "host", "the question names the version that is here: %s" % g.room.view().question)
	for i in 10: g.room.view()
	is_true(opened[0] == 0, "without reading the pack again each time: %d" % opened[0])


# Somebody has a pack with a mistake in it, and a stranger opens a lobby that names it.
func test_own_pack_with_a_mistake() -> void:
	var mine := home + "/mine/night_bridge"; var file := mine + "/scenarios/bridge.json"
	copy(ProjectSettings.globalize_path("res://dev/tests/night_bridge"), mine)
	var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file)); s["seats"] = [1, 2]; put(file, JSON.stringify(s))
	var print_: String = part("send/parcel.gd").list_of(open_pack(mine), "bridge").print
	meeting.data = {"sbx": "1", "sbx_id": "night_bridge", "sbx_scenario": "bridge", "sbx_title": "x", "sbx_print": print_.left(16)}; meeting.owner = HOST
	meeting.members[HOST] = {"name": "Eve", "seat": "", "marks": {"sbx": "1:0.1.0"}, "ready": true}
	var log := Errors.new(); OS.add_logger(log)
	var g := computer(2, "Bo"); g.packs = [mine]; g.lobby.api = null; come_in(g, "Bo"); pass_time(2.0); g.room.view()
	OS.remove_logger(log)
	is_true(log.texts.is_empty() and meeting.members[2].marks.sbx_state == "missing" and g.room.pack == "", "it doesn't count as here: %s %s" % [meeting.members[2].marks, log.texts.slice(0, 2)])


# A host may write many messages into one note. Each can change the screen.
func test_many_messages_in_a_note() -> void:
	var both := in_a_match(); var h: Computer = both[0]; var g: Computer = both[1]
	var name: String = h.room.notes._lines[2].name
	meeting.members[HOST].marks["sbx_note2"] = name + " 0 1" + "\n.{\"m\":\"story\"}".repeat(100)
	g.room.notes.tick(STEP, [HOST])
	is_true(heard(g).size() == g.room.notes.AT_ONCE, "a few in each frame: %d" % heard(g).size())
	for i in 40: g.room.notes.tick(STEP, [HOST])
	is_true(heard(g).size() == 100, "and all of them once: %d" % heard(g).size())


func test_wrong_kinds_everywhere() -> void:
	var h := hosted(); var g := computer(2, "Bo"); come_in(g, "Bo"); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
	var print_: String = g.room.taker.parcel.print; var parcel: Dictionary = g.room.taker.parcel.duplicate(true)
	var story = a_story(); var guest_story = a_story(HOST)
	story.seat_of = func(_id): return "left"
	story.picture = func(): return []
	story.post = func(_to, _m): return true
	var good := [{"m": "want", "print": print_, "ask": 1, "files": [0]}, {"m": "got", "print": print_, "ask": 1, "bytes": 5}, {"m": "state", "print": print_, "state": "asked"},
		{"m": "offer", "print": print_, "parcel": parcel}, {"m": "mods", "list": [["a", "b", "c", "d"]]}, {"m": "answer", "do": "choice", "ask": 1, "choice": 1}, {"m": "answer", "do": "here"}]
	for kind in story.KINDS:
		good.append({"m": "story", "show": {"m": kind, "who": "x", "ask": 1, "choices": ["a"], "goals": {"a": "b"}, "losses": {"west": {"men": 1}}, "text": "x", "at": [1, 2]}})
	var log := Errors.new(); OS.add_logger(log)
	var nasty := [null, true, -1, 1.5, 1e300, "", "x", [], [null], [[]], {}, {"m": {}}, "9".repeat(400)]
	var count := 0
	for message in good:
		for key in message.keys() + (message.show.keys().map(func(k): return "show/" + k) if message.has("show") else []) + (parcel.keys().map(func(k): return "parcel/" + k) if message.has("parcel") else []):
			for x in nasty:
				var bad_: Dictionary = message.duplicate(true)
				if "/" in key: bad_[key.get_slice("/", 0)][key.get_slice("/", 1)] = x
				else: bad_[key] = x
				var bytes: PackedByteArray = h.room.letters.text(bad_)
				h.room._hear(2, bytes); g.room.taker._offer_wait = 0.0; g.room._hear(HOST, bytes)
				var read: Dictionary = h.room.letters.read(bytes)
				if not read.is_empty():
					h.room._hear_note(2, read); g.room._hear_note(HOST, read)
					story._here = {}; story.hear(2, read); guest_story.hear(HOST, read)
				count += 1
		h.room.tick(STEP); g.room.tick(STEP); h.room.view(); g.room.view()
	for raw in ["\\ud800", "\\udc00x", "\\ud800\\ud800", "\\u00", "\\uzzzz", "\\x", "\\u0000"]:
		h.room.letters.read(PackedByteArray([1]) + ("{\"m\":\"x\",\"t\":\"%s\"}" % raw).to_ascii_buffer())
	is_true(h.room.letters.read(h.room.letters.text({"m": "x", "t": "\\u0000"})).get("t") == "\\u0000", "the same letters as plain text are fine")
	OS.remove_logger(log)
	var once := {}
	for e in log.texts: once[e] = true
	is_true(once.is_empty() and count > 1000, "%d messages: %s" % [count, "\n".join(once.keys())])


# --- The story for everyone --------------------------------------------------------------------------------------

func a_story(host := 0):
	var s = part("online/story.gd").new()
	var goals := {}
	for i in 10: goals["goal_%d" % i] = {}
	s.begin({"seats": {"left": {"side": "west"}, "right": {"side": "west"}, "foe": {"side": "east"}}, "goals": goals}, host)
	return s


func test_story() -> void:
	var sent := []; var engine := []; var seen := []
	var h = a_story(); var g = a_story(HOST)
	h.seat_of = func(id): return {2: "right", 3: "foe"}.get(id, "")
	h.picture = func(): return [{"m": "stage", "to": "everyone", "stage": "one"}, {"m": "goal", "to": "west", "goal": "hold", "state": "open", "text": "@x"}]
	h.post = func(to, m): sent.append([to, m]); return true
	h.answer.connect(func(m): engine.append(m))
	g.show.connect(func(m): seen.append(m))
	h.expected = ["right"]
	h.pass_on({"m": "card", "to": "everyone", "text": "x"})
	is_true(sent.is_empty(), "nothing before somebody is there")
	for id in [2, 3, 4]: h.hear(id, {"m": "answer", "do": "here"})
	is_true(engine == [{"m": "seat", "seat": "right", "state": "player"}, {"m": "seat", "seat": "foe", "state": "player"}], "seats are taken: %s" % [engine])
	h.tick_host(0.1, 5.0, [2, 3, 4])
	var got := func(id): return sent.filter(func(x): return x[0] == id and x[1].has("show")).map(func(x): return x[1].show.m)
	is_true(got.call(2) == ["stage", "goal"] and got.call(3) == ["stage"] and got.call(4) == ["stage"], "everyone gets the picture, but only what is for them: %s" % [sent])
	sent.clear()
	h.pass_on({"m": "end", "to": "everyone", "result": "won", "goals": {"hold": "done"}, "remember": {"secret": 1}, "warning": "C:/Users/somebody"})
	h.pass_on({"m": "line", "to": "foe", "talk": "t", "line": 1, "who": "x", "say": "psst", "seconds": 3.0}); h.pass_on({"m": "trouble", "text": "x"})
	h.tick_host(1.0, 6.0, [2, 3, 4])
	is_true(got.call(2) == ["end"] and got.call(3) == ["end", "line"], "later ones too")
	is_true(not JSON.stringify(sent).contains("Users") and not JSON.stringify(sent).contains("secret"), "nothing of the host's computer goes along")
	for x in sent.filter(func(x): return x[0] == 2): g.hear(HOST, JSON.parse_string(JSON.stringify(x[1])))
	is_true(seen.size() == 1 and seen[0].result == "won", "and arrives")
	sent.clear()
	for x in [["orlov", true, "west"], ["hale", true, "west"], ["hale", false, "west"]]: h.pass_on({"m": "sign", "who": x[0], "on": x[1], "to": x[2], "soldier": 7})
	h.tick_host(3.0, 6.5, [2, 3, 4]); sent.clear()
	h.hear(2, {"m": "answer", "do": "here"}); h.hear(3, {"m": "answer", "do": "here"}); h.tick_host(0.1, 6.6, [2, 3, 4])
	is_true(got.call(2) == ["stage", "goal", "sign"] and got.call(3) == ["line_end", "stage"], "signs above people come with the picture, for their side: %s" % [sent])
	is_true(sent.any(func(x): return x[0] == 2 and x[1].get("show", {}).get("soldier") == 7), "and say which soldier it is")
	sent.clear()
	for k in 5: h.hear(2, {"m": "answer", "do": "here"})
	h.tick_host(0.1, 6.7, [2, 3, 4])
	is_true(sent.is_empty(), "nobody gets the picture all the time")
	h.tick_host(3.0, 6.8, [2, 3, 4]); h.tick_host(3.0, 6.9, [2, 3, 4])
	is_true(got.call(2) == ["stage", "goal", "sign"], "but who is out and in again at once gets it a little later, once: %s" % [sent])
	engine.clear()
	h.hear(2, {"m": "answer", "do": "choice", "ask": 1.0, "choice": 2.0, "seat": "foe"}); h.hear(4, {"m": "answer", "do": "choice", "ask": 1, "choice": 1})
	is_true(engine == [{"m": "answer", "ask": 1, "choice": 2, "seat": "right"}], "the host fills in the seat itself: %s" % [engine])
	engine.clear(); h.hear(2, {"m": "answer", "do": "call", "call": "smoke", "seat": "foe"}); h.hear(4, {"m": "answer", "do": "call", "call": "smoke"}); h.hear(2, {"m": "answer", "do": "call", "call": ["x"]})
	is_true(engine == [{"m": "call", "call": "smoke", "seat": "right"}], "also when a player calls for something: %s" % [engine])
	engine.clear()
	h.tick_host(0.1, 7.0, [3])
	is_true(engine.back() == {"m": "seat", "seat": "right", "state": "empty"}, "somebody who leaves")
	h.expected = ["left"]; h.tick_host(0.1, 31.0, [3])
	is_true(engine.back() == {"m": "seat", "seat": "left", "state": "empty"}, "and somebody who never came")


# A step may name a point instead of a place.
func test_story_with_points() -> void:
	var s = a_story()
	for kind in ["mark", "look"]:
		is_true(s.clean({"m": kind, "text": "x", "at": [12.5, -40], "radius": 15.0}).get("at") == [12.5, -40], kind + ": the point goes along")
		for at in [[1], [1, 2, 3], ["a", 1], [NAN, 1], [[1], 2], {"x": 1}, "x"]:
			is_true(not s.clean({"m": kind, "at": at}).has("at"), "no such point: %s" % [at])
	for kind in ["goal", "mark", "look"]:
		is_true(s.clean({"m": kind, "spot": [12.5, 3.0, -40]}).get("spot") == [12.5, 3.0, -40], kind + ": where it stands goes along")
		for spot in [[1, 2], [1, 2, "3"], [NAN, 0, 0], "ridge"]:
			is_true(not s.clean({"m": kind, "spot": spot}).has("spot"), "no such spot: %s" % [spot])


# Each computer notes what its own player has earned, so it has to hear which one, and for whom.
func test_story_with_achievements() -> void:
	var s = a_story()
	var one := {"m": "achievement", "achievement": "old_well", "for": "west", "text": "@well", "sub": "@well_how"}
	is_true(s.clean(one.merged({"new": true, "file": "x"})) == one, "an achievement, and nothing that only its own computer may say")
	is_true(s.clean({"m": "end", "achieved": {"old_well": "west one"}}).get("achieved") == {"old_well": "west one"}, "the end has all of them")
	for odd in [["old_well"], {"old_well": 1}, {"old_well": ["west"]}, "x"]:
		is_true(not s.clean({"m": "end", "achieved": odd}).has("achieved"), "no such list: %s" % [odd])


# A guest hears the same, from files of their own. Only names go over the line.
func test_story_with_sound() -> void:
	var s = a_story()
	is_true(s.clean({"m": "line", "talk": "a", "line": 1, "say": "x", "voice": "media/a.ogg"}).get("voice") == "media/a.ogg", "a line's recording")
	var beeps := {"m": "line", "talk": "a", "line": 1, "say": "x", "seconds": 2.0, "gone": 3.5, "noises": true}
	is_true(s.clean(beeps) == beeps and not s.clean(beeps.merged({"gone": INF}, true)).has("gone"), "or that it is said in noises, and how much of it is over")
	is_true(s.clean({"m": "music", "music": "calm", "fade": 2.0, "file": "x"}) == {"m": "music", "music": "calm", "fade": 2.0}, "music")
	var siren := {"m": "sound", "sound": "siren", "n": 3, "seed": 12, "starts": 4.5, "loudness": 40, "fade": 1.0, "place": "town", "radius": 20.0, "spot": [1.0, 2.0, 3.0]}
	is_true(s.clean(siren.merged({"file": "x"})) == siren, "a sound of the surroundings, with where it comes from")
	is_true(s.clean({"m": "sound_moves", "n": 3, "spot": [1, 2, 3], "x": 1}) == {"m": "sound_moves", "n": 3, "spot": [1, 2, 3]}, "and that it moves")
	is_true(s.clean({"m": "sound_end", "sound": "", "fade": 2.0, "file": "x"}) == {"m": "sound_end", "sound": "", "fade": 2.0}, "and its end")
	is_true(not s.clean({"m": "sound", "sound": "siren", "starts": INF}).has("starts"), "no such time")
	for x in [7, ["a"], {"a": 1}, null]:
		is_true(not s.clean({"m": "music", "music": x}).has("music"), "no such music: %s" % [x])
	is_true(not s.clean({"m": "music", "music": "calm", "fade": NAN}).has("fade"), "no such time")


func test_story_seats() -> void:
	var engine := []; var h = a_story(); var seats := {2: "right", 3: "left"}
	h.seat_of = func(id): return seats[id]
	h.picture = func(): return []
	h.post = func(_to, _m): return true
	h.answer.connect(func(m): engine.append([m.seat, m.state]))
	h.hear(2, {"m": "answer", "do": "here"}); seats[2] = "foe"; h.tick_host(3.0, 5.0, [2]); h.hear(2, {"m": "answer", "do": "here"})
	is_true(engine == [["right", "player"], ["right", "empty"], ["foe", "player"]], "in again on another seat: the old one is empty: %s" % [engine])
	h.hear(3, {"m": "answer", "do": "here"}); h.expected = ["assault"]; engine.clear(); h.tick_host(0.1, 31.0, [])
	is_true(engine == [["foe", "empty"], ["left", "empty"], ["assault", "empty"]], "the lobby is gone: nobody has a seat any more: %s" % [engine])
	engine.clear(); seats[3] = "right"; seats[2] = "right"
	for id in [2, 3]: h.hear(id, {"m": "answer", "do": "here"})
	h.tick_host(0.1, 32.0, [3])
	is_true(not ["right", "empty"] in engine, "a seat that somebody else has by now isn't empty: %s" % [engine])
	h = a_story(); engine.clear(); h.answer.connect(func(m): engine.append([m.seat, m.state]))
	h.expected = ["left"]; h.pass_on({"m": "continued", "clock": 600.0}); h.tick_host(0.1, 601.0, [])
	is_true(engine.is_empty(), "a battle that goes on from a save waits as long for somebody who is late")
	h.tick_host(0.1, 631.0, []); is_true(engine == [["left", "empty"]], "and not longer")


# So much waits that the rest comes as a new picture. What has to go from the screen still goes.
func test_story_too_much() -> void:
	var h = a_story(); var way := [false]; var sent := []
	h.seat_of = func(_id): return "left"
	h.picture = func(): return [{"m": "goal", "goal": "x"}]
	h.post = func(_to, m):
		if way[0]: sent.append(m.show.m)
		return way[0]
	way[0] = true; h.hear(2, {"m": "answer", "do": "here"})
	h.pass_on({"m": "ask", "ask": 1, "text": "Left?", "choices": ["Yes"]}); h.pass_on({"m": "sign", "who": "orlov", "on": true, "to": "everyone"}); h.pass_on({"m": "sign", "who": "orlov", "on": true, "to": "west"})
	h.tick_host(0.1, 4.0, [2]); way[0] = false; sent.clear()
	h.pass_on({"m": "answered", "ask": 1, "choice": 1})
	for k in 300: h.pass_on({"m": "card", "text": "x"})
	way[0] = true; h.tick_host(0.1, 5.0, [2])
	is_true(sent.size() < 210 and sent.count("answered") == 1 and sent.count("goal") == 1, "%d: %s" % [sent.size(), sent.slice(0, 4)])
	h.pass_on({"m": "sign", "who": "orlov", "on": false, "to": "west"}); sent.clear(); h.tick_host(0.1, 6.0, [2])
	is_true(not "sign" in sent, "a sign stays while there is one for everyone")
	h.pass_on({"m": "sign", "who": "orlov", "on": false, "to": "everyone"}); h.tick_host(0.1, 7.0, [2])
	is_true(sent == ["sign"], "and goes with the last one")


# A scenario close to its limits has more on the screen than the line usually holds. The picture still gets there, and to its end.
func test_story_large_picture() -> void:
	var h = a_story(); var sent := []; var way := [0]
	h.seat_of = func(_id): return "left"
	h.picture = func(): return range(260).map(func(i): return {"m": "mark", "mark": i, "text": "x"})
	h.post = func(_to, m):
		if way[0] <= 0: return false
		way[0] -= 1; sent.append(m.show)
		return true
	h.hear(2, {"m": "answer", "do": "here"})
	for k in 60:
		way[0] = 8; h.pass_on({"m": "card", "text": "news %d" % k}); h.tick_host(0.1, 5.0, [2])
	var marks := sent.filter(func(m): return m.m == "mark").map(func(m): return int(m.mark))
	is_true(marks == range(260), "all of it once: %d sent, up to %s" % [marks.size(), marks.max()])
	is_true(sent.back() == {"m": "card", "text": "news 59"}, "and then the news: %s" % [sent.back()])
	way[0] = 0
	for k in 5000: h.pass_on({"m": "card", "text": "x"})
	is_true(h._here[2].queue.size() <= 470, "still no end of memory: %d" % h._here[2].queue.size())


func test_story_from_strangers() -> void:
	var g = a_story(HOST); var seen := []
	g.show.connect(func(m): seen.append(m))
	for d in [{}, {"m": "nonsense"}, {"m": "problem", "text": "x"}, {"m": "war_back", "good": true}, {"m": "left"}, [], null, 5, {"m": 5}]:
		g.hear(HOST, {"m": "story", "show": d})
	is_true(seen.is_empty(), "only what belongs to the story: %s" % [seen])
	g.hear(HOST, {"m": "story", "show": {"m": "ask", "ask": "1", "choices": [1, 2], "text": "x".repeat(9000), "until": INF, "seats": {}, "warning": "x"}})
	is_true(seen == [{"m": "ask", "text": "x".repeat(600)}], "wrong kinds are left out")
	g.hear(HOST, {"m": "story", "show": {"m": "end", "losses": {"west": {"men": []}}, "goals": {"a": 5}, "result": "won"}})
	is_true(seen.back() == {"m": "end", "result": "won"}, "deep down too: %s" % [seen.back()])
	seen.clear(); g._known = {"goal": {"hold": {}}, "sign": {"hale": {}}}
	for n in ["hold", "hale", "x1", "x2"]:
		g.hear(HOST, {"m": "story", "show": {"m": "goal", "goal": n, "state": "open"}}); g.hear(HOST, {"m": "story", "show": {"m": "sign", "who": n, "on": true}})
	g.hear(HOST, {"m": "story", "show": {"m": "goal", "state": "open"}})
	is_true(seen.map(func(m): return m.get("goal", m.get("who"))) == ["hold", "hale"], "only goals and people of the scenario: %s" % [seen])
	seen.clear(); g.hear(3, {"m": "story", "show": {"m": "card", "text": "x"}}); g.hear(HOST, {"m": "answer", "do": "here"})
	is_true(seen.is_empty(), "and only from the host")
	var h = a_story(); var sent := [0]
	h.seat_of = func(_id): return "left"
	h.picture = func(): sent[0] += 1; return []
	h.post = func(_to, _m): return false
	for k in 100: h.hear(2, {"m": "answer", "do": "here"})
	is_true(sent[0] == 1, "nobody gets the picture over and over")
	for k in 5000: h.pass_on({"m": "card", "to": "everyone", "text": "x"})
	is_true(h._here[2].queue.size() <= 202, "a line that stands still doesn't fill the memory")
	var reached := [0]; var before := 0
	h.answer.connect(func(_m): reached[0] += 1)
	for d in [{"ask": "x", "choice": 1}, {"ask": 1}, {"ask": NAN, "choice": 1}]:
		d.merge({"m": "answer", "do": "choice"})
		h.hear(2, d)
	is_true(reached[0] == before, "no nonsense reaches the engine")
	reached[0] = 0
	for k in 5000: h.hear(2, {"m": "answer", "do": "choice", "ask": k, "choice": 1})
	is_true(reached[0] == 4, "answer after answer doesn't crowd out what else the engine has to hear: %d" % reached[0])
	h.tick_host(1.0, 5.0, [2]); h.hear(2, {"m": "answer", "do": "choice", "ask": 1, "choice": 1})
	is_true(reached[0] == 5, "and later ones still count")
	for k in 5000: h.hear(2, {"m": "answer", "do": "call", "call": "smoke"})
	is_true(reached[0] == 8, "calls count towards the same limit: %d" % reached[0])


# --- Gods Eye View with others ------------------------------------------------------------------------------------

## The battle as the host's part of Gods Eye View knows it.
class FakeBattle extends Node:
	var s := {}
	var off := {}                # seat -> what isn't theirs
	var led := {}                # seat -> group -> whether it holds its fire
	var reins
	func scenario(): return s
	func where(_what, n): return [s.places[n].at[0], 4.0, s.places[n].at[1]] if s.places.has(n) else null
	func words(t): return str(t)
	func borrowed(seat): return led.get(seat, {}).duplicate()
	func not_theirs(seat): return off.get(seat, {"men": [], "vehicles": []})


class FakeReins extends RefCounted:
	var kept := []
	var chosen := false          # the player clicks on somebody who isn't theirs
	func keep_off(list): kept.append(list); return chosen


# Host and guests with their stories and the notes between them. The guests have the scenario as it is in the file.
func eyes(guests: Array) -> Dictionary:
	var h := hosted()
	var out := {"host": h, "guests": {}}
	for id in guests:
		var g := computer(id, "P%d" % id); come_in(g, "P%d" % id); pass_time(5.0); g.room.taker.yes(); pass_time(8.0)
		out.guests[id] = {"computer": g, "seen": []}
	var file: Dictionary = h.room._reader.for_play("bridge")
	for id in [HOST] + guests:
		var c: Computer = all[id]
		var story = part("online/story.gd").new(); var eye = part("online/gods_eye.gd").new(); var battle := FakeBattle.new()
		battle.s = file.duplicate(true); battle.reins = FakeReins.new()
		eye.story = story; eye.battle = battle; eye.late_of = c.room.notes.waits; eye.name_of = c.room.name_of
		story.post = c.room.notes.post; story.dress = eye.dress; story.more = eye.whole; story.seat_of = c.room.seat_of
		story.picture = func(): return []
		story.begin(file, 0 if id == HOST else HOST); eye.begin(file)
		c.room.said.connect(func(m): if m.m == "heard": story.hear(m.from, m.message))
		var mine: Dictionary = out if id == HOST else out.guests[id]
		mine.merge({"story": story, "eye": eye, "battle": battle})
		if id != HOST:
			story.show.connect(func(m): if not eye.hear(m): mine.seen.append(m))
	h.room.start()
	for id in guests:
		all[id].room.running = true; all[id].room.notes.begin_guest(HOST)
	run_eyes(out, 2.0)
	for id in guests: out.guests[id].story.here()
	run_eyes(out, 3.0)
	return out


func run_eyes(e: Dictionary, seconds: float) -> void:
	for i in int(seconds / STEP):
		pass_time(STEP)
		e.story.tick_host(STEP, 40.0, e.host.room.in_battle())
		e.eye.tick_host(STEP, e.story.present())
		for g in e.guests.values(): g.eye.tick_guest(STEP)


func free_eyes(e: Dictionary) -> void:
	e.battle.free()
	for g in e.guests.values(): g.battle.free()


func test_eye_sign_and_reins() -> void:
	var e := eyes([2, 3]); var a: Dictionary = e.guests[2]; var b: Dictionary = e.guests[3]
	is_true(e.story.present().size() == 2, "both are in: %s" % [e.story.present()])
	is_true(a.seen.is_empty(), "nothing about it while nobody uses it: %s" % [a.seen])
	e.eye.showed(true, false); run_eyes(e, 2.0)
	is_true(a.seen == [{"m": "eye", "on": true, "used": false}] and b.seen == a.seen, "everybody reads that the host is in there: %s" % [a.seen])
	e.eye.showed(true, false); run_eyes(e, 2.0)
	is_true(a.seen.size() == 1, "once")
	e.battle.off[e.host.room.seat_of(2)] = {"men": [12, 13, 14, 40], "vehicles": [7]}
	run_eyes(e, 3.0)
	is_true(a.eye.not_mine() == {"men": [12, 13, 14, 40], "vehicles": [7]}, "who can't be led: %s" % [a.eye.not_mine()])
	is_true(b.eye.not_mine().is_empty() and b.battle.reins.kept.is_empty(), "only for whom it is meant")
	is_true(not a.battle.reins.kept.is_empty() and a.seen.size() == 1, "and it is kept, without a word on the screen")
	var told := []
	a.eye.not_yours.connect(func(): told.append(1))
	a.eye.chooses = func() -> bool: return false
	a.battle.reins.chosen = true; run_eyes(e, 5.0)
	is_true(told.is_empty(), "what the game chooses by itself says nothing: %d" % told.size())
	a.eye.chooses = func() -> bool: return true
	a.eye.looks_down = func() -> bool: return true
	a.battle.reins.chosen = true; run_eyes(e, 5.0)
	is_true(told.is_empty(), "nor a click in Gods Eye View: %d" % told.size())
	a.eye.looks_down = func() -> bool: return false
	a.battle.reins.chosen = true; run_eyes(e, 5.0)
	is_true(told.size() == 1, "whoever clicks on them reads why, once: %d" % told.size())
	e.battle.off.clear(); run_eyes(e, 3.0); a.battle.reins.kept.clear(); run_eyes(e, 1.0)
	is_true(a.eye.not_mine() == {"men": [], "vehicles": []} and a.battle.reins.kept.is_empty(), "and given back")
	free_eyes(e)


# The host leads units of a player for a while. That player reads it, not for every single one, and nobody else does.
func test_eye_borrows() -> void:
	var e := eyes([2, 3]); var a: Dictionary = e.guests[2]; var seat: String = e.host.room.seat_of(2)
	var heard := func(): return a.seen.filter(func(m): return m.m == "eye_led").map(func(m): return m.quiet)
	e.battle.led[seat] = {"one": false}; run_eyes(e, 3.0)
	is_true(heard.call() == [], "nothing while a trigger of the scenario does it")
	e.eye.showed(true, true); run_eyes(e, 3.0)
	is_true(heard.call() == [false], "the player reads it: %s" % [a.seen])
	run_eyes(e, 40.0)
	is_true(heard.call() == [false], "once")
	e.battle.led[seat] = {"one": true}; run_eyes(e, 3.0)
	is_true(heard.call() == [false, true], "and that they hold their fire now")
	for i in 10:
		e.battle.led[seat]["more%d" % i] = false; run_eyes(e, 1.0)
	is_true(heard.call() == [false, true, false], "but not with every order: %s" % [heard.call()])
	run_eyes(e, 20.0)
	is_true(heard.call() == [false, true, false, false], "only once more for all of them: %s" % [heard.call()])
	e.battle.led.clear(); run_eyes(e, 25.0)
	e.battle.led[seat] = {"one": false}; run_eyes(e, 3.0)
	is_true(heard.call().size() == 5, "taken back and borrowed again")
	is_true(not e.guests[3].seen.any(func(m): return m.m == "eye_led"), "the other one hears nothing of it")
	free_eyes(e)


# A player asks the host to look. It is a message and nothing else, not too often, and only where everybody agreed.
func test_eye_calls_the_host() -> void:
	var e := eyes([2, 3]); var a: Dictionary = e.guests[2]; var told := []; var agreed := [false]; var others := []
	e.eye.number_of = func(id): return id + 100
	e.eye.agreed = func(): return agreed[0]
	e.story.calls.connect(e.eye.hear_call); e.eye.called.connect(func(m): told.append(m)); e.story.answer.connect(func(m): others.append(m))
	is_true(a.eye.call_host([10.0, -20.0]) == 0, "it goes out"); run_eyes(e, 3.0)
	is_true(told.is_empty() and e.eye.others(1).calls.is_empty(), "but nobody hears it in a match without the mode")
	is_true(a.eye.call_host([]) > 10, "and not again at once: %d" % a.eye.call_host([]))
	agreed[0] = true; run_eyes(e, 20.0)
	is_true(a.eye.call_host([10.0, -20.0]) == 0, "later again"); run_eyes(e, 3.0)
	is_true(told.size() == 1 and told[0].name == "P2" and told[0].who == 102 and told[0].at == [10.0, -20.0], "the host reads who and where: %s" % [told])
	is_true(e.eye.others(1).calls.size() == 1 and not str(e.eye.others(1)).contains("\"id\""), "and it stays on the list")
	is_true(e.eye.take_call(102).at == [10.0, -20.0] and e.eye.others(1).calls.is_empty(), "until the host looks"); run_eyes(e, 3.0)
	is_true({"m": "eye_heard"} in a.seen and not {"m": "eye_heard"} in e.guests[3].seen, "which this player reads: %s" % [a.seen])
	run_eyes(e, 20.0); a.eye.call_host([]); run_eyes(e, 3.0)
	is_true(e.eye.take_call(102, "Bo").name == "P2" and e.eye.take_call(102, "Cy") == {}, "with several who have the mode only one goes there"); run_eyes(e, 3.0)
	is_true({"m": "eye_heard", "name": "Bo"} in a.seen, "and the player reads who: %s" % [a.seen])
	# Whoever changes their own Box may send it as often as they like, and whatever they like.
	run_eyes(e, 20.0); told.clear()
	for i in 200: a.story.call_host([i, 0.0]); run_eyes(e, 0.1)
	is_true(told.size() in [1, 2], "once in 20 seconds counts: %d" % told.size())
	run_eyes(e, 30.0); told.clear()
	for at in [[1e8, 0], ["a", "b"], [1], {"x": 1}, null, [NAN, 1.0], "10,10"]:
		e.story.hear(2, {"m": "answer", "do": "host", "at": at}); run_eyes(e, 22.0)
	is_true(told.size() == 7 and told.all(func(m): return not m.has("at")), "a point that makes no sense is left out: %s" % [told])
	run_eyes(e, 90.0)
	is_true(e.eye.others(1).calls.is_empty(), "after a minute it is gone")
	e.eye.mute(102, true); told.clear(); a.story.call_host([1.0, 1.0]); run_eyes(e, 3.0)
	is_true(told.is_empty() and e.eye.others(1).muted == [{"who": 102, "name": "P2"}], "the host can have no more of it")
	e.eye.mute(102, false); a.story.call_host([1.0, 1.0]); run_eyes(e, 3.0)
	is_true(told.size() == 1, "and take that back")
	e.story.hear(77, {"m": "answer", "do": "host"}); run_eyes(e, 1.0)
	is_true(told.size() == 1 and others.is_empty(), "nobody from outside, and the engine hears nothing: %s" % [others])
	a.computer.room.match_over(); run_eyes(e, 3.0)
	is_true(e.eye.others(1).calls.is_empty(), "whoever leaves takes their call along")
	free_eyes(e)


# Whoever leaves and comes back knows everything again.
func test_eye_in_again() -> void:
	var e := eyes([2]); var g: Dictionary = e.guests[2]
	e.eye.showed(true, true); e.battle.off[e.host.room.seat_of(2)] = {"men": [5], "vehicles": []}; run_eyes(e, 3.0)
	g.computer.room.match_over(); run_eyes(e, 2.0)
	is_true(e.story.present().is_empty(), "out of the battle")
	g.seen.clear(); g.eye.begin({}); g.computer.room.running = true; g.computer.room.notes.begin_guest(HOST); run_eyes(e, 2.0); g.story.here(); run_eyes(e, 3.0)
	is_true({"m": "eye", "on": true, "used": true} in g.seen, "in again, and the sign is there: %s" % [g.seen])
	is_true(g.eye.not_mine().get("men") == [5], "and who can't be led: %s" % [g.eye.not_mine()])
	free_eyes(e)


# What the host made while the battle runs isn't in anybody else's file.
func test_eye_made_live() -> void:
	var e := eyes([2]); var g: Dictionary = e.guests[2]; var s: Dictionary = e.battle.s
	var there: String = s.places.keys().filter(func(n): return s.places[n].has("at"))[0]
	s.places["eye_place_1"] = {"at": [30, -40], "radius": 25}
	s.people["eye_person_1"] = {"name": "Mercer", "side": "west"}
	e.story.pass_on({"m": "mark", "to": "everyone", "mark": 1, "text": "Here", "place": there})
	e.story.pass_on({"m": "mark", "to": "everyone", "mark": 2, "text": "There", "place": "eye_place_1"})
	s.places[there] = {"at": [1, 2], "radius": 9}
	e.story.pass_on({"m": "mark", "to": "everyone", "mark": 3, "text": "Moved", "place": there})
	e.story.pass_on({"m": "line", "to": "everyone", "talk": "eye_talk_1", "line": 1, "who": "eye_person_1", "say": "Move up.", "seconds": 4.0})
	e.story.pass_on({"m": "sign", "to": "everyone", "who": "eye_person_1", "on": true, "soldier": 9})
	e.story.pass_on({"m": "goal", "to": "everyone", "goal": "eye_goal_1", "state": "open", "text": "Hold the mill"})
	run_eyes(e, 3.0)
	var marks: Array = g.seen.filter(func(m): return m.m == "mark")
	is_true(marks.size() == 3 and not marks[0].has("at") and marks[1].at == [30.0, -40.0] and marks[1].radius == 25.0 and marks[2].at == [1.0, 2.0], "places come as points when the file doesn't have them: %s" % [marks])
	is_true(g.seen.any(func(m): return m.m == "line" and m.name == "Mercer" and m.side == "west"), "who speaks: %s" % [g.seen])
	is_true(g.seen.any(func(m): return m.m == "sign") and g.seen.any(func(m): return m.m == "goal" and m.text == "Hold the mill"), "a sign and a goal of the host's")
	free_eyes(e)


func test_eye_hostile_host() -> void:
	var e := eyes([2]); var g: Dictionary = e.guests[2]
	for i in 500:
		g.story.hear(HOST, {"m": "story", "show": {"m": "goal", "goal": "eye_goal_%d" % i, "state": "open", "text": "x"}})
		g.story.hear(HOST, {"m": "story", "show": {"m": "sign", "who": "eye_%d" % i, "on": true, "soldier": i}})
	is_true(g.seen.filter(func(m): return m.m == "goal").size() == g.story.MOST_MADE and g.seen.filter(func(m): return m.m == "sign").size() == g.story.MOST_MADE, "only a few made up ones")
	g.story.end(); g.story.begin({}, HOST); g.seen.clear()
	for i in 100:
		for on in [true, false]: g.story.hear(HOST, {"m": "story", "show": {"m": "sign", "who": "eye_%d" % i, "on": on, "soldier": i}})
	is_true(g.seen.size() == 200, "a name that is off the screen makes room for another: %d" % g.seen.size())
	for text in ["1-999999999", "-5", "5-1", "a", "1-2-3", "0-1999,3000-3001", "99999999999", " 7", "+7"]:
		var list: Array = g.eye.in_full(text)
		is_true(list.size() <= g.eye.MOST_NUMBERS and list.all(func(n): return n is int and n >= 0), "%s: %d" % [text, list.size()])
	g.story.hear(HOST, {"m": "story", "show": {"m": "reins", "men": "1,".repeat(100000), "vehicles": 5}})
	is_true(g.eye.not_mine() == {"men": [], "vehicles": []}, "too long and of the wrong kind")
	free_eyes(e)


# There is no message with which a guest could reach the mode.
func test_eye_hostile_guest() -> void:
	var e := eyes([2]); var heard_ := []
	e.story.answer.connect(func(m): heard_.append(m)); e.story.show.connect(func(m): heard_.append(m))
	for m in [{"m": "eye", "on": true}, {"m": "act", "action": {"a": "place"}}, {"m": "answer", "do": "act", "action": {"a": "kill", "who": ["platoon"]}}, {"m": "story", "show": {"m": "eye", "on": true, "used": true}},
			{"m": "story", "show": {"m": "reins", "men": "1-50"}}, {"m": "answer", "do": "eye"}]:
		e.host.room._hear_note(2, m); e.story.hear(2, m)
	run_eyes(e, 2.0)
	is_true(heard_.is_empty() and not e.eye._on and e.eye.not_mine().is_empty(), "nothing: %s" % [heard_])
	free_eyes(e)


# 300 men in turns, Steam takes only every third version, and the lists still arrive, the last one last.
func test_eye_slow_and_many() -> void:
	var e := eyes([2, 3])
	for c in all.values(): c.lobby.slow = [1.0, 3.0]
	var seat: String = e.host.room.seat_of(2)
	for k in 12:
		e.battle.off[seat] = {"men": range(k % 2, 600, 2), "vehicles": range(1000, 1040)}
		e.eye.showed(k % 2 == 0, true)
		run_eyes(e, 1.0)
	e.battle.off[seat] = {"men": [77], "vehicles": []}
	run_eyes(e, 40.0)
	is_true(e.guests[2].eye.not_mine() == {"men": [77], "vehicles": []}, "the newest list counts: %d" % e.guests[2].eye.not_mine().get("men", []).size())
	is_true(e.guests[3].seen.back() == {"m": "eye", "on": false, "used": true}, "and the newest sign: %s" % [e.guests[3].seen.back()])
	is_true(e.eye.others(100) == {"here": 2, "late": [], "heavy": false, "calls": [], "muted": []} and e.eye.others(400).heavy, "nobody is late: %s" % [e.eye.others(100)])
	for i in 30: e.story.pass_on({"m": "card", "to": "everyone", "text": "many words ".repeat(20)})
	run_eyes(e, 1.0)
	is_true(e.eye.others(1).late.is_empty(), "much at once is no reason to warn")
	run_eyes(e, 20.0)
	all[2].lobby.slow = [500.0, 600.0]; all[HOST].lobby.slow = [500.0, 600.0]; all[2].lobby._news = {}; all[HOST].lobby._news = {}
	e.story.pass_on({"m": "card", "to": "everyone", "text": "x"}); run_eyes(e, 1.0)
	e.story.pass_on({"m": "card", "to": "everyone", "text": "y"}); run_eyes(e, 7.0)
	is_true("P2" in e.eye.others(1).late, "somebody whom it doesn't reach is named: %s" % [e.eye.others(1)])
	free_eyes(e)


func test_eye_numbers() -> void:
	var eye = part("online/gods_eye.gd")
	is_true(eye.in_short([9, 4, 5.0, 6, 5]) == "4-6,9" and eye.in_short([]) == "" and eye.in_full("4-6,9") == [4, 5, 6, 9] and eye.in_full("") == [], "short and back")
	for i in 50:
		var list := range(300).filter(func(_n): return randf() < 0.4)
		is_true(eye.in_full(eye.in_short(list)) == list, "any list")


# So much at once that the line starts over: what has to go from the others' screens still goes.
func test_eye_line_starts_over() -> void:
	var e := eyes([2]); var g: Dictionary = e.guests[2]
	e.eye.showed(true, false); e.story.pass_on({"m": "goal", "to": "everyone", "goal": "eye_goal_1", "state": "open", "text": "x"}); run_eyes(e, 3.0)
	all[2].lobby.slow = [3.0, 4.0]
	for i in 60: e.story.pass_on({"m": "card", "to": "everyone", "text": "long words ".repeat(50)})
	e.story.pass_on({"m": "goal", "to": "everyone", "goal": "eye_goal_1", "state": "gone"}); e.eye.showed(false, false)
	for i in 400: e.story.pass_on({"m": "card", "to": "everyone", "text": "long words ".repeat(50)})
	run_eyes(e, 90.0)
	is_true({"m": "eye", "on": false, "used": false} in g.seen, "the host isn't in there any more")
	is_true(g.seen.any(func(m): return m.m == "goal" and m.state == "gone"), "and the goal is gone")
	free_eyes(e)


func test_eye_end() -> void:
	var e := eyes([2, 3])
	e.eye.showed(true, true); e.story.pass_on({"m": "end", "to": "everyone", "result": "won"}); run_eyes(e, 3.0)
	is_true([2, 3].all(func(i): return e.guests[i].seen.any(func(m): return m.m == "end" and m.helped)), "the closing screen says that the host changed the battle")
	free_eyes(e)


func test_eye_hostile_calls() -> void:
	var e := eyes([2]); var g: Dictionary = e.guests[2]
	for i in 300:
		g.story.hear(HOST, {"m": "story", "show": {"m": "counter", "counter": "c%d" % i, "state": "open", "text": "x", "have": 1}})
		g.story.hear(HOST, {"m": "story", "show": {"m": "call", "call": "c%d" % i, "state": "ready", "text": "x"}})
	var count := func(kind: String): return g.seen.filter(func(m): return m.m == kind).size()
	is_true(count.call("counter") == g.story.MOST_MADE and count.call("call") == g.story.MOST_MADE, "numbers and calls have an end, too")
	g.story.hear(HOST, {"m": "story", "show": {"m": "counter", "counter": "c1", "state": "gone"}})
	g.story.hear(HOST, {"m": "story", "show": {"m": "counter", "counter": "new", "state": "open", "text": "x", "have": 1}})
	is_true(g.seen.back().get("counter") == "new", "one that is gone makes room")
	var heard_ := []
	e.story.answer.connect(func(m): heard_.append(m))
	for i in 100: e.story.hear(2, {"m": "answer", "do": "call", "call": "help"})
	is_true(heard_.size() in range(1, 5), "a guest who calls without end is heard %d times" % heard_.size())
	free_eyes(e)


# Whatever happens in whatever order, while players drop out, come back and hear late: in the end everybody's screen shows
# what the host's battle says.
func test_eye_storm() -> void:
	for lap in 12:
		seed(lap)
		all = {}
		var e := eyes([2, 3]); var goals := {}; var signs := {}
		e.story.picture = func(): return goals.values()
		var out := {2: false, 3: false}
		for c in all.values(): c.lobby.slow = [[0.05, 0.3], [0.5, 1.5], [1.0, 3.0]][lap % 3]
		for k in 150:
			match randi() % 10:
				0: e.eye.showed(randf() < 0.5, k > 20)
				1, 2:
					var n := "eye_goal_%d" % (randi() % 6)
					var m := {"m": "goal", "to": "everyone", "goal": n, "state": ["open", "done", "gone"].pick_random(), "text": "Text %d" % k}
					if m.state == "gone": goals.erase(n)
					else: goals[n] = m
					e.story.pass_on(m)
				3:
					var n := "eye_person_%d" % (randi() % 4)
					signs[n] = randf() < 0.5
					e.story.pass_on({"m": "sign", "to": "everyone", "who": n, "on": signs[n], "soldier": 5})
				4, 5: e.battle.off[e.host.room.seat_of([2, 3].pick_random())] = {"men": range(randi() % 50, 60, 1 + randi() % 3), "vehicles": [randi() % 9]}
				6:
					for i in 260 if randf() < 0.3 else 5: e.story.pass_on({"m": "card", "to": "everyone", "text": "many words ".repeat(20)})
				7:
					var id: int = [2, 3].pick_random(); var g: Dictionary = e.guests[id]
					if out[id]:
						g.seen.clear(); g.story.begin(e.battle.s, HOST); g.eye.begin(e.battle.s); g.computer.room.running = true; g.computer.room.notes.begin_guest(HOST)
						run_eyes(e, 0.5); g.story.here()
					else: g.computer.room.match_over()
					out[id] = not out[id]
				8: run_eyes(e, randf() * 2.0)
				9:                                       # not sure whether everything came
					var id: int = [2, 3].pick_random()
					if not out[id]: e.guests[id].story.here()
			if randf() < 0.5: run_eyes(e, 0.1)
		for id in out:
			if out[id]:
				var g: Dictionary = e.guests[id]
				g.seen.clear(); g.story.begin(e.battle.s, HOST); g.eye.begin(e.battle.s); g.computer.room.running = true; g.computer.room.notes.begin_guest(HOST); run_eyes(e, 0.5); g.story.here()
		run_eyes(e, 90.0)
		for id in e.guests:
			var g: Dictionary = e.guests[id]; var now := {"goals": {}, "signs": {}, "eye": {"on": false, "used": false}}
			for m in g.seen:
				match m.m:
					"goal":
						if m.state == "gone": now.goals.erase(m.goal)
						else: now.goals[m.goal] = [m.state, m.text]
					"sign": now.signs[m.who] = m.on
					"eye": now.eye = {"on": m.on, "used": m.used}
			var should := {}
			for n in goals: should[n] = [goals[n].state, goals[n].text]
			var who := "lap %d, player %d: " % [lap, id]
			is_true(now.goals == should, who + "goals %s, not %s" % [now.goals, should])
			is_true(signs.keys().all(func(n): return now.signs.get(n, false) == signs[n]), who + "signs %s, not %s" % [now.signs, signs])
			is_true(now.eye == {"on": e.eye._on, "used": e.eye._used}, who + "the host is in there %s" % [now.eye])
			var off: Dictionary = e.battle.not_theirs(e.host.room.seat_of(id)); var got: Dictionary = g.eye.not_mine()
			is_true(got.get("men", []) == off.men and got.get("vehicles", []) == off.vehicles, who + "led by others: %s, not %s" % [got, off])
		free_eyes(e)
		for c in all.values(): c.room.leave()
