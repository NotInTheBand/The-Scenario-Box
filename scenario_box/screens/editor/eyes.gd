extends RefCounted
## "Sight" on the flat map: what lies open to whoever is chosen, or to somebody who stands where the mouse is. It is
## worked out by edit/sight.gd and drawn over the map. It changes nothing.

const REACH := 400.0            # metres
const RING := 100.0
const MOST := 60                # so many look at once
const IN_A_LINE := 5            # and so many from one trench
const SEEN := Color("f2b632")

var desk: RefCounted
var symbols: RefCounted
var ground: RefCounted          # edit/ground.gd
var sight: RefCounted           # edit/sight.gd
var words := Callable()

var on := false
var side := ""                  # everybody of this side looks. "": whoever is chosen, or the mouse
var _stale := true
var _land_of := [null, null]    # which edits and survey `ground` is about
var _far := {}                  # point -> what sight.far says
var _gaps := {}                 # and what sight.gaps does


## The land has changed. It is looked at again when somebody asks.
func forget() -> void:
	_stale = true


## Whether somebody certain looks. Otherwise it is the mouse.
func has_eyes() -> bool:
	return side != "" or not desk.chosen.is_empty()


## Whatever stands on the map can look: groups and persons, guns, houses, and a trench from several spots.
func from_where(pointer: Variant) -> Array:
	var out := []
	for id in desk.chosen if side == "" else desk.ids("groups").filter(_is_of_side):
		var layer: String = desk.layer_of(id)
		if desk.is_land(layer) or layer in ["craters", "changes"]:
			continue
		var line: PackedVector2Array = desk.points_of(id)
		if desk.shape_of(id) == "line" and line.size() > 1:
			out.append_array(_along(line))
		elif not line.is_empty():
			out.append(desk.map_data.middle_of(layer, desk.drawn(id)))
	if not has_eyes() and pointer is Vector2:
		out.append(pointer)
	return out.slice(0, MOST)


func _is_of_side(id: String) -> bool:
	var one: Variant = desk.entry(id)
	return one is Dictionary and str(one.get("side", "")) == side


static func _along(line: PackedVector2Array) -> Array:
	var long := 0.0
	for i in range(1, line.size()):
		long += line[i - 1].distance_to(line[i])
	var parts := clampi(roundi(long / 60.0), 1, IN_A_LINE)
	var out := []
	for k in parts:
		var left := long * (k + 0.5) / parts
		for i in range(1, line.size()):
			var piece := line[i - 1].distance_to(line[i])
			if left <= piece:
				out.append(line[i - 1].lerp(line[i], left / maxf(piece, 0.01)))
				break
			left -= piece
	return out


## The yellow. The sheet is see-through as a whole, so what many see is no darker than what one sees.
func draw_fans(sheet: Control, view: Control, pointer: Variant) -> void:
	if not on or desk.edits == null:
		return
	_look_again()
	var known := {}
	var gaps := {}
	for p in from_where(pointer):
		known[p] = _far[p] if _far.has(p) else sight.far(p, REACH)
		gaps[p] = _gaps[p] if _far.has(p) else sight.gaps(p, known[p])
		_draw_fan(sheet, view, p, known[p], gaps[p])
	_far = known
	_gaps = gaps


func _look_again() -> void:
	if _stale or not is_same(_land_of[0], desk.edits) or not is_same(_land_of[1], desk.survey):
		_stale = false
		_land_of = [desk.edits, desk.survey]
		_far = {}
		_gaps = {}
		ground.setup(desk.map_data, desk.edits.scenario, desk.survey)
		sight.setup(ground)


const SIDES := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]      # as the rays go
const OPEN := 200.0             # so far in sight is open land to cross
const CLOSE := 80.0             # and so near is close enough to surprise somebody

## How a place lies, for whoever wants to fight over it: where attackers have to cross open land, and where they come close unseen.
func in_words(p: Vector2) -> String:
	if desk.edits == null or desk.survey.is_empty():
		return ""
	_look_again()
	var far: PackedFloat32Array = sight.far(p, REACH)
	var gaps: Array = sight.gaps(p, far)
	for i in mini(gaps.size(), far.size()):
		if not gaps[i].is_empty():
			far[i] = minf(far[i], gaps[i][0])          # land behind a hill is a way to come near, too
	var open := []
	var close := []
	var least := REACH
	var nearest := 0.0
	var part := far.size() / 8
	for k in 8:
		var some := []
		for i in part:
			some.append(far[posmod(k * part - part / 2 + i, far.size())])
		some.sort()
		var usual: float = some[part / 2]
		if usual >= OPEN:
			open.append(SIDES[k])
			least = minf(least, usual)
		elif usual <= CLOSE:
			close.append(SIDES[k])
			nearest = maxf(nearest, usual)
	var out := []
	if open.size() == 8:
		return words.call("sight.all_open", {"far": floori(least / 50.0) * 50})
	if close.size() == 8:
		return words.call("sight.all_close", {"near": ceili(nearest / 10.0) * 10})
	if not open.is_empty():
		out.append(_said("open", open, {"far": floori(least / 50.0) * 50}))
	if not close.is_empty():
		out.append(_said("close", close, {"near": ceili(nearest / 10.0) * 10}))
	return " ".join(out) if not out.is_empty() else words.call("sight.between")


## Many sides are told by the few that are missing.
func _said(key: String, sides: Array, with: Dictionary) -> String:
	if sides.size() > 4:
		key += "_but"
		sides = SIDES.filter(func(n: String) -> bool: return n not in sides)
	return words.call("sight." + key, with.merged({"where": _named(sides)}))


