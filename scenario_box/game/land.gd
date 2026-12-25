extends RefCounted
## Everything a scenario changes on a map that already stands: digs trenches, lays wire and mines, puts up
## guns, walls and buildings, brings buildings down, marks craters. And takes them away again for the walk view.
## The entries are those of docs/map.md. Only this file calls the game for them; after an update, `missing`
## says what is no longer there. A thing that can't be built is left out, with the reason, and the rest goes on.

const LAYERS := ["changes", "buildings", "props", "works", "craters"]     # in the order in which they are built
## Trenches come before what stands in or beside them.
const WORKS := ["trench", "comm_trench", "sap", "dugout", "foxhole", "ditch", "wall", "tank_traps", "wire", "mines", "sandbags", "gun_nest", "net"]
const DUG := {"trench": "FIRE", "comm_trench": "COMMS", "sap": "SAP", "foxhole": "PIT", "dugout": "DUGOUT"}
const STYLES := {"zigzag": "zigzag", "bays": "bays"}      # everything else is dug as it was drawn
const LAID := {"wire": "wire", "tank_traps": "traps", "net": "net", "ditch": ""}     # our word: the game's, "" is looked up
const ON_TRENCH := ["sandbags", "gun_nest", "net"]     # laid anew when a trench near them changes
const GRID := 3.6                # mines, walls and guns stand on this grid
const SMALL := Vector2(10, 9)    # a house below this is one of the small village houses
const MOST_POINTS := 64
const SLICE := 40                # milliseconds of building at a time while somebody watches
const FLOOR := 2.8               # height of one floor, near enough for choosing a building with the mouse

const NEEDS := {
	"core/game.gd": ["trench", "walls", "nests", "terrain_batch", "_terrain_owed", "collapse_fx"],
	"modes/campaign_build.gd": ["timing", "slicing"],
	"world/trench.gd": ["runs", "strokes", "lines", "mines", "nests", "parapets", "plan_stroke", "dig_strokes_now", "blocked_at",
		"line_handler", "lay_line_now", "remove_line_sections", "line_crowds", "cell_of", "centre_of", "place_mine", "rebuild",
		"can_place_nest", "plan_job", "finish_works", "remove_nest", "stake_sandbags", "parapet_near", "_cut_stroke_ground"],
	"world/trench.gd:Stroke": ["line", "ri"],
	"world/trench.gd:Line": ["laid"],
	"world/trench_runs.gd": ["sdf", "remove_run"],
	"world/trench_brush.gd": ["make", "ok_stretches", "pit_ring", "dugout_box", "style_named", "length_of", "resample", "dense", "ok_runs"],
	"world/wall_net.gd": ["can_place", "raise_wall", "demolish", "has"],
	"world/wire_line.gd": ["layout", "check"],
	"world/trap_line.gd": ["layout", "check"],
	"world/net_line.gd": ["layout", "check"],
	"world/ditch_line.gd": [],
	"world/sandbag_parapet.gd": ["release"],
	"world/arena.gd": ["boxes", "buildings", "frames", "blocks", "craters", "half", "next_house_look", "_no_build", "way", "upper_slots",
		"_spawn_building", "raise_block", "fit_refusal", "ground_free", "building_at", "box_indices_in", "remove_box", "index_now",
		"_recull_planting_within"],
	"world/building.gd:Building": ["centre", "rect", "fallen", "wings", "upper_slots", "is_church", "is_barn"],
	"world/panel_block.gd": ["building", "layout", "storeys", "damage"],
	"world/panel_layout.gd": ["sections"],
	"world/way_field.gd": ["keep"],
	"world/village_house.gd": ["deal", "orient"],
	"world/building_frame.gd": ["state"],
	"world/panel_damage.gd": ["fall_now"],
	"world/crater_field.gd": ["stamp", "clear_all"],
	"world/gen_ruins.gd": ["scar"],
}
## What only looking around needs.
const LOOK_NEEDS := {"world/terraces.gd": ["y_at", "ray_ground"], "core/game.gd": ["camera", "look_at_ground", "set_showcase_view", "_cam_yaw"]}
const GAME_NEEDS := ["rebuild_terrain", "rebuild_terrain_owed", "_collapse_building"]
## What else only a match with others needs. Without it, those who join don't see changed houses.
const MATCH_NEEDS := {"core/net_works.gd": ["of", "quiet"], "world/panel_block.gd": ["chunk_index", "cell"]}
const VALUES := {
	"world/front_works.gd": {"Kind": ["FIRE", "COMMS", "SAP", "PIT", "DUGOUT"]},
	"world/building_frame.gd": {"State": ["FALLEN"]},
}

const MOST_PARTS := 60              # in which one building falls
const MOST_AGAIN := 40              # houses of the map taken back at once. For more, building the map anew is quicker
const LATER := "This shows only after the map is built again."

var field                        # field.gd: the way to the game
var map_data                     # format/map_data.gd
var houses                       # houses.gd: takes the map's own away
var props                        # props.gd: trees, fences, cars and the like

var surface                      # surface.gd for the walk view, or null: roads and woods that change while they are drawn

var _teams := {}                 # side -> team
var _match_ = null               # whether MATCH_NEEDS are there, null until somebody asks
var _arena                       # the ground that `_built` belongs to
var _built := {}                 # id -> {entry, state, why} and what came of it, see the _lay_... functions
var _owed := []                  # what was in `_built` of houses of the map that should stand again, but have no room
var _followed := Vector3.INF     # where the game's camera was sent last: x, z and how wide
var _followed_yaw := 0.0
var _game_was := {}              # what was switched in the game while we build


func setup(field_, map_data_, houses_ = null, props_ = null) -> void:
	field = field_
	map_data = map_data_
	houses = houses_
	if houses != null:
		houses.setup(field)
	props = props_
	if props != null:
		props.setup(field, map_data)
		props.plants_anew = _plants_anew


func missing() -> Array:
	return field.missing(NEEDS, VALUES, GAME_NEEDS) + (houses.missing() if houses != null else ["game/houses.gd"])


## The same for trees, walls and cars. Without these the rest is still built.
func missing_things() -> Array:
	return props.missing() if props != null else []


func missing_bridges() -> Array:
	return props.missing_crossings() if props != null else []


func missing_for_looking() -> Array:
	return field.missing(LOOK_NEEDS, {}, [])


## Whether a scenario changes anything here, so that `missing` matters for it.
static func has_work(map: Dictionary) -> bool:
	return LAYERS.any(func(layer): return map.get(layer) is Dictionary and not map[layer].is_empty())


# --- All of it ---------------------------------------------------------------------------------

## Builds everything of this map, or what is no longer there after the field was cleared. `each` is told the
## share that is done. Gives what came of each thing: [{"id", "state", "why"}].
func lay(map: Dictionary, teams: Dictionary, each := Callable()) -> Array:
	_teams = teams
	_look_at_ground()
	var all := []
	for layer in LAYERS:
		if map.get(layer) is Dictionary:
			for n in map[layer]:
				all.append([layer + "." + n, map[layer][n], all.size()])
	if all.is_empty():
		return []
	# The same order on every computer, also where some of it is left out: the game knows its houses by number.
	all.sort_custom(func(a, b): return _turn_of(a) < _turn_of(b) or _turn_of(a) == _turn_of(b) and a[2] < b[2])
	var out := []
	var arena = _arena
	for i in all.size():
		var id: String = all[i][0]
		if not _still_there(id):
			_open()
			if id.begins_with("works.") or id.begins_with("props."):
				_lift(id)
			else:
				_clear_yard(_built.get(id, {}))
				_built.erase(id)       # the game took it away itself, so there is nothing to lift
			await _lay(id, all[i][1])
			if not _stands(arena):
				_close_after(arena)
				return out
			_close()
		out.append(told_of(id))
		if i % 4 == 3:
			if each.is_valid():
				each.call(float(i + 1) / all.size())
			await field.frames(1)
			if not _stands(arena):
				return out
	_open()
	_yards()
	_close()
	if props != null:
		props.finish()
	await settle()
	return out


