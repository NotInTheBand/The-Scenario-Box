extends SceneTree
## Tries how a mission asks for the player's radio and steers it (screens/steer.gd), with a made-up radio that only notes what it hears.
##   godot --headless --no-header --path . --script dev/tests/steer.gd

const Steer := preload("res://scenario_box/screens/steer.gd")

var checks := 0
var failed := 0


class MadeUp extends RefCounted:
	signal changed
	signal song_changed
	var log := []
	var state := "asking"
	var asked := {}
	var plays := {}
	var is_lent := false
	var keeps := false                 # the player told it to keep their music in every mission
	var is_busy := false               # another mod has its turn
	func is_open() -> bool: return true
	func load_bytes(what: Variant, how: Dictionary) -> RefCounted:
		var made := Sound.new()
		made.what = what
		made.how = how
		return made
	func add_station(what: Dictionary) -> RefCounted:
		log.append(["station", what.name, what.dial, what.songs.size(), what.mission])
		return Station.new()
	func take_over(what: Dictionary) -> RefCounted:
		asked = what
		is_lent = false
		plays = {}
		state = "waiting" if is_busy else "no" if keeps else "asking"
		return self
	func answer() -> String: return state
	func is_heard() -> bool: return state == "yes" and not is_lent
	func playing() -> Dictionary: return plays
	func lend(on: bool, how := {}) -> bool:
		log.append(["lend", on, how])
		is_lent = on
		return true
	func play(list: String, how: Dictionary) -> bool:
		log.append(["play", list, how])
		if not how.after:
			plays = {"list": list} if asked.lists.has(list) and not asked.lists[list] is Array else {}
		return true
	func next(how: Dictionary) -> bool:
		log.append(["next", how])
		return true
	func set_loudness(value: float, how: Dictionary) -> bool:
		log.append(["loudness", value, how])
		return true
	func widget(how: String) -> bool:
		log.append(["widget", how])
		return true
	func end() -> void: state = "over"
	func reply(yes: bool) -> bool:
		if state != "asking":
			return false                   # one answer for each question
		state = "yes" if yes else "no"
		changed.emit()
		return true


class Sound extends RefCounted:
	var what: Variant
	var how := {}
	func is_loading() -> bool: return false


class Station extends RefCounted:
	func remove() -> void: pass


func _init() -> void:
	for m in get_method_list().map(func(x): return x.name).filter(func(n): return n.begins_with("test_")):
		var before := failed
		call(m)
		print("%s  %s" % ["ok  " if failed == before else "FAIL", m.trim_prefix("test_").replace("_", " ")])
	print("%d checks, %d failed" % [checks, failed])
	quit(1 if failed > 0 else 0)


func same(is_: Variant, should: Variant, what: String) -> void:
	checks += 1
	if is_ != should:
		failed += 1
		print("  FAIL: %s\n    is:     %s\n    should: %s" % [what, is_, should])


func play(data := {}, more := {}) -> Dictionary:
	var out := {"pack": "p", "scenario": "s", "data": {"music": {"calm": {"files": ["media/01_calm_night.ogg", "media/2.ogg"], "shuffle": true, "loudness": 60, "pause": "0:10"}, "fight": {"file": "media/fight.ogg", "once": true}}}, "words": func(t: String) -> String: return "Nachtwache" if t == "@night" else t,
		"sound_bytes": func(file: String) -> Callable: return func() -> PackedByteArray: return file.to_utf8_buffer(), "sound_clip": func(_file: String) -> Dictionary: return {"gain": 2.0}}
	out.data.merge(data, true)
	return out.merged(more, true)


func test_what_a_scenario_wishes() -> void:
	same(Steer.wishes_of({}), {"music": false, "hide": false, "starts_hidden": false}, "nothing")
	same(Steer.wishes_of({"music": {"a": {}}}), {"music": true, "hide": false, "starts_hidden": false}, "music asks by itself")
	same(Steer.wishes_of({"music": {"a": {}}, "radio": {"take_over": false, "hide_widget": true}}), {"music": false, "hide": true, "starts_hidden": true}, "only hidden")
	same(Steer.wishes_of({"radio": {"take_over": true}}), {"music": false, "hide": false, "starts_hidden": false}, "nobody is asked for silence")
	same(Steer.wishes_of({"events": {"e": {"do": [{"if": [], "then": [{"radio_widget": "hidden"}]}]}}}).hide, true, "a trigger that hides it is asked about beforehand")
	for odd: Variant in [null, 4, [], {"radio": 3, "music": []}, {"radio": {"hide_widget": 1, "take_over": "no"}}]:
		same(Steer.wishes_of(odd), {"music": false, "hide": false, "starts_hidden": false}, "odd: %s" % [odd])


