extends RefCounted
## The part of the dry run for Gods Eye View with limits: what somebody above has left, what they can afford, and buttons that let them
## do it. What anything costs and why it can't be done comes from the run itself (story/from_above.gd), which asks gods_eye/limits.gd.

const HIGH := 250.0           # more than that is scrolled
const SPOT := "a spot on the map"
const EVERY := 200            # thousandths of a second between two looks while the time runs

var dry: Control              # dry_view.gd
var box: VBoxContainer

var _shown := []
var _looked := -1000
var _aims := Callable()       # what a click on the map is for
var _aim_for := ""


func _say(key: String, values := {}) -> String:
	return dry._say("above_" + key, values)


func let_go() -> void:
	_shown = []
	stop_aiming()
	dry.parts.clear(box)


# --- What is left ------------------------------------------------------------------------------

func fill() -> void:
	var run: RefCounted = dry.run
	if run == null or run.above == null or dry.is_working() or dry.window._is_pressing():
		return
	var roles: Array = run.roles_above(run.s)
	if roles.is_empty() and _shown.is_empty():
		return
	if dry.playing and Time.get_ticks_msec() - _looked < EVERY:
		return
	_looked = Time.get_ticks_msec()
	var now := [dry._ended, _aim_for]
	for role in roles:
		now.append([role, _in_whole(run.above.state(run, role))])
	if now == _shown:
		return
	_shown = now
	dry.parts.clear(box)
	if roles.is_empty():
		return
	var all: VBoxContainer = dry.look.column(4)
	for one in now.slice(2):
		_role(all, one[0], one[1])
	var over: ScrollContainer = dry.parts.scroll(dry.parts.padded(all, 16, 14, 12, 4))
	over.size_flags_vertical = Control.SIZE_FILL
	box.add_child(over)
	over.custom_minimum_size.y = minf(HIGH, all.get_combined_minimum_size().y + 18.0)


# Whole numbers and seconds: that is what a maker sees change.
static func _in_whole(state: Dictionary) -> Dictionary:
	for resource in state.resources:
		state.resources[resource].has = floori(state.resources[resource].has)
	for entry in state.can:
		var lacks: Dictionary = state.can[entry].lacks
		if lacks.has("in"):
			lacks["in"] = ceili(lacks["in"])
		lacks.erase("seconds")
		lacks.erase("has")
	return state


func _role(all: VBoxContainer, role: String, state: Dictionary) -> void:
	var l: Dictionary = dry.run.above.limits.of(dry.run.s, role)
	all.add_child(dry.look.heading(_say("title", {"who": _who(role)}), dry.look.SOFT))
	for resource in state.resources:
		var has: Dictionary = state.resources[resource]
		var row: HBoxContainer = dry.look.row(8)
		var text: Label = dry.look.label(_resource(l, resource), 14, dry.look.INK, 560)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.clip_text = true
		row.add_child(text)
		row.add_child(dry.look.label(_say("of", {"has": has.has, "most": roundi(has.most)}) if is_finite(has.most) else str(has.has), 14, dry.look.INK, 640))
		all.add_child(row)
	for entry in state.can:
		var e: Dictionary = l.can[entry]
		var row: HBoxContainer = dry.look.row(8)
		var b: Button = dry.parts.button(entry_name(l, entry), Callable(), "", dry.look.say("map.limits.do.%s.about" % e["do"]) + "\n" + _price_of(l, entry))
		b.name = "above_" + entry
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.disabled = dry._ended or not state.can[entry].lacks.is_empty()
		b.pressed.connect(func() -> void: press(role, entry, b.get_global_rect()))
		row.add_child(b)
		var about: Label = dry.look.label(_status(l, entry, state.can[entry]), 13, dry.look.SOFT if state.can[entry].lacks.is_empty() else dry.look.WARN)
		about.custom_minimum_size.x = 132
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(about)
		all.add_child(row)
	if _aims.is_valid() and _aim_for.get_slice(" ", 0) == role:
		all.add_child(dry._words(_say("click"), dry.look.ACCENT, 560))
		all.add_child(dry.parts.button(dry.look.say("map.pick.cancel"), stop_aiming))


