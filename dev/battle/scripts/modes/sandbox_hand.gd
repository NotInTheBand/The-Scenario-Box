class_name SandboxHand extends RefCounted
var sb: Sandbox
func setup(s: Sandbox) -> void: sb = s
func squad(t: int, picks: Array, at: Vector3) -> Array:
	var made := []
	for p in picks:
		for i in int(p[1]):
			made.append(sb.game._man(t, p[0]["kind"], at + Vector3(made.size() * 1.5, 0, 0)))
			if p[0]["kind"] in [7, 14, 16]:
				made.append(sb.game._man(t, p[0]["kind"] + 1, at + Vector3(made.size() * 1.5, 0, 0)))
	SquadBook.form(sb.game, t, made.map(func(m): return m.brain))
	sb.game.sandbox_hold(made + [made[0].brain.squad], true)
	sb.units.append_array(made)
	return made
func drop(t: int, card: Dictionary, at: Vector3, n: int) -> Array:
	var made := []
	for i in n:
		var v := Vehicle.new()
		v.team = t
		v.kind = Army.HULL_KIND[card["hull"]]
		sb.game.add_child(v)
		v.global_position = at
		v.held = true
		sb.game.vehicles.append(v)
		made.append(v)
	return made
func remove(list: Array) -> void:
	for u in list:
		if u is Soldier:
			sb.game.soldiers.erase(u)
			if u.brain.squad != null:
				u.brain.squad.members.erase(u.brain)
				if u.brain.squad.members.is_empty():
					sb.game.squads.erase(u.brain.squad)
					u.brain.squad.queue_free()
		else:
			sb.game.vehicles.erase(u)
		u.queue_free()
