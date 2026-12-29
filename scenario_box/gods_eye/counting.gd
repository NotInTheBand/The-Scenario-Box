extends RefCounted
## What is left of the limits of Gods Eye View in this battle (docs/format.md, "Limits"). limits.gd says what an action costs. Here
## is what only the battle knows: how often something was used, what has to wait, where it is, how near the enemy stands, who led whom
## before, and paying. battle_desk.gd asks `look` right before it does something and says `did` right after it.
## It all belongs to a role, not to a person: whoever has the role next finds what is left. "" is for everybody who has the mode from
## the scenario, all together. A resource is a value of the mission, so only the story engine changes it.

const NO := {
	"not_here": "This mission doesn't have that in Gods Eye View.", "units": "These units can't be brought in here.", "side": "That isn't for this side.",
	"extras": "In this mission that can't be chosen.", "one_by_one": "One at a time: there is a wait after each.",
}
const BRINGS := ["place", "arrive"]
const ORDERS := ["order", "clear_queue", "unqueue"]
const FINAL := ["do", "say", "heal", "refill", "remove"]      # nothing takes them back, so nothing may go wrong after them
const BACK_FOR := 10.0          # seconds of battle in which they can be taken back: enough for a wrong click, too short to hold a place with them

var _mode
var _limits: GDScript
var _uses := {}                 # role -> {entry: how often}
var _ready_at := {}             # role -> {entry: battle time}
var _part := {}                 # resource -> what has come back of the next one
var _ours := {}                 # group -> the role that may give it orders, because it brought it in or led it before
var _numbers = null             # "#412" -> its group, asked once for each action
var _paid := {}                 # step of history.gd -> {"price", "groups", "marks", "until"}: what was brought in with it


func setup(mode) -> void:
	_mode = mode
	_limits = mode.load_part.call("gods_eye/limits.gd")


func begin() -> void:
	_uses = {}
	_ready_at = {}
	_part = {}
	_ours = {}
	_paid = {}


## The limits for this person or helper, or {}: then nothing here counts.
func of(who) -> Dictionary:
	return _limits.of(_mode.battle.scenario(), _seat_of(who)) if _limits != null else {}


## What comes back each minute, by battle time. A resource comes back once, however many roles name it.
func tick(seconds: float) -> void:
	if _limits == null:
		return
	var s: Dictionary = _mode.battle.scenario()
	var back: Dictionary = _limits.each_minute(s)
	for resource in back:
		_part[resource] = _part.get(resource, 0.0) + back[resource] * seconds / 60.0
		if _has(resource) >= float(s.get("values", {}).get(resource, {}).get("most", INF)):
			_part[resource] = 0.0                  # nothing is saved up while it is full
		elif _part[resource] >= 1.0:
			var whole := floori(_part[resource])
			_part[resource] -= whole
			_add({resource: whole})


# --- Before and after --------------------------------------------------------------------------