# What stands beside a button: when it can be paid again, or how often it is still there.
func _status(l: Dictionary, entry: String, now: Dictionary) -> String:
	match now.lacks.get("why", ""):
		"used_up":
			return _say("gone")
		"waits":
			return _say("in", {"time": dry.look.clock(now.lacks["in"])})
		"costs":
			var needs := "%d %s" % [ceili(now.lacks.needs), _resource(l, now.lacks.resource)]
			return _say("needs_in", {"needs": needs, "time": dry.look.clock(now.lacks["in"])}) if now.lacks["in"] >= 0 else _say("needs", {"needs": needs})
	var said := []
	if not l.can[entry].get("costs", {}).is_empty():
		said.append("%s %s" % [_listed(l, l.can[entry].costs), dry.look.say("map.limits.for_each." + str(l.can[entry].get("for_each", "time")))])
	if now.left >= 0:
		said.append(_say("times", {"count": now.left}))
	return ", ".join(said)


func _who(role: String) -> String:
	return dry.mission.title("seats." + role) if role != "" else dry.look.say("map.limits.scenario")


func _resource(l: Dictionary, resource: String) -> String:
	var name_: Variant = l.get("resources", {}).get(resource, {}).get("name")
	return dry.look.plain(dry.mission.read(name_), 40) if name_ is String and name_ != "" else dry.mission.readable(resource)


func entry_name(l: Dictionary, entry: String) -> String:
	var e: Variant = l.get("can", {}).get(entry)
	if not e is Dictionary:
		return dry.mission.readable(entry)
	return dry.look.plain(dry.mission.read(e.name), 60) if e.get("name") is String and e.name != "" else dry.look.say("map.limits.do." + str(e["do"]))


func _price_of(l: Dictionary, entry: String) -> String:
	var e: Dictionary = l.can[entry]
	var costs: Dictionary = e.get("costs", {})
	if costs.is_empty():
		return _say("free")
	return _say("price", {"what": _listed(l, costs), "each": dry.look.say("map.limits.for_each." + str(e.get("for_each", "time")))})


func _listed(l: Dictionary, price: Dictionary) -> String:
	return ", ".join(price.keys().map(func(r: String) -> String: return "%d %s" % [ceili(price[r]), _resource(l, r)]))


# --- Letting them do it --------------------------------------------------------------------------

func press(role: String, entry: String, near: Rect2) -> void:
	if dry.run == null or dry._ended:
		return
	stop_aiming()
	var l: Dictionary = dry.run.above.limits.of(dry.run.s, role)
	var e: Dictionary = l.can[entry]
	var x := {"above": entry}
	if role != "":
		x["by"] = role
	match e["do"]:
		"bring":
			_choose_units(x, l, near)
		"say":
			_let(x)
		"order", "move", "heal", "refill", "remove":
			_choose_group(x, e, near)
		_:
			_choose_place(x, e, near)


func _choose_units(x: Dictionary, l: Dictionary, near: Rect2) -> void:
	var e: Dictionary = l.can[x.above]
	var own := str(dry.run.above._own_side(dry.run, x.get("by", "")))
	var sides: Array = dry.run.above.limits.sides_of(e, own)
	if sides.is_empty():
		sides = dry.run.s.sides.keys()
	var all := []
	for side in sides:
		for unit in e.units:
			var n: Dictionary = dry.run.above.count([unit], dry.run)
			var price: Dictionary = dry.run.above.limits.price(l, x.above, n.men, n.vehicles)
			all.append([[unit, side], dry.mission.unit_name(unit), _listed(l, price), dry.mission.title("sides." + side) if sides.size() > 1 else ""])
	var go_on := func(chosen: Array) -> void:
		x["units"] = [chosen[0]]
		if sides.size() > 1:
			x["side"] = chosen[1]
		x["as"] = _free_name(x.above)
		_choose_place(x, e, near)
	if all.size() == 1:
		go_on.call(all[0][0])
	else:
		dry._choose(near, all, go_on)


# A name for those who come, so that later lines of the plan can speak of them.
func _free_name(entry: String) -> String:
	var i := 1
	while dry.run.s.groups.has("%s_%d" % [entry.left(40), i]) or dry.mission.entry("groups.%s_%d" % [entry.left(40), i]) != null or line_of("%s_%d" % [entry.left(40), i]) != {}:
		i += 1
	return "%s_%d" % [entry.left(40), i]


func _choose_group(x: Dictionary, e: Dictionary, near: Rect2) -> void:
	# Only those with whom it can be done: the same answer that counts afterwards.
	var all: Array = dry._there().filter(func(one: Array) -> bool:
		var at: Array = dry.run._where(one[0])
		var why: String = dry.run.above.lacks(dry.run, x.merged({"group": one[0], "place": [at[0], at[1]]} if "place" in dry.run.ABOVE[e["do"]][0] else {"group": one[0]})).get("why", "")
		return not why in ["side", "not_yours", "not_here", "nobody"])
	dry._choose(near, all, func(n: String) -> void:
		x["group"] = n
		if e["do"] in ["order", "move"]:
			_choose_place(x, e, near)
		else:
			_let(x))


