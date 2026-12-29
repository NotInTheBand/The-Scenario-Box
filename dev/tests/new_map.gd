extends SceneTree
## When "Play again" can have the ground that is there, and when it needs a new map. Buildings and bridges are made up here.
## Run it after a change to `look_at_new_map` and `lost_since` in game/buildings.gd, or to `again_needs_map` in game/battle.gd.

class House extends RefCounted:
	var centre := Vector3.ZERO
	var rect := Rect2()
	var fallen := false


class Frame extends RefCounted:
	var state := 0


class Sections extends RefCounted:
	var sections := [0, 1]


class Block extends Node:
	var building: House
	var layout := Sections.new()
	var storeys := 2
	var cell := PackedByteArray([1, 1, 1, 1, 1, 1])
	func chunk_index(s: int, k: int) -> int: return s * 3 + k


class Crossing extends Node:
	var share := 1.0
	func whole_share() -> float: return share
	func footprint_rects() -> Array[Rect2]: return [Rect2(-20, -204, 40, 8)]


class Arena extends Node:
	var buildings := []
	var frames := []
	var blocks := []
	var bridges := []


class Game extends Node:
	var arena := Arena.new()


class Field extends RefCounted:
	var g := Game.new()
	var lacks := []                  # files that an update has changed
	func game() -> Node: return g
	func value(_path: String, _list: String, _n: String) -> int: return 0
	func missing(needs: Dictionary, _values := {}, _more := []) -> Array: return needs.keys().filter(func(path): return path in lacks)


var _bad := 0
var _field := Field.new()
var _buildings

const HERE := [Vector3(100, 0, 0), 20.0]
const THERE := [Vector3(300, 0, 0), 20.0]
const RIVER := [Vector3(0, 0, -200), 14.0]


func _init() -> void:
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("../../scenario_box/game/buildings.gd"))
	script.reload()
	_buildings = script.new()
	_buildings.setup(_field)
	_town()
	_check("nothing fell", not _lost([HERE, THERE], [RIVER]))
	_field.g.arena.buildings[1].fallen = true
	_check("one fell that the story doesn't name", not _lost([HERE]))
	_check("one fell that it names", _lost([THERE]))
	_check("it names one that nobody can tell beforehand", _lost([null]))
	_check("the story names none", not _lost([]))
	_buildings.look_at_new_map()
	_check("the same ground once more forgets nothing", _lost([THERE]))
	_town()
	_check("a new map is whole", not _lost([THERE, null], [RIVER]))

	_town(true)
	_check("a ruin of the map itself doesn't count", not _lost([THERE, null]))
	_field.g.arena.frames[0].state = 1
	_check("one that is just coming down counts", _lost([HERE]))

	_town()
	var block := Block.new()
	block.building = _field.g.arena.buildings[1]
	_field.g.arena.frames[1] = null
	_field.g.arena.blocks.append(block)
	_check("a block that stands", not _lost([THERE]))
	block.cell[4] = 0
	_check("a block of which a part came down", _lost([THERE]))
	_buildings._seen_whole = 0
	_buildings.look_at_new_map()
	_check("a block that the map had like that", not _lost([THERE]))
	block.cell[1] = 0
	_check("and that was hit once more", _lost([THERE]))
	_town()
	block.free()

	var bridge: Crossing = _field.g.arena.bridges[0]
	bridge.share = 0.97
	_check("a hole in a bridge", not _lost([], [RIVER]))
	bridge.share = 0.66
	_check("a bridge that is down", _lost([], [RIVER]))
	_check("a bridge that the mission doesn't name", not _lost([], [HERE]))
	_check("a large place that only touches it", not _lost([], [[Vector3(0, 0, 100), 400.0]]))
	bridge.set_meta(&"scenario_box_rebuilt", true)
	_check("a bridge that we build anew ourselves", not _lost([], [RIVER]))

	var other: Object = script.new()
	other.setup(_field)
	_check("whoever hasn't seen the map being built can't know", other.lost_since([HERE], []) and not other.lost_since([], [RIVER]))
	_field.lacks = ["world/bridge.gd"]
	other.look_at_new_map()
	_check("without the names for bridges the rest still works", not other.lost_since([HERE, THERE], [RIVER]))
	_field.g.arena.free()
	_field.g.free()
	print("new_map: %s" % ("all fine" if _bad == 0 else "%d wrong" % _bad))
	quit(mini(_bad, 1))


func _lost(falls: Array, places := []) -> bool:
	return _buildings.lost_since(falls, places)


# Two houses and a bridge on new ground. `ruined`: the second is a ruin already.
func _town(ruined := false) -> void:
	for b in _field.g.arena.bridges:
		b.free()
	_field.g.arena.free()
	_field.g.arena = Arena.new()
	for x in [100, 300]:
		var h := House.new()
		h.centre = Vector3(x, 0, 0)
		h.rect = Rect2(x - 5, -5, 10, 10)
		_field.g.arena.buildings.append(h)
		_field.g.arena.frames.append(Frame.new())
	_field.g.arena.buildings[1].fallen = ruined
	_field.g.arena.bridges.append(Crossing.new())
	_buildings.look_at_new_map()


func _check(what: String, good: bool) -> void:
	print("  %s  %s" % ["ok  " if good else "WRONG", what])
	_bad += 0 if good else 1
