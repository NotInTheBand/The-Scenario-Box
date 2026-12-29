extends RefCounted
## What the host does to men and vehicles by hand in a running battle: sets them down somewhere else, turns and heals
## them, gives and takes single ones, and brings a removed group back as it was. Only the host's computer runs this;
## the game itself tells the others. Which names of the game this needs is in NEEDS. gods_eye/units.gd decides what may be done.

const NEEDS := {
	"units/soldier.gd": ["hp", "dead", "downed", "carrier", "record", "cls", "spare_mags", "eye_position", "take_damage", "brain", "_yaw_snap"],
	"units/service_record.gd": ["id"],
	"ai/soldier_brain.gd": ["lend_body", "take_body_back", "suspended", "squad"],
	"ai/squad.gd": ["alive"],
	"core/squad_book.gd": ["form"],
	"modes/sandbox.gd": ["_set_pose", "_settle"],
	"modes/sandbox_test.gd": ["heal", "repair", "guarded"],
	"vehicles/vehicle.gd": ["hp", "kind", "dead", "bay", "stop", "cancel_orders", "take_fire", "_speed", "heli", "pit", "_clear_pit"],
	"vehicles/helicopter.gd": ["_yaw", "_want_yaw", "_vel"],
	"vehicles/troop_bay.gd": ["inside", "on_top", "release_now", "release_claims"],
}
const NUMBER := &"scenario_vehicle"     # the number we give a vehicle, for "#v7"
const AT_ONCE := 25.0                   # metres. A group set down stands within this, however far it had spread
const SIGHT := 350.0                    # further away nobody notices who appears
const LOOKERS := 24                     # and at most this many are asked. The nearest first

var works := true                # false if this version of the game lacks something
var field
var types
var height := Callable()                # Vector2 -> how high the ground is there

var _next := 0
var _again := {}                        # number of somebody who was taken away -> the one they have since they are back


func setup(field_, types_, height_: Callable) -> void:
	field = field_
	types = types_
	height = height_


func begin() -> void:
	_again = {}
	_next = 0
	for v in field.on_field():             # after loading they still have the numbers from before
		if not field.is_man(v) and v.has_meta(NUMBER) and v.get_meta(NUMBER) is int:
			_next = maxi(_next, v.get_meta(NUMBER))


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


# --- Who is it ---------------------------------------------------------------------------------

## "#412" for a man, "#v7" for a vehicle, "" for somebody without a number.
func number(u) -> String:
	if field.is_man(u):
		return "#%d" % u.record.id if u.record != null else ""
	if not u.has_meta(NUMBER):
		_next += 1
		u.set_meta(NUMBER, _next)
	return "#v%d" % u.get_meta(NUMBER)


## 0 to 1. A man on the ground is at 0.
func health(u) -> float:
	if u.dead or field.is_man(u) and u.downed:
		return 0.0
	return clampf(u.hp / maxf(1.0, field.full_health(u)), 0.0, 1.0)


## The number somebody has now, if they had this one before they were taken away and brought back.
func newest(n: String) -> String:
	for i in _again.size():
		if not _again.has(n):
			break
		n = _again[n]
	return n


## Degrees clockwise from north, as in a scenario.
static func facing(u) -> float:
	var ahead: Vector3 = -u.global_transform.basis.z
	return fposmod(rad_to_deg(atan2(ahead.x, -ahead.z)), 360.0)


## Where they look on the whole.
static func facing_of(units: Array) -> float:
	var sum := Vector2.ZERO
	for u in units:
		sum += Vector2.from_angle(deg_to_rad(facing(u)))
	return fposmod(rad_to_deg(sum.angle()), 360.0)


# --- Setting down ------------------------------------------------------------------------------

## Where each would stand if the middle of them were at `at`. Whoever is farther than `most` from there comes closer.
## Riders aren't in it, unless they are taken out of a vehicle that stays: they go where it goes.
func around(units: Array, at: Vector3, turned := 0.0, most := AT_ONCE) -> Dictionary:
	var out := {}
	var on := _by_themselves(units)
	if on.is_empty():
		return out
	var middle: Vector3 = field.average(on)
	var far := 0.0
	for u in on:
		far = maxf(far, field.flat(u.global_position).distance_to(field.flat(middle)))
	var closer := minf(1.0, most / maxf(far, 0.1))
	for u in on:
		var away: Vector2 = (field.flat(u.global_position) - field.flat(middle)).rotated(deg_to_rad(turned)) * closer
		out[u] = [Vector3(at.x + away.x, 0.0, at.z + away.y), fposmod(facing(u) + turned, 360.0)]
	return out


