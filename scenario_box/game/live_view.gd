extends Node
## The 3D view of Gods Eye View: a free camera over a battle that goes on. It finds out what is under the pointer and draws
## what is chosen, what the pointer carries and where everybody is going. It says what the hand did, and the screen decides
## what that means, so nothing here ever changes the battle. docs/gods-eye.md has the messages.

signal said(message: Dictionary)
signal log_line(text: String)

const THERE := 0.55              # seconds of the way from the player's picture to ours
const BACK := 0.35
const CLICK := 5.0               # pixels the mouse may move in a click
const ASK := 0.1                 # seconds between two looks at what is under the pointer
const HERE := 0.06               # seconds between two looks at where everybody is, for the signs
const AGAIN := 6000              # pressed again within this time, it goes on to the next fight
const TWICE := 1500
const ECHO := 600
const FIRE := 2000                # the same for being shot at
const RECENT := 30000            # that long a loss counts as a fight that goes on
const HIT := 4000                # milliseconds for which a sign shows that its group has lost somebody
const PULL := 1.5                # metres to pull before a thing in hand gets a direction
const CHOSEN := Color(1.0, 0.78, 0.25)
const OVER := Color(1.0, 1.0, 1.0, 0.8)
const NEW := Color(0.45, 0.9, 0.55)
const BAD := Color(1.0, 0.35, 0.3)
const WAITS := Color(0.95, 0.97, 1.0, 0.5)       # the battle hasn't said yet whether it may
const GOES := Color(0.95, 0.97, 1.0, 0.85)
const FIGHTS := Color(1.0, 0.5, 0.35, 0.9)
const PLACE := Color(0.75, 0.85, 1.0, 0.45)
const MAN := 0.7                 # radius of a ring under a man, metres
const HULL := 3.2
const MOST_PLACES := 40
## So near, a man or a vehicle of the other side would notice something that appears. A rule of thumb, without a look at walls.
const NEAR := 80.0
const NEAR_HULL := 130.0

var mode: Node                   # gods_eye/mode.gd

var _aside                       # aside.gd
var _hands                       # the same, for when only the player's hands are elsewhere
var _hands_off := false
var _spare                       # spare.gd: what nobody sees from up here isn't worked out
var _land                        # land.gd, the battle's
var _look: RefCounted
var _symbols: RefCounted
var _scripts := {}
var _eye: Camera3D
var _marks: MeshInstance3D
var _tags: CanvasLayer
var _open := false
var _kept := {}                  # where the view was when it was closed
var _left_at := Vector2.INF      # where the player's own picture was when they went back
var _kept_for                    # the ground that this was on

var _picture := {}
var _chosen := []
var _spots := []                 # places of a trigger that is being made: {"at", "radius", "says"}
var _waits := []                 # actions on their way to a battle elsewhere (gods_eye/far.gd)
var _hold := {}                  # the message "hold"
var _keys := true
var _mouse := Vector2.ZERO
var _inside := false             # the pointer is over the battlefield, not over a panel
var _blind := false              # somebody flies with the keys and the mouse points at nothing: the middle of the picture points then
var _at := Vector2.INF           # the ground under it
var _over := {}                  # {"who", "man", "node"}
var _drag := {}                  # what the left button holds
var _turn := {}                  # what the right button holds
var _pull := Vector2.INF         # where the middle button was
var _asked := 0.0
var _last := {}                  # the last "pointed"
var _fits := {}                  # what the units part says about the spot
var _was_usec := 0
var _here := {}                  # group -> [its men and vehicles, their middle], as of a moment ago
var _here_old := 0.0
var _fell := {}                  # group -> how many it had lost at the last look
var _fight := {"who": "", "when": -100000}      # where `to_the_fight` went last
var _went := {"who": null, "when": -100000}
var _echo := {}                  # the spot of the last right click
var _gone := {}                  # group -> where the last of them fell
var _fire := {}                  # group -> when somebody in it was last shot at
var _hit := {}                   # group -> when it last lost somebody
var _signs_now := []             # what the signs say, until `_here` or what is chosen changes
var _signs_for := []
var _still := []                 # what the places and ways were drawn for
var _words := []                 # the names of the places, as they were drawn then
var _to_look_at := []            # groups that this round of looking hasn't come to yet
var _ghosts: Node3D
var _leaving: Camera3D           # still on its way back to the player's own picture. Everything else is theirs again already
var _shadow := {}                # what the ghosts show in this frame
var _singles := {}               # "#412" -> [that man]


func setup(mode_: Node) -> bool:
	mode = mode_
	for x in ["aside", "eye", "marks", "tags", "ghosts", "spare"]:
		_scripts[x] = mode.load_part.call("game/%s.gd" % x)
	_scripts["look"] = mode.load_part.call("screens/look.gd")
	_scripts["symbols"] = mode.load_part.call("screens/editor/symbols.gd")
	if not _scripts.values().all(func(s): return s is GDScript):
		return false
	if not "land" in mode.battle:
		return false
	_aside = _scripts.aside.new()
	_hands = _scripts.aside.new()
	_spare = _scripts.spare.new()
	_land = mode.battle.land
	_look = _scripts.look.new()
	_symbols = _scripts.symbols.new()
	_symbols.map_data = _land.map_data
	_symbols.look = _look
	return true


func missing() -> Array:
	if _aside == null:
		return ["game/live_view.gd"]
	return _aside.missing(mode.field) + _land.missing_for_looking()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sleep(true)


func _sleep(on: bool) -> void:
	set_process(not on)
	set_process_unhandled_input(not on)


func _exit_tree() -> void:
	if _hands != null:
		_hands.end()


func is_open() -> bool:
	return _open


# --- In and out --------------------------------------------------------------------------------

