extends SceneTree
## Trees far away are drawn simply while our camera looks, and the game finds everything as it left it (game/land.gd).
## Needs nothing from the game: a few patches of plants stand in for its own.

class Ground extends Node3D:
	var growth
	var water


class Growth extends Node3D:
	var _nodes := {}
	var _far_ids := {}
	var _far := false


class Water extends Node3D:
	var _level_nodes := []
	var _stone_nodes := []
	var _far_plants := false
	var _far_stones := true


class Patch extends RefCounted:
	var node: MultiMeshInstance3D


class Game extends Node:
	var arena


class Field extends RefCounted:
	var the_game
	var trees: GDScript
	func game() -> Node: return the_game
	func script(_path: String) -> GDScript: return trees


var _failed := 0


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	if not good:
		_failed += 1


func _patch(at: Vector3, under: Node) -> MultiMeshInstance3D:
	var out := MultiMeshInstance3D.new()
	out.custom_aabb = AABB(at - Vector3(5, 0, 5), Vector3(10, 8, 10))
	under.add_child(out)
	return out


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var trees := GDScript.new()
	trees.source_code = "extends RefCounted\nstatic var near_force := 0\n"
	trees.reload()
	var field := Field.new()
	field.trees = trees
	field.the_game = Game.new()
	root.add_child(field.the_game)
	var land = load("res://scenario_box/game/land.gd").new()
	land.setup(field, null)
	land.see_from(Vector3.ZERO, 0.9)
	_check("without a battlefield nothing happens", trees.near_force == 0)

	var ground := Ground.new()
	root.add_child(ground)
	field.the_game.arena = ground
	land.see_from(Vector3.ZERO, 0.9)
	_check("a version of the game without plants of that name does no harm", land._plants.is_empty())
	land.see_as_before()

	ground.growth = Growth.new()
	ground.water = Water.new()
	ground.add_child(ground.growth)
	ground.add_child(ground.water)
	var all := []
	for i in 1000:
		var one := Patch.new()
		one.node = _patch(Vector3(i, 0, 0), ground.growth)
		all.append(one)
	ground.growth._nodes = {"oak": all, "grass": [Patch.new()]}
	ground.growth._far_ids = {"oak": true, "gone": true}
	for i in 3:
		ground.water._level_nodes.append(_patch(Vector3(i * 100, 0, 0), ground.water))
		ground.water._stone_nodes.append(_patch(Vector3(i * 100, 0, 0), ground.water))
		ground.water._stone_nodes[-1].lod_bias = 0.0
	var simple := func(): return all.filter(func(x): return is_instance_valid(x.node) and x.node.lod_bias == 0.0).size()
	land.see_from(Vector3(0, 30, 0), 0.9)
	_check("the first picture has all of it: %d of 1000 are simple" % simple.call(), all[0].node.lod_bias == 1.0 and all[40].node.lod_bias == 1.0 and all[80].node.lod_bias == 0.0 and all[999].node.lod_bias == 0.0)
	_check("no tree is drawn for a look from ten metres", trees.near_force == -1)
	_check("reeds and stones each by their own size", ground.water._level_nodes.map(func(n): return n.lod_bias) == [1.0, 0.0, 0.0] and ground.water._stone_nodes.map(func(n): return n.lod_bias) == [1.0, 1.0, 0.0])
	for i in 15:
		land.see_from(Vector3(999, 30, 0), 0.9)
	_check("they follow the camera within a few frames", all[999].node.lod_bias == 1.0 and all[0].node.lod_bias == 0.0)
	all[500].node.free()
	ground.water._level_nodes[0].free()
	all.remove_at(700)
	for i in 15:
		land.see_from(Vector3(500, 300, 0), 0.9)
	_check("from high up all are simple, and one that fell meanwhile does no harm", simple.call() == all.size() - 1)
	var usec := Time.get_ticks_usec()
	for i in 100:
		land.see_from(Vector3(i * 10, 30, 0), 0.9)
	usec = Time.get_ticks_usec() - usec
	_check("a frame costs little: %.2f ms" % (usec / 100000.0), usec / 100000.0 < 2.0)
	land.see_as_before()
	_check("then everything is as the game had it", trees.near_force == 0 and simple.call() == 0 and ground.water._stone_nodes.all(func(n): return n.lod_bias == 0.0))
	trees.near_force = 1
	land.see_from(Vector3.ZERO, 0.9)
	ground.growth._far = true
	ground.free()
	land.see_as_before()
	_check("also when the battlefield is gone, and with what the player had set", trees.near_force == 1)
	print("All good." if _failed == 0 else "%d failed." % _failed)
	quit(1 if _failed else 0)
