extends RefCounted
## What a map is good for, before anything stands on it: a bridge to hold, a road along a wood, open land for tanks. It reads the
## plan of a map (a survey, docs/map.md) and only says what is there. It knows no window and no game.

const GRID := 40                # so many spots in a row are asked whether they lie in a wood
const OPEN := 0.07              # less wood than this is open land, more than `WOODED` a wooded one
const WOODED := 0.14
const BESIDE := 40.0            # metres between a road and a wood that still hide an ambush
const LONG := 100.0             # metres of road along a wood that are worth one
const STEP := 20.0
const MOST_STEPS := 6000        # so many spots on all roads together are looked at
const FEW_BRIDGES := 3
const HOUSES := 20              # a town with so many is one to fight in from house to house

const WALKS := [2.7, 1.7]       # metres a second: a squad that hurries, and men who walk
const DRIVES := [6.4, 4.9]     # trucks and tanks across country

var map_data: RefCounted


## [{"what": the name of its texts, "at": where, "reach": metres around it, and the numbers for the text}], the clearest first.
func read(survey: Dictionary) -> Array:
	var land: Dictionary = survey.get("country") if survey.get("country") is Dictionary else {}
	var half := float(survey.get("half", 0.0))
	if land.is_empty() or half <= 0.0:
		return []
	var woods := []             # [outline, its frame]
	for outline in _lines(land, "woods"):
		if outline.size() > 2:
			var frame := Rect2(outline[0], Vector2.ZERO)
			for p in outline:
				frame = frame.expand(p)
			woods.append([outline, frame])
	var out := []
	var bridges := _spots(survey.get("bridges"))
	# Where there are fords, too, a bridge isn't the only way over.
	var fords := _spots(land.fords.values() if land.get("fords") is Dictionary else [])
	if not fords.is_empty():
		var over := bridges + fords
		if over.size() <= FEW_BRIDGES:
			over.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
			out.append({"what": "crossing", "count": over.size(), "at": over[0], "reach": 60.0})
	elif bridges.size() in range(1, FEW_BRIDGES + 1):
		bridges.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length_squared() < b.length_squared())
		out.append({"what": "bridge", "count": bridges.size(), "at": bridges[0], "reach": 60.0})
	var beside := _road_along(_lines(land, "roads"), woods)
	if not beside.is_empty():
		out.append(beside)
	var town := _town(land.get("towns"), _spots(survey.get("houses")))
	if not town.is_empty():
		out.append(town)
	var wood := _share(woods, half)
	if wood < OPEN:
		out.append({"what": "open", "percent": roundi(wood * 100.0)})
	elif wood > WOODED:
		out.append({"what": "wooded", "percent": roundi(wood * 100.0)})
	var high := _high(_lines(land, "plateaus"))
	if not high.is_empty():
		out.append(high)
	return out


## How long so many metres take, [at best, at worst], in whole minutes, or in seconds if it is only a moment. Without fights on the way.
static func minutes(metres: float, drive := false) -> Array:
	return (DRIVES if drive else WALKS).map(func(speed: float) -> int: return maxi(1, roundi(metres / speed / 60.0)))


static func seconds(metres: float, drive := false) -> Array:
	return (DRIVES if drive else WALKS).map(func(speed: float) -> int: return maxi(5, roundi(metres / speed / 5.0) * 5))


func _lines(land: Dictionary, layer: String) -> Array:
	var all: Variant = land.get(layer)
	return all.values().filter(func(e: Variant) -> bool: return e is Dictionary).map(func(e: Dictionary) -> PackedVector2Array: return map_data.points_of("country." + layer, e)) if all is Dictionary else []


func _spots(all: Variant) -> Array:
	return all.filter(func(e: Variant) -> bool: return e is Dictionary and map_data.is_point(e.get("at"))).map(func(e: Dictionary) -> Vector2: return map_data.point(e.at)) if all is Array else []


static func _share(woods: Array, half: float) -> float:
	var inside := 0
	for i in GRID * GRID:
		var p := (Vector2(i % GRID, i / GRID) + Vector2(0.5, 0.5)) * half * 2.0 / GRID - Vector2(half, half)
		if woods.any(func(w: Array) -> bool: return w[1].has_point(p) and Geometry2D.is_point_in_polygon(p, w[0])):
			inside += 1
	return float(inside) / (GRID * GRID)


# The longest stretch of road with a wood close beside it.
static func _road_along(roads: Array, woods: Array) -> Dictionary:
	var best := []
	var left := MOST_STEPS
	for road: PackedVector2Array in roads:
		var now := []
		for i in range(1, road.size()):
			var parts := maxi(1, roundi(road[i - 1].distance_to(road[i]) / STEP))
			for k in parts:
				left -= 1
				if left < 0:
					break
				var p := road[i - 1].lerp(road[i], float(k) / parts)
				if woods.any(func(w: Array) -> bool: return w[1].grow(BESIDE).has_point(p) and _is_beside(p, w[0])):
					now.append(p)
					if now.size() > best.size():
						best = now.duplicate()
				else:
					now = []
	var long := 0.0
	for i in range(1, best.size()):
		long += best[i - 1].distance_to(best[i])
	return {"what": "ambush", "metres": roundi(long / 10.0) * 10, "at": best[best.size() / 2], "reach": maxf(60.0, long * 0.5)} if long >= LONG else {}


static func _is_beside(p: Vector2, outline: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(p, outline):
		return true
	for i in outline.size():
		if Geometry2D.get_closest_point_to_segment(p, outline[i - 1], outline[i]).distance_to(p) < BESIDE:
			return true
	return false


func _town(towns: Variant, houses: Array) -> Dictionary:
	var best := {}
	for town in towns.values() if towns is Dictionary else []:
		if not town is Dictionary or not map_data.is_point(town.get("at")):
			continue
		var at: Vector2 = map_data.point(town.at)
		var reach: float = map_data.width_of("country.towns", town) * 0.5
		var there := houses.filter(func(p: Vector2) -> bool: return p.distance_to(at) < reach * 1.15).size()
		if there >= HOUSES and there > int(best.get("houses", 0)):
			best = {"what": "town", "town": str(town.get("name", "")), "houses": there, "at": at, "reach": reach}
	return best


static func _high(outlines: Array) -> Dictionary:
	var best := {}
	for outline: PackedVector2Array in outlines:
		if outline.size() < 3:
			continue
		var frame := Rect2(outline[0], Vector2.ZERO)
		for p in outline:
			frame = frame.expand(p)
		var wide := maxf(frame.size.x, frame.size.y)
		if best.is_empty() or wide > best.metres:
			best = {"what": "high", "metres": roundi(wide / 10.0) * 10, "at": frame.get_center(), "reach": wide * 0.5}
	return best
