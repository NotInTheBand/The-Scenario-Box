extends RefCounted
## Builds the fords of drawn land (`format/fords.gd`): the bed comes up to under the knees and the banks slope gently,
## so that men and vehicles go through. For that our own water takes the place of the game's before it is filled.

const NEEDS := {
	"world/water.gd": ["_rasterise", "ground_y", "_mesh_blocks", "_bridge_near", "_mesh_cells", "_cell_world", "edge_at", "depth_at", "_cx", "_cz",
		"_n", "_sd", "_dep", "_blocks_ok", "_bank_cache", "open_edge", "generate"],
	"world/arena.gd": ["water"],
}
const PARTS := {"world/water.gd": ["WADE_DEPTH", "HULL_KEEP", "SHORE_Y", "LIP_Y", "HOLE_PAD"]}

const WATER := """extends "res://scripts/world/water.gd"
const SHALLOW := 0.3            # metres of water over the bed
const OPEN := 0.8               # so much has to belong to a ford before vehicles may drive there

var fords := []                 # as format/fords.gd finds them
var shape                       # format/fords.gd
var _way := PackedByteArray()   # 1 where vehicles go through


func _rasterise() -> void:
	super()
	_way.resize(_sd.size())
	_way.fill(0)
	for ford in fords:
		for j in range(_cz(ford.box.position.y), _cz(ford.box.end.y) + 1):
			for i in range(_cx(ford.box.position.x), _cx(ford.box.end.x) + 1):
				var part: float = shape.share(ford, _cell_world(i, j))
				if part <= 0.0:
					continue
				var k := j * _n + i
				if part >= OPEN:
					_way[k] = 1
				if _dep[k] > SHALLOW:
					_dep[k] = lerpf(_dep[k], SHALLOW, part)
				# Whoever asks where the land ends gets the answer that it goes on.
				if _sd[k] <= 0.0 and part >= OPEN and _dep[k] <= WADE_DEPTH:
					_sd[k] = 0.01


func ground_y(p: Vector2) -> float:
	var y := super(p)
	for ford in fords:
		var part: float = shape.share(ford, p)
		if part > 0.0:
			var up := clampf((edge_at(p) - 0.3) / (HOLE_PAD - 0.6), 0.0, 1.0)
			y = lerpf(y, SHORE_Y - depth_at(p) + (LIP_Y - SHORE_Y) * up, part)
	return y


func _mesh_blocks() -> void:
	if _blocks_ok:
		return
	super()
	if _way.has(1):
		_bank_cache = _mesh_cells(func(k: int) -> bool: return _sd[k] < HULL_KEEP and _dep[k] <= WADE_DEPTH and _way[k] == 0)


func _bridge_near(p: Vector2, crossings: Array, pad: float) -> bool:
	for ford in fords:
		if shape.share(ford, p) > 0.0:
			return true
	return super(p, crossings, pad)
"""

var theirs: Callable            # path -> the game's script, as in country.gd
var shape                       # format/fords.gd
var why := ""

var _script: GDScript
var _arena
var _fords := []


func setup(get_script_of: Callable, shape_) -> void:
	theirs = get_script_of
	shape = shape_


## From now on, the water of `arena` gets these fords. Has to come before the game fills it.
func wait_for(arena: Node, fords: Array) -> bool:
	let_go()
	if fords.is_empty():
		return true
	if _script == null:
		_script = GDScript.new()
		_script.source_code = WATER
		if _script.reload() != OK:
			_script = null
	if _script == null or arena == null or arena.get("water") != null:
		why = "The rivers of this version of the game work differently, so there are no fords."
		return false
	_arena = arena
	_fords = fords
	arena.child_entered_tree.connect(_look)
	return true


func let_go() -> void:
	if is_instance_valid(_arena) and _arena.child_entered_tree.is_connected(_look):
		_arena.child_entered_tree.disconnect(_look)
	_arena = null
	_fords = []


func _look(node: Node) -> void:
	if node != _arena.get("water") or node.get_script() == _script:
		return
	var ours = _script.new()
	ours.fords = _fords
	ours.shape = shape
	ours.open_edge = node.open_edge
	node.name = "WaterBefore"
	ours.name = "Water"
	var arena = _arena
	let_go()
	arena.water = ours
	arena.add_child(ours)
	node.queue_free()