func test_the_station() -> void:
	var words := func(t: String) -> String: return "Nachtwache" if t == "@night" else t
	var data: Dictionary = play({"radio": {"station": "calm", "name": "@night", "dial": 60.7}}).data
	same(Steer.station_of(data, "Title", words), {"name": "Nachtwache", "songs": ["media/01_calm_night.ogg", "media/2.ogg"], "shuffle": true, "dial": 60.5}, "all of it")
	data.radio = {"station": "fight", "dial": 500}
	same(Steer.station_of(data, "Title", words), {"name": "Title", "songs": ["media/fight.ogg"], "shuffle": false, "dial": 54.5}, "without a name and with an odd place")
	for odd: Variant in ["gone", 4, null, []]:
		data.radio = {"station": odd}
		same(Steer.station_of(data, "Title", words), {}, "no such music: %s" % [odd])
	same(["media/02_night_convoy.ogg", "media/7.ogg", "a-b.wav"].map(Steer.title_of), ["Night convoy", "7", "A b"], "what a song is called")


func test_a_yes_and_the_way_through() -> void:
	var radio := MadeUp.new()
	var s := Steer.new()
	s.use(radio)
	s.begin(play({"radio": {"station": "calm"}}), "Cold Engine", true)
	same([radio.asked.title, radio.asked.own_question, radio.asked.music, radio.asked.hide_widget], ["Cold Engine", true, true, false], "what it asks")
	same([radio.asked.lists.calm.loudness, radio.asked.lists.calm.pause, radio.asked.lists.calm.shuffle, radio.asked.lists.fight.once, radio.asked.lists.none], [0.6, 10.0, true, true, []], "its lists")
	same([radio.asked.lists.calm.songs[0].how, radio.asked.lists.calm.songs[0].what.call()], [{"title": "Calm night", "gain": 2.0}, "media/01_calm_night.ogg".to_utf8_buffer()], "a song")
	same(radio.log, [["widget", "shown"], ["station", "Cold Engine", 54.5, 2, "Cold Engine"]], "widget and station")
	radio.log.clear()
	s.hear({"m": "music", "music": "calm", "fade": 3, "seed": 7, "turn": 1})
	same(radio.log, [["play", "calm", {"fade": 3.0, "after": false, "back": false, "seed": 7, "turn": 1}]], "music, before any answer")
	same([s.asks(), s.is_heard()], [true, false], "not heard yet")
	s.decide(true)
	same([s.asks(), s.is_heard()], [false, true], "heard")
	radio.log.clear()
	s.hear({"m": "next_track", "fade": 1})
	s.hear({"m": "music_loudness", "loudness": 30, "fade": 1})
	s.hear({"m": "radio_widget", "is": "locked"})
	s.hear({"m": "radio_widget", "is": "nonsense"})
	same(radio.log, [["next", {"fade": 1.0}], ["loudness", 0.3, {"fade": 1.0}], ["widget", "locked"], ["widget", "shown"]], "the rest")
	same(s.hear({"m": "sound"}), false, "and nothing else")
	s.over()
	same([radio.state, s.take, s.answer()], ["over", null, ""], "over")


func test_the_music_goes_back_to_the_player() -> void:
	var radio := MadeUp.new()
	var s := Steer.new()
	s.use(radio)
	s.begin(play(), "T")
	s.decide(true)
	radio.log.clear()
	var short := func() -> Array:
		var out := radio.log.map(func(l: Array) -> Array: return [l[0], l[1], l[2].get("after"), l[2].get("back")])
		radio.log.clear()
		return out
	s.hear({"m": "music", "music": "radio", "after": true})
	same(short.call(), [["lend", true, true, null]], "after the track that plays")
	s.hear({"m": "music", "music": "calm", "after": true})
	same(short.call(), [["lend", false, null, null], ["play", "calm", true, false]], "or the next piece after it")
	s.hear({"m": "music", "music": "radio"})
	same(short.call(), [["lend", true, false, null]], "at once")
	s.hear({"m": "music", "music": "fight", "back": true})
	same(short.call(), [["play", "fight", false, true]], "a piece in between: Radio goes back by itself")
	s.hear({"m": "music", "music": "calm", "after": true})
	same(short.call(), [["lend", false, null, null], ["play", "calm", false, false]], "nobody waits for a track that isn't heard")
	s.hear({"m": "music", "music": "none"})
	same([short.call().back(), radio.plays], [["play", "none", false, false], {}], "silence is the mission's")


