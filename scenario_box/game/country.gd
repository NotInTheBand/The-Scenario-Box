extends RefCounted
## The land of a map: turns the towns, roads, rivers, woods, plateaus and starting places that a maker drew
## into land the game can build, and says what a land looks like before it is built.
## Battles and the map window go through `maps.gd`; this file only works on the land itself.
## Points in a scenario are metres from the middle of the map, `[x, z]`. The game measures from a corner.

const NEEDS := {
	"world/map_gen.gd": ["active", "from_code", "front_for", "played", "layouts", "_map_rect_of", "lay_water", "shape_places",
		"_switches", "_set_switches", "_restore", "_courses", "_into", "_net", "_lay_lowlands", "_lowlands", "_low_cells"],
	"world/campaign_front.gd": ["sectors", "roads", "depots", "nature", "terraces", "river_net", "cols", "rows",
		"extent", "map_rect", "towns", "is_city", "centre_of"],
	"world/front_nature.gd": ["generate", "smooth_roads", "lay_water_woods", "dials", "woods", "roads", "towns",
		"_town_of", "_woods_of", "_sectors_touching", "wood_trees_max", "town_of"],
	"world/onemap_front.gd": ["lay_roads", "half", "centre_sector"],
	"world/desert_river.gd": ["_resample", "_fit_roads"],
	"world/terrace_set.gd": ["terraces", "ramps", "water", "lay_front", "_add", "_lay_slope", "_finish", "build_raster_over"],
	"world/hill_sites.gd": ["lay"],
	"world/gen_budget.gd": ["deal"],
	"world/map_gen_look.gd": ["lowlands", "balkas"],
	"world/desert_map.gd": ["on"],
	"world/desert_hamlets.gd": ["sites_for"],
	"world/city_plan.gd": ["radius_for"],
}
## Things inside those scripts that are looked up by name.
const PARTS := {
	"world/map_gen.gd": ["Settings"],
	"world/campaign_front.gd": ["SECTOR"],
	"world/front_nature.gd": ["Wood", "BINS"],
	"world/desert_river.gd": ["Course", "Waters", "Kind", "STEP"],
	"world/terrace_set.gd": ["Kind", "_Keep", "CITY_PAD", "TOWN_PAD"],
	"world/map_gen_look.gd": ["GATE_M", "GATE_LEN", "GATE_FAR_PAST", "CITY_GATE_M", "CITY_GATE_LEN"],
}

const LAYERS := ["towns", "roads", "rivers", "woods", "plateaus", "hills", "lakes", "fords", "fields", "starts"]
const MIDDLE := 40.0            # a town this close to the middle of the map is the town in the middle
const JOIN := 25.0              # a river ends in another one if its end is this close to it
## The most there may be of everything, because a stranger's scenario may not hold up the game. The same as in
## words.json, which counts if it is there.
const MOST := {"towns": 25, "roads": 80, "rivers": 4, "woods": 500, "plateaus": 24, "hills": 60, "lakes": 24, "fords": 24, "fields": 60, "starts": 6, "line_points": 64}
const MOST_RAMPS := 12
const MOST_WOODS := 480         # taken over from the game's own land, so that a maker can still add some
const RELIEF := 96             # so many heights across the map
const MOST_WOOD_POINTS := 13500 # of all of them, because the outlines of a scenario share one limit
const FARTHEST := 1518.0        # metres from the middle: half of the largest map that a code gives, and what may lie outside it
const OUTSIDE := 400.0          # how far what is drawn may go on outside the map
const MEET := 30.0              # a road joins another one if its end is this close to it
const BRIDGE := 40.0            # water this close to a bridge is under it
const PAST_EDGE := 390.0        # what lies further outside the map than this isn't told
const CITY_GROUND := 176         # from the middle of a city to the edge of the ground it takes, as words.json has it
const SCRAP := 30.0             # m2: a smaller wood is none
const TREES := 1190             # most trees in drawn woods, for each piece of land as big as a small map
const RAMP_TRIES := 60
const ALL_RAMP_TRIES := 2000    # for all ramps of a map together
const MOST_BRIDGES := 13        # with so many, a road is left out
const ALL_BRIDGES := 60
const LONGEST := {"road": 6.0, "river": 3.0, "hill": 3.0, "lake": 3.0}    # in lengths from the middle to where nothing may be any more
const RAMP_LEAST := 8.0         # narrower than this and vehicles can't use it
const TOWN_SIZES := [40.0, 90.0]
const V2_LAND := "world/autumn_valleys.gd"      # lays the lakes and mountains of one kind of map. Older versions of the game don't have it

## A wood with the outline that was drawn. The game asks a wood how far a point is from its edge.
const WOOD := """extends "res://scripts/world/front_nature.gd".Wood
var outline := PackedVector2Array()
var deepest := 14.0
func gap(p: Vector2) -> float:
	var n := outline.size()
	if n < 3:
		return INF
	var d := INF
	for i in n:
		d = minf(d, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, outline[i], outline[(i + 1) % n])))
	d = sqrt(d)
	return -minf(d, deepest) if Geometry2D.is_point_in_polygon(p, outline) else d
"""

var theirs: Callable            # path -> the game's script, as in field.gd
var hills                       # hills.gd, null if there can't be any
var relief: GDScript            # format/relief.gd
var ford_maker: GDScript        # format/fords.gd, null if there can't be any
var banks := []                 # rivers and lakes whose banks were chosen
var fords := []                 # those of the land that was drawn last, for game/fords.gd
var _mouths := {}                # drawn rivers that end wider or narrower than they begin: which one -> how wide
var lakes := []                 # the same for lakes: [{line, half, marsh}]
var half := 0.0                 # of a map with a size of its own. 0 if its code says how large it is
var own := {}                   # the part "map" of the scenario: hills make room for what is built and dug
var problems := []              # what couldn't be done as drawn: {"id", "text", "at"}

var _wood: GDScript


func setup(get_script_of: Callable) -> void:
	theirs = get_script_of


# --- Drawn land into the game's land ---------------------------------------------------------------

## Whether anything is drawn at all. Without that the game makes the land by itself.
static func is_drawn(country) -> bool:
	return country is Dictionary and LAYERS.any(func(l): return country.get(l) is Dictionary)


