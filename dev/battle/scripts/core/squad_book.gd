class_name SquadBook extends RefCounted
const CAP := 12
static func form(game: Node, team: int, men: Array, _hulls: Array = [], _number: int = 0) -> Squad:
	var s := Squad.new()
	s.team = team
	game.add_child(s)
	game.squads.append(s)
	for b in men:
		if b.squad != null:
			b.squad.members.erase(b)
		b.squad = s
		s.members.append(b)
	return s
static func detach_hull(_game: Node, _v) -> void: pass