func test_a_closing_screen_without_music() -> void:
	for yes: bool in [true, false]:
		var radio := MadeUp.new()
		var s := Steer.new()
		s.use(radio)
		s.begin(play(), "T")
		s.decide(yes)
		s.hear({"m": "music", "music": "calm"})
		s.hear({"m": "radio_widget", "is": "locked"})
		s.play("", 1.5)                    # as screens.gd does it at the end
		s.give_back()
		same([radio.is_lent, radio.log.back(), s.answer()], [true, ["widget", "shown"], "yes" if yes else "no"], "the player's own plays, nothing stays locked, and the answer holds")
		var late := MadeUp.new()
		s.use(late)
		same([late.is_lent, late.log.filter(func(l: Array) -> bool: return l[0] == "widget").back()], [true, ["widget", "shown"]], "also for a radio that comes now")
		s.begin(play(), "T")
		s.hear({"m": "music", "music": "calm"})
		same([s.answer(), s.is_heard(), late.is_lent], ["yes" if yes else "no", yes, false], "started over: the last answer, and the mission's music again")


func test_who_answers_and_how_long_it_counts() -> void:
	var radio := MadeUp.new()
	var s := Steer.new()
	s.use(radio)
	s.begin(play(), "T", true)
	s.close_question()
	same([s.answer(), s.asks()], ["no", false], "no answer is a no")
	s.begin(play(), "T")
	same([s.answer(), radio.asked.own_question, s.may_choose()], ["no", true, false], "nobody is asked twice about the same mission")
	radio.state = "yes"
	radio.changed.emit()
	s.begin(play(), "T", true)
	same([s.answer(), s.may_choose()], ["yes", true], "what they changed on the radio counts, and the page shows it")
	s.hear({"m": "music", "music": "calm"})
	for yes: bool in [false, true, true, false]:
		radio.log.clear()
		s.decide(yes)
		same([s.answer(), s.is_heard()], ["yes" if yes else "no", yes], "they can think again while the page is open")
	same(radio.log.map(func(l: Array) -> String: return l[0]), ["widget", "play"], "and the music comes along, the station stays")
	s.close_question()
	s.decide(true)
	same([s.answer(), s.may_choose()], ["no", false], "then it holds")
	s.begin(play({}, {"scenario": "other"}), "T")
	same([s.asks(), radio.asked.own_question], [true, false], "another mission asks, on the radio without a briefing")
	s.begin(play({}, {"testing": true}), "T", true)
	same(s.answer(), "yes", "from the editor")
	radio.keeps = true
	s.begin(play({}, {"scenario": "third"}), "T", true)
	s.decide(true)
	same([s.answer(), s.asks(), s.may_choose()], ["no", false, false], "and never against their setting")
	s.begin(play({"music": {}}), "T", true)
	same([s.take, s.asks()], [null, false], "without music nobody is asked")


func test_another_mod_has_its_turn() -> void:
	var radio := MadeUp.new()
	radio.is_busy = true
	var s := Steer.new()
	s.use(radio)
	var turn := func() -> void:
		radio.state = "asking"
		radio.changed.emit()
	s.begin(play(), "T", true)
	same([s.answer(), s.may_choose()], ["waiting", false], "nobody can answer yet")
	turn.call()
	same(s.may_choose(), true, "now they can")
	s.begin(play(), "T", true)
	s.close_question()
	same([s.answer(), radio.asked.own_question], ["waiting", false], "the page is gone, so Radio will ask")
	turn.call()
	same(s.asks(), true, "and it does")
	s.decide(true)
	s.begin(play(), "T", true)
	turn.call()
	same([s.answer(), s.is_from_before], ["yes", true], "what they said before still counts when the turn comes")
	radio.is_busy = false
	s.begin(play({}, {"scenario": "again"}), "T", true)
	s.decide(true)
	radio.is_busy = true
	s.decide(false)
	same(s.answer(), "waiting", "they think again, and another mod is quicker")
	var told := []
	var hear := func() -> void: told.append([s.answer(), s.is_from_before])
	s.changed.connect(hear)
	turn.call()
	s.changed.disconnect(hear)
	same(s.answer(), "no", "their last word counts, not the one before")
	same(told.back(), ["no", true], "and the page hears that it is from before")