## Only what is finished enough to be built. In the editor a scenario may be half done.
## What is too much or too far away is left out as well, and told in `left_out`, as in `problems`.
static func usable(country: Dictionary, most := MOST, far := FARTHEST, left_out := []) -> Dictionary:
	var out := {}
	for layer in LAYERS:
		if not country.get(layer) is Dictionary:
			continue
		out[layer] = {}
		var looked := 0
		for n in country[layer]:
			if looked == int(most[layer]):
				left_out.append({"at": [0.0, 0.0], "text": "There are %d %s. A map can have %d, so the rest is left out." % [country[layer].size(),
					"starting places" if layer == "starts" else layer, looked]})
				break
			looked += 1
			var x = country[layer][n]
			if not x is Dictionary:
				continue
			var line = {"roads": "points", "rivers": "points", "woods": "outline", "plateaus": "outline", "hills": "points", "lakes": "points", "fields": "outline"}.get(layer, "")
			var points = x.get(line) if line != "" else [x.get("at")]
			var id := "country.%s.%s" % [layer, n]
			if points is Array and points.size() > int(most.line_points):
				left_out.append({"id": id, "at": [0.0, 0.0], "text": "This has %d points. It can have %d, so it is left out." % [points.size(), most.line_points]})
				continue
			if not points is Array or points.size() < {"roads": 2, "rivers": 2, "woods": 3, "plateaus": 3, "fields": 3}.get(layer, 1) or not points.all(_is_point):
				continue
			if not points.all(func(p): return _is_near(p, far)):
				left_out.append({"id": id, "at": [0.0, 0.0], "text": "This lies too far outside the map, so it is left out."})
				continue
			if line == "outline" and not _is_area(PackedVector2Array(points.map(to_point))):
				continue
			if layer in ["rivers", "roads", "hills", "lakes"]:
				var wrong := _wrong_line(PackedVector2Array(points.map(to_point)), far, layer.trim_suffix("s"))
				if wrong != "":
					left_out.append({"id": id, "at": points[0].duplicate(), "text": wrong})
					continue
			out[layer][n] = _tidy(x, line, layer == "plateaus", far, id, left_out)
	return out


## A copy of one entry with only what is used here, each of the right type.
static func _tidy(x: Dictionary, line: String, has_ramps: bool, far: float, id: String, left_out: Array) -> Dictionary:
	var out := {}
	for f in ["at", line]:
		if x.has(f):
			out[f] = x[f].duplicate()
	for f in ["radius", "seed", "width", "density", "level", "height", "top", "mouth"]:
		if _is_number(x.get(f)):
			out[f] = x[f]
	for f in ["name", "kind", "side", "banks"]:
		if x.get(f) is String:
			out[f] = x[f]
	if has_ramps:
		var ramps: Array = x.ramps if x.get("ramps") is Array else []
		if ramps.size() > MOST_RAMPS:
			left_out.append({"id": id, "at": [0.0, 0.0], "text": "This has %d ramps. It can have %d, so the rest is left out." % [ramps.size(), MOST_RAMPS]})
		out["ramps"] = ramps.slice(0, MOST_RAMPS).filter(func(r):
			return r is Dictionary and _is_point(r.get("at")) and _is_near(r.at, far) and _is_number(r.get("width", 14))).map(func(r):
				return {"at": r.at.duplicate(), "width": r.get("width", 14)})
	return out


## Lines that wind without end keep the game busy for minutes.
static func _wrong_line(line: PackedVector2Array, far: float, what: String) -> String:
	var long := 0.0
	for i in range(1, line.size()):
		long += line[i - 1].distance_to(line[i])
		for k in range(i + 2, line.size() if what == "river" else 0):
			if Geometry2D.segment_intersects_segment(line[i - 1], line[i], line[k - 1], line[k]) != null:
				return "This river crosses itself, so it is left out."
	return "This %s is %d m long. On this map it can have %d m, so it is left out." % [what, long, far * LONGEST[what]] if long > far * LONGEST[what] else ""


static func _is_number(v) -> bool:
	return v is int or v is float and is_finite(v)


static func _is_point(p) -> bool:
	return p is Array and p.size() == 2 and p.all(_is_number)


static func _is_near(p: Array, far: float) -> bool:
	return maxf(absf(p[0]), absf(p[1])) <= far


static func _is_area(line: PackedVector2Array) -> bool:
	var r := Rect2(line[0], Vector2.ZERO)
	for p in line:
		r = r.expand(p)
	return minf(r.size.x, r.size.y) > 1.0 and not Geometry2D.triangulate_polygon(line).is_empty()


## Changes the land in `front` to what is drawn. A layer that isn't drawn stays, unless something drawn
## makes it impossible: then the game lays that layer again around the drawn things.
## Call it between `enter` and `leave`, or while the game itself builds this map.
func draw(front, settings, country: Dictionary) -> void:
	problems = []
	var gen: GDScript = theirs.call("world/map_gen.gd")
	var one: GDScript = theirs.call("world/onemap_front.gd")
	var has := {}
	for l in LAYERS:
		has[l] = country.get(l) is Dictionary
	var o: Vector2 = front.extent() * 0.5
	var moved: bool = has.towns or has.starts or has.rivers
	var by_itself := is_autumn_v2(settings)
	if by_itself:
		# What is drawn takes the place of the map's own. Whoever calls hands us settings that nobody else has.
		settings.lakes = 0 if has.lakes else settings.lakes
		settings.high = 0 if has.plateaus else settings.high
	if has.starts:
		_starts(front, country.starts, o)
	if has.rivers:
		_rivers(front, settings, country.rivers, o)
	if has.towns:
		_towns(front, country.towns, o)
	if moved:
		# Towns get their size and look, and woods keep clear of them.
		front.nature.generate(front, front.nature.dials)
		if has.towns:
			_town_sizes(front, country.towns)
	_empty_middle(front)
	if has.roads:
		_roads(front, country.roads, o)
	elif moved:
		front.roads.clear()
		front.roads.append_array(one.lay_roads(front, front.nature))
	if has.roads or moved:
		front.nature.smooth_roads(front)
		_water(front, not has.roads)
	if not has.rivers:
		_mouths = {}
	lakes = []
	if has.lakes:
		_lakes(front, country.lakes, o)
	if has.plateaus:
		_plateaus(front, country.plateaus, o)
	elif has.roads or moved:
		front.terraces = theirs.call("world/terrace_set.gd").lay_front(front, front.nature) if settings.high > 0 and not by_itself else null
	if has.woods:
		_woods(front, country.woods, o)
	elif moved and theirs.call("world/map_gen_look.gd").balkas():
		front.nature.lay_water_woods(front)
	gen.shape_places(front, front.nature)
	# A village street runs along one of the two axes. Halfway between them, preview and battle could choose
	# differently, so it is settled here.
	for t in front.nature.towns:
		if t.has("gen_axis") and t.has("gen_bearing"):
			t.gen_bearing = 0.0 if t.gen_axis == 0 else PI * 0.5
	theirs.call("world/gen_budget.gd").deal(front, front.nature)
	if by_itself:
		_v2_land(front, settings)
	banks = _banks(country)
	fords = _fords(front, country.fords, o) if has.fords else []
	fords.append_array(_marshes(country.lakes if has.lakes else {}))
	if has.hills or not fords.is_empty():
		_hills(front, settings, country, o)


