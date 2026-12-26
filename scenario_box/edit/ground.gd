extends RefCounted
## Answers questions about the land, for those who can't look at the map: what lies around a spot, and what can be seen
## from it. It knows only the plan: outlines, lines and houses. It changes nothing, and knows no window and no game.

const WAYS := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
const SHORT := ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
const THICK := 20.0             # metres of wood that count as "can't see through". A guess.
const MOST_FAR := 1500.0
const EYES := 1.5               # metres: a wall or fence from this height on hides a standing man
const TRUCK := Vector2(7.0, 2.4)

var map_data: RefCounted
var land := {}                  # layer -> name -> entry, as map_data.land gives it
var houses := []                # [{"box": Rect2, "name"}]
var streets := []
var bridges := []
var things := []                # [[id, layer, entry]]: works, craters, places
var relief: RefCounted          # how high the hills are, or null without any
var words: Callable             # turns "@town.mill" into words. May be empty.

var _outlines := {}
var screens := []               # [[from, to, name]]: walls, fences and trucks that are high enough to hide behind


func setup(the_map_data: RefCounted, scenario: Dictionary, survey: Dictionary, words_of := Callable()) -> void:
	map_data = the_map_data
	words = words_of
	houses = []
	things = []
	screens = []
	var map: Dictionary = scenario.get("map") if scenario.get("map") is Dictionary else {}
	land = map_data.land(map, survey)
	relief = map_data.relief_of(map, survey)
	for layer in ["woods", "plateaus"]:
		_outlines[layer] = {}
		for n in land[layer]:
			var line: PackedVector2Array = map_data.points_of("country." + layer, _table(land[layer][n]))
			if line.size() > 2:
				_outlines[layer][n] = line
	var drawn: Dictionary = map_data.layer_in(scenario, "buildings")
	for n in drawn:
		_add_house(_table(drawn[n]), "buildings." + str(n))
	var gone := []                      # where the maker has taken a house of the map away
	var changes: Dictionary = map_data.layer_in(scenario, "changes")
	for n in changes:
		var change := _table(changes[n])
		if change.get("gone") is bool and change.gone and map_data.is_point(change.get("at")):
			gone.append(map_data.point(change.at))
	for house in survey.get("houses", []):
		var box: Rect2 = map_data.footprint(_table(house))
		if not gone.any(func(at: Vector2) -> bool: return box.has_point(at)):
			_add_house(_table(house), "")
	for house in map_data.layer_in(scenario, "buildings").values():
		for part in map_data.yard_of(_table(house)):
			_add_screen(part, "a yard")
	streets = survey.get("streets", [])
	bridges = survey.get("bridges", [])
	for layer in ["works", "craters", "props", "places"]:
		var all: Dictionary = map_data.layer_in(scenario, layer)
		for n in all:
			if all[n] is Dictionary and not map_data.points_of(layer, all[n]).is_empty():
				things.append(["%s.%s" % [layer, n], layer, all[n]])
				if layer == "props":
					_add_screen(all[n], "props.%s" % n)


func _add_house(house: Dictionary, name: String) -> void:
	var box: Rect2 = map_data.footprint(house)
	if box.has_area():
		houses.append({"box": box, "name": name if name != "" else str(house.get("kind", "house")).left(30)})


func _add_screen(e: Dictionary, name: String) -> void:
	var points: PackedVector2Array = map_data.points_of("props", e)
	var kind := str(e.get("kind"))
	if kind == "truck":
		var along: Vector2 = map_data.direction(map_data.facing_of(e)) * TRUCK.x * 0.5
		var across := along.orthogonal().normalized() * TRUCK.y * 0.5
		screens.append([points[0] - along, points[0] + along, name])
		screens.append([points[0] - across, points[0] + across, name])
	elif kind in ["stone_wall", "fence"]:
		var usual: float = map_data.fields_of("props", e).tall.usual
		if map_data._number(e.get("tall"), usual) >= EYES:
			for i in range(1, points.size()):
				screens.append([points[i - 1], points[i], name])


# --- Where is it

static func way(by: Vector2) -> String:
	return WAYS[posmod(roundi(degrees_of(by) / 45.0), 8)]


static func degrees_of(by: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(by.x, -by.y)), 360.0)


