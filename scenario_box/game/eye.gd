extends Camera3D
## A free camera for looking around on a map: keys to move, right mouse button held to look, middle button to pull the ground
## along, wheel to go nearer. It takes over from the game's camera and gives it back. walk.gd and live_view.gd hand it what the
## player does.

const LOW := 1.7
const EYES := [0.35, 1.0, 1.65]  # metres over the ground on foot: lying, kneeling, standing
const WALK := 6.0                # metres a second on foot, about as fast as men run
const EDGE := 60.0               # how far past the edge of the map one can go
const KEYS := {KEY_W: Vector3(0, 0, -1), KEY_UP: Vector3(0, 0, -1), KEY_S: Vector3(0, 0, 1), KEY_DOWN: Vector3(0, 0, 1),
	KEY_A: Vector3(-1, 0, 0), KEY_LEFT: Vector3(-1, 0, 0), KEY_D: Vector3(1, 0, 0), KEY_RIGHT: Vector3(1, 0, 0),
	KEY_E: Vector3(0, 1, 0), KEY_Q: Vector3(0, -1, 0)}
const AROUND := {KEY_LEFT: Vector2(-1, 0), KEY_RIGHT: Vector2(1, 0), KEY_UP: Vector2(0, 0.6), KEY_DOWN: Vector2(0, -0.6)}      # with Alt
const FLATTEST := 35.0           # degrees
const TOP := -89.0
const WIDE := 48.0               # degrees from top to bottom. More bends what stands at the edges
const FLAT := 15.0               # so narrow and far away that it looks like the game's own picture, which has no depth

var half := 500.0
var high := 350.0                # metres it can go up
var ground: Callable             # Vector2 -> height of the ground there
var floor_: Callable             # the same for somebody on foot, who can be in a trench. Without it the ground counts

var _yaw := 0.0
var _pitch := deg_to_rad(-40.0)
var _to := Vector3.ZERO          # where it is going, so that it glides
var _yaw_to := 0.0
var _pitch_to := deg_to_rad(-40.0)
var _with := Callable()          # who it goes along with: gives a Vector3, or INF when there is nobody any more
var _with_was := Vector3.INF
var _plain: Environment          # what the game shows everything with, and the same with haze
var _hazy: Environment
var _trip := {}                  # on the way between the game's picture and ours: from, to, gone, long, done
var _like_game := false          # looks through the narrow lens all the time
var _feet := -1                  # on foot: the place in EYES, else -1
var _before := {}                # where it was before that
var _aside := 0.0                # where the middle of the picture lies across the window, see `aside`


func _init() -> void:
	name = "ScenarioEye"
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = WIDE
	near = 0.1
	far = 1800.0


## Looks at a point on the ground, from this far away. `facing` as in a scenario; NAN keeps the direction, and `lean`, as from `leans`.
func look(at: Vector2, facing := NAN, away := 55.0, lean := NAN) -> void:
	_feet = -1
	if not is_nan(lean):
		_pitch = deg_to_rad(clampf(lean, TOP, -5.0))
		_pitch_to = _pitch
	if not is_nan(facing):
		_yaw = -deg_to_rad(facing)
		_yaw_to = _yaw
	_stop_trip()
	_with = Callable()
	_to = _inside(_on_ground(at) - _way() * away)
	position = _to
	_turn()


## The same, but it flies there. The direction stays.
func go(at: Vector2, away := NAN, at_once := false) -> void:
	if is_on_foot():
		take(_before)
	_with = Callable()
	_to = _inside(_on_ground(at) - _way(true) * (distance() if is_nan(away) else away))
	if at_once:
		_stop_trip()
		position = _to