## The part of a map that every computer in a match builds for itself, because the game sends only what men dig and what falls.
## Always in the same order, so that a house has the same number everywhere.
static func for_guest(map: Dictionary) -> Dictionary:
	var out := {}
	for layer in ["changes", "buildings", "props"]:
		if map.get(layer) is Dictionary:
			out[layer] = map[layer]
	return out


## The buildings we put up that aren't as they were built, for somebody who joins later: id -> floors left in each section
## of a block, or [] if it's down.
func fallen() -> Dictionary:
	var out := {}
	if not _stands(_arena):
		return out
	for id in _built:
		var b: Dictionary = _built[id]
		if not id.begins_with("buildings.") or b.state != "there" or b.get("house") == null:
			continue
		var block = b.house.get("block")
		if typeof(block) == TYPE_OBJECT and is_instance_valid(block):
			var left := _floors_of(block)
			if left != b.get("left", []):
				out[id] = left
		elif b.house.fallen and not b.fell:
			out[id] = []
	return out


## What `fallen` said on the host's computer.
func let_fall(all: Dictionary) -> void:
	if not _stands(_arena):
		return
	var some := false
	_open()                             # without dust and noise: it happened long ago
	for id in all:
		var b: Dictionary = _built.get(id, {})
		if b.get("state") != "there" or b.get("house") == null or not all[id] is Array:
			continue
		var block = b.house.get("block")
		if typeof(block) == TYPE_OBJECT and is_instance_valid(block):
			var now := _floors_of(block)
			for s in mini(now.size(), all[id].size()):
				if (all[id][s] is int or all[id][s] is float) and int(all[id][s]) < now[s]:
					block.damage.fall_now(s, maxi(0, int(all[id][s])))
					some = true
		elif not b.house.fallen:
			_bring_down(b.index, 100, 1)
			some = true
	_close()
	if some:
		settle()


# How many floors still stand in each section, from the ground up.
func _floors_of(block) -> Array:
	if not _knows_matches():
		return []
	var out := []
	for s in block.layout.sections.size():
		var k := 0
		while k < block.storeys and block.cell[block.chunk_index(s, k)] != 0:
			k += 1
		out.append(k)
	return out


## The entries (null: gone) of these ids have changed: takes away what was built from them and builds it anew.
## For the walk view. Gives what came of each, also of others that had to be built again.
func change(entries: Dictionary, teams: Dictionary) -> Array:
	_teams = teams
	_look_at_ground()
	var todo := entries.duplicate()
	_open()
	var stand := entries.keys().filter(func(id) -> bool: return _built.has(id) and _built[id].has("like"))
	for id in entries:
		if not id in stand:
			_lift(id)
	for id in _built.keys():
		# Something may fit now that didn't before, and what stands on a trench goes with it.
		if not todo.has(id) and (_built[id].state == "refused" or _hangs_on(id, entries)):
			todo[id] = _built[id].entry
			_lift(id)
	var all := todo.keys().filter(func(id): return todo[id] is Dictionary).map(func(id): return [id, todo[id]])
	all.sort_custom(func(a, b): return _turn_of(a) < _turn_of(b))
	var out := []
	var arena = _arena
	var since := Time.get_ticks_msec()
	# Houses of the map that are no longer gone or in ruins. One without room waits until there is some, or is gone again.
	var like := {}
	for id in stand:
		if not _same_fate(_built[id].fate, entries[id]):
			_built[id].merge({"id": id, "too_many": stand.size() > MOST_AGAIN}, true)
			_owed.append(_built[id])
			_built.erase(id)
	for b in _owed.duplicate():
		var again := entries.keys().filter(func(id) -> bool: return not _built.has(id) and _same_fate(b.fate, entries[id]))
		if not again.is_empty():
			_built[again[0]] = b
			_owed.erase(b)
		elif not b.too_many and await _stand_again(b):
			_owed.erase(b)
			if not b.like.has("look"):
				like[b.id] = true         # a house of a village is the same again, so there is nothing to say
		if not _stands(arena):
			_close_after(arena)
			return out
		since = await _breathe(since, arena)
		if since < 0:
			return out
	for x in all:
		await _lay(x[0], x[1])
		if not _stands(arena):
			_close_after(arena)
			return out
		out.append(told_of(x[0]))
		since = await _breathe(since, arena)
		if since < 0:
			return out
	for id in entries:
		if entries[id] == null:
			if _built.has(id):
				out.append({"id": id, "state": "later", "why": _built[id].why})
			elif _owed.any(func(b: Dictionary) -> bool: return b.id == id):
				out.append({"id": id, "state": "later", "why": LATER})
			else:
				out.append({"id": id, "state": "there", "why": "", "like": like.has(id)})
	_yards()
	if props != null:
		props.finish()
	_close()
	field.game().rebuild_terrain_owed()
	return out


## Which things on the ground aren't what this map says any more, or are missing there.
func unlike(map: Dictionary) -> Array:
	var out := _built.keys().filter(func(id): return not _entry_in(map, id) is Dictionary)
	for layer in LAYERS:
		if map.get(layer) is Dictionary:
			for n in map[layer]:
				var id: String = layer + "." + str(n)
				var entry: Variant = map[layer][n]
				if entry is Dictionary and (not _built.has(id) or _built[id].entry != entry):
					out.append(id)
	return out


func _entry_in(map: Dictionary, id: String) -> Variant:
	var layer: Variant = map.get(id.get_slice(".", 0))
	return layer.get(id.substr(id.find(".") + 1)) if layer is Dictionary else null


# Many at once, such as a whole street, may not stop the picture. Gives when the next stretch of work began, or -1 if the
# ground went away meanwhile.
func _breathe(since: int, arena) -> int:
	if Time.get_ticks_msec() - since <= SLICE:
		return since
	_close()
	await field.frames(1)
	if not _stands(arena):
		return -1
	_open()
	return Time.get_ticks_msec()


func told_of(id: String) -> Dictionary:
	return {"id": id, "state": _built[id].state, "why": _built[id].why} if _built.has(id) else {"id": id, "state": "refused", "why": ""}


## Men find their ways, their cover and what they can see anew.
func settle() -> void:
	var g: Node = field.game()
	g.arena.index_now()
	g._terrain_owed.clear()
	await _finished(g.rebuild_terrain, _arena)


# Whether this is still the ground we build on. The player can leave through the game's own menu at any moment,
# and then the game frees it. So ask this after every wait, before touching anything.
func _stands(arena) -> bool:
	return is_instance_valid(arena) and is_same(arena, _arena) and field.is_open() and is_same(field.game().arena, arena)


# Waits until the game has done something, or until its ground is gone: what the game had begun there never
# comes to an end then, and neither would we. False if the ground is gone.
func _finished(what: Callable, arena) -> bool:
	var done := [false]
	var begin := func() -> void:
		await what.call()
		done[0] = true
	begin.call()
	while not done[0] and _stands(arena):
		await field.frames(1)
	return _stands(arena)


# The ground went away while we built. If give_back was here meanwhile, the switches are back already, and
# they may be somebody else's by now.
func _close_after(arena) -> void:
	if is_same(arena, _arena):
		_close()


