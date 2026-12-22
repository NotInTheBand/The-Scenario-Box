class_name FogOfWar extends Node
var show_markers := true
var game
var team := 0
func setup(g: Node, for_team: int) -> void:
	game = g
	team = for_team
func _process(_d: float) -> void:
	if game == null: return
	for m in game.soldiers:
		if m.team != team:
			m.visible = game.soldiers.any(func(o): return o.team == team and o.global_position.distance_to(m.global_position) < 90)
func reveal_all() -> void:
	for m in game.soldiers: m.visible = true
	game = null