func _choose_place(x: Dictionary, e: Dictionary, near: Rect2) -> void:
	var all: Array = dry.mission.ids("areas").filter(func(id: String) -> bool: return x_may(e, dry.mission.name_of(id))).map(func(id: String) -> Array: return [dry.mission.name_of(id), dry.mission.title(id), ""])
	all.push_front([SPOT, _say("spot"), ""])
	dry._choose(near, all, func(place: String) -> void:
		if place != SPOT:
			_let(x.merged({"place": place}, true))
			return
		_aim_for = "%s %s" % [x.get("by", ""), x.above]
		_aims = func(at: Variant) -> void: _let(x.merged({"place": at}, true))
		fill())


# An order may lead anywhere, everything else only where the maker wants it.
static func x_may(e: Dictionary, place: String) -> bool:
	return e["do"] == "order" or not e.has("places") or place in e.places


func is_aiming() -> bool:
	return _aims.is_valid()


func stop_aiming() -> void:
	_aims = Callable()
	_aim_for = ""


## A click on the map while a spot is asked for: an area's name if it lies in one, or the point.
func aim(at: Variant) -> void:
	var done := _aims
	stop_aiming()
	done.call(at)


func _let(x: Dictionary) -> void:
	var why: Dictionary = dry.run.above.lacks(dry.run, x)
	if not why.is_empty():
		dry.window.toast(in_words(x, why))
		return
	dry.let(x)


# --- In words ------------------------------------------------------------------------------------

## The line of the plan that brings in this group, or {}.
func line_of(group: String) -> Dictionary:
	for x in dry.plan.get("then", []):
		if x.has("above") and x.get("as") == group:
			return x
	return {}


## What a group is called that somebody above has brought in: "Rifle squad 2".
func title_of(group: String) -> String:
	var units: Array = line_of(group).get("units", dry.run.s.groups.get(group, {}).get("units", []) if dry.run != null else [])
	return "%s %s" % [dry.mission.unit_name(units[0]), group.get_slice("_", group.get_slice_count("_") - 1)] if not units.is_empty() else dry.mission.readable(group)


func _limits_for(x: Dictionary) -> Dictionary:
	return dry.run.above.limits.of(dry.run.s, dry.run.role_above(dry.run.s, x))


func told(x: Dictionary) -> String:
	if dry.run == null or dry.run.above == null:
		return dry.mission.readable(x.above)
	var about := []
	if x.has("units"):
		about.append(", ".join(x.units.map(func(u: String) -> String: return dry.mission.unit_name(u))))
	if x.has("group"):
		about.append(dry._who(x.group))
	if x.has("place"):
		about.append(dry._where_to(x.place))
	return _say("told" if not about.is_empty() else "told_alone", {"who": _who(dry.run.role_above(dry.run.s, x)), "what": entry_name(_limits_for(x), x.above), "about": ", ".join(about)})


## Whether this only says once more what somebody above has just done.
func is_said_already(what: Dictionary, x: Dictionary) -> bool:
	var word: String = str(_limits_for(x).can[x.above]["do"])
	return what.has("does") and what.does.has({"bring": "send", "move": "put"}.get(word, word))


## The line under it, once it has happened.
func line(what: Dictionary, x: Dictionary) -> String:
	if what.above.why != "":
		return _say("refused", {"why": in_words(x, what.above)})
	return _say("left", {"what": _listed(_limits_for(x), what.left)}) if not what.left.is_empty() else ""


func in_words(x: Dictionary, lacks: Dictionary) -> String:
	var l := _limits_for(x)
	var e: Dictionary = l.can[x.above]
	match lacks.why:
		"not_done":
			return dry.window.named(lacks.text)
		"costs":
			return _say("why_costs", {"needs": ceili(lacks.needs), "what": _resource(l, lacks.resource), "has": floori(lacks.has)})
		"waits":
			return _say("why_waits", {"time": dry.look.clock(ceilf(lacks.seconds))})
		"not_there":
			return _say("why_not_there", {"places": ", ".join(e.places.map(func(n: String) -> String: return dry.mission.title("places." + n)))})
		"enemy":
			return _say("why_enemy", {"far": "%d m" % roundi(lacks.needs)})
		"nobody", "not_yours":
			return _say("why_" + lacks.why, {"who": dry._who(lacks.group)})
	return _say("why_" + str(lacks.why)) if dry.look.words.has("map.dry.above_why_" + str(lacks.why)) else _say("why_not_here")