## The map in the game's own numbers.
func _rect(front) -> Rect2:
	return Rect2(front.extent() * 0.5 - Vector2(half, half), Vector2(half, half) * 2.0) if half > 0.0 else front.map_rect()


## Keeps how high the land is at every spot, for all of the map and what the game has around it.
func _measure(heights, front) -> void:
	var wide := maxf(front.extent().x, front.extent().y)
	var more := maxf(0.0, half + 10.0 - wide * 0.5)
	heights.build_raster_over(Vector2(-more, -more), wide + more * 2.0)


## Whether this is a map of "Realistic Autumn V2" (Defilade 0.1.275 and later). It gets lakes and mountains last, in the room
## that everything else has left.
static func is_autumn_v2(settings) -> bool:
	return settings.get("autumn_v2") == true


## They were laid around the land as it was. So they are laid once more, around the drawn one.
func _v2_land(front, settings) -> void:
	var script: GDScript = theirs.call(V2_LAND)
	if script != null:
		settings._survey = script.new(front, settings)


func _say(id: String, at: Vector2, text: String) -> void:
	var p := {"at": to_list(at), "text": text}
	if id != "":
		p["id"] = id
	problems.append(p)


func _starts(front, starts: Dictionary, o: Vector2) -> void:
	var at: Array[Vector2] = []
	for n in starts:
		at.append(to_point(starts[n].at) + o)
	if at.size() < 2:
		_say("country.starts", Vector2.ZERO, "The map needs two starting places. The usual ones are used.")
		return
	front.depots.assign(at)


func _towns(front, towns: Dictionary, o: Vector2) -> void:
	var side: float = theirs.call("world/campaign_front.gd").SECTOR
	var middle: int = theirs.call("world/onemap_front.gd").centre_sector(front)
	for s in front.sectors:
		s.town = ""
		s.city = false
		s.industrial = false
		s.centre = (Vector2(s.c, s.r) + Vector2(0.5, 0.5)) * side
	var left := range(front.sectors.size())
	left.erase(middle)
	for n in towns:
		var t: Dictionary = towns[n]
		var at := to_point(t.at) + o
		var i := middle
		if at.distance_to(o) > MIDDLE:
			if left.is_empty():
				_say("country.towns." + n, at - o, "There are too many towns on this map.")
				continue
			i = left[0]
			for k in left:
				if at.distance_squared_to(_home(front, k, side)) < at.distance_squared_to(_home(front, i, side)):
					i = k
			left.erase(i)
			front.sectors[i].centre = at
		elif front.sectors[middle].town != "":
			_say("country.towns." + n, at - o, "Only one town can stand in the middle of the map.")
			continue
		var s = front.sectors[i]
		s.town = String(t.get("shown", n))
		s.city = String(t.get("kind", "town")) != "town"
		s.industrial = String(t.get("kind", "town")) == "industry"
		if int(t.get("seed", 0)) > 0:
			s.seed = int(t.seed)
		s.set_meta(&"box_town", n)


func _home(front, i: int, side: float) -> Vector2:
	return (Vector2(front.sectors[i].c, front.sectors[i].r) + Vector2(0.5, 0.5)) * side


func _town_sizes(front, towns: Dictionary) -> void:
	for t in front.nature.towns:
		var n := String(front.sectors[t.sector].get_meta(&"box_town", ""))
		if not t.city and towns.get(n, {}).get("radius", 0) > 0:
			t.radius = clampf(float(towns[n].radius), TOWN_SIZES[0], TOWN_SIZES[1])


## The game always builds a town in the middle of a map. Where none is wanted, it gets one without houses.
func _empty_middle(front) -> void:
	var i: int = theirs.call("world/onemap_front.gd").centre_sector(front)
	var nature = front.nature
	if front.sectors[i].town != "" or nature._town_of.has(i):
		return
	nature._town_of[i] = nature.towns.size()
	nature.towns.append({"sector": i, "centre": front.sectors[i].centre, "name": "", "radius": 1.0, "city": false,
		"industrial": false, "size": 0, "park": false, "blocks": 0, "block_reach": 1.0, "frontage": Vector2(17, 23),
		"point_clear": 10.0, "orchards": 0.0, "yard_trees": [1.0, 1.0], "street_trees": 0.0, "edge_trees": 0.0,
		"houses": 0, "church": false})


func _roads(front, roads: Dictionary, o: Vector2) -> void:
	var lines: Array[PackedVector2Array] = []
	var towns := []
	for i in front.towns():
		towns.append(front.centre_of(i))
	towns.append_array(front.depots)
	var water := []
	if front.river_net != null:
		water = front.river_net.courses.map(func(c): return _thin(c.pts, 3.0))
	var bridges := 0
	for n in roads:
		var line := PackedVector2Array()
		for p in roads[n].points:
			var q := to_point(p) + o
			if line.is_empty() or line[-1].distance_to(q) > 1.0:
				line.append(q)
		if line.size() < 2:
			continue
		# Every bridge takes the game a while.
		var over := 0
		for river in water:
			over += _crossings(line, river, MOST_BRIDGES)
		if over >= MOST_BRIDGES or bridges + over > ALL_BRIDGES:
			_say("country.roads." + n, line[0] - o, "This road would need too many bridges, so it is left out. A road can have %d, and all roads together %d." % [MOST_BRIDGES - 1, ALL_BRIDGES])
			continue
		bridges += over
		# Towns and starting places look for roads that end in them, so a road through one becomes two.
		for part in _split_at(line, towns):
			lines.append(_even(part))
	front.roads.assign(lines)
	for t in front.nature.towns:
		t.erase("gen_gate")
		if not lines.any(func(l): return minf(l[0].distance_to(t.centre), l[-1].distance_to(t.centre)) < 40.0):
			_beside(t, lines)


## How often two lines cross. Stops counting at `enough`.
static func _crossings(a: PackedVector2Array, b: PackedVector2Array, enough: int) -> int:
	var count := 0
	for i in range(1, a.size()):
		var box := Rect2(a[i - 1], Vector2.ZERO).expand(a[i]).grow(0.1)
		for k in range(1, b.size()):
			if box.intersects(Rect2(b[k - 1], Vector2.ZERO).expand(b[k]).grow(0.1)) and Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[k - 1], b[k]) != null:
				count += 1
				if count >= enough:
					return count
	return count