## Begins with the picture that another camera shows: `wide` metres from top to bottom around a point on the ground.
func look_like(at: Vector2, wide: float, yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = clampf(pitch, deg_to_rad(TOP), deg_to_rad(-15.0))
	_yaw_to = _yaw
	_pitch_to = _pitch
	look(at, NAN, wide * 0.5 / tan(deg_to_rad(fov * 0.5)))


## Comes over from the picture that the player had (`looked` in aside.gd) to where this camera is meant to be.
func arrive(from: Dictionary, seconds: float) -> void:
	_trip = {"from": _flat(from), "to": func() -> Dictionary: return _picture(_to, _yaw_to, _pitch_to), "gone": 0.0, "long": seconds, "done": Callable()}
	_travel(0.0)


## Goes back to the picture that `to` gives in every frame, by itself, and calls `done`. {} when there is none any more.
func leave(to: Callable, seconds: float, done: Callable) -> void:
	_trip = {"from": _picture(position, _yaw, _pitch) if _trip.is_empty() else _trip.now, "gone": 0.0, "long": seconds, "done": done,
		"to": func() -> Dictionary:
			var there: Dictionary = to.call()
			return {} if there.is_empty() else _flat(there)}
	set_process(true)


func _stop_trip() -> void:
	if not _trip.is_empty():
		_trip.gone = 1.0
		_travel(0.0)


func is_on_the_way() -> bool:
	return not _trip.is_empty()


func _process(seconds: float) -> void:
	if _trip.get("done", Callable()).is_valid():
		_travel(minf(seconds / maxf(Engine.time_scale, 0.001), 0.05))
	else:
		set_process(false)


func _travel(seconds: float) -> void:
	_trip.gone += seconds / _trip.long
	var to: Dictionary = _trip.to.call()
	if to.is_empty() or _trip.gone >= 1.0:
		var done: Callable = _trip.done
		_trip = {}
		fov = WIDE
		near = 0.1
		far = 1800.0
		if done.is_valid():
			done.call()
		else:
			position = _to
			_yaw = _yaw_to
			_pitch = _pitch_to
			_turn()
		return
	var from: Dictionary = _trip.from
	var k := smoothstep(0.0, 1.0, _trip.gone)
	# The width goes by its ratio, or the way from far up to close by would be over at the very start.
	var now := {"at": from.at.lerp(to.at, k), "wide": from.wide * pow(to.wide / from.wide, k), "yaw": lerp_angle(from.yaw, to.yaw, k),
		"pitch": lerpf(from.pitch, to.pitch, k), "fov": lerpf(from.fov, to.fov, k)}
	_trip["now"] = now
	_like_game = false
	fov = now.fov
	var away: float = now.wide * 0.5 / tan(deg_to_rad(now.fov * 0.5))
	near = clampf(away * 0.01, 0.1, 5.0)
	far = maxf(1800.0, away * 2.5)
	_yaw = now.yaw
	_pitch = now.pitch
	rotation = Vector3(now.pitch, now.yaw, 0.0)
	position = now.at - _way() * away
	_air()


# What a camera there shows, as a point in the middle and how much fits from top to bottom around it.
func _picture(at: Vector3, yaw: float, pitch: float) -> Dictionary:
	var way := Vector3(0, 0, -1).rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	var away := clampf(_above(at) / maxf(-way.y, 0.1), 5.0, 400.0)
	return {"at": at + way * away, "wide": 2.0 * away * tan(deg_to_rad(WIDE * 0.5)), "yaw": yaw, "pitch": pitch, "fov": WIDE}


func _flat(p: Dictionary) -> Dictionary:
	return {"at": _on_ground(p.at), "wide": clampf(p.wide, 5.0, 800.0), "yaw": p.yaw, "pitch": p.pitch, "fov": FLAT}


## What `take` needs to show the same again.
func keep() -> Dictionary:
	return {"at": _to, "yaw": _yaw_to, "pitch": _pitch_to}


func take(was: Dictionary) -> void:
	_feet = -1
	_stop_trip()
	_with = Callable()
	_yaw = was.yaw
	_yaw_to = was.yaw
	_pitch = was.pitch
	_pitch_to = was.pitch
	_to = _inside(was.at)
	position = _to
	_turn()


func facing() -> int:
	return posmod(roundi(-rad_to_deg(_yaw)), 360)


## Stands on the ground there and looks ahead, with the eyes of a soldier. Off, it is back where it was.
func on_foot(on: bool, at := Vector2.ZERO, facing_ := NAN) -> void:
	if not on:
		if is_on_foot():
			take(_before)
		return
	like_the_game(false)
	if not is_on_foot():
		_before = keep()
	_stop_trip()
	_with = Callable()
	_feet = EYES.size() - 1
	if not is_nan(facing_):
		_yaw_to = -deg_to_rad(facing_)
	_yaw = _yaw_to
	_pitch = deg_to_rad(-3.0)
	_pitch_to = _pitch
	_to = _inside(_on_ground(at))
	position = _to
	_turn()


func is_on_foot() -> bool:
	return _feet >= 0


## Gets up or down by one: standing, kneeling, lying.
func stoop(by: int) -> void:
	_feet = clampi(_feet + by, 0, EYES.size() - 1)
	_to = _inside(_to)


## Straight down on what is in the middle of the picture. North stays where it was.
func from_above() -> void:
	on_foot(false)
	var at := aim()
	var away := clampf(distance(), 60.0, _top() - LOW)
	_with = Callable()
	_pitch_to = deg_to_rad(TOP)
	_to = _inside(_on_ground(at) - _way(true) * away)


## Looks as the game itself does: from far away through a narrow lens, so that nothing gets smaller towards the back, at the angle
## that players have. Off, it looks as before. What is in the middle stays there, just as large.
func like_the_game(on: bool, yaw := deg_to_rad(45.0), pitch := deg_to_rad(-35.0)) -> void:
	if on == is_like_the_game():
		return
	on_foot(false)
	var at := aim()
	var wide := distance() * lens()
	_stop_trip()
	_with = Callable()
	_like_game = on
	fov = FLAT if on else WIDE
	far = 4000.0 if on else 1800.0
	if on:
		_yaw_to = yaw
		_pitch_to = clampf(pitch, deg_to_rad(TOP), deg_to_rad(-15.0))
	_to = _inside(_on_ground(at) - _way(true) * wide / lens())
	# The lens changes at once, so the distance has to as well, or the picture would jump.
	position = _inside(_on_ground(at) - _way() * wide / lens())


func is_like_the_game() -> bool:
	return _like_game


## How much of the usual width the lens takes in: 1, or about 0.3 when it looks like the game.
func lens() -> float:
	return tan(deg_to_rad(FLAT * 0.5)) / tan(deg_to_rad(WIDE * 0.5)) if _like_game else 1.0


# Through the narrow lens it has to be higher up to see as much.
func _top() -> float:
	return high / lens()


## How far it leans down, in degrees. For `tilt`.
func leans() -> int:
	return roundi(rad_to_deg(_pitch_to))


func is_from_above() -> bool:
	return _pitch_to < deg_to_rad(-80.0)


## Leans up or down around what is in the middle of the picture. Degrees.
func tilt(to: float) -> void:
	on_foot(false)
	var at := aim()
	var away := distance()
	_with = Callable()
	_pitch_to = deg_to_rad(to)
	_to = _inside(_on_ground(at) - _way(true) * away)


## Goes along with somebody until the player moves the camera. `who` gives where they are, or INF.
func stay(who: Callable) -> void:
	_with = who
	_with_was = Vector3.INF


func stays() -> bool:
	return _with.is_valid()


## The point on the ground in the middle of the picture, or as far ahead as one can sensibly say.
func aim() -> Vector2:
	var way := _way()
	var p := position
	for i in 3:              # the ground there may be higher or lower than under the camera
		p = position + way * minf((position.y - _height(Vector2(p.x, p.z))) / maxf(-way.y, 0.05), 150.0 if way.y > -0.2 else 2000.0)
	return Vector2(clampf(p.x, -half, half), clampf(p.z, -half, half))


## How far away that point is.
func distance() -> float:
	return clampf(position.distance_to(_on_ground(aim())), 8.0, _top() * 2.0)


## Something lies over one side of the window, so the middle of the picture belongs elsewhere: 0 in the middle of the window, 1 at
## its right edge. The lens is moved for it, so whatever the camera looks at is in the middle of what is left, as large as before.
## Every frame, because window, lens and that side can change.
func aside(by: float) -> void:
	if by == 0.0:
		if _aside != 0.0:
			projection = PROJECTION_PERSPECTIVE
		_aside = 0.0
		return
	_aside = by
	var high_ := 2.0 * near * tan(deg_to_rad(fov * 0.5))
	set_frustum(high_, Vector2(-by * high_ * get_viewport().get_visible_rect().size.aspect() * 0.5, 0.0), near, far)


## Where somebody looks who looks at this spot in the window. Godot's `project_ray_normal` forgets that the lens was moved (4.7.1).
func ray(at: Vector2) -> Vector3:
	if _aside == 0.0:
		return project_ray_normal(at)
	var window := get_viewport().get_visible_rect().size
	var high_ := tan(deg_to_rad(fov * 0.5))
	return (global_basis * Vector3((at.x / window.x * 2.0 - 1.0 - _aside) * high_ * window.aspect(), (1.0 - at.y / window.y * 2.0) * high_, -1.0)).normalized()


## The keys that are held now, every frame: they fly, and with Alt the arrows go around what is in the middle. Without `arrows` those
## mean something else at the moment.
func hold_keys(seconds: float, arrows := true) -> void:
	var alt := Input.is_key_pressed(KEY_ALT)
	if alt and arrows:
		var way := Vector2.ZERO
		for k in AROUND:
			if Input.is_physical_key_pressed(k):
				way += AROUND[k]
		if way != Vector2.ZERO:
			around(way * minf(seconds, 0.1) * 280.0)
	var other := alt or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	fly(seconds, KEYS.keys().filter(func(k: Key) -> bool: return Input.is_physical_key_pressed(k) and (arrows or not k in AROUND)) if not other else [], Input.is_key_pressed(KEY_SHIFT))


## Whether a key event is one of those.
func is_mine(event: InputEventKey) -> bool:
	return not event.ctrl_pressed and not event.meta_pressed and event.physical_keycode in (AROUND if event.alt_pressed else KEYS)


## Every frame, in real seconds.
func fly(seconds: float, keys: Array, fast: bool) -> void:
	seconds = minf(seconds, 0.1)         # after a hitch it goes on from where it was
	var way := Vector3.ZERO
	for k in keys:
		way += KEYS.get(k, Vector3.ZERO)
	if not _trip.is_empty():
		if way == Vector3.ZERO:
			_travel(seconds)
			return
		_stop_trip()                 # whoever moves already has seen enough of the way
	if way != Vector3.ZERO:
		# The higher, the faster: from far up, a map is crossed in seconds.
		var speed := clampf(_above(position) * 0.9 * lens(), 8.0, 160.0) * (3.0 if fast else 1.0)
		if is_on_foot():
			way.y = 0.0
			speed = WALK * (3.0 if fast else 1.0)
		_with = Callable() if Vector2(way.x, way.z) != Vector2.ZERO else _with
		_to = _inside(_to + way.normalized().rotated(Vector3.UP, _yaw) * speed * seconds)
	if _with.is_valid():
		var now: Vector3 = _with.call()
		if now == Vector3.INF:
			_with = Callable()
		elif _with_was != Vector3.INF:
			_to = _inside(_to + Vector3(now.x - _with_was.x, 0.0, now.z - _with_was.z))
		_with_was = now
	var share := 1.0 - exp(-14.0 * seconds)
	position = position.lerp(_to, share)
	if _yaw != _yaw_to or _pitch != _pitch_to:
		_yaw = lerp_angle(_yaw, _yaw_to, share)
		_pitch = lerpf(_pitch, _pitch_to, share)
		_turn()


func turn(moved: Vector2) -> void:
	_stop_trip()
	_yaw = wrapf(_yaw - moved.x * 0.0035, -PI, PI)
	_pitch = clampf(_pitch - moved.y * 0.0035, deg_to_rad(TOP), deg_to_rad(FLATTEST))
	_yaw_to = _yaw
	_pitch_to = _pitch
	_turn()


## Goes around what is in the middle of the picture, instead of turning the head.
func around(moved: Vector2) -> void:
	if is_on_foot():
		return turn(moved)
	_stop_trip()
	var at := _on_ground(aim())
	var away := position.distance_to(at)
	_yaw = wrapf(_yaw - moved.x * 0.006, -PI, PI)
	_pitch = clampf(_pitch - moved.y * 0.004, deg_to_rad(TOP), deg_to_rad(-8.0))
	_yaw_to = _yaw
	_pitch_to = _pitch
	_to = _inside(at - _way() * away)
	position = _to
	_turn()


## Towards a point, or away from it.
func nearer(to: Vector3, by: float) -> void:
	if is_on_foot():
		if by < 0.0:
			on_foot(false)
		return
	_to = _inside(_to.lerp(to, 0.18 * by) if by > 0.0 else _to + (_to - to).normalized() * clampf(_to.distance_to(to) * 0.22, 3.0, 60.0 / lens()) * -by)


## The hand pulls the ground: what was under the mouse at `from` comes to `to`. Both on the screen.
func pull(from: Vector2, to: Vector2) -> void:
	var level := _height(aim())
	var a = _on_level(from, level)
	var b = _on_level(to, level)
	if a == null or b == null:
		return
	_with = Callable()
	# Near the horizon a finger's breadth is half a map.
	var by: Vector3 = (a - b).limit_length(maxf(distance() * lens(), 20.0) * 0.5)
	_to = _inside(_to + by)
	position = _inside(position + by)


func _on_level(at: Vector2, level: float):
	return Plane(Vector3.UP, level).intersects_ray(project_ray_origin(at), ray(at))


func _way(later := false) -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.RIGHT, _pitch_to if later else _pitch).rotated(Vector3.UP, _yaw_to if later else _yaw)


