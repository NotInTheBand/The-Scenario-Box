extends RefCounted
## Whether a player has given units an order, and who may give one at all. The game keeps a note on every man and vehicle
## when a player tells it something, on the host's computer also for those who joined. So nothing has to be asked for:
## this only reads these notes, and puts back what somebody told units that aren't theirs.
## It knows units, but no groups and no story. What it needs from the game is in NEEDS.

const NEEDS := {
	"ui/command.gd": ["stamp_his"],
	"ai/squad.gd": ["struck_at", "field_order", "sent_alone", "alive"],
	"ai/soldier_brain.gd": ["attack_man", "attack_hull", "clear_order", "squad"],
	"ai/direct_control.gd": ["set_on"],
	"vehicles/vehicle.gd": ["attack_man", "attack_hull", "cancel_orders"],
	"core/squad_book.gd": ["form", "detach_hull"],
	"core/net_game.gd": ["id_of"],
}
const NOTE := &"his_ms"          # when a player last told this man or vehicle something, on the computer's own clock
const DONE_WITHIN := 12.0        # metres: a squad this close to where it was sent is there
const MOST_IN_LIST := 2000       # numbers of units that somebody else may tell us to leave alone

var works := true
var field

var _off := {}                   # number of a unit -> true: not to be chosen on this computer. Only for somebody who joined


func setup(field_: RefCounted) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## What players have told these units so far. Hand it to `told_since` later.
func note(units: Array) -> Dictionary:
	var out := {"ms": 0, "aims": {}}
	for u in units:
		var x = _mind(u)
		if x == null:
			continue
		out.ms = maxi(out.ms, int(x.get_meta(NOTE, 0)))
		for part in ["attack_man", "attack_hull"]:
			_aim(out.aims, x, part)
	for sq in field.squads_of(units):
		_aim(out.aims, sq, "field_order")
		if sq.struck_at != Vector3.INF:
			out.aims[[sq.get_instance_id(), "struck_at"]] = sq.struck_at
	return out


# An attack or a plan leaves no time, only what it is about.
static func _aim(into: Dictionary, x: Object, part: String) -> void:
	var what = x.get(part)
	if what is Object and is_instance_valid(what):
		into[[x.get_instance_id(), part]] = what.get_instance_id()


## Whether a player has given one of them an order between two of these notes.
static func told_since(before: Dictionary, now: Dictionary) -> bool:
	if now.ms > before.ms:
		return true
	for key in now.aims:
		if before.aims.get(key) != now.aims[key]:
			return true
	return false


# The game keeps such things with a man's mind, and with a vehicle itself.
func _mind(u):
	if not is_instance_valid(u) or u.is_queued_for_deletion():
		return null
	if not field.is_man(u):
		return u
	return u.brain if is_instance_valid(u.brain) else null


## What a squad or vehicle was last told, as an order of the story. Empty if they stand where they were sent.
func last_word(units: Array) -> Dictionary:
	for sq in field.squads_of(field.able(units)):
		var storm: bool = sq.cmd == field.value("ai/squad.gd", "Cmd", "ASSAULT")
		if storm or sq.cmd == field.value("ai/squad.gd", "Cmd", "MOVE"):
			if field.flat(sq.centre()).distance_to(field.flat(sq.cmd_at)) > DONE_WITHIN:
				return {"do": "attack" if storm else "move", "place": [snappedf(sq.cmd_at.x, 0.1), snappedf(sq.cmd_at.z, 0.1)]}
	return {}


## Takes away what a player told these men and vehicles one by one. What the group is to do is given again by whoever asks.
func let_go(units: Array, team: int) -> void:
	apart(units, team)
	var by_hand = field.script("ai/direct_control.gd")
	for u in field.able(units):
		if field.is_man(u):
			if is_instance_valid(u.brain):
				by_hand.set_on(u.brain, false)
				u.brain.clear_order(true)
		else:
			u.cancel_orders()
	for sq in field.squads_of(field.able(units)):
		sq.sent_alone.clear()
		sq.struck_at = Vector3.INF


## A player can make one squad out of men from several groups. An order for one group would then move the others as well,
## so its men get squads of their own.
func apart(units: Array, team: int) -> void:
	var mixed := {}
	var ours := {}
	for u in units:
		if is_instance_valid(u):
			ours[u] = true
	for sq in field.squads_of(field.able(units)):
		var here: Array = sq.alive()
		var mine := here.filter(func(b): return ours.has(b.body))
		if mine.size() < here.size():
			mixed[sq] = mine
	for sq in mixed:
		field.script("core/squad_book.gd").form(field.game(), team, mixed[sq], [])


# --- With others -------------------------------------------------------------------------------

## The number a unit has on every computer in the match, 0 if it has none.
func number(u) -> int:
	var net = field.game().get("net_game")
	return int(net.id_of(u)) if net != null and is_instance_valid(net) and is_instance_valid(u) else 0


## The numbers of these units, as short as possible: "12-19,30".
func numbers(units: Array) -> String:
	var all := {}
	for u in field.able(units):
		var i := number(u)
		if i > 0:
			all[i] = true
	return shorten(all.keys())


static func shorten(all: Array) -> String:
	all.sort()
	var out := PackedStringArray()
	var i := 0
	while i < all.size():
		var last := i
		while last + 1 < all.size() and all[last + 1] == all[last] + 1:
			last += 1
		out.append(str(all[i]) if last == i else "%d-%d" % [all[i], all[last]])
		i = last + 1
	return ",".join(out)


## The other way round. It comes from another computer, so whatever isn't such a list is left out.
static func spell_out(text: String) -> Dictionary:
	var out := {}
	for part in text.left(20000).split(",", false):
		var ends := part.split("-")
		if ends.size() > 2 or not ends[0].is_valid_int() or not ends[-1].is_valid_int():
			continue
		var from := int(ends[0])
		var to := int(ends[-1])
		if from <= 0 or to < from or to - from >= MOST_IN_LIST:
			continue
		for i in range(from, to + 1):
			if out.size() >= MOST_IN_LIST:
				return out
			out[i] = true
	return out


## For somebody who joined: the units that aren't theirs, from the host. An empty text lets go of all.
func keep_off(list: String) -> void:
	_off = spell_out(list)


## Every frame on a joined computer.
func step() -> void:
	if works and not _off.is_empty():
		field.only_select(func(u): return not _off.has(number(u)))
