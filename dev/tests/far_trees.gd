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
	var _near := false
	var _near_of := {}


class Water extends Node3D:
	var _level_nodes := []
	var _stone_nodes := []
	var _far_plants := false
	var _far_stones := true


class Patch extends RefCounted:
	var node: MultiMeshInstance3D
	var originals := PackedInt32Array()


class Game extends Node:
	var arena


class Field extends RefCounted:
	var the_game
	func game() -> Node: return the_game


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
	var field := Field.new()
	field.the_game = Game.new()
	root.add_child(field.the_game)
	var land = load("res://scenario_box/game/land.gd").new()
	land.setup(field, null)
	land.see_from(Vector3.ZERO, 0.9)
	_check("without a battlefield nothing happens", land._plants_of == null)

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
	_check("a frame costs little: %.2f ms" % (usec / 100000.0), usec / 100000.0 < 2.0 * maxf(load("res://dev/tests/pace.gd").slowness(), 1.0))
	land.see_as_before()
	_check("then everything is as the game had it", simple.call() == 0 and ground.water._stone_nodes.all(func(n): return n.lod_bias == 0.0))
	_models(land, ground)
	ground.free()
	land.see_as_before()
	_check("also when the battlefield is gone", land._plants.is_empty())
	print("All good." if _failed == 0 else "%d failed." % _failed)
	quit(1 if _failed else 0)


# In winter the game has a model of each tree beside its picture. A patch holds the numbers of its trees.
func _models(land, ground: Ground) -> void:
	var growth: Growth = ground.growth
	var models := []
	var patches := []
	for i in 40:
		var one := Patch.new()
		one.node = _patch(Vector3(i * 10, 0, 0), growth)
		one.originals = PackedInt32Array([i * 2, i * 2 + 1])
		patches.append(one)
		for k in 2:
			models.append(MeshInstance3D.new())
			growth.add_child(models[-1])
	models[1].visible = false       # it has fallen
	models[79].free()
	models[79] = null
	growth._nodes["snowy"] = patches
	growth._near_of = {"snowy": models}
	var seen := func(): return models.filter(func(m): return m != null and m.layers != 0).size()
	var only := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var both := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	land.see_from(Vector3(0, 30, 0), 0.9)
	_check("while the game shows no models, they are left alone", seen.call() == 79 and patches.all(func(x): return x.node.cast_shadow == both))
	growth._near = true             # the game takes our look for a near one
	for x in patches:
		x.node.cast_shadow = only
	land.see_from(Vector3(0, 10, 0), 0.9)
	_check("then only the near ones stay, at once: %d of 79" % seen.call(), seen.call() == 8)
	_check("each far one is its picture instead", patches[39].node.cast_shadow == both and patches[0].node.cast_shadow == only)
	_check("a fallen tree stays hidden", not models[1].visible)
	for i in 40:
		land.see_from(Vector3(200, 150, 0), 0.9, 85.0)
	_check("straight down, more of them are models: %d" % seen.call(), seen.call() > 8 and seen.call() < 79)
	land.see_as_before()
	_check("back in the game's own picture all are as it had them", seen.call() == 79 and patches.all(func(x): return x.node.cast_shadow == only))
	land.see_from(Vector3(0, 30, 0), 0.9)
	growth._near = false
	land.see_as_before()
	_check("also if it had none by then", seen.call() == 79 and patches.all(func(x): return x.node.cast_shadow == both))
	land.see_from(Vector3(0, 30, 0), 0.9)
