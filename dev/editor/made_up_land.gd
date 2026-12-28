extends RefCounted
## Makes up a land in the form of a survey, so that the editor has something to show without the game.
## It has nothing to do with how Defilade makes its maps.

var _dice := RandomNumberGenerator.new()
var _half := 0.0


func survey(map: Dictionary) -> Dictionary:
	var code: String = map.get("code", "")
	_dice.seed = hash(code)
	_half = {"1": 560.0, "2": 726.0, "3": 1118.0}.get(code.substr(1, 1), 726.0)
	var code_half := _half
	var land := _country()
	if map.get("across") != null:                      # like the game: the land from the code stays as it is
		_half = float(map.across) * 0.5
	if code.get_slice("-", 2).contains("L2"):          # the kind of map that has lakes by itself
		land.lakes = {"lake_1": {"kind": "lake", "points": [[-300, -500], [-200, -480]], "width": 80}, "lake_2": {"kind": "lake", "points": [[350, 520]], "width": 100}}
	var drawn = map.get("country")
	if drawn is Dictionary:
		for layer in drawn:
			land[layer] = drawn[layer].duplicate(true)
	var out := {"code": code, "game": "made up", "half": _half, "country": land, "streets": [], "houses": [], "bridges": [], "grounds": [], "relief": _relief(_dice.randf() * 9.0), "problems": []}
	if _half != code_half:
		out["across"] = int(map.across)
	for name in land.towns:
		_dice.seed = hash(code + str(name))
		if _is_sound(land.towns[name]):
			_town(land.towns[name], out)
	for road in land.roads.values():
		for river in land.rivers.values():
			_bridges(_points(road), _points(river), out.bridges)
	return out


static func _relief(turn: float) -> String:
	var heights := PackedByteArray()
	for i in 96 * 96:
		var p := Vector2(i % 96, i / 96) / 15.0
		heights.append(int(128.0 + 60.0 * sin(p.x + turn) * cos(p.y * 0.8) + 50.0 * sin(p.x * 0.5 - p.y * 0.7 + turn)))
	return Marshalls.raw_to_base64(heights)


# The tries send damaged files here, too.
static func _is_sound(town: Variant) -> bool:
	var number := func(n: Variant) -> bool: return (n is int or n is float) and absf(n) < 5000.0
	return town is Dictionary and number.call(town.get("radius")) and town.get("at") is Array and town.at.size() == 2 and town.at.all(number)


static func _points(line: Variant) -> Array:
	var all: Variant = line.get("points") if line is Dictionary else null
	return all.filter(func(p: Variant) -> bool: return _is_sound({"radius": 1, "at": p})) if all is Array else []


func _country() -> Dictionary:
	var land := {"towns": {}, "roads": {}, "rivers": {}, "woods": {}, "plateaus": {}, "hills": {}, "lakes": {}, "fords": {}, "fields": {}, "starts": {}}
	var turn := _dice.randf() * TAU
	var river := []
	for i in 15:
		var t := (i / 14.0 - 0.5) * 2.9 * _half
		river.append(_out(Vector2(t, sin(i * 0.8 + turn) * _half * 0.11 + _half * 0.12).rotated(turn)))
	land.rivers["river_1"] = {"points": river, "width": 22}
	var names := ["Ostrava Mill", "Kessel", "Dornbach", "Weir", "Altmark", "Pine Halt", "Brod", "Lindau"]
	var spots := []
	for _i in 200:
		var p := Vector2(_dice.randf_range(-0.78, 0.78), _dice.randf_range(-0.78, 0.78)) * _half
		if spots.size() < 6 and spots.all(func(q: Vector2) -> bool: return q.distance_to(p) > _half * 0.55) and _from(p, river) > 100.0:
			spots.append(p)
	for i in spots.size():
		land.towns["town_%d" % (i + 1)] = {"kind": "town", "at": _out(spots[i]), "radius": _dice.randi_range(9, 19) * 5, "name": names[i], "seed": i + 1}
	var joined := [spots[0]]
	var open := spots.slice(1)
	while not open.is_empty():
		var best := [INF, null, null]
		for a in joined:
			for b in open:
				if a.distance_to(b) < best[0]:
					best = [a.distance_to(b), a, b]
		_road(land.roads, best[1], best[2])
		joined.append(best[2])
		open.erase(best[2])
	for i in 3:
		var a: Vector2 = spots[_dice.randi() % spots.size()]
		_road(land.roads, a, a.normalized() * minf(_half * 1.6, _half + 380.0))     # no real one goes on further outside
	for i in 11:
		var p := Vector2(_dice.randf_range(-0.95, 0.95), _dice.randf_range(-0.95, 0.95)) * _half
		if _from(p, river) > 90.0 and spots.all(func(q: Vector2) -> bool: return q.distance_to(p) > 150.0):
			land.woods["wood_%d" % (i + 1)] = {"outline": _blob(p, _dice.randf_range(45, 110)), "density": _dice.randi_range(8, 19) * 5}
	for i in 7:
		var p := Vector2(_dice.randf_range(-0.9, 0.9), _dice.randf_range(-0.9, 0.9)) * _half
		if _from(p, river) > 190.0 and spots.all(func(q: Vector2) -> bool: return q.distance_to(p) > 230.0) and land.plateaus.size() < 3:
			var line := _blob(p, _dice.randf_range(80, 130))
			land.plateaus["hill_%d" % (land.plateaus.size() + 1)] = {"outline": line, "level": 1, "ramps": [{"at": line[2], "width": 16}]}
	land.starts["west_start"] = {"at": _out(Vector2(-0.86, 0.3) * _half), "side": "west"}
	land.starts["east_start"] = {"at": _out(Vector2(0.86, -0.3) * _half), "side": "east"}
	return land