func open() -> String:
	if _open:
		return ""
	if not mode.field.is_open():
		return "There is no battle to look at."
	if Input.get_mouse_button_mask() & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		return "Let go of the mouse button first."
	var g: Node = mode.field.game()
	_hands.end()
	_arrived_back()
	_aside.begin(mode.field, true)
	_eye = _scripts.eye.new()
	_eye.half = g.arena.half
	_eye.high = clampf(g.arena.half * 0.7, 120.0, 260.0)
	_eye.ground = _land.ground_at
	_eye.cull_mask = g.camera.cull_mask
	_eye.environment = g.camera.environment
	_eye.attributes = g.camera.attributes
	_marks = _scripts.marks.new()
	_marks.camera = _eye
	_marks.ground = _land.ground_at
	_still = []
	_tags = _scripts.tags.new()
	_tags.camera = _eye
	_tags.look = _look
	_tags.symbols = _symbols
	_ghosts = _scripts.ghosts.new()
	_ghosts.setup(mode.field)
	for n in [_eye, _marks, _tags, _ghosts]:
		add_child(n)
	if mode.settings != null:
		_look.follow(mode.settings)
		_symbols.shapes = _look.shapes
	_look.art_home = mode.home.path_join("art") if mode.home != "" else ""
	_symbols.sides = _own_first()
	var was: Dictionary = _aside.looked()
	# Back to where the host was up here, unless they have gone to another place with their team since.
	if not _kept.is_empty() and is_same(_kept_for, g.arena) and was.at.distance_to(_left_at) < maxf(was.wide * 0.5, 30.0):
		_eye.take(_kept)
	else:
		# It begins with the picture the player had, so that nobody has to find their way first, and then
		# steps back a little, because from up here one leads more than the few men beside one.
		_eye.look_like(was.at, clampf(was.wide * 1.3, 60.0, 260.0), was.yaw, was.pitch)
	if not _look.calm:
		_eye.arrive(was, THERE)
	_eye.make_current()
	_land.follow_anew()
	_spare.begin(mode.field, _eye)
	var lost: Array = _spare.missing(mode.field)
	if not lost.is_empty():
		log_line.emit("Big battles may be slow from above, because this version of the game lacks: " + ", ".join(lost))
	_open = true
	_chosen = []
	_hold = {}
	_keys = true
	_last = {}
	_over = {}
	_mouse = get_viewport().get_mouse_position()
	_inside = true
	_blind = false
	_asked = 0.0
	_was_usec = Time.get_ticks_usec()
	_fell = {}
	_hit = {}
	_fire = {}
	_gone = {}
	_called = {}
	_look_who_is_here()
	_sleep(false)
	return ""


## The game has its keys, its screen and its fog again at once, because the mod may be gone in the next frame. Only the picture
## glides back to where the player was, unless they click meanwhile, or `at_once`.
func close(at_once := false) -> void:
	if at_once:
		_arrived_back()
	if not _open:
		return
	_open = false
	_sleep(true)
	_drag = {}
	_let_go_of_mouse()
	_picture = {}
	_waits = []
	_here = {}
	var g = mode.field.game()
	if is_instance_valid(g) and is_instance_valid(g.arena):
		_kept = _eye.keep()
		_kept_for = g.arena
	else:
		_kept = {}
		_kept_for = null
	_spare.end()
	_aside.end()
	_left_at = _scripts.aside.looks_now(g).get("at", Vector2.INF)
	if not at_once and not _look.calm and mode.field.is_open() and is_instance_valid(_eye):
		_leaving = _eye
		_leaving.leave(func() -> Dictionary: return _scripts.aside.looks_now(mode.field.game()) if mode.field.is_open() else {}, BACK, _arrived_back)
	else:
		_game_looks()
	for n in ([_marks, _tags, _ghosts] if _leaving != null else [_eye, _marks, _tags, _ghosts]):
		if is_instance_valid(n):
			remove_child(n)
			n.queue_free()
	_eye = null
	_marks = null
	_tags = null
	_ghosts = null
	if _hands_off:
		_take_hands()


func _arrived_back() -> void:
	if not is_instance_valid(_leaving):
		if _leaving != null:
			_land.see_as_before()
		_leaving = null
		return
	_game_looks()
	remove_child(_leaving)
	_leaving.queue_free()
	_leaving = null


func _game_looks() -> void:
	_land.see_as_before()
	var g = mode.field.game()
	if is_instance_valid(g) and is_instance_valid(g.camera) and g.camera.is_inside_tree():
		g.camera.make_current()


# A click counts where the game's own camera has it, so its picture has to be there by then.
func _input(event: InputEvent) -> void:
	if _leaving != null and event is InputEventMouseButton:
		_arrived_back()


## The player is in another window of ours. Keys are the same for all windows of a program, so meanwhile none may count
## here, neither for the game nor for us. Works while they lead their team as well as in here.
func hands_off(on: bool) -> void:
	_hands_off = on
	if on:
		drop()
		_let_go_of_mouse()
		_take_hands()
	else:
		_hands.end()


func _take_hands() -> void:
	if not _open and mode.field.is_open():
		_hands.begin_hands(mode.field)
		set_process(true)


## The battle is gone, or the mod is: whatever is still held goes back.
func let_go() -> void:
	close(true)
	_hands_off = false
	if _hands != null:
		_hands.end()


## What is on the screen now, for the map in the other window: {"at": the middle, "facing", "from": where the camera is}.
## {} without a battle.
func where() -> Dictionary:
	if _open:
		return {"at": _data(_eye.aim()), "facing": _eye.facing(), "from": _data(mode.field.flat(_eye.position))}
	if not mode.field.is_open():
		return {}
	var camera: Camera3D = mode.field.game().camera
	var way := -camera.global_basis.z
	var hit: Vector3 = _land.ground_on_ray(camera.global_position, way)
	if hit == Vector3.INF:
		hit = camera.global_position
	return {"at": _data(mode.field.flat(hit)), "facing": roundi(_land.map_data.degrees(mode.field.flat(way))), "from": _data(mode.field.flat(camera.global_position))}


## Where our signs lie on the screen, for others that want to make way.
func signs_there() -> Array:
	return _tags.taken if _open and _tags != null else []