func _by_themselves(units: Array) -> Array:
	return field.there(units).filter(func(u): return not u.dead and not (field.is_man(u) and is_instance_valid(u.carrier) and u.carrier in units))


## `places`: who -> [place, facing]. They stand there at once. Whoever led them has to say what they do now.
func put(places: Dictionary) -> void:
	var on: Array = places.keys().filter(func(u): return is_instance_valid(u) and not u.is_queued_for_deletion() and not u.dead)
	let_out(on.filter(func(u): return field.is_man(u) and is_instance_valid(u.carrier)))
	var lent := []
	for u in on:
		if field.is_man(u):
			# Without this he would go on towards the cover that he had where he stood before.
			if is_instance_valid(u.brain) and not u.downed and not u.brain.suspended:
				u.brain.lend_body()
				lent.append(u.brain)
		else:
			if is_instance_valid(u.pit):
				u._clear_pit()
			u.cancel_orders()
			u.stop()
			u._speed = 0.0
		u.set(&"velocity", Vector3.ZERO)
		field.stand(u, field.inside(places[u][0]), places[u][1])
		if not field.is_man(u) and u.heli != null:      # it would turn back and fly on
			u.heli._yaw = -deg_to_rad(places[u][1])
			u.heli._want_yaw = u.heli._yaw
			u.heli._vel = Vector3.ZERO
	# Out of walls, and off other vehicles.
	field.settle(on)
	for brain in lent:
		brain.take_body_back()
	for u in on:
		if field.is_man(u):
			u._yaw_snap = (u._yaw_snap + 1) % 256      # joined players see him there at once, and not running across the map


## Out of their vehicles at once, without climbing. Gives those who are out.
func let_out(men: Array) -> Array:
	return men.filter(func(m): return is_instance_valid(m.carrier) and is_instance_valid(m.carrier.bay) and m.carrier.bay.release_now(m))


## Passengers who aren't meant get out before their vehicle is taken away, and stand beside it. Whoever is taken away himself
## leaves his seat to others.
func let_strangers_out(units: Array) -> void:
	let_out(field.there(units).filter(func(u): return field.is_man(u) and is_instance_valid(u.carrier) and not u.carrier in units))
	for v in field.there(units):
		if not field.is_man(v) and is_instance_valid(v.bay):
			v.bay.release_claims()         # nobody climbs into what is about to go
			var stay: Array = field.riders(v).filter(func(m): return not m in units and m.has_meta(&"scenario_group"))
			var places := {}
			for m in let_out(stay):
				places[m] = [v.global_position + Vector3.RIGHT.rotated(Vector3.UP, places.size() * 0.8) * 5.0, facing(v)]
			put(places)


func remove(units: Array) -> void:
	let_strangers_out(units)
	field.remove(units)


## Whether nothing can kill him or it.
func is_safe(u) -> bool:
	return field.script("modes/sandbox_test.gd").guarded(u)


# --- Health ------------------------------------------------------------------------------------

## Heals and repairs, and fills up the magazines. Gives how many needed it.
func heal(units: Array) -> int:
	var tests = field.script("modes/sandbox_test.gd")
	var n := 0
	for u in field.there(units):
		if u.dead or field.is_man(u) and field.gave_up(u):
			continue
		n += int(health(u) < 0.995)
		if field.is_man(u):
			tests.heal(u)
			u.spare_mags = maxi(u.spare_mags, u.cls.mags)
		else:
			tests.repair(field.game(), u)
		u.hp = maxf(u.hp, field.full_health(u))
	return n


## As if they had been shot. Gives how many are dead now.
func kill(units: Array) -> int:
	var n := 0
	for u in field.there(units):
		field.protect(u, false)
		for i in 2:                  # the first takes a man down, the second is the end
			if not u.dead and field.is_man(u):
				u.take_damage(100000.0, null)
			elif not u.dead:
				u.take_fire(1000000.0)
		n += int(u.dead)
	return n


# --- Taking a group apart and bringing it back -------------------------------------------------

## A new squad of the game out of these men, wherever they were before.
func own_squad(men: Array, team: int) -> void:
	var brains: Array = field.able(men).filter(func(m): return is_instance_valid(m.brain)).map(func(m): return m.brain)
	for i in range(0, brains.size(), field.SQUAD):
		field.script("core/squad_book.gd").form(field.game(), team, brains.slice(i, i + field.SQUAD), [])