## Nothing of ours outlives the ground: with it, all of this goes. So there is only our own list to forget,
## and a switch to put back if the game went away in the middle. The game may already have freed the ground.
func give_back() -> void:
	_close()
	_built.clear()
	_owed.clear()
	_arena = null
	if props != null:
		props.forget()
	_followed = Vector3.INF


# New ground, new list.
func _look_at_ground() -> void:
	var now = field.game().arena
	if not is_same(now, _arena):
		_built.clear()
		_owed.clear()
		_arena = now
		if props != null:
			props.forget()


func _turn_of(x: Array) -> int:
	var layer: String = x[0].get_slice(".", 0)
	return LAYERS.find(layer) * 100 + (WORKS.find(str(x[1].get("kind", ""))) if layer == "works" else 0)


# While we build, the game does each step at once instead of over many frames, and works out ways and cover
# once at the end instead of after every piece.
func _open() -> void:
	if not _game_was.is_empty():
		return
	var g: Node = field.game()
	var build: GDScript = field.script("modes/campaign_build.gd")
	_game_was = {"timing": build.timing, "slicing": build.slicing, "batch": g.terrain_batch, "dust": g.collapse_fx}
	build.timing = false
	build.slicing = false
	g.terrain_batch = true
	g.collapse_fx = null


func _close() -> void:
	if _game_was.is_empty():
		return
	var build: GDScript = field.script("modes/campaign_build.gd")
	build.timing = _game_was.timing
	build.slicing = _game_was.slicing
	var g: Node = field.game()
	if g != null and is_instance_valid(g):
		g.terrain_batch = _game_was.batch
		if is_instance_valid(_game_was.dust):
			g.collapse_fx = _game_was.dust
	_game_was = {}


# After the field was cleared for another go. Trenches and buildings are left alone if they are still there, so
# look. Other works are always taken away and laid anew, whether anything is left of them or not.
func _still_there(id: String) -> bool:
	if not _built.has(id):
		return false
	var b: Dictionary = _built[id]
	if b.state != "there":
		return true
	if b.has("house"):
		var houses: Array = field.game().arena.buildings
		return b.index < houses.size() and is_same(houses[b.index], b.house) and (b.house.fallen or not b.fell)
	if id.begins_with("props."):
		return props.is_whole(b)
	if id.begins_with("works."):
		return DUG.has(b.entry.get("kind")) and b.strokes.all(func(s): return _trench().strokes.has(s))
	return true


func _hangs_on(id: String, entries: Dictionary) -> bool:
	if not id.begins_with("works.") or not str(_built[id].entry.get("kind")) in ON_TRENCH:
		return false
	var here: Rect2 = map_data.bounds_of("works", _built[id].entry).grow(8.0)
	for other in entries:
		if other.begins_with("works."):
			for entry in [entries[other], _built.get(other, {}).get("entry")]:
				if entry is Dictionary and DUG.has(entry.get("kind")) and here.intersects(map_data.bounds_of("works", entry)):
					return true
	return false


# --- One thing ---------------------------------------------------------------------------------

func _lay(id: String, entry: Dictionary) -> void:
	if _built.has(id):         # it couldn't be taken away, so it can't be built anew either
		_built[id].entry = entry.duplicate(true)
		return
	var layer := id.get_slice(".", 0)
	var kind := str(entry.get("kind", ""))
	var b := {"entry": entry.duplicate(true), "state": "there", "why": ""}
	_built[id] = b
	var wrong := _wrong(layer, entry)
	if wrong != "":
		return _refuse(b, wrong)
	match layer:
		"changes":
			_ruin(b, entry)
		"buildings":
			await _raise(b, entry)
		"craters":
			_crater(b, entry)
		"props":
			var why: String = props.lay(b, entry, ground_at) if props != null else "This version of The Scenario Box doesn't know this kind of thing."
			if why != "":
				_refuse(b, why)
		"works":
			if DUG.has(kind):
				_dig(b, entry, kind)
			elif LAID.has(kind):
				_lay_line(b, entry, kind)
			else:
				call("_lay_" + kind, b, entry)


# Fences, walls and trees around the maker's own buildings. They come after everything else, because they give way to it, and a
# yard is laid anew when something in it was shot, or something beside it has changed.
func _yards() -> void:
	if props == null or not props.missing().is_empty():
		return
	for id in _built:
		var b: Dictionary = _built[id]
		if not id.begins_with("buildings.") or b.state != "there" or not b.has("house"):
			continue
		if b.has("yard") and props.yard_whole(b.yard):
			continue
		_clear_yard(b)
		if b.entry.get("yard", "none") != "none":
			b.yard = props.lay_yard(b.entry, ground_at)


func _clear_yard(b: Dictionary) -> void:
	if b.has("yard"):
		props.take_yard(b.yard)
		b.erase("yard")


# The checker has looked at every scenario that is played, but one that is just being made may have anything in
# it. So every value is checked here once more.
func _wrong(layer: String, entry: Dictionary) -> String:
	var kinds: Array = map_data.kinds(layer)
	if not kinds.is_empty() and not entry.get("kind") in kinds:
		return "This version of The Scenario Box doesn't know this kind of thing."
	var points: PackedVector2Array = map_data.points_of(layer, entry)
	if entry.has("at") and not map_data.is_point(entry.at):
		return "It has no place on the map, or too few or too many points."
	if points.size() < (2 if map_data.shape_of(layer, entry) == "line" else 1) or points.size() > int(map_data.about(layer, entry).get("most_points", MOST_POINTS)):
		return "It has no place on the map, or too few or too many points."
	var half: float = field.game().arena.half
	for p in points:
		if absf(p.x) > half or absf(p.y) > half:
			return "This lies outside the map."
	var fields: Dictionary = map_data.fields_of(layer, entry)
	for f in fields:
		if not entry.has(f):
			if fields[f].needed and f != "side":
				return "It has no \"%s\" yet." % str(fields[f].get("text", f)).to_lower()
			continue
		var values = entry[f] if fields[f].type == "size" else [entry[f]]
		if not values is Array or fields[f].type == "size" and values.size() != 2:
			return "Its size can't be read."
		for i in values.size() if fields[f].has("least") else 0:
			var least = fields[f].least[i] if fields[f].least is Array else fields[f].least
			var most = fields[f].most[i] if fields[f].most is Array else fields[f].most
			if not (values[i] is int or values[i] is float) or not (values[i] >= least and values[i] <= most):
				return "\"%s\" has to be between %s and %s." % [fields[f].get("text", f), least, most]
	return ""


# Takes away what was built from an entry. If the game has no way back, it stays in the list as "later".
func _lift(id: String) -> void:
	if not _built.has(id):
		return
	var b: Dictionary = _built[id]
	if b.state == "later":
		return
	if b.state == "refused" or not b.has("lift") or b.lift.call(b):
		_built.erase(id)
		return
	b.state = "later"
	b.why = LATER


func _refuse(b: Dictionary, why: String) -> void:
	b.state = "refused"
	b.why = why


## Why a new thing doesn't fit here, or "". Changes nothing. For the picture under the pointer.
func fits(layer: String, entry: Dictionary) -> String:
	var kind := str(entry.get("kind", ""))
	if layer == "buildings":
		return _no_room(entry)
	if layer == "props":
		return props.fits(entry) if props != null else ""
	if layer != "works":
		return ""
	if kind == "gun_nest":
		return "" if _trench().can_place_nest(_cell(_at(entry)), true) else NO_GUN
	if kind in ["foxhole", "dugout"]:
		return _no_hole(entry, kind)
	var half: float = field.game().arena.half - 6.0
	for p in map_data.points_of(layer, entry):
		if absf(p.x) > half or absf(p.y) > half:
			return "This is too close to the edge of the map."
	return ""