## "[120, -340], in Weir" or "[10, 20], 180 m north-east of Weir".
func spot(p: Vector2) -> String:
	var text := "[%d, %d]" % [roundi(p.x), roundi(p.y)]
	var best := INF
	var after := ""
	for n in land.get("towns", {}):
		var town := _table(land.towns[n])
		if not map_data.is_point(town.get("at")):
			continue
		var middle: Vector2 = map_data.point(town.at)
		var far := middle.distance_to(p)
		if far < best:
			best = far
			after = ", in %s" % name_of(n, town) if far <= map_data.width_of("country.towns", town) * 0.5 else ", %d m %s of %s" % [roundi(far), way(p - middle), name_of(n, town)]
	return text + after


func name_of(n: String, entry: Dictionary) -> String:
	var own = entry.get("name")
	if not own is String or own == "":
		return n
	return "\"%s\" (country.towns.%s)" % [str(words.call(own) if words.is_valid() else own).left(60), n]


## 0 for the plain, 1 or 2 on a plateau.
func level(p: Vector2) -> int:
	var out := 0
	for n in _outlines.plateaus:
		if Geometry2D.is_point_in_polygon(p, _outlines.plateaus[n]):
			var one = _table(land.plateaus[n]).get("level", 1)
			out = maxi(out, int(one) if one is int or one is float else 1)
	return out


## Metres over the plain, on a hill.
func height(p: Vector2) -> float:
	return relief.at(p) if relief != null else 0.0


# --- What lies around it

func around(p: Vector2, reach: float) -> Array:
	var out := ["%s, %s." % [spot(p), "on high ground of level %d" % level(p) if level(p) > 0 else ("on a hill, %d m high" % roundi(height(p)) if height(p) >= 1.0 else "on the plain")]]
	for n in _outlines.woods:
		if Geometry2D.is_point_in_polygon(p, _outlines.woods[n]):
			out.append("It is inside country.woods.%s." % n)
	var near := []
	for house in houses:
		var far := _from_box(p, house.box)
		if far <= reach:
			near.append([far, house])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if not near.is_empty():
		out.append("Houses within %d m: %d. The nearest: %s." % [roundi(reach), near.size(), "; ".join(near.slice(0, 6).map(func(h: Array) -> String:
			var box: Rect2 = h[1].box
			return "%s %d x %d m at %s, %d m %s" % [h[1].name, roundi(box.size.x), roundi(box.size.y), _pair(box.get_center()), roundi(h[0]), way(box.get_center() - p)]))])
	var rows := []
	for layer in ["towns", "roads", "rivers", "lakes", "fords", "woods", "fields", "plateaus", "hills", "starts"]:
		for n in land[layer]:
			_row(rows, "country.%s.%s" % [layer, n], "country." + layer, _table(land[layer][n]), p, reach)
	for thing in things:
		_row(rows, thing[0], thing[1], thing[2], p, reach)
	for i in streets.size():
		if streets[i] is Dictionary:
			_row(rows, "street", "country.roads", streets[i], p, reach)
	for bridge in bridges:
		if bridge is Dictionary and map_data.is_point(bridge.get("at")):
			var at: Vector2 = map_data.point(bridge.at)
			if at.distance_to(p) <= reach:
				rows.append([at.distance_to(p), "bridge at %s, %d m %s" % [_pair(at), roundi(at.distance_to(p)), way(at - p)]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var streets_told := 0
	var told := 0
	for row in rows:
		if row[1].begins_with("street"):
			streets_told += 1
			if streets_told > 3:
				continue
		out.append("- " + row[1])
		told += 1
		if told >= 40:
			out.append("And %d more. Ask with a smaller reach." % (rows.size() - told))
			break
	if rows.is_empty() and near.is_empty():
		out.append("Nothing but open ground within %d m." % roundi(reach))
	return out


func _row(rows: Array, id: String, layer: String, entry: Dictionary, p: Vector2, reach: float) -> void:
	var line: PackedVector2Array = map_data.points_of(layer, entry)
	if line.is_empty():
		return
	var far: float = map_data.distance_to(layer, entry, p)
	if far > reach:
		return
	var kind: String = map_data.about(layer, entry).get("one", "Place") if id != "street" else "Street"
	var text := "%s%s: " % [id, " (%s)" % kind if id != "street" else ""]
	if far <= 0.0:
		text += "right here"
	else:
		var closed: bool = line.size() > 2 and map_data.shape_of(layer, entry) in ["box", "area"]
		var at := line[0]
		for i in range(0 if closed else 1, line.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
			if q.distance_to(p) < at.distance_to(p):
				at = q
		text += "%d m %s, nearest at %s" % [roundi(far), way(at - p), _pair(at)]
	rows.append([far, text])


# --- What can be seen

## {"clear": bool, "far": metres to what is in the way, "why": what that is}
func line(from: Vector2, to: Vector2) -> Dictionary:
	var long := from.distance_to(to)
	var out := {"clear": true, "far": long, "why": ""}
	if long < 0.5:
		return out
	var ahead := (to - from) / long
	for house in houses:
		var box: Rect2 = house.box
		if box.grow(0.5).has_point(from) or box.grow(0.5).has_point(to):
			continue        # who is in a house looks out of its windows
		var far := _enters(from, to, box)
		if far < out.far:
			out = {"clear": false, "far": far, "why": house.name if house.name.contains(".") else "a %s at %s" % [house.name, _pair(box.get_center())]}
	for screen in screens:
		var hit = Geometry2D.segment_intersects_segment(from, to, screen[0], screen[1])
		if hit != null and from.distance_to(hit) < out.far:
			out = {"clear": false, "far": from.distance_to(hit), "why": screen[2]}
	for n in _outlines.woods:
		var deep := 0.0
		for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, to]), _outlines.woods[n]):
			deep += part[0].distance_to(part[-1])
			if deep > THICK:
				var far: float = minf(from.distance_to(part[0]), from.distance_to(part[-1])) + THICK
				if far < out.far:
					out = {"clear": false, "far": far, "why": "country.woods.%s" % n}
				break
	var high := maxi(level(from), level(to))
	for n in _outlines.plateaus:
		var one = _table(land.plateaus[n]).get("level")
		var up := int(one) if one is int or one is float else 1
		if up <= high:
			continue
		for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([from, to]), _outlines.plateaus[n]):
			var far: float = minf((part[0] - from).dot(ahead), (part[-1] - from).dot(ahead))
			if far < out.far:
				out = {"clear": false, "far": far, "why": "the high ground country.plateaus.%s" % n}
	if relief != null and relief.hides(from, to):
		var top: Vector2 = relief.crest(from, to)
		if from.distance_to(top) < out.far:
			out = {"clear": false, "far": from.distance_to(top), "why": "a hill, %d m high there" % roundi(height(top))}
	return out