func _road(roads: Dictionary, a: Vector2, b: Vector2) -> void:
	var points := []
	var bend := _dice.randf_range(-0.16, 0.16)
	for i in 7:
		var t := i / 6.0
		points.append(_out(a.lerp(b, t) + (b - a).orthogonal() * bend * sin(t * PI) + (Vector2(_dice.randf_range(-7, 7), _dice.randf_range(-7, 7)) if i % 6 else Vector2.ZERO)))
	roads["road_%d" % (roads.size() + 1)] = {"points": points}


func _blob(p: Vector2, r: float) -> Array:
	var out := []
	for i in 11:
		out.append(_out(p + Vector2.from_angle(TAU * i / 11.0) * r * _dice.randf_range(0.7, 1.15)))
	return out


func _town(town: Dictionary, out: Dictionary) -> void:
	var c := Vector2(town.at[0], town.at[1])
	var r: float = town.radius
	var gap := 44.0
	var n := int(r / gap)
	for i in range(-n, n + 1):
		var long := sqrt(maxf(0.0, r * r - pow(i * gap, 2)))
		for way in 2:
			var side := Vector2(0, i * gap) if way == 0 else Vector2(i * gap, 0)
			var along := Vector2(long, 0) if way == 0 else Vector2(0, long)
			out.streets.append({"points": [_out(c + side - along), _out(c + side + along)], "width": 5})
			if way == 1:
				continue
			var x := -long + 8.0
			while x < long - 6.0:
				var wide := _dice.randf_range(8, 14)
				var from_street := fposmod(x + wide * 0.5 + gap * 0.5, gap) - gap * 0.5
				if absf(from_street) > 10.0 and _dice.randf() < 0.86:
					for d in [-1.0, 1.0]:
						if _dice.randf() < 0.88:
							out.houses.append({"at": _out(c + side + Vector2(x + wide * 0.5, d * 9.5)), "size": [snappedf(wide, 0.5), snappedf(_dice.randf_range(7, 10), 0.5)], "facing": 180 if d < 0 else 0, "kind": "house", "floors": 1 + _dice.randi() % 2})
				x += wide + 3.0


func _bridges(road: Array, river: Array, out: Array) -> void:
	for i in road.size() - 1:
		for k in river.size() - 1:
			var a := Vector2(road[i][0], road[i][1])
			var b := Vector2(road[i + 1][0], road[i + 1][1])
			var hit = Geometry2D.segment_intersects_segment(a, b, Vector2(river[k][0], river[k][1]), Vector2(river[k + 1][0], river[k + 1][1]))
			if hit != null:
				out.append({"at": _out(hit), "facing": roundi(rad_to_deg((b - a).angle()) + 90.0)})


func _from(p: Vector2, line: Array) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(line[i][0], line[i][1]), Vector2(line[i + 1][0], line[i + 1][1]))))
	return best


static func _out(p: Vector2) -> Array:
	return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)]
