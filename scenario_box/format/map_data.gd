extends RefCounted
## What the things on a map are: where they lie, how much ground they take, which way they face.
## Knows no window and no game, and changes nothing. docs/map.md says what the data means.
##
## Works on files that were never checked, too: what has a wrong shape counts as not there.

# From the bottom to the top, as they are drawn.
const LAYERS := ["country.plateaus", "country.hills", "country.fields", "country.lakes", "country.rivers", "country.fords", "country.woods", "country.roads", "country.towns", "country.starts",
	"changes", "craters", "props", "buildings", "works"]
const COUNTRY := ["plateaus", "hills", "fields", "lakes", "rivers", "fords", "woods", "roads", "towns", "starts"]
## No map code makes these, so there is nothing to take over.
const ONLY_DRAWN := ["country.hills", "country.fields", "country.lakes", "country.fords"]
## These are drawn with a brush: a line, or one point, as wide as it says all around.
const BRUSHED := ["country.hills", "country.lakes"]
## Everything else in a scenario that has entries with names. Only places, and groups with a spot of their own, lie on the map.
const SCENARIO_LAYERS := ["places", "groups", "people", "events", "goals", "talks", "values", "own_steps", "sides", "seats", "endings", "unit_types", "posts", "music", "sounds", "achievements"]
const LINES := ["points", "outline", "path"]
const MINE_ROW := 3.6
const FAR := 100000.0

var units := {}             # the part "units" of it, for whoever shows who stands where
var w := {}                 # the part "map" of words.json
var hills_left_out := 0     # by the last `relief_of`, because there was too much to work out
var relief: GDScript        # format/relief.gd, for whoever wants to know how high the land is. May be null
var fords: GDScript         # format/fords.gd, for whoever wants to know where a river can be crossed. May be null
var limits := {}            # how much there may be of everything

var _about := {}


func setup(words: Dictionary) -> void:
	w = words.get("map", {})
	units = words.get("units", {})
	limits = words.get("limits", {})
	_about = {}


func layers() -> Array:
	return LAYERS.duplicate()


# --- Ids

func id_of(layer: String, name: String) -> String:
	return layer + "." + name


## ["works", "trench_1"], or [] if this isn't the id of a thing.
func split(id) -> Array:
	if id is String:
		for layer in LAYERS + SCENARIO_LAYERS:
			if id.begins_with(layer + ".") and id.length() > layer.length() + 1:
				return [layer, id.substr(layer.length() + 1)]
	return []


## Where a layer lies in a scenario: ["map", "country", "roads"].
func path_of(layer: String) -> Array:
	return [layer] if layer in SCENARIO_LAYERS else ["map"] + Array(layer.split("."))


## The entries of a layer. {} if it isn't there, or isn't what it should be.
func layer_in(scenario: Dictionary, layer: String) -> Dictionary:
	var here = scenario
	for step in path_of(layer):
		here = here.get(step) if here is Dictionary else null
	return here if here is Dictionary else {}


func entry_in(scenario: Dictionary, id: String):
	var parts := split(id)
	var e = layer_in(scenario, parts[0]).get(parts[1]) if not parts.is_empty() else null
	return e if e is Dictionary else null


## Whether the maker has drawn this layer. If not, it comes from the map code.
func is_drawn(map: Dictionary, layer: String) -> bool:
	return map.get("country") is Dictionary and map.country.get(layer.trim_prefix("country.")) is Dictionary


## The land as it will be: each layer from the scenario, or else from the survey.
func land(map: Dictionary, survey := {}) -> Dictionary:
	var out := {}
	for n in COUNTRY:
		var from = map if is_drawn(map, n) else survey
		var country = from.get("country")
		out[n] = country[n] if country is Dictionary and country.get(n) is Dictionary else {}
	return out


## How high the land is, as a relief.gd that has worked it out. null if there are no hills, or nobody gave us that script.
func relief_of(map: Dictionary, survey := {}):
	hills_left_out = 0
	if relief == null or not is_drawn(map, "hills") or map.country.hills.is_empty():
		return null
	var out = relief.new()
	var half := half_of(map, survey)
	var made: bool = out.make(land(map, survey), survey, half if half > 0.0 else w.get("halves", {}).get("3", 1118.0), map)
	hills_left_out = out.left_out
	return out if made else null


