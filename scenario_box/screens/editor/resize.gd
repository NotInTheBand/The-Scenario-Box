extends RefCounted
## Gives the open map another size: any width, also one that no map of Defilade has. Everything stays where it is. A larger map
## gets empty land all around, or land that `edit/own_land.gd` makes for it. All of it is one step that can be taken back.

const MAY_LEAVE := ["country.roads", "country.rivers", "country.woods", "country.fields"]
const CUT_AT := 100.0            # metres past the edge, so that nothing is seen to end

var window: CanvasLayer
var fills := true                # new land gets woods, towns and roads


func say(key: String, with := {}) -> String:
	return window.desk.say("size." + key, with)


## In metres from edge to edge. 0 if nobody knows.
func now() -> int:
	var map: Dictionary = window.desk.edits.scenario.map
	var across: int = window.desk.map_data.across_of(map)
	return across if across > 0 else roundi(window.desk.map_data.half_of(map, window.desk.survey) * 2.0)


func ask() -> void:
	if not window.can_resize():
		return
	var parts: RefCounted = window.parts
	var look: RefCounted = window.look
	var limits := {"least": int(window.desk.map_data.w.across.least), "most": int(window.desk.map_data.w.across.most)}
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(say("title"), say("text", limits))
	var field: LineEdit = parts.field(str(now()), Callable(), "", 12)
	all.add_child(parts.pair(say("across"), field, "m"))
	var fill: Button = parts.check(say("fill"), fills, func(on: bool) -> void: fills = on)
	all.add_child(fill)
	var note: Label = look.paragraph("", 4, 14, look.SOFT)
	note.custom_minimum_size.y = look.px(58)
	all.add_child(note)
	var tell := func() -> void:
		var asked: int = window.desk.map_data.metres_from(field.text)
		var fits: bool = asked == window.desk.map_data.size_in_range(asked)
		fill.disabled = asked <= now() + 7
		note.text = window.desk.size_advice(asked) if fits else say("range", limits)
		note.add_theme_color_override("font_color", look.SOFT if fits else look.WARN)
	field.text_changed.connect(func(_t: String) -> void: tell.call())
	tell.call()
	var take := func() -> void:
		var asked: int = window.desk.map_data.metres_from(field.text)
		if asked != window.desk.map_data.size_in_range(asked):
			field.grab_focus()
			return
		window._drop_sheet()
		put(asked, fills)
	field.text_submitted.connect(func(_t: String) -> void: take.call())
	var row: HBoxContainer = look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(parts.button(window.desk.say("pick.cancel"), window._drop_sheet))
	row.add_child(parts.main_button(say("go"), take))
	all.add_child(row)
	field.grab_focus()
	field.select_all()


## The new size, and land for what is new.
func put(across: int, with_land: bool) -> void:
	var desk: RefCounted = window.desk
	var edits: RefCounted = desk.edits
	var before: float = desk.map_data.half_of(edits.scenario.map, desk.survey)
	var of_code: float = desk.map_data.half_of({"code": edits.scenario.map.get("code")})
	if across == now():
		return
	edits.begin(say("step"))
	edits.set_part(["map", "across"], null if absf(across * 0.5 - of_code) < 5.0 else across)
	var after: float = desk.map_data.half_of(edits.scenario.map)
	if with_land and after > before + 3.0:
		if desk.code_land.is_empty() and not desk.is_all_drawn():
			window.toast(say("no_land"), 9.0)        # what the code makes isn't known, so ours could lie across it
		else:
			_add_land(before, after)
	var cuts := 0
	if after < before:
		for layer in MAY_LEAVE:
			for id in edits.ids(layer):
				cuts += int(is_too_far(id) and cut(id))
	edits.finish()
	var told := PackedStringArray()
	if cuts > 0:
		told.append(say("cut.one" if cuts == 1 else "cut", {"count": cuts}))
	var out: int = desk.things().filter(func(t: Array) -> bool: return is_out(t, after)).size()
	if out > 0:
		told.append(say("outside.one" if out == 1 else "outside", {"count": out}))
	if not told.is_empty():
		told.append(say("undo"))
		window.toast(" ".join(told), 9.0)


## Does this road, river, wood or field of the maker go on so far outside that the check complains?
func is_too_far(id: String) -> bool:
	var desk: RefCounted = window.desk
	var layer: String = desk.layer_of(id)
	if not layer in MAY_LEAVE or not desk.edits.entry(id) is Dictionary:
		return false
	var room: float = desk.map_data.half_of(desk.edits.scenario.map, desk.survey) + window.checker.PAST_EDGE
	return Array(desk.map_data.points_of(layer, desk.edits.entry(id))).any(func(p: Vector2) -> bool: return maxf(absf(p.x), absf(p.y)) > room)


## Ends it a little past the edge. If it comes back onto the map somewhere else, that part becomes one of its own, and if it never
## touches the map, it goes.
func cut(id: String) -> bool:
	var desk: RefCounted = window.desk
	var edits: RefCounted = desk.edits
	if desk.is_locked(id):
		return false
	var layer: String = desk.layer_of(id)
	var e: Dictionary = edits.entry(id)
	var place := "outline" if e.has("outline") else "points"
	var half: float = desk.map_data.half_of(edits.scenario.map, desk.survey)
	var pieces: Array = window.late.call("edit/own_land.gd").within(desk.map_data.points_of(layer, e), half + CUT_AT, half, place == "outline")
	var under_way: bool = edits.is_under_way()
	if not under_way:
		edits.begin(say("cut_step"))
	if pieces.is_empty():
		edits.remove([id])
	for i in pieces.size():
		var points := Array(pieces[i]).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
		if i == 0:
			edits.change(id, {place: points})
		else:
			edits.add(layer, e.merged({place: points}, true))
	if not under_way:
		edits.finish()
	return true


# Roads and rivers may leave the map.
func is_out(thing: Array, half: float) -> bool:
	if thing[1] in MAY_LEAVE or not thing[2] is Dictionary:
		return false
	var at: Vector2 = window.desk.map_data.middle_of(thing[1], thing[2])
	return maxf(absf(at.x), absf(at.y)) >= half


func _add_land(before: float, after: float) -> void:
	var desk: RefCounted = window.desk
	var map: Dictionary = desk.edits.scenario.map
	var land: RefCounted = window.late.call("edit/own_land.gd").new()
	land.map_data = desk.map_data
	land.checker = window.checker
	# New towns would make the game lay its own land anew, so what is there becomes the maker's first.
	desk.edits.set_part(["map", "country"], land.around(desk.map_data.land(map, {"country": desk.code_land}), map, before, after, hash(str(map.get("code")))))
