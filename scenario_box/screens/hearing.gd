extends CanvasLayer
## Hearing the battlefield as one's own character: the sounds of the world come from where they are to that person, and marks around the
## person show from which side. A mission asks for it with `hear_from`, the player can switch it off, and that turns off both.
##
## Only sounds with a `kind` at a place get a mark (`mark` in words.json under `sound_kinds`). The marks need no sound, so whoever
## plays without any, or can't hear it, sees them all the same. Six signs, told apart by their shape and never only by their colour.

const HEAD := 1.0                    # metres above the ground: the middle of the ring
const RING := 92.0                   # pixels from there to the marks
const MOST := 6                      # marks at once. The weakest wait
const TOGETHER := 0.45               # radians. The same sign closer than this is one mark
const AT_HAND := 2.5                 # metres. From this close there is no side
const EYES := 6.0                    # metres. With the camera this close one looks through the person's eyes
const LEAST := 0.8                   # seconds that a mark stays in full, however short the sound is
const FADES := 1.2                   # seconds in which it goes
const MOST_KNOWN := 60
const WIDE := 15.0                   # metres at which a sound comes fully from one side, for somebody on foot
const STANDS_STILL := 0.3            # seconds without a step of the battle, until the marks wait, too

var look: RefCounted
var kinds := {}                      # name -> its entry in words.json
var around: Node                     # tells which sounds still go on
var where: Callable                  # ("person", name) -> [x, y, z] or null, as for signs.gd
## The person of this player, "" if the mission is heard from the camera.
var who := ""
## The player wants it.
var on := true
## Another place than that of `who`, from a mod: () -> Vector3 or null.
var instead := Callable()

var _all := []                       # [{"n", "name", "where", "sign", "spot", "loud", "reach", "radius", "from", "holds", "goes_on"}]
var _time := 0.0                     # of the battle
var _since_step := 0.0
var _page: OurMarks


func _ready() -> void:
	layer = -1                       # behind all that the game shows, as signs.gd
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000          # after the camera has moved
	_page = OurMarks.new()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.look = look
	add_child(_page)


## Whose place counts for this player if the mission has `"hear_from": "own"`: the person of the player's role.
static func person_of(data: Dictionary, seat: String) -> String:
	if not data.get("hear_from") is String or data.hear_from != "own":
		return ""
	var seats: Variant = data.get("seats")
	var role: Variant = seats.get(seat) if seats is Dictionary else null
	if role is Dictionary and role.get("person") is String:
		return role.person
	# Without one in the role, the first person who comes with a group of this player.
	var groups: Variant = data.get("groups")
	for n in groups if groups is Dictionary else {}:
		var g: Variant = groups[n]
		if g is Dictionary and g.get("seat") is String and g.seat == seat and g.get("people") is Array and not g.people.is_empty() and g.people[0] is String:
			return g.people[0]
	return ""


## Whether the mission or a mod wants it and the player does, too.
func is_wanted() -> bool:
	return on and (who != "" or instead.is_valid())


## Where this player's character is. null while there is nobody, and if it isn't wanted.
func spot() -> Variant:
	if not is_wanted():
		return null
	if instead.is_valid():
		var there: Variant = instead.call()
		return there if there is Vector3 and there.is_finite() else null
	var at: Variant = where.call("person", who) if where.is_valid() else null
	return Vector3(at[0], at[1], at[2]) if at is Array and at.size() == 3 else null


## For `ear` in around.gd: from the character, or else from the camera. null without a battlefield.
func ear() -> Variant:
	var at: Variant = spot()
	if at != null:
		return {"at": at, "high": 0.0, "side": true, "wide": WIDE}
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return {"at": camera.global_position, "high": 0.0, "side": true} if camera != null else null


