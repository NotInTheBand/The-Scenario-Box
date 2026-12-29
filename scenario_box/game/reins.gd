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
	"vehicles/vehicle.gd": ["attack_man", "attack_hull", "cancel_orders", "has_orders", "dest"],
	"core/squad_book.gd": ["form", "detach_hull"],
	"core/net_game.gd": ["id_of"],
}
const NOTE := &"his_ms"          # when a player last told this man or vehicle something, on the computer's own clock
const DONE_WITHIN := 12.0        # metres: a squad this close to where it was sent is there

var works := true
var field

# Only for somebody who joined
var _list := {}
var _off := {}                   # number of a unit -> true: not to be chosen on this computer


func setup(field_: RefCounted) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## What players have told these units so far. Hand it to `told_since` later. Asked in every frame, so it has to be quick.
func note(units: Array) -> Dictionary:
	var ms := 0
	var aims := {}
	var squads := {}
	for u in units:
		if not is_instance_valid(u):
			continue
		var x = u                                       # the game keeps such things with a man's mind, and with a vehicle itself
		if field.is_man(u):
			x = u.brain
			if not is_instance_valid(x):
				continue
			if x.squad != null and not squads.has(x.squad):
				squads[x.squad] = true
		ms = maxi(ms, int(x.get_meta(NOTE, 0)))
		# An attack or a plan leaves no time, only what it is about.
		if x.attack_man != null:
			aims[[x.get_instance_id(), 0]] = _id(x.attack_man)
		if x.attack_hull != null:
			aims[[x.get_instance_id(), 1]] = _id(x.attack_hull)
	for sq in squads:
		if not is_instance_valid(sq):
			continue
		if sq.field_order != null and not field.is_our_attack(sq.field_order):
			aims[[sq.get_instance_id(), 2]] = _id(sq.field_order)
		if sq.struck_at != Vector3.INF:
			aims[[sq.get_instance_id(), 3]] = sq.struck_at
	return {"ms": ms, "aims": aims}


static func _id(what) -> int:
	return what.get_instance_id() if is_instance_valid(what) else 0


## Whether a player has given one of them an order between two of these notes.
static func told_since(before: Dictionary, now: Dictionary) -> bool:
	if now.ms > before.ms:
		return true
	for key in now.aims:
		if before.aims.get(key) != now.aims[key]:
			return true
	return false


## What a squad or vehicle was last told, as an order of the story. Empty if they stand where they were sent.
func last_word(units: Array) -> Dictionary:
	for sq in field.squads_of(field.able(units)):
		var storm: bool = sq.cmd == field.value("ai/squad.gd", "Cmd", "ASSAULT") or field.is_our_attack(sq.field_order)
		if storm or sq.cmd == field.value("ai/squad.gd", "Cmd", "MOVE"):
			if field.flat(sq.centre()).distance_to(field.flat(sq.cmd_at)) > DONE_WITHIN:
				return _order("attack" if storm else "move", sq.cmd_at)
	for u in field.able(units):
		if not field.is_man(u) and u.has_orders() and u.dest != Vector3.INF and field.flat(u.global_position).distance_to(field.flat(u.dest)) > DONE_WITHIN:
			return _order("move", u.dest)
	return {}


static func _order(what: String, at: Vector3) -> Dictionary:
	return {"do": what, "place": [snappedf(at.x, 0.1), snappedf(at.z, 0.1)]}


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


func numbers(units: Array) -> Array:
	var out: Array = field.able(units).map(number).filter(func(i): return i > 0)
	out.sort()
	return out


## For somebody who joined, every frame: takes the men and vehicles that aren't theirs out of what they have chosen.
## The numbers come from the host, as `not_theirs` in battle.gd gave them.
## True if they had chosen somebody and nobody of them is left.
func keep_off(list: Dictionary) -> bool:
	return not _off_by(list).is_empty() and field.only_select(func(u): return not _off.has(number(u)))


## The same question for one man or vehicle.
func may_choose(list: Dictionary, u) -> bool:
	return _off_by(list).is_empty() or not _off.has(number(u))


func _off_by(list: Dictionary) -> Dictionary:
	if not is_same(list, _list):
		_list = list
		_off = {}
		for i in list.get("men", []) + list.get("vehicles", []):
			_off[i] = true
		works = missing().is_empty()
	return _off if works else {}