func _turn() -> void:
	rotation = Vector3(_pitch, _yaw, 0.0)
	_air()


# The game's own picture never shows the horizon, so the map would end there with a hard edge. Whoever looks flat over the
# ground sees it fade into the colour that the game has behind it. From above everything stays as clear as in the game.
func _air() -> void:
	if not is_inside_tree():
		return
	var flat := smoothstep(deg_to_rad(-38.0), deg_to_rad(-12.0), _pitch) * pow(tan(deg_to_rad(fov * 0.5)) / tan(deg_to_rad(WIDE * 0.5)), 2.0)
	if flat < 0.01:
		if environment != null and environment == _hazy:
			environment = _plain
		return
	if environment == null or environment != _hazy:
		_plain = environment
		var base := _plain if _plain != null else get_world_3d().environment
		if base == null or base.background_mode != Environment.BG_COLOR or base.fog_enabled:
			return
		_hazy = base.duplicate()
		_hazy.fog_enabled = true
		_hazy.fog_mode = Environment.FOG_MODE_DEPTH            # near things stay clear
		_hazy.fog_depth_begin = 90.0
		_hazy.fog_depth_end = maxf(half * 1.4, 300.0)
		_hazy.fog_light_color = base.background_color
		_hazy.fog_sky_affect = 0.0
		environment = _hazy
	_hazy.fog_density = 0.9 * flat


func _inside(p: Vector3) -> Vector3:
	var most := half + EDGE / lens()
	p.x = clampf(p.x, -most, most)
	p.z = clampf(p.z, -most, most)
	var low := _height(Vector2(p.x, p.z))
	if is_on_foot() and floor_.is_valid():
		low = floor_.call(Vector2(p.x, p.z))
	p.y = low + EYES[_feet] if is_on_foot() else clampf(p.y, low + LOW, _top())
	return p


func _above(p: Vector3) -> float:
	return p.y - _height(Vector2(p.x, p.z))


func _on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _height(p), p.y)


func _height(p: Vector2) -> float:
	return ground.call(p) if ground.is_valid() else 0.0
