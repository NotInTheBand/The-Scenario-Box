extends RefCounted
## Takes a building away that the map has by itself, together with its yard, so that the ground is free as if it had never been
## there: no rubble, no walls, nothing to hide behind. For land.gd, which adds and ruins buildings and works out ways, cover
## and sight anew afterwards.
##
## The game knows its buildings by their number, also between the PCs of a match. So the place in its list stays, as for one
## that has fallen, and everybody has to take the same ones away in the same order.

const TAKEN := &"scenario_box_taken"     # the same in buildings.gd
const NEEDS := {
	"world/arena.gd": ["boxes", "buildings", "frames", "blocks", "halls", "village", "upper_slots", "_no_build", "way", "remove_box",
		"box_indices_in", "building_at", "_recull_planting_within", "style"],
	"world/building.gd": ["free_roof_body", "release_roof_merges", "rebuild_frames"],
	"world/building.gd:Building": ["rect", "centre", "wings", "fallen", "parts", "doors", "windows", "openings", "rooms", "upper_slots",
		"block", "hall", "frame_node", "frame_mats", "chimneys"],
	"world/building_frame.gd": ["owned", "props"],
	"world/village_dress.gd": ["_runs", "_fence_chunks", "_rebuild_fence", "_props", "_prop_chunks", "_rebuild_props", "_chimneys", "smoke"],
}
## Everything a building has put into the scene, whatever it is called.
const PARTS := ["parts", "roof", "roof_parts", "roof_sections", "roof_gables", "shadow_roofs", "inside_parts", "floor_parts", "shadow_floors", "upper_parts", "frame_node"]
const NEAR := 14.0                  # so far from the middle of a yard a house still belongs to it

var field                           # field.gd
var last_yard := []                 # what `take` cleared away last, for `yard_back`


func setup(field_) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## The building an entry of the scenario means, or null. The flat map knows the houses of a village by their yards, and the
## middle of a yard is often beside the house. So `was` counts, too.
func find(at: Vector2, yard: Rect2):
	var arena = field.game().arena
	var house = arena.building_at(Vector3(at.x, 0.0, at.y), 0.0)
	if house != null or not yard.has_area():
		return house
	var best := NEAR
	for b in arena.buildings:
		if b == null or b.fallen:
			continue
		var middle := Vector2(b.centre.x, b.centre.z)
		if yard.grow(0.5).has_point(middle) and middle.distance_to(at) < best:
			best = middle.distance_to(at)
			house = b
	return house


## Gives the ground that has become free.
func take(house, yard := Rect2()) -> Rect2:
	var arena = field.game().arena
	last_yard = []
	var i: int = arena.buildings.find(house)
	var here: Rect2 = house.rect
	for w in house.wings:
		here = here.merge(w)
	var ours := here.grow(0.7)
	# What it stands on the ground with. Its own list first, because a porch or steps may reach further than its walls.
	var gone := {}
	var frame = arena.frames[i]
	if frame != null:
		for id in frame.owned:
			gone[id] = true
	for id in arena.box_indices_in(ours):
		var box: Dictionary = arena.boxes[id]
		if not box.get("dead", false) and not box.get("fence", false) and ours.has_point(Vector2(box.center.x, box.center.z)):
			gone[id] = true
	for id in gone:
		arena.remove_box(id)
	_take_nodes(house, frame)
	if house.block != null and is_instance_valid(house.block):
		# Its place stays, or the blocks behind it get other numbers than on the PC of somebody who joins later. A new list,
		# because the game looks for changes by that.
		var block = house.block
		arena.blocks = arena.blocks.map(func(x): return null if is_same(x, block) else x)
		house.block.queue_free()
	if house.hall != null and is_instance_valid(house.hall):
		_hide(house.hall)               # the game counts these when it tells other PCs of a match, so it stays in the list
	if frame != null:
		arena.frames[i] = null
	var slots := {}
	for s in house.upper_slots:
		slots[s] = true
	if not slots.is_empty():
		arena.upper_slots = arena.upper_slots.filter(func(s) -> bool: return not slots.has(s))
	house.fallen = true
	house.set_meta(TAKEN, true)
	close_up(arena, house)
	for list in [house.wings, house.rooms, house.upper_slots]:
		list.clear()
	house.chimneys = PackedVector3Array()
	for list in [arena._no_build, arena.way.keep if arena.way != null else []]:
		for k in range(list.size() - 1, -1, -1):
			if ours.encloses(list[k]) or yard.has_area() and yard.grow(0.6).encloses(list[k]):
				list.remove_at(k)
	var free := here
	if yard.has_area():
		free = free.merge(yard)
	if arena.village != null and is_instance_valid(arena.village):
		if yard.has_area():
			_clear_yard(arena, yard)
		_no_smoke(arena.village, ours)
	house.rect = Rect2(here.get_center(), Vector2.ZERO)
	arena._recull_planting_within(free.grow(1.0))
	return free


## Windows, doors and shutters are drawn together with those of other houses, and a shut door is something to run into. The game
## takes them out itself for a house that has fallen and has no openings any more.
func close_up(arena, house) -> void:
	for list in [house.doors, house.windows, house.openings]:
		list.clear()
	field.script("world/building.gd").rebuild_frames(arena, house, arena.style)


func _take_nodes(house, frame) -> void:
	var gen: GDScript = field.script("world/building.gd")
	gen.release_roof_merges(house)
	var all := []
	for part in PARTS:
		_gather(house.get(part), all, 0)
	if frame != null:
		_gather(frame.props, all, 0)
	for n in all:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			gen.free_roof_body(n)
			if n.has_meta("prop_body") and is_instance_valid(n.get_meta("prop_body")):
				n.get_meta("prop_body").queue_free()
			n.queue_free()
	for part in PARTS:
		var list = house.get(part)
		if typeof(list) == TYPE_ARRAY:
			list.clear()
		elif typeof(list) == TYPE_OBJECT:
			house.set(part, null)


