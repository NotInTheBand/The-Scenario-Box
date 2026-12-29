extends SceneTree
## The colour of units that a player can't lead. The game's signs, unit list and small map are made up here.
## Run it after a change to game/shades.gd, or to who may lead whom.

class Unit extends Node3D:
	var mine := true

class Sign_ extends Node2D:
	var e := {}
	var show_e := {}

class Item extends Control:
	var e := {}

class Signs extends Node:
	var _nodes := {}
	var ours := []

class List extends Node:
	var _items := []

class Hand extends Node:
	var _unit_marks := Signs.new()
	var _unit_roster := List.new()

class Brain:
	var body
	func _init(b) -> void: body = b

class Squad extends Node:
	var men := []
	func alive() -> Array: return men.map(func(m): return Brain.new(m))

class Small extends Control:
	enum Layer { BASE, UNITS }
	var _layers := [Control.new(), Control.new()]
	var _friend_squads := []
	var _friend_vehicles := []
	var _units_version := 0
	var _view_center := Vector2.ZERO
	var _view_zoom := 1.0
	var _ax_r := Vector2.RIGHT
	var expanded := false
	func _world_to_map(p: Vector2) -> Vector2: return p
	func _dir_to_map(p: Vector2) -> Vector2: return p

class Radar extends Node:
	var radar := Small.new()

class Hud extends Node:
	var _radar := Radar.new()

class Config:
	var teams := 2

class Game extends Node:
	var command := Hand.new()
	var hud := Hud.new()
	var cfg := Config.new()

class Accents:
	static var TEAM_ACCENT := [Color(0.24, 0.62, 1.0), Color(1.0, 0.44, 0.15), Color(1.0, 0.8, 0.2)]

class Palette:
	const COLOURS := [[Color("4363d8"), Color("ffe119"), Color("3cb44b"), Color("42d4f4"), Color("911eb4")], [Color("e6194b"), Color("f4f4f0"), Color("f58231"), Color("f032e6"), Color("a9a9a9")]]

class Field extends "res://scenario_box/game/field.gd":
	var fake: Game
	var lacks := []
	func game() -> Node: return fake
	func script(path: String) -> GDScript: return Accents if path == "core/game.gd" else Palette
	func value(_path: String, _list: String, _n: String) -> int: return 1
	func _can(needs: Dictionary) -> bool: return not needs in lacks

const Shades := preload("res://scenario_box/game/shades.gd")
var wrong := 0
var game: Game
var shades
var field: Field


func check(ok: bool, what: String) -> void:
	print("  ok     " if ok else "  WRONG  ", what)
	wrong += int(not ok)


func not_mine(u) -> bool:
	return not u.mine


func men(n: int, mine: bool) -> Array:
	return range(n).map(func(_i):
		var u := Unit.new()
		u.mine = mine
		root.add_child(u)
		return u)


func put(entry: Dictionary) -> Sign_:
	var s := Sign_.new()
	s.e = entry
	root.add_child(s)
	game.command._unit_marks._nodes[s.get_instance_id()] = s
	return s


func look() -> void:
	shades.tick(1.0, not_mine)


func is_friend(x) -> bool:
	return x.self_modulate == shades.colour and x.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() == 1


func is_plain(x) -> bool:
	return x.self_modulate == Color.WHITE and x.get_children().all(func(c): return c.is_queued_for_deletion())


func _initialize() -> void:
	game = Game.new()
	root.add_child(game)
	root.add_child(game.hud._radar.radar)
	for l in game.hud._radar.radar._layers:
		game.hud._radar.radar.add_child(l)
	field = Field.new()
	field.fake = game
	shades = Shades.new()
	shades.setup(field)
	var a := men(4, true)
	var b := men(4, false)
	var hull: Unit = men(1, false)[0]
	var own := put({"theirs": false, "men": a})
	var friend := put({"theirs": false, "men": b})
	var tank := put({"theirs": false, "men": [], "hull": hull})
	var foe := put({"theirs": true, "men": men(3, false)})
	var mixed := put({"theirs": false, "men": [a[0], b[0]]})
	var pile := put({"theirs": false, "men": b})
	pile.show_e = {"theirs": false, "men": b, "merged": [friend.e, own.e]}
	var item := Item.new()
	item.e = friend.e
	item.size = Vector2(44, 30)
	root.add_child(item)
	game.command._unit_roster._items = [item]
	look()
	check(is_plain(own), "one's own units keep their look")
	check(is_friend(friend) and is_friend(tank), "a friend's squad and vehicle have the friendly colour and a frame")
	check(is_plain(foe), "enemies keep the colour of their side")
	check(is_plain(mixed) and is_plain(pile), "a sign for both stays as it was")
	check(is_friend(item), "the list of units says the same")
	check(shades.colour.is_equal_approx(Color("ffe119")), "it is the game's colour for a second player")

	print("control changes")
	for m in b:
		m.mine = true
	for m in a:
		m.mine = false
	look()
	check(is_plain(friend) and is_plain(item) and is_friend(own), "handed over and taken away, both show at the next look")
	shades.tick(0.05, not_mine)
	look()
	check(is_friend(own) and is_friend(pile) == false, "and nothing is put on twice")

	print("the small map")
	var map: Small = game.hud._radar.radar
	var squads := [Squad.new(), Squad.new()]
	squads[0].men = a
	squads[1].men = b
	map._friend_squads = [{"pos": Vector2(5, 5), "ref": squads[0]}, {"pos": Vector2(9, 9), "ref": squads[1]}]
	map._friend_vehicles = [{"pos": Vector2(20, 5), "heading": Vector2(1, 0), "ref": hull}]
	look()
	var dots = map._layers[1].get_child(0)
	check(dots.squads.size() == 1 and dots.squads[0].ref == squads[0] and dots.vehicles.size() == 1, "only those who can't be led have a point of ours")
	await process_frame
	await process_frame
	field.lacks = [Shades.MAP_NEEDS, Shades.LIST_NEEDS]
	look()
	check(is_friend(own), "without the small map's names the signs still work")
	field.lacks = []

	print("what is deleted, and the end")
	tank.free()
	a[1].free()
	look()
	check(is_friend(own), "a deleted sign and a deleted man do no harm")
	shades.let_go()
	check(is_plain(own) and dots.is_queued_for_deletion(), "afterwards everything is as the game had it")
	shades.let_go()

	print("which colour")
	var yellow := Color("ffe119")
	var green := Color("3cb44b")
	check(Shades.pick([yellow, green], [Color(0.24, 0.62, 1.0), Color(1.0, 0.44, 0.15)]) == yellow, "yellow beside blue and orange")
	check(Shades.pick([yellow, green], [Color(0.24, 0.62, 1.0), Color(0.98, 0.72, 0.22)]) == green, "another one if a side is nearly yellow")
	check(Shades.pick([yellow, green], [yellow, Color(0.3, 0.7, 0.3)]) == green, "the one farthest away if all are near")
	check(Shades.pick([], []) == Shades.YELLOW, "and yellow if the game has none")

	print("%d wrong" % wrong)
	quit(int(wrong > 0))
