extends SceneTree
## Tests drawn fields (scenario_box/game/fields.gd) on made-up ground, and what the checks say about them:
##   godot --headless --no-header --path . --script dev/tests/fields.gd

const HOME := "res://scenario_box/"

class Farm:
	enum Kind { SUNFLOWER = 3, SHOOTS = 5, STUBBLE = 6, PLOUGH = 8, FALLOW = 9, HEDGE = 12 }
	var map_px := 80
	var half := 200.0
	var map_bytes := PackedByteArray()
	var texture = null
	func enc_edge(e: float) -> int:
		return clampi(roundi((e + 16.0) * 4.0), 0, 255)
	func dec_edge(b: int) -> float:
		return b * 0.25 - 16.0
	func kind_of(bytes: PackedByteArray, i: int) -> int:
		return bytes[i] if bytes[i + 3] >= 64 else 0
	func at(p: Vector2) -> int:
		return kind_of(map_bytes, (int((p.y + half) / 5.0) * map_px + int((p.x + half) / 5.0)) * 4)

class Plan:
	var farm

class Roads:
	func distance_at(p: Vector3) -> float:
		return minf(absf(p.x - 60.0), 40.0)          # one road, from north to south

class Growth:
	var cleared := []
	func clear_within(r: Rect2) -> void:
		cleared.append(r)

class Bushes:
	var bushes := [Vector3(0, 0, 0), Vector3(-150, 0, 0)]
	func shrubs_culled() -> bool: return true
	func cull_shrubs_within(area: Rect2, reject: Callable) -> void:
		bushes = bushes.filter(func(p: Vector3) -> bool: return not (area.has_point(Vector2(p.x, p.z)) and reject.call(p)))
	func cull_shrubs_flush() -> void: pass

class Ground:
	var plan := Plan.new()
	var field = Roads.new()
	var growth = Growth.new()
	var skin = Bushes.new()

const SQUARE := [[-50, -50], [100, -50], [100, 50], [-50, 50]]

var bad := 0
var maker: GDScript = load(HOME + "game/fields.gd")


func _init() -> void:
	quit(2)
	for name in ["_paint", "_clear", "_strips", "_checks"]:
		call(name)
	print("%d failed" % bad)
	quit(1 if bad > 0 else 0)


func _ok(what: String, good: bool) -> void:
	if not good:
		bad += 1
	print("%-5s %s" % ["ok" if good else "FAIL", what])


# Stubble everywhere, with a row of trees along z = 100.
func _ground() -> Ground:
	var g := Ground.new()
	g.plan.farm = Farm.new()
	for j in 80:
		for i in 80:
			g.plan.farm.map_bytes.append_array([Farm.Kind.HEDGE if j == 60 else Farm.Kind.STUBBLE, 7, 9, 120])
	return g


func _paint() -> void:
	var g := _ground()
	var farm: Farm = g.plan.farm
	var was := farm.map_bytes.duplicate()
	var fields = maker.new()
	_ok("a field can be laid", fields.paint(g, {"a": {"kind": "ploughed", "outline": SQUARE}}))
	_ok("it is there", farm.at(Vector2(0, 0)) == Farm.Kind.PLOUGH and farm.at(Vector2(90, 0)) == Farm.Kind.PLOUGH)
	_ok("the road through it stays a road", farm.at(Vector2(60, 0)) == 0)
	_ok("beside it the old one goes on", farm.at(Vector2(-80, 0)) == Farm.Kind.STUBBLE and farm.at(Vector2(0, 90)) == Farm.Kind.STUBBLE)
	_ok("another list takes its place", fields.paint(g, {"b": {"kind": "green", "outline": [[-50, 60], [50, 60], [50, 150], [-50, 150]]}}) and farm.at(Vector2(0, 0)) == Farm.Kind.STUBBLE)
	_ok("a field across a wood has no rough grass left under trees that are gone", farm.at(Vector2(0, 100)) == Farm.Kind.SHOOTS and farm.at(Vector2(0, 80)) == Farm.Kind.SHOOTS and farm.at(Vector2(-100, 100)) == Farm.Kind.HEDGE)
	_ok("without fields all is as it was", fields.paint(g, {}) and farm.map_bytes == was)
	var turned := {}
	for shape in [SQUARE, [[-20, -50], [20, -50], [20, 50], [-20, 50]]]:
		fields.paint(g, {"a": {"kind": "green", "outline": shape}})
		turned[farm.map_bytes[(40 * 80 + 40) * 4 + 1]] = true
	_ok("the rows follow the longest side", turned.size() == 2)
	g.plan.farm = null
	_ok("ground without farmland says so", not fields.paint(g, {"a": {"kind": "green", "outline": SQUARE}}) and fields.why != "" and fields.paint(g, {}))


