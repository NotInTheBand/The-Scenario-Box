extends RefCounted
## What lies open to somebody's eyes on the flat map: how far the view goes in every direction, by the same rules as
## `line` in ground.gd, but all at once and fast enough to follow the mouse. Knows no window and no game.
##
## It is worked out from the plan: houses, woods, high ground. What men in a battle notice depends on more than that.

const RAYS := 360
const REACH_OF_HILLS := 400.0    # metres. Hills further away than that hide nothing here
const STEP := 8.0               # metres between two looks at how high a hill is
const EYES := 1.6                # metres above the ground, for whoever looks and whoever is seen
const MOST := 40                 # crossings with the edges of one wood that a ray keeps

var ground: RefCounted           # ground.gd, set up with the land

var _raised := {}                # layer -> [[outline, its frame, level], ...]


func setup(ground_: RefCounted) -> void:
	ground = ground_
	_raised = {}
	for layer in ["woods", "plateaus"]:
		_raised[layer] = []
		for n in ground._outlines[layer]:
			var line: PackedVector2Array = ground._outlines[layer][n]
			var frame := Rect2(line[0], Vector2.ZERO)
			for p in line:
				frame = frame.expand(p)
			_raised[layer].append([line, frame, _level(ground.land[layer][n])])


static func _level(entry: Variant) -> int:
	var one: Variant = entry.get("level", 1) if entry is Dictionary else 1
	return int(one) if one is int or one is float else 1


## Metres to where the view ends, for RAYS directions clockwise from the east.
func far(from: Vector2, reach: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(RAYS)
	out.fill(reach)
	for house in ground.houses:
		var box: Rect2 = house.box
		if _is_beyond(from, box, reach) or box.grow(0.5).has_point(from):
			continue        # who is in a house looks out of its windows
		_nearest(from, PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]), out)
	for screen in ground.screens:                       # walls, and the like
		var frame := Rect2(screen[0], Vector2.ZERO).expand(screen[1])
		if not _is_beyond(from, frame, reach):
			_nearest(from, PackedVector2Array([screen[0], screen[1]]), out)
	for wood in _raised.woods:
		if not _is_beyond(from, wood[1], reach):
			_into_wood(from, wood[0], reach, out)
	var high: int = ground.level(from)
	for one in _raised.plateaus:
		if one[2] > high and not _is_beyond(from, one[1], reach):
			_nearest(from, one[0], out)
	return out


## Behind a hill the land comes into sight again further on. So this tells for each ray which stretches of it lie hidden,
## as metres [from, to, from, to, ...] below `far_`. Empty without hills nearby.
func gaps(from: Vector2, far_: PackedFloat32Array) -> Array:
	var relief: Variant = ground.get("relief")
	if relief == null or not relief.is_near(from, REACH_OF_HILLS):
		return []
	var out := []
	var eye: float = relief.at(from) + EYES
	var any := false
	for ray in RAYS:
		var along := ahead(ray)
		var hidden := PackedFloat32Array()
		var steepest := -INF
		var before := true
		var d := STEP
		while d < far_[ray]:
			var up: float = relief.at(from + along * d) - eye
			var seen := (up + EYES) / d >= steepest
			if seen != before:
				hidden.append(d - STEP * 0.5)
				before = seen
			steepest = maxf(steepest, up / d)
			d += STEP
		if hidden.size() % 2 == 1:
			hidden.append(far_[ray])
		any = any or not hidden.is_empty()
		out.append(hidden)
	return out if any else []


static func ahead(ray: int) -> Vector2:
	return Vector2.from_angle(TAU * ray / RAYS)


static func _is_beyond(from: Vector2, frame: Rect2, reach: float) -> bool:
	return from.distance_squared_to(from.clamp(frame.position, frame.end)) > reach * reach


static func _nearest(from: Vector2, line: PackedVector2Array, out: PackedFloat32Array) -> void:
	for i in line.size():
		var hits := _edge(from, line[i], line[(i + 1) % line.size()])
		for k in range(1, hits.size()):
			var ray := posmod(int(hits[0]) + k - 1, RAYS)
			if hits[k] < out[ray]:
				out[ray] = hits[k]


# A ray ends once it has gone through THICK metres of one wood.
func _into_wood(from: Vector2, line: PackedVector2Array, reach: float, out: PackedFloat32Array) -> void:
	var met := {}
	for i in line.size():
		var hits := _edge(from, line[i], line[(i + 1) % line.size()])
		for k in range(1, hits.size()):
			var ray := posmod(int(hits[0]) + k - 1, RAYS)
			if not met.has(ray):
				met[ray] = [hits[k]]
			elif met[ray].size() < MOST:
				met[ray].append(hits[k])
	var inside := Geometry2D.is_point_in_polygon(from, line)
	for ray in (range(RAYS) if inside else met.keys()):
		var all: Array = met.get(ray, [])
		all.sort()
		if inside:
			all.push_front(0.0)
		var deep := 0.0
		for i in range(0, all.size(), 2):
			deep += (all[i + 1] if i + 1 < all.size() else reach + ground.THICK * 2.0) - all[i]
			if deep > ground.THICK:
				out[ray] = minf(out[ray], all[i] + ground.THICK)
				break


# Which rays meet the edge from `a` to `b`: [the first ray, metres on it, metres on the next one, ...]
static func _edge(from: Vector2, a: Vector2, b: Vector2) -> PackedFloat32Array:
	var u := a - from
	var v := b - from
	if u.angle_to(v) < 0.0:
		var w := u
		u = v
		v = w
	var one := TAU / RAYS
	var begin := u.angle()
	# An edge has its beginning but not its end, so that a corner counts once.
	var first := ceili(begin / one)
	var last := ceili((begin + u.angle_to(v)) / one) - 1
	var out := PackedFloat32Array([first])
	var along := v - u
	var above := u.cross(v)
	for i in range(first, last + 1):
		out.append(absf(above / Vector2.from_angle(i * one).cross(along)))
	return out
