extends SceneTree
# Tests of gods_eye/limits.gd: what an action costs with limits, and what is refused.
#   godot --headless --no-header --path . --script dev/tests/limits.gd

const L := {
	"resources": {"infantry": {"name": "Infantry"}, "supplies": {"name": "Supplies", "each_minute": 15}},
	"can": {
		"squads": {"do": "bring", "units": ["rifles", "mg"], "costs": {"infantry": 1.0}, "for_each": "man", "places": ["wall", "farm"], "led_by": {"wall": "first", "farm": "ai"}},
		"tanks": {"do": "bring", "units": ["tank"], "side": ["west", "east"], "costs": {"supplies": 40, "infantry": 0}, "rest": "1:00"},
		"smoke": {"do": "smoke", "for": "0:25", "most": 2.0, "rest": "1:00"},
		"mines": {"do": "lay_mines", "count": 12, "costs": {"supplies": 5}},
		"well": {"do": "heal", "costs": {"supplies": 2}, "for_each": "man"},
		"lead": {"do": "order"},
		"fresh": {"do": "refill", "costs": {"infantry": 1}, "for_each": "man"},
	},
}
const SIZES := {"rifles": [8, 0], "mg": [4, 0], "tank": [0, 1]}

var limits: GDScript = load("res://scenario_box/gods_eye/limits.gd")
var ran := 0
var bad := 0


func _init() -> void:
	for m in get_method_list():
		if m.name.begins_with("test_"):
			var before := bad
			call(m.name)
			print("%-5s %s" % ["ok" if bad == before else "FAIL", m.name.trim_prefix("test_").replace("_", " ")])
	print("%d checks, %d failed" % [ran, bad])
	quit(mini(bad, 1))


func same(got, want, about: String) -> void:
	ran += 1
	if got != want and str(got) != str(want):
		bad += 1
		print("      %s: got %s instead of %s" % [about, got, want])


func _count(units: Array) -> Dictionary:
	var out := {"men": 0, "vehicles": 0}
	for unit in units:
		var word: String = unit.get_slice(":", 0)
		if not SIZES.has(word):
			return {"why": "?"}
		var many := int(unit.get_slice(":", 1)) if ":" in unit else 0
		out.men += (many if many > 0 else SIZES[word][0]) if SIZES[word][0] > 0 else 0
		out.vehicles += maxi(1, many) if SIZES[word][1] > 0 else 0
	return out


func _bill(action: Dictionary, own := "west") -> Dictionary:
	return limits.bill(L, action, own, _count, func(who: Array) -> Dictionary: return {"men": 5 * who.size(), "vehicles": 0, "lost": {"men": 3 * who.size(), "vehicles": 0}, "sides": who.map(func(n: String) -> String: return n.get_slice("_", 0))})


func _place(units: Array, side := "west", more := {}) -> Dictionary:
	return {"a": "place", "units": units, "side": side, "at": [1.0, 2.0]}.merged(more)


func test_whose_limits_count() -> void:
	var s := {"gods_eye": L, "seats": {"god": {"gods_eye": "yes"}, "one": {"side": "west"}, "two": {"gods_eye": {"can": {}}}}}
	same(limits.of(s, "god"), {}, "a role that may do everything")
	same(limits.of(s, "one"), L, "a role that says nothing has those of the scenario")
	same(limits.of(s, "two"), {"can": {}}, "a role with its own")
	same([limits.pool(s, "one"), limits.pool(s, ""), limits.pool(s, "two")], ["", "", "two"], "one pool for all without a role for it")
	for free in ["yes", "no", ["units"]]:
		same(limits.of({"gods_eye": free}, ""), {}, "no limits: %s" % [free])
	same(limits.of({}, "nobody"), {}, "nothing said")
	same(limits.parts(L), ["units", "effects", "control"], "the parts it needs")


func test_what_it_costs() -> void:
	same(_bill(_place(["rifles"])).price, {"infantry": 8}, "a squad, by the man")
	same(_bill(_place(["rifles:6", "mg"], "west", {"owner": "ai", "facing": 90})).price, {"infantry": 10}, "a smaller one and a team")
	same(_bill(_place(["tank"], "east")).price, {"supplies": 40}, "a tank, by the piece, and nothing of what costs 0")
	same(_bill(_place(["tank:3"])).times, {"tanks": 3}, "three tanks are three")
	same(_bill({"a": "heal", "who": ["west_1", "west_2"]}).price, {"supplies": 20}, "for each man helped")
	same(_bill({"a": "refill", "who": ["west_1", "west_2"]}).price, {"infantry": 6}, "for each man who comes, not for those who stand there")
	same(_bill({"a": "order", "who": ["west_1"], "do": "hold"}).price, {}, "orders cost nothing here")
	var many := _bill({"a": "many", "actions": [_place(["rifles"]), _place(["mg"]), {"a": "heal", "who": ["west_1"]}]})
	same([many.price, many.times], [{"infantry": 12, "supplies": 10}, {"squads": 2, "well": 1}], "several at once are paid together")
	same(limits.price(L, "squads", 8), {"infantry": 8}, "the price before the click")
	same(limits.price(L, "squads", 0, 1), {"infantry": 1}, "a vehicle isn't free where each man costs")


