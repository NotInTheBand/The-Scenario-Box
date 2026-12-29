extends RefCounted
## The buildings of a running battle: whether those in a place still stand, and bringing them down. They fall in the game's
## own way, so men run out in time, and the game itself tells the other players. Everything it needs is in NEEDS.
## (land.gd ruins buildings before the battle, at once and without a sound.)

const NEEDS := {
	"world/arena.gd": ["buildings", "frames", "blocks"],
	"world/building.gd:Building": ["centre", "rect", "fallen"],
	"world/building_frame.gd": ["state", "warn_t", "condemn"],
	"world/panel_block.gd": ["building", "layout", "damage"],
	"world/panel_layout.gd": ["sections"],
	"world/panel_damage.gd": ["condemn"],
}
const GAME_NEEDS := ["_condemn_building"]
const VALUES := {"world/building_frame.gd": {"State": ["SOUND"]}}
## Only for whether the ground can be used once more. Without them a block or a bridge isn't looked at so closely.
const BLOCK_NEEDS := {"world/panel_block.gd": ["building", "layout", "storeys", "chunk_index", "cell"], "world/panel_layout.gd": ["sections"]}
const BRIDGE_NEEDS := {"world/arena.gd": ["bridges"], "world/bridge.gd": ["footprint_rects", "whole_share"]}
const HOLES := 0.05              # as much of a bridge may be missing without it counting as down
const REBUILT := &"scenario_box_rebuilt"     # on a bridge that props.gd builds anew by itself when it was hit
const NEAR_BRIDGE := 30.0        # metres. A larger place that a bridge touches isn't there for the bridge
const MOST := 40                 # that one step brings down
const MOST_KEPT := 64            # places whose buildings are remembered. A place that goes with a group is always another one
const NEXT_PART := 0.8            # seconds of warning before the next part of a building that falls bit by bit
const MOST_PARTS := 60           # of one building, in case an update lets one stand for ever
const APART := 0.3               # seconds between two that fall, so that a village doesn't come down in one moment
const TAKEN := &"scenario_box_taken"     # on a house that the scenario took away. The game keeps it in its list, as fallen

var works := true                # false if this version of the game lacks something
var field

var _down_before := {}           # what was missing when the map had been built: id of a building or bridge -> how much
var _looks_now := false
var _seen_whole := 0             # the ground that `_down_before` belongs to
var _coming_down := {}           # number of a building that should fall -> how many more parts of it at most
var _knows_blocks = null          # null until somebody asks
var _knows_bridges = null
var _in := {}                    # [middle, radius] -> their numbers. Buildings stay where they are, places mostly, too
var _in_arena := [0, 0]          # the ground that `_in` belongs to, and how many buildings it had


func setup(field_: RefCounted) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, VALUES, GAME_NEEDS)


## The numbers of all buildings with their middle in this circle, or around the middle of it. In ruins or not.
func at(middle: Vector3, radius: float) -> Array:
	var out := []
	var g: Node = field.game()
	if g == null or not is_instance_valid(g.arena):
		return out
	var all: Array = g.arena.buildings
	var now := [g.arena.get_instance_id(), all.size()]
	if now != _in_arena or _in.size() > MOST_KEPT:
		_in = {}
		_in_arena = now
	var here := Vector2(middle.x, middle.z)
	var key := Vector3(here.x, here.y, radius)
	if _in.has(key):
		return _in[key]
	var most := radius * radius
	for i in all.size():
		var b = all[i]
		if b == null or b.has_meta(TAKEN):
			continue
		if Vector2(b.centre.x, b.centre.z).distance_squared_to(here) <= most or b.rect.has_point(here):
			out.append(i)
	_in[key] = out
	return out


## Whether there were buildings in this place and none of them stands any more. One of which a part stands still stands.
func ruined(middle: Vector3, radius: float) -> bool:
	var here := at(middle, radius)
	return not here.is_empty() and here.all(func(i: int) -> bool: return field.game().arena.buildings[i].fallen)


## Lets the buildings in this place come down, those in the middle first. How many there were to fall.
func bring_down(middle: Vector3, radius: float) -> int:
	var g: Node = field.game()
	var all: Array = at(middle, radius).filter(func(i: int) -> bool: return not g.arena.buildings[i].fallen)
	all.sort_custom(func(a: int, b: int) -> bool:
		return g.arena.buildings[a].centre.distance_squared_to(middle) < g.arena.buildings[b].centre.distance_squared_to(middle))
	var fell := 0
	for i in all.slice(0, MOST):
		if _condemn(g, i, fell * APART):
			fell += 1
			if g.arena.frames[i] != null:         # sections of a block know by themselves
				_coming_down[i] = MOST_PARTS
	return fell