## The rivers as they will flow, for `fords`: [{"points", "half"}].
func waters(map: Dictionary, survey := {}) -> Array:
	var out := []
	var rivers: Dictionary = land(map, survey).rivers
	for n in rivers:
		var line := points_of("country.rivers", rivers[n]) if rivers[n] is Dictionary else PackedVector2Array()
		if line.size() > 1:
			line = fords.soft(line) if fords != null else line
			var half := widths_of(rivers[n], line)
			for i in half.size():
				half[i] = clampf(half[i] * 0.5, 6.0, 13.0)
			out.append({"points": line, "half": half})
	return out


## The fords that lie on a river, as fords.gd finds them. `lonely` gets the names of the others.
func fords_of(map: Dictionary, survey := {}, lonely := []) -> Array:
	if fords == null or not is_drawn(map, "fords") or map.country.fords.is_empty():
		return []
	return fords.find(map.country.fords, waters(map, survey), lonely)


# --- Shapes

## "line", "spot", "box", "area" or "circle".
func shape_of(layer: String, entry: Dictionary) -> String:
	if layer == "places":
		return "line" if entry.has("path") else "circle"
	return about(layer, entry).get("shape", "line" if entry.has("points") else "spot")


## What the word list says about this layer, with what it says about the entry's kind on top.
func about(layer: String, entry := {}) -> Dictionary:
	if layer == "houses":
		layer = "buildings"         # the editor's name for those that the map has by itself
	var kind = entry.get("kind")
	var key := "%s/%s" % [layer, kind if kind is String else ""]
	if not _about.has(key):
		var whole: Dictionary = w.get("layers", {}).get(layer, {})
		var out := whole.duplicate()
		out.erase("kinds")
		var one = whole.get("kinds", {}).get(kind) if kind is String else null
		if one == null and kind is String:
			return out          # not kept, because a stranger can think up any number of kinds
		if one != null:
			out.merge(one, true)
		_about[key] = out
	return _about[key]


## The kinds a layer has, in order. [] if it has only one.
func kinds(layer: String) -> Array:
	return w.get("layers", {}).get(layer, {}).get("kinds", {}).keys()


## What can be set on this entry besides its place: {"rows": {"type", "text", "least", "most", "step", "usual", "needed"}}.
func fields_of(layer: String, entry: Dictionary) -> Dictionary:
	var out := {}
	var own: Dictionary = about(layer, entry).get("fields", {})
	for f in own:
		out[f] = w.fields.get(f, {}).duplicate()
		out[f].merge(own[f], true)
		out[f]["needed"] = f in about(layer, entry).get("needs", [])
	return out


## Its points, its corners, or its middle. Empty if it has no place of its own.
func points_of(layer: String, entry: Dictionary) -> PackedVector2Array:
	match shape_of(layer, entry):
		"line":
			return _points(entry.get("path" if layer == "places" else "points"))
		"area":
			return _points(entry.get("outline"))
		"box":
			var r := footprint(entry)
			if r.has_area():
				return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	return PackedVector2Array([point(entry.at)]) if is_point(entry.get("at")) else PackedVector2Array()


## How wide a river is at the points of a line along it: it may get wider or narrower towards its end (`mouth`).
func widths_of(river: Dictionary, line: PackedVector2Array) -> PackedFloat32Array:
	var first := clampf(_number(river.get("width"), 20.0), 0.0, 100.0)
	var last := clampf(_number(river.get("mouth"), first), 0.0, 100.0)
	var out := PackedFloat32Array()
	var long := maxf(length_of(line), 0.001)
	var gone := 0.0
	for i in line.size():
		gone += line[i].distance_to(line[i - 1]) if i > 0 else 0.0
		out.append(lerpf(first, last, gone / long))
	return out


## How wide it is: a line across, the others from side to side. A river: where it is widest.
func width_of(layer: String, entry: Dictionary) -> float:
	if layer == "places":
		return 0.0 if entry.has("path") else clampf(_number(entry.get("radius"), 30.0), 0.0, 10000.0) * 2.0
	var what := about(layer, entry)
	var fields: Dictionary = what.get("fields", {})
	if fields.has("rows"):
		return clampf(_number(entry.get("rows"), w.fields.rows.usual), 1.0, 5.0) * MINE_ROW
	if fields.has("radius") or layer == "country.towns":
		return clampf(_number(entry.get("radius"), fields.get("radius", {}).get("usual", 64.0)), 0.0, 10000.0) * 2.0
	var wide := _number(entry.get("width"), fields.get("width", {}).get("usual", what.get("wide", 0.0)))
	return clampf(maxf(wide, _number(entry.get("mouth"), 0.0)) if fields.has("mouth") else wide, 0.0, 10000.0)


