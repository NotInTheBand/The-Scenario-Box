extends RefCounted
## Lays hills all over a map with dice: round ones and ridges where there is room for them, so that valleys stay open
## between them for roads, towns, water and starting places. It only says what could lie there, as entries for
## `map.country.hills`, and changes nothing. It knows no window and no game, and the same dice always give the same hills.

const AMOUNT := {"few": 3.0, "some": 7.0, "many": 13.0}      # for each square kilometre
const LOWEST := 4.0             # metres. Where not even that has room, there is no hill
const APART := 0.75             # of both reaches: neighbours meet at their feet
const TRIES := 60               # spots for each hill
const EDGE := 20.0
const STAYS := 0.65             # so much of a hill's height has to be there in the end. The check complains below 0.6
const LAPS := 4

var map_data: RefCounted


## `how`: "seed", "amount" (a key of AMOUNT), "width", "height", "top" as the brush has them, "most", and if only
## a part of the map is meant, "inside" (a Rect2).
func roll(map: Dictionary, survey: Dictionary, how: Dictionary) -> Array:
	var half: float = map_data.half_of(map, survey)
	if half <= 0.0 or map_data.relief == null:
		return []
	var land: Dictionary = map_data.land(map, survey)
	var room := _room(land, survey, half, map)
	if room == null:
		return []
	var dice := RandomNumberGenerator.new()
	dice.seed = int(how.get("seed", 1))
	var wide := clampf(float(how.get("width", 160)), 60.0, 600.0)
	var high := clampf(float(how.get("height", 12)), LOWEST, 30.0)
	var top := clampf(float(how.get("top", 0)), 0.0, 80.0)
	var others := []            # [line, reach]
	for n in land.hills:
		if land.hills[n] is Dictionary:
			others.append([map_data.points_of("country.hills", land.hills[n]), map_data.width_of("country.hills", land.hills[n]) * 0.5])
	var cliffs := []
	for n in land.plateaus:
		if land.plateaus[n] is Dictionary:
			cliffs.append(map_data.points_of("country.plateaus", land.plateaus[n]))
	var where := Rect2(-half, -half, half * 2.0, half * 2.0).grow(-EDGE * 2.0)
	var area := pow(half * 2.0 / 1000.0, 2.0)
	if how.get("inside") is Rect2:
		where = where.intersection(how.inside)
		area = where.get_area() / 1e6
		if not where.has_area():
			return []
	var want := mini(maxi(1, roundi(AMOUNT.get(how.get("amount"), AMOUNT.some) * area)), int(how.get("most", 60)))
	var out := []
	for i in want * TRIES:
		if out.size() >= want:
			break
		var at := where.get_center() + Vector2(dice.randf_range(-1.0, 1.0), dice.randf_range(-1.0, 1.0)) * where.size * 0.5
		var up := high * dice.randf_range(0.6, 1.2)
		var reach := wide * 0.5 * dice.randf_range(0.7, 1.35)
		var long := dice.randi_range(0, 3)
		var way := dice.randf() * TAU
		var turn := dice.randf_range(-0.5, 0.5)
		up = minf(minf(up, 30.0), room.at(at))
		if up < LOWEST:
			continue
		# As wide as it has to be for sides that men and vehicles can climb.
		reach = clampf(maxf(reach, up * 3.2 / (1.0 - top / 100.0)), 30.0, 400.0)
		var line := PackedVector2Array([at])
		for k in long:
			var next := line[-1] + Vector2.from_angle(way + turn * k) * reach * 0.7
			if room.at(next) < up * 0.7 or not where.has_point(next):
				break
			line.append(next)
		if others.any(func(o: Array) -> bool: return _gap(line, o[0]) < (reach + o[1]) * APART) \
				or cliffs.any(func(edge: PackedVector2Array) -> bool: return edge.size() > 2 and (Geometry2D.is_point_in_polygon(at, edge) or _gap(line, _closed(edge)) < reach + EDGE)):
			continue
		others.append([line, reach])
		var made := {"kind": "hill", "points": Array(line).map(func(p: Vector2) -> Array: return [roundi(p.x), roundi(p.y)]), "width": roundi(reach / 5.0) * 10, "height": roundi(up)}
		if top > 0.0:
			made["top"] = roundi(top)
		out.append(made)
	return _as_it_stands(out, land, survey, half, map)


# A road over a hill cuts in, and the narrower the hill, the deeper. So look at the land with all of them on it: whichever
# doesn't get as high as it says is made lower, or left out if hardly anything stays of it. The check asks the same.
func _as_it_stands(made: Array, land: Dictionary, survey: Dictionary, half: float, map: Dictionary) -> Array:
	for lap in LAPS:
		var all: Dictionary = land.hills.duplicate()
		for i in made.size():
			all["rolled_%d" % i] = made[i]
		var shape: RefCounted = map_data.relief.new()
		if not shape.make(land.merged({"hills": all}, true), survey, half, map):
			return []
		if shape.left_out > 0:
			made = made.slice(0, maxi(0, made.size() - shape.left_out))
			continue
		var good := []
		var as_said := true
		for hill: Dictionary in made:
			var line: PackedVector2Array = map_data.points_of("country.hills", hill)
			var got := 0.0
			for i in line.size():
				got = maxf(got, maxf(shape.at(line[i]), shape.at((line[i] + line[maxi(i - 1, 0)]) * 0.5)))
			if got >= hill.height * STAYS:
				good.append(hill)
				continue
			as_said = false
			if got >= LOWEST and lap < LAPS - 1:
				good.append(hill.merged({"height": floori(got)}, true))
		made = good
		if as_said:
			break
	return made


# How high a hill can be at each spot before something beside it that has to stay flat cuts into it: a relief of one hill
# as large as the map.
func _room(land: Dictionary, survey: Dictionary, half: float, map: Dictionary) -> RefCounted:
	var all := {}
	var y := -half
	while y < half + 400.0:
		all["all_%d" % all.size()] = {"kind": "hill", "points": [[-half, y], [half, y]], "width": 800, "height": 30, "top": 80}
		y += 500.0
	var shape: RefCounted = map_data.relief.new()
	return shape if shape.make(land.merged({"hills": all}, true), survey, half, map) else null


static func _closed(edge: PackedVector2Array) -> PackedVector2Array:
	return edge + PackedVector2Array([edge[0]])


static func _gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best := INF
	for i in range(1, maxi(a.size(), 2)):
		for k in range(1, maxi(b.size(), 2)) if not b.is_empty() else []:
			var two := Geometry2D.get_closest_points_between_segments(a[i - 1], a[mini(i, a.size() - 1)], b[k - 1], b[mini(k, b.size() - 1)])
			best = minf(best, two[0].distance_to(two[1]))
	return best
