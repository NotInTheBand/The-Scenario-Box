extends SceneTree
# Gods Eye View in a normal skirmish: when it may be used, when the others are asked, and whether the game is left as it was.
# The lobby, the battle and whoever asks the others are made up.
#   godot --headless --no-header --path . --script dev/tests/gods_eye_skirmish.gd

const HOME := "res://scenario_box/"

var bad := 0


# What the game says, as game/normal.gd passes it on.
class Normal extends RefCounted:
	var field
	var gone := []
	var id := 0
	var about := {}
	var runs := ""
	var shown := false
	var one := false
	func missing() -> Array: return gone
	func lobby() -> int: return id
	func about_lobby() -> Dictionary: return about if id != 0 else {}
	func battle() -> String: return runs
	func only_shown() -> bool: return shown
	func one_window(yes: bool) -> void: one = yes
	func let_go() -> void: one = false
	var said := []
	func say(text: String) -> bool:
		said.append(text)
		return true
	func open(number: int) -> void:
		id = number
		about = {"open": true, "here": true, "leads": true, "playing": false, "fits": true, "people": 3}


class Se extends RefCounted:
	var online := false
	func is_online_mp() -> bool: return online


# DefiladeSE. With `asks` there is a manager behind it, which answers as docs/gods-eye.md says.
class NewApi extends Api:
	func get_battle_process_mode() -> String: return "auto"


class Api extends RefCounted:
	var se := Se.new()
	var allowed := false
	var asks := true
	var wanted := false
	var sent := []
	var used := []
	var _hears: Callable
	func get_se(): return se
	func is_online_mp() -> bool: return se.online and not allowed
	func on(_n: String, f: Callable) -> void: _hears = f
	func emit(n: String, x) -> void:
		if n == "lobby_part_use":
			used.append(x.on)
			return
		sent.append(x)
		wanted = x.on
		if asks: answer("wait" if wanted else "none", 1 if wanted else 0, 3 if wanted else 0)
	func answer(state, yes = 0, all = 0) -> void:
		_hears.call({"mod": "scenario_box", "part": "gods_eye", "state": state, "why": "", "yes": yes, "all": all})
	func raw(x) -> void: _hears.call(x)


class Field extends RefCounted:
	func missing(_a, _b, _c) -> Array: return []


class Mode extends Node:
	var field := Field.new()
	var load_part: Callable
	signal showed(on)


var api: Api
var normal: Normal
var s: Node
var mode_: Mode


func _initialize() -> void:
	alone()
	asked()
	on_the_way()
	long_words()
	nobody_asks()
	not_for_us()
	hostile()
	await process_frame
	card()
	s.free()
	mode_.free()
	print("All good." if bad == 0 else "%d FAILED" % bad)
	quit(1 if bad else 0)


func anew() -> void:
	if s != null: s.free(); mode_.free()
	api = Api.new()
	var mode := Mode.new()
	mode.load_part = func(path: String): return load(HOME + path)
	s = load(HOME + "gods_eye/skirmish.gd").new()
	s.setup(mode, api)
	normal = Normal.new()
	s.normal = normal
	s.works = true
	mode_ = mode


func wait(seconds: float) -> void:
	for i in ceili(seconds / 0.25): s._process(0.25)


func alone() -> void:
	anew()
	check(not s.is_here(), "nothing without a battle")
	normal.runs = "skirmish"
	check(s.is_here() and s.why() == "" and s.is_alone(), "alone it just works, and nobody is asked")
	wait(4)
	check(not s.tell("Hold") and normal.said.is_empty(), "words go nowhere else")
	check(api.sent.is_empty() and s.look().place == "battle", "and nothing is sent")
	normal.shown = true
	check(s.is_here() and s.why() == s.WHY.second, "in a second program it says what to do")
	s._api = NewApi.new()
	check(s.why() == s.WHY.second_mode, "with the names that DefiladeSE uses since 1.3.0")


func asked() -> void:
	anew()
	normal.open(7)
	api.se.online = true
	wait(4)
	check(s.look() == {"place": "lobby", "wanted": false, "state": "off", "yes": 0, "all": 0}, "off at first")
	check(api.sent.all(func(x): return not x.on), "nobody is asked before the host wants it")
	s.want(true)
	check(s.look().state == "asking" and s.look().yes == 1 and s.look().all == 3, "then they are, and the host sees how many have answered")
	check(not normal.one, "until all have, the match stays as the game wants it")
	api.answer("yes", 3, 3)
	check(s.look().state == "yes" and normal.one, "with everybody's yes it runs in the host's window")
	api.answer("wait", 3, 4)
	check(s.look().state == "asking" and not normal.one, "somebody comes in: not any more")
	api.answer("no", 3, 4)
	check(s.look().state == "no" and not normal.one, "a no is shown")
	api.answer("yes", 4, 4)
	normal.about.merge({"open": false}, true)
	wait(1)
	check(normal.one, "START pressed: it stays that way until the match runs")
	s.want(false)
	check(s._wanted, "and the wish can't change any more")
	normal.about.playing = true
	normal.runs = "skirmish"
	wait(1)
	check(not normal.one, "then the game has its own way back, for the next match")
	check(s.is_here() and s.why() == s.WHY.not_all, "as long as DefiladeSE says online, it stays closed")
	api.allowed = true
	api.answer("on", 0, 0)
	check(s.why() == "" and not s.is_alone(), "once the answer is turned round, it opens")
	check(s.tell("Hold the bridge") and normal.said == ["Hold the bridge"], "what the host says reaches the others")
	mode_.showed.emit(true)
	mode_.showed.emit(false)
	check(api.used == [true, false], "whoever asked hears when it is used, to tell the others")
	api.allowed = false
	api.answer("off", 0, 0)
	check(s.why() == s.WHY.not_all, "and closes when somebody comes in who wasn't asked")
	normal.open(8)
	normal.runs = ""
	wait(1)
	check(not s.look().wanted, "another lobby begins without the wish")
	s.want(true)
	api.answer("yes", 2, 2)
	normal.id = 0
	wait(1)
	check(not normal.one and not s._wanted, "leaving gives everything back")
	normal.open(9)
	wait(1)
	s.want(true)
	api.answer("yes", 2, 2)
	s.let_go()
	check(not normal.one and not api.wanted, "so does taking the mod out")