## Whether this can be done now: {"why": ""} with the action as the maker wants it, and what to hand to `did`. Changes nothing.
func look(who, action: Dictionary) -> Dictionary:
	if action.a in ["time", "keep"]:              # they change nothing in the battle
		return {"why": "", "action": action, "free": true}
	_numbers = null
	var l := of(who)
	var role: String = _limits.pool(_mode.battle.scenario(), _seat_of(who))
	var side := _side_of(who)
	var all: Array = action.actions if action.a == "many" else [action]
	var about := _about.bind(all.any(func(x): return x.a == "refill"))
	var bill: Dictionary = _limits.bill(l, action, side, _mode.units.count, about)
	var has := {}
	for resource in bill.price:
		has[resource] = _has(resource)
	var lacks: Dictionary = _limits.lacks(l, bill, has, _uses.get(role, {}), _ready_at.get(role, {}), _mode.battle.time())
	if not lacks.is_empty():
		return {"why": _in_words(l, lacks)}
	if all.size() > 1 and all.any(func(x): return x.a in FINAL):
		return {"why": "Do that by itself, one after the other."}
	var out := []
	var led := []                # to whom those belong who are brought in
	for one in all:
		if one.a in ORDERS and not one.who.all(_may_order.bind(who, role, side)):
			return {"why": "You can only give orders to those you lead."}
		for line in _limits.bill(l, one, side, _mode.units.count, about).lines:
			for spot in _spots(one):
				var inside := _places_at(spot)
				if not _limits.may_be_here(l, line.entry, inside):
					return {"why": "Not here. It works only in: %s." % ", ".join(l.can[line.entry].places.map(_place_name))}
				var least := float(l.can[line.entry].get("enemy_at_least", 0))
				if least > 0.0 and _enemy_within(least, spot, _whose(one, side)):
					return {"why": "Too close to the enemy. It has to be %d m away." % roundi(least)}
				if one.a in BRINGS:
					var to: String = _limits.led_by(l, line.entry, inside)
					if not led.is_empty() and led[0] != to:
						return {"why": "These belong to different people. Bring them in one after the other."}
					led = [to]
		out.append(one if not one.a in BRINGS else _brought_for(led[0], one, who))
	return {"why": "", "action": action.merged({"actions": out}, true) if action.a == "many" else out[0], "role": role, "bill": bill, "limits": l,
		"mine": led in [[], ["me"]], "free": false}


## It is done, so it is paid. Says whether it can be taken back.
func did(looked: Dictionary, done: Dictionary) -> void:
	if looked.free:
		return
	_numbers = null
	var role: String = looked.role
	var now: float = _mode.battle.time()
	for entry in looked.bill.times:
		var uses: Dictionary = _uses.get_or_add(role, {})
		uses[entry] = uses.get(entry, 0) + looked.bill.times[entry]
		var rest := seconds_in(looked.limits.can[entry].get("rest", 0))
		if rest > 0.0:
			_ready_at.get_or_add(role, {})[entry] = now + rest
	var price: Dictionary = looked.bill.price
	if done.has("came"):              # not everybody who was missing found room
		price = _limits.price(looked.limits, looked.bill.lines[0].entry, done.came.men, done.came.vehicles)
	_add(_less(price))
	var all: Array = looked.action.actions if looked.action.a == "many" else [looked.action]
	var brings := all.any(func(x): return x.a in BRINGS)
	for x in all:
		if x.a in ORDERS:
			for n in x.who:
				_ours[_group_of(n)] = role
	if looked.mine:
		for n in done.get("made", []):
			_ours[n] = role
	# Setting down, healing and taking away again would be a second one for nothing.
	if not all.all(func(x): return x.a in BRINGS + ORDERS + ["turn"]):
		done["undo"] = null
	elif brings:
		var hulls := _has_vehicles(all)          # and not the trucks that only bring somebody
		done["paid"] = {"price": looked.bill.price, "marks": _mode.units.marks(done.get("made", []), hulls), "hulls": hulls, "until": now + BACK_FOR}


## The number that the step got. Only these come back with what they cost.
func is_step(n: int, paid: Dictionary) -> void:
	_paid[n] = paid.merged({"groups": paid.marks.keys()})


func is_paid(step: int) -> bool:
	return _paid.has(step)


## Why those who were brought in stay, or "". Otherwise taking them back would be a way out of a fight.
func stays(step: int) -> String:
	var one: Dictionary = _paid[step]
	if _mode.battle.time() > one.until:
		return "It's too late to take that back."
	return "" if _mode.units.marks(one.groups, one.hulls) == one.marks else "They have been in the fight, so they can't be taken back."


## All of them are gone again. What they cost comes back, but not the use of it, and no wait gets shorter.
func gave_back(step: int) -> void:
	_add(_paid[step].price)
	_paid.erase(step)