func sees(from: Vector2, to: Vector2) -> String:
	var found := line(from, to)
	var text := "From %s to %s it is %d m to the %s. " % [_pair(from), _pair(to), roundi(from.distance_to(to)), way(to - from)]
	if found.clear:
		text += "On the plan nothing stands in between."
	else:
		text += "The view ends after %d m at %s." % [roundi(found.far), found.why]
	var up := level(to) - level(from)
	if up != 0:
		text += " The far end lies %s, so the edge of the high ground may hide it." % ("higher" if up > 0 else "lower")
	return text


## How far one sees in 16 directions.
func view(from: Vector2, reach: float) -> Array:
	var out := ["From %s, how far one sees on the plan, at most %d m:" % [spot(from), roundi(reach)]]
	var rows := []
	for i in 16:
		var a := TAU * i / 16.0
		var found := line(from, from + Vector2(sin(a), -cos(a)) * reach)
		rows.append("%s %d%s" % [SHORT[i], roundi(found.far), " (%s)" % found.why if not found.clear else "+"])
	out.append("; ".join(rows))
	return out


# --- Small things

static func _from_box(p: Vector2, box: Rect2) -> float:
	return p.distance_to(p.clamp(box.position, box.end))


# Metres until the way from `a` to `b` meets the box, INF if it doesn't.
static func _enters(a: Vector2, b: Vector2, box: Rect2) -> float:
	if not box.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.01)):
		return INF
	var best := INF
	var c := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		var hit = Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4])
		if hit != null:
			best = minf(best, a.distance_to(hit))
	return best


static func _pair(p: Vector2) -> String:
	return "[%d, %d]" % [roundi(p.x), roundi(p.y)]


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
