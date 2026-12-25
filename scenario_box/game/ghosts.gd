extends Node3D
## Shows men and vehicles where the host is about to put them, see-through and looking the way they will look. The game draws
## such men itself when it shows where a squad will stand, and we ask for the same. Vehicles are their models without
## anything that drives or shoots. Nothing here takes part in the battle. What this version of the game can't show is left
## out, because the rings on the ground (marks.gd) are there in any case.

const MEN_NEEDS := {"ui/stance_ghosts.gd": ["use_faction", "show_spots", "hide_spots"]}
const HULL_NEEDS := {"vehicles/vehicle.gd": ["visual_of"]}
const MAN := 0.7                 # radius of a ring under a man, metres
const HULL := 3.2
const MOST_MEN := 48
const MOST_HULLS := 8

var field
var _men: Node3D                 # the game's own ghosts
var _hulls := []                 # [[number, team], Node3D or null while it loads]
var _good := StandardMaterial3D.new()
var _bad := StandardMaterial3D.new()
var _has_hulls := false


func setup(field_) -> void:
	field = field_
	name = "ScenarioGhosts"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF         # or they would be drawn where they were first
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Plain and rather dark: with a bright edge and a shine a tank on snow was only a white spot (real game, December 2026).
	# Only the nearest surface is drawn, or the parts behind each other add up.
	for x in [[_good, Color(0.22, 0.6, 0.34, 0.6)], [_bad, Color(0.85, 0.24, 0.18, 0.6)]]:
		x[0].albedo_color = x[1]
		x[0].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		x[0].specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		x[0].roughness = 1.0
	_has_hulls = field.missing(HULL_NEEDS, {}, []).is_empty() and _sizes() is Array
	if field.missing(MEN_NEEDS, {}, []).is_empty():
		var made = field.script("ui/stance_ghosts.gd").new()
		if made is Node3D:
			_men = made
			add_child(made)


## About how a group will stand: [[place from its middle, radius], ...], for a vehicle also its kind and model. Looking north.
## `known`: the units of words.json, `own`: the scenario's own types.
static func formation(units: Array, known: Dictionary, own: Dictionary) -> Array:
	var men := 0
	var out := []
	for x in units:
		if not x is String:
			continue
		var type = own.get(x.get_slice(":", 0), {})
		type = type if type is Dictionary else {}
		var kind := str(type.get("from", x)).get_slice(":", 0)
		var about: Dictionary = known.get(kind, {})
		if about.get("vehicle", false):
			var with = type.get("with")
			out.append([Vector2(out.size() * 9.0, 0.0), HULL, kind, str(with.get("model", "")).to_upper() if with is Dictionary else ""])
		elif not about.is_empty():
			var many = type.get("men", about.get("men", 1))
			men += clampi(x.get_slice(":", 1).to_int(), 0, 40) if ":" in x else clampi(int(many) if many is float or many is int else 1, 0, 40)
	for v in out:
		v[0].x -= (out.size() - 1) * 4.5
	var hulls := out.size()
	for i in mini(men, 120):
		var row := i / 8
		out.append([Vector2((i % 8 - (mini(8, men - row * 8) - 1) * 0.5) * 3.0, row * 4.0 + (7.0 if hulls > 0 else 0.0)), MAN])
	return out


## `men`: [[where, way it looks], ...], `hulls`: [[number, team, where, Basis], ...]. Empty lists take them away.
func put(team: int, men: Array, hulls: Array, good: bool) -> void:
	if is_instance_valid(_men):
		if men.is_empty() or not good:
			_men.hide_spots()
		else:
			_men.use_faction(field.factions[team] if team < field.factions.size() else 0)
			_men.show_spots(men.slice(0, MOST_MEN))
	if not _has_hulls:
		return
	hulls = hulls.slice(0, MOST_HULLS)
	while _hulls.size() > hulls.size():
		_drop(_hulls.pop_back())
	for i in hulls.size():
		var kind := [hulls[i][0], hulls[i][1]]
		if i == _hulls.size():
			_hulls.append([kind, null])
		elif _hulls[i][0] != kind:
			_drop(_hulls[i])
			_hulls[i] = [kind, null]
		if _hulls[i][1] == null:
			_hulls[i][1] = _model(kind[0], kind[1])
		var model: Node3D = _hulls[i][1]
		if model != null:
			model.transform = Transform3D(hulls[i][3], hulls[i][2])
			_paint(model, _good if good else _bad)


# The game shows some models smaller or larger than they were made.
func _sizes():
	return field.script("vehicles/vehicle.gd").get_script_constant_map().get("MODEL_SCALE")


func _drop(x: Array) -> void:
	if x[1] != null:
		x[1].queue_free()


# Null as long as it is being loaded, so that the picture never stops for it.
func _model(number: int, team: int) -> Node3D:
	var script: GDScript = field.script("vehicles/vehicle.gd")
	var about = script.visual_of(number, team)
	var path := str(about[0]) if about is Array and not about.is_empty() else ""
	if path == "":
		return null
	if not ResourceLoader.has_cached(path):
		match ResourceLoader.load_threaded_get_status(path):
			ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				if ResourceLoader.exists(path):
					ResourceLoader.load_threaded_request(path)
				return null
			ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_FAILED:
				return null
	var scene = ResourceLoader.load_threaded_get(path) if not ResourceLoader.has_cached(path) else ResourceLoader.load(path)
	if not scene is PackedScene:
		return null
	var out := Node3D.new()
	var model: Node = scene.instantiate()
	out.process_mode = Node.PROCESS_MODE_DISABLED
	if model is Node3D:
		var k = _sizes()[number] if number < _sizes().size() else 1.0
		model.scale = Vector3.ONE * (float(k) if k is float or k is int else 1.0)
	for n in model.find_children("*", "", true, false):
		if n is Light3D or n is GPUParticles3D or n is CPUParticles3D:
			n.visible = false
		elif n is CollisionObject3D:
			n.collision_layer = 0
			n.collision_mask = 0
	out.add_child(model)
	add_child(out)
	return out


func _paint(model: Node3D, how: Material) -> void:
	if model.has_meta(&"painted") and model.get_meta(&"painted") == how:
		return
	model.set_meta(&"painted", how)
	for n in model.find_children("*", "GeometryInstance3D", true, false):
		n.material_override = how
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
