extends RefCounted
## Turns the walk view's camera into a map: straight down, north at the top, without depth, so that a metre is as wide everywhere.
## The editor's flat map (map_view.gd) lies over the picture without its own land and says where it looks. So the maker works on
## the real battlefield with the same hand as on the map.

const HIGH := 140.0
const DEEP := 400.0
const TREES_UP_TO := 260.0       # metres from top to bottom. With more in the picture, trees are too small to show in full
const MEN_UP_TO := 200.0         # and see-through men, too
const HIDDEN := ["snowfall"]     # what falls between the camera and the ground

var _field
var _eye: Camera3D
var _was := {}
var _away := []                  # what is hidden meanwhile


func begin(field, eye: Camera3D) -> void:
	end()
	_field = field
	_eye = eye
	_was = {"projection": eye.projection, "near": eye.near, "far": eye.far, "fov": eye.fov}
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.near = 1.0
	eye.far = DEEP


func is_on() -> bool:
	return not _was.is_empty()


## In every frame, after the map has moved. Gives {"at", "tall"}: the middle of the window on the ground, and the metres from its
## top to its bottom.
func keep(map: Control) -> Dictionary:
	var to: Transform2D = map.get_global_transform_with_canvas() * map.put()
	var window := map.get_viewport().get_visible_rect().size
	var at := to.affine_inverse() * (window * 0.5)
	var tall := window.y / to.get_scale().y
	_eye.size = maxf(tall, 1.0)
	_eye.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(at.x, HIGH, at.y))
	for n in HIDDEN:
		var x = _field.game().get(n)
		if is_instance_valid(x) and x is Node3D and x.visible:
			x.visible = false
			if not x in _away:
				_away.append(x)
	return {"at": at, "tall": tall}


## From where trees should be judged: all of a small picture is near, nothing of a large one is.
static func for_trees(now: Dictionary) -> Vector3:
	return Vector3(now.at.x, 10.0 if now.tall <= TREES_UP_TO else 2000.0, now.at.y)


func end() -> void:
	if is_instance_valid(_eye):
		for n in _was:
			_eye.set(n, _was[n])
	_was = {}
	_eye = null
	for x in _away:
		if is_instance_valid(x):
			x.visible = true
	_away = []