# --- Small helpers -----------------------------------------------------------------------------

func _trench():
	return field.game().trench


func _brush() -> GDScript:
	return field.script("world/trench_brush.gd")


static func _at(entry: Dictionary) -> Vector2:
	return Vector2(entry.at[0], entry.at[1])


static func _in_3d(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, p.y)


func _cell(p: Vector2) -> Vector2i:
	return _trench().cell_of(_in_3d(p))


# Where the enemy is.
func _front(entry: Dictionary) -> Vector2:
	var a: float = deg_to_rad(map_data.facing_of(entry))
	return Vector2(sin(a), -cos(a))


func _team(entry: Dictionary) -> int:
	return _teams.get(entry.get("side"), 0)


func _line(entry: Dictionary) -> PackedVector2Array:
	return map_data.points_of("works", entry)


# Points along a line, this far apart, with both ends.
func _along(entry: Dictionary, step: float) -> PackedVector2Array:
	return _brush().resample(_line(entry), step)


# --- Trenches ----------------------------------------------------------------------------------

func _dig(b: Dictionary, entry: Dictionary, kind: String) -> void:
	var t = _trench()
	var brush := _brush()
	var number: int = field.value("world/front_works.gd", "Kind", DUG[kind])
	var front := _front(entry)
	var lines := []
	if entry.has("at"):
		var why := _no_hole(entry, kind)
		if why != "":
			return _refuse(b, why)
		lines = [brush.pit_ring(_at(entry)) if kind == "foxhole" else brush.dugout_box(_at(entry), front.orthogonal())]
	else:
		var made: Dictionary = brush.make(_line(entry), brush.style_named(STYLES.get(entry.get("shape"), "drawn")), front, t.runs)
		if not made.get("ok", false):
			return _refuse(b, "This trench is too short. It needs at least 4 metres.")
		lines = brush.ok_stretches(made.line, number, t, t.runs, field.game().arena.half)
		if lines.is_empty():
			return _refuse(b, "There is no room for this trench. Buildings, roads, rock or water are in the way.")
		_say_if_partly(b, lines, brush.length_of(made.line))
	b.strokes = []
	for line in lines:
		var id: int = t.plan_stroke(line, number, front, _team(entry))
		if id != 0:
			b.strokes.append(id)
	if b.strokes.is_empty():
		return _refuse(b, "The game couldn't dig this trench.")
	t.dig_strokes_now(b.strokes, true)
	b.lift = _fill


func _no_hole(entry: Dictionary, kind: String) -> String:
	var t = _trench()
	var at := _at(entry)
	var reach := 1.5 if kind == "foxhole" else 2.5
	if t.blocked_at(_in_3d(at), reach):
		return "Something stands here, or the ground is a road, rock or water."
	# A dugout may touch a trench, because its way in lies there.
	if t.runs.sdf(at.x, at.y) < (reach + 1.0 if kind == "foxhole" else 0.0):
		return "There already is a trench here."
	var half: float = field.game().arena.half - 6.0
	return "This is too close to the edge of the map." if absf(at.x) > half or absf(at.y) > half else ""


func _say_if_partly(b: Dictionary, lines: Array, wanted: float) -> void:
	var got := 0.0
	for line in lines:
		got += _brush().length_of(line)
	if got < wanted * 0.9:
		b.why = "Only part of it fits here: %d of %d metres." % [roundi(got), roundi(wanted)]


# The game never fills a trench in, so look whether it worked.
func _fill(b: Dictionary) -> bool:
	var t = _trench()
	var ground := Rect2()
	var middles := []
	for id in b.strokes:
		var s = t.strokes.get(id)
		if s == null:
			continue
		middles.append(s.line[s.line.size() / 2] if not b.entry.has("at") else _at(b.entry))
		var r: Rect2 = t.runs.remove_run(s.ri)
		t.strokes.erase(id)
		if r.has_area():
			ground = r if not ground.has_area() else ground.merge(r)
	if ground.has_area():
		t._cut_stroke_ground(ground, true)
	# Another trench may cross this one just there, so one filled spot is enough.
	return middles.is_empty() or middles.any(func(p): return t.runs.sdf(p.x, p.y) > 0.0)


# --- Wire, traps, ditches, nets ----------------------------------------------------------------

func _lay_line(b: Dictionary, entry: Dictionary, kind: String) -> void:
	var t = _trench()
	var team := _team(entry)
	var job: String = LAID[kind]
	if job == "":
		job = str(field.script("world/ditch_line.gd").get_script_constant_map().get("JOB", ""))
	var how = t.line_handler(job)
	if how == null:
		return _refuse(b, "This version of Defilade can't lay this.")
	var made: Dictionary = how.layout(_line(entry), team, {"front": _front(entry), "rows": 1})
	var dense: PackedVector2Array = _brush().dense(made.line)
	if dense.size() < 2:
		return _refuse(b, "This line is too short.")
	var good: PackedByteArray = how.check(dense, team, made) if how.get_method_argument_count("check") > 2 else how.check(dense, team)
	var lines := []
	b.lines = []
	for r in _brush().ok_runs(good, dense, 1.8):
		var line: PackedVector2Array = _brush().resample(dense.slice(r.x, r.y + 1), 1.0)
		var id: int = t.lay_line_now(line, job, team, {"front": _front(entry), "rows": 1})
		if id == 0:
			continue
		if t.lines[id].laid.has(1):
			lines.append(line)
			b.lines.append(id)
	if lines.is_empty():
		return _refuse(b, "A net needs a trench of the same side under it." if kind == "net" else "There is no room for this line. Buildings, roads, trenches or other works are in the way.")
	_say_if_partly(b, lines, _brush().length_of(made.line))
	b.lift = _take_line


func _take_line(b: Dictionary) -> bool:
	var t = _trench()
	var all := []
	for id in b.lines:
		if t.lines.has(id):
			for k in t.lines[id].laid.size():
				all.append([id, k])
	t.remove_line_sections(all, true)
	return true


# --- What stands on the grid -------------------------------------------------------------------

func _lay_mines(b: Dictionary, entry: Dictionary) -> void:
	var t = _trench()
	var back := -_front(entry) * GRID
	var wanted := {}
	for row in clampi(int(entry.get("rows", 2)), 1, 5):
		for p in _along(entry, GRID):
			wanted[_cell(p + back * row)] = true
	b.cells = wanted.keys().filter(func(c): return t.place_mine(c, _team(entry)))
	t.rebuild()
	if b.cells.is_empty():
		return _refuse(b, "There is no room for mines here.")
	if b.cells.size() < wanted.size() * 0.9:
		b.why = "Only %d of %d mines fit here." % [b.cells.size(), wanted.size()]
	b.lift = _take_mines


func _take_mines(b: Dictionary) -> bool:
	for c in b.cells:
		_trench().mines.erase(c)
	_trench().rebuild()
	return true


func _lay_wall(b: Dictionary, entry: Dictionary) -> void:
	var walls = field.game().walls
	var way := steps(_along(entry, GRID * 0.25), _cell)
	b.cells = way.filter(func(c): return walls.can_place(c) and walls.raise_wall(c, _team(entry)))
	if b.cells.is_empty():
		return _refuse(b, "There is no room for a wall here.")
	if b.cells.size() < way.size() * 0.9:
		b.why = "Only %d of %d pieces of the wall fit here." % [b.cells.size(), way.size()]
	b.lift = _take_wall