func hear(message: Dictionary) -> void:
	if message.get("m") == "hands":
		return hands_off(message.get("on", true) != true)
	if not _open:
		# The player leads their team, and a click on the map in the other window shows them the spot.
		if message.get("m") == "go" and mode.field.is_open() and missing().is_empty():
			var spot := _where_to(message)
			if spot != Vector2.INF:
				mode.field.game().look_at_ground(Vector3(spot.x, _land.ground_at(spot), spot.y))
		return
	match message.get("m"):
		"picture":
			_picture = message.picture
			_symbols.sides = sides_from(_picture)
			_singles.clear()
			_still = []
			if message.get("anew", true):
				_look_who_is_here()
		"chosen":
			_chosen = message.get("who", []).duplicate()
		"waits":
			_waits = message.get("of", []).map(func(w: Dictionary) -> Dictionary: return w.action)
		"spots":
			_spots = message.get("of", [])
		"hold":
			drop()
			_hold = message if message.get("action") is Dictionary and not message.action.is_empty() else {}
			_fits = {}
			_asked = 0.0
		"keys":
			_keys = message.get("on", true) == true
		"go":
			_go(message, message.get("who") != null and message.who == _went.who and Time.get_ticks_msec() - _went.when < TWICE)
			_went = {"who": message.get("who"), "when": Time.get_ticks_msec()}
		"drop":
			drop()
		"glance":
			if _eye.is_from_above():
				_eye.tilt(-40.0)
			else:
				_eye.from_above()


## Breaks off what the hand is in the middle of. False if there was nothing.
func drop() -> bool:
	if _drag.is_empty():
		return false
	var was := _drag
	_drag = {}
	_tags.frame = Rect2()
	if was.what in ["move", "turn"] and was.moved:
		said.emit({"m": "dragged", "who": _chosen.duplicate(), "done": true, "cancel": true})
	return was.moved


func _where_to(message: Dictionary) -> Vector2:
	var who = message.get("who")
	if who is String or who is Array:
		if not _open:
			_look_who_is_here()
		var units := _things([who] if who is String else who)
		return mode.field.flat(mode.field.average(units)) if not units.is_empty() else Vector2.INF
	return _land.map_data.point(message.at) if _land.map_data.is_point(message.get("at")) else Vector2.INF


func _go(message: Dictionary, again := false) -> void:
	var at := _where_to(message)
	if at == Vector2.INF:
		return
	var who = [message.who] if message.get("who") is String else message.get("who")
	_eye.go(at, clampf(_eye.distance(), 25.0, 120.0), _look.calm)
	if (again or message.get("stay", false) == true) and who is Array:
		_eye.stay(func() -> Vector3:
			var units := _things(who)
			return mode.field.average(units) if not units.is_empty() else Vector3.INF)


# --- Every frame -------------------------------------------------------------------------------

func _process(_seconds: float) -> void:
	if not _open:
		# Only the hands are held. They must never stay so for the menu.
		if not mode.field.is_open():
			_hands.end()
			set_process(false)
		return
	if not mode.field.is_open():
		return            # the mode notices in the same frame and closes
	# The camera moves in real seconds, also in a pause and in slow motion.
	var now := Time.get_ticks_usec()
	var seconds := (now - _was_usec) / 1000000.0
	_was_usec = now
	if not _eye.current:
		_eye.make_current()
	_aside.keep(seconds)
	_look_at_some(seconds)
	var free: bool = _keys and not _hands_off and get_viewport().gui_get_focus_owner() == null
	if free:
		_eye.hold_keys(seconds)
	else:
		_eye.fly(seconds, [], false)
	# The game draws shots and hits only where its own camera sees them. So that one looks wider than ours. It turns with ours,
	# because the game's ears hang on it, and what is on the left has to be heard there.
	# Beyond 80 it leaves out the small things in trenches, so it stays below while one is near enough to see them.
	var away: float = _eye.distance()
	_land.follow(_eye.aim(), clampf(away * 1.4, 30.0, 78.0 if away < 70.0 else 170.0), rad_to_deg(_eye.rotation.y))
	_land.see_from(_eye.global_position, 2.0 * tan(deg_to_rad(_eye.fov * 0.5)), -rad_to_deg(_eye.global_rotation.x))
	_spare.fewer = _spare.Fewer.MANY if mode.settings != null and mode.settings.value("eye_fewer") == true else _spare.Fewer.NONE
	_spare.look()
	if _blind:
		_mouse = get_viewport().get_visible_rect().get_center()
	_inside = _blind or _inside and (not _drag.is_empty() or get_viewport().gui_get_hovered_control() == null)
	_tags.middle = _mouse if _blind else Vector2.INF
	_asked -= seconds
	if _asked <= 0.0:
		_asked = ASK
		_see()
	_draw()


# --- What is under the pointer -----------------------------------------------------------------

func _see() -> void:
	if not _turn.is_empty() and _turn.far > CLICK:
		return
	var from := _eye.project_ray_origin(_mouse)
	var way := _eye.project_ray_normal(_mouse)
	_at = _ground(_mouse) if _inside else Vector2.INF
	_over = _thing_on(from, way) if _inside and _drag.is_empty() else {}
	var message := {"m": "pointed", "at": _data(_at)}
	if not _over.is_empty():
		message.merge(_names(_over))
	if _at != Vector2.INF:
		if _over.is_empty() and not _land.house_at(_at).is_empty():
			message["house"] = true
		if _in_hand().get("a", "") in ["place", "put", "copy"] or _drag.get("what", "") == "move":
			message["seen"] = _would_be_seen(_at, _side_in_hand())
		if _in_hand().get("a", "") == "place" and _drag.is_empty() and mode.units != null and mode.units.has_method("fits") and not _hold.has("good"):
			var fits = mode.units.fits(_hold.action.get("units", []), str(_hold.action.get("side", "")), _data(_at))
			_fits = fits if fits is Dictionary else {}
	if message != _last:
		_last = message
		message = message.duplicate()
		message["spot"] = [roundi(_mouse.x), roundi(_mouse.y)]
		said.emit(message)