## The outlines of what a brush drew, `more` metres outside its edge or, with `share`, part of the way from its middle to there.
func rim(layer: String, entry: Dictionary, more := 0.0, share := 1.0) -> Array:
	var points := points_of(layer, entry)
	var reach := width_of(layer, entry) * 0.5 * share + more
	if points.is_empty() or reach < 0.5:
		return []
	if points.size() == 1 or length_of(points) < 0.5:
		var ring := PackedVector2Array()
		for i in 48:
			ring.append(points[0] + Vector2.from_angle(TAU * i / 48.0) * reach)
		return [ring]
	return Array(Geometry2D.offset_polyline(points, reach, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)).filter(func(edge: PackedVector2Array) -> bool:
		return edge.size() > 2)


# What belongs to each kind of yard: metres to the sides, in front and behind, how wide the way in is, and what is around it.
const YARDS := {
	"garden": {"room": [4.0, 5.0, 9.0], "gate": 3.0, "around": "fence", "tall": 1.2, "trees": 2, "bushes": 4},
	"hedged": {"room": [4.0, 5.0, 9.0], "gate": 3.0, "around": "hedge", "trees": 2, "bushes": 2},
	"farmyard": {"room": [5.0, 14.0, 4.0], "gate": 6.0, "around": "stone_wall", "tall": 1.1, "trees": 1, "bales": 3, "crates": 1},
	"walled": {"room": [4.0, 6.0, 6.0], "gate": 4.0, "around": "stone_wall", "tall": 2.2, "trees": 1, "crates": 1},
}


## What stands in the yard of a building, as entries of `props`. The same everywhere, because it depends on nothing but the entry.
func yard_of(building: Dictionary) -> Array:
	var how: Dictionary = YARDS.get(building.get("yard"), {}) if building.get("yard") is String else {}
	var size := size_of(building)
	if how.is_empty() or not about("buildings", building).get("fields", {}).has("yard") or not is_point(building.get("at")) or size == Vector2.ZERO:
		return []
	var facing := roundf(facing_of(building) / 90.0) * 90.0
	var front := direction(facing)
	var side := direction(facing + 90.0)
	var spot := func(x: float, y: float) -> Array:            # metres to the right of the house's middle, and to the front
		var p := point(building.at) + side * x + front * y
		return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
	var wide: float = size.x * 0.5 + how.room[0]
	var near: float = size.y * 0.5 + how.room[1]
	var far: float = -size.y * 0.5 - how.room[2]
	var gate: float = how.gate * 0.5
	var dice := RandomNumberGenerator.new()
	dice.seed = int(clampf(_number(building.get("seed"), 1.0), 1.0, 2147483647.0))
	var out := [{"kind": how.around, "points": [spot.call(gate, near), spot.call(wide, near), spot.call(wide, far), spot.call(-wide, far), spot.call(-wide, near), spot.call(-gate, near)]}]
	if how.has("tall"):
		out[0]["tall"] = how.tall
	else:
		out[0]["seed"] = dice.randi_range(1, 999999)
	var add := func(kind: String, x: float, y: float, more := {}) -> void:
		out.append({"kind": kind, "at": spot.call(x, y), "seed": dice.randi_range(1, 999999)}.merged(more))
	var hand := 1.0 if dice.randf() < 0.5 else -1.0           # which side has what
	for i in how.trees:
		add.call("tree", hand * (1 - 2 * i) * (wide - 2.2 - dice.randf_range(0.0, 1.5)), far + 2.2 + dice.randf_range(0.0, 0.8), {"tall": snappedf(dice.randf_range(4.0, 6.5), 0.1)})
	for i in how.get("bushes", 0):
		add.call("bush", (1 - 2 * (i % 2)) * (gate + 0.8 + (i / 2) * 2.0 + dice.randf_range(0.0, 0.4)), near - 1.5)
	for i in how.get("bales", 0):
		add.call("bale", -hand * (wide - 2.0 - 1.9 * (i % 2)), near - 2.2 - 1.9 * (i / 2))
	for i in how.get("crates", 0):
		add.call("crates", hand * (wide - 2.0), near - 2.0)
	return out