## What is left of a group, as plain data: who is it, how healthy, and where. `people`: name -> man.
func what_is_left(units: Array, people: Dictionary, type_name: Callable) -> Dictionary:
	var men := []
	var vehicles := []
	var squads: Array = field.squads_of(units)
	for u in field.there(units):
		if u.dead or field.is_man(u) and field.gave_up(u):
			continue
		var one := {"number": number(u), "health": snappedf(maxf(0.2, health(u)), 0.01), "at": [snappedf(u.global_position.x, 0.1), snappedf(u.global_position.z, 0.1)], "facing": roundi(facing(u)) % 360}
		if type_name.call(u) != "":
			one["type"] = type_name.call(u)
		var skill: String = types.skill_of(u)
		if skill != "":
			one["skill"] = skill
		if is_safe(u):
			one["safe"] = true
		if field.is_man(u):
			one["kind"] = u.cls.kind
			one["squad"] = squads.find(u.brain.squad) if is_instance_valid(u.brain) else -1
			var who = people.find_key(u)
			if who != null:
				one["person"] = who
			men.append(one)
		else:
			one["kind"] = u.kind
			vehicles.append(one)
	return {"men": men, "vehicles": vehicles}


## Whoever was `was` came back as this one, so that undo and redo find them.
func is_now(was: String, u) -> void:
	_again[was] = number(u)


## Brings them back from that. `types_by_name`: the scenario's own unit types. Gives [unit, entry] for each who is there.
func bring_back(was: Dictionary, team: int, types_by_name: Dictionary) -> Array:
	var out := []
	for one in was.vehicles:
		var type: Dictionary = types_by_name.get(one.get("type", ""), {})
		for v in field.place_hull(team, int(one.kind), _point(one)):
			if not type.is_empty():
				types.give([v], type)
			out.append([v, one])
	var squads := {}
	for one in was.men:
		# Squads of one kind of uniform. Whoever is a type of his own dresses for himself.
		var key := [int(one.squad), one.get("type", "")]
		if not squads.has(key):
			squads[key] = []
		squads[key].append(one)
	for key in squads:
		for i in range(0, squads[key].size(), field.SQUAD):
			var part: Array = squads[key].slice(i, i + field.SQUAD)
			var type: Dictionary = types_by_name.get(key[1], {})
			var made: Array = types.dressed(type, team, field.place_squad.bind(team, part.map(func(x): return int(x.kind)), _point(part[0])))
			made = _without_extra(made, part)
			if not type.is_empty():
				types.give(made, type)
			for k in mini(made.size(), part.size()):
				out.append([made[k], part[k]])
	field.note_health(out.map(func(x): return x[0]))
	var places := {}
	for x in out:
		places[x[0]] = [_point(x[1]), float(x[1].facing)]
	put(places)
	for x in out:
		if x[1].has("skill") and x[1].skill != types.skill_of(x[0]) and types.skill_of(x[0]) != "":
			types.set_skill(x[0], x[1].skill)
		if x[1].get("safe", false):
			field.protect(x[0], true)
		x[0].hp *= clampf(float(x[1].health), 0.05, 1.0)
		if x[1].has("number"):
			is_now(x[1].number, x[0])
	return out


static func _point(one: Dictionary) -> Vector3:
	return Vector3(one.at[0], 0.0, one.at[1])


# The game never sends the first man of a pair without the second. If only one of them was left, the other goes again.
func _without_extra(made: Array, wanted: Array) -> Array:
	var keep := []
	var extra := []
	for m in made:
		var next = wanted[keep.size()] if keep.size() < wanted.size() else null
		if next != null and (m.cls.kind == int(next.kind) or not m.cls.kind in field.BRINGS.values()):
			keep.append(m)
		else:
			extra.append(m)
	if not extra.is_empty():
		field.remove(extra)
	return keep


# --- Before the click --------------------------------------------------------------------------

## Whether one of these men could see somebody appear at a place.
func seen_from(men: Array, at: Vector3) -> bool:
	var near: Array = field.able(men).filter(func(m): return field.is_man(m) and field.flat(m.global_position).distance_to(field.flat(at)) < SIGHT)
	near.sort_custom(func(a, b): return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	var space: PhysicsDirectSpaceState3D = field.game().get_world_3d().direct_space_state
	var there := Vector3(at.x, 1.5 + height.call(field.flat(at)), at.z)
	var layer: int = field.script("units/soldier.gd").get_script_constant_map().get("LAYER_WORLD", 1)
	for m in near.slice(0, LOOKERS):
		var ray := PhysicsRayQueryParameters3D.create(m.eye_position(), there, layer)
		ray.exclude = [m.get_rid()] if m is CollisionObject3D else []
		if space.intersect_ray(ray).is_empty():
			return true
	return false