## The cells a line goes through, without going over a corner, so that a wall has no gaps.
static func steps(line: PackedVector2Array, cell: Callable) -> Array:
	var out := []
	for p in line:
		var c: Vector2i = cell.call(p)
		if not out.is_empty():
			var last: Vector2i = out[-1]
			if c.x != last.x and c.y != last.y and not Vector2i(c.x, last.y) in out:
				out.append(Vector2i(c.x, last.y))
		if not c in out:
			out.append(c)
	return out


func _take_wall(b: Dictionary) -> bool:
	for c in b.cells:
		field.game().walls.demolish(c)
	return true


const NO_GUN := "There is no room for a machine gun here."

func _lay_gun_nest(b: Dictionary, entry: Dictionary) -> void:
	var t = _trench()
	var g: Node = field.game()
	var c := _cell(_at(entry))
	var front := _front(entry)
	var before: Array = g.nests.duplicate()
	if not t.can_place_nest(c, true) or not t.plan_job(c, "hmg", _team(entry), {"yaw": atan2(front.x, front.y)}, true):
		return _refuse(b, NO_GUN)
	t.finish_works([c])
	var made: Array = g.nests.filter(func(n): return not n in before)
	if made.is_empty():
		return _refuse(b, NO_GUN)
	b.nests = made
	b.cell = c
	b.lift = _take_nest


func _take_nest(b: Dictionary) -> bool:
	var t = _trench()
	for n in b.nests:
		if not is_instance_valid(n):
			continue
		field.game().nests.erase(n)
		var c = t.nests.find_key(n)
		if c == null or not t.remove_nest(c):
			n.queue_free()
	# The gun may be gone already, as after starting again. Its square has to be free, or no new one fits there.
	if t.nests.has(b.cell) and not is_instance_valid(t.nests[b.cell]):
		t.remove_nest(b.cell)
	return true


func _lay_sandbags(b: Dictionary, entry: Dictionary) -> void:
	var t = _trench()
	var before: Array = t.parapets.duplicate()
	var at := _in_3d(_at(entry))
	var c: Vector2i = t.stake_sandbags(at, _team(entry)) if t.parapet_near(at, 1.5) == null else t.NONE
	if c != t.NONE:
		t.finish_works([c])
	b.bags = t.parapets.filter(func(x): return not x in before)
	if b.bags.is_empty():
		return _refuse(b, "Sandbags need a fire trench right beside them, with a free edge.")
	b.lift = _take_bags


func _take_bags(b: Dictionary) -> bool:
	for x in b.bags:
		if is_instance_valid(x):
			x.release()
			x.queue_free()
	return true


# --- Craters -----------------------------------------------------------------------------------

func _crater(b: Dictionary, entry: Dictionary) -> void:
	field.game().arena.craters.stamp(_in_3d(_at(entry)), float(entry.get("radius", 4)), 1.0)
	b.lift = _take_crater


# The marks can only be wiped away all together. So put back those of the map, then ours.
func _take_crater(b: Dictionary) -> bool:
	var craters = field.game().arena.craters
	craters.clear_all()
	field.script("world/gen_ruins.gd").scar(field.game())
	for id in _built:
		var other: Dictionary = _built[id]
		if id.begins_with("craters.") and not is_same(other, b):
			craters.stamp(_in_3d(_at(other.entry)), float(other.entry.get("radius", 4)), 1.0)
	return true


# --- Buildings ---------------------------------------------------------------------------------

func _raise(b: Dictionary, entry: Dictionary) -> void:
	var why := _no_room(entry)
	if why != "":
		return _refuse(b, why)
	var arena = field.game().arena
	var r: Rect2 = map_data.footprint(entry)
	var size: Vector2 = map_data.size_of(entry)
	var kind := str(entry.kind)
	var seed_ := maxi(1, int(entry.get("seed", 1)))
	var floors := int(entry.get("floors", 5 if kind == "block" else 1))
	for i in arena.box_indices_in(r):
		if _is_in_way(arena.boxes[i], r):
			arena.remove_box(i)
	var before := _all_in(arena)
	b.boxes = [arena.boxes.size(), 0]
	b.index = arena.buildings.size()
	var slots: int = arena.upper_slots.size()
	if not await _put_up(kind, r, _front(entry), floors, seed_, size if kind == "house" and (size.x < SMALL.x or size.y < SMALL.y) else Vector2.ZERO):
		return
	if arena.buildings.size() != b.index + 1:
		return _refuse(b, "The game couldn't put up this building.")
	b.boxes[1] = arena.boxes.size()
	b.slots = arena.upper_slots.slice(slots)
	b.nodes = _own_in(_new_in(arena, before), arena, kind)
	b.keep = r
	_plants_anew(arena, r.grow(1.0))
	b.lift = _take_building
	_bring_down(b.index, int(entry.get("damage", 0)), seed_)
	b.boxes[1] = arena.boxes.size()          # with the rubble
	b.nodes = _own_in(_new_in(arena, before), arena, kind)
	b.house = arena.buildings[b.index]
	b.fell = b.house.fallen
	if kind == "block" and typeof(b.house.get("block")) == TYPE_OBJECT and is_instance_valid(b.house.block):
		b.left = _floors_of(b.house.block)


# `small` is how wide and deep one of the many small houses is, seen from its front, or nothing. False if the ground is gone.
func _put_up(kind: String, r: Rect2, front: Vector2, floors: int, seed_: int, small: Vector2, look := {}) -> bool:
	var arena = field.game().arena
	if kind == "block":
		return await _finished(arena.raise_block.bind(r, floors, seed_, front.x + front.y > 0.0), arena)
	if small != Vector2.ZERO:
		arena.next_house_look = {"vhouse": look if not look.is_empty() else _small_house(front, small, seed_)}
	if not await _finished(arena._spawn_building.bind(_in_3d(r.get_center()), r.size, seed_, _side_number(front), floors, kind == "church", kind == "farm", kind == "barn"), arena):
		return false
	arena.next_house_look = {}
	return true


# --- A house of the map that comes back ---

# What has to be known to put up a house like this one, or {} if the game has no way to. A small house of a village
# comes back exactly, others with other colours.
func _like(house, was: Dictionary) -> Dictionary:
	if typeof(house.hall) == TYPE_OBJECT:
		return {}
	var r: Rect2 = house.rect
	var out := {"kind": "church" if house.is_church else "barn" if house.is_barn else "house", "rect": r, "floors": 1,
		"seed": 1 + absi(int(house.centre.x) * 31 + int(house.centre.z)), "front": _front(was), "small": Vector2.ZERO}
	if was.get("floors") is int or was.get("floors") is float:
		out.floors = clampi(int(was.floors), 1, 2)
	for door in house.doors:
		if door.get("exterior") == true and door.get("pos") is Vector3:
			var way := Vector2(door.pos.x, door.pos.z) - r.get_center()
			way /= (r.size * 0.5).max(Vector2.ONE)
			out.front = Vector2(signf(way.x), 0.0) if absf(way.x) > absf(way.y) else Vector2(0.0, signf(way.y))
			break
	for block in field.game().arena.blocks:
		if is_instance_valid(block) and is_same(block.building, house):
			out.merge({"kind": "block", "floors": block.storeys}, true)
			var low = block.layout.get("yard_lo")      # only for the looks, so nothing depends on it
			if low is bool:
				out.front = Vector2(0.0, 1.0 if low else -1.0)
			if block.layout.get("seed") is int:
				out.seed = block.layout.seed
	if out.kind == "house" and house.get("is_vhouse") == true:
		out.small = r.size if absf(out.front.y) > 0.5 else Vector2(r.size.y, r.size.x)
		out.merge(houses.as_made(house), true)
	return out


