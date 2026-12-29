extends RefCounted
## What a mission lets whoever looks from above spend, for the screen: what is left, what each thing costs, how long to wait
## and why something can't be done, in words. docs/gods-eye.md, "Limits on the screen". Which entry an action falls under and
## what it costs comes from gods_eye/limits.gd, and the battle looks at everything again. Without limits everything here says yes.
##
## `picture.allowance`: {"limits": what `of` in limits.gd gives, "resources": {name: number}, "can": {entry: {"left": times
## that are left, or -1, "ready_at": battle time}}}. Missing or without `limits`: no limits.

const FREE := ["keep", "time"]         # they never cost anything
const HERE := "$here"                  # as in hand.gd
const NEAR := 30.0                     # radius of a place that names none, as in game/battle.gd
const LEAST := 4.0

var rules: GDScript                    # gods_eye/limits.gd
var look: RefCounted
var kind_name := Callable()            # of kit.gd
var count_unit := Callable()           # "rifles:8" -> [men, vehicles]
var picture := {}


func is_on() -> bool:
	return rules != null and not limits().is_empty()


func limits() -> Dictionary:
	var now = picture.get("allowance")
	return now.limits if now is Dictionary and now.get("limits") is Dictionary else {}


## Whether an action of this name exists here at all, whatever it costs. What doesn't isn't shown.
func may(action: String) -> bool:
	return not is_on() or action in FREE or _can().values().any(func(e: Dictionary) -> bool: return action in rules.DO.get(str(e.get("do")), {}).get("actions", []))


# --- What there is ---

## [{"name", "title", "sign", "have", "most", "back"}]
func resources() -> Array:
	var out := []
	for n in limits().get("resources", {}):
		var one: Dictionary = limits().resources[n]
		out.append({"name": n, "title": title_of_resource(n), "sign": str(one.get("sign", "supplies")), "have": have(n), "back": float(one.get("each_minute", 0.0))})
	return out


func title_of_resource(n: String) -> String:
	return look.plain(limits().get("resources", {}).get(n, {}).get("name", n.capitalize()), 30)


func have(resource: String) -> int:
	return maxi(0, floori(float(_now("resources").get(resource, 0.0)) + 0.001))


## The entries for something on the battlefield, such as smoke, in the maker's order.
func effects() -> Array:
	return _can().keys().filter(func(n: String) -> bool: return rules.DO.get(str(_can()[n].get("do")), {}).has("step"))


func title_of(entry: String) -> String:
	var e: Dictionary = _can().get(entry, {})
	return look.plain(e.name, 40) if e.has("name") else look.say("eye.limit.do." + str(e.get("do")))


## An effect for the hand: the point comes in where it is clicked.
func to_hold(entry: String) -> Dictionary:
	var step: Dictionary = rules.step_for(limits(), entry, [0.0, 0.0], _own_side())
	step[str(_can()[entry].do)] = HERE
	return {"a": "do", "steps": [step], "title": title_of(entry)}


## The sides for which somebody can be brought in, of these.
func sides(all: Array) -> Array:
	return all.filter(func(s: String) -> bool: return _can().values().any(func(e: Dictionary) -> bool:
		return e.get("do") == "bring" and (rules.sides_of(e, _own_side()).is_empty() or s in rules.sides_of(e, _own_side()))))


func may_bring(units: Array, side: String) -> bool:
	return units.all(func(u) -> bool: return rules.entry_for_unit(limits(), str(u), side, _own_side()) != "")


## A mission that gives one tank never gives three at once.
func is_too_many(units: Array, side: String) -> bool:
	var bill: Dictionary = rules.bill(limits(), {"a": "place", "units": units, "side": side}, _own_side(), _count, _about)
	return bill.times.keys().any(func(e: String) -> bool: return bill.times[e] > float(_can()[e].get("most", INF)) or bill.times[e] > 1 and _can()[e].has("rest"))


# --- What something comes to ---

