extends RefCounted
## Makes placed units into one of a scenario's own unit types: skill, health, equipment, how well they see and shoot.
## It only sets values that every man and vehicle has anyway. No script of the game is changed or swapped.
## Our word for a thing and the game's stand side by side below; after an update, `missing` says what is gone.

const ROLES := {
	"rifleman": "RIFLEMAN", "gunner": "LMG", "marksman": "MARKSMAN", "medic": "MEDIC", "support": "SUPPORT", "rocket": "ROCKET",
	"anti_air": "MANPADS", "engineer": "ENGINEER", "drone": "DRONE", "mortar": "MORTAR", "missile": "ATGM", "sniper": "SNIPER",
}
const SECOND := {"mortar": "MORTAR_AMMO", "missile": "ATGM_AMMO", "sniper": "SPOTTER"}
const MARKS := {"engineers": "sappers", "anti_air": "manpads", "missile": "atgm"}      # the others are called the same
const SKILLS := ["green", "trained", "seasoned", "veteran", "elite"]                    # the game counts them from 0
const BEST_SPREAD := 0.15        # nobody shoots straighter than the game's own tools allow

const NEEDS := {
	"units/soldier_class.gd": ["sight_range", "fire_interval", "move_scale", "damage", "mags", "grenades", "rockets", "kit_extra"],
	"units/soldier.gd": ["cls", "hp", "record", "nerve", "aim_spread", "spare_mags", "grenades", "kit_nades", "smokes", "smokes_issued", "rockets", "look", "game"],
	"units/service_record.gd": ["id", "grade", "xp", "serial"],
	"units/veterancy.gd": ["apply", "book"],
	"units/veterancy.gd:Book": ["dirty"],
	"units/special_forces.gd": ["raise", "mark"],
	"core/faction.gd": ["_deal", "looks"],
	"ai/soldier_brain.gd": ["reaction", "aggression", "discipline"],
	"vehicles/vehicle.gd": ["hp", "max_hp", "kit_pace", "crew_skill_changed"],
	"vehicles/vehicle_crew.gd": ["records"],
}
const VALUES := {"units/soldier_class.gd": {"Kind": ["RIFLEMAN", "LMG", "MARKSMAN", "MEDIC", "SUPPORT", "ROCKET", "MANPADS", "ENGINEER",
	"DRONE", "MORTAR", "MORTAR_AMMO", "ATGM", "ATGM_AMMO", "SNIPER", "SPOTTER"]}}

var field                        # field.gd: the way to the game
var _kept := []                  # {man, cls, values}: what the game works out anew after a promotion, see `keep`

var _of := {}                    # number of a man or vehicle -> the type they were made from


func setup(field_) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, VALUES, [])


## Whether a scenario places any of its unit types, or a person who is one, so that `missing` matters for it.
static func used(s: Dictionary) -> bool:
	var types: Dictionary = s.get("unit_types", {})
	var people: Dictionary = s.get("people", {})
	for g in s.get("groups", {}).values():
		if g.get("units", []).any(func(u): return types.has(String(u).get_slice(":", 0))):
			return true
		if g.get("people", []).any(func(p): return types.has(people.get(p, {}).get("class", ""))):
			return true
	return false


## The kinds of men behind a list of roles. Empty if the type leaves its men as they are.
func kinds(type: Dictionary) -> Array:
	var out := []
	for role in type.get("roles", []):
		out.append(_kind(ROLES[role]))
		if SECOND.has(role):
			out.append(_kind(SECOND[role]))
	return out


func _kind(n: String) -> int:
	return field.value("units/soldier_class.gd", "Kind", n)