func _ground(spot: Vector2) -> Vector2:
	var hit: Vector3 = _land.ground_on_ray(_eye.project_ray_origin(spot), _eye.project_ray_normal(spot))
	if hit == Vector3.INF:
		return Vector2.INF
	# Far behind the edge there is nothing, and near the horizon a pixel is half a map.
	return Vector2(hit.x, hit.z) if maxf(absf(hit.x), absf(hit.z)) <= _eye.half else Vector2.INF


func _data(p: Vector2) -> Variant:
	return _land.map_data.to_data(p) if p != Vector2.INF else null


# Signs come first, because they lie on top. Then whoever the ray passes closest to.
func _thing_on(from: Vector3, way: Vector3) -> Dictionary:
	var sign_: String = _tags.at(_mouse)
	if sign_ != "":
		return {"who": sign_}
	var best := INF
	var found = null
	for u in _all_units():
		var hull: bool = not mode.field.is_man(u)
		var to: Vector3 = u.global_position + Vector3.UP * (1.2 if hull else 0.9) - from
		var along := to.dot(way)
		if along <= 0.5:
			continue
		var off := (to - way * along).length() / ((2.6 if hull else 0.6) + along * 0.012)
		# Of several in one line, the nearest. Of two beside each other, the one that is met better.
		if off < 1.0 and along * (1.0 + off * 0.2) < best:
			best = along * (1.0 + off * 0.2)
			found = u
	return {"who": _group_of(found), "node": found} if found != null else {}


# Everybody who stands on the field and can be seen there.
func _all_units() -> Array:
	var g: Node = mode.field.game()
	var out := []
	for m in g.soldiers:
		if is_instance_valid(m) and m.visible and not m.dead and not is_instance_valid(m.carrier):
			out.append(m)
	for v in g.vehicles:
		if is_instance_valid(v) and v.visible and not v.dead:
			out.append(v)
	return out


func _group_of(u) -> String:
	return str(u.get_meta(&"scenario_group", ""))


func _names(over: Dictionary) -> Dictionary:
	if over.has("node") and is_instance_valid(over.node) and mode.units != null and mode.units.has_method("names_of"):
		var names = mode.units.names_of(over.node)
		if names is Array and names.size() == 2:
			return {"who": names[0], "man": names[1]}
	return {"who": over.who} if over.get("who", "") != "" else {}


func _look_who_is_here() -> void:
	_to_look_at = []
	_here_old = 0.0
	_signs_now = []
	var before := _here
	_here = {}
	_look_at(mode.battle.scenario().get("groups", {}).keys(), before)


# With hundreds of men a look at all of them would be felt, so each frame takes a few groups. A round lasts HERE.
func _look_at_some(seconds: float) -> void:
	_here_old += seconds
	var all: Dictionary = mode.battle.scenario().get("groups", {})
	if _to_look_at.is_empty():
		if _here_old <= HERE:
			return
		_here_old = 0.0
		_to_look_at = all.keys()
	var few := _to_look_at.slice(-ceili(all.size() * seconds / HERE))
	_to_look_at.resize(_to_look_at.size() - few.size())
	_look_at(few.filter(func(n: String) -> bool: return all.has(n)), _here)
	if _to_look_at.is_empty():
		for n in _here.keys():
			if not all.has(n):
				_here.erase(n)
		_signs_now = []


func _look_at(groups: Array, before: Dictionary) -> void:
	for n in groups:
		var g: Dictionary = mode.battle.group_of(n)
		var units := []
		var men := 0
		var alive := 0               # also those who sit in a vehicle
		var at := Vector3.ZERO
		for u in g.get("men", []):
			if is_instance_valid(u) and not u.dead:
				alive += 1
			if is_instance_valid(u) and not u.dead and not is_instance_valid(u.carrier) and not u.is_queued_for_deletion():
				units.append(u)
				at += u.global_position
		men = units.size()
		# One man is enough, and they are asked no further then.
		if units.any(func(u) -> bool: return u.has_method(&"under_fire") and u.under_fire()):
			_fire[n] = Time.get_ticks_msec()
		for v in g.get("vehicles", []):
			if is_instance_valid(v) and not v.dead and not v.is_queued_for_deletion():
				units.append(v)
				alive += 1
				at += v.global_position
		# Whom the host takes away is taken off what it began with as well, so that isn't a loss.
		var began := int(g.get("men_at_start", 0)) + int(g.get("vehicles_at_start", 0))
		if began - alive > _fell.get(n, began - alive):
			_hit[n] = Time.get_ticks_msec()
			if alive == 0 and before.has(n):
				_gone[n] = before[n].at
		_fell[n] = began - alive
		if alive > 0:
			_gone.erase(n)
		if not units.is_empty():
			_here[n] = {"units": units, "men": men, "at": at / units.size(), "left": clampf(float(alive) / began, 0.0, 1.0) if began > 0 else 1.0}
		else:
			_here.erase(n)


## The men and vehicles behind names, dead ones left out.
func _things(who: Array) -> Array:
	var out := []
	for n in who:
		if _here.has(n):
			out.append_array(_here[n].units.filter(func(u): return is_instance_valid(u)))
		elif str(n).begins_with("#") and mode.units != null and mode.units.has_method("things"):
			# Finding one by number means looking through everybody, so it is kept.
			if not _singles.has(n):
				_singles[n] = mode.units.things([n])
			out.append_array(mode.field.there(_singles[n]).filter(func(u): return not u.dead))
	return out


# The action in hand, or {}.
func _in_hand() -> Dictionary:
	return _hold.get("action", {})


func _side_in_hand() -> String:
	if _in_hand().has("side"):
		return str(_in_hand().side)
	for n in (_in_hand().get("who", []) if not _hold.is_empty() else _chosen):
		var g: Dictionary = mode.battle.group_of(str(n))
		if g.has("side"):
			return str(g.side)
	return ""