## Goes on with buildings of which the game lets only a part fall at a time, such as churches. In every tick of the battle.
## Each part falls as an event of its own, so that the others in a match see the same.
func tick() -> void:
	if _coming_down.is_empty() or not works:
		return
	var g: Node = field.game()
	for i in _coming_down.keys():
		if i >= g.arena.buildings.size() or g.arena.buildings[i] == null or g.arena.buildings[i].fallen or _coming_down[i] <= 0:
			_coming_down.erase(i)
		elif _is_sound(g.arena.frames[i]):
			_coming_down[i] -= 1
			g.arena.frames[i].condemn()
			g.arena.frames[i].warn_t = NEXT_PART
			g._condemn_building(i)


## For a save: the numbers of those that are still coming down.
func coming_down() -> Array:
	return _coming_down.keys()


## `them` comes from a save, so nothing in it is trusted. An empty list forgets those of the battle before.
func come_down(them) -> void:
	_coming_down = {}
	for i in them if them is Array else []:
		if i is int and i >= 0 and _coming_down.size() < MOST:
			_coming_down[i] = MOST_PARTS


## To be called once a map stands and everything is built on it. On the same ground once more it changes nothing,
## so that ruins of the first battle never count as part of the map.
func look_at_new_map() -> void:
	var g: Node = field.game()
	if not works or g == null or not is_instance_valid(g.arena) or g.arena.get_instance_id() == _seen_whole:
		return
	_seen_whole = g.arena.get_instance_id()
	_down_before = {}
	_looks_now = true
	for i in g.arena.buildings.size():
		if g.arena.buildings[i] != null:
			_down_before[g.arena.buildings[i].get_instance_id()] = _missing_of(g, i)
	for b in _bridges(g):
		_down_before[b.get_instance_id()] = 1.0 - b.whole_share()
	_looks_now = false


## Whether something that the story needs was destroyed since the map was built, so that it can't begin once more on this ground.
## `falls`: [middle, radius] of the places whose buildings it asks about or brings down, or null for a place that nobody
## can tell beforehand. Then any building counts. `places`: the same for all its places, for the bridges.
func lost_since(falls: Array, places: Array) -> bool:
	var g: Node = field.game()
	if not works or g == null or not is_instance_valid(g.arena):
		return false
	if g.arena.get_instance_id() != _seen_whole:
		return not falls.is_empty()
	for aim in falls:
		for i in g.arena.buildings.size() if aim == null else at(aim[0], aim[1]):
			var b = g.arena.buildings[i]
			if b != null and not b.has_meta(TAKEN) and _missing_of(g, i) > _down_before.get(b.get_instance_id(), 0.0):
				return true
	for b in _bridges(g):
		if not b.has_meta(REBUILT) and 1.0 - b.whole_share() > _down_before.get(b.get_instance_id(), 0.0) + HOLES:
			var parts: Array = b.footprint_rects()
			for aim in places:
				var here := Vector2(aim[0].x, aim[0].z)
				if parts.any(func(r: Rect2) -> bool: return here.distance_to(here.clamp(r.position, r.end)) <= minf(aim[1], NEAR_BRIDGE)):
					return true
	return false


# How much of a building is in ruins or about to be: 0 for one that stands, INF for one that is down, and between them
# the parts of a block that came down.
func _missing_of(g: Node, i: int) -> float:
	var b = g.arena.buildings[i]
	if b.fallen or _coming_down.has(i) or g.arena.frames[i] != null and not _is_sound(g.arena.frames[i]):
		return INF
	for block in g.arena.blocks:
		if is_instance_valid(block) and is_same(block.building, b):
			if _knows_blocks == null:
				_knows_blocks = field.missing(BLOCK_NEEDS, {}, []).is_empty()
			if not _knows_blocks:
				return 0.0 if _looks_now else 1.0          # nobody can tell, so it counts as hurt
			var gone := 0.0
			for s in block.layout.sections.size():
				for k in block.storeys:
					if block.cell[block.chunk_index(s, k)] == 0:
						gone += 1.0
			return gone
	return 0.0


func _bridges(g: Node) -> Array:
	if _knows_bridges == null:
		_knows_bridges = field.missing(BRIDGE_NEEDS, {}, []).is_empty()
	return g.arena.bridges.filter(func(b) -> bool: return is_instance_valid(b)) if _knows_bridges else []


func _is_sound(frame) -> bool:
	return frame != null and frame.state == field.value("world/building_frame.gd", "State", "SOUND")


func _condemn(g: Node, i: int, later: float) -> bool:
	for block in g.arena.blocks:
		if is_instance_valid(block) and is_same(block.building, g.arena.buildings[i]):
			for section in block.layout.sections.size():
				block.damage.condemn(section, 0, 1.2 + later + section * 0.6)
			return true
	var frame = g.arena.frames[i]
	if not _is_sound(frame):
		return false
	frame.condemn()
	frame.warn_t += later
	g._condemn_building(i)
	return true
