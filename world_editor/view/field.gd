extends Node
## What the walk view (game/walk.gd) asks of the game, answered by our own simple view.

## Where the game has its battlefield.
class Ground extends RefCounted:
	var half := 560.0

var arena := Ground.new()
var camera := Camera3D.new()             # looks at nothing. The walk view gives the picture back to it
var command := Node.new()
var pause_menu := Node.new()
var hud: Node = null


func _init() -> void:
	for part in [camera, command, pause_menu]:
		add_child(part)


func game() -> Node:
	return self


func missing() -> Array:
	return []


func knows_code(_code: String) -> bool:
	return true


func menu_is_up() -> bool:
	return true


func is_open() -> bool:
	return true


func leave() -> void:
	pass


func give_back() -> void:
	pass


## In the place of game/maps.gd: there is nothing to load.
func load_map(_scenario: Dictionary, _title: String) -> String:
	return ""