## A sound begins: `message` and `entry` as in around.gd, `length` in seconds. Those without a kind or a place get no mark.
func add(message: Dictionary, entry: Dictionary, length: float, goes_on := false) -> void:
	var kind: Variant = kinds.get(entry.get("kind")) if entry.get("kind") is String else null
	var at: Variant = message.get("spot")
	if not kind is Dictionary or not at is Array or at.size() != 3 or not at.all(func(x: Variant) -> bool: return (x is float or x is int) and is_finite(x)):
		return
	mark(str(kind.get("mark", "")), Vector3(at[0], at[1], at[2]), clampf(float(message.get("loudness", 100.0)), 0.0, 100.0) / 100.0, clampf(float(entry.get("reach", 200.0)), 1.0, 100000.0),
		{"n": int(message.get("n", 0)), "name": str(message.get("sound", "")), "where": str(message.get("place", message.get("at", ""))), "radius": maxf(float(message.get("radius", 0.0)), 0.0), "from": maxf(float(message.get("starts", _time)), _time - 1.0), "holds": length, "goes_on": goes_on})


## Only the mark. `loud`: from 0 to 1.
func mark(sign: String, at: Vector3, loud: float, reach: float, more := {}) -> void:
	if not sign in OurMarks.SIGNS or not is_wanted():
		return
	var made := {"n": 0, "name": "", "where": "", "sign": sign, "spot": at, "loud": clampf(loud, 0.0, 1.0), "reach": maxf(reach, 1.0), "radius": 0.0, "from": _time, "holds": 0.0, "goes_on": false}
	made.merge(more, true)
	made.holds = clampf(made.holds, LEAST, 30.0)
	if made.n > 0:
		_all = _all.filter(func(e: Dictionary) -> bool: return e.n != made.n)       # it only became louder or softer
	if _all.size() >= MOST_KNOWN:
		_all.pop_front()
	_all.append(made)


## One goes along with somebody.
func move(message: Dictionary) -> void:
	var at: Variant = message.get("spot")
	for e: Dictionary in _all:
		if e.n > 0 and e.n == int(message.get("n", 0)) and at is Array and at.size() == 3:
			e.spot = Vector3(at[0], at[1], at[2])


## The story ends some. `is_meant`: whether that is one of them.
func end(is_meant: Callable) -> void:
	_all = _all.filter(func(e: Dictionary) -> bool: return e.n <= 0 or not is_meant.call(e))


func step(battle_time: float) -> void:
	if battle_time < _time:
		_all.clear()
	if battle_time != _time:
		_since_step = 0.0
	_time = battle_time


## What stands around the character now: [{"sign", "angle", "strong", "far"}]. `angle` as on the screen: 0 is right, and up is negative.
func shown() -> Array:
	var from: Variant = spot()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return _shown(from, camera.global_basis) if from != null and camera != null else []


func _shown(from: Vector3, turned: Basis) -> Array:
	var right := (turned.x * Vector3(1, 0, 1)).normalized()
	if right.length() < 0.5:
		return []
	var ahead := Vector3.UP.cross(right)
	var names: Array = around.names() if around != null else []
	var out := []
	_all = _all.filter(func(e: Dictionary) -> bool: return e.goes_on and e.name in names or not e.goes_on and _time < e.from + e.holds + FADES)
	for e: Dictionary in _all:
		if _time < e.from:
			continue
		var way: Vector3 = (e.spot - from) * Vector3(1, 0, 1)
		var away := maxf(way.length() - e.radius, 0.0)
		if way.length() < AT_HAND or away <= 0.0 and e.radius > 0.0 or away >= e.reach:
			continue
		var left := 1.0 if e.goes_on else clampf((e.from + e.holds + FADES - _time) / FADES, 0.0, 1.0)
		if look.calm:
			left = 1.0 if left > 0.4 else 0.0           # nothing fades then
		var near: float = 1.0 - away / e.reach
		var strong: float = e.loud * near * near * left
		if strong <= 0.0:
			continue
		out.append({"sign": e.sign, "angle": atan2(-way.dot(ahead), way.dot(right)), "strong": strong, "left": left, "far": 1.0 - near})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.strong > b.strong)
	var some := []
	for e: Dictionary in out:
		if some.size() < MOST and not some.any(func(o: Dictionary) -> bool: return o.sign == e.sign and absf(angle_difference(o.angle, e.angle)) < TOGETHER):
			some.append(e)
	return some


