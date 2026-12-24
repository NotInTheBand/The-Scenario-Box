extends SceneTree
## What the game has deleted meanwhile must not stop us: the released game crashes or silently ends a function where Godot
## only prints an error here, and dev/check.py counts such an error as a failure. Needs nothing from the game.

const HOME := "res://scenario_box/game/"


# DefiladeSE keeps the game in a variable of its own, so that can name a deleted one. (A lambda would turn it into null.)
class Loader:
	var game = null
	func get_game(): return game


class Menu extends CanvasLayer:
	var _lobby_btn = null
	var _buttons := []


class Game extends Node:
	var tester_menu = null


var _failed := 0


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	_failed += int(not good)


func _initialize() -> void:
	try.call_deferred()


func try() -> void:
	_field()
	_menu()
	await _aside()
	print("All good." if _failed == 0 else "%d FAILED" % _failed)
	quit(int(_failed > 0))


func _field() -> void:
	var loader := Loader.new()
	var field = load(HOME + "field.gd").new()
	field.get_game = loader.get_game
	_check("no game is no game", field.game() == null)
	loader.game = Node.new()
	_check("a game that is there is given", field.game() == loader.game)
	loader.game.free()
	_check("a deleted one isn't", is_same(field.game(), null))


# The game can take its button away while its menu stays. Ours comes as soon as there is one again.
func _menu() -> void:
	var loader := Loader.new()
	var game := Game.new()
	loader.game = game
	var menu := Menu.new()
	var page := VBoxContainer.new()
	root.add_child(game)
	root.add_child(menu)
	menu.add_child(page)
	game.tester_menu = menu
	menu._lobby_btn = Button.new()
	menu._lobby_btn.free()
	var ours = load(HOME + "main_menu.gd").new()
	ours.get_game = loader.get_game
	ours.text = "Scenarios"
	ours._process(10.0)
	_check("a deleted button in the menu is passed by", not ours.works)
	menu._lobby_btn = Button.new()
	page.add_child(menu._lobby_btn)
	menu._buttons = [menu._lobby_btn]
	ours._process(10.0)
	_check("and our button comes with the next one", ours.works and page.get_child_count() == 2)
	menu.free()
	ours._process(10.0)
	game.free()
	ours._process(10.0)
	_check("without menu and game it goes on looking", ours._wait > 0.0)
	ours.free()


# What the game puts on the screen and takes away again within the same frame.
func _aside() -> void:
	var loader := Loader.new()
	var game := Node.new()
	loader.game = game
	root.add_child(game)
	var field = load(HOME + "field.gd").new()
	field.get_game = loader.get_game
	var aside = load(HOME + "aside.gd").new()
	aside.begin(field)
	var short := CanvasLayer.new()
	game.add_child(short)
	var stays := CanvasLayer.new()
	game.add_child(stays)
	short.free()
	aside.keep(0.1)
	_check("a screen that is gone again is passed by, the next one isn't", stays.offset != Vector2.ZERO or not stays.visible)
	game.free()
	aside.end()
	_check("it ends when the game is already deleted", not aside.is_on())
	await process_frame
