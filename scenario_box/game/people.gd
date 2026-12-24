extends RefCounted
## People of a story who are men on the field: their name and skill, who protects them from dying, whether they
## lead their squad, and who sees the sign above them. The game keeps a record of every soldier, and sends it
## to the other players by itself. That record is filled in here. What it needs is in NEEDS.

const SKILLS := ["green", "trained", "seasoned", "veteran", "elite"]
## Reaction, boldness, discipline and patience, within what the game gives its own soldiers.
const TEMPERS := {
	"steady": [0.3, 0.66, 0.98, 1.05], "cautious": [0.34, 0.4, 0.75, 1.15], "bold": [0.25, 0.98, 0.7, 0.9],
	"jumpy": [0.2, 0.55, 0.38, 0.78], "patient": [0.42, 0.6, 0.8, 1.35],
}
const LAP := 0.25
const GRACE := 1.5         # the enemy still sees a sign this long after losing sight of the person

const NEEDS := {
	"units/veterancy.gd": ["enlist"],
	"units/service_record.gd": ["id", "first", "last", "nick", "grade", "xp", "reaction", "aggression", "discipline", "patience", "call_name"],
	"units/soldier.gd": ["record", "seen_t", "downed_t", "take_damage", "went_down"],
	"ai/squad.gd": ["make_leader"],
	"ai/surrender.gd": ["force"],
	"core/sim_clock.gd": ["ms"],
	"core/game.gd": ["surrender"],
}

var works := true             # false if this version of the game lacks something. Then only `protected` in full is left
var told := Callable()        # gets a message for the screens
var field

var _data := {}               # people of the scenario
var _new := {}                # those whom the screens don't know from the scenario
var _men := {}                # the battle's: name -> man
var _names := Callable()      # text of the scenario -> words
var _sides := []
var _now_ := {}               # name -> {how, down, seen_by, sign}
var _wait := 0.0


func setup(field_: RefCounted) -> void:
	field = field_


func begin(data: Dictionary, men: Dictionary, sides: Array, names: Callable) -> void:
	_data = data
	_men = men
	_sides = sides
	_names = names
	_now_ = {}
	_new = {}
	_wait = 0.0


## Somebody got a name, or another one, while the battle runs.
func know(data: Dictionary) -> void:
	for n in data:
		if not _data.has(n):
			_new[n] = true
	_data = data


func missing() -> Array:
	var lost: Array = field.missing(NEEDS, {}, [])
	if field.script("units/veterancy.gd") != null and _grades().size() < SKILLS.size():
		lost.append("units/veterancy.gd: XP_AT")
	return lost


# How much a soldier of each grade has seen.
func _grades() -> Array:
	var all = field.script("units/veterancy.gd").get_script_constant_map().get("XP_AT")
	return all if all is Array else []


# --- A person comes and goes -------------------------------------------------------------------

func enter(n: String) -> void:
	var p: Dictionary = _data.get(n, {})
	_now_[n] = {"how": "no", "down": false, "sign": {}}
	protect(n, str(p.get("protected", "full" if p.get("if_dead") == "protected" else "no")))
	if not works:
		return
	var man = _men[n]
	if man.record != null:
		_now_[n]["was"] = [man.record.first, man.record.last, man.record.nick]
	fill_in(man, p)
	_watch_over(n)
	lead(n)


## After loading. The game has kept the man with his name and skill, but not that somebody looks after him.
func come_back(n: String, how: String) -> void:
	_now_[n] = {"how": "no", "down": _men[n].downed, "sign": {}}
	protect(n, how)
	if works:
		_watch_over(n)
		lead(n)


## How somebody is protected now, for saving.
func how(n: String) -> String:
	return _now_.get(n, {}).get("how", "no")


func _watch_over(n: String) -> void:
	var p: Dictionary = _data.get(n, {})
	_men[n].went_down.connect(_went_down.bind(n))
	match str(p.get("sign", "own_side")):
		"always":
			_sign(n, true, "everyone")
		"own_side", "when_noticed":
			_sign(n, true, str(p.get("side", "")))


func go(n: String) -> void:
	for to in _now_.get(n, {}).get("sign", {}).keys():
		_sign(n, false, to)
	_now_.erase(n)


