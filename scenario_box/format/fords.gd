extends RefCounted
## Fords: shallow places in a river that men and vehicles go through. The editor, the checks and the battle all ask
## this one file where a ford is. Knows no window and no game.
##
## A maker sets a ford down at or beside a river, with a width along the water. It becomes the stretch of the river
## around that spot, so it follows every bend.

const NEAR := 25.0              # metres from the water at which a ford still finds its river
const FADE := 5.0               # metres at either end of a ford in which the water gets deep again
const BANK := 16.0              # metres beside the water that belong to it: the way down
const STEP := 3.0


## The fords that lie on a river: [{id, line, half, at, box}]. `rivers` are [{points, half}], `half` is half the width
## of the water, a number or a list with one for each point. `lonely` gets the names of those without a river.
static func find(fords, rivers: Array, lonely := []) -> Array:
	var out := []
	if not fords is Dictionary:
		return out
	for id in fords:
		var ford = fords[id]
		if not ford is Dictionary or not _is_point(ford.get("at")):
			continue
		var at := Vector2(ford.at[0], ford.at[1])
		var best := {}
		var gap := INF
		for river in rivers:
			var line: PackedVector2Array = river.points
			var gone := 0.0
			for i in range(1, line.size()):
				var q := Geometry2D.get_closest_point_to_segment(at, line[i - 1], line[i])
				var part := line[i - 1].distance_to(line[i])
				var half: float = river.half if river.half is float else lerpf(river.half[i - 1], river.half[i], line[i - 1].distance_to(q) / part if part > 0.001 else 0.0)
				var d := q.distance_to(at) - half
				if d < gap:
					gap = d
					best = {"line": line, "along": gone + line[i - 1].distance_to(q), "half": half, "at": q}
				gone += part
		if gap > NEAR:
			lonely.append(id)
			continue
		var width: Variant = ford.get("width")          # a file that isn't checked yet can hold anything
		var wide := clampf(float(width) if (width is float or width is int) and is_finite(width) else 20.0, 4.0, 400.0)
		var part := _part(best.line, best.along - wide * 0.5, best.along + wide * 0.5)
		if part.size() < 2:
			lonely.append(id)
			continue
		var box := Rect2(part[0], Vector2.ZERO)
		for p in part:
			box = box.expand(p)
		out.append({"id": id, "line": part, "half": best.half, "at": best.at, "box": box.grow(best.half + BANK + FADE)})
	return out


## A marsh: shallow all over, for men and not for vehicles. `line` and `half` as for a lake.
static func marsh(id: String, line: PackedVector2Array, half: float) -> Dictionary:
	line = _fewer(soft(line), half * 0.1)
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return {"id": id, "line": line, "half": half, "at": line[line.size() / 2], "box": box.grow(half + BANK + FADE), "marsh": true}


## How much a spot belongs to a ford: 1 in it and on its banks, 0 outside, less and less in between.
static func share(ford: Dictionary, p: Vector2) -> float:
	if not ford.box.has_point(p):
		return 0.0
	var line: PackedVector2Array = ford.line
	if ford.has("marsh"):
		var near := p.distance_to(line[0])
		for i in range(1, line.size()):
			if near <= ford.half + BANK:
				return 1.0
			near = minf(near, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
		return 1.0 - smoothstep(0.0, FADE, near - ford.half - BANK)
	var best := INF
	var beyond := 0.0
	for i in range(1, line.size()):
		var a := line[i - 1]
		var way := line[i] - a
		var long := way.length()
		if long < 0.01:
			continue
		var t := (p - a).dot(way) / long
		var d := p.distance_squared_to(a + way / long * clampf(t, 0.0, long))
		if d < best:
			best = d
			beyond = 0.0
			if i == 1:
				beyond = maxf(-t, 0.0)
			if i == line.size() - 1:
				beyond = maxf(beyond, t - long)
	return 1.0 - smoothstep(0.0, FADE, beyond)


## The two ends of the way through, from bank to bank.
static func way(ford: Dictionary, more := 0.0) -> Array:
	var line: PackedVector2Array = ford.line
	var across: Vector2 = (line[-1] - line[0]).orthogonal().normalized() * (ford.half + more)
	return [ford.at - across, ford.at + across]


## Rounds the corners, as `game/country.gd` does with rivers.
static func soft(line: PackedVector2Array) -> PackedVector2Array:
	for i in 3 if line.size() > 2 else 0:
		var out := PackedVector2Array([line[0]])
		for k in range(1, line.size()):
			out.append(line[k - 1].lerp(line[k], 0.25))
			out.append(line[k - 1].lerp(line[k], 0.75))
		out.append(line[-1])
		line = out
	return line


## Without the points that lie closer together than `gap`. The first and the last stay.
static func _fewer(line: PackedVector2Array, gap: float) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	for i in range(1, line.size()):
		if out[-1].distance_to(line[i]) >= gap or i == line.size() - 1:
			out.append(line[i])
	return out


## The stretch of a line between two lengths along it, with points close together.
static func _part(line: PackedVector2Array, a: float, b: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var gone := 0.0
	for i in range(1, line.size()):
		var long := line[i - 1].distance_to(line[i])
		if long < 0.001:
			continue
		var t := maxf(a - gone, 0.0)
		var end := minf(b - gone, long)
		while t < end:
			_add(out, line[i - 1].lerp(line[i], t / long))
			t += STEP
		if end >= 0.0 and end >= a - gone:
			_add(out, line[i - 1].lerp(line[i], end / long))
		gone += long
	return out


static func _add(line: PackedVector2Array, p: Vector2) -> void:
	if line.is_empty() or line[-1].distance_to(p) > 0.05:
		line.append(p)


static func _is_point(p) -> bool:
	return p is Array and p.size() == 2 and (p[0] is float or p[0] is int) and (p[1] is float or p[1] is int)