# Some of the lists hold nodes, others small lists or objects with nodes in them.
func _gather(what, into: Array, deep: int) -> void:
	if what is Array:
		for x in what:
			_gather(x, into, deep + 1)
	elif what is Dictionary and deep < 4:
		for key in what:
			_gather(what[key], into, deep + 1)
	elif typeof(what) == TYPE_OBJECT and is_instance_valid(what) and what is Node3D:
		into.append(what)


# Out of sight, and nothing to run into.
func _hide(node: Node3D) -> void:
	node.visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED
	for body in node.find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = 0
		body.collision_mask = 0


# Fences, sheds, haystacks and woodpiles of a yard. They are drawn together with those of the neighbours, so each is marked as
# down and its part of the village drawn anew.
func _clear_yard(arena, yard: Rect2) -> void:
	var village = arena.village
	var inside := yard.grow(0.6)
	var fences := {}
	for run in village._runs:
		if inside.has_point(run.a) and inside.has_point(run.b):
			last_yard.append({"run": run, "down": run.down.duplicate(), "post_down": run.post_down.duplicate()})
			run.down.fill(1)
			run.post_down.fill(1)
			for x in run.boxes:
				arena.remove_box(x.x)
			run.boxes.clear()
			fences[run.chunk] = true
	for key in fences:
		if village._fence_chunks.has(key):
			village._rebuild_fence(village._fence_chunks[key])
	var props := {}
	for prop in village._props:
		if not prop.down and inside.has_point(prop.c):
			prop.down = true
			prop.finished = true
			arena.remove_box(prop.box)
			prop.box = -1
			last_yard.append({"prop": prop, "layer": prop.body.collision_layer if is_instance_valid(prop.body) else 0})
			if is_instance_valid(prop.body):
				prop.body.collision_layer = 0
			props[prop.chunk] = true
	for key in props:
		if village._prop_chunks.has(key):
			village._rebuild_props(village._prop_chunks[key])


## Shows fences and sheds again that `take` cleared away. For the walk view only: nothing solid comes back, so ways and cover are
## right again when the map is built anew, as before every battle.
func yard_back(yard: Array) -> void:
	var village = field.game().arena.village
	if yard.is_empty() or village == null or not is_instance_valid(village):
		return
	var fences := {}
	var props := {}
	for x in yard:
		if x.has("run"):
			x.run.down = x.down
			x.run.post_down = x.post_down
			fences[x.run.chunk] = true
		else:
			x.prop.down = false
			x.prop.finished = false
			if is_instance_valid(x.prop.body):
				x.prop.body.collision_layer = x.layer
			props[x.prop.chunk] = true
	for key in fences:
		if village._fence_chunks.has(key):
			village._rebuild_fence(village._fence_chunks[key])
	for key in props:
		if village._prop_chunks.has(key):
			village._rebuild_props(village._prop_chunks[key])


## How the map made this very house: `seed`, `look` and `front`. The map's code gives every yard a number, and all that a house
## of a village looks like follows from it. {} if it can't be told, or if the size that comes out isn't that of the house.
func as_made(house) -> Dictionary:
	var arena = field.game().arena
	var village = arena.village
	var maker: GDScript = field.script("world/village_house.gd")
	if village == null or not is_instance_valid(village) or maker == null or not village.has_method("_frame") \
			or not village.get("_seed") is int or typeof(village.get("_v")) != TYPE_OBJECT or not village._v.get("plots") is Array:
		return {}
	var set_back = village.get_script().get_script_constant_map().get("HOUSE_SET")
	if not set_back is Vector2:
		return {}
	var middle: Vector2 = house.rect.get_center()
	var n := 0
	for plot in village._v.plots:
		if plot.square:
			continue
		n += 1
		if plot.block or plot.church or not plot.rect.has_point(middle):
			continue
		var seed_: int = village._seed + 977 * n
		var lies: Array = village._frame(plot)
		var along: float = (middle - lies[0]).dot(lies[1])
		var side := 1 if along < lies[3] * 0.5 else -1
		var look: Dictionary = maker.deal(seed_, lies[3] - 3.4, lies[4] - set_back.x - 3.2, side)
		if look.is_empty():
			return {}
		var size := Vector2(look.w + look.vd, look.d)
		if plot.front.x != 0.0:
			size = Vector2(size.y, size.x)
		if absf(size.x - house.rect.size.x) > 0.3 or absf(size.y - house.rect.size.y) > 0.3:
			return {}
		maker.orient(look, lies[1], lies[2])
		return {"seed": seed_, "look": look, "front": plot.front, "floors": 0}
	return {}


# The smoke of all chimneys is one thing, so it is lit anew without this one.
func _no_smoke(village, where: Rect2) -> void:
	var left := PackedVector3Array()
	for p in village._chimneys:
		if not where.has_point(Vector2(p.x, p.z)):
			left.append(p)
	if left.size() == village._chimneys.size():
		return
	village._chimneys = left
	var smoke = village.smoke
	var wind = _wind()
	if not is_instance_valid(smoke) or not smoke.has_method("light") or wind == null:
		return                          # better smoke from nowhere than none over the whole village
	var again: Node = smoke.get_script().new()
	village.remove_child(smoke)
	smoke.queue_free()
	village.smoke = again
	village.add_child(again)
	again.light(left, wind)


# Its file isn't known, only its name.
func _wind():
	for entry in ProjectSettings.get_global_class_list():
		if entry["class"] == "Weather":
			var weather = ResourceLoader.load(entry.path)
			return weather.get("wind") if weather is GDScript else null
	return null
