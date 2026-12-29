extends RefCounted
## What a click means. The 3D view only says what the mouse did (`pointed`, `clicked`, `boxed`, `dragged`), and here it becomes
## a choice, an action or nothing. It knows neither the game nor a window, so it can be tried without both.

signal said(message: Dictionary)       # `act`, `chosen` and `hold`, for the mode and the view
signal changed                         # what is chosen or held is another one
signal picked(at: Array, who: Array)   # the click that somebody had asked for with `pick`
signal note(text: String)              # why a click did nothing

const REACH := 30.0                    # metres around a point that an attack or a search takes in
const HERE := "$here"                  # stands in a held action where the point belongs that is clicked

var kit: RefCounted
var picture := {}
var chosen := []
var held := {}                         # an action without its place, {} for an empty hand
var pointed := {}
var good := true                       # what is held can stand where the pointer is
var note_here := ""                    # what there is to say about that


func see(now: Dictionary) -> void:
	picture = now
	var there: Dictionary = now.get("groups", {})
	var left := chosen.filter(func(n: String) -> bool: return n.begins_with("#") or there.has(n))
	if left.size() != chosen.size():
		choose(left)
	# Those who were to get the held order may be gone as well.
	if held.has("who") and held.who.all(func(n: String) -> bool: return not n.begins_with("#") and not there.has(n)):
		take({})


func hear(message: Dictionary) -> void:
	match message.get("m", ""):
		"pointed":
			pointed = message
		"clicked":
			_clicked(message)
		"boxed":
			choose(names(message.get("who")), message.get("shift", false) or message.get("ctrl", false))
		"dragged":
			if message.get("done", true):
				_dragged(message)


## One name or a list of them, as a list.
static func names(who) -> Array:
	if who is Array:
		return who.filter(func(n) -> bool: return n is String and n != "")
	return [who] if who is String and who != "" else []


func choose(who: Array, more := false) -> void:
	var now := chosen.duplicate() if more else []
	for n in who:
		if not n in now:
			now.append(n)
	if now == chosen:
		return
	chosen = now
	said.emit({"m": "chosen", "who": chosen})
	changed.emit()


## Takes something into the hand: the next click says where. {} lets go of it.
func take(action: Dictionary) -> void:
	if action == held:
		return
	held = action
	good = true
	note_here = ""
	hold_again()
	changed.emit()


## Tells the view what is held, and whether it can stand where the pointer is.
func hold_again(why := "") -> void:
	var message := {"m": "hold", "action": held}
	if held.get("a") in ["order", "do"]:
		message["radius"] = REACH
	if not good:
		message["good"] = false
		message["why"] = why
	said.emit(message)


func turn(degrees: float) -> void:
	if held.get("a") == "place":
		var now := held.duplicate(true)
		now["facing"] = fposmod(float(held.get("facing", 0.0)) + degrees, 360.0)
		take(now)


## What a click at this point would do with what is in the hand, to ask beforehand what it costs. `at`: null for no point yet.
func would(at) -> Dictionary:
	if held.is_empty() or held.a == "pick":
		return {}
	var out: Dictionary = _with_point(held, at) if at is Array else held.duplicate(true)
	if at is Array and out.a != "do":
		out["at"] = at
	for key in ["title", "rides", "now"]:
		out.erase(key)
	return out


func act(action: Dictionary) -> void:
	said.emit({"m": "act", "action": action})


# --- Clicks ------------------------------------------------------------------------------------

func _clicked(m: Dictionary) -> void:
	var right: bool = m.get("button", "left") == "right"
	if not held.is_empty():
		if right:
			take({})
		else:
			_put_down(m)
	elif right:
		if not chosen.is_empty():
			_order_by_click(m)
		else:
			note.emit(kit.look.say("eye.need_chosen"))
	else:
		_choose_by_click(m)


func _choose_by_click(m: Dictionary) -> void:
	var who := names(m.get("man") if m.get("alt", false) and m.has("man") else m.get("who"))
	var more: bool = m.get("shift", false) or m.get("ctrl", false)
	if who.is_empty():
		if not more:
			choose([])
		return
	if m.get("double", false):
		choose(alike(who[0]), more)
	elif more and who.all(func(n: String) -> bool: return n in chosen):
		choose(chosen.filter(func(n: String) -> bool: return not n in who))
	else:
		choose(who, more)


## Everybody of the same kind and side.
func alike(name_: String) -> Array:
	var all: Dictionary = picture.get("groups", {})
	if not all.has(name_):
		return [name_]
	var one: Dictionary = all[name_]
	return all.keys().filter(func(n: String) -> bool:
		return all[n].get("side") == one.get("side") and kit.kind_of(all[n].get("units")) == kit.kind_of(one.get("units")))


