extends Camera3D
## A free camera for looking around on a map: keys to move, right mouse button held to look, middle button to pull the ground
## along, wheel to go nearer. It takes over from the game's camera and gives it back. walk.gd and live_view.gd hand it what the
## player does.

const LOW := 1.7
const EDGE := 60.0               # how far past the edge of the map one can go
const KEYS := {KEY_W: Vector3(0, 0, -1), KEY_UP: Vector3(0, 0, -1), KEY_S: Vector3(0, 0, 1), KEY_DOWN: Vector3(0, 0, 1),
	KEY_A: Vector3(-1, 0, 0), KEY_LEFT: Vector3(-1, 0, 0), KEY_D: Vector3(1, 0, 0), KEY_RIGHT: Vector3(1, 0, 0),
	KEY_E: Vector3(0, 1, 0), KEY_Q: Vector3(0, -1, 0)}
const FLATTEST := 35.0           # degrees
const TOP := -89.0

var half := 500.0
var high := 350.0                # metres it can go up
var ground: Callable             # Vector2 -> height of the ground there

var _yaw := 0.0
var _pitch := deg_to_rad(-40.0)
var _to := Vector3.ZERO          # where it is going, so that it glides
var _yaw_to := 0.0
var _pitch_to := deg_to_rad(-40.0)
var _with := Callable()          # who it goes along with: gives a Vector3, or INF when there is nobody any more
var _with_was := Vector3.INF


func _init() -> void:
	name = "ScenarioEye"
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = 60.0
	near = 0.1
	far = 1800.0


## Looks at a point on the ground, from this far away. `facing` as in a scenario; NAN keeps the direction.
func look(at: Vector2, facing := NAN, away := 45.0) -> void:
	if not is_nan(facing):
		_yaw = -deg_to_rad(facing)
		_yaw_to = _yaw
	_with = Callable()
	_to = _inside(_on_ground(at) - _way() * away)
	position = _to
	_turn()


## The same, but it flies there. The direction stays.
func go(at: Vector2, away := NAN, at_once := false) -> void:
	_with = Callable()
	_to = _inside(_on_ground(at) - _way(true) * (distance() if is_nan(away) else away))
	if at_once:
		position = _to


## Begins with the picture that another camera shows: `wide` metres from top to bottom around a point on the ground.
func look_like(at: Vector2, wide: float, yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = clampf(pitch, deg_to_rad(TOP), deg_to_rad(-15.0))
	_yaw_to = _yaw
	_pitch_to = _pitch
	look(at, NAN, wide * 0.5 / tan(deg_to_rad(fov * 0.5)))


## What `take` needs to show the same again.
func keep() -> Dictionary:
	return {"at": _to, "yaw": _yaw_to, "pitch": _pitch_to}


func take(was: Dictionary) -> void:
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


## Straight down on what is in the middle of the picture. North stays where it was.
func from_above() -> void:
	var at := aim()
	var away := clampf(distance(), 60.0, high - LOW)
	_with = Callable()
	_pitch_to = deg_to_rad(TOP)
	_to = _inside(_on_ground(at) - _way(true) * away)


func is_from_above() -> bool:
	return _pitch_to < deg_to_rad(-80.0)


## Leans up or down around what is in the middle of the picture. Degrees.
func tilt(to: float) -> void:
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
	var share := minf(_above(position) / maxf(-way.y, 0.05), 150.0 if way.y > -0.2 else 2000.0)
	var p := position + way * share
	return Vector2(clampf(p.x, -half, half), clampf(p.z, -half, half))


## How far away that point is.
func distance() -> float:
	return clampf(position.distance_to(_on_ground(aim())), 8.0, high * 2.0)


## Every frame, in real seconds.
func fly(seconds: float, keys: Array, fast: bool) -> void:
	seconds = minf(seconds, 0.1)         # after a hitch it goes on from where it was
	var way := Vector3.ZERO
	for k in keys:
		way += KEYS.get(k, Vector3.ZERO)
	if way != Vector3.ZERO:
		# The higher, the faster: from far up, a map is crossed in seconds.
		var speed := clampf(_above(position) * 0.9, 8.0, 160.0) * (3.0 if fast else 1.0)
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
	_yaw = wrapf(_yaw - moved.x * 0.0035, -PI, PI)
	_pitch = clampf(_pitch - moved.y * 0.0035, deg_to_rad(TOP), deg_to_rad(FLATTEST))
	_yaw_to = _yaw
	_pitch_to = _pitch
	_turn()


## Towards a point, or away from it.
func nearer(to: Vector3, by: float) -> void:
	_to = _inside(_to.lerp(to, 0.18 * by) if by > 0.0 else _to + (_to - to).normalized() * clampf(_to.distance_to(to) * 0.22, 3.0, 60.0) * -by)


## The hand pulls the ground: what was under the mouse at `from` comes to `to`. Both on the screen.
func pull(from: Vector2, to: Vector2) -> void:
	var level := _height(aim())
	var a = _on_level(from, level)
	var b = _on_level(to, level)
	if a == null or b == null:
		return
	_with = Callable()
	# Near the horizon a finger's breadth is half a map.
	var by: Vector3 = (a - b).limit_length(maxf(distance(), 20.0) * 0.5)
	_to = _inside(_to + by)
	position = _inside(position + by)


func _on_level(at: Vector2, level: float):
	return Plane(Vector3.UP, level).intersects_ray(project_ray_origin(at), project_ray_normal(at))


func _way(later := false) -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.RIGHT, _pitch_to if later else _pitch).rotated(Vector3.UP, _yaw_to if later else _yaw)


func _turn() -> void:
	rotation = Vector3(_pitch, _yaw, 0.0)


func _inside(p: Vector3) -> Vector3:
	var most := half + EDGE
	p.x = clampf(p.x, -most, most)
	p.z = clampf(p.z, -most, most)
	p.y = clampf(p.y, _height(Vector2(p.x, p.z)) + LOW, high)
	return p


func _above(p: Vector3) -> float:
	return p.y - _height(Vector2(p.x, p.z))


func _on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _height(p), p.y)


func _height(p: Vector2) -> float:
	return ground.call(p) if ground.is_valid() else 0.0