func test_a_radio_that_comes_later() -> void:
	var s := Steer.new()
	s.begin(play(), "T")
	s.hear({"m": "music", "music": "fight"})
	s.hear({"m": "music_loudness", "loudness": 50})
	s.hear({"m": "music", "music": "calm", "seed": 3})
	s.hear({"m": "next_track"})
	s.hear({"m": "radio_widget", "is": "locked"})
	same(s.answer(), "", "nobody there")
	var radio := MadeUp.new()
	s.use(radio)
	same(radio.log.map(func(l: Array) -> Variant: return l.slice(0, 2) if l[0] in ["play", "widget", "loudness"] else l[0]), [["widget", "locked"], ["loudness", 0.5], ["play", "calm"], "next"], "hears what still counts")
	same(radio.log[2][2].gone >= 0.0, true, "and how long ago")
	s.use(null)
	same([radio.state, s.answer()], ["over", ""], "gone again")
	s.begin(play({}, {"scenario": "late"}), "T", true)
	s.close_question(false)
	s.use(radio)
	same([s.asks(), radio.asked.own_question], [true, false], "the briefing had no question, so the radio asks")
	s.begin(play({}, {"scenario": "during"}), "T", true)
	s.close_question(false)
	same([s.asks(), radio.asked.own_question], [true, false], "also if it came while they read")
	s.use(null)
	s.hear({"m": "music", "music": "fight"})
	s.decide(true)
	s.over()


func test_what_a_later_radio_still_hears() -> void:
	var asks := func(steps: Array) -> Array:
		var s := Steer.new()
		s.begin(play({"music": {"calm": {"files": ["media/a.ogg", "media/b.ogg"]}, "fight": {"file": "media/fight.ogg"}, "march": {"files": ["media/b.ogg", "media/c.ogg"]}}}), "T")
		for step in steps:
			s.hear({"m": "next_track"} if step == ">" else {"m": "music", "music": step.trim_prefix("+").trim_prefix("<"), "after": step.begins_with("+"), "back": step.begins_with("<")})
		var out := s._asked.map(func(one: Dictionary) -> String: return ("+" if one.message.get("after") == true else "<" if one.message.get("back") == true else "") + one.message.get("music", ">"))
		s.over()
		return out
	same(asks.call(["calm", "fight"]), ["fight"], "another piece, and what was before is forgotten")
	same(asks.call(["calm", ">", "fight", "calm", "calm"]), ["calm"], "it began anew, and the same once more just goes on")
	same(asks.call(["fight", "+calm", "calm"]), ["fight", "+calm", "calm"], "it may play already, as it waited for the end of another")
	same(asks.call(["fight", "<calm", ">", "calm"]), ["fight", "<calm", ">", "calm"], "or was put in between")
	same(asks.call(["calm", ">", "calm"]), ["calm", ">", "calm"], "or went on to its next track")
	same(asks.call(["calm", "march"]), ["calm", "march"], "a file of both isn't torn off")
	var many := []
	for i in 150:
		many.append_array(["calm", ">"])
	many = asks.call(many)
	same([many.size(), many[0], many[-1]], [Steer.MOST_ASKED, "calm", ">"], "the list stays small, and the last one is always in it")
	var s := Steer.new()
	s.begin(play(), "T")
	s.hear({"m": "music_loudness", "loudness": 50})
	s.hear({"m": "music", "music": "calm"})
	for i in 250:
		s.hear({"m": "next_track"})
	same([s._asked.size(), s._asked[0].message.m, s._asked[1].message.get("music")], [Steer.MOST_ASKED, "music_loudness", "calm"], "the piece with which it began stays, also behind a loudness")
	s.hear({"m": "music", "music": "fight"})
	s.hear({"m": "music_loudness", "loudness": 50})
	for i in 250:
		s.hear({"m": "next_track"})
	same([s._asked.size(), s._asked[0].message.get("music"), s._asked[1].message.m], [Steer.MOST_ASKED, "fight", "music_loudness"], "and so does the loudness")
	s.over()


func test_odd_missions() -> void:
	var s := Steer.new()
	s.use(MadeUp.new())
	for odd: Variant in [null, 4, {"music": {"a": 3, "b": {"files": [4, ""], "fade": [], "loudness": "x"}}, "radio": {"station": "b"}}]:
		s.begin({"data": odd}, "")
		for message in [{"m": "music", "music": 4, "fade": "x", "seed": INF, "gone": -4}, {"m": "music_loudness"}, {"m": "radio_widget"}, {}]:
			s.hear(message)
		s.over()
	for i in 1000:
		s.hear({"m": "music", "music": "a", "after": true})
	same(s._asked.size() <= Steer.MOST_ASKED, true, "it doesn't remember without end")
