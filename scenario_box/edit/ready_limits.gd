extends RefCounted
## Ready-made limits for Gods Eye View, to begin with and then to change. It knows neither window nor game, and changes nothing.
## Their numbers are guesses, tried by nobody yet (December 2026).

const ALL := ["infantry", "supplies", "helps"]
const ON_FOOT := ["rifles", "mg", "at", "recon", "engineers", "mortar", "snipers", "medic"]
const LIGHT := ["truck", "apc", "ifv"]
const HEAVY := ["tank", "artillery", "air_defence"]
const CLOSE := 30                 # metres to the enemy, so that nobody is set down in their middle


## {"eye": what goes into `gods_eye`, "values": the numbers that belong to it}. `side`: whose units, "" for the side of whoever has it.
## `words`: how the resources are called. `taken`: names of values that something else has already.
static func made(which: String, side: String, words: Dictionary, taken: Dictionary) -> Dictionary:
	var out := {"eye": {"resources": {}, "can": {}}, "values": {}}
	match which:
		"infantry":
			var name := _resource(out, "infantry", {"name": words.infantry, "sign": "men"}, 60, 60, taken)
			out.eye.can = {"squads": {"do": "bring", "units": ON_FOOT.duplicate(), "costs": {name: 1}, "for_each": "man", "enemy_at_least": CLOSE}, "lead": {"do": "order"}}
		"supplies":
			var name := _resource(out, "supplies", {"name": words.supplies, "sign": "supplies", "each_minute": 15}, 40, 100, taken)
			for one in [["squads", ON_FOOT, 10], ["vehicles", LIGHT, 25], ["tanks", HEAVY, 40]]:
				out.eye.can[one[0]] = {"do": "bring", "units": one[1].duplicate(), "costs": {name: one[2]}, "enemy_at_least": CLOSE}
			out.eye.can["lead"] = {"do": "order"}
		"helps":
			out.eye.erase("resources")
			out.eye.can = {"fire": {"do": "fire", "most": 2, "rest": "2:00"}, "smoke": {"do": "smoke", "most": 3, "rest": "0:45"}, "heal": {"do": "heal", "most": 2, "rest": "1:30"}}
	for name in out.eye.can if side != "" else {}:
		out.eye.can[name].merge({"side": side} if out.eye.can[name]["do"] in ["bring", "order", "heal"] else {})
	return out


## A name for a value that isn't there yet.
static func free_name(wish: String, taken: Dictionary) -> String:
	var name := wish
	var i := 2
	while taken.has(name):
		name = "%s_%d" % [wish, i]
		i += 1
	return name


static func _resource(out: Dictionary, wish: String, about: Dictionary, start: int, most: int, taken: Dictionary) -> String:
	var name := free_name(wish, taken)
	out.eye.resources[name] = about
	out.values[name] = {"type": "number", "start": start, "least": 0, "most": most}
	return name