## A town can also lie beside a road, and its street leads out to it at both ends. Where the drawn roads
## run like that, the town gets that street.
func _beside(town: Dictionary, lines: Array) -> void:
	var look: GDScript = theirs.call("world/map_gen_look.gd")
	var off: float = look.CITY_GATE_M if town.city else look.GATE_M
	var long: float = look.CITY_GATE_LEN if town.city else town.radius * look.GATE_LEN
	var best := 0
	for along in [Vector2.RIGHT, Vector2.DOWN]:
		for side in [1.0, -1.0]:
			for more in [0.0, look.GATE_FAR_PAST]:
				var out: Vector2 = Vector2(-along.y, along.x) * side * off
				var ends := [out - along * (long + more), out + along * (long + more)]
				var open := ends.map(func(e): return lines.any(func(l): return minf(l[0].distance_to(town.centre + e), l[-1].distance_to(town.centre + e)) < 15.0))
				if open.count(true) > best:
					best = open.count(true)
					town["gen_gate"] = [ends[0], ends[1], side, open[0], open[1]]


static func _to_line(p: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in range(1, line.size()):
		var near := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
		best = minf(best, near.distance_to(p))
	return best


## Rounds sharp corners and puts points at even distances, so that the road stays where it was drawn.
static func _even(line: PackedVector2Array) -> PackedVector2Array:
	var round := PackedVector2Array([line[0]])
	for i in range(1, line.size() - 1):
		var a := line[i - 1] - line[i]
		var b := line[i + 1] - line[i]
		if absf(a.angle_to(-b)) < 0.35:
			round.append(line[i])
			continue
		round.append(line[i] + a.limit_length(minf(a.length() * 0.3, 20.0)))
		round.append(line[i] + b.limit_length(minf(b.length() * 0.3, 20.0)))
	round.append(line[-1])
	var out := PackedVector2Array([round[0]])
	for i in range(1, round.size()):
		var n := maxi(1, ceili(round[i - 1].distance_to(round[i]) / 24.0))
		for k in n:
			out.append(round[i - 1].lerp(round[i], (k + 1.0) / n))
	return out


static func _split_at(line: PackedVector2Array, towns: Array) -> Array:
	var out := []
	var now := PackedVector2Array([line[0]])
	var done := []
	for i in range(1, line.size()):
		var cuts := []
		for c in towns:
			if c in done:
				continue
			var q := Geometry2D.get_closest_point_to_segment(c, line[i - 1], line[i])
			if q.distance_to(c) < 30.0 and q.distance_to(line[0]) > 40.0 and q.distance_to(line[-1]) > 40.0:
				cuts.append(q)
				done.append(c)
		cuts.sort_custom(func(a, b): return a.distance_to(line[i - 1]) < b.distance_to(line[i - 1]))
		for q in cuts:
			if now[-1].distance_to(q) > 1.0:
				now.append(q)
			if now.size() > 1:
				out.append(now)
			now = PackedVector2Array([q])
		if now[-1].distance_to(line[i]) > 1.0:
			now.append(line[i])
	if now.size() > 1:
		out.append(now)
	return out


func _rivers(front, settings, rivers: Dictionary, o: Vector2) -> void:
	var gen: GDScript = theirs.call("world/map_gen.gd")
	var dr: GDScript = theirs.call("world/desert_river.gd")
	var one: GDScript = theirs.call("world/onemap_front.gd")
	var net = dr.Waters.new()
	var lines := []
	var into := []
	for n in rivers:
		var line := PackedVector2Array()
		for p in rivers[n].points:
			line.append(to_point(p) + o)
		lines.append(line)
	for i in lines.size():
		var best := -1
		var end: Vector2 = lines[i][-1]
		for k in lines.size():
			if k == i:
				continue
			for a in range(1, lines[k].size()):
				var q := Geometry2D.get_closest_point_to_segment(end, lines[k][a - 1], lines[k][a])
				if q.distance_to(end) < JOIN and into.find(i) != k:
					lines[i][-1] = q
					best = k
		into.append(best)
	var names := rivers.keys()
	_mouths = {}
	for i in lines.size():
		var c = dr.Course.new()
		c.kind = dr.Kind.ARM
		c.pts = dr._resample(_soft(lines[i]), dr.STEP)
		var wide := float(rivers[names[i]].get("width", 20))
		var end := float(rivers[names[i]].get("mouth", wide))
		for k in c.pts.size():
			c.hw.append(clampf(lerpf(wide, end, float(k) / maxi(c.pts.size() - 1, 1)) * 0.5, 6.0, 13.0))
		if absf(end - wide) >= 1.0:
			_mouths[i] = end
		c.from = -1
		c.into = into[i]
		net.courses.append(c)
		if into[i] >= 0:
			net.junctions.append(c.pts[-1])
		lines[i] = c.pts
	net.city = front.sectors[one.centre_sector(front)].centre
	net.city_r = 0.0
	gen._courses = lines
	gen._into = into
	gen._lowlands = []
	gen._low_cells = {}
	if net.courses.is_empty():
		gen._net = null
	else:
		net.index()
		gen._net = net
		if theirs.call("world/map_gen_look.gd").lowlands():
			gen._lay_lowlands(front, settings, _rect(front))
	front.set_meta(&"lowlands", gen._lowlands.duplicate())
	front.river_net = gen._net


## Rounds the corners, because water doesn't turn on the spot. Ends stay where they are.
static func _soft(line: PackedVector2Array) -> PackedVector2Array:
	for i in 3:
		var out := PackedVector2Array([line[0]])
		for k in range(1, line.size()):
			out.append(line[k - 1].lerp(line[k], 0.25))
			out.append(line[k - 1].lerp(line[k], 0.75))
		out.append(line[-1])
		line = out
	return line


## Bridges where roads cross rivers. With `more`, the game also adds roads until every bank can be reached.
func _water(front, more: bool) -> void:
	var gen: GDScript = theirs.call("world/map_gen.gd")
	if gen._net == null:
		front.river_net = null
	elif more:
		front.river_net = gen.lay_water(front, front.nature)
	else:
		theirs.call("world/desert_river.gd")._fit_roads(front, front.nature, gen._net)
		front.river_net = gen._net


## Lakes and marshes: standing water, wide and with round ends. They come after the roads, so no road looks for a way around
## one and no bridge leads over it, but before all that keeps off the water.
func _lakes(front, lakes_drawn: Dictionary, o: Vector2) -> void:
	if lakes_drawn.is_empty():
		return
	var dr: GDScript = theirs.call("world/desert_river.gd")
	var net
	if front.river_net != null:
		net = front.river_net.localized(Vector2.ZERO)       # a copy, because the map's own may be used again
	else:
		net = dr.Waters.new()
		net.city = front.sectors[theirs.call("world/onemap_front.gd").centre_sector(front)].centre
		net.city_r = 0.0
	for n in lakes_drawn:
		var half := half_of(lakes_drawn[n])
		var line := PackedVector2Array(lakes_drawn[n].points.map(func(p): return to_point(p) + o))
		if line.size() == 1:
			line = PackedVector2Array([line[0] - Vector2(2, 0), line[0] + Vector2(2, 0)])
		var c = dr.Course.new()
		c.kind = dr.Kind.ARM
		# Wide water needs fewer points along it. With as many as a river has, filling it would take seconds.
		c.pts = dr._resample(_soft(line) if line.size() > 2 else line, maxf(dr.STEP, half * 0.25))
		if c.pts.size() < 2:
			c.pts = line.duplicate()
		c.hw.resize(c.pts.size())
		c.hw.fill(half)
		c.from = -1
		c.into = -1
		c.set_meta(&"box_lake", n)
		net.courses.append(c)
		for i in line.size():
			line[i] -= o
		lakes.append({"line": _soft(line) if line.size() > 2 else line, "half": half, "marsh": lakes_drawn[n].get("kind") == "marsh"})
	net.index()
	front.river_net = net


static func half_of(lake: Dictionary) -> float:
	return clampf(float(lake.get("width", 100)), 30.0, 300.0) * 0.5


## Marshes are as shallow as a ford, all over. Only men go through.
func _marshes(drawn: Dictionary) -> Array:
	var out := []
	for n in drawn:
		if drawn[n].get("kind") == "marsh" and ford_maker != null and hills != null:
			out.append(ford_maker.marsh(n, PackedVector2Array(drawn[n].points.map(to_point)), half_of(drawn[n])))
	return out


func _plateaus(front, plateaus: Dictionary, o: Vector2) -> void:
	var kinds: GDScript = theirs.call("world/terrace_set.gd")
	var ts = kinds.new()
	ts.water = front.river_net
	var ids := {}
	var names := plateaus.keys()
	names.sort_custom(func(a, b): return int(plateaus[a].get("level", 1)) < int(plateaus[b].get("level", 1)))
	for n in names:
		var p: Dictionary = plateaus[n]
		var id: String = "country.plateaus." + n
		var line := PackedVector2Array()
		for q in p.outline:
			line.append(to_point(q) + o)
		var level := int(p.get("level", 1))
		var under := -1
		if level > 1:
			for m in ids:
				var t = ts.terraces[ids[m]]
				if t.level == level - 1 and Geometry2D.clip_polygons(line, t.outline).is_empty():
					under = t.id
			if under < 0:
				_say(id, line[0] - o, "This plateau has to lie on top of another one, with all its corners.")
				continue
		var got: int = ts._add(_dense(line), kinds.Kind.SUMMIT if level > 1 else kinds.Kind.MESA, level, under)
		if got < 0:
			_say(id, line[0] - o, "There is no room for this plateau: it needs a ledge of about 30 metres on all sides." if level > 1
				else "The game can't build a plateau of this shape.")
			continue
		ids[n] = got
	var count := 0
	for n in ids:
		count += plateaus[n].get("ramps", []).size()
	var tries := clampi(ALL_RAMP_TRIES / maxi(count, 1), 5, RAMP_TRIES)
	for n in ids:
		for ramp in plateaus[n].get("ramps", []):
			_ramp(ts, ids[n], ramp, o, "country.plateaus.%s" % n, tries)
		if ts.terraces[ids[n]].ramps.is_empty():
			_say("country.plateaus." + n, ts.terraces[ids[n]].outline[0] - o, "Nobody can get up here: this plateau has no ramp.")
	if ts.terraces.is_empty():
		front.terraces = null
		return
	ts._finish()
	_measure(ts, front)
	theirs.call("world/hill_sites.gd").lay(ts, front.nature.roads, front.seed)
	if theirs.call("world/desert_map.gd").on:
		ts.hamlets = theirs.call("world/desert_hamlets.gd").sites_for(ts, _keep(front, kinds), front.seed)
	front.terraces = ts


## What the cliff villages of a desert map have to keep clear of.
func _keep(front, kinds: GDScript):
	var one: GDScript = theirs.call("world/onemap_front.gd")
	var middle: int = one.centre_sector(front)
	var k = kinds._Keep.new()
	k.e = front.extent()
	k.lo = _rect(front).position
	k.hi = _rect(front).end
	k.s = 1.0
	k.city = front.centre_of(middle)
	k.city_r = theirs.call("world/city_plan.gd").radius_for(one.half()) + kinds.CITY_PAD if front.is_city(middle) else 0.0
	for i in front.towns():
		if i != middle or not front.is_city(i):
			k.towns.append([front.centre_of(i), front.nature.town_of(i).radius + kinds.TOWN_PAD])
	k.depots.append_array(front.depots)
	k.water = front.river_net
	for line in front.nature.roads:
		var r := Rect2(line[0], Vector2.ZERO)
		for p in line:
			r = r.expand(p)
		k.roads.append(line)
		k.road_rects.append(r)
	return k


## The game rolls dice for the shape of a ramp, so roll until one fits the wish.
func _ramp(ts, id: int, ramp: Dictionary, o: Vector2, name: String, tries: int) -> void:
	var at := to_point(ramp.at) + o
	var width := maxf(float(ramp.get("width", 14)), RAMP_LEAST)
	var best := -1
	var best_off := INF
	for i in tries:
		var dice := RandomNumberGenerator.new()
		dice.seed = i + 1
		var got: int = ts._lay_slope(id, at, dice, null, width + 1.5)
		if got < 0:
			continue
		var r = ts.ramps[got]
		var off: float = absf(r.hw * 2.0 - width) * 2.0 + r.head.distance_to(at) + absf(r.shear) * 2.0
		_take_ramp_back(ts, id, r)
		if off < best_off:
			best_off = off
			best = i + 1
			if off < 3.0:
				break
	if best < 0:
		_say(name, at - o, "There is no room for a ramp here.")
		return
	var again := RandomNumberGenerator.new()
	again.seed = best
	ts._lay_slope(id, at, again, null, width + 1.5)


func _take_ramp_back(ts, id: int, r) -> void:
	var t = ts.terraces[id]
	var n: int = t.outline.size()
	var e: int = r.i0
	while e != r.i1:
		t.open[e] = 0
		e = (e + 1) % n
	t.ramps.erase(r.id)
	ts.ramps.pop_back()


## A point every few steps, so that ramps can begin anywhere on the edge.
static func _dense(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		var n := maxi(1, ceili(a.distance_to(b) / 2.5))
		for k in n:
			out.append(a.lerp(b, float(k) / n))
	return out


func _woods(front, woods: Dictionary, o: Vector2) -> void:
	var nature = front.nature
	if not _knows_woods():
		_say("country.woods", Vector2.ZERO, "The woods of this version of the game work differently. They are left as they were.")
		return
	nature.woods.clear()
	nature._woods_of.clear()
	nature.wood_trees_max = maxi(nature.wood_trees_max, TREES) if not woods.is_empty() else nature.wood_trees_max
	for n in woods:
		var w = a_wood(n, woods[n], o)
		if w == null:
			_say("country.woods." + n, to_point(woods[n].outline[0]), "The game can't build a wood of this shape.")
			continue
		w.id = nature.woods.size()
		nature.woods.append(w)
		for i in nature._sectors_touching(front, w.rect.grow(4.0)):
			var list: PackedInt32Array = nature._woods_of.get(i, PackedInt32Array())
			list.append(w.id)
			nature._woods_of[i] = list


func _knows_woods() -> bool:
	if _wood == null:
		_wood = GDScript.new()
		_wood.source_code = WOOD
		if _wood.reload() != OK:
			_wood = null
	return _wood != null


## One wood as the game wants it, or null if it can't be built. `o` is the middle of the map in the game's own numbers.
func a_wood(n: String, entry: Dictionary, o: Vector2):
	if not _knows_woods() or entry.get("outline", []).size() < 3:
		return null
	var w = _wood.new()
	for p in entry.outline:
		w.outline.append(to_point(p) + o)
	w.seed = absi(hash(n))
	w.thick = clampf(float(entry.get("density", 70)) / 100.0, 0.2, 1.0)
	w.deepest = maxf((w.thick - 0.2) * 14.0, 0.01)
	for part in Geometry2D.decompose_polygon_in_convex(w.outline):
		w.blobs.append(_blob(part, theirs.call("world/front_nature.gd").BINS))
	if w.blobs.is_empty():
		return null
	w.rect = Rect2(w.outline[0], Vector2.ZERO)
	for p in w.outline:
		w.rect = w.rect.expand(p)
	w.centre = w.rect.get_center()
	return w


## A middle and how far the edge is from it in every direction.
static func _blob(part: PackedVector2Array, bins: int) -> Array:
	var c := Vector2.ZERO
	for p in part:
		c += p / part.size()
	var out := PackedFloat32Array()
	for i in bins:
		var far := c + Vector2.from_angle(-PI + TAU * (i + 0.5) / bins) * 6000.0
		var reach := 0.0
		for k in part.size():
			var x = Geometry2D.segment_intersects_segment(c, far, part[k], part[(k + 1) % part.size()])
			if x != null:
				reach = maxf(reach, c.distance_to(x))
		out.append(reach)
	return [c, out]


## Rivers and lakes whose banks were chosen, for game/fords.gd: [{line, look}].
static func _banks(country: Dictionary) -> Array:
	var out := []
	for layer in ["rivers", "lakes"]:
		for x in country[layer].values() if country.get(layer) is Dictionary else []:
			if x.get("banks") in ["bare", "reeds", "stones"] and not x.points.is_empty():
				out.append({"line": PackedVector2Array(x.points.map(to_point)), "look": x.banks})
	return out


## Where the shallow places are, for the rivers as they came out.
func _fords(front, drawn: Dictionary, o: Vector2) -> Array:
	if drawn.is_empty():
		return []
	if ford_maker == null or hills == null:
		_say("", Vector2.ZERO, "This version of Defilade can't have fords, so they are left out.")
		return []
	var rivers := []
	for c in front.river_net.courses if front.river_net != null else []:
		if c.has_meta(&"box_lake"):
			continue
		var line := PackedVector2Array()
		for p in c.pts:
			line.append(p - o)
		rivers.append({"points": line, "half": c.hw})
	var lonely := []
	var out: Array = ford_maker.find(drawn, rivers, lonely)
	for n in lonely:
		_say("country.fords." + n, to_point(drawn[n].at), "There is no river here, so there is no ford.")
	return out


## Hills come last, because they make room for everything else.
func _hills(front, settings, country: Dictionary, o: Vector2) -> void:
	var drawn: Dictionary = country.get("hills") if country.get("hills") is Dictionary else {}
	if drawn.is_empty() and fords.is_empty():
		return
	if hills == null or relief == null:
		_say("", Vector2.ZERO, "This version of Defilade can't have hills with smooth sides, so they are left out.")
		return
	var told := problems
	problems = []
	var seen := survey(front, settings)
	problems = told
	seen.country["hills"] = drawn
	seen.country["lakes"] = country.get("lakes") if country.get("lakes") is Dictionary else {}
	var shape = relief.new()
	if not shape.make(seen.country, seen, seen.half, own) and not drawn.is_empty():
		_say("", Vector2.ZERO, "Nothing is left of the hills: something that has to lie flat is everywhere they are." if shape.left_out == 0
			else "The hills and what has to stay flat beside them are too much together, so there are none. Use fewer, or make them smaller.")
		if fords.is_empty():
			return
	var land = hills.with_hills(front.terraces, shape, o)
	if land == null:
		_say("", Vector2.ZERO, hills.why)
		fords = []
		return
	land.fords = fords
	land.shape = ford_maker
	_measure(land, front)
	front.terraces = land


# --- What a land looks like ------------------------------------------------------------------------

## The land as plain data in the words of a scenario.
func survey(front, settings) -> Dictionary:
	var gen: GDScript = theirs.call("world/map_gen.gd")
	var o: Vector2 = front.extent() * 0.5
	var land := {"towns": {}, "roads": {}, "rivers": {}, "woods": {}, "plateaus": {}, "hills": {}, "lakes": {}, "fords": {}, "fields": {}, "starts": {}}
	for i in front.towns():
		var s = front.sectors[i]
		var rec: Dictionary = front.nature.town_of(i)
		var n := String(s.get_meta(&"box_town", ""))
		if n == "":
			n = "town_%d" % (land.towns.size() + 1)
		land.towns[n] = {"at": to_list(s.centre - o), "radius": CITY_GROUND if s.city else roundi(rec.get("radius", 64.0)),
			"kind": "industry" if s.industrial else ("city" if s.city else "town"), "name": s.town, "seed": s.seed}
	for i in front.nature.roads.size():
		land.roads["road_%d" % (i + 1)] = {"points": to_lists(_few(front.nature.roads[i], 0.6), -o)}
	var bridges := []
	if front.river_net != null:
		for i in front.river_net.courses.size():
			var c = front.river_net.courses[i]
			if c.has_meta(&"box_lake"):
				continue
			land.rivers["river_%d" % (i + 1)] = {"points": to_lists(_few(c.pts, 1.0), -o), "width": snappedf(c.hw[c.hw.size() / 2] * 2.0, 0.1)}
			if _mouths.has(i):
				land.rivers["river_%d" % (i + 1)].merge({"width": snappedf(c.hw[0] * 2.0, 0.1), "mouth": snappedf(c.hw[-1] * 2.0, 0.1)}, true)
		for x in front.river_net.crossings:
			bridges.append({"at": to_list(x.at - o), "facing": facing(x.dir.orthogonal())})
	var half: float = self.half if self.half > 0.0 else gen._map_rect_of(front, settings).size.x * 0.5
	var woods := []             # [size, what a scenario says about it]
	for w in front.nature.woods:
		var shapes: Array = [w.outline] if "outline" in w else _joined(w.outlines()).map(func(line): return _corners(line))
		for shape in shapes:
			for part in _tidy_wood(shape, o, half + PAST_EDGE):
				woods.append([_size_of(part), {"outline": to_lists(part, -o), "density": roundi(w.thick * 100) if "outline" in w else 100}])
	# Large maps can have more woods than a scenario may hold. Then the smallest are left out.
	woods.sort_custom(func(a, b): return a[0] > b[0])
	var points := 0
	for wood in woods.slice(0, MOST_WOODS):
		points += wood[1].outline.size()
		if points > MOST_WOOD_POINTS:
			break
		land.woods["wood_%d" % (land.woods.size() + 1)] = wood[1]
	if front.terraces != null:
		for t in front.terraces.terraces:
			if "spare" in front.terraces and front.terraces.spare == t.id:
				continue
			var ramps := []
			for r in t.ramps:
				var ramp = front.terraces.ramps[r]
				ramps.append({"at": to_list(ramp.head - o), "width": snappedf(ramp.hw * 2.0, 0.1)})
			land.plateaus["plateau_%d" % (t.id + 1)] = {"outline": to_lists(_corners(t.outline), -o), "level": t.level, "ramps": ramps}
	if is_autumn_v2(settings):
		_survey_v2(settings, land)
	for i in front.depots.size():
		land.starts["start_%d" % (i + 1)] = {"at": to_list(front.depots[i] - o)}
	var streets := []
	var houses := []
	var grounds := []
	for l in gen.layouts(front, settings):
		_town_plan(l[0], l[1] - o, streets, houses, grounds)
	_find_wet_roads(front, o)
	_find_lonely(front, land, o)
	_find_bridges(front, land, bridges)
	return {"half": snappedf(half, 0.1), "country": land, "streets": streets, "houses": houses, "grounds": grounds,
		"bridges": bridges, "relief": _relief(gen, settings, o - Vector2(half, half), half * 2.0), "problems": problems.duplicate(true)}


## Lakes and mountains of such a map in our words: a lake is as wide as it is on average, in three parts, and a mountain is a
## plateau without a way up. Both are counted from the middle of the map already.
func _survey_v2(settings, land: Dictionary) -> void:
	var made = settings.survey()
	if made == null or not made.get("pools") is PackedVector3Array or not made.get("ridges") is Array:
		return
	var pools: PackedVector3Array = made.pools
	var many := int(settings.lakes)
	var each := pools.size() / many if many > 0 else 0
	for i in many if each > 0 else 0:
		var parts := [[0, each / 4], [each / 4, each - 1 - each / 4], [each - 1 - each / 4, each - 1]]
		for k in parts.size():
			var line := PackedVector2Array()
			var wide := 0.0
			for j in range(i * each + parts[k][0], i * each + parts[k][1] + 1):
				line.append(Vector2(pools[j].x, pools[j].y))
				wide += pools[j].z * 2.0
			land.lakes["lake_%d%s" % [i + 1, ["", "_b", "_c"][k]]] = {"kind": "lake", "points": to_lists(_few(line, 1.0), Vector2.ZERO), "width": snappedf(wide / line.size(), 0.1)}
	for ridge in made.ridges:
		if ridge is Dictionary and ridge.get("shape") is PackedVector2Array:
			land.plateaus["mountain_%d" % (land.plateaus.size() + 1)] = {"outline": to_lists(_corners(ridge.shape), Vector2.ZERO), "level": 1, "ramps": []}


## The heights behind the lines on the game's own maps, as bytes in base64, row by row from the north-west.
## "" if this version of the game can't tell. The map is only plainer then, so it isn't in NEEDS.
static func _relief(gen: GDScript, settings, from: Vector2, wide: float) -> String:
	if not gen.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "relief_at" and m.args.size() == 2):
		return ""
	var heights := PackedByteArray()
	for y in RELIEF:
		for x in RELIEF:
			var high = gen.relief_at(settings.seed, from + Vector2(x + 0.5, y + 0.5) * wide / RELIEF)
			heights.append(clampi(roundi(high * 255.0), 0, 255) if high is float else 0)
	return Marshalls.raw_to_base64(heights)


## The parts of a wood that a scenario can hold: nothing far outside the map, no scraps, and no outline that crosses itself.
static func _tidy_wood(outline: PackedVector2Array, middle: Vector2, far: float) -> Array:
	var square := PackedVector2Array([middle + Vector2(-far, -far), middle + Vector2(far, -far), middle + Vector2(far, far), middle + Vector2(-far, far)])
	var parts := []
	for part in Geometry2D.intersect_polygons(outline, square):
		# Rounding can make a very narrow neck cross itself. Taking a little off and putting it back cuts such necks.
		if Geometry2D.triangulate_polygon(PackedVector2Array(to_lists(part, -middle).map(to_point))).is_empty():
			for smaller in Geometry2D.offset_polygon(part, -0.8):
				parts.append_array(Geometry2D.offset_polygon(smaller, 0.5))
		else:
			parts.append(part)
	return parts.filter(func(part): return not Geometry2D.is_polygon_clockwise(part) and _size_of(part) >= SCRAP) \
		.map(func(part): return _corners(part) if part.size() > MOST.line_points else part)


static func _size_of(outline: PackedVector2Array) -> float:
	var sum := 0.0
	for i in outline.size():
		sum += outline[i - 1].cross(outline[i])
	return absf(sum) * 0.5


## A line with as few points as it needs, and never more than a scenario may have.
static func _few(line: PackedVector2Array, off: float) -> PackedVector2Array:
	var few := _thin(line, off)
	while few.size() > MOST.line_points:
		off *= 1.5
		few = _thin(line, off)
	return few


## Roads that run into a river where no bridge could be built.
func _find_wet_roads(front, o: Vector2) -> void:
	if front.river_net == null:
		return
	for line in front.nature.roads:
		for i in range(1, line.size()):
			var p: Vector2 = line[i - 1].lerp(line[i], 0.5)
			if front.river_net.edge_d(p, 60.0) < 0.0 and not front.river_net.crossings.any(func(x): return x.at.distance_to(p) < BRIDGE):
				_say("", p - o, "A road runs into the water here, and there is no room for a bridge. Move the water, make the river straighter, or let the road cross somewhere else.")
				break


## Rivers without any bridge, and bridges that nearly touch.
func _find_bridges(front, land: Dictionary, bridges: Array) -> void:
	if front.river_net == null:
		return
	var i := 0
	for n in land.rivers:
		if not front.river_net.crossings.any(func(x): return x.course == i):
			_say("country.rivers." + n, _middle_of(land.rivers[n].points), "No bridge leads over this river.")
		i += 1
	for a in bridges.size():
		for b in a:
			var at := to_point(bridges[a].at)
			if at.distance_to(to_point(bridges[b].at)) < BRIDGE:
				_say("", at, "Two bridges are so close together here that the game may leave one out.")


static func _middle_of(points: Array) -> Vector2:
	return to_point(points[points.size() / 2])


## Towns and starting places that no road leads to, or from which no road leads to the others.
func _find_lonely(front, land: Dictionary, o: Vector2) -> void:
	var lines: Array = front.nature.roads
	var group := range(lines.size())
	for a in lines.size():
		for b in lines.size():
			if a != b and group[a] != group[b] and minf(_to_line(lines[a][0], lines[b]), _to_line(lines[a][-1], lines[b])) < MEET:
				var old: int = group[b]
				for k in group.size():
					if group[k] == old:
						group[k] = group[a]
	var places := []
	for layer in ["towns", "starts"]:
		for n in land[layer]:
			var at := to_point(land[layer][n].at)
			var spots := [at + o]
			for t in front.nature.towns:
				if layer == "towns" and t.centre.distance_to(at + o) < 1.0 and t.has("gen_gate"):
					spots.append_array([t.centre + t.gen_gate[0], t.centre + t.gen_gate[1]])
			var on := -1
			for i in lines.size():
				if on < 0 and spots.any(func(s): return minf(s.distance_to(lines[i][0]), s.distance_to(lines[i][-1])) < 40.0):
					on = group[i]
			places.append({"id": "country.%s.%s" % [layer, n], "at": at, "on": on, "is": "town" if layer == "towns" else "starting place"})
	var most := -1
	var count := 0
	for p in places:
		var same := places.filter(func(q): return q.on == p.on).size()
		if p.on >= 0 and same > count:
			count = same
			most = p.on
	for p in places:
		if p.on < 0:
			_say(p.id, p.at, "No road leads to this %s." % p.is)
		elif p.on != most:
			_say(p.id, p.at, "The roads from this %s don't lead to the other places." % p.is)


func _town_plan(plan, at: Vector2, streets: Array, houses: Array, grounds: Array) -> void:
	for s in plan.streets:
		streets.append({"points": to_lists(_thin(s.pts, 0.5), at), "width": snappedf(s.width, 0.1)})
	for p in plan.plots:
		if p.square or p.park:
			grounds.append({"kind": "park" if p.park else "square", "at": to_list(p.rect.get_center() + at), "size": to_list(p.rect.size)})
			continue
		var house := _house(p.rect, at, "church" if p.church else ("block" if p.block else "house"), maxi(p.storeys, 1), p.front)
		if house.kind == "house" and not plan.get("industries") is Array:
			house["yard"] = true        # a village: the house itself stands somewhere in there
		houses.append(house)
	for q in plan.get("quarters") if plan.get("quarters") is Array else []:
		grounds.append({"kind": "quarter", "at": to_list(q.get_center() + at), "size": to_list(q.size)})
	for g in plan.get("gardens") if plan.get("gardens") is Array else []:
		if g is Object and g.get("rect") is Rect2:
			grounds.append({"kind": "garden", "at": to_list(g.rect.get_center() + at), "size": to_list(g.rect.size)})
	# From the end of a street to where a road begins.
	for g in plan.get("gate_doors") if plan.get("gate_doors") is Array else []:
		if g.size() > 3 and g[2] is Vector2 and g[3] is Vector2 and g[0] != null and g[0].pts.size() > 1:
			var pts: PackedVector2Array = g[0].pts
			var first := int(g[1]) == 0
			var from := pts[0] if first else pts[-1]
			var out := (from - (pts[1] if first else pts[-2])).normalized()
			streets.append({"points": to_lists(_bend(from, out, g[2], g[3]), at), "width": 6.0})
	for list in [plan.town_blocks, plan.get("sites")]:
		for b in list if list is Array else []:
			houses.append(_house(b.rect, at, "block", b.storeys, Vector2.DOWN))


static func _bend(from: Vector2, out: Vector2, to: Vector2, on: Vector2) -> PackedVector2Array:
	var pull := from.distance_to(to) * 0.4
	var line := PackedVector2Array()
	for i in 9:
		line.append(from.bezier_interpolate(from + out * pull, to - on * pull, to, i / 8.0))
	return line


## `size` is what stands along the front first, however the house is turned.
static func _house(r: Rect2, at: Vector2, kind: String, floors: int, front: Vector2) -> Dictionary:
	var a := facing(front)
	var size := r.size if a % 180 == 0 else Vector2(r.size.y, r.size.x)
	return {"at": to_list(r.get_center() + at), "size": to_list(size), "facing": a, "kind": kind, "floors": floors}


# --- Points ----------------------------------------------------------------------------------------

static func to_point(p) -> Vector2:
	return p if p is Vector2 else Vector2(float(p[0]), float(p[1]))


static func to_list(p: Vector2) -> Array:
	return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)]


