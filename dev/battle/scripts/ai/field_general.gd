class_name FieldGeneral extends Node
var men := []
var hulls := []
var at := Vector3.ZERO
func setup_group(g: Node, team: int, the_men: Array, the_hulls: Array, where: Vector3) -> void:
	men = the_men
	hulls = the_hulls
	at = where
	for i in range(0, men.size(), 6):
		SquadBook.form(g, team, men.slice(i, i + 6))
func idle_step(_budget_us: int) -> bool:
	for b in men:
		if is_instance_valid(b) and b.goal != at:
			b.goal = at
	for v in hulls:
		if is_instance_valid(v):
			v.goal = at
	return true
