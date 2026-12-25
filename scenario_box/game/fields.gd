extends RefCounted
## Drawn fields and clearings, on the ground of the map that stands: what grows there, in rows along the longest side,
## and no tree or bush on it. Roads stay as they are.
## Everybody in a match does this alone from the same scenario, always in the same order.

const NEEDS := {
	"world/arena.gd": ["plan", "field", "growth", "skin", "half"],
	"world/town_plan.gd": ["farm"],
	"world/farm_plan.gd": ["map_bytes", "map_px", "half", "texture", "enc_edge", "dec_edge", "kind_of"],
	"world/road_field.gd": ["distance_at"],
	"world/terrain_props.gd": ["clear_within"],
	"world/ground_style.gd": ["cull_shrubs_within", "cull_shrubs_flush", "shrubs_culled"],
}
const PARTS := {"world/farm_plan.gd": ["Kind"]}
const KINDS := {"ploughed": "PLOUGH", "stubble": "STUBBLE", "fallow": "FALLOW", "green": "SHOOTS", "sunflowers": "SUNFLOWER"}          # and "clearing", which is none of them
const BYTES := 4                # for each spot of the ground: what grows, which way, its shade, how far from the edge
const TO_ROAD := 5.3          # metres from the middle of a road to the first row
const BESIDE := 1.5             # metres of grass between a drawn field and the next one
const PATIENCE := 1.2e8         # square metres times corners, a little more than the checks allow. After that no more fields
const ROWS := 40                # strips in which a field is cleared
const STRIP := 4.0              # metres that each is wide at least

var why := ""

var _farm                       # whose ground `_first` is
var _first := PackedByteArray() # as it was made


## Lays these fields and no others: {id: {"kind", "outline"}}. The ground has to stand. False if it has none to lay them on.
func paint(arena, fields: Dictionary) -> bool:
	why = ""
	var farm = arena.plan.farm if arena.plan != null else null
	if farm == null or farm.map_px < 1 or farm.map_bytes.size() != farm.map_px * farm.map_px * BYTES:
		if not fields.is_empty():
			why = "This map has no farmland, so fields can't be laid here."
		return fields.is_empty()
	if _farm != farm:
		_farm = farm
		_first = farm.map_bytes.duplicate()
	elif farm.map_bytes == _first and fields.is_empty():
		return true
	var data := _first.duplicate()
	var work := 0.0
	for id in fields:
		var line := outline_of(fields[id])
		if line.size() < 3:
			continue
		work += _around(line).grow(12.5).get_area() * line.size()
		if work > PATIENCE:
			why = "The fields and clearings are too large together, so some are left out."
			break
		_lay(arena, farm, data, str(id), fields[id])
	farm.map_bytes = data
	if farm.texture != null:
		farm.texture.update(Image.create_from_data(farm.map_px, farm.map_px, false, Image.FORMAT_RGBA8, data))
	return why == ""


func _lay(arena, farm, data: PackedByteArray, id: String, field: Dictionary) -> void:
	var line := outline_of(field)
	if line.size() < 3:
		return
	var box := _around(line).grow(BESIDE + 10.0)
	var one: float = farm.half * 2.0 / farm.map_px
	var kinds := _kinds(farm)
	var kind: int = kinds.get(KINDS.get(field.get("kind"), ""), 0)
	var turn := int(fposmod(_longest(line).angle(), PI) / PI * 255.0)
	var shade: int = id.hash() & 0xff
	for j in range(maxi(int((box.position.y + farm.half) / one), 0), mini(int((box.end.y + farm.half) / one) + 1, farm.map_px)):
		for i in range(maxi(int((box.position.x + farm.half) / one), 0), mini(int((box.end.x + farm.half) / one) + 1, farm.map_px)):
			var p := Vector2(i + 0.5, j + 0.5) * one - Vector2(farm.half, farm.half)
			if not box.has_point(p):
				continue
			var far := _to_edge(p, line)
			var k: int = (j * farm.map_px + i) * BYTES
			var inside := Geometry2D.is_point_in_polygon(p, line)
			if inside and kind != 0:
				if arena.field != null:
					far = minf(far, arena.field.distance_at(Vector3(p.x, 0.0, p.y)) - TO_ROAD)
				data[k] = kind
				data[k + 1] = turn
				data[k + 2] = shade
				data[k + 3] = farm.enc_edge(far)
				continue
			# A clearing, or what lies beside a field: the game's own ends here.
			if inside or far < 10.0:
				var own: int = farm.kind_of(data, k)
				if own == kinds.get("HEDGE") and inside:
					data[k] = 0
					data[k + 3] = farm.enc_edge(-far)
				elif own != kinds.get("HEDGE"):
					data[k + 3] = farm.enc_edge(minf(farm.dec_edge(data[k + 3]), -far if inside else far - BESIDE))


## Takes the trees and bushes off these fields, for good.
func clear(arena, fields: Dictionary) -> void:
	var any := false
	for id in fields:
		var line := outline_of(fields[id])
		if line.size() < 3:
			continue
		for r in strips(line):
			if arena.growth != null:
				arena.growth.clear_within(r)
		if arena.skin != null and arena.skin.shrubs_culled():
			any = true
			arena.skin.cull_shrubs_within(_around(line), func(p: Vector3) -> bool: return Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), line))
	if any:
		arena.skin.cull_shrubs_flush()


# The farm of a town is a script of its own that goes on from the usual one.
static func _kinds(farm) -> Dictionary:
	var script: Script = farm.get_script()
	while script != null:
		if script.get_script_constant_map().get("Kind") is Dictionary:
			return script.get_script_constant_map().Kind
		script = script.get_base_script()
	return {}


static func outline_of(field: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in field.get("outline", []):
		out.append(Vector2(p[0], p[1]))
	return out


## An area as rectangles, those above each other joined where they are as wide.
static func strips(line: PackedVector2Array) -> Array:
	var box := _around(line)
	var step := maxf(STRIP, box.size.y / ROWS)
	var out := []
	var y := box.position.y
	while y < box.end.y:
		var high := minf(step, box.end.y - y)
		var at := y + high * 0.5
		var cuts := PackedFloat32Array()
		for i in line.size():
			var a := line[i - 1]
			var b := line[i]
			if (a.y > at) != (b.y > at):
				cuts.append(lerpf(a.x, b.x, (at - a.y) / (b.y - a.y)))
		cuts.sort()
		for i in range(1, cuts.size(), 2):
			var r := Rect2(cuts[i - 1], y, cuts[i] - cuts[i - 1], high)
			var joined := false
			for k in range(maxi(out.size() - 8, 0), out.size()):
				if absf(out[k].end.y - y) < 0.01 and absf(out[k].position.x - r.position.x) < 0.5 and absf(out[k].size.x - r.size.x) < 0.5:
					out[k].size.y += high
					joined = true
					break
			if not joined and r.size.x > 0.0:
				out.append(r)
		y += step
	return out


static func _longest(line: PackedVector2Array) -> Vector2:
	var best := Vector2.RIGHT
	var long := 0.0
	for i in line.size():
		var way := line[i] - line[i - 1]
		if way.length() > long + 0.01:
			long = way.length()
			best = way
	return best


static func _to_edge(p: Vector2, line: PackedVector2Array) -> float:
	var out := INF
	for i in line.size():
		out = minf(out, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])))
	return sqrt(out)


static func _around(line: PackedVector2Array) -> Rect2:
	var out := Rect2(line[0], Vector2.ZERO)
	for p in line:
		out = out.expand(p)
	return out
