extends RefCounted
## The houses that a map has by itself, as things that can be chosen, moved, copied and taken away like the maker's own.
## They come from the survey and aren't in the scenario, so they have ids of their own here: "houses.h_120_m300", from where they
## stand. The first change of one writes what is needed: that the old one is gone (`map.changes`), and a building of the maker's
## own in its place (`map.buildings`). desk.gd asks here and does the changes.

const ROW := "houses"
const FRONT := Vector2(3.4, 13.6)   # a house in a yard: this much less than the front of the yard, and at most this wide
const DEEP := Vector2(9.0, 11.2)    # and this deep, from so far behind the street on
const BACK := 3.0

var desk: RefCounted:               # desk.gd, which holds us
	get: return _desk.get_ref() if _desk != null else null
	set(value): _desk = weakref(value)

var _desk: WeakRef
var _of                             # the survey the houses are from
var _all := {}                      # name -> house, as in the survey
var _touched := {}                  # name -> id of the change that is about it
var _known := false


func is_one(id: String) -> bool:
	return id.begins_with(ROW + ".")


## Call this whenever the scenario has changed.
func forget() -> void:
	_known = false


func entry(id: String) -> Variant:
	_look()
	var n := id.trim_prefix(ROW + ".")
	return _all.get(n) if not _touched.has(n) else null


## Those that nobody has changed yet.
func ids() -> Array:
	_look()
	return _all.keys().filter(func(n: String) -> bool: return not _touched.has(n)).map(func(n: String) -> String: return ROW + "." + n)


## The house at `p`, or "".
func at(p: Vector2, room := 0.0) -> String:
	_look()
	for n in _all:
		if not _touched.has(n) and desk.map_data.footprint(_all[n]).grow(room).has_point(p):
			return ROW + "." + n
	return ""


func inside(area: Rect2) -> Array:
	return ids().filter(func(id: String) -> bool: return area.encloses(desk.map_data.footprint(entry(id))))


## Names of the houses that are gone or in ruins: name -> id of the change.
func hidden() -> Dictionary:
	_look()
	return _touched


## The change that is about the house at `p`, or "".
func change_at(p: Vector2) -> String:
	_look()
	for n in _touched:
		if desk.map_data.footprint(_all[n]).has_point(p):
			return _touched[n]
	return ""


## What has to be known of a house to find it again, in the words of `map.changes`.
static func was(house: Dictionary) -> Dictionary:
	var out := {}
	for key in ["kind", "size", "sections", "facing", "floors"]:
		if house.has(key):
			out[key] = house[key]
	return out


## The same house as one of the maker's own. The survey knows only the yards of a village, so a house in one is a guess: as wide
## and deep as they usually are, a little behind the street.
func as_own(house: Dictionary) -> Dictionary:
	var kind := str(house.get("kind", "house"))
	if not kind in desk.map_data.kinds("buildings"):
		kind = "house"
	var made: Dictionary = desk.map_data.fresh("buildings", kind, Vector2.ZERO)
	var fields: Dictionary = desk.map_data.fields_of("buildings", made)
	var size: Vector2 = desk.map_data.size_of(house)
	var middle: Vector2 = desk.map_data.point(house.at)
	made["facing"] = posmod(roundi(desk.map_data.facing_of(house) / 90.0) * 90, 360)
	made["floors"] = clampi(int(house.get("floors", 1)), int(fields.floors.least), int(fields.floors.most))
	if fields.has("sections"):
		var long := size.x
		if size.y > size.x:
			made["facing"] = posmod(made.facing + 90, 360)
			long = size.y
		made["sections"] = clampi(roundi(long / desk.map_data.about("buildings", made).section[0]), int(fields.sections.least), int(fields.sections.most))
	else:
		if house.get("yard") == true:
			var deep := size.y
			size = Vector2(minf(size.x - FRONT.x, FRONT.y), clampf(size.y - BACK - 3.0, 0.0, DEEP.y))
			size = size.clamp(Vector2(fields.size.least[0], fields.size.least[1]), Vector2(fields.size.most[0], fields.size.most[1]))
			middle += desk.map_data.direction(made.facing) * maxf(0.0, (deep - size.y) * 0.5 - BACK)
		size = size.clamp(Vector2(fields.size.least[0], fields.size.least[1]), Vector2(fields.size.most[0], fields.size.most[1]))
		made["size"] = [snappedf(size.x, 0.5), snappedf(size.y, 0.5)]
	made["at"] = desk.map_data.to_data(middle)
	return made


func _look() -> void:
	if not is_same(_of, desk.survey):
		_of = desk.survey
		_all = {}
		_known = false
		for house in desk.survey.get("houses", []):
			if house is Dictionary and desk.map_data.footprint(house).has_area():
				_all[_name(house)] = house
	if _known or desk.edits == null:
		return
	_known = true
	_touched = {}
	for id in desk.edits.ids("changes"):
		var change: Variant = desk.edits.entry(id)
		if not change is Dictionary or not desk.map_data.is_point(change.get("at")):
			continue
		var n := _name(change)
		if not _all.has(n):
			n = _nearest(desk.map_data.point(change.at))
		if n != "":
			_touched[n] = id


static func _name(house: Dictionary) -> String:
	return ("h_%d_%d" % [roundi(house.at[0]), roundi(house.at[1])]).replace("-", "m")


# A change made in the 3D view knows the house itself, which stands somewhere in the yard.
func _nearest(p: Vector2) -> String:
	for n in _all:
		if desk.map_data.footprint(_all[n]).has_point(p):
			return n
	return ""