# Whether two entries of `changes` leave the same behind.
static func _same_fate(a: Dictionary, b) -> bool:
	return b is Dictionary and [a.get("at"), a.get("gone"), a.get("damage"), a.get("keep_yard")] == [b.get("at"), b.get("gone"), b.get("damage"), b.get("keep_yard")]


# The maker took back that a house of the map is gone or in ruins. The game can't bring back that very house before the map is
# built again, so one like it stands there until then. Nothing of ours any more: for everybody it is a house of the map.
func _stand_again(b: Dictionary) -> bool:
	var arena = field.game().arena
	var like: Dictionary = b.like
	if arena.buildings.any(func(h) -> bool: return h != null and not h.fallen and not is_same(h, b.house) and h.rect.intersects(like.rect.grow(-0.2))) or _is_dug(like.rect):
		return false
	if b.has("rubble"):
		for i in range(b.rubble[0], b.rubble[1]):
			arena.remove_box(i)
		for n in b.nodes:
			if is_instance_valid(n):
				n.queue_free()
		houses.take(b.house)
	for i in arena.box_indices_in(like.rect):
		if _is_in_way(arena.boxes[i], like.rect):
			arena.remove_box(i)
	var many: int = arena.buildings.size()
	if not await _put_up(like.kind, like.rect, like.front, like.floors, like.seed, like.small, like.get("look", {})):
		return false
	if arena.buildings.size() == many:
		return false
	houses.yard_back(b.get("yard", []))
	_plants_anew(arena, like.rect.grow(1.0))
	return true


## A building that is only being moved or turned: its picture goes along at once, and `change` builds it there once the hand rests.
## Gives "moved", "home" if it is back where it was built, or "" if it has to be built to be seen.
func carry(id: String, entry: Variant) -> String:
	var b: Dictionary = _built.get(id, {})
	if not entry is Dictionary or not id.begins_with("buildings.") or b.get("state") != "there" or not b.has("nodes"):
		return ""
	var was: Dictionary = b.entry.duplicate()
	was.merge({"at": entry.get("at"), "facing": entry.get("facing", 0)}, true)
	var now: Dictionary = entry.duplicate()
	now.merge({"facing": 0})
	if was != now or not map_data.is_point(entry.get("at")):
		return ""
	if not b.has("stood"):
		b.stood = {}
		for n in b.nodes + (b.yard.parts.reduce(func(all: Array, part: Dictionary) -> Array: return all + part.nodes, []) if b.has("yard") else []):
			if is_instance_valid(n) and n is Node3D:
				b.stood[n] = n.global_transform
	var home := _where(b.entry)
	var to := _where(entry)
	for n in b.stood:
		if is_instance_valid(n):
			n.global_transform = to * home.affine_inverse() * b.stood[n]
			n.reset_physics_interpolation()
	return "home" if to.is_equal_approx(home) else "moved"


func _where(entry: Dictionary) -> Transform3D:
	var at := _at(entry)
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(map_data.facing_of(entry))), Vector3(at.x, ground_at(at), at.y))


# A map has about 20,000 nodes. Looking each of them up in a list took two seconds for every house (real game, December 2026).
static func _all_in(arena: Node) -> Dictionary:
	var out := {}
	for n in arena.get_children():
		out[n] = true
	return out


static func _new_in(arena: Node, before: Dictionary) -> Array:
	return arena.get_children().filter(func(n: Node) -> bool: return not before.has(n))


# Without what the first house brings for all that come after it. The game draws the windows and doors of all houses together,
# and on a map without a village our first house is the one that begins this. It has to stay when that house goes.
static func _own_in(nodes: Array, arena: Node, kind: String) -> Array:
	if kind == "block":
		return nodes
	var shared := {}
	for key in arena.get_meta_list():
		var x = arena.get_meta(key)
		if typeof(x) != TYPE_OBJECT or not is_instance_valid(x):
			continue
		shared[x] = true
		if not x is Node:
			for field_ in x.get_property_list():
				var y = x.get(field_.name)
				if typeof(y) == TYPE_OBJECT and is_instance_valid(y):
					shared[y] = true
	return nodes.filter(func(n: Node) -> bool: return not shared.has(n) and not n.get_children().any(func(c) -> bool: return c is MultiMeshInstance3D))


# The game knows its houses by their number, so the place in its list stays, as for one that has fallen.
func _take_building(b: Dictionary) -> bool:
	_clear_yard(b)
	var arena = field.game().arena
	for i in range(b.boxes[0], b.boxes[1]):
		arena.remove_box(i)
	var house = arena.buildings[b.index]
	house.fallen = true
	house.set_meta(houses.TAKEN, true)
	houses.close_up(arena, house)
	house.wings.clear()
	house.upper_slots.clear()
	arena.frames[b.index] = null
	arena.upper_slots = arena.upper_slots.filter(func(s): return not s in b.slots)
	arena.blocks = arena.blocks.filter(func(x): return not x in b.nodes)
	for list in [arena._no_build, arena.way.keep if arena.way != null else []]:
		for i in range(list.size() - 1, -1, -1):
			if b.keep.grow(1.0).encloses(list[i]):
				list.remove_at(i)
	for n in b.nodes:
		if is_instance_valid(n):
			n.queue_free()
	_plants_anew(arena, b.keep.grow(1.0))
	return true


func _plants_anew(arena, r: Rect2) -> void:
	arena._recull_planting_within(r)
	if surface != null:
		surface.again(r)


# 0 north, 1 south, 2 west, 3 east.
static func _side_number(front: Vector2) -> int:
	if absf(front.x) > 0.5:
		return 2 if front.x < 0.0 else 3
	return 0 if front.y < 0.0 else 1


# One of the many small houses, made to fit the size in the scenario.
func _small_house(front: Vector2, size: Vector2, seed_: int) -> Dictionary:
	var look: Dictionary = field.script("world/village_house.gd").deal(seed_, size.x, size.y, 1 if seed_ % 2 else -1)
	if look.is_empty():
		return look
	look.w = size.x - look.vd
	look.d = size.y
	front = front.round()
	field.script("world/village_house.gd").orient(look, Vector2(1, 0) if front.x == 0.0 else Vector2(0, 1), -front)
	return look


func _no_room(entry: Dictionary) -> String:
	var g: Node = field.game()
	var r: Rect2 = map_data.footprint(entry)
	var why: String = g.arena.fit_refusal(_in_3d(r.get_center()), r.size)
	for x in [["off", "This is too close to the edge of the map."], ["a road", "This building would stand on a road."],
			["a start", "This is too close to where a side starts."], ["a flag", "This is too close to a point both sides fight for."]]:
		if why.begins_with(x[0]):
			return x[1]
	if why != "":
		return "This is too close to another building or a place that is kept free."
	if not g.arena.ground_free(r, 0.3, true):
		return "The ground isn't free here. Water, rock or a kept place is in the way."
	for i in g.arena.box_indices_in(r):
		var box: Dictionary = g.arena.boxes[i]
		if box.get("fixed", false) and _is_in_way(box, r):
			return "Something solid already stands here."
	return "A trench or other work is in the way." if _is_dug(r) else ""


func _is_dug(r: Rect2) -> bool:
	var t = _trench()
	for i in ceili(r.size.x / 1.5) + 1:
		for k in ceili(r.size.y / 1.5) + 1:
			var p := (r.position + Vector2(i, k) * 1.5).min(r.end)
			if t.runs.sdf(p.x, p.y) < 0.8 or t.line_crowds(p, 1.0) or t.mines.has(_cell(p)) or t.nests.has(_cell(p)):
				return true
	return false