func middle_of(layer: String, entry: Dictionary) -> Vector2:
	if is_point(entry.get("at")):
		return point(entry.at)
	var points := points_of(layer, entry)
	if points.is_empty():
		return Vector2.ZERO
	if shape_of(layer, entry) == "line":
		var half := length_of(points) * 0.5
		for i in range(1, points.size()):
			var piece := points[i - 1].distance_to(points[i])
			if half <= piece and piece > 0.0:
				return points[i - 1].lerp(points[i], half / piece)
			half -= piece
		return points[0]
	return _around(points).get_center()


## The ground it takes, with its width. No area if it has no place of its own.
func bounds_of(layer: String, entry: Dictionary) -> Rect2:
	var points := points_of(layer, entry)
	return _around(points).grow(width_of(layer, entry) * 0.5) if not points.is_empty() else Rect2()


## The rectangle a building takes. No area if its size or place is missing.
func footprint(building: Dictionary) -> Rect2:
	var size := size_of(building)
	if not is_point(building.get("at")) or size == Vector2.ZERO:
		return Rect2()
	if posmod(roundi(facing_of(building) / 90.0), 2) == 1:
		size = Vector2(size.y, size.x)
	return Rect2(point(building.at) - size * 0.5, size)


## [along the front, depth] as Vector2. A block has whole sections instead of a size.
func size_of(building: Dictionary) -> Vector2:
	var kind := about("buildings", building)
	if kind.has("section") and (building.has("sections") or not is_point(building.get("size"))):      # a survey only knows the size
		return Vector2(kind.section[0] * clampf(_number(building.get("sections"), 1.0), 1.0, 50.0), kind.section[1])
	return point(building.size).abs() if is_point(building.get("size")) else Vector2.ZERO


## Degrees, clockwise from north. A line without `facing` looks to the left of the way from its first point to its last.
func facing_of(entry: Dictionary) -> float:
	if _is_number(entry.get("facing")):
		return fposmod(entry.facing, 360.0)
	var points := _points(entry.get("points"))
	if points.size() > 1:
		for i in range(points.size() - 1, 0, -1):
			if points[i].distance_to(points[0]) > 0.01:
				return fposmod(roundf(degrees(points[i] - points[0]) - 90.0), 360.0)
	return 0.0


static func degrees(way: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(way.x, -way.y)), 360.0)


static func direction(facing: float) -> Vector2:
	return Vector2(sin(deg_to_rad(facing)), -cos(deg_to_rad(facing)))


## Is `p` on it, or closer than `room` metres?
func is_hit(layer: String, entry: Dictionary, p: Vector2, room := 0.0) -> bool:
	return distance_to(layer, entry, p) <= room


## Metres from `p` to the thing. 0 on it, INF if it has no place.
func distance_to(layer: String, entry: Dictionary, p: Vector2) -> float:
	var points := points_of(layer, entry)
	if points.is_empty():
		return INF
	var closed := points.size() > 2 and shape_of(layer, entry) in ["box", "area"]
	if closed and Geometry2D.is_point_in_polygon(p, points):
		return 0.0
	return maxf(0.0, distance_to_line(points, p, closed) - width_of(layer, entry) * 0.5)


static func distance_to_line(points: PackedVector2Array, p: Vector2, closed := false) -> float:
	var best := points[0].distance_to(p) if not points.is_empty() else INF
	for i in range(0 if closed else 1, points.size()):
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, points[i - 1], points[i]).distance_to(p))
	return best