## What the right button would do there, as an order without who. {} for nothing.
func order_at(m: Dictionary) -> Dictionary:
	var at = m.get("at")
	if not at is Array:
		return {}
	var all: Dictionary = picture.get("groups", {})
	var who := names(m.get("who"))
	if not who.is_empty() and all.has(who[0]) and not who[0] in chosen:
		var there: Dictionary = all[who[0]]
		var sides := chosen_sides()
		if sides.size() == 1 and there.get("side") == sides[0]:
			if int(there.get("vehicles", 0)) > 0 and _has_men():
				return {"do": "ride", "vehicle": who[0]}
		elif sides.size() == 1:
			return {"do": "attack", "near": who[0]}
	return {"do": "move", "at": at}


# Whom an order is about that is put down on a unit: an enemy to hunt, or a friend to stay with. "" if it's about the place.
func _on_unit(what: String, m: Dictionary, whose: Array) -> String:
	var on := names(m.get("who"))
	var all: Dictionary = picture.get("groups", {})
	if on.is_empty() or not all.has(on[0]) or on[0] in whose:
		return ""
	var friends: bool = whose.any(func(n) -> bool: return all.get(n, {}).get("side") == all[on[0]].get("side"))
	return on[0] if what == "hold" and friends or what in ["attack", "search"] and not friends else ""


func chosen_sides() -> Array:
	var out := []
	for n in chosen:
		var side = picture.get("groups", {}).get(n, {}).get("side")
		if side != null and not side in out:
			out.append(side)
	return out


func _has_men() -> bool:
	return chosen.any(func(n: String) -> bool:
		var g: Dictionary = picture.get("groups", {}).get(n, {})
		return int(g.get("men", 0)) > 0 and int(g.get("vehicles", 0)) == 0)


func _order_by_click(m: Dictionary) -> void:
	var order := order_at(m)
	if order.is_empty() or kit.why_not("control") != "" or not kit.may("order"):
		return
	_give(order, chosen, m.get("shift", false))


func _give(order: Dictionary, who: Array, queue: bool) -> void:
	act(_order(order, who, queue))


static func _order(order: Dictionary, who: Array, queue: bool) -> Dictionary:
	var action := {"a": "order", "who": who.duplicate()}.merged(order)
	if queue:
		action["queue"] = true
	return action


# The click for which something was held.
func _put_down(m: Dictionary) -> void:
	var at = m.get("at")
	var shift: bool = m.get("shift", false)
	if held.get("a") == "pick":
		if held.get("kind") == "unit" and names(m.get("who")).is_empty():
			note.emit(kit.look.say("eye.need_unit"))
			return
		var where: Array = at if at is Array else []
		take({})
		picked.emit(where, names(m.get("who")))
		return
	var action := {}
	if held.get("a") == "order" and held.get("do") == "ride":
		var who := names(m.get("who"))
		if who.is_empty() or int(picture.get("groups", {}).get(who[0], {}).get("vehicles", 0)) == 0:
			note.emit(kit.look.say("eye.need_vehicle"))
			return
		action = {"a": "board", "who": held.who.duplicate(), "vehicle": who[0]} if held.get("now", false) else _order({"do": "ride", "vehicle": who[0]}, held.who, shift)
	elif not at is Array:
		return                         # past the edge of the map
	elif held.get("a") == "order":
		var order := held.duplicate(true)
		for key in ["a", "who"]:
			order.erase(key)
		var on := _on_unit(order.do, m, held.who)
		if on != "":
			order["near"] = on             # goes along with them, wherever they go
		else:
			order["at"] = at
		if on == "" and order.do in ["attack", "search", "hold"]:
			order["radius"] = REACH
		action = _order(order, held.who, shift)
	elif held.get("a") == "do":
		action = _with_point(held, at)
		action.erase("title")          # only for the line below
	else:
		action = held.merged({"at": at}, true)
		if held.get("a") == "place" and m.has("facing"):
			action["facing"] = m.facing       # the mouse was pulled that way before it was let go
		if action.has("rides"):
			action = {"a": "arrive", "units": held.units, "side": held.side, "owner": held.owner, "at": at}
	# The hand is empty before anybody answers, because whoever is brought in is chosen then.
	if not shift:
		take({})
	act(action)


func _with_point(value, at: Array):
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _with_point(value[key], at)
		return out
	if value is Array:
		return value.map(func(v): return _with_point(v, at))
	return at.duplicate() if value is String and value == HERE else value


func _dragged(m: Dictionary) -> void:
	var who := names(m.get("who"))
	if who.is_empty() or kit.why_not("units") != "" or not kit.may("put"):
		return
	if m.get("at") is Array:
		act({"a": "put", "who": who, "at": m.at})
	elif m.has("facing"):
		act({"a": "turn", "who": who, "facing": m.facing})