func on_the_way() -> void:
	anew()
	normal.open(7)
	wait(1)
	s.want(true)
	normal.about.merge({"open": false, "playing": true}, true)
	normal.runs = "skirmish"
	check(s.why() == s.WHY.not_all, "whoever hasn't joined yet counts, too")
	api.answer("on", 0, 0)
	check(s.why() == "", "it opens before they are there if they agreed")
	api.answer("off", 0, 0)
	normal.about.people = 1
	api.se.online = true
	check(s.why() == s.WHY.alone, "alone in a lobby: it says what to do")


# A line of the game's chat has a limit.
func long_words() -> void:
	var cut: Callable = load(HOME + "game/normal.gd").lines
	check(cut.call("Hold the\nbridge") == PackedStringArray(["Hold the bridge"]), "a short text is one line")
	var long := "Hold the bridge until the last tank is across. ".repeat(6).strip_edges()
	var out: PackedStringArray = cut.call(long)
	check(out.size() == 3 and Array(out).all(func(l): return l.length() <= 120) and " ".join(out) == long, "a long one is cut between words, and nothing is lost")
	check(cut.call("a".repeat(250)).size() == 3 and cut.call(" \n ").is_empty(), "one endless word, and nothing at all")


func nobody_asks() -> void:
	anew()
	normal.open(7)
	api.se.online = true
	api.asks = false
	wait(1)
	check(s.look().state == "off", "a moment to answer")
	wait(4)
	check(s.look().state == "nobody_asks", "nobody answers: the host hears why it can't be")
	check(api.sent.size() in [2, 3], "asked now and then, not all the time (%d)" % api.sent.size())
	normal.about.open = false
	normal.runs = "skirmish"
	check(s.why() == s.WHY.nobody_asks, "and it stays closed in the match")
	normal.open(7)
	api.asks = true
	wait(4)
	check(s.look().state == "off", "a manager that comes later is found")


func not_for_us() -> void:
	anew()
	api.se.online = true
	normal.open(7)
	normal.about.merge({"here": false}, true)
	wait(1)
	check(s.look().state == "elsewhere", "another player's PC runs it")
	normal.about.leads = false
	check(s.look().place == "", "a guest sees no switch")
	normal.about.merge({"open": false, "playing": true}, true)
	normal.runs = "skirmish"
	normal.shown = true
	check(not s.is_here() and s.why() == s.WHY.elsewhere, "and the key means nothing to them")
	normal.open(7)
	normal.about.fits = false
	check(s.look().state == "unfit", "three sides or another kind of match")
	normal.shown = false
	normal.runs = "three"
	check(s.is_here() and s.why() == s.WHY.three, "three sides: it says so")
	normal.runs = "other"
	check(not s.is_here(), "the campaign, a replay or the tutorial aren't for us")
	s.works = false
	normal.runs = "skirmish"
	check(not s.is_here() and s.why() == s.WHY.changed and s.look().place == "", "after an update that changed too much, nothing of it is there")


func hostile() -> void:
	anew()
	normal.open(7)
	for x in [null, 5, [], {}, {"mod": 3}, {"mod": "scenario_box"}, {"mod": "other", "part": "gods_eye", "state": "yes"}, {"mod": "scenario_box", "part": "gods_eye", "state": []},
			{"mod": "scenario_box", "part": "gods_eye", "state": "always"}]:
		api.raw(x)
	check(s._said.is_empty(), "nonsense from another mod changes nothing")
	api.raw({"mod": "scenario_box", "part": "gods_eye", "state": "yes", "yes": "many", "all": 1e9, "why": 4})
	check(s._said == {"state": "yes", "why": "", "yes": 0, "all": 0}, "and neither do strange numbers")


func card() -> void:
	var look = load(HOME + "screens/look.gd").new()
	look.words = JSON.parse_string(FileAccess.get_file_as_string(HOME + "text/en.json"))
	var c = load(HOME + "screens/gods_eye/skirmish_card.gd").new()
	root.add_child(c)
	c.setup(look)
	c.key = func() -> String: return "F7"
	c.toggle()
	check(not c.is_open(), "no card outside of a lobby")
	for state in ["off", "asking", "yes", "no", "alone", "nobody_asks", "elsewhere", "unfit"]:
		c.show_state({"place": "lobby", "wanted": state in ["asking", "yes", "no", "alone"], "state": state, "yes": 1, "all": 3})
		if not c.is_open(): c.toggle()
		check(texts(c).all(func(t): return not "eye." in t.to_lower() and not "{" in t), "words for \"%s\"" % state)
	c.show_state({"place": "", "wanted": false, "state": "", "yes": 0, "all": 0})
	check(not c.is_open() and not c.is_there(), "it goes with the lobby")
	c.free()


func texts(n: Node) -> Array:
	var out := [n.text] if n is Label or n is Button else []
	for x in n.get_children(): out.append_array(texts(x))
	return out


func check(good: bool, what: String) -> void:
	if not good: bad += 1
	print(("ok      " if good else "FAILED  ") + what)