static func length_of(points: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(1, points.size()):
		sum += points[i - 1].distance_to(points[i])
	return sum


## Half the width of the map in metres, or 0 if it can't be told.
func half_of(map: Dictionary, survey := {}) -> float:
	var code = map.get("code")
	if across_of(map) > 0:
		return half_across(across_of(map))
	var known: bool = _is_number(survey.get("half")) and survey.half > 0 and across_of(survey) == 0
	# Another map may be in place already, while the survey of the one before is still the newest.
	var by_code := _half_by_code(code)
	if known and (by_code <= 0.0 or absf(by_code - survey.half) < 5.0 or not survey.get("code") is String or survey.code == code):
		return survey.half
	return by_code


## The size that the maker chose for this map, in metres from edge to edge. 0 if it is the one of its code.
func across_of(map: Dictionary) -> int:
	var size: Dictionary = w.get("across", {})
	var across = map.get("across")
	return int(across) if _is_number(across) and across >= size.get("least", INF) and across <= size.get("most", 0) else 0


## The row "Size" for a new map, with sizes that no code of the game has: their values are metres. The maker can also type one.
func with_own_sizes(row: Dictionary) -> Dictionary:
	for across in w.get("across", {}).get("usual", []):
		row.choices.append({"value": int(across), "text": "%d km" % roundi(across / 1000.0)})
	row["least"] = int(w.across.least)
	row["most"] = int(w.across.most)
	return row


## The size nearest to what was asked for.
func size_in_range(across: int) -> int:
	return clampi(across, int(w.across.least), int(w.across.most))


## What somebody typed for a size: "3000", "3000 m", "3.2 km" or only "3,2". In metres, 0 if it isn't a number.
static func metres_from(text: String) -> int:
	var plain := text.to_lower().replace(" ", "").replace(",", ".").trim_suffix("m")
	var kilo := plain.ends_with("k")
	plain = plain.trim_suffix("k")
	if not plain.is_valid_float() or absf(plain.to_float()) > 100000.0:
		return 0
	var number := plain.to_float()
	return roundi(number * 1000.0) if kilo or number < 20.0 else roundi(number)


## Is there nothing left that would come from the map's code?
func is_all_drawn(map: Dictionary) -> bool:
	return map.get("country") is Dictionary and COUNTRY.all(func(n: String) -> bool: return "country." + n in ONLY_DRAWN or map.country.get(n) is Dictionary)


## Half of such a map. Land comes in steps, so a map can end up
## to 7 m narrower than its number says.
static func half_across(across: int) -> float:
	return 280.0 + floorf((across * 0.5 - 280.0) / 3.6 + 0.001) * 3.6


## Is it the map that this survey shows? Its drawn land may be another by now.
func is_map_of(survey: Dictionary, map: Dictionary) -> bool:
	return str(survey.get("code", "")) == str(map.get("code", "")) and across_of(survey) == across_of(map)


func _half_by_code(code: Variant) -> float:
	# Season, size, then the rest. A map that is all city is measured in another way.
	if code is String and code.length() > 3 and code[0] in "WAD" and code[2] == "-":
		return float(w.get("halves", {}).get(code[1], 0.0))
	return 0.0


## Everything on the map in words: [{"id", "text"}]. For lists, and for those who can't look at the map.
func told(scenario: Dictionary) -> Array:
	var out := []
	for layer in layers() + ["places"]:
		var all := layer_in(scenario, layer)
		for n in all:
			if not all[n] is Dictionary:
				continue
			var e: Dictionary = all[n]
			var points := points_of(layer, e)
			var text := "%s: %s" % [id_of(layer, str(n)), about(layer, e).get("one", "Place")]
			if e.get("side") is String:
				text += " of " + e.side.left(48)
			if points.is_empty():
				text += ", without a position"
			else:
				match shape_of(layer, e):
					"line":
						text += ", %d m from %s to %s" % [roundi(length_of(points)), _spot(points[0]), _spot(points[-1])]
					"area":
						var r := bounds_of(layer, e)
						text += ", %d x %d m around %s" % [roundi(r.size.x), roundi(r.size.y), _spot(r.get_center())]
					"box":
						var r := footprint(e)
						text += ", %d x %d m at %s" % [roundi(r.size.x), roundi(r.size.y), _spot(r.get_center())]
					"circle":
						text += " at %s, radius %d m" % [_spot(middle_of(layer, e)), roundi(width_of(layer, e) * 0.5)]
					_:
						text += " at %s" % _spot(middle_of(layer, e))
			if layer in ["works", "buildings"]:
				text += ", faces %d" % roundi(facing_of(e))
			out.append({"id": id_of(layer, str(n)), "text": text})
	return out


static func _spot(p: Vector2) -> String:
	return "[%d, %d]" % [roundi(p.x), roundi(p.y)]


# --- New things, and where they click into place

## A new entry with everything usual filled in, at `p`. For lines and areas, `p` is the first point.
func fresh(layer: String, kind: String, p: Vector2) -> Dictionary:
	if layer == "places":
		return {"path": [to_data(p)]} if kind == "path" else {"at": to_data(p), "radius": 30}
	if kind == "" and not kinds(layer).is_empty():
		kind = kinds(layer)[0]
	var e := {"kind": kind} if kind != "" else {}
	match shape_of(layer, e):
		"line":
			e["points"] = [to_data(p)]
		"area":
			e["outline"] = [to_data(p)]
		_:
			e["at"] = to_data(p)
	var fields := fields_of(layer, e)
	for f in fields:
		# A line looks to its left unless it says otherwise, and "as drawn" needn't be said.
		if f == "facing" and e.has("points") or not (fields[f].needed or f in ["facing", "floors", "seed", "density", "ramps"]):
			continue
		match fields[f].type:
			"dice":
				e[f] = randi_range(1, 999999)
			"ramps":
				e[f] = []
			"size":
				e[f] = [_neat(fields[f].usual[0]), _neat(fields[f].usual[1])]
			"side":
				pass            # the caller knows whose it is
			_:
				e[f] = _neat(fields[f].usual) if _is_number(fields[f].get("usual")) else fields[f].get("usual")
	return e


## Where `p` clicks into place: {"at", "to", "facing"}. `to` says what caught it, "" if nothing did.
## `how`: "room" (metres, 8), "to" (["point", "trench", "road", "edge", "grid"], in this order of worth), "grid" (metres, 5), "without" (ids).
## For a trench, a road or an edge, `facing` is the direction it runs in there.
func snap(p: Vector2, scenario: Dictionary, survey := {}, how := {}) -> Dictionary:
	var room := float(how.get("room", 8.0))
	var without: Array = how.get("without", [])
	var map: Dictionary = scenario.get("map") if scenario.get("map") is Dictionary else {}
	var country := land(map, survey)
	for what in how.get("to", ["point", "trench", "road", "grid"]):
		var best := room
		var found := {}
		var lines := []             # [points, closed]
		match what:
			"point", "trench":
				for id in _ids_with_lines(scenario, country, what == "trench"):
					if not id[0] in without:
						lines.append([id[1], false])
			"road":
				for n in country.roads:
					if country.roads[n] is Dictionary and not "country.roads." + n in without:
						lines.append([_points(country.roads[n].get("points")), false])
				for s in survey.get("streets", []):
					lines.append([_points(s.get("points")), false])
			"edge":
				for n in country.plateaus:
					if country.plateaus[n] is Dictionary and not "country.plateaus." + n in without:
						lines.append([_points(country.plateaus[n].get("outline")), true])
			"grid":
				var grid := maxf(float(how.get("grid", 5.0)), 0.1)
				return {"at": (p / grid).round() * grid, "to": "grid", "facing": 0.0}
		for line in lines:
			var points: PackedVector2Array = line[0]
			if what == "point":
				for q in points:
					if q.distance_to(p) < best:
						best = q.distance_to(p)
						found = {"at": q, "to": what, "facing": 0.0}
				continue
			for i in range(0 if line[1] else 1, points.size()):
				var q := Geometry2D.get_closest_point_to_segment(p, points[i - 1], points[i])
				if q.distance_to(p) < best and points[i - 1] != points[i]:
					best = q.distance_to(p)
					found = {"at": q, "to": what, "facing": degrees(points[i] - points[i - 1])}
		if not found.is_empty():
			return found
	return {"at": p, "to": "", "facing": 0.0}


func _ids_with_lines(scenario: Dictionary, country: Dictionary, only_trenches: bool) -> Array:
	var out := []
	var works := layer_in(scenario, "works")
	for n in works:
		if works[n] is Dictionary and shape_of("works", works[n]) == "line" and (not only_trenches or works[n].get("kind") is String and works[n].kind == "trench"):
			out.append(["works." + str(n), points_of("works", works[n])])
	if not only_trenches:
		for layer in ["roads", "rivers"]:
			for n in country[layer]:
				if country[layer][n] is Dictionary:
					out.append(["country.%s.%s" % [layer, n], _points(country[layer][n].get("points"))])
	return out


# --- Is it still the same map?

## A short text that is the same for the same land. Only from a survey of the code alone, without anything drawn.
func fingerprint(survey: Dictionary) -> String:
	var lines := PackedStringArray()
	var houses = survey.get("houses")
	if houses is Array:
		# What we know better by now about the same house doesn't make it another map.
		houses = houses.map(func(h): return _without(h, "yard") if h is Dictionary else h)
	_write_down("", {"half": survey.get("half"), "country": survey.get("country"), "houses": houses, "streets": survey.get("streets")}, lines)
	lines.sort()
	return "\n".join(lines).sha256_text().left(12)


## The same map in daylight or at dusk: one letter of its code says so, and no land depends on it. "" if this code has no such letter,
## or isn't one.
static func in_light(code: Variant, dusk: bool) -> String:
	var found := RegEx.create_from_string("^([WAD][123]-[0-9A-Z]+-[0-9A-Z]+-[FXR][WE]?)D?(C?-[0-9A-Z]{1,6})\\z").search(code) if code is String else null
	return found.get_string(1) + ("D" if dusk else "") + found.get_string(2) if found != null else ""


static func is_dusk(code: Variant) -> bool:
	return code is String and in_light(code, true) == code


static func _without(entry: Dictionary, key: String) -> Dictionary:
	var out := entry.duplicate()
	out.erase(key)
	return out


# Whole decimetres, and one line for each value, so that neither order nor the last digit counts.
func _write_down(at: String, value, lines: PackedStringArray) -> void:
	if value is Dictionary:
		for key in value:
			_write_down(at + "/" + str(key), value[key], lines)
	elif value is Array:
		for i in value.size():
			_write_down("%s/%d" % [at, i], value[i], lines)
	else:
		lines.append("%s=%s" % [at, str(roundi(value * 10.0)) if _is_number(value) else str(value)])


# --- Turning, mirroring, moving: a changed copy

## Mirrored left to right first, then turned clockwise, both around [0, 0], then moved.
func placed(layer: String, entry: Dictionary, by: Vector2, turned := 0.0, mirrored := false) -> Dictionary:
	var e := entry.duplicate(true)
	# Which side is left changes in a mirror, so a line has to say where it looks.
	if mirrored and layer == "works" and not e.has("facing") and about(layer, e).get("faces", false) and shape_of(layer, e) == "line":
		e["facing"] = facing_of(e)
	var along := deg_to_rad(turned)
	var put := func(p): return to_data((Vector2(-p[0], p[1]) if mirrored else Vector2(p[0], p[1])).rotated(along) + by, false) if is_point(p) else p
	if e.has("at"):
		e["at"] = put.call(e.at)
	for key in LINES:
		if e.get(key) is Array:
			e[key] = e[key].map(put)
	if e.get("ramps") is Array:
		for ramp in e.ramps:
			if ramp is Dictionary and ramp.has("at"):
				ramp["at"] = put.call(ramp.at)
	if _is_number(e.get("facing")):
		e["facing"] = fposmod((-e.facing if mirrored else e.facing) + turned, 360.0)
	return e


## Points to the decimetre and whole degrees: how things are written into the file.
func rounded(entry: Dictionary) -> Dictionary:
	var e := entry.duplicate(true)
	var put := func(p): return to_data(Vector2(p[0], p[1])) if is_point(p) else p
	if e.has("at"):
		e["at"] = put.call(e.at)
	for key in LINES:
		if e.get(key) is Array:
			e[key] = e[key].map(put)
	if e.get("ramps") is Array:
		for ramp in e.ramps:
			if ramp is Dictionary and ramp.has("at"):
				ramp["at"] = put.call(ramp.at)
	if _is_number(e.get("facing")):
		e["facing"] = posmod(roundi(e.facing), 360)
	return e


# --- Small things

static func to_data(p: Vector2, neat := true) -> Array:
	return [_neat(p.x), _neat(p.y)] if neat else [p.x, p.y]


static func _neat(n: float):
	var r := snappedf(n, 0.1)
	return int(r) if r == floorf(r) else r


static func point(p) -> Vector2:
	return Vector2(p[0], p[1])


static func is_point(p) -> bool:
	return p is Array and p.size() == 2 and _is_number(p[0]) and _is_number(p[1]) and maxf(absf(p[0]), absf(p[1])) <= FAR


static func _is_number(value) -> bool:
	return (value is int or value is float) and is_finite(value)


static func _number(value, otherwise: float) -> float:
	return float(value) if _is_number(value) else otherwise


static func _points(list) -> PackedVector2Array:
	var out := PackedVector2Array()
	if list is Array:
		for p in list:
			if is_point(p):
				out.append(Vector2(p[0], p[1]))
	return out


static func _around(points: PackedVector2Array) -> Rect2:
	var r := Rect2(points[0], Vector2.ZERO)
	for p in points:
		r = r.expand(p)
	return r