func _process(passed: float) -> void:
	_since_step += passed
	var marks := [] if _all.is_empty() else shown()
	if marks.is_empty():
		if not _page.marks.is_empty():
			_page.marks = []
			_page.queue_redraw()
		return
	var camera := get_viewport().get_camera_3d()
	var at: Vector3 = spot() + Vector3.UP * HEAD
	var middle := get_viewport().get_visible_rect().get_center()
	if camera.global_position.distance_to(at) > EYES:
		var there := camera.unproject_position(at)
		# Who looks elsewhere sees none: around the middle of the window they would lead to the wrong side.
		if camera.is_position_behind(at) or not get_viewport().get_visible_rect().has_point(there):
			marks = []
		middle = there
	_page.middle = middle
	_page.marks = marks
	_page.queue_redraw()


func let_go() -> void:
	_all.clear()
	kinds = {}
	who = ""
	where = Callable()
	instead = Callable()
	_time = 0.0


class OurMarks extends Control:
	const SIGNS := ["steps", "voice", "creature", "breaking", "shot", "engine"]
	var look: RefCounted
	var middle := Vector2.ZERO
	var marks := []

	func _draw() -> void:
		var big: float = look.big
		# Crossing marks of two kinds from one side stand behind each other, or one would hide the other.
		var taken := []
		for m: Dictionary in marks:
			var row := 0
			while taken.any(func(t: Array) -> bool: return t[1] == row and absf(angle_difference(t[0], m.angle)) < 0.32):
				row += 1
			taken.append([m.angle, row])
			var strong: float = clampf(0.35 + m.strong * 1.3, 0.0, 1.0) if not look.strong else 1.0
			var ink := Color(look.INK, strong * minf(m.left * 1.5, 1.0) if not look.calm else strong)
			var under := Color(look.GLASS, ink.a * 0.85)
			var out: float = RING * big + row * 34.0 * big
			var way := Vector2.from_angle(m.angle)
			# What is far away can't be told as exactly, so its arc is wider.
			var half: float = lerpf(0.16, 0.36, m.far)
			var thick: float = (2.0 + 3.0 * m.strong) * big
			draw_arc(middle, out + 17.0 * big, m.angle - half, m.angle + half, 24, under, thick + 3.0 * big, true)
			draw_arc(middle, out + 17.0 * big, m.angle - half, m.angle + half, 24, ink, thick, true)
			var at := middle + way * out
			draw_circle(at, 13.0 * big, under, true, -1.0, true)
			_sign(m.sign, at, big, ink)

	func _sign(which: String, at: Vector2, big: float, ink: Color) -> void:
		var line := func(points: Array) -> void: draw_polyline(PackedVector2Array(points.map(func(p: Vector2) -> Vector2: return at + p * big)), ink, 1.8 * big, true)
		match which:
			"steps":
				for foot: Vector2 in [Vector2(-3.5, 2.5), Vector2(3.5, -2.5)]:
					draw_circle(at + (foot + Vector2(0, -1.5)) * big, 2.6 * big, ink, true, -1.0, true)
					draw_circle(at + (foot + Vector2(0, 3.0)) * big, 1.7 * big, ink, true, -1.0, true)
			"voice":
				draw_circle(at + Vector2(-5, 0) * big, 2.4 * big, ink, true, -1.0, true)
				draw_arc(at + Vector2(-5, 0) * big, 6.5 * big, -0.8, 0.8, 10, ink, 1.8 * big, true)
				draw_arc(at + Vector2(-5, 0) * big, 11.0 * big, -0.8, 0.8, 12, ink, 1.8 * big, true)
			"creature":
				for x: float in [-4.5, 0.0, 4.5]:
					line.call([Vector2(x + 2.0, -7), Vector2(x, 0), Vector2(x - 2.0, 7)])
			"breaking":
				line.call([Vector2(-7, -5), Vector2(-2, -1), Vector2(-3, 3), Vector2(3, 7)])
				line.call([Vector2(-2, -1), Vector2(4, -3), Vector2(6, -8)])
				line.call([Vector2(4, -3), Vector2(8, 1)])
			"shot":
				for i in 8:
					var way := Vector2.from_angle(i * TAU / 8.0)
					line.call([way * 3.0, way * (8.0 if i % 2 == 0 else 5.5)])
			"engine":
				draw_arc(at, 5.0 * big, 0.0, TAU, 20, ink, 2.0 * big, true)
				for i in 6:
					var way := Vector2.from_angle(i * TAU / 6.0)
					line.call([way * 5.0, way * 8.0])
