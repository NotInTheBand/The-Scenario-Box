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
const MOST := 40                 # that one step brings down
const MOST_KEPT := 64            # places whose buildings are remembered. A place that goes with a group is always another one
const NEXT_PART := 0.8            # seconds of warning before the next part of a building that falls bit by bit
const MOST_PARTS := 60           # of one building, in case an update lets one stand for ever
const APART := 0.3               # seconds between two that fall, so that a village doesn't come down in one moment
const TAKEN := &"scenario_box_taken"     # on a house that the scenario took away. The game keeps it in its list, as fallen

var works := true                # false if this version of the game lacks something
var field

var _coming_down := {}           # number of a building that should fall -> how many more parts of it at most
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