## Runs `place`, and gives everyone who arrives meanwhile the uniform of this type. `first` are the types of those
## who arrive before the others and dress for themselves.
## What was changed for that is put back at once, so nobody else is dressed differently.
func dressed(type: Dictionary, team: int, place: Callable, first := []) -> Array:
	var looks: Array = ([type] + first).map(func(t): return int(t.get("with", {}).get("uniform", 0)))
	if looks.max() < 1:
		return place.call()
	var faction = field.script("core/faction.gd")
	var side: int = field.factions[team]
	looks = looks.map(func(look): return look if look > 0 and look < faction.looks(side) else 0)
	var had: bool = faction._deal.has(side)
	var hand = faction._deal.get(side)
	# The next to arrive takes the last. Who has no uniform of their own gets what they would have got anyway.
	var ready: Array = hand.duplicate() if had else []
	var theirs := []
	for look in looks.slice(1):
		theirs.push_front(look if look > 0 else ready.pop_back() if not ready.is_empty() else 1 + randi() % clampi(faction.looks(side) - 1, 1, 5))
	if looks[0] > 0:
		ready.resize(2 * field.SQUAD)
		ready.fill(looks[0])
	faction._deal[side] = ready + theirs
	var made: Array = place.call()
	if had:
		faction._deal[side] = hand
	else:
		faction._deal.erase(side)
	return made


## The unit type somebody was made from, or null.
func of(u):
	return _of.get(u.get_instance_id())


## Gives units that were just placed what their type says.
func give(units: Array, type: Dictionary) -> void:
	for u in field.there(units):
		_of[u.get_instance_id()] = type
		if field.is_man(u):
			_man(u, type.with)
		else:
			_vehicle(u, type.with)
	for sq in field.squads_of(units):
		if type.with.get("special") == true:
			field.script("units/special_forces.gd").mark(sq)
		if type.with.has("mark"):
			sq.set_meta(&"unit_figure", StringName(MARKS.get(type.with.mark, type.with.mark)))


## What the difficulty changes, on top of their type and of what a person brings along. Only percentages.
func harder(units: Array, with: Dictionary) -> void:
	for u in field.there(units):
		if field.is_man(u):
			_then(u, with)
		else:
			u.hp *= _times(with.get("health", 100))
			u.kit_pace *= _times(with.get("speed", 100))


## A person who is made from a type. `enter` turns the man into the person, with a skill and a temper of their own.
## That has to come after the type's skill, and before everything that counts from it.
func give_person(man, type: Dictionary, enter: Callable) -> void:
	_of[man.get_instance_id()] = type
	_first(man, type.with)
	enter.call()
	_then(man, type.with)


func _man(man, with: Dictionary) -> void:
	_first(man, with)
	_then(man, with)


# The skill comes first, because the game works out other values from it.
func _first(man, with: Dictionary) -> void:
	if with.get("special") == true or with.has("skill"):
		_skill(man, str(with.get("skill", "")), with.get("special") == true)


func _then(man, with: Dictionary) -> void:
	var cls = man.cls
	if with.has("health"):
		man.hp *= _times(with.health)
	if with.has("speed"):
		cls.move_scale *= _times(with.speed)
	if with.has("damage"):
		cls.damage *= _times(with.damage)
	if with.has("fire_rate"):
		cls.fire_interval /= _times(with.fire_rate)
	if with.has("nerve"):
		man.nerve *= _times(with.nerve)
	if with.has("magazines"):
		cls.mags = int(with.magazines)
		man.spare_mags = cls.mags
	if with.has("grenades"):
		_grenades(man, int(with.grenades))
	if with.has("smokes"):
		man.smokes = int(with.smokes)
		man.smokes_issued = man.smokes
	if with.has("rockets") and cls.rockets > 0:
		cls.rockets = int(with.rockets)
		man.rockets = cls.rockets
	_senses(man, with)


# What the game works out anew after a promotion, so it's set again now and then.
func _senses(man, with: Dictionary) -> void:
	var cls = man.cls
	var values := {}
	if with.has("sight"):
		values["sight_range"] = cls.sight_range * _times(with.sight)
	if with.has("accuracy"):
		values["aim_spread"] = maxf(BEST_SPREAD, man.aim_spread / _times(with.accuracy))
	if with.has("reaction"):
		values["reaction"] = man.brain.reaction / _times(with.reaction)
	for x in ["aggression", "discipline"]:
		if with.has(x):
			values[x] = clampf(man.brain[x] * _times(with[x]), 0.0, 1.5)
	if not values.is_empty():
		_kept.append({"man": man, "cls": cls, "values": values})
		_set_again(_kept.back())