func test_what_is_refused() -> void:
	for x in [
			[_place(["rifles:100"]), "units", "a hundred men as one squad"],
			[_place(["recon"]), "units", "a unit that isn't in it"],
			[_place(["rifles", "recon"]), "units", "one of them isn't"],
			[_place(["rifles"], "east"), "side", "another side"],
			[_place(["rifles"], "west", {"people": {}}), "extras", "with people of one's own"],
			[_place(["rifles"], "west", {"order": {}}), "extras", "with an order"],
			[{"a": "arrive", "units": ["rifles"], "side": "west", "at": [0, 0], "stay": true}, "extras", "a truck that stays"],
			[{"a": "heal", "who": ["west_1", "east_1"]}, "side", "somebody of the others"],
			[{"a": "kill", "who": ["east_1"]}, "not_here", "nothing about killing"],
			[{"a": "trigger", "event": {}}, "not_here", "a trigger"], [{"a": "copy", "who": ["west_1"], "at": [0, 0]}, "not_here", "a copy"],
			[{"a": "own", "who": ["west_1"], "owner": "player"}, "not_here", "taking somebody over"],
			[{"a": "do", "steps": [{"smoke": [0, 0], "for": "0:25"}, {"explode": [0, 0]}]}, "not_here", "a second step beside it"],
			[{"a": "do", "steps": [{"smoke": [0, 0], "for": "9:00"}]}, "extras", "longer smoke than the maker's"],
			[{"a": "do", "steps": [{"smoke": "farm", "for": "0:25"}]}, "extras", "a name instead of a spot"],
			[{"a": "do", "steps": [{"smoke": [0, 0], "for": "0:25"}], "with": {"places": {}}}, "not_here", "something brought along"],
			[{"a": "do", "steps": [{"if": {"after": 1}, "then": [{"smoke": [0, 0]}]}]}, "not_here", "a step inside of another"],
			[{"a": "do", "steps": [{"smoke": ["a", "b"], "for": "0:25"}]}, "extras", "a spot of words"],
			[{"a": "do", "steps": []}, "not_here", "no step"],
			[{"a": "many", "actions": [_place(["rifles"]), {"a": "remove", "who": ["east_1"]}]}, "not_here", "several, and one isn't allowed"]]:
		var got := _bill(x[0])
		same([got.why, got.price, got.lines], [x[1], {}, []], x[2])
	same(_bill(_place(["rifles"]), "").why, "", "without a side of its own an entry without one is for any")


func test_what_is_missing() -> void:
	var has := {"infantry": 12, "supplies": 100}
	var ask := func(action: Dictionary, uses := {}, ready := {}, now := 100.0) -> Dictionary: return limits.lacks(L, _bill(action), has, uses, ready, now)
	same(ask.call(_place(["rifles"])), {}, "enough")
	same(ask.call(_place(["rifles", "rifles"])), {"why": "costs", "resource": "infantry", "needs": 16, "has": 12}, "not for two")
	var smoke := {"a": "do", "steps": [{"smoke": [0, 0], "for": "0:25"}]}
	same(ask.call(smoke, {"smoke": 1}, {"smoke": 100.0}), {}, "the second one, just in time")
	same(ask.call(smoke, {"smoke": 2}).why, "used_up", "a third one")
	same(ask.call(smoke, {"smoke": 1}, {"smoke": 130.0}), {"why": "waits", "entry": "smoke", "seconds": 30.0}, "too soon")
	same(ask.call(_place(["tank:2"])).why, "one_by_one", "two at once of something with a wait")
	same(ask.call({"a": "kill", "who": []}), {"why": "not_here"}, "what isn't allowed isn't looked at any further")


func test_what_comes_back() -> void:
	var a := {"gods_eye": {"resources": {"men": {"each_minute": 5}, "shells": {}}}}
	var b := {"gods_eye": {"resources": {"men": {"each_minute": 2.5}, "smoke": {"each_minute": 1}}}}
	same(limits.each_minute({"gods_eye": "no", "seats": {"a": a, "b": b, "c": {"gods_eye": ["units"]}, "d": {}}}), {"men": 5.0, "smoke": 1.0}, "once for two roles, the larger one")
	same(limits.each_minute(b.merged({"seats": {"a": a}})), {"men": 5.0, "smoke": 1.0}, "also between scenario and role")
	same(limits.each_minute({}), {}, "without any")


func test_where_and_to_whom() -> void:
	same([limits.may_be_here(L, "squads", ["gate", "farm"]), limits.may_be_here(L, "squads", ["gate"]), limits.may_be_here(L, "smoke", [])], [true, false, true], "where")
	same([limits.led_by(L, "squads", ["farm"]), limits.led_by(L, "squads", ["farm", "wall"]), limits.led_by(L, "tanks", [])], ["ai", "first", "me"], "to whom")
	same(limits.step_for(L, "mines", [1, 2], "west"), {"lay_mines": [1, 2], "count": 12, "side": "west"}, "the maker's step")
	same(_bill({"a": "do", "steps": [{"lay_mines": [1, 2], "count": 12.0, "side": "west"}]}).price, {"supplies": 5}, "also after JSON")
	same(_bill({"a": "do", "steps": [{"lay_mines": [1, 2], "count": 12, "side": "east"}]}).why, "extras", "mines of the others")


## The actions it names are there, and each needs the part that is noted here.
func test_the_same_actions() -> void:
	var actions: GDScript = load("res://scenario_box/gods_eye/actions.gd")
	for word in limits.DO:
		for a in limits.DO[word].get("actions", []):
			same(actions.LIST.get(a, {}).get("may"), limits.DO[word].part, "%s in actions.gd" % a)
		if limits.DO[word].has("step"):
			same(actions.STEPS.get(word), limits.DO[word].part, "the step %s in actions.gd" % word)
	var words: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scenario_box/format/words.json")).gods_eye.limits
	same(words["do"].keys(), limits.DO.keys(), "the same words in the list")
	for word in limits.DO:
		for field in limits.DO[word].get("step", []):
			same(field in words["do"][word].may, true, "%s of %s in the list" % [field, word])
	for a in limits.MAY_CARRY:
		for key in limits.MAY_CARRY[a]:
			same(actions.LIST[a]["with"].has(key), true, "%s knows %s" % [a, key])
