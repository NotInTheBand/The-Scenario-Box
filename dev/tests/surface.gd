extends SceneTree
## Tests what the trees of a standing map do when hills change under them (scenario_box/game/surface.gd), with a made-up map:
##   godot --headless --no-header --path . --script dev/tests/surface.gd

var bad := 0


class Growth extends Node3D:
	var _all := {}
	var _nodes := {}
	var _near_of := {}
	var _dirty := {}
	var _standing: Array[Dictionary] = []
	var seen := {}                # number of a tree -> whether it is shown
	func recull_within(area: Rect2, keep: Callable) -> void:
		for i in int(_all.oak.size() / 16.0):
			var p := Vector3(_all.oak[i * 16 + 3], _all.oak[i * 16 + 7], _all.oak[i * 16 + 11])
			if area.has_point(Vector2(p.x, p.z)):
				seen[i] = keep.call(p)
	func flush() -> void:
		_dirty.clear()


class Shrubs extends Node3D:
	func shrubs_culled() -> bool:
		return false
	func cull_shrubs_flush() -> void:
		pass


class Arena extends Node3D:
	var growth := Growth.new()
	var skin := Shrubs.new()
	func _planting_ready() -> bool:
		return false


func _init() -> void:
	quit(2)
	var words: Dictionary = load("res://scenario_box/format/reader.gd").read_words("res://scenario_box/format/words.json")
	var data = load("res://scenario_box/format/map_data.gd").new()
	data.setup(words)
	var arena := Arena.new()
	root.add_child(arena)
	var spots := [Vector2(0, 0), Vector2(20, 0), Vector2(60, 0), Vector2(300, 0)]      # in the wood, in the wood, alone, far away
	var rows := PackedFloat32Array()
	var near := []
	for i in spots.size():
		var row := PackedFloat32Array()
		row.resize(16)
		row[3] = spots[i].x
		row[7] = -0.02 - i * 0.01
		row[11] = spots[i].y
		rows.append_array(row)
		near.append(Node3D.new() if i == 1 else null)
		var shape := CollisionShape3D.new()
		shape.position = Vector3(spots[i].x, 2, spots[i].y)
		arena.add_child(shape)
		arena.growth._standing.append({"id": "oak", "at": Vector3(spots[i].x, 0, spots[i].y), "shape": shape})
	arena.add_child(near[1])
	arena.growth._all["oak"] = rows
	arena.growth._near_of["oak"] = near
	var patch := MultiMeshInstance3D.new()
	patch.custom_aabb = AABB(Vector3(-10, 0, -10), Vector3(400, 9, 20))
	arena.add_child(patch)
	arena.growth._nodes["oak"] = [{"node": patch}]

	var high := [0.0]
	var on = load("res://scenario_box/game/surface.gd").new()
	on.map_data = data
	on.height = func(p: Vector2) -> float: return high[0] if p.x < 200.0 else 0.0
	on._arena = arena
	on._able = ["country.woods"]
	on._now = {"country.woods": {"country.woods.w": {"outline": [[-30, -30], [30, -30], [30, 30], [-30, 30]], "density": 80}}}

	on.after_hills()
	_ok("nothing happens to trees that nobody has looked at", arena.growth._all.oak == rows)
	for step in [12.0, 5.0]:
		on.before_hills()
		high[0] = step
		on.after_hills()
		var now: PackedFloat32Array = arena.growth._all.oak
		_ok("the wood stands on the hill of %d m" % step, is_equal_approx(now[7], step - 0.02) and is_equal_approx(now[16 + 7], step - 0.03))
		_ok("with the trees near by, and what a man bumps into", is_equal_approx(near[1].position.y, step) and is_equal_approx(arena.growth._standing[0].shape.position.y, step + 2.0) \
			and is_equal_approx(arena.growth._standing[0].at.y, step))
		_ok("a tree outside of a wood is gone there, as it will be on the built map", arena.growth.seen == {0: true, 1: true, 2: false})
		_ok("one beside the hill stays as it was", is_equal_approx(now[3 * 16 + 7], rows[3 * 16 + 7]) and arena.growth._standing[3].shape.position.y == 2.0)
	_ok("what stands high is still seen", patch.custom_aabb.size.y > 21.0 and patch.custom_aabb.size.y < 100.0)
	high[0] = 0.0
	on.after_hills()
	var back: PackedFloat32Array = arena.growth._all.oak
	_ok("without hills all is as it was", range(back.size()).all(func(i: int) -> bool: return is_equal_approx(back[i], rows[i])) and arena.growth.seen == {0: true, 1: true, 2: true} \
		and is_zero_approx(near[1].position.y) and arena.growth._standing[1].shape.position.y == 2.0)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func _ok(what: String, good: bool) -> void:
	print(("ok   " if good else "FAIL ") + what)
	bad += int(not good)