## How experienced a man or the crew of a vehicle is, as in SKILLS. "" if that can't be told or changed, as with special forces.
func skill_of(u) -> String:
	var record = _record_of(u)
	return SKILLS[clampi(int(record.grade), 0, SKILLS.size() - 1)] if record != null and record.get("sf") != true else ""


func _record_of(u):
	if field.is_man(u):
		return u.record
	var crew: Array = Array(u.crew.records).filter(func(r): return r != null) if is_instance_valid(u.crew) else []
	return crew[0] if not crew.is_empty() else null


## Another skill for somebody who is in the battle already. What their type says about their senses counts from there.
func set_skill(u, skill: String) -> void:
	if not field.is_man(u):
		return _vehicle(u, {"skill": skill})
	_skill(u, skill, false)
	_kept = _kept.filter(func(k): return k.man != u)
	var type = of(u)
	if type != null:
		_senses(u, type.with)


static func _times(percent) -> float:
	return float(percent) / 100.0


# As many as asked for, however they are split between his hand and his kit.
func _grenades(man, count: int) -> void:
	var at_hand := count
	for i in count + 1:
		man.cls.grenades = i
		if i + man.cls.kit_extra() >= count:
			at_hand = i
			break
	man.grenades = at_hand
	man.kit_nades = count - at_hand


func _skill(man, skill: String, special: bool) -> void:
	if man.record == null:
		return
	if special:
		field.script("units/special_forces.gd").raise(man)
	else:
		_grade(man.record, SKILLS.find(skill))
		field.script("units/veterancy.gd").apply(man, man.brain)
	_tell(man.game, man.record, man)


# So that other players' PCs hear of it. `who` is the man, or the record itself for a crew inside its vehicle.
func _tell(game: Node, record, who) -> void:
	record.serial += 1
	var book = field.script("units/veterancy.gd").book(game)
	if book != null:
		book.dirty[record.id] = who


# With the experience that belongs to it, or the next small deed would bring the wrong promotion.
func _grade(record, grade: int) -> void:
	record.grade = grade
	var steps = field.script("units/veterancy.gd").get_script_constant_map().get("XP_AT")
	record.xp = float(steps[grade]) if steps is Array and grade < steps.size() else 0.0


func _vehicle(vehicle, with: Dictionary) -> void:
	if with.has("health"):
		vehicle.hp = vehicle.max_hp() * _times(with.health)
	if with.has("speed"):
		vehicle.kit_pace *= _times(with.speed)
	if with.has("skill") and is_instance_valid(vehicle.crew):
		for record in vehicle.crew.records:
			if record != null:
				_grade(record, SKILLS.find(with.skill))
				_tell(field.game(), record, record)
		vehicle.crew_skill_changed()


## Now and then while the battle runs. A promotion makes the game work out a man's senses anew, so what the type
## says is set again. A man who took up another weapon keeps what that weapon gives him.
func keep() -> void:
	_kept = _kept.filter(func(k): return is_instance_valid(k.man) and not k.man.dead)
	for k in _kept:
		_set_again(k)


func _set_again(k: Dictionary) -> void:
	for x in k.values:
		if x == "sight_range":
			k.cls.sight_range = k.values[x]
		elif x == "aim_spread":
			if k.man.cls == k.cls:
				k.man.aim_spread = k.values[x]
		elif is_instance_valid(k.man.brain):
			k.man.brain[x] = k.values[x]


func forget() -> void:
	_kept.clear()
	_of.clear()


const KEEPS := &"scenario_keeps"


## Before the battle is saved: what is set again and again goes along with each man.
func note() -> void:
	for k in _kept:
		if is_instance_valid(k.man):
			var values: Dictionary = k.values.duplicate()
			if k.man.cls != k.cls:       # he took up another weapon, and keeps what that gives him
				values.erase("sight_range")
				values.erase("aim_spread")
			k.man.set_meta(KEEPS, values)


func come_back(units: Array) -> void:
	for u in units:
		var values = u.get_meta(KEEPS) if field.is_man(u) and u.has_meta(KEEPS) else null
		if values is Dictionary and not u.dead:
			_kept.append({"man": u, "cls": u.cls, "values": values.duplicate()})
