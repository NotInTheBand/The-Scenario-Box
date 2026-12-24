extends RefCounted
## Keeps Gods Eye View quick. From above there can be hundreds of men in the picture, most of them a few pixels tall, and
## animating each of them in every step seems to be the largest part of what the view costs. Shadows reach as far as one sees,
## not further. Men move as always, unless the player has chosen fewer movements: then whoever is small moves his limbs less
## often. Nothing here changes the battle: where a man is, sees and shoots goes on as always. `end` puts everything back.

const MEN_NEEDS := {"core/game.gd": ["soldiers"], "units/soldier.gd": ["_anim_on", "_anim_deferred", "_anim_phase", "_pose_due", "_pose_accum", "frame_posed", "throwing"]}
const SUN_NEEDS := {"core/game.gd": ["_sun", "_sun_dist", "_sun_dist_set", "_shadow_distance", "_apply_sun_bias"]}

const TALL := 1.8                # metres of a man
## Men who look smaller than this many pixels are animated in every second step, or every fourth.
const SMALL := 7.5
const TINY := 3.8
## So many of the nearest men are animated in every step, whatever their number. Beyond them, men count as one size smaller, but only with MANY.
const NEAREST := 90
const LOWEST := 480.0             # pixels of the window from top to bottom that count at least
const LEAST_SHADOW := 120.0      # metres
const STEP := 1.15               # shadows change their reach in steps, or their edges would crawl while the camera moves

## NONE: every man moves as always. SMALL: only those who look small move less often. MANY: also larger ones beyond the
## nearest, which can be seen. Visible movements never go without the player's word, so NONE holds until they choose.
enum Fewer {NONE, SMALL, MANY}
var fewer := Fewer.NONE
var men_on := false              # whether this version of the game has what it takes
var sun_on := false

var _field
var _tree: SceneTree
var _eye: Camera3D
var _tick := -1
var _turn := 0
var _near := INF                 # the square of the distance within which the nearest men are
var _reach := 0.0                # metres, or 0 while shadows are as the game has them
var _sun_was := []


## What is gone from the game. Everything still works then, only slower.
func missing(field) -> Array:
	return field.missing(MEN_NEEDS, {}, []) + field.missing(SUN_NEEDS, {}, [])


func begin(field, eye: Camera3D) -> void:
	end()
	_field = field
	_eye = eye
	men_on = field.missing(MEN_NEEDS, {}, []).is_empty()
	sun_on = field.missing(SUN_NEEDS, {}, []).is_empty()
	_near = INF
	_tick = Engine.get_physics_frames()
	if men_on:
		# After the steps of the battle, and before the game animates whoever is due.
		_tree = eye.get_tree()
		_tree.process_frame.connect(_men)


## At once, also when the battle is already gone.
func end() -> void:
	if is_instance_valid(_tree) and _tree.process_frame.is_connected(_men):
		_tree.process_frame.disconnect(_men)
	_tree = null
	if _field != null:
		_usual_shadows(_field.game())
	_field = null
	_eye = null


# --- Men ---------------------------------------------------------------------------------------

## In every how many steps a man of that size is animated. `crowd`: he isn't among the nearest.
static func every(pixels: float, crowd: bool) -> int:
	if pixels < TINY:
		return 4
	if pixels < SMALL:
		return 4 if crowd else 2
	return 2 if crowd else 1


## Whether a man is animated now who has waited for so many steps. `turn` differs from man to man, so that they don't all fall
## into the same one. Whoever has missed his turn, because the game had no time, doesn't wait for the next.
static func is_due(steps: float, rate: int, turn: int) -> bool:
	return steps > rate * 2 - 0.5 or steps > rate - 0.5 and turn % rate == 0


# A man who waits isn't forgotten: the game adds up the time and catches up with all of it.
func _men() -> void:
	var tick := Engine.get_physics_frames()
	if tick == _tick or not is_instance_valid(_eye) or not _eye.is_inside_tree():
		return
	_tick = tick
	_turn += 1
	if fewer == Fewer.NONE:
		_near = INF
		return
	var g = _field.game()
	if not is_instance_valid(g):
		return
	var step := maxf(_eye.get_physics_process_delta_time(), 0.0001)
	var from := _eye.global_position
	var one := maxf(_eye.get_window().size.y, LOWEST) * TALL / (2.0 * tan(deg_to_rad(_eye.fov * 0.5)))
	var small := pow(one / SMALL, 2.0)
	var all := PackedFloat32Array()
	for m in g.soldiers:
		if not is_instance_valid(m) or not m._anim_on:
			continue
		var away: float = from.distance_squared_to(m.global_position)
		all.append(away)
		var crowd := away > _near
		if not crowd and away < small or not m._pose_due or not m._anim_deferred or m.frame_posed or m.throwing:
			continue
		if not is_due(m._pose_accum / step, every(one / sqrt(away), crowd), _turn + int(m._anim_phase)):
			m._pose_due = false
	_near = INF
	if fewer == Fewer.MANY and all.size() > NEAREST:
		all.sort()
		_near = all[NEAREST - 1]


# --- Shadows -----------------------------------------------------------------------------------

## Every frame.
func look() -> void:
	if not sun_on or not is_instance_valid(_eye):
		return
	var g = _field.game()
	if not is_instance_valid(g) or not is_instance_valid(g._sun):
		return
	if _sun_was.is_empty():
		_sun_was = [g, g._sun_dist_set, g._sun_dist]
	g._sun_dist_set = _sun_was[1]
	g._sun_dist = _sun_was[2]
	var usual: float = g._shadow_distance()
	var to := reach(seen(_eye.global_position.y, -_eye.global_rotation.x, deg_to_rad(_eye.fov * 0.5)) / maxf(g._sun.directional_shadow_fade_start, 0.5), _reach, usual)
	if to > 0.0:
		g._sun_dist_set = true
		g._sun_dist = to
	if to != _reach:
		_reach = to
		_apply(g)


## How far away the ground at the upper edge of the picture is, measured along the way the camera looks. INF if one sees the
## horizon. `down` and `half` (of the picture's angle) in radians.
static func seen(height: float, down: float, half: float) -> float:
	var falls := sin(down) - cos(down) * tan(half)
	return (maxf(height, 0.0) + 2.0) / falls if falls > 0.02 else INF


## How far shadows should reach: `needed`, in steps, or 0 for as far as the game has them. `now` stays while it fits.
static func reach(needed: float, now: float, usual: float) -> float:
	needed = maxf(needed, LEAST_SHADOW)
	if needed * STEP >= usual:
		return 0.0
	if now >= needed and now <= needed * STEP * STEP and now < usual:
		return now
	return LEAST_SHADOW * pow(STEP, ceilf(log(needed / LEAST_SHADOW) / log(STEP) - 0.001))


func _usual_shadows(g) -> void:
	if not _sun_was.is_empty() and is_instance_valid(g) and is_same(g, _sun_was[0]):
		g._sun_dist_set = _sun_was[1]
		g._sun_dist = _sun_was[2]
		if is_instance_valid(g._sun):
			_apply(g)
	_sun_was = []
	_reach = 0.0


func _apply(g) -> void:
	g._sun.directional_shadow_max_distance = g._shadow_distance()
	g._apply_sun_bias()
