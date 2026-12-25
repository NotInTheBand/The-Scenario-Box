extends RefCounted
## Leads roads around a lake or a marsh, along its shore. It only says how the roads would run then, and changes nothing.
## It knows no window and no game.

const SHORE := 10.0             # metres between the water and the edge of the road
const LOOSE := 3.0              # so far may the new way lie beside the exact shore, for fewer points

var map_data: RefCounted


## {road: its new points} for those that run into the water. `roads` and `lake` are entries as in `map.country`.
## A road that begins or ends in the water ends at the shore, and on along it if that is the way to the others.
## One that lies in the water with both ends gives an empty list. `half` is half the size of the map. Of `others`, more
## water, whatever leaves no room for a road beside this lake counts as one with it.
func around(lake: Dictionary, roads: Dictionary, half := INF, others := []) -> Dictionary:
	var wide: float = map_data.width_of("country.roads", {}) * 0.5
	var edges := _outside(lake, wide + SHORE)
	var wet := _outside(lake, wide)
	if edges.is_empty() or wet.is_empty():
		return {}
	edges.sort_custom(func(a: PackedVector2Array, b: PackedVector2Array) -> bool: return map_data.length_of(a) > map_data.length_of(b))
	var all: PackedVector2Array = edges[0]
	var left := others.duplicate()
	var grown := true
	while grown:
		grown = false
		for other in left.duplicate():
			var its := _outside(other, wide + SHORE) if other is Dictionary else []
			if its.is_empty() or Geometry2D.intersect_polygons(all, its[0]).is_empty():
				continue
			var both := Geometry2D.merge_polygons(all, its[0]).filter(func(e: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(e))
			if both.size() == 1:
				all = both[0]
				wet.append_array(_outside(other, wide))
				left.erase(other)
				grown = true
	var shore := Shore.new(all)
	var out := {}
	var ends := []              # [road, where on the shore, is it the road's beginning]
	var laid := []              # stretches of the shore that have a road now: [from, how far]
	for n in roads:
		var line: PackedVector2Array = map_data.points_of("country.roads", roads[n]) if roads[n] is Dictionary else PackedVector2Array()
		if line.size() < 2 or not _is_wet(line, wet):
			continue
		var cuts := shore.crossings(line)
		var starts_in := Geometry2D.is_point_in_polygon(line[0], shore.edge)
		var ends_in := Geometry2D.is_point_in_polygon(line[-1], shore.edge)
		if cuts.is_empty():
			out[n] = PackedVector2Array()
			continue
		if not starts_in and not ends_in:
			var from: Array = cuts[0]
			var to: Array = cuts[-1]
			var way := shore.shorter(from[2], to[2], half)
			laid.append(way)
			out[n] = _joined([line.slice(0, from[0]), shore.along(way[0], way[1]), line.slice(to[0])])
			continue
		# Between two ends in the water there may be a dry stretch, and that is what stays.
		if starts_in and ends_in and cuts.size() >= 2:
			out[n] = _joined([PackedVector2Array([cuts[0][1]]), line.slice(cuts[0][0], cuts[-1][0]), PackedVector2Array([cuts[-1][1]])])
			ends.append([n, cuts[0][2], true])
			ends.append([n, cuts[-1][2], false])
		elif starts_in:
			out[n] = _joined([PackedVector2Array([cuts[-1][1]]), line.slice(cuts[-1][0])])
			ends.append([n, cuts[-1][2], true])
		else:
			out[n] = _joined([line.slice(0, cuts[0][0]), PackedVector2Array([cuts[0][1]])])
			ends.append([n, cuts[0][2], false])
	# Roads that met in the water meet at the shore: each goes on to the nearest one that is there already.
	for one in ends if ends.size() > 1 or not laid.is_empty() else []:
		if laid.is_empty():
			laid.append([one[1], 0.0])
			continue
		var best := []
		for way in laid:
			for at in [way[0], way[0] + way[1]]:
				var on := shore.shorter(one[1], at, half)
				if best.is_empty() or absf(on[1]) < absf(best[1]):
					best = on
			if shore.is_on(way, one[1]):
				best = [one[1], 0.0]
		laid.append(best)
		if absf(best[1]) > 0.5:
			var more := shore.along(best[0], best[1])
			if one[2]:
				more.reverse()
				out[one[0]] = _joined([more, out[one[0]]])
			else:
				out[one[0]] = _joined([out[one[0]], more])
	return out


## Where this road goes into the water for the first time and where it comes out for good, or nothing if it begins or ends there.
func banks(lake: Dictionary, road: PackedVector2Array) -> PackedVector2Array:
	var edges := _outside(lake, 0.0)
	if edges.is_empty() or road.size() < 2 or Geometry2D.is_point_in_polygon(road[0], edges[0]) or Geometry2D.is_point_in_polygon(road[-1], edges[0]):
		return PackedVector2Array()
	var cuts := Shore.new(edges[0]).crossings(road)
	return PackedVector2Array([cuts[0][1], cuts[-1][1]]) if cuts.size() > 1 else PackedVector2Array()


## The road on this bridge: straight from one end to the other, and as it was before and after. `span` runs the same way as the road.
func over(road: PackedVector2Array, span: PackedVector2Array) -> PackedVector2Array:
	var way := (span[1] - span[0]).normalized()
	var into := _first_beside(road, span)
	var back := _first_beside(_backwards(road), _backwards(span))
	var before := road.slice(0, into)
	var after := _backwards(_backwards(road).slice(0, back))
	# What lies beside the bridge or beyond its end would lead back.
	while before.size() > 1 and (before[-1] - span[0]).dot(way) > -4.0:
		before.remove_at(before.size() - 1)
	while after.size() > 1 and (after[0] - span[1]).dot(way) < 4.0:
		after.remove_at(0)
	return _joined([before, span, after])


# The number of the first point behind the spot where the road comes closest to the beginning of the bridge.
static func _first_beside(road: PackedVector2Array, span: PackedVector2Array) -> int:
	var best := INF
	var out := 1
	for i in range(1, road.size()):
		var far := Geometry2D.get_closest_point_to_segment(span[0], road[i - 1], road[i]).distance_to(span[0])
		if far < best - 0.01:
			best = far
			out = i
	return out


static func _backwards(line: PackedVector2Array) -> PackedVector2Array:
	var out := line.duplicate()
	out.reverse()
	return out


func _outside(lake: Dictionary, more: float) -> Array:
	return map_data.rim("country.lakes", lake, more).filter(func(e: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(e))


static func _is_wet(line: PackedVector2Array, wet: Array) -> bool:
	return wet.any(func(edge: PackedVector2Array) -> bool:
		return not Geometry2D.intersect_polyline_with_polygon(line, edge).is_empty())


static func _joined(parts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for part in parts:
		for p in part:
			if out.is_empty() or out[-1].distance_to(p) > 0.5:
				out.append(p)
	return out


## The line along the shore, on which every spot is so many metres from its beginning.
class Shore:
	var edge: PackedVector2Array
	var at := PackedFloat32Array()        # metres to each corner
	var long := 0.0

	func _init(the_edge: PackedVector2Array) -> void:
		edge = the_edge
		for i in edge.size():
			at.append(long)
			long += edge[i].distance_to(edge[(i + 1) % edge.size()])

	## Where the line goes over the shore, in its order: [number of its next point, the spot, metres along the shore].
	func crossings(line: PackedVector2Array) -> Array:
		var out := []
		for i in range(1, line.size()):
			var here := []
			for k in edge.size():
				var hit: Variant = Geometry2D.segment_intersects_segment(line[i - 1], line[i], edge[k], edge[(k + 1) % edge.size()])
				if hit != null:
					here.append([i, hit, at[k] + edge[k].distance_to(hit)])
			here.sort_custom(func(a: Array, b: Array) -> bool: return a[1].distance_squared_to(line[i - 1]) < b[1].distance_squared_to(line[i - 1]))
			out.append_array(here)
		return out

	## [from, metres, below zero the other way round]: the shorter way that stays on the map.
	func shorter(from: float, to: float, half: float) -> Array:
		var on := fposmod(to - from, long)
		var ways := [[from, on], [from, on - long]]
		if on > long * 0.5:
			ways.reverse()
		for way in ways:
			if Array(along(way[0], way[1])).all(func(p: Vector2) -> bool: return absf(p.x) < half - 5.0 and absf(p.y) < half - 5.0):
				return way
		return ways[0]

	func is_on(way: Array, spot: float) -> bool:
		return fposmod(spot - way[0], long) <= way[1] if way[1] >= 0.0 else fposmod(way[0] - spot, long) <= -way[1]

	func along(from: float, far: float) -> PackedVector2Array:
		var out := PackedVector2Array([spot(from)])
		var inner := []
		for i in edge.size():
			var gone := fposmod(at[i] - from, long) if far >= 0.0 else fposmod(from - at[i], long)
			if gone > 0.5 and gone < absf(far) - 0.5:
				inner.append([gone, edge[i]])
		inner.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for one in inner:
			out.append(one[1])
		out.append(spot(from + far))
		return _fewer(out)

	func spot(metres: float) -> Vector2:
		metres = fposmod(metres, long)
		for i in edge.size():
			var part := edge[i].distance_to(edge[(i + 1) % edge.size()])
			if metres <= at[i] + part and part > 0.0:
				return edge[i].lerp(edge[(i + 1) % edge.size()], (metres - at[i]) / part)
		return edge[0]

	# Goes on from each point as far as a straight line stays close to what it leaves out.
	func _fewer(line: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array([line[0]])
		var from := 0
		while from < line.size() - 1:
			var to := from + 1
			while to + 1 < line.size() and _is_close(line, from, to + 1):
				to += 1
			out.append(line[to])
			from = to
		return out

	func _is_close(line: PackedVector2Array, from: int, to: int) -> bool:
		for i in range(from + 1, to):
			if Geometry2D.get_closest_point_to_segment(line[i], line[from], line[to]).distance_to(line[i]) > LOOSE:
				return false
		return true