## For whoever has it open: {"resources": {name: number}, "can": {entry: {"left": -1 for as often as they like, "ready_at"}}}, or {}.
func mine(who) -> Dictionary:
	var l := of(who)
	if l.is_empty():
		return {}
	var role: String = _limits.pool(_mode.battle.scenario(), _seat_of(who))
	var out := {"resources": {}, "can": {}}
	for resource in l.get("resources", {}):
		out.resources[resource] = _has(resource)
	for entry in l.get("can", {}):
		var e: Dictionary = l.can[entry]
		out.can[entry] = {"left": maxi(0, int(e.most) - int(_uses.get(role, {}).get(entry, 0))) if e.has("most") else -1, "ready_at": float(_ready_at.get(role, {}).get(entry, 0.0))}
	return out


# --- In a save ----------------------------------------------------------------------------------

func save() -> Dictionary:
	return {"uses": _uses, "ready_at": _ready_at, "ours": _ours}.duplicate(true)


## From a file, which can hold anything. The resources come back with the values of the mission.
func load_state(saved: Dictionary) -> void:
	begin()
	var s: Dictionary = _mode.battle.scenario()
	for part in [[_uses, "uses"], [_ready_at, "ready_at"]]:
		var had = saved.get(part[1])
		for role in had if had is Dictionary else {}:
			var own = s.get("gods_eye") if role == "" else s.get("seats", {}).get(role, {}).get("gods_eye")
			for entry in had[role] if own is Dictionary and had[role] is Dictionary else {}:
				var x = had[role][entry]
				if own.get("can", {}).has(entry) and (x is int or x is float) and is_finite(x) and x >= 0:
					part[0].get_or_add(role, {})[entry] = int(minf(x, 1e6)) if part[1] == "uses" else minf(x, _mode.battle.time() + seconds_in(own.can[entry].get("rest", 0)))
	var ours = saved.get("ours")
	for n in ours if ours is Dictionary else {}:
		if s.get("groups", {}).has(n) and ours[n] is String:
			_ours[n] = ours[n]


# --- What only the battle knows -----------------------------------------------------------------

# In whose place somebody does something. Mostly their own, but a host who stands in for somebody has what is left to that role.
func _seat_of(who) -> String:
	var seat := str(_mode.desk.rights_of(who).get("seat", ""))
	return seat if seat != "" else _mode.desk.seat_of(who)


# The side for which somebody does something. Alone there may be no roles.
func _side_of(who) -> String:
	var seat := _seat_of(who)
	return _mode.own_side.call() if (who is String or who == 0) and seat == "" else str(_mode.battle.scenario().get("seats", {}).get(seat, {}).get("side", ""))


func _has(resource: String) -> float:
	var engine = _mode.engine()
	var v = engine.value(resource) if engine != null else null
	return float(v) if v is int or v is float else 0.0


func _add(by: Dictionary) -> void:
	var steps := by.keys().filter(func(r): return by[r] != 0).map(func(r): return {"add": r, "by": by[r]})
	if not steps.is_empty():
		_mode.engine().live_do(steps)


static func _less(price: Dictionary) -> Dictionary:
	var out := {}
	for r in price:
		out[r] = -price[r]
	return out


# `with_lost`: also how many are missing in their groups, which takes a while to work out.
func _about(who: Array, with_lost := false) -> Dictionary:
	var out := {"men": 0, "vehicles": 0, "sides": []}
	if with_lost:
		out["lost"] = _mode.units.lost(who)
	for u in _mode.units.things(who):
		out["men" if _mode.battle.field.is_man(u) else "vehicles"] += 1
	for n in who:
		var side := str(_mode.battle.scenario().get("groups", {}).get(_group_of(n), {}).get("side", ""))
		if not side in out.sides:
			out.sides.append(side)
	return out


# "#412" is one man of a group.
func _group_of(n: String) -> String:
	if not n.begins_with("#"):
		return n
	if _numbers == null:
		_numbers = _mode.units.numbers_now()
	return str(_numbers.get(_mode.units.hand.newest(n), ""))


