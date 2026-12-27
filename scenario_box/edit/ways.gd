extends RefCounted
## Works on lines of the land that lead somewhere: rounds the bends of a road or a river, and finds the best way for a road from a
## town to the roads that are there. It only says how a line would run, and changes nothing. It knows no window and no game.

const TOUCHES := 4.0            # metres: a line that comes this near to a bend meets it there, so that point has to stay
const SHARP := 30.0             # degrees: a bend below this is round enough
const CUT := 80.0               # metres: no corner is cut further back than this
const CLOSE := 0.8              # so far may a point lie beside the line and still be left out
const EVERY := 12.0             # metres between two places on a road that are looked at
const TRIES := 400              # of those, the nearest ones
const OVER_WATER := 180.0       # metres of detour that a bridge is worth

var map_data: RefCounted


## The same line with round bends. Its ends stay, and so do all points for which `stays` (a list of places) says so. At most `most`
## points. A line without a sharp bend comes back as it was.
func rounded(line: PackedVector2Array, stays := [], most := 64) -> PackedVector2Array:
	if not has_corners(line, stays):
		return line
	var out := PackedVector2Array([line[0]])
	for i in range(1, line.size() - 1):
		var p := line[i]
		if not _is_corner(line, i, stays):
			out.append(p)
			continue
		var before := line[i - 1] - p
		var after := line[i + 1] - p
		# Half of each side at most, so that two bends in a row share what lies between them.
		var back := minf(CUT, minf(before.length(), after.length()) * 0.5)
		var a := p + before.normalized() * back
		var b := p + after.normalized() * back
		for k in 7:
			var t := k / 6.0
			out.append(a.lerp(p, t).lerp(p.lerp(b, t), t))
	out.append(line[-1])
	var room := CLOSE
	var fewer := _without_close(out, room, stays)
	while fewer.size() > most and room < 20.0:
		room *= 1.5
		fewer = _without_close(out, room, stays)
	return fewer if fewer.size() <= most else line


func has_corners(line: PackedVector2Array, stays := []) -> bool:
	for i in range(1, line.size() - 1):
		if _is_corner(line, i, stays):
			return true
	return false


static func _is_corner(line: PackedVector2Array, i: int, stays: Array) -> bool:
	var before := line[i] - line[i - 1]
	var after := line[i + 1] - line[i]
	if minf(before.length(), after.length()) < 15.0 or rad_to_deg(absf(before.angle_to(after))) < SHARP:
		return false
	return not stays.any(func(p: Vector2) -> bool: return p.distance_to(line[i]) < TOUCHES)


# The most distant point of a stretch stays, and so on in both halves.
static func _without_close(line: PackedVector2Array, room: float, stays: Array) -> PackedVector2Array:
	var keep := {0: true, line.size() - 1: true}
	for i in line.size():
		if stays.any(func(p: Vector2) -> bool: return p.distance_to(line[i]) < 0.1):
			keep[i] = true
	var fixed := keep.keys()
	fixed.sort()
	var open := []
	for i in range(1, fixed.size()):
		open.append([fixed[i - 1], fixed[i]])
	while not open.is_empty():
		var part: Array = open.pop_back()
		var far := room
		var which := -1
		for i in range(part[0] + 1, part[1]):
			var d := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[part[0]], line[part[1]]))
			if d > far:
				far = d
				which = i
		if which > 0:
			keep[which] = true
			open.append([part[0], which])
			open.append([which, part[1]])
	var out := PackedVector2Array()
	for i in line.size():
		if keep.has(i):
			out.append(line[i])
	return out


## Places on this line where others of the same land meet it: the ends of the others, and points that both have.
func meetings(line: PackedVector2Array, others: Array) -> Array:
	var out := []
	for other: PackedVector2Array in others:
		for i in other.size():
			for p in line:
				if p.distance_to(other[i]) < TOUCHES:
					out.append(p)
	return out


## Does a road lead to this place already?
func is_reached(at: Vector2, reach: float, roads: Array) -> bool:
	for road: PackedVector2Array in roads:
		for i in range(1, road.size()):
			if Geometry2D.get_closest_point_to_segment(at, road[i - 1], road[i]).distance_to(at) < reach:
				return true
	return false


## A straight way from this place to the best spot on one of the roads, or to one of `places` where there is no road: near, over
## water only if that saves a long detour, and never through `closed` (outlines such as plateaus and lakes). Empty if there is none.
func to_roads(from: Vector2, roads: Array, places: Array, rivers: Array, closed: Array) -> PackedVector2Array:
	var spots := places.duplicate()
	for road: PackedVector2Array in roads:
		for i in range(1, road.size()):
			var steps := clampi(ceili(road[i - 1].distance_to(road[i]) / EVERY), 1, 200)
			for k in steps + 1:
				spots.append(road[i - 1].lerp(road[i], float(k) / steps))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	var best := PackedVector2Array()
	var least := INF
	for spot: Vector2 in spots.slice(0, TRIES):
		var long := from.distance_to(spot)
		if long >= least:
			break
		var way := PackedVector2Array([from, spot])
		if long < 1.0 or closed.any(func(edge: PackedVector2Array) -> bool: return not Geometry2D.intersect_polyline_with_polygon(way, edge).is_empty()):
			continue
		for river: PackedVector2Array in rivers:
			for i in range(1, river.size()):
				if Geometry2D.segment_intersects_segment(from, spot, river[i - 1], river[i]) != null:
					long += OVER_WATER
		if long < least:
			least = long
			best = way
	return best
