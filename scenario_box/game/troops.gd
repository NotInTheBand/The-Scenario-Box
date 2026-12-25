extends Node3D
## Shows in the walk view who stands where at the start of the scenario being built: men and vehicles in the places of their
## groups, see-through, because nobody has been placed yet. It only looks at the scenario. Groups far from the camera are left
## out, and view_3d.gd shows a sign for every group in any case.

const FAR := 220.0               # metres
const MOST := 14                 # groups at a time, the nearest ones
const AGAIN := 0.08              # seconds between two looks at the scenario

var camera: Camera3D
var field
var map_data: RefCounted
var ground: Callable
var ghosts_script: GDScript
var teams := {}

var _shown := {}                 # group -> its ghosts
var _wait := 0.0


## Every frame. `in_hand`: groups at the pointer that nobody has put down yet.
func show_groups(scenario: Dictionary, seconds: float, in_hand := []) -> void:
	_wait -= seconds
	if _wait > 0.0:
		return
	_wait = AGAIN
	var near := []
	var groups = scenario.get("groups")
	for n in (groups if groups is Dictionary else {}):
		var e = groups[n]
		if not e is Dictionary or not e.get("units") is Array:
			continue
		var at := _stands(e.get("at"), scenario.get("places"))
		if at == Vector2.INF:
			continue
		var far := camera.global_position.distance_to(Vector3(at.x, 0.0, at.y))
		if far < FAR:
			near.append([far, n, at])
	near.sort()
	var now := {}
	for x in near.slice(0, MOST):
		now[x[1]] = x[2]
	var held := {}
	for e in in_hand.slice(0, MOST):
		if e.get("units") is Array and map_data.is_point(e.get("at")):
			var n := "in the hand %d" % held.size()             # no group can have such a name
			held[n] = e
			now[n] = map_data.point(e.at)
	for n in _shown.keys():
		if not now.has(n):
			_shown[n].queue_free()
			_shown.erase(n)
	var own = scenario.get("unit_types")
	for n in now:
		_put(n, held[n] if held.has(n) else groups[n], now[n], own if own is Dictionary else {})


# Most missions put their groups at a named place, not at a point. On a route they begin at its first point, as in the battle.
func _stands(at: Variant, places: Variant) -> Vector2:
	if at is String and places is Dictionary and places.get(at) is Dictionary:
		var place: Dictionary = places[at]
		at = place.get("at")
		if at == null and place.get("path") is Array and not place.path.is_empty():
			at = place.path[0]
	return map_data.point(at) if map_data.is_point(at) else Vector2.INF


func _put(n: String, e: Dictionary, middle: Vector2, own: Dictionary) -> void:
	if not _shown.has(n):
		_shown[n] = ghosts_script.new()
		_shown[n].setup(field)
		add_child(_shown[n])
	var side = e.get("side")
	var team: int = teams.get(side, 0) if side is String else 0
	var facing = e.get("facing")
	var turned := deg_to_rad(float(facing)) if facing is float or facing is int else 0.0
	var men := []
	var hulls := []
	for spot in ghosts_script.formation(e.units, map_data.units, own):
		var p: Vector2 = middle + spot[0].rotated(turned)
		var there := Vector3(p.x, ground.call(p), p.y)
		if spot.size() > 2 and field.HULLS.has(spot[2]):
			hulls.append([field.hull_number(team, spot[2], spot[3]), team, there, Basis(Vector3.UP, -turned)])
		elif spot.size() == 2:
			men.append([there, Vector3(sin(turned), 0.0, -cos(turned))])
	_shown[n].put(team, men, hulls, true)