## The man stays and is nobody of the story any more: he has the name back that the game gave him.
func leave(n: String) -> void:
	var man = _men.get(n)
	var was: Array = _now_.get(n, {}).get("was", [])
	protect(n, "no")
	go(n)
	if not works or not is_instance_valid(man) or man.dead:
		return
	if man.went_down.is_connected(_went_down):
		for c in man.went_down.get_connections():
			if c.callable.get_object() == self and c.callable.get_bound_arguments() == [n]:
				man.went_down.disconnect(c.callable)
	if not was.is_empty() and man.record != null:
		man.record.first = was[0]
		man.record.last = was[1]
		man.record.nick = was[2]
		field.script("units/veterancy.gd").enlist(field.game(), man, man.brain, man.record)


## Name, skill and temper of a person into the record of a man. What the person has no value for stays as the game dealt it.
func fill_in(man, p: Dictionary) -> void:
	var r = man.record
	if r == null:
		return
	var name_ := clean(_names.call(p.get("name", "")))
	if name_ != "":
		# Some armies call a man by his first name, the others by his last.
		r.first = ""
		r.last = name_
		r.nick = ""
		if r.call_name() != name_:
			r.first = name_
			r.last = ""
	if p.get("skill") in SKILLS:
		r.grade = SKILLS.find(p.skill)
		r.xp = float(_grades()[r.grade])
	if TEMPERS.has(p.get("temper")):
		var four: Array = TEMPERS[p.temper]
		r.reaction = four[0]
		r.aggression = four[1]
		r.discipline = four[2]
		r.patience = four[3]
	field.script("units/veterancy.gd").enlist(field.game(), man, man.brain, r)


## The name ends up in labels of the game, so only what a name needs gets through.
static func clean(text: String) -> String:
	var out := ""
	for c in text.left(48):
		if c.to_upper() != c.to_lower() or c in "0123456789 .-'":
			out += c
	return out.strip_edges()


# --- Protection --------------------------------------------------------------------------------

## `no`, `wounded_only` (can go down, but doesn't die of it) or `full`.
func protect(n: String, how: String) -> void:
	if not _now_.has(n) or not is_instance_valid(_men.get(n)):
		return
	_now_[n].how = how
	field.protect(_men[n], how == "full" or how == "wounded_only" and _men[n].downed)


func _went_down(_man, n: String) -> void:
	if _now_.has(n) and _now_[n].how == "wounded_only":
		field.protect(_men[n], true)


## False if they are still alive afterwards.
func kill(n: String) -> bool:
	var man = _men.get(n)
	if not is_instance_valid(man):
		return false
	protect(n, "no")
	# The first takes them down, the second is the end.
	for i in 2:
		if not man.dead:
			man.take_damage(100000.0, null)
	return man.dead


## How many of these men gave up. The badly wounded and men in vehicles can't.
func surrender(men: Array) -> int:
	var by = field.game().surrender
	if by == null:
		return 0
	return field.able(men).filter(func(m): return by.force(m)).size()


# --- Leading, signs ----------------------------------------------------------------------------

func lead(n: String) -> void:
	if not works:
		return
	var man = _men.get(n)
	if _data.get(n, {}).get("leader", false) == true and is_instance_valid(man) and not man.dead and is_instance_valid(man.brain) and is_instance_valid(man.brain.squad):
		man.brain.squad.make_leader(man.brain)


func tick(seconds: float) -> void:
	_wait -= seconds
	if _wait > 0.0 or not works:
		return
	_wait = LAP
	for n in _now_.keys():
		var man = _men.get(n)
		if not is_instance_valid(man) or man.dead:
			go(n)
			continue
		var x: Dictionary = _now_[n]
		if man.downed:
			x.down = true
			if x.how == "wounded_only":
				man.downed_t = 0.0
		elif x.down:
			x.down = false
			protect(n, x.how)
			lead(n)
		if _data[n].get("sign") == "when_noticed":
			var seen: bool = field.script("core/sim_clock.gd").ms() * 0.001 - man.seen_t < GRACE
			for side in _sides:
				if side != _data[n].get("side"):
					_sign(n, seen, side)


func _sign(n: String, on: bool, to: String) -> void:
	var signs: Dictionary = _now_[n].sign
	if signs.has(to) == on:
		return
	if on:
		signs[to] = true
	else:
		signs.erase(to)
	var message := {"m": "sign", "who": n, "on": on, "to": to}
	# The same number on every computer in the match, so that the others find the man, too.
	if is_instance_valid(_men.get(n)) and _men[n].record != null:
		message["soldier"] = _men[n].record.id
	if _new.has(n):
		message["name"] = _names.call(_data.get(n, {}).get("name", ""))
		message["side"] = _data.get(n, {}).get("side", "")
	told.call(message)
