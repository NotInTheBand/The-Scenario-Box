extends RefCounted
## Trees, hedges, walls, fences, cars and the like, for land.gd. What stands in the way of men, vehicles and bullets goes into
## the game's own list of solid things, so ways, cover and sight know it once land.gd has them worked out anew. Trees and
## cars are the game's own pictures and models, chosen by season. Walls, fences and crates are plain shapes of ours.
##
## If an update took something away that this needs, only these things are off. Everything else on the land is still built.

const NEEDS := {
	"world/arena.gd": ["boxes", "half", "style", "water", "props", "_no_build", "add_box", "add_decor", "attach_skin", "remove_box", "growth", "skin", "_recull_planting_within", "building_at", "wall_material"],
	"world/water.gd": ["rect_dry"],
	"world/terrain_props.gd": ["style", "_arena", "render_only", "_rng", "_placed", "_put", "_cat", "_hedge_trees", "_hedge_under", "_build_multimesh", "_imp_set", "_cleared", "clear_within", "_trees_in"],
	"world/ground_style.gd": ["cull_shrubs_within", "cull_shrubs_flush"],
	"world/street_props.gd": ["_arena", "hulls", "model_size", "_place_vehicle", "_make_materials"],
	"world/trench.gd": ["runs"],
	"world/trench_runs.gd": ["sdf"],
}
const PIECE := 3.0                  # a wall is built in pieces this long, so that a shell takes only one of them
const STEP := 1.0                   # and one that runs askew in shorter ones, because solid things stand square to the map
const STRAIGHT := 0.03              # this far askew (as a share) still counts as square
const THICK := {"stone_wall": 0.5, "fence": 0.12}
const HEDGE_STEP := 1.3
const NO_ROOM := "There is no room here. A building, a trench, water or the edge of the map is in the way."
const TOO_MUCH := "There is too much of this on the map already."
const PARTLY := "Part of this is left out, because something is in the way."

var field                           # field.gd
var map_data                        # format/map_data.gd

var plants_anew := func(arena, r: Rect2) -> void: arena._recull_planting_within(r)      # land.gd puts its own here, which knows roads that were only just drawn

var _missing = null
var _plants := {}                   # what is planted: number -> {"kind", "entry", "at": spots}
var _next := 0
var _grove                          # the node that shows all of them
var _changed := false
var _mine := {}                     # numbers of solid things that are ours
var _cleared := []                  # notes of the clearings
var _laid := {}                     # number -> how many metres of wall, fence or hedge, for all that stands
var _cars                           # the game's own maker of parked cars, or one of ours if this map has none
var _colours := {}


func setup(field_, map_data_) -> void:
	field = field_
	map_data = map_data_


func missing() -> Array:
	if _missing == null:
		_missing = field.missing(NEEDS, {}, [])
		var cars: GDScript = field.script("world/street_props.gd")
		for n in ["CAR_MODELS", "BURNT_TINT"]:
			if cars != null and not cars.get_script_constant_map().has(n):
				_missing.append("world/street_props.gd: " + n)
	return _missing