static func _is_in_way(box: Dictionary, r: Rect2) -> bool:
	if box.get("dead", false):
		return false
	return r.intersects(Rect2(box.center.x - box.size.x * 0.5, box.center.z - box.size.z * 0.5, box.size.x, box.size.z))


# --- Bringing buildings down -------------------------------------------------------------------

func _ruin(b: Dictionary, entry: Dictionary) -> void:
	var arena = field.game().arena
	var was: Dictionary = entry.was if entry.get("was") is Dictionary else {}
	var yard: Rect2 = map_data.footprint(was.merged({"at": entry.at}, true))
	var house = houses.find(_at(entry), yard)
	if house == null:
		if entry.get("gone") is bool and entry.gone:
			return          # some yards have no house, and then there is nothing to take away
		return _refuse(b, "There is no building here any more. Has the map changed?")
	if entry.get("gone") is bool and entry.gone:
		b.index = arena.buildings.find(house)
		b.house = house
		b.fell = true
		_remember(b, entry, house, was)
		houses.take(house, yard if not (entry.get("keep_yard") is bool and entry.keep_yard) else Rect2())
		b.yard = houses.last_yard
		b.lift = func(_b): return false   # only a map that is built anew has it again
		return
	var damage := int(entry.get("damage", 100))
	if damage <= 0:
		return
	b.index = arena.buildings.find(house)
	_remember(b, entry, house, was)
	var before := _all_in(arena) if surface != null else {}
	b.rubble = [arena.boxes.size(), 0]
	_bring_down(b.index, damage, 1 + absi(int(house.centre.x) * 31 + int(house.centre.z)))
	b.rubble[1] = arena.boxes.size()
	b.nodes = _new_in(arena, before) if surface != null else []
	b.house = house
	b.fell = house.fallen
	b.lift = func(_b): return false       # nothing puts a ruined building up again


# Only for the walk view, where the maker can take it back.
func _remember(b: Dictionary, entry: Dictionary, house, was: Dictionary) -> void:
	var like := _like(house, was) if surface != null else {}
	if not like.is_empty():
		b.like = like
		b.fate = entry.duplicate(true)


# Only blocks can lose a part. Everything else falls as a whole.
func _bring_down(i: int, damage: int, seed_: int) -> void:
	if i < 0 or damage <= 0:
		return
	# Every computer in a match does this for itself (for_guest), so the game mustn't tell the others once more.
	var works = field.script("core/net_works.gd").of(field.game()) if _knows_matches() else null
	if works != null:
		works.quiet += 1
	_ruin_now(i, damage, seed_)
	if works != null:
		works.quiet -= 1


func _knows_matches() -> bool:
	if _match_ == null:
		_match_ = field.missing(MATCH_NEEDS, {}, []).is_empty()
	return _match_


func _ruin_now(i: int, damage: int, seed_: int) -> void:
	var g: Node = field.game()
	for block in g.arena.blocks:
		if is_instance_valid(block) and is_same(block.building, g.arena.buildings[i]):
			var left := floors_left(block.layout.sections.size(), block.storeys, damage, seed_)
			for section in left.size():
				if left[section] < block.storeys:
					block.damage.fall_now(section, left[section])
			return
	if g.arena.frames[i] != null:
		# The game lets a church fall one part at a time.
		for part in MOST_PARTS:
			if g.arena.buildings[i].fallen:
				break
			g.arena.frames[i].state = field.value("world/building_frame.gd", "State", "FALLEN")
			g._collapse_building(i, null)