static func to_lists(line: PackedVector2Array, by: Vector2) -> Array:
	var out := []
	for p in line:
		out.append(to_list(p + by))
	return out


## Clockwise from north, in whole degrees.
static func facing(d: Vector2) -> int:
	return posmod(roundi(rad_to_deg(atan2(d.x, -d.y))), 360)


## Leaves out points that lie on the line anyway.
static func _thin(line: PackedVector2Array, room: float) -> PackedVector2Array:
	if line.size() < 3:
		return line
	var far := 0.0
	var at := 0
	for i in range(1, line.size() - 1):
		var d := line[i].distance_to(Geometry2D.get_closest_point_to_segment(line[i], line[0], line[-1]))
		if d > far:
			far = d
			at = i
	if far <= room:
		return PackedVector2Array([line[0], line[-1]])
	var out := _thin(line.slice(0, at + 1), room)
	out.append_array(_thin(line.slice(at), room).slice(1))
	return out


## An outline of at most 64 corners.
static func _corners(line: PackedVector2Array) -> PackedVector2Array:
	var room := 0.5
	var ring := line.duplicate()
	ring.append(line[0])
	while true:
		var half := ring.size() / 2
		var out := _thin(ring.slice(0, half + 1), room)
		out.append_array(_thin(ring.slice(half), room).slice(1))
		out.resize(out.size() - 1)
		if out.size() <= MOST.line_points:
			return out
		room *= 1.5
	return line


## Overlapping outlines become one.
static func _joined(lines: Array) -> Array:
	var out := []
	for line in lines:
		var now: PackedVector2Array = line
		var again := true
		while again:
			again = false
			for other in out:
				var both := Geometry2D.merge_polygons(now, other).filter(func(p): return not Geometry2D.is_polygon_clockwise(p))
				if both.size() == 1:
					out.erase(other)
					now = both[0]
					again = true
					break
		out.append(now)
	return out