## {"why": "" or why not, in words, "short": the same for a button, "price": {resource: number}, "left": times or -1,
## "gone": true if waiting doesn't help, "where": why it can't be at the point in it}.
func check(action: Dictionary) -> Dictionary:
	var out := {"why": "", "short": "", "price": {}, "left": -1, "gone": false, "where": ""}
	if not is_on() or action.get("a") in FREE:
		return out
	var bill: Dictionary = rules.bill(limits(), action, _own_side(), _count, _about)
	out.price = bill.price
	var uses := {}
	var ready := {}
	for entry in _can():
		var now: Dictionary = _now("can").get(entry, {}) if _now("can").get(entry) is Dictionary else {}
		var most := int(_can()[entry].get("most", -1))
		if most >= 0:
			var left := clampi(int(now.get("left", most)), 0, most)
			uses[entry] = most - left
			if bill.times.has(entry):
				out.left = left if out.left < 0 else mini(out.left, left)
		ready[entry] = float(now.get("ready_at", 0.0))
	var has := {}
	for n in limits().get("resources", {}):
		has[n] = have(n)
	var lacks: Dictionary = rules.lacks(limits(), bill, has, uses, ready, float(picture.get("time", 0.0)))
	out.where = _not_there(bill)
	if lacks.is_empty():
		return out
	match lacks.why:
		"used_up":
			out.gone = true
			out.short = look.say("eye.limit.uses", {"n": int(lacks.has)})
			out.why = look.say("eye.limit.no.uses" if lacks.has == 0 else "eye.limit.no.uses.few", {"n": int(lacks.has)})
		"waits":
			out.short = look.say("eye.limit.wait", {"time": look.clock(ceilf(lacks.seconds))})
			out.why = look.say("eye.limit.no.wait", {"time": look.clock(ceilf(lacks.seconds))})
		"one_by_one":
			out.why = look.say("eye.limit.no.one")
		"costs":
			_say_short(out, lacks, action)
		_:
			out.gone = true
			out.why = look.say("eye.limit.no.never")
	return out


func _say_short(out: Dictionary, lacks: Dictionary, action: Dictionary) -> void:
	var what := title_of_resource(lacks.resource)
	var each: float = float(limits().resources[lacks.resource].get("each_minute", 0.0))
	out.gone = each <= 0.0
	if action.get("units", action.get("who", [])).size() > 1:
		out.why = look.say("eye.limit.no.many", {"price": in_words(out.price), "n": "%d %s" % [lacks.has, what]})
	elif each > 0.0:
		var needs: int = lacks.needs - lacks.has
		out.why = look.say("eye.limit.no.short", {"n": needs, "what": what, "time": look.clock(ceilf(needs / each * 60.0))})
	else:
		var other := _smaller(action)
		out.why = look.say("eye.limit.no.short.gone" if other == "" else "eye.limit.no.smaller", {"what": what, "n": lacks.has, "price": in_words(out.price), "unit": other})


# The dearest unit that can still be paid in place of this one, or "".
func _smaller(action: Dictionary) -> String:
	if not action.get("a") in rules.DO.bring.actions:
		return ""
	var best := ""
	var most := -1
	for unit in _units(str(action.side)):
		var bill: Dictionary = rules.bill(limits(), {"a": "place", "units": [unit], "side": action.side}, _own_side(), _count, _about)
		var sum := 0
		var paid: bool = bill.why == "" and bill.price.keys().all(func(r: String) -> bool: return bill.price[r] <= have(r))
		for r in bill.price:
			sum += bill.price[r]
		if paid and sum > most:
			most = sum
			best = unit
	return kind_name.call(best) if best != "" else ""


func _units(side: String) -> Array:
	var out := []
	for e in _can().values():
		for u in e.units if e.get("do") == "bring" and e.get("units") is Array else []:
			if not u in out and may_bring([u], side):
				out.append(u)
	return out


# Why it can't be there, or "". Places that this window doesn't know are left to the battle.
func _not_there(bill: Dictionary) -> String:
	for line in bill.lines:
		if not line.at is Array or line.at.size() < 2 or not _can()[line.entry].has("places"):
			continue
		var places := places_of(line.entry)
		if places.size() == _can()[line.entry].places.size() and not places.any(func(p: Dictionary) -> bool: return Vector2(p.at[0], p.at[1]).distance_to(Vector2(line.at[0], line.at[-1])) <= p.radius):
			return look.say("eye.limit.no.place", {"places": ", ".join(PackedStringArray(places.map(func(p: Dictionary) -> String: return p.says)))})
	return ""


## [{"at", "radius", "says"}]: where this may be used, as far as this window knows the places.
func places_of(entry: String) -> Array:
	var out := []
	for n in _can().get(entry, {}).get("places", []):
		var p = picture.get("places", {}).get(n)
		if p is Dictionary and p.get("at") is Array and p.at.size() >= 2:
			out.append({"at": [p.at[0], p.at[-1]], "radius": maxf(LEAST, float(p.get("radius", NEAR))), "says": look.plain(p.get("name", str(n).capitalize()), 40)})
	return out


## The places for what is in the hand, each once.
func places_for(action: Dictionary) -> Array:
	var out := []
	if is_on() and not action.is_empty():
		for line in rules.bill(limits(), action, _own_side(), _count, _about).lines:
			for p in places_of(line.entry):
				if not p in out:
					out.append(p)
	return out


## Nothing more can be brought in, and waiting doesn't help: what can still be done, or null.
func nothing_left(all_sides: Array) -> Variant:
	if not may("place"):
		return null
	for side in sides(all_sides):
		for unit in _units(side):
			if not check({"a": "place", "units": [unit], "side": side}).gone:
				return null
	return _can().keys().filter(func(n: String) -> bool: return _can()[n].get("do") != "bring" and not _is_gone(n)).map(title_of)