## The sides, one's own first, so that it is blue here as in the panel. Without a team it's the first that somebody plays:
## the same answer as `own_side` in screens/gods_eye/kit.gd, and a test compares them.
static func sides_from(picture: Dictionary) -> Array:
	var all: Array = picture.get("sides", {}).keys()
	var own := str(picture.get("own_side", ""))
	if not own in all:
		for s in picture.get("seats", {}).values():
			if s.get("here", true) and s.get("side", "") in all:
				own = s.side
				break
	return ([own] if own in all else []) + all.filter(func(s) -> bool: return s != own)


# Would a player of another side see something appear there?
func _would_be_seen(at: Vector2, side: String) -> bool:
	if _picture.get("alone", true):
		return false
	var sides: Dictionary = mode.battle.scenario().get("sides", {})
	var teams: Dictionary = mode.battle.teams_of(sides)
	var led := []
	for n in sides:
		if n != side and sides[n].get("led_by") == "players":
			led.append(teams[n])
	if led.is_empty():
		return false
	for u in _all_units():
		var near: float = NEAR if mode.field.is_man(u) else NEAR_HULL
		if u.team in led and mode.field.flat(u.global_position).distance_squared_to(at) < near * near:
			return true
	return false


# --- The hand ----------------------------------------------------------------------------------

func _notification(what: int) -> void:
	# Somebody switched to another window with a button held: it will never be let go here.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and _open:
		drop()
		_let_go_of_mouse()


func _let_go_of_mouse() -> void:
	if not _turn.is_empty():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_turn = {}
	_pull = Vector2.INF


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_blind = false
	if event is InputEventMouseMotion:
		_inside = true
		if not _turn.is_empty():
			_turn.far += event.relative.length()
			if _turn.far > CLICK:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				if event.alt_pressed:
					_eye.around(event.relative)
				else:
					_eye.turn(event.relative)
		else:
			_mouse = event.position
			if _pull != Vector2.INF:
				_eye.pull(_pull, _mouse)
				_pull = _mouse
			_move()
	elif event is InputEventMouseButton:
		if _turn.is_empty():
			_mouse = event.position
		_inside = true
		_button(event)
	elif event is InputEventKey and _keys and event.pressed and not event.echo and event.keycode == KEY_B and event.get_modifiers_mask() == 0:
		if not to_the_fight():
			return
	elif event is InputEventKey and _keys and _eye.is_mine(event):
		_blind = _blind or event.pressed and not _inside
	else:
		return
	get_viewport().set_input_as_handled()