func _clear() -> void:
	var g := _ground()
	var fields = maker.new()
	fields.clear(g, {"a": {"kind": "fallow", "outline": SQUARE}, "odd": {"kind": "fallow", "outline": [[0, 0]]}, "damaged": {"kind": "fallow", "outline": [[0, 0], "x", {}, [1]]}, "more": {"kind": "fallow", "outline": 5}})
	_ok("the bushes on it go, the others stay", g.skin.bushes == [Vector3(-150, 0, 0)])
	_ok("a rectangle is cleared in one piece", g.growth.cleared == [Rect2(-50, -50, 150, 100)])


func _strips() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(200, 40), Vector2(160, 240), Vector2(80, 120), Vector2(-40, 200)])
	var all: Array = maker.strips(line)
	var size := 0.0
	for r in all:
		size += r.get_area()
	var true_size := 0.0
	for i in line.size():
		true_size += line[i - 1].cross(line[i]) * 0.5
	_ok("strips cover an odd shape: %d of %d m²" % [size, true_size], absf(size - absf(true_size)) < absf(true_size) * 0.02)
	_ok("and aren't too many: %d" % all.size(), all.size() <= maker.ROWS * 2)


func _checks() -> void:
	var data = load(HOME + "format/map_data.gd").new()
	data.setup(load(HOME + "format/reader.gd").read_words(HOME + "format/words.json"))
	var check = load(HOME + "format/map_check.gd").new()
	check.setup(data)
	var survey := {"code": "W1-A", "half": 560.0, "country": {}}
	var tell := func(made: Dictionary) -> String:
		return " ".join(check.check({"map": {"code": "W1-A", "country": {"fields": made}}}, survey).map(func(f): return "%s %s" % [f.level, f.text]))
	_ok("a field is fine", tell.call({"a": {"kind": "green", "outline": SQUARE}}) == "")
	_ok("an unknown kind is a mistake", tell.call({"a": {"kind": "lava", "outline": SQUARE}}).contains("error"))
	_ok("two corners are too few", tell.call({"a": {"kind": "green", "outline": [[0, 0], [9, 9]]}}).contains("error"))
	var many := {}
	for i in 61:
		many["f%d" % i] = {"kind": "green", "outline": SQUARE}
	_ok("and 61 are too many", tell.call(many).contains("error"))
	var round := range(60).map(func(i): return [550.0 * cos(i * TAU / 60), 550.0 * sin(i * TAU / 60)])
	var large := {}
	for i in 60:
		large["f%d" % i] = {"kind": "green", "outline": round}
	_ok("fields that take too long to lay are a mistake", tell.call(large).contains("too large together"))
	var usable: Dictionary = load(HOME + "game/country.gd").usable({"fields": many.merged({"bad": {"kind": "green", "outline": "x"}})})
	_ok("only as many as a map may have are laid", usable.fields.size() == 60)
	_ok("drawn fields alone make a drawn map", load(HOME + "game/country.gd").is_drawn({"fields": {"a": {"kind": "green", "outline": SQUARE}}}))