func _is_gone(entry: String) -> bool:
	var e: Dictionary = _can()[entry]
	var left = _now("can").get(entry, {}).get("left", -1)
	return e.has("most") and int(left) == 0 or e.get("costs", {}).keys().any(func(r: String) -> bool:
		return float(limits().resources.get(r, {}).get("each_minute", 0.0)) <= 0.0 and have(r) < int(e.costs[r]))


# --- How it is said ---

## "8 Infantry, 2 Shells", or "".
func in_words(price: Dictionary) -> String:
	return ", ".join(PackedStringArray(price.keys().map(func(r: String) -> String: return "%d %s" % [price[r], title_of_resource(r)])))


## What stands behind the words of a button: "2 left", "0:42", "10 Supplies", or "".
func tag(action: Dictionary) -> String:
	return tag_of(check(action))


func tag_of(now: Dictionary) -> String:
	if now.short != "":
		return now.short
	var out := PackedStringArray()
	if not now.price.is_empty():
		out.append(in_words(now.price))
	if now.left >= 0:
		out.append(look.say("eye.limit.uses", {"n": now.left}))
	return ", ".join(out)


## One sentence about the price for a tip or the line at the foot, or "".
func costs(now: Dictionary) -> String:
	return look.say("eye.limit.costs", {"price": in_words(now.price)}) if not now.price.is_empty() else ""


## The price with the signs of what it is paid in. `poor`: it can't be paid.
func price_box(price: Dictionary, poor: bool) -> Control:
	var row: HBoxContainer = look.row(5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for r in price:
		var number: Label = look.label(str(price[r]), 14, look.WARN if poor and have(r) < price[r] else look.FAINT if poor else look.GOLD, 640)
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(number)
		row.add_child(sign_box(str(limits().resources.get(r, {}).get("sign", "supplies")), look.FAINT if poor else look.GOLD, 14))
	return row


func sign_box(what: String, colour: Color, high: float) -> Control:
	var made := Sign.new()
	made.what = what
	made.colour = colour
	made.custom_minimum_size = Vector2(look.px(high), look.px(high))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class Sign extends Control:
	var what := ""
	var colour := Color.WHITE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var p := func(x: float, y: float) -> Vector2: return Vector2(x, y) * s
		match what:
			"men":
				draw_circle(p.call(0.5, 0.25), s * 0.19, colour, true, -1.0, true)
				draw_colored_polygon(PackedVector2Array([p.call(0.16, 0.95), p.call(0.22, 0.6), p.call(0.38, 0.5), p.call(0.62, 0.5), p.call(0.78, 0.6), p.call(0.84, 0.95)]), colour)
			"shells":
				draw_colored_polygon(PackedVector2Array([p.call(0.32, 0.95), p.call(0.32, 0.42), p.call(0.5, 0.05), p.call(0.68, 0.42), p.call(0.68, 0.95)]), colour)
			"star":
				var points := PackedVector2Array()
				for i in 10:
					points.append(p.call(0.5, 0.52) + Vector2.UP.rotated(TAU * i / 10.0) * s * (0.5 if i % 2 == 0 else 0.21))
				draw_colored_polygon(points, colour)
			_:
				draw_rect(Rect2(p.call(0.1, 0.22), Vector2(0.8, 0.66) * s), colour, false, 1.6)
				draw_line(p.call(0.1, 0.46), p.call(0.9, 0.46), colour, 1.6)
				draw_line(p.call(0.5, 0.22), p.call(0.5, 0.46), colour, 1.6)


# --- What limits.gd asks ---

func _can() -> Dictionary:
	return limits().get("can", {})


func _now(part: String) -> Dictionary:
	var now = picture.get("allowance", {}).get(part)
	return now if now is Dictionary else {}


# The side of the role, "" without one. Not kit.own_side(), which always finds some side.
func _own_side() -> String:
	return str(picture.get("own_side", ""))


func _count(units) -> Dictionary:
	var out := {"men": 0, "vehicles": 0}
	for u in units:
		var one: Array = count_unit.call(str(u))
		out.men += one[0]
		out.vehicles += one[1]
	return out


func _about(who) -> Dictionary:
	var out := {"men": 0, "vehicles": 0, "sides": []}
	for n in who if who is Array else [who]:
		var g: Dictionary = picture.get("groups", {}).get(n, {})
		out.men += int(g.get("men", 1 if str(n).begins_with("#") else 0))
		out.vehicles += int(g.get("vehicles", 0))
		if g.has("side") and not g.side in out.sides:
			out.sides.append(g.side)
	return out