func _button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var hit: Vector3 = _land.ground_on_ray(_eye.project_ray_origin(_mouse), _eye.project_ray_normal(_mouse))
				if hit == Vector3.INF or hit.distance_to(_eye.position) > 600.0:
					hit = _eye.position + _eye.project_ray_normal(_mouse) * 60.0
				_eye.nearer(hit, 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
		MOUSE_BUTTON_MIDDLE:
			_pull = _mouse if event.pressed else Vector2.INF
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_turn = {"far": 0.0}
				return
			var clicked: bool = _turn.get("far", INF) <= CLICK
			_let_go_of_mouse()
			if clicked and not drop():
				_see()
				_click(event, "right")
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_see()
				_press(event)
			elif not _drag.is_empty():
				_release(event)


func _go_to_group(n: String) -> void:
	_go({"who": n} if _here.has(n) else {"at": _data(mode.field.flat(_gone.get(n, Vector3.ZERO)))})


## Where somebody has just been lost. Again and again, it goes through the others.
func to_the_fight() -> bool:
	var now := Time.get_ticks_msec()
	# Where somebody fell just now counts more than where shots fall, but a loss of long ago doesn't.
	var last := _fire.duplicate()
	for n in _hit:
		last[n] = maxi(last.get(n, 0), _hit[n] + (RECENT if now - _hit[n] < RECENT else 0))
	var there: Array = last.keys().filter(func(n: String) -> bool: return _here.has(n) or _gone.has(n))
	if there.is_empty():
		return false
	there.sort_custom(func(a: String, b: String) -> bool: return last[a] > last[b])
	there = there.filter(func(n: String) -> bool: return n == there[0] or now - last[n] < RECENT)
	var next: int = (there.find(_fight.who) + 1) % there.size() if now - _fight.when < AGAIN else 0
	_fight = {"who": there[next], "when": now}
	_go_to_group(there[next])
	return true


func _press(event: InputEventMouseButton) -> void:
	var far: String = _tags.away_at(_mouse)
	if far != "":
		_fight = {"who": far, "when": Time.get_ticks_msec()}
		_go_to_group(far)
		return
	_drag = {"what": "frame", "from": _mouse, "at": _at, "moved": false, "double": event.double_click, "over": _over}
	if not _hold.is_empty():
		_drag.what = "aim"
		return
	var handle := _handle()
	if handle != Vector2.INF and _mouse.distance_to(_eye.unproject_position(_marks.on_ground(handle))) < 14.0:
		_drag.what = "turn"
	elif _at != Vector2.INF and _is_chosen(_over):
		_drag.what = "move"


func _is_chosen(over: Dictionary) -> bool:
	if over.is_empty():
		return false
	var names := _names(over)
	return names.get("who", "") in _chosen or names.get("man", "") in _chosen


# The pointer moves with the left button held.
func _move() -> void:
	if _drag.is_empty():
		return
	if not _drag.moved:
		if _mouse.distance_to(_drag.from) <= CLICK:
			return
		_drag.moved = true
	if _drag.what == "frame":
		_tags.frame = Rect2(_drag.from, _mouse - _drag.from).abs()
		return
	var p := _ground(_mouse)
	if p == Vector2.INF:
		return
	_drag["to"] = p
	match _drag.what:
		"aim":
			if _drag.at != Vector2.INF and p.distance_to(_drag.at) > maxf(PULL, _pixels(_drag.at, 14.0)):
				_drag["facing"] = roundi(_land.map_data.degrees(p - _drag.at))
			else:
				_drag.erase("facing")
		"turn":
			var middle := _middle()
			if p.distance_to(middle) > 0.5:
				var facing := roundi(_land.map_data.degrees(p - middle))
				if facing != _drag.get("facing"):
					_drag["facing"] = facing
					said.emit({"m": "dragged", "who": _chosen.duplicate(), "facing": facing, "done": false})
		"move":
			if Time.get_ticks_msec() - int(_drag.get("told", 0)) > 100:
				_drag["told"] = Time.get_ticks_msec()
				said.emit({"m": "dragged", "who": _chosen.duplicate(), "at": _data(_goal()), "done": false})


# Where the middle of what is being moved would come.
func _goal() -> Vector2:
	var most: float = _eye.half
	return (_middle() + _drag.to - _drag.at).clamp(Vector2(-most, -most), Vector2(most, most)) if _drag.has("to") else _middle()


func _release(event: InputEventMouseButton) -> void:
	_move()
	var was := _drag
	if was.moved and was.what == "move" and was.has("to"):
		said.emit({"m": "dragged", "who": _chosen.duplicate(), "at": _data(_goal()), "done": true})
	_drag = {}
	_tags.frame = Rect2()
	if was.what == "aim":
		if was.at != Vector2.INF:
			_click(event, "left", was)
	elif not was.moved:
		_click(event, "left", was)
	elif was.what == "frame":
		_boxed(Rect2(was.from, _mouse - was.from).abs(), event)
	elif was.what == "turn" and was.has("facing"):
		said.emit({"m": "dragged", "who": _chosen.duplicate(), "facing": was.facing, "done": true})


func _click(event: InputEventMouseButton, button: String, was := {}) -> void:
	var message := {"m": "clicked", "at": _data(was.get("at", _at)), "button": button, "shift": event.shift_pressed,
		"ctrl": event.ctrl_pressed or event.meta_pressed, "alt": event.alt_pressed, "double": was.get("double", false)}
	message.merge(_names(was.get("over", _over)))
	if was.has("facing"):
		message["facing"] = was.facing
	if message.at != null or message.has("who"):
		if button == "right" and not _chosen.is_empty() and was.get("at", _at) != Vector2.INF:
			_echo = {"at": was.get("at", _at), "when": Time.get_ticks_msec()}
		said.emit(message)


# Everybody inside of the frame. A sign inside counts for its group.
func _boxed(frame: Rect2, event: InputEventMouseButton) -> void:
	var who := {}
	for u in _all_units():
		var at: Vector3 = u.global_position + Vector3.UP
		if _eye.is_position_behind(at) or not frame.has_point(_eye.unproject_position(at)):
			continue
		var names := _names({"who": _group_of(u), "node": u})
		var n: String = names.get("man" if event.alt_pressed else "who", names.get("who", ""))
		if n != "":
			who[n] = true
	if not event.alt_pressed:
		for n in _tags.inside(frame):
			who[n] = true
	said.emit({"m": "boxed", "who": who.keys(), "shift": event.shift_pressed, "ctrl": event.ctrl_pressed or event.meta_pressed, "alt": event.alt_pressed})


# --- Drawing -----------------------------------------------------------------------------------

func _pixels(at: Vector2, n: float) -> float:
	return n * _marks.pixel(_marks.on_ground(at))


func _middle(units := _things(_chosen)) -> Vector2:
	return mode.field.flat(mode.field.average(units)) if not units.is_empty() else Vector2.INF


# The round handle beside what is chosen, by which it is turned.
func _handle(units := _things(_chosen)) -> Vector2:
	if _chosen.is_empty() or not _hold.is_empty():
		return Vector2.INF
	var middle := _middle(units)
	if middle == Vector2.INF:
		return middle
	var facing: float = _drag.facing if _drag.get("what", "") == "turn" and _drag.has("facing") else _facing_of(units)
	return middle + _land.map_data.direction(facing) * maxf(6.0, _pixels(middle, 60.0))


func _facing_of(units: Array) -> float:
	var way := Vector2.ZERO
	for u in units:
		way += mode.field.flat(-u.global_basis.z)
	return _land.map_data.degrees(way) if way.length() > 0.01 else 0.0


func _draw() -> void:
	_marks.wipe()
	_shadow = {"team": 0, "men": [], "hulls": [], "good": true}
	var rings := []
	var chosen := _things(_chosen)
	for u in chosen:
		rings.append([u.global_position, _wide(u), CHOSEN])
	if _over.has("node") and not is_instance_valid(_over.node):
		_over = {}                       # gone since we last looked
	if _drag.is_empty() and not _is_chosen(_over):
		for u in ([_over.node] if _over.has("node") and _group_of(_over.node) == "" else _things([_over.who]) if _over.get("who", "") != "" else []):
			if is_instance_valid(u):
				rings.append([u.global_position, _wide(u), OVER])
	# The signs, the places and the ways only change with the camera, or when everybody was looked at anew.
	var who := [_chosen.duplicate(), _over.get("who", "")]
	if _signs_now.is_empty() or _signs_for != who:
		_signs_now = _signs()
		_signs_for = who
		_still = []
	var sight := [_eye.global_transform, _eye.fov, get_viewport().get_visible_rect().size, _spots]
	if _still != sight:
		_still = sight
		_marks.keep(_draw_still)
	if _drag.get("what", "") == "move" and _drag.moved and not chosen.is_empty():
		var by := _goal() - _middle()
		for u in chosen:
			rings.append([_marks.on_ground(mode.field.flat(u.global_position) + by), _wide(u), NEW])
			_shadow_of(u, rings[-1][0])
		_marks.arrow(PackedVector2Array([_middle(), _goal()]), NEW)
	elif not chosen.is_empty():
		var handle := _handle(chosen)
		if handle != Vector2.INF:
			_marks.line([_middle(chosen), handle], CHOSEN, 1.5)
			_marks.knob(handle, 11.0, CHOSEN)
	# The answer to a right click comes at once, also in a pause, when nobody moves yet.
	if not _echo.is_empty():
		var gone: float = (Time.get_ticks_msec() - _echo.when) / float(ECHO)
		if gone >= 1.0:
			_echo = {}
		else:
			var wide: float = _pixels(_echo.at, 22.0)
			_marks.ring(_echo.at, wide * (0.75 if _look.calm else 1.0 - gone * 0.7), Color(NEW, 1.0 - gone * gone), 3.0)
			_marks.ring(_echo.at, wide * 0.15, Color(NEW, 1.0 - gone * gone), 3.0)
	for action in _waits:
		_draw_waiting(action, rings)
	_draw_hand(rings)
	_ghosts.put(_shadow.team, _shadow.men, _shadow.hulls, _shadow.good)
	_marks.rings(rings)
	_marks.show_all()
	_tags.quiet = _hold.is_empty() and not _eye.is_on_the_way()
	_tags.put(_signs_now, _words)


func _draw_still() -> void:
	# Also the way of the group under the pointer, so that one look at an enemy tells where it is going.
	for n in _chosen + ([_over.who] if _over.get("who", "") != "" and not _over.who in _chosen else []):
		if _picture.get("groups", {}).has(n):
			_way_of(n, _picture.groups[n])
	_words = _draw_places()


# Where somebody who is there already would stand.
func _shadow_of(u, there: Vector3) -> void:
	_shadow.team = u.team
	if mode.field.is_man(u):
		_shadow.men.append([there, -u.global_basis.z])
	else:
		_shadow.hulls.append([u.kind, u.team, there, u.global_basis.orthonormalized()])


func _wide(u) -> float:
	return MAN if mode.field.is_man(u) else HULL


# Where a group is going, one leg after the other.
func _way_of(n: String, g: Dictionary) -> void:
	if not _here.has(n) and not g.get("at") is Array:
		return
	# The list of groups comes a few times a second, and they walk on meanwhile.
	var from: Vector2 = mode.field.flat(_here[n].at) if _here.has(n) else _land.map_data.point(g.at)
	if g.get("aim") is Array and g.aim.size() == 2:       # where the AI of its side sends it
		_marks.arrow(PackedVector2Array([from, _land.map_data.point(g.aim)]), FIGHTS, 2.0)
	var orders: Array = [g.get("order", {})] + (g.queue if g.get("queue") is Array else [])
	for o in orders:
		if not o is Dictionary:
			continue
		var points := _points_of(o)
		if points.is_empty():
			continue
		var line := PackedVector2Array([from]) + points
		var colour := FIGHTS if str(o.get("do", "")) in ["attack", "assault", "storm", "search"] else GOES
		_marks.arrow(line, colour, 2.0)
		from = line[-1]


func _points_of(o: Dictionary) -> PackedVector2Array:
	var data = _land.map_data
	for key in ["at", "place", "along", "vehicle"]:
		var to = o.get(key)
		if data.is_point(to):
			return PackedVector2Array([data.point(to)])
		if not to is String:
			continue
		if _picture.get("places", {}).get(to) is Dictionary:
			var all: PackedVector2Array = data.points_of("places", _picture.places[to])
			if key == "along" or all.size() < 2:
				return all
			return PackedVector2Array([data.middle_of("places", _picture.places[to])])
		if _picture.get("groups", {}).get(to) is Dictionary and data.is_point(_picture.groups[to].get("at")):
			return PackedVector2Array([mode.field.flat(_here[to].at) if _here.has(to) else data.point(_picture.groups[to].at)])
	return PackedVector2Array()


# What somebody asked the battle for and it hasn't said yet. Pale and without a body, because it isn't there.
func _draw_waiting(action: Dictionary, rings: Array) -> void:
	if not _land.map_data.is_point(action.get("at")):
		return
	var at: Vector2 = _land.map_data.point(action.at)
	match action.get("a"):
		"place", "arrive":
			var facing = action.get("facing")
			var turned := deg_to_rad(float(facing)) if facing is float or facing is int else 0.0
			for spot in _ghosts.formation(action.get("units", []), mode.words_list.get("units", {}), mode.unit_types()):
				rings.append([_marks.on_ground(at + spot[0].rotated(turned)), spot[1], WAITS])
		"put", "copy":
			var units := _things(action.get("who", []))
			var middle := _middle(units)
			for u in units:
				rings.append([_marks.on_ground(at + mode.field.flat(u.global_position) - middle), _wide(u), WAITS])
		"order":
			_marks.ring(at, _pixels(at, 12.0), WAITS, 2.0)


# What the pointer carries: rings for the men, a circle for an area, an arrow for where it looks.
func _draw_hand(rings: Array) -> void:
	var at: Vector2 = _drag.at if _drag.get("what", "") == "aim" else _at
	if _hold.is_empty() or at == Vector2.INF or not (_inside or not _drag.is_empty()):
		_tags.hint(_mouse, "")
		return
	var good: bool = _hold.get("good", _fits.get("ok", true)) == true
	var why := str(_hold.get("why", _fits.get("why", "")))
	var colour := BAD if not good else WAITS if _fits.get("asks", false) else NEW
	var action := _in_hand()
	var facing = _drag.get("facing", action.get("facing"))
	var turned := deg_to_rad(float(facing)) if facing is float or facing is int else 0.0
	var wide := 0.0
	_shadow.good = good
	if action.get("a") == "place":
		_shadow.team = mode.battle._teams.get(_side_in_hand(), 0)
		var ahead: Vector2 = Vector2(0, -1).rotated(turned)
		for spot in _ghosts.formation(action.get("units", []), mode.words_list.get("units", {}), mode.unit_types()):
			rings.append([_marks.on_ground(at + spot[0].rotated(turned)), spot[1], colour])
			wide = maxf(wide, spot[0].length())
			if spot.size() > 2:
				_shadow.hulls.append([mode.field.hull_number(_shadow.team, spot[2], spot[3]), _shadow.team, rings[-1][0], Basis(Vector3.UP, -turned)])
			else:
				_shadow.men.append([rings[-1][0], Vector3(ahead.x, 0.0, ahead.y)])
	elif action.get("a") in ["copy", "put"]:
		var units := _things(action.get("who", []))
		var middle: Vector2 = mode.field.flat(mode.field.average(units)) if not units.is_empty() else Vector2.ZERO
		for u in units:
			rings.append([_marks.on_ground(at + mode.field.flat(u.global_position) - middle), _wide(u), colour])
			_shadow_of(u, rings[-1][0])
	else:
		_marks.knob(at, 9.0, colour)
	var radius = _hold.get("radius", 0.0)
	if (radius is float or radius is int) and radius > 0.0:
		_marks.ring(at, minf(float(radius), 1000.0), colour)
	if facing is float or facing is int:
		_marks.arrow(PackedVector2Array([at, at + _land.map_data.direction(facing) * maxf(wide + 5.0, _pixels(at, 55.0))]), colour)
	var text := str(_hold.get("text", ""))
	var note := str(_fits.get("note", ""))
	_tags.hint(_mouse, why if not good and why != "" else (text + ". " + note if text != "" and note != "" else text + note), not good)


func _own(unit: String) -> Dictionary:
	return mode.unit_types().get(unit.get_slice(":", 0), {})


# The Box's own kind of unit behind a scenario's own type.
func _kind(unit: String) -> String:
	var own := _own(unit)
	return str(own.get("from", unit)).get_slice(":", 0)


# The places of the scenario, faintly, and their names.
func _draw_places() -> Array:
	var words := []
	for n in _picture.get("places", {}):
		var e = _picture.places[n]
		# `says` comes for places that the host made with a trigger. Empty: nothing waits for it any more.
		if not e is Dictionary or words.size() >= MOST_PLACES or e.get("says") == "":
			continue
		var points: PackedVector2Array = _land.map_data.points_of("places", e)
		if points.is_empty():
			continue
		var middle: Vector3 = _marks.on_ground(_land.map_data.middle_of("places", e))
		if _eye.is_position_behind(middle) and points.size() < 2:
			continue
		if points.size() > 1:
			_marks.line(points, PLACE, 1.5, _land.map_data.shape_of("places", e) == "area")
		elif e.get("radius") is float or e.get("radius") is int:
			_marks.ring(points[0], float(e.radius), PLACE, 1.5)
		var name_ := str(mode.battle.words(e.get("name", ""))) if e.has("name") else str(e.get("says", str(n).capitalize()))
		words.append({"at": middle, "text": name_})
	for s in _spots:
		var at := Vector2(s.at[0], s.at[1])
		_marks.ring(at, s.radius, NEW, 2.0)
		words.append({"at": _marks.on_ground(at), "text": s.says})
	# Where a player who calls the host was looking. It comes from their computer, so its shape is looked at once more.
	var calls = _picture.get("others", {}).get("calls") if _picture.get("others") is Dictionary else null
	for c in calls if calls is Array else []:
		if c is Dictionary and _land.map_data.is_point(c.get("at")):
			var at: Vector2 = _land.map_data.point(c.at)
			_marks.ring(at, _pixels(at, 26.0), NEW, 3.0)
			words.append({"at": _marks.on_ground(at), "text": _look.plain(c.get("name", ""), 32)})
	return words


func _signs() -> Array:
	var out := []
	var scenario: Dictionary = mode.battle.scenario()
	var now := Time.get_ticks_msec()
	for n in _here.keys() + _gone.keys().filter(func(x: String) -> bool: return now - _hit.get(x, -HIT) < HIT and scenario.groups.has(x)):
		var g: Dictionary = mode.battle.group_of(n)
		var e: Dictionary = scenario.groups.get(n, {})
		var list: Array = e.get("units", [])
		var gone: bool = not _here.has(n)
		var men: int = 0 if gone else _here[n].men
		var at: Vector3 = (_gone[n] if gone else _here[n].at) + Vector3.UP * 2.2
		out.append({"id": n, "at": at, "below": str(men) if men > 0 or gone else "", "gone": gone, "pale": gone, "chosen": n in _chosen, "over": _over.get("who", "") == n,
			"left": 0.0 if gone else _here[n].left, "hit": now - _hit.get(n, -HIT) < HIT, "fire": now - _fire.get(n, -FIRE) < FIRE, "text": _name_of(n, e),
			"entry": {"side": g.get("side", ""), "kind": _kind(str(list[0])) if not list.is_empty() else "", "star": not e.get("people", []).is_empty()}})
	return out


# The same name as in the lists and messages, with its number: "Machine gun team 2". It is asked for in every frame, and a name
# hardly ever changes, so it's kept for a second.
func _name_of(n: String, e: Dictionary) -> String:
	var now := Time.get_ticks_msec()
	if not _called.has(n) or now > _called[n][1]:
		var units = mode.get("units")
		var says: String = units.called(n) if units != null and units.has_method("called") else ""
		if says == "" and e.has("name"):
			says = str(mode.battle.words(e.name))
		_called[n] = [says if says != "" else _title(e.get("units", [])), now + 1000 + randi() % 200]
	return _called[n][0]

var _called := {}                 # group -> [its name, until when it is kept]


# What a group without a name is called: after its first unit.
func _title(units: Array) -> String:
	if units.is_empty() or not units[0] is String:
		return ""
	var own := _own(units[0])
	if own.has("name"):
		return str(mode.battle.words(own.name))
	return str(mode.words_list.get("units", {}).get(_kind(units[0]), {}).get("says", _kind(units[0]).capitalize()))


## The sides of the battle, that of whoever sits here first: the first one gets our own colour. Without a team it is the first
## one that people lead, as in the panels (kit.gd, own_side).
func _own_first() -> Array:
	var s: Dictionary = mode.battle.scenario()
	var all: Array = s.get("sides", {}).keys()
	var own := str(mode.own_side.call())
	if own == "":
		for seat in s.get("seats", {}).values():
			if str(seat.get("side", "")) in all:
				own = str(seat.side)
				break
	return [own] + all.filter(func(n) -> bool: return str(n) != own) if own in all else all