## Builds one. `b` is its note in land.gd. Gives why it couldn't be done, or "".
func lay(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	if not missing().is_empty():
		return "The game has changed, so this can't be built until The Scenario Box is updated."
	b.solid = []
	b.nodes = []
	b.lift = take
	var long := _metres(entry)
	if not _has_room(entry, long):
		return TOO_MUCH
	var why := _build(b, entry, height)
	if why == "":
		_next += 1
		b.laid = _next
		_laid[_next] = long
	return why


func _metres(entry: Dictionary) -> float:
	return map_data.length_of(map_data.points_of("props", entry)) if map_data.shape_of("props", entry) == "line" else 0.0


# The checker has the same limits, but the walk view shows scenarios that it hasn't accepted, and a stranger's file may not keep the
# game busy for ever.
func _has_room(entry: Dictionary, long: float) -> bool:
	var most: Dictionary = map_data.limits
	return _laid.size() < int(most.props) and long <= most.line_metres and _laid.values().reduce(func(sum: float, x: float) -> float: return sum + x, long) <= most.props_metres \
		and (entry.kind != "clearing" or _cleared.size() < int(most.clearings))


func _build(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	match str(entry.kind):
		"tree", "bush", "hedge":
			return _plant(b, entry, height)
		"clearing":
			return _clear(b, entry)
		"bale":
			return _bale(b, entry, height)
		"car", "truck":
			return _car(b, entry, height)
		"crates":
			return _crates(b, entry, height)
	return _wall(b, entry, height)


## Whether nothing solid of it was shot or driven away.
func is_whole(b: Dictionary) -> bool:
	var boxes: Array = field.game().arena.boxes
	return b.solid.all(func(i: int) -> bool: return i < boxes.size() and not boxes[i].get("dead", false))


func take(b: Dictionary) -> bool:
	var arena = field.game().arena
	for i in b.solid:
		arena.remove_box(i)
		_mine.erase(i)
	if b.has("strips"):
		_grow_again(b)
	for n in b.nodes:
		if is_instance_valid(n):
			n.queue_free()
	if b.has("rect"):
		arena._no_build.erase(b.rect)
		if is_instance_valid(_cars):
			_cars.hulls.erase(b.rect)
	_laid.erase(b.get("laid"))
	if _plants.erase(b.get("plant")):
		_changed = true
	return true


## New ground: nothing of ours is there any more.
func forget() -> void:
	_plants = {}
	_mine = {}
	_cleared = []
	_laid = {}
	_changed = false
	_grove = null
	_cars = null


# Whether something solid can stand here.
func _is_free(r: Rect2) -> bool:
	var arena = field.game().arena
	var edge: float = arena.half - 3.0
	if not Rect2(-edge, -edge, edge * 2.0, edge * 2.0).encloses(r) or arena.water != null and not arena.water.rect_dry(r, 0.3):
		return false
	for p in [r.get_center(), r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
		if arena.building_at(Vector3(p.x, 0.0, p.y), 0.0) != null or field.game().trench.runs.sdf(p.x, p.y) < 0.4:
			return false
	return true


## Why it doesn't fit here, or "". Of a line some part has to fit.
func fits(entry: Dictionary) -> String:
	if not missing().is_empty() or entry.get("kind") == "clearing":
		return ""
	var points: PackedVector2Array = map_data.points_of("props", entry)
	return "" if Array(points).any(func(p: Vector2) -> bool: return _is_free(Rect2(p - Vector2(0.5, 0.5), Vector2.ONE))) else NO_ROOM


func _add(b: Dictionary, at: Vector3, size: Vector3, how: Dictionary) -> int:
	var id: int = field.game().arena.add_box(at, size, null, how.merged({"dress": false}))
	if id >= 0:
		b.solid.append(id)
		_mine[id] = true
	return id


# --- What grows, and hay. All of it is one node of the game's own kind, made anew when something changes.

func _plant(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	var spots := PackedVector2Array()
	var line: PackedVector2Array = map_data.points_of("props", entry)
	if entry.kind == "hedge":
		var dice := _dice(entry)
		for p in _along(line, HEDGE_STEP):
			spots.append(p + Vector2(dice.randf_range(-0.3, 0.3), dice.randf_range(-0.3, 0.3)))
	else:
		spots = line
	var free := Array(spots).filter(func(p: Vector2) -> bool: return _is_free(Rect2(p - Vector2(0.4, 0.4), Vector2(0.8, 0.8))))
	if free.is_empty():
		return NO_ROOM
	if free.size() < spots.size():
		b.why = PARTLY
	_keep(b, entry, free.map(func(p: Vector2) -> Vector3: return Vector3(p.x, height.call(p), p.y)))
	if entry.kind == "tree":
		# The trunk. It is told apart from a wall: men may stand behind it, but it doesn't hide them.
		var id := _add(b, _plants[b.plant].at[0], Vector3(0.6, 3.0, 0.6), {"slots": false, "sight": false, "fixed": true})
		if id >= 0:
			field.game().arena.boxes[id]["tree_box"] = true
	return ""


func _bale(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	var p: Vector2 = map_data.middle_of("props", entry)
	if not _is_free(Rect2(p - Vector2(0.7, 0.7), Vector2(1.4, 1.4))):
		return NO_ROOM
	var at := Vector3(p.x, height.call(p), p.y)
	at.y = _under(p, Vector2(1.4, 1.4), height).x
	_add(b, at, Vector3(1.4, 1.45, 1.4), {"sight": false})
	_keep(b, entry, [at])
	return ""


func _keep(b: Dictionary, entry: Dictionary, spots: Array) -> void:
	_next += 1
	b.plant = _next
	_plants[_next] = {"kind": str(entry.kind), "entry": entry, "at": spots}
	_changed = true


## Shows what was planted since the last time. Call it once after everything is built.
func finish() -> void:
	# A house that was taken away or a filled trench lets the plants there grow again, so clearings are cleared once more.
	for b in _cleared:
		_clear_again(b)
	if not _cleared.is_empty() and field.game().arena.skin != null:
		field.game().arena.skin.cull_shrubs_flush()
	if not _changed:
		return
	_changed = false
	if is_instance_valid(_grove):
		_grove.queue_free()
	_grove = null
	if _plants.is_empty():
		return
	var arena = field.game().arena
	_grove = field.script("world/terrain_props.gd").new()
	_grove.name = "BoxPlants"
	_grove.style = arena.style
	_grove._arena = arena
	_grove.render_only = true              # only pictures: what is solid about them is ours
	arena.add_child(_grove)
	var known: Dictionary = _grove._cat()
	var trees: Array = _grove._hedge_trees().filter(func(id: StringName) -> bool: return known.has(id))
	var bushes: Array = _grove._hedge_under().filter(func(id: StringName) -> bool: return known.has(id))
	for plant in _plants.values():
		var dice := _dice(plant.entry)
		_grove._rng.seed = dice.seed
		for at in plant.at:
			if plant.kind == "bale":
				if known.has(&"bale") and not _grove._imp_set("bale").is_empty():
					_grove._put(&"bale", at, 1.0)
				else:
					_roll_of_hay(at, dice)
			elif plant.kind == "tree" and not trees.is_empty():
				var id: StringName = trees[dice.randi() % trees.size()]
				_grove._put(id, at, clampf(float(plant.entry.get("tall", 8.0)), 3.0, 14.0) / maxf(float(known[id].fit_m), 0.5))
			elif plant.kind != "tree" and not bushes.is_empty():
				var id: StringName = bushes[dice.randi() % bushes.size()]
				_grove._put(id, at, dice.randf_range(0.85, 1.2) * clampf(1.6 / maxf(float(known[id].fit_m), 0.3), 0.6, 2.0))
	for id in _grove._placed:
		_grove._build_multimesh(id)


# --- Ground without the plants that the map has by itself. The game's own way for this takes only squares, so the area is
# cut into strips. Trees are kept in mind, so that they stand again when a maker takes the clearing back.

const STRIP := 2.0
const MOST_STRIPS := 80
const HAY := Vector2(1.4, 1.45)             # how wide and high the map's bales are, before their own size


func _clear(b: Dictionary, entry: Dictionary) -> String:
	var outline: PackedVector2Array = map_data.points_of("props", entry)
	if outline.size() < 3:
		return NO_ROOM
	if field.game().arena.growth == null:
		b.why = "Nothing grows on this map."
	b.strips = _strips(outline)
	b.trees = []
	b.hay = []
	_cleared.append(b)
	return ""


static func _strips(outline: PackedVector2Array) -> Array:
	var all := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		all = all.expand(p)
	var high := maxf(STRIP, all.size.y / MOST_STRIPS)
	var out := []
	for i in maxi(1, ceili(all.size.y / high)):
		var y := all.position.y + (i + 0.5) * high
		var cuts := []
		for k in outline.size():
			var p := outline[k]
			var q := outline[(k + 1) % outline.size()]
			if (p.y <= y) != (q.y <= y):
				cuts.append(lerpf(p.x, q.x, (y - p.y) / (q.y - p.y)))
		cuts.sort()
		for k in range(0, cuts.size() - 1, 2):
			out.append(Rect2(cuts[k], y - high * 0.5, cuts[k + 1] - cuts[k], high))
	return out


func _clear_again(b: Dictionary) -> void:
	var arena = field.game().arena
	for r: Rect2 in b.strips:
		if arena.growth != null:
			for t: Dictionary in arena.growth._trees_in(Vector3(r.get_center().x, 0.0, r.get_center().y), r.size.length() * 0.5):
				if not t.down and r.has_point(Vector2(t.at.x, t.at.z)):
					b.trees.append([t, _solid_of(int(t.get("box", -1)))])
			arena.growth._cleared.erase(r)
			arena.growth.clear_within(r)
		if arena.skin != null:
			arena.skin.cull_shrubs_within(r, func(_p: Vector3) -> bool: return true)
	# The map's own bales are solid without being trees.
	for i in arena.boxes.size():
		var box: Dictionary = arena.boxes[i]
		if box.get("dead", false) or _mine.has(i) or absf(box.size.x - box.size.z) > 0.001 or absf(box.size.y / HAY.y - box.size.x / HAY.x) > 0.001 or absf(box.size.x - HAY.x) > 0.15:
			continue
		var at := Vector2(box.center.x, box.center.z)
		if b.strips.any(func(r: Rect2) -> bool: return r.has_point(at)):
			b.hay.append(_solid_of(i))
			arena.remove_box(i)


func _solid_of(i: int) -> Dictionary:
	var boxes: Array = field.game().arena.boxes
	return boxes[i].duplicate() if i >= 0 and i < boxes.size() and not boxes[i].get("dead", false) else {}


func _grow_again(b: Dictionary) -> void:
	_cleared.erase(b)
	var arena = field.game().arena
	var all := Rect2()
	for r: Rect2 in b.strips:
		all = all.merge(r) if all.has_area() else r
		if arena.growth != null:
			arena.growth._cleared.erase(r)
	for kept in b.trees:
		kept[0].down = false
		if not kept[1].is_empty():
			var how := {"dress": false, "slots": kept[1].has("tree"), "sight": false}
			if kept[0].has("shape"):
				how["body"] = false
			var id: int = arena.add_box(kept[1].center, kept[1].size, null, how)
			kept[0].box = id
			for n in ["tree", "tree_box", "shape"]:
				if id >= 0 and kept[1].has(n):
					arena.boxes[id][n] = kept[1][n]
	for box in b.hay:
		arena.add_box(box.center, box.size, null, {"dress": false, "slots": false, "sight": false})
	if all.has_area():
		plants_anew.call(arena, all)


func _roll_of_hay(at: Vector3, dice: RandomNumberGenerator) -> void:
	var made := MeshInstance3D.new()
	var roll := CylinderMesh.new()
	roll.top_radius = 0.72
	roll.bottom_radius = 0.72
	roll.height = 1.3
	made.mesh = roll
	made.material_override = _colour("hay", Color("a8935a"))
	made.transform = Transform3D(Basis(Vector3.UP, dice.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0.0, 0.7, 0.0))
	_grove.add_child(made)


# --- Cars

func _car(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	var arena = field.game().arena
	var p: Vector2 = map_data.middle_of("props", entry)
	if not is_instance_valid(_cars):
		_cars = arena.props
	if not is_instance_valid(_cars):
		_cars = field.script("world/street_props.gd").new()
		_cars.name = "BoxCars"
		_cars._arena = arena
		_cars._make_materials()
		arena.add_child(_cars)
	var could: Array = _cars.CAR_MODELS.filter(func(m: Dictionary) -> bool: return m.lorry == (entry.kind == "truck"))
	if could.is_empty():
		return "The game has changed, so this can't be built until The Scenario Box is updated."
	var dice := _dice(entry)
	var model: Dictionary = could[dice.randi() % could.size()]
	var facing: int = posmod(roundi(map_data.facing_of(entry) / 90.0), 4)          # north, east, south, west
	var along_x := facing % 2 == 1
	var size: Vector2 = _cars.model_size(model)
	if not along_x:
		size = Vector2(size.y, size.x)
	if not _is_free(Rect2(p - size * 0.5, size)):
		return NO_ROOM
	var made: Dictionary = _cars._place_vehicle(model, p, along_x, PI * 0.5 - facing * PI * 0.5, _cars.BURNT_TINT if entry.get("burnt") == true else Color.WHITE, true, false)
	if made.is_empty():
		return "The game couldn't put this here."
	b.solid.append(made.box)
	b.nodes = [made.node, made.upper].filter(is_instance_valid)
	b.rect = made.rect
	# The game's own cars all stand on the plain. On high ground this one goes up, with what stops bullets, and leans with a slope.
	var y: float = height.call(p)
	var under := _under(p, size, height)
	if absf(y) > 0.02 or under.y - under.x > 0.02:
		var lean := _leaning(p, size, height)
		for n: Node3D in b.nodes:
			n.transform = Transform3D(lean, Vector3(p.x, y, p.y)) * Transform3D(Basis.IDENTITY, -Vector3(p.x, 0.0, p.y)) * n.transform
		var hull: Vector3 = arena.boxes[made.box].size
		arena.remove_box(made.box)
		b.solid = []
		if _add(b, Vector3(p.x, under.x, p.y), hull + Vector3(0.0, y - under.x, 0.0), {}) < 0:
			take(b)
			return "The game couldn't put this here."
	return ""


# --- Walls, fences and crates

func _wall(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	var arena = field.game().arena
	var line: PackedVector2Array = map_data.points_of("props", entry)
	var stone: bool = entry.kind == "stone_wall"
	var tall := clampf(float(entry.get("tall", 1.1 if stone else 1.7)), 0.8, 2.5)
	var thick: float = THICK[entry.kind]
	var look: Material = arena.wall_material(3) if stone else _colour("boards", Color("6d5a45"))
	if look == null:
		look = _colour("stone", Color("8b857a"))
	var all := 0
	for i in range(1, line.size()):
		var way := line[i] - line[i - 1]
		var long := way.length()
		if long < 0.3:
			continue
		way /= long
		var square := minf(absf(way.x), absf(way.y)) < STRAIGHT
		var count := maxi(1, ceili(long / (PIECE if square else STEP)))
		var piece := long / count
		for k in count:
			all += 1
			var p := line[i - 1] + way * piece * (k + 0.5)
			# What is solid stands square to the map. What one sees runs along the line.
			var size := Vector2(absf(way.x), absf(way.y)) * piece + Vector2(thick, thick) * (Vector2(absf(way.y), absf(way.x)) if square else Vector2.ONE)
			if not _is_free(Rect2(p - size * 0.5, size)):
				continue
			# On a slope each piece goes up with the ground, and what is solid reaches down to its lower end.
			var ends := Vector2(height.call(p - way * piece * 0.5), height.call(p + way * piece * 0.5))
			var y := (ends.x + ends.y) * 0.5
			var low := minf(ends.x, ends.y)
			var id := _add(b, Vector3(p.x, low, p.y), Vector3(size.x, tall + y - low, size.y), {"rammable": true})
			if id < 0:
				continue
			var turned := Basis(Vector3.UP, -way.angle())
			turned.x.y = (ends.y - ends.x) / piece
			var seen: MeshInstance3D = arena.add_decor(Vector3(p.x, y + tall * 0.5, p.y), Vector3(piece + (thick if stone else 0.02), tall, thick), look, turned)
			arena.attach_skin(id, seen, Vector3.ZERO)
			b.nodes.append(seen)
	if b.solid.is_empty():
		return NO_ROOM
	if b.solid.size() < all:
		b.why = PARTLY
	return ""


func _crates(b: Dictionary, entry: Dictionary, height: Callable) -> String:
	var arena = field.game().arena
	var p: Vector2 = map_data.middle_of("props", entry)
	var size := Vector2(2.1, 1.1)
	if not _is_free(Rect2(p - size * 0.5, size)):
		return NO_ROOM
	var at := Vector3(p.x, _under(p, size, height).x, p.y)
	var id := _add(b, at, Vector3(size.x, 1.15, size.y), {"rammable": true})
	if id < 0:
		return NO_ROOM
	var dice := _dice(entry)
	var top := dice.randf_range(-0.45, 0.45)
	for crate in [Vector3(-0.53, 0.5, 0.0), Vector3(0.53, 0.5, 0.0), Vector3(top, 1.4, 0.0)]:
		var side := 1.0 if crate.y < 1.0 else 0.8
		var seen: MeshInstance3D = arena.add_decor(at + crate, Vector3.ONE * side, _colour("crate", Color("7a6440")), Basis(Vector3.UP, dice.randf_range(-0.08, 0.08)))
		arena.attach_skin(id, seen, Vector3.ZERO)
		b.nodes.append(seen)
	return ""


# --- Small helpers

# How low and how high the ground is under something of this size.
static func _under(p: Vector2, size: Vector2, height: Callable) -> Vector2:
	var out := Vector2(height.call(p), height.call(p))
	for corner in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
		var y: float = height.call(p + corner * size)
		out = Vector2(minf(out.x, y), maxf(out.y, y))
	return out


# How something of this size leans on the ground there.
static func _leaning(p: Vector2, size: Vector2, height: Callable) -> Basis:
	var x := Vector2(size.x * 0.5, 0.0)
	var z := Vector2(0.0, size.y * 0.5)
	var up := Vector3((height.call(p - x) - height.call(p + x)) / size.x, 1.0, (height.call(p - z) - height.call(p + z)) / size.y).normalized()
	return Basis(Quaternion(Vector3.UP, up))


static func _dice(entry: Dictionary) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = int(entry.get("seed", 1))
	return dice


static func _along(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var left := 0.0
	for i in range(1, line.size()):
		var long := line[i - 1].distance_to(line[i])
		while left <= long and long > 0.0:
			out.append(line[i - 1].lerp(line[i], left / long))
			left += step
		left -= long
	return out


func _colour(which: String, colour: Color) -> Material:
	if not _colours.has(which):
		var made := StandardMaterial3D.new()
		made.albedo_color = colour
		made.roughness = 0.9
		_colours[which] = made
	return _colours[which]
