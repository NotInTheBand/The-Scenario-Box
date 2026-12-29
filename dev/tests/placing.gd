extends SceneTree
## In a match nobody but our own story places units. Needs nothing from the game: its part for placing is made up here.
## Run it after a change to `only_we_place` in game/field.gd.

const HAND := """extends RefCounted
var sb = null
var left: Array = []
func squad(_t: int, picks: Array, _at: Vector3) -> Array: return picks
func drop(_t: int, _card: Dictionary, _at: Vector3, n: int) -> Array: return range(n)
func preset(_t: int, def: int, _at: Vector3) -> Array: return [def]
func drop_rest(_t: int, _at: Vector3) -> Array: return left
func scatter(_t: int, card: Dictionary, _c: Vector3, _r: float) -> Array: return [card]
func remove(list: Array) -> void:
	for x in list: sb.units[0].erase(x)
"""

class Stage extends Node:
	var hand
	var units := [["early", "earlier"], []]

var failed := 0


func ok(what: String, yes: bool) -> void:
	failed += int(not yes)
	print("  %s  %s" % ["ok  " if yes else "FAIL", what])


func made(code: String) -> GDScript:
	var path := "user://placing_%d.gd" % code.hash()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(code)
	f.close()
	return load(path)


func all(hand) -> Array:
	return [hand.squad(0, [1], Vector3.ZERO), hand.drop(0, {}, Vector3.ZERO, 2), hand.preset(0, 3, Vector3.ZERO), hand.drop_rest(0, Vector3.ZERO), hand.scatter(0, {}, Vector3.ZERO, 5.0)]


func _init() -> void:
	var with_field := GDScript.new()
	with_field.source_code = "extends \"res://scenario_box/game/field.gd\"\nvar stage\nfunc _stage(): return stage\n"
	ok("the field compiles", with_field.reload() == OK)
	var f = with_field.new()
	f.stage = Stage.new()
	f._scripts = {"modes/sandbox_hand.gd": made(HAND)}
	f.stage.hand = f._scripts.values()[0].new()
	f.stage.hand.sb = f.stage
	f.stage.hand.left = [7]
	ok("the made-up part places units", all(f.stage.hand).all(func(x): return not x.is_empty()))
	ok("and so do we", f._by_us("drop", [0, {}, Vector3.ZERO, 2]) == [0, 1])
	ok("it goes in", f.only_we_place())
	ok("what the game's own knew is still there", f.stage.hand.sb == f.stage and f.stage.hand.left == [7])
	ok("whoever stood there before the story is gone", f.stage.units == [[], []])
	ok("nobody else places anything", all(f.stage.hand).all(func(x): return x.is_empty()))
	ok("we still do", f._by_us("drop", [0, {}, Vector3.ZERO, 2]) == [0, 1] and f._by_us("squad", [0, [4], Vector3.ZERO]) == [4])
	ok("and nobody after us", all(f.stage.hand).all(func(x): return x.is_empty()))
	var same = f.stage.hand
	f.stage.units[0] = ["ours"]
	ok("a second time changes nothing", f.only_we_place() and is_same(f.stage.hand, same) and f.stage.units[0] == ["ours"])

	f._placer = null
	f._scripts = {"modes/sandbox_hand.gd": made(HAND.replace("n: int", "n: int, _more: int"))}
	var other = f._scripts.values()[0].new()
	f.stage.hand = other
	ok("a version that works differently keeps its own, and says so", not f.only_we_place() and is_same(f.stage.hand, other))
	f.stage.free()
	print("%d failed." % failed)
	quit(int(failed > 0))