## Tells of a point whether somebody at one of these places sees it.
func seen_from(places: Array) -> Callable:
	if desk.survey.is_empty():
		return func(_p: Vector2) -> bool: return false
	_look_again()
	var all := []
	for at in places:
		var far: PackedFloat32Array = sight.far(at, REACH)
		all.append([at, far, sight.gaps(at, far)])
	return func(p: Vector2) -> bool:
		for one in all:
			var d: float = p.distance_to(one[0])
			var ray := posmod(roundi((p - one[0]).angle() / TAU * one[1].size()), one[1].size())
			if d < one[1][ray] and not _in_gap(one[2][ray] if ray < one[2].size() else PackedFloat32Array(), d):
				return true
		return false


static func _in_gap(some: PackedFloat32Array, d: float) -> bool:
	for i in range(0, some.size() - 1, 2):
		if d >= some[i] and d <= some[i + 1]:
			return true
	return false


func _named(sides: Array) -> String:
	var all: Array = sides.map(func(n: String) -> String: return words.call("sight.side." + n))
	return all[0] if all.size() == 1 else words.call("sight.and", {"some": ", ".join(all.slice(0, -1)), "last": all[-1]})


## Circles that say how far it is, around a single one who looks.
func draw_rings(sheet: Control, view: Control, pointer: Variant) -> void:
	var all := from_where(pointer) if on and desk.edits != null else []
	if all.size() == 1:
		_draw_rings(sheet, view, all[0])


func _draw_fan(sheet: Control, view: Control, from: Vector2, far: PackedFloat32Array, gaps: Array) -> void:
	var put: Transform2D = view.put()
	var points := PackedVector2Array([put * from])
	var order := PackedInt32Array()
	if not gaps.is_empty():
		return _draw_pieces(sheet, put, from, far, gaps)
	for ray in far.size():
		points.append(put * (from + sight.ahead(ray) * far[ray]))
		order.append_array([0, ray + 1, (ray + 1) % far.size() + 1])
	RenderingServer.canvas_item_add_triangle_array(sheet.get_canvas_item(), order, points, PackedColorArray([SEEN]))


# With hills in between: every direction in pieces.
func _draw_pieces(sheet: Control, put: Transform2D, from: Vector2, far: PackedFloat32Array, gaps: Array) -> void:
	var points := PackedVector2Array()
	var order := PackedInt32Array()
	for ray in far.size():
		var next := (ray + 1) % far.size()
		var a: Vector2 = sight.ahead(ray)
		var b: Vector2 = sight.ahead(next)
		var ends := PackedFloat32Array([0.0])
		ends.append_array(gaps[ray])
		ends.append(far[ray])
		for i in range(0, ends.size(), 2):
			if ends[i + 1] - ends[i] < 0.1:
				continue
			var last := far[next] if i + 2 == ends.size() and gaps[next].size() == gaps[ray].size() else ends[i + 1]
			var n := points.size()
			points.append_array([put * (from + a * ends[i]), put * (from + a * ends[i + 1]), put * (from + b * last), put * (from + b * ends[i])])
			order.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	RenderingServer.canvas_item_add_triangle_array(sheet.get_canvas_item(), order, points, PackedColorArray([SEEN]))


func _draw_rings(sheet: Control, view: Control, from: Vector2) -> void:
	var at: Vector2 = view.to_screen(from)
	for i in range(1, roundi(REACH / RING) + 1):
		var wide: float = RING * i * view.zoom
		if wide < 24.0:
			continue
		sheet.draw_arc(at, wide, 0.0, TAU, 96, Color(symbols.INK, 0.35), 1.0, true)
		if wide > 60.0 or i % 2 == 0:
			view.write(sheet, at + Vector2(0, -wide), "%d m" % roundi(RING * i), 11)


## How far it is from whoever is chosen to the mouse, and whether they see that spot. Comes after `draw`.
func draw_answer(sheet: Control, view: Control, to: Variant) -> void:
	if not on or _stale or desk.edits == null or not has_eyes() or not to is Vector2:
		return
	var all := from_where(null)
	if all.is_empty():
		return
	var best: Vector2 = all[0]
	var found: Dictionary = {}
	for p in all:
		var one: Dictionary = ground.line(p, to)
		if found.is_empty() or (one.clear and not found.clear) or (one.clear == found.clear and p.distance_to(to) < best.distance_to(to)):
			best = p
			found = one
	var a: Vector2 = view.to_screen(best)
	var b: Vector2 = view.to_screen(to)
	if a.distance_to(b) < 30.0 or not sheet.get_rect().has_point(b):
		return
	var colour: Color = symbols.INK if found.clear else symbols.RED
	sheet.draw_line(a, a.lerp(b, clampf(found.far / maxf(best.distance_to(to), 0.01), 0.0, 1.0)), Color(symbols.INK, 0.8), 1.4, true)
	if not found.clear:
		sheet.draw_dashed_line(a.lerp(b, found.far / best.distance_to(to)), b, Color(symbols.RED, 0.8), 1.4, 6.0)
	var key := "seen"
	if not found.clear:
		key = "hill" if found.why.begins_with("a hill") else "wood" if found.why.begins_with("country.woods") else "wall" if found.why.contains("props.") else "high" if found.why.contains("country.plateaus") else "house"
	view.write(sheet, b + Vector2(0, -22), words.call("sight." + key, {"far": roundi(best.distance_to(to))}), 13, colour)