# Those who were brought in for this role, whom it told something before, and whom the player leads anyway. Never others' men.
func _may_order(n: String, who, role: String, side: String) -> bool:
	n = _group_of(n)
	if _ours.get(n) == role:
		return true
	var g: Dictionary = _mode.battle.scenario().get("groups", {}).get(n, {})
	var seat: String = _mode.battle.seat_of(n)
	return side != "" and g.get("side") == side and _mode.battle.about(n).get("owner") == "player" and seat in ["", _seat_of(who)]


# Where something is brought, set down or thrown. Everything else may be done anywhere.
static func _spots(one: Dictionary) -> Array:
	if one.a == "do":
		for v in one.steps[0].values():
			if v is Array and v.size() == 2:
				return [Vector2(v[0], v[1])]
	return [Vector2(one.at[0], one.at[1])] if one.a in BRINGS + ["put"] else []


func _places_at(spot: Vector2) -> Array:
	return _mode.battle.scenario().get("places", {}).keys().filter(func(n): return _mode.battle.is_at(n, spot))


func _place_name(n: String) -> String:
	var says: String = _mode.battle.words(_mode.battle.scenario().get("places", {}).get(n, {}).get("name", ""))
	return says if says != "" else n.replace("_", " ")


# The side whose enemies count: of those who come, or else the own one.
func _whose(one: Dictionary, side: String) -> String:
	return str(one.side) if one.a in BRINGS else side if side != "" or not one.has("who") else str(_about(one.who).sides[0])


func _enemy_within(metres: float, spot: Vector2, side: String) -> bool:
	return side != "" and _mode.units.enemy_within(side, Vector3(spot.x, 0.0, spot.y), metres)


# As the maker wants it, whatever the window sent along: whose they are.
func _brought_for(to: String, one: Dictionary, who) -> Dictionary:
	var out := one.duplicate()
	var seats: Dictionary = _mode.battle.scenario().get("seats", {})
	var seat: String = _seat_of(who) if to == "me" else to
	var stands_in: bool = to == "me" and seat != _mode.desk.seat_of(who)      # nobody has that role, so others would get them
	out.erase("owner")
	if to == "ai":
		out["owner"] = "ai"
	elif not stands_in and seats.get(seat, {}).get("side", "") == one.side or to == "me" and seat == "" and _side_of(who) == one.side:
		out["owner"] = "player"
		if seat != "":
			out["seat"] = seat
	else:
		out["owner"] = "story"          # of somebody who leads no soldiers, only from above
	if out.a == "place":
		# Of one role: null, as if a maker had left it out. So whoever has that role leads them, and nobody else on their side.
		out["players"] = null if out.owner == "player" and seat != "" else out.owner == "player"
	return out


func _has_vehicles(all: Array) -> bool:
	return all.any(func(x): return x.a in BRINGS and _mode.units.count(x.units).get("vehicles", 0) > 0)


# --- Words --------------------------------------------------------------------------------------

func _in_words(l: Dictionary, lacks: Dictionary) -> String:
	match lacks.why:
		"used_up":
			return "You have used this as often as you can." if lacks.has <= 0 else "That is too many: %d more can be used." % lacks.has
		"waits":
			var left := ceili(lacks.seconds)
			return "Not yet: %d:%02d to wait." % [left / 60, left % 60]
		"costs":
			var name_: String = _mode.battle.words(l.get("resources", {}).get(lacks.resource, {}).get("name", lacks.resource))
			return "Not enough. %s: it costs %d, and %d are left." % [name_, ceili(lacks.needs), floori(lacks.has)]
	return NO.get(lacks.why, NO.not_here)


## "1:30", or a number of seconds.
static func seconds_in(v) -> float:
	if v is String and ":" in v:
		return maxf(0.0, v.get_slice(":", 0).to_float() * 60.0 + v.get_slice(":", 1).to_float())
	return maxf(0.0, float(v)) if v is int or v is float or v is String and v.is_valid_float() else 0.0
