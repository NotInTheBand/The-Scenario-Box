extends Camera3D
## A free camera for looking around on a map: keys to move, right mouse button held to look, wheel to go nearer.
## It takes over from the game's camera and gives it back. walk.gd hands it what the player does.

const LOW := 1.7
const HIGH := 350.0
const EDGE := 60.0               # how far past the edge of the map one can go
const KEYS := {KEY_W: Vector3(0, 0, -1), KEY_UP: Vector3(0, 0, -1), KEY_S: Vector3(0, 0, 1), KEY_DOWN: Vector3(0, 0, 1),
	KEY_A: Vector3(-1, 0, 0), KEY_LEFT: Vector3(-1, 0, 0), KEY_D: Vector3(1, 0, 0), KEY_RIGHT: Vector3(1, 0, 0),
	KEY_E: Vector3(0, 1, 0), KEY_Q: Vector3(0, -1, 0)}

var half := 500.0
var ground: Callable             # Vector2 -> height of the ground there

var _yaw := 0.0
var _pitch := deg_to_rad(-40.0)
var _to := Vector3.ZERO          # where it is going, so that it glides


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
	var where := Vector3(at.x, _height(at), at.y)
	_to = _inside(where - _way() * away)
	position = _to
	_turn()


func facing() -> int:
	return posmod(roundi(-rad_to_deg(_yaw)), 360)


## The point on the ground in the middle of the picture, or as far ahead as one can sensibly say.
func aim() -> Vector2:
	var way := _way()
	var share := minf((position.y - _height(Vector2(position.x, position.z))) / maxf(-way.y, 0.05), 150.0)
	var p := position + way * share
	return Vector2(clampf(p.x, -half, half), clampf(p.z, -half, half))


## Every frame, in real seconds.
func fly(seconds: float, keys: Array, fast: bool) -> void:
	var way := Vector3.ZERO
	for k in keys:
		way += KEYS.get(k, Vector3.ZERO)
	if way != Vector3.ZERO:
		# The higher, the faster: from far up, a map is crossed in seconds.
		var above := position.y - _height(Vector2(position.x, position.z))
		var speed := clampf(above * 0.9, 8.0, 160.0) * (3.0 if fast else 1.0)
		_to = _inside(_to + way.normalized().rotated(Vector3.UP, _yaw) * speed * seconds)
	position = position.lerp(_to, 1.0 - exp(-14.0 * seconds))


func turn(moved: Vector2) -> void:
	_yaw = wrapf(_yaw - moved.x * 0.0035, -PI, PI)
	_pitch = clampf(_pitch - moved.y * 0.0035, deg_to_rad(-89.0), deg_to_rad(35.0))
	_turn()


## Towards a point, or away from it.
func nearer(to: Vector3, by: float) -> void:
	_to = _inside(_to.lerp(to, 0.18 * by) if by > 0.0 else _to + (_to - to).normalized() * clampf(_to.distance_to(to) * 0.22, 3.0, 60.0) * -by)


func _way() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw)


func _turn() -> void:
	rotation = Vector3(_pitch, _yaw, 0.0)


func _inside(p: Vector3) -> Vector3:
	var most := half + EDGE
	p.x = clampf(p.x, -most, most)
	p.z = clampf(p.z, -most, most)
	p.y = clampf(p.y, _height(Vector2(p.x, p.z)) + LOW, HIGH)
	return p


func _height(p: Vector2) -> float:
	return ground.call(p) if ground.is_valid() else 0.0