## How many floors each section of a block keeps, so that about `damage` percent of all is gone. The same
## numbers give the same ruin, on every PC.
static func floors_left(sections: int, floors: int, damage: int, seed_: int) -> Array:
	var left := []
	left.resize(sections)
	left.fill(floors)
	var gone := roundi(sections * floors * clampi(damage, 0, 100) / 100.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_
	var from := dice.randi_range(0, 1) * (sections - 1)     # it is worst at one end
	for n in gone:
		var best := 0
		var most := -INF
		for s in sections:
			var weight: float = left[s] - absi(s - from) * 1.3 + dice.randf() * 0.8
			if left[s] > 0 and weight > most:
				most = weight
				best = s
		left[best] -= 1
	return left


# --- Looking at what stands --------------------------------------------------------------------

## How high the ground is there: the top of a hill, or 0.
func ground_at(p: Vector2) -> float:
	return field.script("world/terraces.gd").y_at(_in_3d(p))


## What a man stands on there: the ground, or the floor of a trench.
func floor_at(p: Vector2) -> float:
	var trench = field.game().get("trench")
	var deep := 0.0
	if is_instance_valid(trench) and trench.has_method("floor_y"):
		deep = minf(trench.floor_y(_in_3d(p)), 0.0)
	return ground_at(p) + deep


## The floor of the trench beside this point. A trench isn't dug exactly along the line that was drawn.
func into_trench(p: Vector2) -> Vector2:
	for far in [0.0, 0.6, 1.2, 1.8, 2.4, 3.0, 3.6]:
		for i in 12 if far > 0.0 else 1:
			var there: Vector2 = p + Vector2.from_angle(TAU * i / 12.0) * far
			if floor_at(there) < ground_at(there) - 0.5:
				return there
	return p


## Where a ray meets the ground, or INF.
func ground_on_ray(from: Vector3, way: Vector3) -> Vector3:
	var land = field.script("world/terraces.gd").get("cur")
	if land != null and "relief" in land and land.relief.width > 0 and way.y < -0.002:
		# Hills are no steps. So the line goes down to where it is under the ground for the first time.
		var low: float = maxf(land.relief.top, 12.0) + 1.0
		var at := maxf((low - from.y) / way.y, 0.0)
		var end := from.y / -way.y
		var step := maxf(1.0, (end - at) / 400.0)
		while at < end:
			var next := minf(at + step, end)
			var p := from + way * next
			if ground_at(Vector2(p.x, p.z)) >= p.y:
				for i in 8:
					var half := (at + next) * 0.5
					p = from + way * half
					if ground_at(Vector2(p.x, p.z)) >= p.y:
						next = half
					else:
						at = half
				return from + way * next
			at = next
	var hill: Vector3 = field.script("world/terraces.gd").ray_ground(from, way)
	if hill != Vector3.INF:
		return hill
	return from + way * (from.y / -way.y) if way.y < -0.002 and from.y > 0.0 else Vector3.INF


## Grass, snow and shadows are drawn around the game's own camera. So it comes along with ours.
func follow(p: Vector2, wide: float, yaw := NAN) -> void:
	var to := Vector3(p.x, wide, p.y)
	if _followed != Vector3.INF and _followed.distance_to(to) < 2.0 and (is_nan(yaw) or absf(wrapf(yaw - _followed_yaw, -180.0, 180.0)) < 3.0):
		return
	_followed = to
	_followed_yaw = yaw if not is_nan(yaw) else 0.0
	field.game().look_at_ground(_in_3d(p))
	field.game().set_showcase_view(wide, yaw if not is_nan(yaw) else field.game()._cam_yaw)


## Somebody else moved the game's camera meanwhile.
func follow_anew() -> void:
	_followed = Vector3.INF


# --- Trees and plants, as simple as they look ----------------------------------------------------

## The game draws trees and plants simply once its own camera is so far up that this many metres fit into the picture from
## top to bottom, and in full again below the second number. While another camera looks, it takes everything for near.
const SIMPLE_PLANTS := [54.0, 48.0]
const SIMPLE_STONES := [110.0, 96.0]
## In winter it even shows a full model of each tree instead of its picture, which is meant for a look from ten metres: 78 million
## triangles over a town instead of 3 (real game, December 2026). So only those this near stay models. They are whiter than the
## pictures, so a line between the two would be seen if it lay further away. The pictures stand upright like cards, so whoever looks
## straight down gets more models.
const MODELS := 25.0
const MODELS_FROM_ABOVE := 170.0
const AT_ONCE := 100             # so many patches of plants are looked at in a frame

var _plants := []                # {"all": patches, "of": who has them} and "limits", "far" or "models"
var _plants_of                   # the ground they belong to, or null while everything is as the game has it
var _patch := Vector2i.ZERO      # which one is next
var _with_models := false        # whether the game shows its models


## Every patch is drawn as the game draws it when it looks that small. `tall`: how many metres fit into the picture, for each metre
## of distance. `down`: how steeply the camera looks down, 0 to 90. A version of the game without these names keeps everything as
## it is, only slower.
func see_from(camera: Vector3, tall: float, down := 0.0) -> void:
	var arena = field.game().get("arena")
	if not is_instance_valid(arena):
		return
	var many := AT_ONCE
	if not is_instance_valid(_plants_of) or not is_same(arena, _plants_of):
		_find_plants(arena)
		many = 1000000            # the first picture counts, too
	var growth = arena.get("growth")
	var models: bool = is_instance_valid(growth) and growth.get("_near") == true
	if models != _with_models:
		_with_models = models
		_patch = Vector2i.ZERO
		many = 1000000
	var near := lerpf(MODELS, MODELS_FROM_ABOVE, smoothstep(55.0, 80.0, down))
	while many > 0 and _patch.x < _plants.size():
		var row: Dictionary = _plants[_patch.x]
		if not is_instance_valid(row.of) or _patch.y >= row.all.size() or row.has("models") and not models:
			_patch = Vector2i(_patch.x + 1, 0)
			continue
		var x = row.all[_patch.y]
		var node := _node_of(x)
		_patch.y += 1
		many -= 1
		if node == null:
			continue
		var box: AABB = node.custom_aabb
		var at: Vector3 = camera - node.global_position
		var away: float = at.distance_to(at.clamp(box.position, box.end))
		if row.has("models"):
			# A little room between the two, or a patch at the limit would change with every small move.
			if away > near * 1.1:
				_as_models(row, x, node, false, false)
			elif away < near:
				_as_models(row, x, node, true, true)
			continue
		var bias: float = 0.0 if away * tall > row.limits[0] else 1.0 if away * tall < row.limits[1] else node.lod_bias
		if node.lod_bias != bias:
			node.lod_bias = bias
	if _patch.x >= _plants.size():
		_patch = Vector2i.ZERO


## The game looks through its own camera again, and everything is as it left it.
func see_as_before() -> void:
	if is_instance_valid(_plants_of):
		for row in _plants:
			if not is_instance_valid(row.of):
				continue
			for x in row.all:
				var node := _node_of(x)
				if node == null:
					continue
				if row.has("models"):
					_as_models(row, x, node, row.of.get("_near") == true, true)
				else:
					node.lod_bias = 0.0 if row.of.get(row.far) == true else 1.0
	_plants = []
	_plants_of = null
	_with_models = false


# Either the picture of a tree is seen and its model isn't, or the other way round. The picture throws the shadow for both.
func _as_models(row: Dictionary, patch, node: GeometryInstance3D, on: bool, seen: bool) -> void:
	var how := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if node.cast_shadow != how:
		node.cast_shadow = how
	var trees = patch.get("originals")
	if not trees is PackedInt32Array:
		return
	for i in trees:
		var tree = row.models[i] if i >= 0 and i < row.models.size() else null
		# Never by `visible`: with that the game hides the trees that have fallen.
		if is_instance_valid(tree) and tree is VisualInstance3D and tree.layers != int(seen):
			tree.layers = int(seen)


func _find_plants(arena) -> void:
	_plants = []
	_plants_of = arena
	_patch = Vector2i.ZERO
	_with_models = false
	var growth = arena.get("growth")
	if is_instance_valid(growth) and growth.get("_nodes") is Dictionary:
		if growth.get("_near_of") is Dictionary and growth.get("_near") is bool:
			for id in growth._near_of:
				if growth._nodes.get(id) is Array and growth._near_of[id] is Array:
					_plants.append({"all": growth._nodes[id], "of": growth, "models": growth._near_of[id]})
		if growth.get("_far_ids") is Dictionary and growth.get("_far") is bool:
			for id in growth._far_ids:
				if growth._nodes.get(id) is Array:
					_plants.append({"all": growth._nodes[id], "of": growth, "far": "_far", "limits": SIMPLE_PLANTS})
	if surface != null:
		_plants.append({"all": surface.planted, "of": arena, "far": "", "limits": SIMPLE_PLANTS})
	var water = arena.get("water")
	if is_instance_valid(water):
		for x in [["_level_nodes", "_far_plants", SIMPLE_PLANTS], ["_stone_nodes", "_far_stones", SIMPLE_STONES]]:
			if water.get(x[0]) is Array and water.get(x[1]) is bool:
				_plants.append({"all": water.get(x[0]), "of": water, "far": x[1], "limits": x[2]})


# A patch is the game's own entry with the node in it, or the node.
func _node_of(x) -> GeometryInstance3D:
	if not is_instance_valid(x):
		return null
	var node = x if x is Node else x.get("node")
	return node if is_instance_valid(node) and node is GeometryInstance3D and node.is_inside_tree() else null


## The building of the map at a point, in the words of the survey, or {}. Buildings we added aren't among them.
func house_at(p: Vector2) -> Dictionary:
	var arena = field.game().arena
	var house = arena.building_at(_in_3d(p), 0.0)
	if house == null:
		return {}
	var i: int = arena.buildings.find(house)
	for id in _built:
		if id.begins_with("buildings.") and _built[id].get("index", -1) == i:
			return {}
	var out := {"at": [snappedf(house.centre.x, 0.1), snappedf(house.centre.z, 0.1)], "size": [snappedf(house.rect.size.x, 0.1), snappedf(house.rect.size.y, 0.1)],
		"facing": 0, "kind": "house", "floors": 1}
	if house.is_church:
		out.kind = "church"
	elif house.is_barn:
		out.kind = "barn"
	for block in arena.blocks:
		if is_instance_valid(block) and is_same(block.building, house):
			out.kind = "block"
			out.floors = block.storeys
	return out


## Whether both points are in one building.
func is_same_house(a: Vector2, b: Vector2) -> bool:
	var arena = field.game().arena
	if a.distance_to(b) < 2.0:
		return true
	var house = arena.building_at(_in_3d(a), 0.0)
	return house != null and is_same(house, arena.building_at(_in_3d(b), 0.0))


## How high a building of a scenario is, about.
static func height_of(entry: Dictionary) -> float:
	# The walk view asks for whatever is in the file, also if it's damaged.
	var kind := str(entry.get("kind"))
	var damage = entry.get("damage")
	var floors = entry.get("floors")
	if (damage is float or damage is int) and damage >= 100:
		return 1.5
	if kind == "block":
		return FLOOR * (clampi(int(floors), 1, 100) if floors is float or floors is int else 5) + 1.0
	return 12.0 if kind == "church" else 6.0 + (FLOOR if (floors is float or floors is int) and floors >= 2 else 0.0)
