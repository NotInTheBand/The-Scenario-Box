extends CanvasLayer
## The editor's window. On the left the layers and what lies in them, in the middle the map or, while walking,
## nothing, so that the built map behind it is seen. On the right the chosen things and what is wrong.
##
## It never calls the game. What it needs from there goes out through `said` and comes back through `hear`,
## with the messages in docs/map.md. Every change goes through `desk.edits`.

signal said(message: Dictionary)
signal closed

const ARROWS := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
const LEFT := 264.0
const RIGHT := 330.0
const GROUPS := {
	"map": [
		["group.upon", ["works", "buildings", "changes", "props", "craters"]],
		["group.land", ["country.towns", "country.roads", "country.rivers", "country.lakes", "country.fords", "country.woods", "country.fields", "country.plateaus", "country.hills", "country.starts"]],
	],
	"mission": [
		["group.upon", ["groups", "areas", "routes"]],
		["group.story", ["triggers", "people", "posts", "talks", "music", "goals", "values", "seats", "unit_types"]],
		["group.around", ["briefing", "endings", "achievements", "difficulty", "limits", "campaign"]],
	],
}
# What the pack's checker says, with the place for a click: "events.alarm" and "do.1.place". What it says about the map is
# left out, because the map check above asks that with the land.
func _mission_found() -> Array:
	var out := []
	for f in files.check_all(desk.edits.scenario).found:
		if f.has("id"):
			continue
		var made: Dictionary = f.duplicate()
		var way: PackedStringArray = str(f.where).replace("[", ".").replace("]", "").split(".")
		if way.size() > 1:
			made["id"] = way[0] + "." + way[1]
			made["spot"] = ".".join(way.slice(2))
		made["raw"] = str(f.text)
		made["text"] = _in_our_words(str(f.text), true)
		out.append(made)
	# What only the editor notices, because the checker doesn't know who stands where on this land.
	for one in _details.mission_details.leavers().slice(0, 4):
		out.append({"level": "warning", "id": one[0], "where": one[0], "spot": "", "raw": mend.THEY_LEAVE, "text": _say("acts.leaves", {"who": ", ".join(one[1].slice(0, 3).map(mission.title))})})
	for id in quick.dead_ends().slice(0, 4):
		out.append({"level": "warning", "id": id, "where": id, "spot": "", "raw": mend.DEAD_END, "text": _say("goal.dead_end", {"who": mission.title("groups." + mission.entry(id).group), "goal": mission.title(id)})})
	return out


# The checker speaks to people who write the file. Here an event is called a trigger, and fields have other names.
## With `names`, what stands in quotes is shown as on the screen, too: "Sergeant Holt" and not "sergeant_holt".
func _in_our_words(text: String, names := false) -> String:
	var better: Array = advice.on(text)
	if not better.is_empty():
		var values: Dictionary = better[1]
		for key in values:
			# Here "a" is a plain word such as "talk", also where a blank has the same name.
			if key == "a" and better[0] in ["gone", "nothing_chosen"]:
				values.a = desk.called("problem_kind." + str(values.a).replace(" ", "_"), values.a)
				continue
			# Several names, as in "place" or "along".
			var pieces: PackedStringArray = values[key].split("\"")
			for i in range(1, pieces.size(), 2):
				pieces[i] = _as_shown(pieces[i])
			values[key] = "".join(pieces) if pieces.size() > 1 else _as_shown(values[key])
		# What is gone has no name any more, only the one in the file.
		if better[0] == "gone":
			values.b = str(values.b).replace("_", " ")
		return _say("problem." + better[0], values)
	# Every second piece stands between quotes, so it is a name.
	var pieces: PackedStringArray = text.split("\"")
	for i in range(0, pieces.size(), 2):
		for pair in [["\\bAn event\\b", "A trigger"], ["\\ban event\\b", "a trigger"], ["\\bevent(s?)\\b", "trigger$1"], ["\\bEvent(s?)\\b", "Trigger$1"],
				["\\bseat(s?)\\b", "role$1"], ["\\bSeat(s?)\\b", "Role$1"]]:
			pieces[i] = RegEx.create_from_string(pair[0]).sub(pieces[i], pair[1], true)
	for i in range(1, pieces.size(), 2) if names else []:
		pieces[i] = _as_shown(pieces[i])
	return "\"".join(pieces)


func _as_shown(name: String) -> String:
	for part in ["people", "groups", "places", "goals", "talks", "events", "values", "posts", "seats", "unit_types", "achievements"]:
		if desk.edits != null and mission.all_of(part).has(name):
			return desk.title_of("%s.%s" % [part, name])
	if desk.edits != null and name in mission.stages():
		return mission.shown("stage", name)
	return _say("field." + name) if look.words.has("map.field." + name) else name


## What a word means, from the list of words that also speaks to people who write the file.
func means(text: String) -> String:
	for pair in [["`([a-z_]+)` is true", true], ["`([a-z_]+)`", false]]:
		var found := RegEx.create_from_string(pair[0])
		var at := found.search(text)
		while at != null:
			var name := at.get_string(1)
			var shown := name if name in ["none", "false", "true", "warned", "gone"] else _as_field(name)
			text = text.substr(0, at.get_start()) + ("“%s”" % shown if not pair[1] else _say("step.is_yes", {"field": shown})) + text.substr(at.get_end())
			at = found.search(text)
	return _in_our_words(text)


func _as_field(name: String) -> String:
	if name in ["music", "repeat", "when"]:
		return {"music": _say("layer.music"), "repeat": _say("trigger.again"), "when": _say("lines.when")}[name]
	for one in ["steps", "conditions"]:
		if mission.words.get(one, {}).get(name, {}).get("menu") is String:
			return mission.words[one][name].menu
	return _say("field." + name) if look.words.has("map.field." + name) else name

## Where to look for something that is no single thing on the left.
const WHERE_ELSE := {"seats": "seats", "posts": "posts", "unit_types": "unit_types", "events": "triggers", "stages": "triggers", "goals": "goals", "people": "people", "talks": "talks", "music": "music", "sounds": "music", "radio": "music", "values": "values", "groups": "groups",
	"briefing": "briefing", "difficulty": "difficulty", "gods_eye": "limits", "endings": "endings", "achievements": "achievements", "lists": "groups"}

const LEVELS := ["error", "warning", "note"]
const MOST_ROWS := 150
const KEEP_EVERY := 20.0
const CHECK_AFTER := 0.35
const SURVEY_AFTER := 0.7
const PIECES := "user://scenario_box/pieces"

var look: RefCounted
var parts: RefCounted
var symbols: RefCounted
var desk: RefCounted
var hand: RefCounted
var files: RefCounted
var first_steps: RefCounted
var by_keys: RefCounted            # what lies over the editor, without a mouse
var aim: RefCounted                # and placing things on the flat map
var quick: RefCounted
var ready_made: RefCounted:
	get:
		if ready_made == null:
			ready_made = _put_in("ready")
		return ready_made
var same_for: RefCounted:
	get:
		if same_for == null:
			same_for = _put_in("same_for")
		return same_for
var last_try: RefCounted:
	get:
		if last_try == null:
			last_try = _put_in("last_try")
		return last_try
var lesson: RefCounted:
	get:
		if lesson == null:
			lesson = _put_in("lesson")
		return lesson
var resize: RefCounted:
	get:
		if resize == null:
			resize = _put_in("resize")
		return resize
var leads: RefCounted
var mend: RefCounted:
	get:
		if mend == null:
			mend = _put_in("mend")
		return mend
var advice: RefCounted
var anything: RefCounted:
	get:
		if anything == null:
			anything = _put_in("anything")
			anything.desk = desk
			anything.mission = mission
		return anything
var place_here: RefCounted:
	get:
		if place_here == null:
			place_here = _put_in("place_here")
			place_here.desk = desk
			place_here.mission = mission
		return place_here
var missions: RefCounted
var carry: RefCounted:
	get:
		if carry == null:
			carry = _put_in("carry")
		return carry
var dry: Control                    # the dry run
var tests: RefCounted
## "New scenario", and putting a mission on its map.
var begin: RefCounted
## The first mission, step by step.
var guided: RefCounted
## The maker's guide (F1).
var handbook: RefCounted:
	get:
		if handbook == null:
			handbook = _put_in("handbook")
			handbook.setup(home)
		return handbook
## Makes the file for others.
var share: RefCounted:
	get:
		if share == null:
			share = _put_in("share")
			share.load_part = load_part
			share.box_version = str(files.words_list.get("box_version", ""))
		return share
## The briefing as players see it.
var seen_by_players: RefCounted:
	get:
		if seen_by_players == null:
			seen_by_players = _put_in("seen_by_players")
			seen_by_players.load_part = load_part
		return seen_by_players
var checker: RefCounted
## What is in the mission, and how it is told.
var mission: RefCounted
var tell: RefCounted
var links: RefCounted
## Reads and writes the mission script.
var script_text: RefCounted:
	get:
		if script_text == null:
			script_text = late.call("format/script.gd").new()
			script_text.setup(files.words_list)
		return script_text
var blank: RefCounted
var listen: Node                    # plays a talk as players see it
var heard: RefCounted               # hands out everything that plays something, see screens/heard.gd
var sound: Node                     # plays a file that the maker wants to hear
var scripts := {}
## Gives a script that isn't loaded with the others, see LATE in editor.gd. The variables above that have a `get` ask for theirs.
var late: Callable
var wanted_late := []               # those that nobody has asked for yet
var load_part: Callable
## Folders of scenarios that can be opened as a copy: the examples.
var examples := []
## The folder of the mod.
var home := ""
## Where something of others lies over the window, as a Rect2, or nothing.
var in_the_way := Callable()
var pieces_folder := PIECES
## The letterbox to an assistant such as Claude. Off until the maker turns it on.
var link: Node
var make_link: Callable
var helper_name := "Claude"

var view: Control
var field_view: Control         # the same for the walk view, see _show_field
var mode := "map"              # "map", "dry", "loading", "walking"
var flat := false              # while walking: the flat map lies over the battlefield, seen from straight above
var ground: Node               # land_look.gd: how the land looks
var eyes: RefCounted           # eyes.gd, or null
var _sight: Button
var beside := false            # while walking: the flat map on the left, the 3D view on the right
var wants_beside := false      # what the maker chose. It counts wherever there is room for both
var _share := 0.5              # how much of the width the map has then
var _border: Control
var _beside_switch: Button
var _beside_since := 0.0       # since the two were last kept together
var _beside_eye := {}          # where the 3D camera was then
var _beside_map := []          # and what the map showed
var _beside_on_way := 0.0      # seconds in which the map doesn't go after a camera that was sent somewhere
var _above_next := false       # the way into 3D leads to the view from above
var _look_before := ""         # over there it is the battlefield, whatever was chosen on the flat map
var _above_switch: Button
var _look_choice: OptionButton
var found := []

var _root: Control
var _title: Button
var _room: Control                       # before the name, see _make_room
var _fill: Control                # in the place of that, in a narrow window
var _save: Button
var _saved: Label
var _undo: Button
var _redo: Button
var _works := {}
var _tabs: Control
var _mission_sheet: Control        # over the map, for what has no place on it
var _map_foot: Control              # what is only of use on the map
var _pick := {}                    # somebody is asked to click a thing on the map: {"kind", "text", "done"}
var _count: Button
var _walk: Button
var _play: Button
var _dry_button: Button
var _left_side: Control
var _dry_note: Control
var _dry_about: Label
var _layers: VBoxContainer
var _layer_rows := {}
var _folded_groups := {}         # headings of the rows whose rows are out of the way
var _list: VBoxContainer
var _list_kind := "things"
var _pick_bar: PanelContainer      # what to click, in the place of the tools
var _find: LineEdit
var _middle: Control
var _strip: HFlowContainer
var _tight := false              # its tools show without their names
var _wide := WIDE                # how wide each of them is
var _strip_box: Control
var hills: RefCounted            # hills.gd: the shape of the land, for the picture of it
var _side_box: Control
var _left: Control
var _bar: Control
var _right: Control
const MOST_HERE := 6              # names of what else lies at a spot, in the menu
const LEAST_HINT := 200.0
const WIDE := 97.0
const NARROW := 80.0              # a tool with its name in two lines
# Pixels between the panels, for the map and the 3D view side by side: to begin with it, and to keep
# it. Choosing something can widen a panel, and that mustn't close one of the two.
const LEAST_BESIDE := 940.0
const STILL_BESIDE := 840.0
const BASICS := ["groups", "triggers", "goals", "works", "buildings", "props"]
const LITTLE := Vector2(124, 74)      # the small maps on the first page
## Gives the copy of a map on this PC, or {}: `find` in format/atlas.gd. Not set where there are none.
var find_survey := Callable()
var makes_land := false           # see editor.gd
var _overview: Control           # overview.gd, the small map in the walk view
var _overview_wish = null         # true or false once the maker has said so. Before, it is there where there is room
var _with_overview: Button               # pressed while that is wanted
var _panels: Button              # pressed while the panels are there
var _again_text: Label
var _again: Control              # there while the walk view shows other land than what is drawn
var _fit: Button
var _views: Control              # how to look at the ground in the walk view, over the foot of the window
var _views_open: Button          # pressed while that is there
var _marks_on: Button            # pressed while the 3D view has signs, names and arrows
var _marks_rest := false         # they are away only because somebody stands on the ground
var _marks_were := true
var _on_foot: Button                      # pressed while it stands on the ground there
var _like_game: Button                    # pressed while the 3D view looks as the game does
var _land_note: Control
var _hint: Label
var _where: Control
var _where_text: Label
var _foot: Control              # the row below the map
var _toast: PanelContainer
var _stage: Control                # the middle, with the map
var _toast_text: Label
var _toast_left := 0.0
const TWO_LINES := 40.0            # always kept free for the hint, or the foot would grow and shrink with it
const SAYS_LESS := 1240.0              # less than this, and the top bar says less
var _is_narrow := false
var _spare := []                # at the top, what leaves first when a small window has too little room
var _layers_in: ScrollContainer
var _was_sharp := 0.0
var _toast_here: StyleBoxFlat
var _toast_is_long := false       # it has the place of the switches, too, while it is there
var _foot_has_switches := true
var _toast_since := 0             # when it came, in milliseconds
var _toast_of_tool := false      # it came while a tool was in the hand
var _details: Control
var _problems: VBoxContainer
var _problem_box: Control
var _problem_scroll: ScrollContainer
var _menu: Control
var _sheet: Control
var _picker: Control
var _maps_seen := []             # the maps in the picker, as long as the editor is there
var _empty: Control
var _cover: Control
var _cover_text: Label
var _wait_check := -1.0
var _wait_survey := -1.0
var _shown_code := ""                    # the map whose land is shown, or was asked for
var _shown_across := 0                   # and its size, if it has one of its own
var _wait_look := 0.0
var _since_kept := 0.0
var _unkept := false
var _mission_errors := -1          # how many mistakes keep the mission from being played. -1: has to be counted again
var _never_saved := false
var _is_copy := false              # of an example, so without a change of the maker's there is nothing to lose
var _ask := 0
var _waiting_survey := false
var _built := {}
var _things_dirty := false
var _only_pulled := []           # what the hand is pulling, if nothing else on the map has changed
var _copied := ""
var _held := ""                # what was copied of a mission, where the computer has no clipboard for us
var _alt := false
var _helper: Button
var _helper_panel: RefCounted
var _marks: RefCounted
var _helper_bar: PanelContainer
var _helper_was := ""
var _last_key := 99.0          # seconds since a key
var _untouched := 0.0          # seconds since the maker last moved the mouse or pressed something


func _ready() -> void:
	layer = 52
	process_mode = Node.PROCESS_MODE_ALWAYS
	_begin_link()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_was_sharp = get_viewport().oversampling_override
	get_viewport().size_changed.connect(_fit_window)
	visibility_changed.connect(func() -> void:
		if visible:
			_fit_window()
		else:
			_give_sharpness_back())
	tree_exiting.connect(_give_sharpness_back)
	_fit_window()
	var all: VBoxContainer = look.column(0)
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(all)
	_bar = _make_top()
	all.add_child(_bar)
	var halves: HBoxContainer = look.row(0)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(halves)
	_left = _make_left()
	halves.add_child(_left)
	halves.add_child(_make_middle())
	_right = _make_right()
	halves.add_child(_right)
	desk.before_choosing = _finish_details
	desk.chosen_changed.connect(_chosen_changed)
	desk.layer_changed.connect(_layer_changed)
	desk.tool_changed.connect(_tool_changed)
	desk.brush_changed.connect(_brush_turned)
	desk.seen_changed.connect(func() -> void:
		_fill_layers()
		view.refresh())
	desk.told.connect(toast)
	desk.menu_wanted.connect(_open_menu)
	desk.order_wanted.connect(order_next)
	desk.pointer_at.connect(_show_where)
	show_start()


# --- The parts of the window ---------------------------------------------------------------------

func _make_top() -> Control:
	var bar: PanelContainer = parts.sheet("bottom")
	bar.custom_minimum_size.y = 52
	var row: HBoxContainer = look.row(8)
	bar.add_child(parts.padded(row, 14, 9))
	row.add_child(parts.button(_say("top.files"), _ask_leave.bind(show_start), "", _say("top.files_tip")))
	row.add_child(look.gap(0, 4))
	_room = look.gap(0, 0)
	_room.visible = false
	row.add_child(_room)
	_title = parts.button("", _rename_scenario, "", _say("top.rename"))
	_title.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 8, 5))
	_title.add_theme_font_override("font", look.font(660))
	_title.add_theme_font_size_override("font_size", 17)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.custom_minimum_size.x = 300
	_title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(_title)
	_save = parts.button(_say("top.save"), save, "", "Ctrl+S")
	row.add_child(_save)
	_undo = parts.button("", undo, "undo")
	_redo = parts.button("", redo, "redo")
	row.add_child(_undo)
	row.add_child(_redo)
	row.add_child(look.gap(0, 2))
	_saved = look.label("", 13, look.FAINT)
	_saved.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_saved.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# It gives way first, or the last button would be pushed out of a small window.
	_saved.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_saved.custom_minimum_size.x = 60
	row.add_child(_saved)
	_fill = look.gap(0, 0)
	_fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_fill)
	# One frame around both, because one of the two always counts.
	var both := PanelContainer.new()
	both.add_theme_stylebox_override("panel", parts.frame(parts.DEEP, parts.EDGE, 2, 2))
	var switch: HBoxContainer = look.row(2)
	both.add_child(switch)
	var pair := ButtonGroup.new()
	for one in GROUPS:
		var b: Button = parts.toggle(_say("top." + one), pair, "", _say("top.%s_tip" % one))
		b.custom_minimum_size = Vector2(76, 28)
		b.button_pressed = one == desk.work
		b.pressed.connect(func() -> void: set_work(one))
		switch.add_child(b)
		_works[one] = b
	row.add_child(both)
	row.add_child(parts.upright())
	_count = parts.button(" ", func() -> void:
		if _count_leads_to != "":
			_go_to_step(_count_leads_to)
			return
		_problem_box.visible = not _problem_box.visible or not _right.visible
		show_panels(true), "good")
	row.add_child(_count)
	row.add_child(parts.upright())
	_helper = parts.button(_say("help.button"), _open_helper, "", _say("help.tip"))
	row.add_child(_helper)
	var book: Button = parts.button("?", func() -> void: handbook.open(), "", _say("book.tip"))
	row.add_child(book)
	var after: Control = parts.upright()
	row.add_child(after)
	_spare = [_helper, book, after]
	_walk = parts.button(_say("top.walk"), _walk_or_back, "", _say("top.walk_tip"))
	row.add_child(_walk)
	_dry_button = parts.toggle(_say("top.dry"), null, "", _say("top.dry_tip"))
	_dry_button.add_theme_stylebox_override("normal", parts.frame(parts.LIT, parts.EDGE))
	_dry_button.pressed.connect(dry_run)
	row.add_child(_dry_button)
	_play = parts.main_button(_say("top.play"), play_it)
	_play.tooltip_text = _say("top.play_tip")
	row.add_child(_play)
	var fit := func() -> void: _fit_top.call_deferred(bar)
	bar.resized.connect(fit)
	bar.minimum_size_changed.connect(fit)
	return bar


# The words on the buttons change with what is going on. The name gives way, so that "Play it" and the panel on the right never
# end up outside of a small window.
func _fit_top(bar: Control) -> void:
	if not bar.is_inside_tree():
		return
	_fit_spare(bar)
	var others := bar.get_combined_minimum_size().x - _title.custom_minimum_size.x
	# With a button of others before it the name takes less, so that "Not saved yet" can still be read.
	var most := 300.0 if not _room.visible else maxf(300.0 - _room.custom_minimum_size.x, 170.0)
	# No wider than the name, so that what belongs to the file stands right behind it.
	most = minf(most, ceilf(_title.get_theme_font("font").get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x) + 22.0)
	var wide := clampf(floorf(_root.size.x - others), 60.0, most)
	if wide != _title.custom_minimum_size.x:
		_title.custom_minimum_size.x = wide


# Large text in a language with longer words, or a button of others above the bar: then the guide and Claude leave the top first, and
# after them undo and redo. F1, Ctrl+K, Ctrl+Z and Ctrl+Y still lead to all of it.
func _fit_spare(bar: Control) -> void:
	var gap: int = _title.get_parent().get_theme_constant("separation")
	var others: float = bar.get_combined_minimum_size().x - _title.custom_minimum_size.x + 60.0
	var wide := []
	for some: Array in [_spare, [_undo, _redo]]:
		wide.append(some.reduce(func(sum: float, one: Control) -> float: return sum + one.get_combined_minimum_size().x + gap, 0.0))
		if not some[0].visible:
			others += wide[-1]
	# The name of the scenario is worth more than two buttons for which there are keys.
	var stay: bool = not (_is_narrow and _room.visible) and others + 80.0 <= _root.size.x
	for one in _spare:
		one.visible = stay
	if not stay:
		others -= wide[0]
	for one in [_undo, _redo]:
		one.visible = others <= _root.size.x


# DefiladeSE's button lies above everything, and the player can move it. The name begins behind it if it would cover the name.
func _make_room() -> void:
	var over: Rect2 = in_the_way.call() if in_the_way.is_valid() else Rect2()
	var bar: Rect2 = _title.get_parent().get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _title.get_parent().size)
	var from: float = (_room if _room.visible else _title).get_global_transform_with_canvas().origin.x
	var wide := 0.0
	if over.has_area() and over.intersects(bar.grow(8.0)) and over.end.x > from and over.position.x < from + 300.0:
		wide = ceilf((over.end.x - from) / look.larger)
	if wide != _room.custom_minimum_size.x:
		_room.custom_minimum_size.x = wide
		_room.visible = wide > 0.0
	_fit_spare(_title.get_parent().get_parent().get_parent())


func _make_left() -> Control:
	var side: PanelContainer = parts.sheet("right")
	side.custom_minimum_size.x = LEFT
	_left_side = side
	var all: VBoxContainer = look.column(0)
	side.add_child(all)
	_layers = look.column(0)
	_layers_in = parts.scroll(_layers)
	_layers_in.size_flags_vertical = Control.SIZE_FILL
	_layers.minimum_size_changed.connect(_fit_layers)
	all.add_child(parts.padded(_layers_in, 8, 10, 4, 8))
	all.add_child(look.rule())
	var tabs: HBoxContainer = look.row(4)
	var group := ButtonGroup.new()
	for kind in ["things", "pieces"]:
		var b: Button = parts.toggle(_say("list." + kind), group)
		b.button_pressed = kind == _list_kind
		b.pressed.connect(func() -> void:
			_list_kind = kind
			_fill_list())
		tabs.add_child(b)
	_tabs = parts.padded(tabs, 12, 10, 12, 0)
	all.add_child(_tabs)
	_find = parts.field("", Callable(), _say("list.find"))
	_find.text_changed.connect(func(_t: String) -> void: _fill_list())
	all.add_child(parts.padded(_find, 12, 10, 12, 8))
	_list = look.column(0)
	all.add_child(parts.padded(parts.scroll(_list), 8, 0, 4, 8))
	all.get_child(-1).size_flags_vertical = Control.SIZE_EXPAND_FILL
	return side


func _make_middle() -> Control:
	_middle = look.column(0)
	_middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strip_box = parts.sheet("bottom")
	_strip = HFlowContainer.new()
	_strip.add_theme_constant_override("h_separation", 2)
	_strip.add_theme_constant_override("v_separation", 2)
	_strip_box.add_child(parts.padded(_strip, 8, 6))
	_middle.add_child(_strip_box)
	_pick_bar = PanelContainer.new()
	_pick_bar.add_theme_stylebox_override("panel", parts.frame(parts.PANEL.lerp(look.ACCENT, 0.2), Color(look.ACCENT, 0.7), 14, 8))
	_pick_bar.visible = false
	_middle.add_child(_pick_bar)
	_middle.resized.connect(func() -> void:
		if desk.edits != null and (_is_tight() != _tight or _tile_width() != _wide):
			_fill_strip.call_deferred())

	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.clip_contents = true
	_middle.add_child(stage)
	view = scripts.map_view.new()
	view.look = look
	view.symbols = symbols
	view.map_data = desk.map_data
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	hills = scripts.hills.new()
	hills.map_data = desk.map_data
	view.hills = hills
	hills.ready_now.connect(func() -> void:
		view.refresh_hills()
		field_view.show_lines()
		if _overview != null:
			_overview.refresh())
	view.things = func() -> Array: return dry.things(desk.things()) if mode == "dry" else desk.things() + desk.chosen_houses()
	desk.measured = _show_hint
	desk.zoom_of = func() -> float: return hand.view.zoom
	view.draw_arrows = func(on: Control) -> void: _draw_arrows(on, null, view)
	view.names_of = _name_on_map
	view.focus_mode = Control.FOCUS_CLICK
	view.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	view.draw_over = _draw_over
	view.draw_light = func(on: Control) -> void: eyes.draw_rings(on, view, _pointer())
	view.gui_input.connect(_view_input)
	view.left_out = desk.hidden
	view.houses = func() -> Array: return desk.houses.ids().map(desk.houses.entry)
	symbols.own_house = desk.houses.as_own
	ground.view = view
	ground.changed.connect(_show_look)
	view.mouse_entered.connect(func() -> void: desk.pointer_inside = true)
	view.mouse_exited.connect(func() -> void:
		desk.pointer_inside = false
		view.refresh_over())
	stage.add_child(view)
	field_view = scripts.view_3d.new()
	field_view.look = look
	field_view.symbols = symbols
	field_view.map_data = desk.map_data
	field_view.plan_script = scripts.plan
	field_view.hills = hills
	field_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	field_view.things = func() -> Array:
		var land: bool = desk.is_land(desk.layer)
		return desk.things().filter(func(thing: Array) -> bool: return (thing[1] in ["places", "groups"]) == (desk.work == "mission") and (land or not desk.is_land(thing[1]))) + desk.chosen_houses()
	field_view.built_as = func(id: String) -> Dictionary: return _built.get(id, {})
	field_view.houses = func() -> Array: return desk.survey.get("houses", [])
	field_view.working_on = func() -> String: return desk.layer if desk.work == "map" else ""
	field_view.land_of = func(layer: String) -> Array: return desk.ids(layer).map(func(id: String) -> Array: return [id, layer, desk.entry(id)])
	field_view.over_of = func(at: Vector2) -> String:
		return hand.thing_under(at) if desk.pointer_inside and hand.view == field_view and desk.work == "map" and desk.tool.layer == "" and not hand.busy() else ""
	field_view.names_of = func(id: String) -> String:
		return "" if _ground_follows and id.begins_with("country.towns") else _name_on_map(id)       # that ground has them already
	field_view.draw_arrows = func(on: Control) -> void:
		if desk.work == "mission":
			_draw_arrows(on, null, field_view)
	field_view.draw_over = func(on: Control) -> void:
		_draw_hand(on, field_view)
		if beside and hand.view == field_view:
			on.draw_rect(Rect2(0, 0, on.size.x, 2), look.ACCENT)
	desk.ground_says = field_view.ground_says
	field_view.take = _field_input
	field_view.visible = false
	stage.add_child(field_view)
	_make_border(stage)
	hand = scripts.hand.new()
	hand.desk = desk
	hand.view = view
	view.slipped = func(by: Vector2) -> void:
		if hand.view == view:
			hand.slipped(by)
	hand.look = look
	hand.symbols = symbols

	_overview = scripts.overview.new()
	var small: Control = scripts.map_view.new()
	small.look = look
	small.symbols = symbols
	small.map_data = desk.map_data
	small.things = desk.things
	_overview.setup(look, symbols, small, func() -> Dictionary: return field_view.where() if is_in_3d() else {"seen": view.seen().intersection(view.whole())})
	small.left_out = desk.hidden
	small.houses = view.houses
	ground.small = small
	_overview.visible = false
	_overview.go.connect(func(p: Vector2) -> void:
		if is_in_3d():
			said.emit({"m": "go", "at": _pair(p), "as_high": true})
		else:
			view.go_to(p))
	_overview.closed.connect(func() -> void:
		show_overview(false)
		toast(_say("foot.overview_back")))
	stage.add_child(_overview)
	stage.resized.connect(func() -> void:
		_fit_foot.call_deferred()
		if mode != "loading" and _has_room_beside() != _beside_switch.visible:
			_show_field.call_deferred()
		_place_overview()
		if _overview_wish == null:
			_with_overview.set_pressed_no_signal(stage.size.x >= 800.0 and stage.size.y >= 450.0)
			_show_field.call_deferred())

	_side_box = parts.sheet("all")
	_side_box.position = Vector2(12, 12)
	stage.add_child(_side_box)
	for change in [_side_box.resized, _side_box.visibility_changed]:
		change.connect(func() -> void: _place_overview.call_deferred())
	_land_note = parts.sheet("all")
	_land_note.position = Vector2(12, 12)
	stage.add_child(_land_note)
	_again = parts.sheet("all")
	_again.visible = false
	var again_row: HBoxContainer = look.row(12)
	_again.add_child(parts.padded(again_row, 12, 6, 6))
	_again_text = look.label(_say("walk.land_later"), 13, look.INK)
	_again_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	again_row.add_child(_again_text)
	again_row.add_child(parts.button(_say("walk.build_again"), build_again, "", _say("walk.build_again_tip")))
	stage.add_child(_again)

	_dry_note = parts.sheet("all")
	_dry_note.position = Vector2(12, 12)
	_dry_note.visible = false
	_dry_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var about: Label = look.paragraph(_say("dry.about"), 4, 14, look.INK, 520)
	_dry_about = about
	_dry_note.add_child(parts.padded(about, 14, 10))
	stage.add_child(_dry_note)
	stage.resized.connect(func() -> void:
		var natural: float = about.get_theme_font("font").get_string_size(_say("dry.about"), HORIZONTAL_ALIGNMENT_LEFT, -1, about.get_theme_font_size("font_size")).x + 2.0
		about.custom_minimum_size.x = clampf(stage.size.x - 24.0 - 30.0, 120.0, natural)
		_dry_note.modulate.a = 1.0 if stage.size.y > 240.0 else 0.0          # the map needs that little room itself
		_dry_note.reset_size.call_deferred())

	_mission_sheet = scripts.trigger_sheet.new()
	_mission_sheet.window = self
	_mission_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mission_sheet.visible = false
	stage.add_child(_mission_sheet)

	_helper_panel.box = parts.sheet("all")
	_helper_panel.box.visible = false
	stage.add_child(_helper_panel.box)

	_helper_bar = parts.sheet("all")
	_helper_bar.add_theme_stylebox_override("panel", parts.frame(Color(0.12, 0.1, 0.17), Color(_marks.ON_DARK, 0.6)))
	_helper_bar.visible = false
	stage.add_child(_helper_bar)

	# Where the mouse is, in metres. It lies on the map, so that the line below has more room for the hint.
	_where = PanelContainer.new()
	_where.add_theme_stylebox_override("panel", parts.frame(Color(parts.PANEL, 0.82), parts.EDGE, 8, 2))
	_where_text = look.label("", 12, look.SOFT, 500)
	_where.add_child(_where_text)
	_where.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_where.visible = false
	stage.add_child(_where)
	_where.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_where.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_where.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_where.offset_right = -10
	_where.offset_bottom = -10

	_stage = stage

	_cover = ColorRect.new()
	_cover.color = Color(parts.DEEP, 0.92)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover_text = look.paragraph("", 3, 18, look.INK, 560)
	_cover_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.add_child(_cover_text)
	_cover.visible = false
	stage.add_child(_cover)

	tests = scripts.dry_tests.new()
	tests.window = self
	dry = scripts.dry_view.new()
	dry.window = self
	dry.setup()
	dry.visible = false
	_middle.add_child(dry)

	var foot: PanelContainer = parts.sheet("top")
	_foot = foot
	_middle.add_child(foot)
	var row: HBoxContainer = look.row(6)
	var lines: VBoxContainer = look.column(0)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_child(parts.padded(lines, 12, 3, 8))
	lines.add_child(row)
	_hint = look.paragraph("", 2, 13, look.SOFT)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_PASS
	# Room for two lines all the time, so that the map doesn't move under the hand when the hint gets longer.
	foot.custom_minimum_size.y = 46
	_hint.custom_minimum_size.y = TWO_LINES
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_hint)
	_toast = PanelContainer.new()
	_toast_text = look.paragraph("", 3, 14, look.INK, 520)
	_toast.add_child(_toast_text)
	_toast.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toast.visible = false
	_toast_here = parts.frame(Color(look.ACCENT, 0.16), Color.TRANSPARENT, 12, 2)
	_toast_here.border_width_left = 3
	_toast_here.border_color = look.ACCENT
	# Whoever wants to press something at the foot meanwhile gets it back at once.
	_toast.mouse_entered.connect(func() -> void: _toast_left = minf(_toast_left, 0.01))
	row.add_child(_toast)
	_map_foot = look.flow(6)
	_map_foot.alignment = FlowContainer.ALIGNMENT_END
	row.add_child(_map_foot)
	var things: Button = _switch(_say("foot.snap"), desk.snap_things, func(on: bool) -> void: desk.snap_things = on, _say("foot.snap_tip"))
	_map_foot.add_child(things)
	var grid: Button = _switch(_say("foot.grid"), desk.snap_grid, func(on: bool) -> void: desk.snap_grid = on, _say("foot.grid_tip"))
	_map_foot.add_child(grid)
	eyes = scripts.eyes.new()
	eyes.desk = desk
	eyes.symbols = symbols
	eyes.ground = scripts["edit/ground.gd"].new()
	eyes.sight = scripts["edit/sight.gd"].new()
	eyes.words = _say
	_sight = _switch(_say("foot.sight"), false, func(on: bool) -> void:
		eyes.on = on
		view.draw_fans = (func(sheet: Control) -> void: eyes.draw_fans(sheet, view, _pointer())) if on else Callable()
		eyes.side = ""
		_fill_side()
		_show_hint()
		view.refresh_light()
		view.refresh_over(), _say("foot.sight_tip"))
	_map_foot.add_child(_sight)
	_look_choice = parts.chooser(ground.LOOKS.map(func(n: String) -> Array: return [n, _say("foot.look_" + n)]), ground.now, _choose_look)
	_look_choice.custom_minimum_size = Vector2(134, 26)
	_look_choice.fit_to_longest_item = false
	_look_choice.add_theme_font_size_override("font_size", 13)
	_look_choice.tooltip_text = _say("foot.look_tip")
	_map_foot.add_child(_look_choice)
	add_child(ground)
	ground.choose(ground.now)
	_beside_switch = _switch(_say("foot.beside"), false, show_beside, _say("foot.beside_tip"))
	_beside_switch.visible = false
	_map_foot.add_child(_beside_switch)
	_above_switch = _switch(_say("foot.above"), false, look_flat, _say("foot.above_tip"))
	_above_switch.visible = false
	_map_foot.add_child(_above_switch)
	_fit = parts.button("", func() -> void: view.fit(view.whole(), 24.0), "fit", _say("foot.fit"))
	_map_foot.add_child(_fit)
	_views_open = _switch(_say("foot.views"), false, func(on: bool) -> void: _views.visible = on and shows_3d(), _say("foot.views_tip"))
	_map_foot.add_child(_views_open)
	_make_views(stage)
	_panels = _switch(_say("foot.panels"), true, show_panels, _say("foot.panels_tip"))
	_map_foot.add_child(_panels)
	return _middle


# In a small window the foot has no room for all of them beside the hint.
func _make_views(stage: Control) -> void:
	_views = parts.floating()
	_views.visible = false
	var all: VBoxContainer = look.column(4)
	_views.add_child(parts.padded(all, 6, 6))
	_with_overview = _view_row(all, "overview", "", func(on: bool) -> void:
		_overview_wish = on
		_show_field())
	_with_overview.set_pressed_no_signal(true)
	_like_game = _view_row(all, "like_game", _say("foot.home"), func(on: bool) -> void: said.emit({"m": "lens", "game": on}))
	_on_foot = _view_row(all, "on_foot", "B", stand)
	_marks_on = _view_row(all, "marks", "J", show_marks)
	_marks_on.set_pressed_no_signal(true)
	stage.add_child(_views)
	_views.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_views.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_views.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_views.offset_left = -8
	_views.offset_right = -8
	_views.offset_top = -8
	_views.offset_bottom = -8


## Without the signs, names and arrows in the 3D view one sees the ground as players will.
func show_marks(on: bool) -> void:
	_marks_on.set_pressed_no_signal(on)
	field_view.marks = on
	field_view.refresh()


# On foot they would show through every wall, so they rest there, and come back afterwards.
func _marks_on_foot(there: bool) -> void:
	if there == _marks_rest:
		return
	_marks_rest = there
	if there:
		_marks_were = _marks_on.button_pressed
	show_marks(not there and _marks_were)


func _view_row(all: Control, key: String, press: String, done: Callable) -> Button:
	var made := _switch(_say("foot." + key), false, done, _say("foot.%s_tip" % key))
	made.custom_minimum_size = Vector2(210, 30)
	made.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var hint: Label = look.label(press, 12, look.FAINT)
	hint.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BOTH
	hint.offset_right = -10
	made.add_child(hint)
	all.add_child(made)
	return made


func _close_views() -> void:
	_views.visible = false
	_views_open.set_pressed_no_signal(false)


## In the 3D view: on the ground with the eyes of a soldier, at what is chosen, else under the mouse or in the middle.
func stand(on: bool, at_pointer := false) -> void:
	_on_foot.set_pressed_no_signal(on)
	var message := {"m": "foot", "on": on}
	if on:
		_like_game.set_pressed_no_signal(false)
		if desk.chosen.size() == 1:
			var id: String = desk.chosen[0]
			var entry: Dictionary = desk.entry(id)
			var at: Vector2 = desk.map_data.middle_of(desk.layer_of(id), entry)
			var facing: Variant = entry.get("facing")
			if facing is float or facing is int:
				message["facing"] = facing
				if desk.layer_of(id) == "buildings":           # in front of the door, not in the middle of the walls
					at += Vector2.UP.rotated(deg_to_rad(float(facing))) * (desk.map_data.footprint(entry).size.length() * 0.5 + 1.0)
			message["at"] = [at.x, at.y]
			message["into"] = desk.layer_of(id) == "works"
		elif at_pointer and desk.pointer_inside:
			var at: Vector2 = hand.view.to_map(hand.pointer)
			message["at"] = [at.x, at.y]
	said.emit(message)


## Lists and tools beside the map. Without them there is more to see, above all in the walk view.
func show_panels(on: bool) -> void:
	_panels.set_pressed_no_signal(on)
	_fill_mission()


func _switch(text: String, on: bool, done: Callable, tip: String) -> Button:
	var made: Button = parts.toggle(text, null, "", tip)
	made.custom_minimum_size.y = 26
	made.add_theme_font_size_override("font_size", 13)
	made.button_pressed = on
	made.toggled.connect(done)
	return made


func _make_right() -> Control:
	var side: PanelContainer = parts.sheet("left")
	side.custom_minimum_size.x = RIGHT
	var all: VBoxContainer = look.column(0)
	side.add_child(all)
	_details = scripts.details.new()
	_details.look = look
	_details.parts = parts
	_details.desk = desk
	_details.window = self
	_details.mission_details = scripts.mission_details.new()
	_details.mission_details.window = self
	by_keys = scripts.by_keys.new()
	aim = scripts.aim.new()
	aim.window = self
	first_steps = scripts.first_steps.new()
	first_steps.window = self
	first_steps.setup()
	quick = scripts.quick.new()
	quick.window = self
	leads = scripts.leads.new()
	leads.window = self
	advice = scripts.advice.new()
	desk.advice = advice
	missions = scripts.missions.new()
	missions.window = self
	begin = scripts.begin.new()
	begin.window = self
	begin.setup(home)
	guided = scripts.guided.new()
	guided.window = self
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(_details)
	_problem_box = look.column(0)
	_problem_box.add_child(look.rule())
	_problem_box.add_child(parts.padded(look.heading(_say("problems.title"), look.SOFT), 16, 12, 16, 6))
	_problems = look.column(2)
	_problem_scroll = parts.scroll(_problems)
	# Its height follows the text and the text its width. A bar that comes and goes would keep both busy for ever.
	_problem_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_problem_box.add_child(parts.padded(_problem_scroll, 8, 0, 4, 8))
	# Only as high as it needs to be: what is chosen above it has the rest.
	_problems.minimum_size_changed.connect(_fit_problems)
	all.add_child(_problem_box)
	all.add_child(dry.side)
	return side


func _say(key: String, values := {}) -> String:
	return look.say("map." + key, values)


# --- Opening -------------------------------------------------------------------------------------

## Begins to work on this scenario. `saved` is false for one that isn't in a file yet.
func work_on(scenario: Dictionary, saved: bool) -> void:
	leave_dry_run()
	_close_over()
	_drop_changes()
	_mission_sheet.forget()
	var edits = desk.make_edits.call(scenario)
	desk.edits = edits
	mission.edits = edits
	mission.words_of = files.words
	mission.shared = files.people()
	missions.look_again()
	_find_own_units()
	tell.own_steps = mission.all_of("own_steps")
	# An answer that is still on its way belongs to the scenario before.
	_ask += 1
	_late_survey = null
	guided.stop()
	desk.survey = {}
	desk.code_land = {}
	desk.words_of = files.words
	desk.side = _players_side()
	desk.tool = {"layer": "", "kind": ""}
	desk.chosen = []
	desk.forget()
	symbols.sides = _sides_in_order()
	_pick = {}
	_pick_bar.visible = false
	_arrows_known = false
	edits.changed.connect(_changed)
	edits.changed.connect(link.tools.maker_changed)
	edits.renamed.connect(tests.renamed)
	edits.renamed.connect(_mission_sheet.renamed)
	edits.renamed.connect(dry.renamed)
	edits.renamed.connect(last_try.renamed)
	last_try.forget()
	tests.begin()
	edits.mark_saved()
	link.tools.begin()
	_fill_helper()
	played = false
	first_steps.begin()
	_never_saved = not saved
	_is_copy = false
	_unkept = not saved
	_mission_errors = -1
	_built = {}
	view.survey = {}
	view.half = desk.map_data.half_of(_table(scenario.get("map")))
	view.chosen = {}
	_things_dirty = false
	if desk.work != "map" and mode != "loading":
		set_work("map")              # fills everything, so the list that was open isn't made for the new mission only to be put away
	else:
		refresh_all()
	view.fit(_everything() if view.half <= 0.0 else view.whole(), 24.0)
	_wait_check = 0.0
	var code := str(scenario.get("map", {}).get("code", ""))
	_shown_code = code
	_shown_across = desk.map_data.across_of(_table(scenario.get("map")))
	_wait_survey = -1.0
	if code == "" or code.begins_with("NOT-CHOSEN"):
		open_picker()
	else:
		ask_survey()
	said.emit({"m": "tool", "layer": "", "kind": "", "fields": {}})


func _everything() -> Rect2:
	var out := Rect2()
	for thing in desk.things():
		var one: Rect2 = desk.map_data.bounds_of(thing[1], thing[2])
		out = one if out == Rect2() else out.merge(one)
	return out.grow(40.0) if out != Rect2() else view.whole()


# All groups and areas of the mission, but never closer than a few hundred metres.
func _where_it_happens() -> Rect2:
	var out := Rect2()
	for part in ["groups", "places"]:
		for id in desk.edits.ids(part):
			var one: Rect2 = desk.map_data.bounds_of(part, desk.entry(id)) if desk.entry(id) is Dictionary else Rect2()
			if one != Rect2():
				out = one if out == Rect2() else out.merge(one)
	if out == Rect2():
		return view.whole()
	return out.grow(maxf(60.0, 200.0 - minf(out.size.x, out.size.y) * 0.5)).intersection(view.whole())


func _players_side() -> String:
	var sides: Dictionary = _table(desk.edits.scenario.get("sides"))
	for name in sides:
		if parts.same(_table(sides[name]).get("led_by"), "players"):
			return name
	return sides.keys()[0] if not sides.is_empty() else ""


func _sides_in_order() -> Array:
	var mine := _players_side()
	var out := [mine]
	for name in _table(desk.edits.scenario.get("sides")):
		if name != mine:
			out.append(name)
	return out


func open_file(folder: String, name: String, copy := false) -> void:
	if desk.edits != null and _unkept and is_saved():
		keep()           # everything was taken back since the last safety copy, which would be offered as newer work later
	if not copy:
		var file: String = files.kept_file(folder, name)
		if file == _dropping:
			_drop_changes()
		# Asked before anything is opened. Otherwise somebody who goes back here would save this scenario into that file.
		var kept: Dictionary = files.kept_scenario(folder, name)
		if not kept.is_empty():
			ask_people(_say("kept.title"), _say("kept.text_both" if files.is_kept_older(folder, name) else "kept.text"), [
				[_say("kept.take"), func() -> void: _open_now(folder, name, false, kept)],
				[_say("kept.leave"), func() -> void:
					if _open_now(folder, name, false):
						files.forget_kept(file)]])
			return
	_open_now(folder, name, copy)


## Another scenario of the open pack instead of this one. What isn't saved here is asked about first. `then` is called once it is open.
func open_other(scenario: String, then := Callable()) -> void:
	var go := func() -> void:
		open_file(files.folder, scenario)
		if files.name == scenario:
			set_work("mission")
			desk.take_layer("groups")
			if then.is_valid():
				then.call()
	if is_saved():
		go.call()
		return
	ask_people(_say("campaign.save_first", {"what": files.words(desk.edits.scenario.get("title", ""))}), _say("campaign.save_first_text"), [
		[_say("campaign.save_and_open"), save.bind(go)], [_say("pick.cancel"), Callable()]])


## Calls this as soon as the land of the open scenario is there.
func when_ready(what: Callable) -> void:
	_then = what

var _then := Callable()


func _open_now(folder: String, name: String, copy: bool, kept := {}) -> bool:
	var scenario: Dictionary = files.open(folder, name)
	if scenario.is_empty():
		ask_people(_say("open.broken"), _say("open.gone") if files.why == "unreadable" else files.why, [[_say("close"), Callable()]])
		return false
	if copy:
		files.make_copy(scenario)
	work_on(scenario if kept.is_empty() else kept, not copy and kept.is_empty())
	_is_copy = copy
	# Who opens a mission wants to see who is in it. A map without anybody begins with the map.
	if not mission.all_of("groups").is_empty():
		set_work("mission")
		if copy:
			desk.take_layer("groups")
	_fit_opened()
	if not kept.is_empty():
		_take_scripts(files.kept_file())
	return true


# The tools above the map can take one more row than before, and a window that was only just made has no sizes at all yet,
# such as when the mod manager opens a mission. So all of it is shown once everything has its place.
func _fit_opened() -> void:
	# Where the maker looks, without what the map moved by itself as its place changed.
	var looks := func() -> Vector3: return Vector3(view.centre.x - view.gone_along.x, view.centre.y - view.gone_along.y, view.zoom)
	var was: Vector3 = looks.call()
	var fitted := Vector2.ZERO
	for i in 6:
		await get_tree().process_frame
		if mode != "map" or is_in_3d() or _is_pressing() or view.half <= 0.0 or not was.is_equal_approx(looks.call()):
			return
		if i > 0 and view.size != fitted:
			view.fit(view.whole(), 24.0)
			fitted = view.size
			was = looks.call()


# What the maker had begun to write as a script, and their dry runs, from a safety copy.
func _take_scripts(file: String) -> void:
	var runs: Variant = files.kept_dry_runs(file)
	if runs != null:
		tests.take(runs)
	var ids: Array = _mission_sheet.take_unfinished(files.kept_scripts(file))
	if not ids.is_empty():
		toast(_say("script.back", {"what": mission.title(ids[0]) if ids[0] != "" else _say("script.whole")}), 10.0)


func make_new() -> void:
	begin.open()


# --- Every change --------------------------------------------------------------------------------

func _changed(ids: Array) -> void:
	desk.forget(ids if hand.busy() else [])
	_only_pulled = ids if hand.busy() and (desk.are_alone(ids) or desk.are_mission(ids) or desk.are_land(ids)) and (not _things_dirty or _only_pulled == ids) else []
	tell.own_steps = mission.all_of("own_steps")
	if ids.any(func(id: Variant) -> bool: return str(id).begins_with("unit_types")):
		_find_own_units()
	_arrows_known = false
	_things_dirty = true
	_unkept = true
	if ids.is_empty() or ids.any(func(id: Variant) -> bool: return not str(id).get_slice(".", 0) in ["works", "buildings", "changes", "props", "craters", "country"]):
		_mission_errors = -1
	if ids.is_empty() or ids.any(func(id: Variant) -> bool: return str(id).get_slice(".", 0) in ["buildings", "changes", "props", "country"]):
		eyes.forget()
	_wait_check = CHECK_AFTER
	_tests_late = true
	dry.changed()
	for id in ids:
		if first_steps.is_done("map") and (str(id).begins_with("country") or str(id) == "map" or str(id).begins_with("map.country")):
			_wait_survey = SURVEY_AFTER
			view.stale = mode != "walking"         # the ground that stands there is still the one before
		if str(id).begins_with("sides"):
			symbols.sides = _sides_in_order()
	_follow_map()
	if _wait_survey == SURVEY_AFTER:
		_fill_land_note.call_deferred()
		if mode == "walking":
			_again.visible = not _ground_follows and _land_drawn() != _land_shown
			field_view.land_changed()
			_again_text.text = _what_waits()
	if mode == "walking":
		field_view.refresh()
		said.emit({"m": "show", "ids": ids})


# The hills with what is under the brush, so that one sees the land rise while drawing.
func _follow_hills() -> void:
	hills.tick()
	var also := {}
	if desk.tool.layer == "country.hills" and not hand.draft.is_empty():
		also["_brush"] = desk.entry_with_tool(hand.draft)
	var now := [also, view.survey.get("code"), view.survey.is_empty(), hidden_hills()]
	if _things_dirty or now != _hills_of:
		_hills_of = now
		symbols.waters = desk.map_data.waters(_table(desk.edits.scenario.get("map")), view.survey)
		hills.want(_table(desk.edits.scenario.get("map")) if not hidden_hills() else {}, view.survey, also)

var _hills_of := []


func hidden_hills() -> bool:
	return desk.hidden.has("country.hills")


# Undo or an assistant can put another map in place. Its land and its size have to be shown then, or the maker works on the old one.
func _follow_map() -> void:
	var map := _table(desk.edits.scenario.get("map"))
	var code := str(map.get("code", ""))
	var across: int = desk.map_data.across_of(map)
	if code == _shown_code and across == _shown_across:
		return
	if across == _shown_across and desk.is_other_light(code, _shown_code) and not desk.survey.is_empty() and not _waiting_survey:
		desk.survey = desk.survey.merged({"code": code}, true)           # no land has changed, so nobody has to be asked
		view.survey = desk.survey
		_shown_code = code
		_details.fill()
		return
	_shown_code = code
	_shown_across = across
	if code == "":
		_ask += 1            # an answer about the map from before may still come
		_wait_survey = -1.0
		_late_survey = {}
		view.stale = false
		return
	_wait_survey = SURVEY_AFTER
	view.stale = true
	var half: float = desk.map_data.half_of(map)
	if half > 0.0 and absf(half - view.half) > 5.0:
		view.half = half
		view.fit(view.whole(), 24.0)


var _tests_late := false

func _put_in(file: String) -> RefCounted:
	var made: RefCounted = late.call(file).new()
	made.window = self
	return made


# One in a picture, so that nobody notices and nobody waits when they open what needs it.
func _load_late() -> void:
	if not wanted_late.is_empty() and late.call(wanted_late.pop_front()) == null:
		toast(look.say("editor.broken"), 20.0)


func _process(seconds: float) -> void:
	_untouched += seconds
	_last_key += seconds
	guided.refresh()
	_load_late()
	if _toast_left > 0.0:
		_toast_left -= seconds
		_toast.modulate.a = clampf(_toast_left * 3.0, 0.0, 1.0)
		if _toast_left <= 0.0:
			_put_toast_away()
		elif not _toast_is_long and _toast.get_parent() == _hint.get_parent() and _toast_text.get_line_count() > 2:
			_toast_is_long = true           # it wraps worse than thought, or the window has become smaller
			_map_foot.visible = false
	if _helper_late and not _is_pressing():
		_helper_late = false
		_helper_panel.fill()
	if desk.edits == null:
		return
	if _then.is_valid() and not _waiting_survey and _late_survey == null and _sheet == null and mode == "map":
		var then := _then
		_then = Callable()
		then.call()
	if _late_survey != null and not _is_pressing():
		var survey: Dictionary = _late_survey
		_late_survey = null
		_waiting_survey = false
		_take_survey(survey)
	if _look_first >= 0.0:
		_look_first -= seconds
		if not _waiting_survey or _look_first < 0.0:
			_walk_there()
	_follow_hills()
	# Asked for, not waited for: a key that is let go while another window is in front never says so.
	if _before != null and not Input.is_key_pressed(KEY_O) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		show_before(false)
	if not shows_3d() and not hand.busy() and _overview.visible != (_with_overview.button_pressed and desk.edits != null and _is_close()):
		_place_overview()
	if beside:
		_keep_together(seconds)
	if shows_3d():
		var hovered := get_viewport().gui_get_hovered_control()
		desk.pointer_inside = hovered == null or beside and hovered == view       # over our own panels nothing is placed
	if _again.visible:
		var over: Control = _land_note if _land_note.visible else _side_box
		_again.position = Vector2(12, over.position.y + over.size.y + 8.0 if over.visible else 12.0)
	if _things_dirty:
		_things_dirty = false
		_mark_chosen()
		if _only_pulled.is_empty() or eyes.on:
			view.refresh()
		elif desk.are_mission(_only_pulled):
			view.refresh_mission()
		elif desk.are_land(_only_pulled):
			view.refresh_land()
		else:
			view.refresh_held(_only_pulled)
		_only_pulled = []
		if is_in_3d() or not hand.busy():
			_overview.refresh()
		if not hand.busy() and not _is_pressing():
			_fill_mission()
			_fill_layers()
			_fill_list()
			_details.fill()
		else:
			_details.follow()
			_list_late = true
		_fill_top()
		_fill_helper()
	elif _list_late and not hand.busy() and not _is_pressing():
		_list_late = false
		_overview.refresh()
		_fill_mission()
		_fill_layers()
		_fill_list()
		_details.fill()
	# Not while a button is held down: what the check finds makes the sheet anew, and the click would be lost.
	if _wait_check >= 0.0 and not hand.busy() and not _is_pressing():
		_wait_check -= seconds
		if _wait_check < 0.0:
			check()
	# In pictures of their own, not in the one of the check.
	elif _tests_late and _wait_check < 0.0 and not hand.busy() and not _is_pressing():
		_tests_late = false
		tests.start_again()
	elif tests.go_on():
		tests_changed()
	_follow_helper(seconds)
	dry.go_on(seconds)
	# The game can't look at another map while it shows one.
	if _wait_survey >= 0.0 and not hand.busy() and not mode in ["walking", "loading"]:
		_wait_survey -= seconds
		if _wait_survey < 0.0:
			ask_survey()
	_make_room()
	_since_kept += seconds
	if _unkept and _since_kept > KEEP_EVERY and not hand.busy():
		keep()
	_wait_look += seconds
	if _wait_look > 2.0:
		_wait_look = 0.0
		if _sheet == null and _empty == null and files.changed_outside():
			_read_outside()

var _list_late := false
var _late_survey: Variant = null


# Filling a panel anew takes its buttons away, and a click that has only just begun would be lost.
func _is_pressing() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


## Is everything in the file? A new scenario, a copy and work that was only kept aren't, even without a change.
func is_saved() -> bool:
	return desk.edits == null or (_is_mission_saved() and _mission_sheet.unfinished().is_empty())


func _is_mission_saved() -> bool:
	return desk.edits.is_saved() and not _never_saved


func _mark_saved() -> void:
	desk.edits.mark_saved()
	_never_saved = false
	_unkept = not is_saved()     # an unfinished script isn't in the file


func keep() -> void:
	_since_kept = 0.0
	_unkept = false
	if is_saved():
		# Everything was taken back. An older copy would be offered as newer work.
		files.drop_kept()
	elif files.keep(desk.edits.scenario, _mission_sheet.unfinished(), tests.unsaved()):
		_keep_failed = false
	else:
		_unkept = true           # tried again after a while, and never called kept
		if not _keep_failed:
			toast(_say("keep.failed"), 8.0)
		_keep_failed = true
	_fill_top()

var _keep_failed := false

var _map_errors := 0             # those of `found` that are about the map itself


func check() -> void:
	found = checker.check(desk.edits.scenario, desk.survey, desk.code_land)
	for id in _built:
		if _built[id].state == "refused" and desk.entry(id) != null:
			found.push_front({"level": "error", "id": id, "text": str(_built[id].get("why", ""))})
	for f in found:
		f["raw"] = str(f.text)
		f["text"] = desk.in_names(str(f.text))
	_once_for_both_ends()
	_map_errors = _errors_in(found)
	if desk.work == "mission":
		var more := _calmer(_mission_found())
		if _is_beginning_to_write():
			more = more.filter(func(f: Dictionary) -> bool: return f.raw != mend.NO_WORDS)
		_mission_errors = _errors_in(more)
		found.append_array(more)
		found.append_array(tests.problems())
		found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return LEVELS.find(a.level) < LEVELS.find(b.level))
	elif _mission_errors < 0:
		_mission_errors = _errors_in(_mission_found())
	if _mission_sheet.visible:
		_mission_sheet.show_problems()
	_details.mission_details.show_problems()
	first_steps.follow()
	_fill_problems()
	_fill_top()


# The check tells of each end of a road by itself. For the maker it is one road, and one button joins both.
func _once_for_both_ends() -> void:
	var first := {}
	found = found.filter(func(f: Dictionary) -> bool:
		if not "end of this road leads nowhere" in f.raw:
			return true
		if first.has(f.id):
			first[f.id].text = _say("road_both_ends")
			return false
		first[f.id] = f
		return true)


# Whoever is writing a trigger knows that something is still open in it, and its empty blanks show it. So that isn't called wrong before
# they leave it, or want to play. Afterwards one line for each step is enough.
var _writing := ""
var _blanks_left := 0             # how many steps of it still have empty blanks
const STILL_OPEN := ["nothing_chosen", "needs", "needs_one", "no_condition", "no_when", "no_step", "no_text", "empty"]

func filling(trigger: String) -> void:
	_writing = trigger


# True if it was given up, so that the list of problems has to be made again.
func _no_longer_writing(always := false) -> bool:
	if _writing == "" or not always and desk.layer == "triggers" and desk.chosen == [_writing]:
		return false
	_forget_untouched.call_deferred(_writing)
	_writing = ""
	return true


# A new trigger that was left again before anything was written in it goes away. It would only be a line that says nothing.
func _forget_untouched(trigger: String) -> void:
	if desk.edits != null and desk.chosen != [trigger] and parts.same(mission.entry(trigger), {"name": _say("new.trigger_name"), "do": []}):
		mission.remove([trigger])


func _calmer(all: Array) -> Array:
	var told := {}
	_blanks_left = 0
	return all.filter(func(f: Dictionary) -> bool:
		var id := str(f.get("id", ""))
		if not (id.begins_with("events.") or id.begins_with("own_steps.")):
			return true
		var what: Array = advice.on(str(f.get("raw", "")))
		if what.is_empty() or not what[0] in STILL_OPEN:
			return true
		var step := id + " " + _step_of(str(f.get("spot", "")))
		if told.has(step):
			return false
		told[step] = true
		_blanks_left += int(id == _writing)
		return id != _writing)


## The pointer stands in a line that has no words yet. That's no mistake while they are about to be written, so nobody is told
## off for it, and it is looked at again once the field is left.
func _is_beginning_to_write() -> bool:
	var field: Control = get_viewport().gui_get_focus_owner()
	if not field is TextEdit or not field.has_meta("speech") or field.text != "":
		return false
	if not field.focus_exited.is_connected(_check_soon):
		field.focus_exited.connect(_check_soon, CONNECT_ONE_SHOT)
	return true


func _check_soon() -> void:
	_wait_check = 0.1


## What the saved dry runs came to is known.
func tests_changed() -> void:
	found = found.filter(func(f: Dictionary) -> bool: return not f.has("test"))
	if desk.work == "mission":
		found.append_array(tests.problems())
		found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return LEVELS.find(a.level) < LEVELS.find(b.level))
	_fill_problems()
	_fill_top()


static func _errors_in(list: Array) -> int:
	return list.filter(func(f: Dictionary) -> bool: return f.level == "error").size()


## The triggers whose script the maker is still writing: {"events.x": true}.
func hands_off(ids: Dictionary) -> void:
	if not ids.is_empty() or _is_script_open:
		_unkept = true
	if _is_script_open == ids.is_empty():
		_is_script_open = not ids.is_empty()
		_fill_top()
	if link != null and link.get("tools") != null and link.tools.get("unfinished") is Dictionary:
		link.tools.unfinished = ids


var _is_script_open := false


## Something beside the mission changed that lies in no file yet, so the next safety copy has to have it.
func not_kept_yet() -> void:
	_unkept = true


## The window goes away. What isn't saved is kept, also what still stands in an open field.
func put_away() -> void:
	if desk.edits == null:
		return
	finish_writing()
	hand.stop()
	keep()


## `then` is called once everything is in the file.
func save(then := Callable()) -> void:
	if desk.edits == null:
		return
	_let_go()
	if files.is_changed_outside():
		ask_people(_say("outside.title"), _say("outside.text_save"), [
			[_say("outside.take"), _read_outside.bind(true)],
			[_say("outside.over"), _save_now.bind(then)],
			[_say("pick.cancel"), Callable()]])
		return
	_save_now(then)


func _save_now(then: Callable) -> void:
	if files.save(desk.edits.scenario):
		_mark_saved()
		mission.shared = files.people()
		missions.look_again()
		tests.save()
		link.tools.keep_all()
		if not is_saved():
			keep()               # a script with a mistake isn't in the file
		if files.too_much != "":
			ask_people(_say("saved.too_much"), _say("saved.too_much_text", {"why": files.too_much}), [[_say("close"), Callable()]])
		else:
			# The Scenarios page refuses a mission with a mistake in it, so nobody is sent there for nothing.
			var wrong := _mission_found().filter(func(f: Dictionary) -> bool: return f.level == "error" and not f.get("goes_on", false))
			_mission_errors = wrong.size()
			if wrong.is_empty():
				toast(_say("saved.done"))
			else:
				toast(_say("saved.not_ready_one" if wrong.size() == 1 else "saved.not_ready", {"count": wrong.size(), "what": wrong[0].text}), 7.0)
			if then.is_valid():
				then.call()
	else:
		ask_people(_say("saved.failed"), _say("saved.failed_text"), [[_say("close"), Callable()]])
	_fill_top()


func undo() -> void:
	_let_go()
	var held: Dictionary = desk.held_steps()
	var before := _areas_of(desk.edits.next_ids(true))
	_step(desk.edits.undo_text(), desk.edits.undo(), "undone", before)
	desk.follow_steps(held, true)


func redo() -> void:
	_let_go()
	var held: Dictionary = desk.held_steps()
	var before := _areas_of(desk.edits.next_ids(false))
	_step(desk.edits.redo_text(), desk.edits.redo(), "redone", before)
	desk.follow_steps(held, true)


func _step(text: String, ids: Array, how: String, before: Array) -> void:
	if ids.is_empty():
		return
	# Only what can be seen now. A step in the other half of the work is named, and that's enough.
	var seen := ids.filter(func(id: Variant) -> bool:
		var here: bool = (mission.part_of(str(id)) != "") == (desk.work == "mission")
		return here and desk.entry(str(id)) != null and not desk.hidden.has(desk.row_of(str(id)))) if ids.size() <= 200 else []
	if seen != desk.chosen:
		desk.choose(seen)
	_bring_into_sight(_areas_of(ids) + before)
	toast(_say(how, {"what": text}), 1.6)


# Where these things lie, those of the half that is worked on.
func _areas_of(ids: Array) -> Array:
	var out := []
	for id in ids if ids.size() <= 200 else []:
		var which: String = desk.layer_of(str(id))
		if which != "" and (mission.part_of(str(id)) != "") == (desk.work == "mission") and desk.entry(str(id)) is Dictionary and not desk.points_of(str(id)).is_empty():
			out.append(desk.map_data.bounds_of(which, desk.drawn(str(id))))
	return out


# Undo far away from here would otherwise change something that nobody sees. The map moves only if none of it is in the picture.
func _bring_into_sight(areas: Array) -> void:
	if areas.is_empty() or not in_field() and not view.visible:
		return
	var by_map := beside or not in_field()          # the 3D view goes along with the map beside it
	var sight: Rect2 = view.seen() if by_map else field_view.seen()
	if areas.any(func(area: Rect2) -> bool: return sight.intersects(area, true)):
		return
	if by_map:
		view.go_to(areas[0].get_center())
	else:
		said.emit({"m": "go", "at": _pair(areas[0].get_center())})


## An assistant or a text editor wrote the file while it was open here.
func _read_outside(at_once := false) -> void:
	var now: Dictionary = files.read_again()
	if now.is_empty():
		toast(_say("outside.broken", {"why": files.why}), 8.0)
		return
	var take := func() -> void:
		hand.stop()
		var edits = desk.edits
		edits.begin(_say("outside.step"))
		for key in edits.scenario.keys():
			if not now.has(key):
				edits.set_part([key], null)
		for key in now:
			if edits.scenario.get(key) != now[key]:
				edits.set_part([key], now[key])
		edits.finish()
		_mark_saved()
		files.drop_kept()
		_changed(["country"])
		desk.chosen_changed.emit()
	if at_once or is_saved():
		take.call()
		toast(_say("outside.taken"), 6.0)
	else:
		ask_people(_say("outside.title"), _say("outside.text"), [[_say("outside.take"), take], [_say("outside.leave"), Callable()]])


# --- Filling -------------------------------------------------------------------------------------

func refresh_all() -> void:
	_mark_chosen()
	_fill_top()
	_fill_layers()
	_fill_strip()
	_fill_list()
	_details.fill()
	_fill_problems()
	_fill_mission()
	view.refresh()


func _find_own_units() -> void:
	mission.own_units = files.as_pack(desk.edits.scenario).unit_types(desk.edits.scenario)


# --- Map or mission ------------------------------------------------------------------------------

func set_work(now: String) -> void:
	if mode == "loading" or desk.edits == null:
		_works[desk.work].button_pressed = true
		return
	_let_go()
	hand.stop()
	stop_picking()
	_works[now].button_pressed = true
	view.work = now
	if now == "mission":
		_list_kind = "things"
	_all_comes = true
	desk.set_work(now)
	_all_comes = false
	_show_field()
	refresh_all()
	if mode == "walking":
		_show_hint()
	_show_row()
	_wait_check = 0.0


var _all_comes := false              # everything is about to be filled anyway


## What has no place on the map gets a sheet over it. The map keeps its place and size behind it.
func _fill_mission(with_sheet := true) -> void:
	var on: bool = desk.edits != null and not mode in ["loading", "dry"] and desk.has_sheet(desk.layer) and _pick.is_empty()
	if _mission_sheet.visible and not on:
		_mission_sheet.hush()            # nothing on the map could stop it
	_mission_sheet.visible = on
	_side_box.modulate.a = 0.0 if mode == "dry" else 1.0
	_strip_box.visible = not mode in ["loading", "dry"] and not on and _panels.button_pressed
	_foot_has_switches = not on and mode != "dry"
	_map_foot.visible = _foot_has_switches and not _toast_is_long
	# A list or trigger is left through the panel beside it, so there it always stays. The dry run is steered from there.
	_left.visible = on or mode == "dry" or _panels.button_pressed
	_right.visible = _left.visible
	_find.placeholder_text = _say("list.find" if desk.work == "map" else "list.find_all")
	if on:
		_where.visible = false           # it tells where the pointer is on the map
		if with_sheet:
			_mission_sheet.fill()


## Asks for a click on something of this kind. `done` gets its name, or a new area for a click on empty ground.
func pick_on_map(kind: String, text: String, done: Callable) -> void:
	_drop_sheet()
	_pick = {"kind": kind, "text": text, "done": done}
	var high := _strip_box.size.y if _strip_box.visible else 60.0
	_fill_mission()
	_strip_box.visible = false
	parts.clear(_pick_bar)
	var row: HBoxContainer = look.row(14)
	var words: VBoxContainer = look.column(1)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(look.paragraph(text, 2, 16, look.INK, 600))
	if desk.work == "mission" and not desk.chosen.is_empty() and mission.entry(desk.chosen[0]) is Dictionary:
		words.add_child(look.paragraph(_say("pick_on.for", {"what": mission.title(desk.chosen[0])}), 1, 13, look.SOFT))
	row.add_child(words)
	var back: Button = parts.button(_say("pick_on.back"), stop_picking, "left", "Esc")
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(back)
	_pick_bar.add_child(row)
	_pick_bar.custom_minimum_size.y = high          # as high as the tools were, so that the map stays where it is
	_pick_bar.visible = true
	view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_show_hint()


func stop_picking() -> bool:
	if _pick.is_empty():
		return false
	_pick = {}
	_pick_bar.visible = false
	view.mouse_default_cursor_shape = Control.CURSOR_ARROW
	_fill_mission()
	_show_hint()
	return true


func _picked(at: Vector2) -> void:
	if _pick.kind == "spot":
		var there: Vector2 = hand.view.to_map(at).round()
		if desk.is_outside(there):
			toast(_say("pick_on.none"))
			return
		var then: Callable = _pick.done
		stop_picking()
		then.call(there)
		return
	var rows: Array = {"place": ["areas"], "path": ["routes"], "group": ["groups"], "groups": ["groups"], "group_or_side": ["groups"], "who": ["groups"], "person": ["groups"]}.get(_pick.kind, [])
	var p: Vector2 = hand.view.to_map(at)
	var before: String = desk.layer
	desk.layer = rows[0]
	var id: String = hand.thing_under(at)
	if id != "" and not desk.row_of(id) in rows:
		id = desk.thing_at(p, 9.0 / hand.view.zoom)       # a group's sign hung in front of it
	desk.layer = before
	var done: Callable = _pick.done
	if id != "" and desk.row_of(id) in rows:
		var name: Variant = desk.name_of(id)
		if _pick.kind == "person":
			var people: Variant = desk.entry(id).get("people")
			if not people is Array or people.is_empty():
				toast(_say("pick_on.nobody"))
				return
			name = people[0]
		stop_picking()
		done.call(name)
	elif _pick.kind == "place":
		stop_picking()
		# In the middle of a town the whole town is meant, or trucks would have to stand in a small circle there.
		var made: String = desk.middle_of_town(p)
		if made == "":
			made = desk.add_area(desk.map_data.fresh("places", "", p.round()))
		if made != "":
			done.call(desk.name_of(made))
	else:
		toast(_say("pick_on.none"))


func _fill_top() -> void:
	var edits = desk.edits
	var open: bool = edits != null
	_title.text = look.plain(files.words(edits.scenario.get("title", "")), 60) if open else ""
	_title.disabled = not open
	_fit_top.call_deferred(_title.get_parent().get_parent().get_parent())
	_saved.text = "" if not open else _say("saved.yes" if is_saved() else ("saved.script" if _is_mission_saved() else ("saved.kept" if not _unkept else "saved.no")))
	_undo.disabled = not open or mode == "dry" or not edits.can_undo()
	_redo.disabled = not open or mode == "dry" or not edits.can_redo()
	_undo.tooltip_text = _say("top.undo", {"what": edits.undo_text()}) if open and edits.can_undo() else _say("top.nothing_to_undo")
	_redo.tooltip_text = _say("top.redo", {"what": edits.redo_text()}) if open and edits.can_redo() else ""
	for b in [_undo, _redo]:
		b.get_meta("sign").colour = Color(look.INK, 0.35 if b.disabled else 1.0)
	var some: Array = found.filter(func(f: Dictionary) -> bool: return open and not first_steps.covers(f))
	var bad: int = some.filter(func(f: Dictionary) -> bool: return f.level != "note").size()
	var begun: int = first_steps.left() if open and desk.work == "mission" and bad == 0 and first_steps.is_beginning() else 0
	if open and desk.work == "mission" and bad == 0:
		begun += _blanks_left if _writing != "" else 0
	var waits: int = _left_in_mission()
	var mission_waits: bool = desk.work == "map" and waits > 0
	_count.tooltip_text = _say("problems.mission", {"count": waits}) if mission_waits else ""
	_count.text = _say("problems.none_map" if mission_waits else "problems.none") if bad == 0 else (_say("problems.one") if bad == 1 else _say("problems.many", {"count": bad}))
	if _is_narrow:
		_count.tooltip_text = _count.text
		_count.text = "" if bad == 0 else str(bad)
	_count.get_meta("sign").kind = "good" if bad == 0 else "warn"
	var worst: bool = some.any(func(f: Dictionary) -> bool: return f.level == "error")
	var tone: Color = look.GOOD if bad == 0 else (look.THEIRS if worst else look.WARN)
	_count_leads_to = ""
	if begun > 0:
		_count_leads_to = first_steps.next() if first_steps.left() > 0 else _writing
		_count.text = str(begun) if _is_narrow else (_say("problems.steps_left", {"count": begun}) if begun > 1 else _say("problems.step_left"))
		_count.tooltip_text = _say("problems.steps_tip")
		_count.get_meta("sign").kind = "open"
		tone = look.ACCENT
	var no_map: bool = open and not first_steps.is_done("map")
	if no_map and desk.work == "map":
		_count.text = "" if _is_narrow else _say("info.no_map")
		_count.tooltip_text = _say("problem.no_map")
		_count.get_meta("sign").kind = "open"
		tone = look.ACCENT
	_show_no_map(no_map)
	_count.get_meta("sign").colour = tone
	parts.tint(_count, Color.TRANSPARENT if bad == 0 else tone)
	parts.ink(_save, look.INK if open and not is_saved() else look.FAINT)
	for one in _works:
		_works[one].disabled = not open or mode in ["loading", "dry"]
	_walk.text = _say("top.back" if mode in ["walking", "loading"] else ("top.walk_short" if _is_narrow else "top.walk"))
	_saved.visible = not _is_narrow
	_fill.visible = _is_narrow
	_walk.disabled = not open or mode in ["loading", "dry"]
	_play.disabled = not open or mode == "loading"
	# The dry run has a main button of its own, and so has the list of what comes next, as long as nothing can be played.
	var quiet: bool = mode == "dry" or open and first_steps.is_beginning() and first_steps.left() > 0
	if quiet != _play.has_meta("quiet"):
		parts.stand_out(_play, not quiet)
		if quiet:
			_play.set_meta("quiet", true)
		else:
			_play.remove_meta("quiet")
	_dry_button.disabled = not open or mode == "loading"
	_dry_button.set_pressed_no_signal(mode == "dry")


func _fill_layers() -> void:
	parts.clear(_layers)
	_layer_rows.clear()
	if desk.edits == null:
		return
	for group in GROUPS[desk.work]:
		# The guided first mission points at rows, so all of them are there meanwhile.
		var folded: bool = _folded_groups.has(group[0]) and not guided.on
		_layers.add_child(_group_heading(group[0], folded))
		for which in group[1]:
			if not folded or which == desk.layer:
				_layers.add_child(_layer_row(which))


# A click folds its rows away, for more room in the list below. The row at work stays.
func _group_heading(group: String, folded: bool) -> Control:
	var made := Button.new()
	made.focus_mode = Control.FOCUS_NONE
	made.tooltip_text = _say("layers.unfold" if folded else "layers.fold")
	for state in ["normal", "hover", "pressed"]:
		made.add_theme_stylebox_override(state, look.box(Color(1, 1, 1, 0.0 if state == "normal" else 0.05), 8, 2))
	var inside: HBoxContainer = look.row(0)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 8
	inside.offset_right = -4
	made.add_child(inside)
	var title: Label = look.heading(_say(group))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(title)
	made.custom_minimum_size.y = title.get_minimum_size().y + 11.0
	var press := func() -> void:
		if not _folded_groups.erase(group):
			_folded_groups[group] = true
		_fill_layers.call_deferred()
	inside.add_child(_small("right" if folded else "down", false, press, _say("layers.unfold" if folded else "layers.fold")))
	made.pressed.connect(press)
	return made


func _layer_row(which: String) -> Control:
	var row := Button.new()
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size.y = 26
	var on: bool = desk.layer == which
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = look.box(Color(look.ACCENT, 0.13) if on else Color(1, 1, 1, 0.0 if state == "normal" else 0.05), 8, 2)
		if on:
			box.border_width_left = 2
			box.border_color = look.ACCENT
		row.add_theme_stylebox_override(state, box)
	row.pressed.connect(_press_layer.bind(which))
	var hidden: bool = desk.hidden.has(which)
	var inside: HBoxContainer = look.row(2)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 10
	row.add_child(inside)
	var count: int = mission.briefing().size() if which == "briefing" else missions.missions().size() if which == "campaign" else (0 if which in mission.ALONE else desk.ids(which).size())
	if which == "people":        # those whom the pack shares stand in the list as well
		count += _others_known().size()
	# What a mission can't do without and what has something in it stands out. The rest waits quietly.
	var matters: bool = on or count > 0 or which in BASICS
	var sign: Control = parts.sign_of(which, look.ACCENT if on else look.FAINT if hidden else look.SOFT if matters else look.FAINT, 17.0)
	if sign != null:
		sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(sign)
		inside.add_child(look.gap(0, 5))
	var name: Label = look.label(_say("layer." + which), 14, look.FAINT if hidden else (look.INK if matters else look.SOFT), 560 if on else 480)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inside.add_child(name)
	var from_code: bool = desk.is_land(which) and not desk.is_drawn(which)
	var after: Label = look.label("" if count == 0 else str(count), 13, look.FAINT if from_code else look.SOFT)
	after.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	after.custom_minimum_size.x = 24
	after.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inside.offset_right = -10
	_layer_rows[which] = row
	if desk.work == "mission" and not which in mission.ON_MAP:
		inside.add_child(after)
		return row
	var locked: bool = desk.locked.has(which)
	var tools := [_small("lock" if locked else "lock_open", locked, func() -> void: desk.lock_layer(which, not locked), _say("layer.lock")),
		_small("eye_off" if hidden else "eye", hidden, func() -> void: desk.show_layer(which, hidden), _say("layer.eye"))]
	# Two signs in every row are a lot to look at. So they come with the mouse, and stay where they say something. Until then
	# a long name has their room.
	var rests := [not on and not locked, not on and not hidden]
	var show := func(near: bool) -> void:
		for i in tools.size():
			tools[i].visible = near or not rests[i]
	for one: Control in [row] + tools:
		one.mouse_entered.connect(show.bind(true))
		# From the row onto one of its signs isn't out of it.
		one.mouse_exited.connect(func() -> void: show.call(row.get_global_rect().has_point(row.get_global_mouse_position())))
	for one: Control in tools:
		inside.add_child(one)
	inside.add_child(after)
	show.call(false)
	return row


# Whoever opens a row of the land that has nothing yet wants the first one, so its tool is in the hand at once.
func _press_layer(which: String) -> void:
	_let_go()                # or the next key would still be written into the search
	desk.take_layer(which)
	if desk.is_land(which) and which != "country.starts" and desk.ids(which).is_empty() and not desk.locked.has(which) and not desk.hidden.has(which) and desk.tool.layer == "" and hand.placing.is_empty():
		desk.take_tool(which, desk.kinds(which)[0])


func _small(sign: String, strong: bool, press: Callable, tip: String) -> Button:
	var made: Button = parts.button("", press, sign, tip)
	made.custom_minimum_size = Vector2(28, 26)
	made.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	made.get_meta("sign").colour = look.ACCENT if strong else Color(look.FAINT, 0.75)
	made.get_meta("sign").scale = Vector2(0.86, 0.86)
	made.get_meta("sign").pivot_offset = Vector2(9, 9)
	return made


func _fill_strip() -> void:
	parts.clear(_strip)
	if desk.edits == null:
		return
	_tight = _is_tight()
	_wide = _tile_width()
	_strip.add_child(_tile("", "", _say("tool.select")))
	if desk.layer == "people":
		_strip.add_child(parts.button(_say("new.people"), new_entry.bind("people"), "plus"))
	for kind in desk.kinds(desk.layer):
		_strip.add_child(_tile(desk.layer, kind, desk.kind_name(desk.layer, kind)))
	# A good place is made quickest from what is there already.
	if desk.layer in ["works", "buildings", "props", "craters", "country.hills", "country.lakes", "country.fields"]:
		var ready: Button = parts.button(_say("pieces.ready"), Callable(), "plus", _say("pieces.ready_tip"))
		ready.pressed.connect(func() -> void: choose_piece(ready.get_global_rect()))
		ready.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_strip.add_child(ready)
	_fill_side()
	_fill_land_note()
	_show_hint()


# Three rows of tools would take a small window's picture away, so then they come without their names.
func _is_tight() -> bool:
	return _middle.size.x > 0.0 and _in_rows(2) < NARROW


# A little narrower if that saves another row for one or two tools.
func _tile_width() -> float:
	for rows in [1, 2]:
		if _in_rows(rows) >= NARROW:
			return minf(_in_rows(rows), WIDE)
	return WIDE


# How wide each tool can be if they stand in this many rows.
func _in_rows(rows: int) -> float:
	return floorf((_middle.size.x - 16.0) / ceilf((desk.kinds(desk.layer).size() + 1) / float(rows))) - 2.0


# Two rows, if tools that are a little narrower do for that.
func _tight_width() -> float:
	var in_row := ceilf((desk.kinds(desk.layer).size() + 1) / 2.0)
	return clampf(floorf((_middle.size.x - 16.0) / in_row) - 2.0, 40.0, 50.0)


func _tile(which: String, kind: String, text: String) -> Button:
	var made: Button = parts.toggle("", null, "", text)
	# With a drawn picture in it a tool is a little higher, or nobody could make out what the picture shows.
	var more := MODEL_MORE if not _tight and _has_models(which if which != "" else desk.layer) else 0.0
	made.custom_minimum_size = Vector2(_tight_width(), 40) if _tight else Vector2(_wide, 66 + more)
	var on: bool = desk.tool.layer == which and (which == "" or desk.tool.kind == kind)
	made.button_pressed = on
	made.pressed.connect(func() -> void:
		made.set_pressed_no_signal(on)
		# A tile that is held down while H puts the tools away counts as pressed, too, in the middle of being hidden.
		if made.is_visible_in_tree():
			desk.take_tool(which, kind))
	var picture := Control.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_preset(Control.PRESET_TOP_WIDE)
	picture.offset_bottom = 34 + more
	if which == "":
		var sign = parts.Sign.new()
		sign.kind = "select"
		sign.colour = look.INK
		sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sign.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.add_child(sign)
	elif more > 0.0:
		_show_model(picture, which, kind)
	else:
		picture.draw.connect(_draw_tile.bind(picture, which, kind))
	made.add_child(picture)
	var press: int = desk.kinds(which).find(kind) + 1 if which != "" else 0
	if not _tight and (which == "" or press in range(1, 10)):
		var keyed: Label = look.label("V" if which == "" else str(press), 11, look.ACCENT if on else look.FAINT, 560)
		keyed.position = Vector2(5, 2)
		made.add_child(keyed)
	if _tight:
		return made              # its name is in the tip, and in the line below once it is taken
	# In some languages one word is wider than the tile. Smaller letters are easier to read than half a word.
	var size := 12
	for word in text.split(" "):
		while size > 9 and look.font(500).get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > made.custom_minimum_size.x - 2.0:
			size -= 1
	var label: Label = look.label(text, size, look.INK if on else look.SOFT, 500)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.max_lines_visible = 2
	label.add_theme_constant_override("line_spacing", -3)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_top = 33 + more
	label.offset_left = 1
	label.offset_right = -1
	label.offset_bottom = -2
	made.add_child(label)
	return made


const MODELS := {"groups": "editor/unit_", "works": "editor/work_", "buildings": "editor/building_", "props": "editor/thing_"}
const SIGN_ONLY := {"groups": ["at", "mortar"]}      # there is no picture of these. They show their sign as large as the pictures beside them
const MODEL_MORE := 18.0

## Does every tool of this row have a drawn picture, or is known to do without? Half a row of pictures looks like a mistake.
func _has_models(which: String) -> bool:
	return MODELS.has(which) and desk.kinds(which).all(func(kind: String) -> bool:
		return _base_kind(which, kind) in SIGN_ONLY.get(which, []) or look.picture(MODELS[which] + _base_kind(which, kind)) != null)


## A unit type of the maker's own looks like the one it was made from.
func _base_kind(which: String, kind: String) -> String:
	return mission.kind_of_unit(kind) if which == "groups" else kind


## The drawn picture of a tool, with its sign on the map in the corner, because that is what one finds again there.
func _show_model(on: Control, which: String, kind: String) -> void:
	var base := _base_kind(which, kind)
	if base in SIGN_ONLY.get(which, []):
		on.draw.connect(func() -> void:
			on.draw_set_transform(Vector2(on.size.x * 0.5 + 4.0, 29.0), 0.0, Vector2(1.12, 1.12))
			_draw_sign(on, which, kind, Vector2.ZERO)
			on.draw_set_transform(Vector2.ZERO))
		return
	var box: Control = look.picture_box(MODELS[which] + base, Vector2.ZERO)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 22
	box.offset_top = 3
	box.offset_right = -4
	box.offset_bottom = 1
	on.add_child(box)
	on.draw.connect(func() -> void:
		on.draw_set_transform(Vector2(17.0, 40.0), 0.0, Vector2(0.62, 0.62))
		_draw_sign(on, which, kind, Vector2.ZERO)
		on.draw_set_transform(Vector2.ZERO))


## The sign of a tool is the thing itself, as it will look on the map, on a scrap of the same paper.
func _draw_tile(on: Control, which: String, kind: String) -> void:
	var broad := minf(on.size.x - 2.0, 50.0)
	var paper := Rect2((on.size.x - broad) * 0.5, 6, broad, 26)
	if which != "groups" or not symbols.is_clear():          # the box of a unit has its own paper
		on.draw_rect(paper, symbols.paper())
	_draw_sign(on, which, kind, paper.get_center())


func _draw_sign(on: Control, which: String, kind: String, middle: Vector2) -> void:
	if which == "groups":
		symbols.group(on, {"kind": mission.kind_of_unit(kind), "side": desk.side}, middle, 0.35)
		return
	var clear: bool = symbols.is_clear()
	if clear and which == "buildings" and parts.icons.has("building." + kind):
		parts.icons.draw(on, "building." + kind, middle - Vector2(12, 12.5), 24.0, symbols.INK, 0.28)
		return
	var layer: String = "places" if which in ["areas", "routes"] else which
	var entry: Dictionary = desk.map_data.fresh(layer, "path" if which == "routes" else kind, Vector2.ZERO)
	if entry.is_empty():
		return
	which = layer
	var s := 1.0
	match "box" if which == "changes" else "hill" if which in desk.map_data.BRUSHED else desk.map_data.shape_of(which, entry):
		"hill":
			entry["points"] = [[-9, 0], [9, 0]]
			entry["width"] = 22
		"line":
			entry["path" if which == "places" else "points"] = [[-20, 3], [20, 3]] if which == "works" else [[-24, 6], [-6, -2], [8, 3], [24, -6]]
			entry["width"] = 5 if which == "country.roads" else 7
			entry["facing"] = 0
			if which == "works":
				entry["rows"] = 1
			else:
				entry.erase("facing")
			if desk.map_data.about(which, entry).get("crosses", false):
				entry["points"] = [[-20, 0], [20, 0]]
				symbols.draw(on, "country.rivers", {"points": [[0, -11], [0, 11]], "width": 16}, Transform2D(0.0, middle))
		"area":
			entry["outline"] = [[-18, 2], [-8, -9], [10, -8], [19, 1], [8, 9], [-10, 9]]
			entry["density"] = 100
			entry.erase("ramps")
		"circle":
			entry["radius"] = 9
			if which == "country.towns":
				symbols.town_plan(on, middle, 10.0 if kind == "town" else 13.0, kind, 1.0)
				return
		"box":
			if which == "changes":
				entry["was"] = {"size": [16, 14], "facing": 0}
			else:
				entry["facing"] = 180
				var size: Vector2 = desk.map_data.size_of(entry)
				s = 1.0 if size.x <= 0.0 else minf(40.0 / size.x, 18.0 / size.y)
		_:
			if which == "props":
				entry["facing"] = 90
				middle += Vector2(0, -2)
				s = {"tree": 3.0, "bush": 5.0, "car": 6.0, "truck": 5.0, "bale": 9.0, "crates": 9.0}.get(kind, 1.0)
			if which == "country.starts" and clear and symbols.game_look:
				middle += Vector2(0, 1)
				s = 0.25
			elif which == "country.starts":
				middle += Vector2(-7, 12)
			else:
				middle += Vector2(0, 2)
	if which == "works":
		entry["side"] = "?"
		if clear and desk.map_data.shape_of(which, entry) != "line":
			# What stands alone is as large in its button as on a map seen from near.
			s = 3.2 if kind == "gun_nest" else 4.0
			middle += Vector2(-6 if kind == "gun_nest" else 0, -2)
			entry["facing"] = 90 if kind == "gun_nest" else 0
	if which == "country.fords":
		# A ford is nothing without its river.
		var real: Array = symbols.waters
		entry = {"at": [0, 0], "width": 16}
		symbols.waters = [{"points": PackedVector2Array([Vector2(-24, 0), Vector2(24, 0)]), "half": 4.0}]
		symbols.draw(on, "country.rivers", {"points": [[-24, 0], [24, 0]], "width": 8}, Transform2D(0.0, middle - Vector2(0, 2)))
		symbols.draw(on, which, entry, Transform2D(0.0, middle - Vector2(0, 2)))
		symbols.waters = real
		return
	symbols.draw(on, which, entry, Transform2D(0.0, Vector2(s, s), 0.0, middle))


func _fill_side() -> void:
	if desk.paints():
		_fill_brush()
		return
	if desk.tool.layer in ["buildings", "changes"] or desk.can_strew():
		_fill_side_of_houses()
		return
	if desk.layer == "country.hills" and desk.tool.layer == "":
		_side_box.visible = true
		parts.clear(_side_box)
		var rolling := _flowing()
		_side_box.add_child(parts.padded(rolling, 12, 6, 6))
		_add_roll(rolling)
		_let_flow(rolling)
		return
	_side_box.visible = desk.tool.layer in ["works", "country.starts", "groups"] and _table(desk.edits.scenario.get("sides")).size() > 1
	if not _side_box.visible:
		_fill_side_of_sight()
		return
	parts.clear(_side_box)
	var row: HBoxContainer = look.row(6)
	_side_box.add_child(parts.padded(row, 12, 6, 6))
	var name: Label = look.label(_say("tool.for"), 13, look.SOFT)
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name)
	row.add_child(parts.choice(side_choices(), desk.side, func(value: String) -> void:
		desk.side = value
		if desk.tool.layer == "groups":
			_fill_strip.call_deferred(), true))
	_side_box.reset_size()


# What the brush is set to. The same with the wheel: Shift for the width, Ctrl for the height.
func _fill_brush() -> void:
	_side_box.visible = true
	parts.clear(_side_box)
	var row := _flowing()
	_side_box.add_child(parts.padded(row, 12, 6, 6))
	var fields: Dictionary = desk.map_data.fields_of(desk.tool.layer, {"kind": desk.tool.kind})
	for f in ["width", "height", "top"].filter(func(n: String) -> bool: return fields.has(n)):
		var about: Dictionary = fields[f]
		var one: HBoxContainer = look.row(6)
		one.tooltip_text = _say("brush.%s_tip" % f)
		one.mouse_filter = Control.MOUSE_FILTER_PASS
		one.add_child(look.label(str(about.text), 13, look.SOFT))
		var pull: HSlider = _details._slider(desk.brush_value(f), about.least, about.most, about.step, func(_value: Variant) -> void: pass)
		pull.custom_minimum_size.x = 90
		var shown: Label = look.label("", 13, look.INK)
		shown.custom_minimum_size.x = 44
		var show_it := func(value: float) -> void: shown.text = "%d %s" % [roundi(value), "%" if about.type == "percent" else "m"]
		show_it.call(desk.brush_value(f))
		pull.value_changed.connect(func(value: float) -> void:
			show_it.call(value)
			if value != desk.brush_value(f):
				desk.set_brush(f, value))
		one.add_child(pull)
		one.add_child(shown)
		for part in one.get_children():
			part.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(one)
		_brush_pulls[f] = pull
	if desk.tool.layer == "country.hills" and desk.tool.kind == "hill":
		_add_roll(row)
	_let_flow(row, _side_box)


# Hills all over the map at once. Also there before a tool is taken.
func _add_roll(row: Control) -> void:
	row.add_child(parts.choice(["few", "some", "many"].map(func(n: String) -> Array: return [n, _say("roll." + n)]), desk.roll_amount,
		func(value: String) -> void: desk.roll_amount = value, true))
	row.add_child(parts.button(_say("roll.go"), desk.roll_hills, "", _say("roll.tip")))
	# The lines on Defilade's maps look like heights, and somebody will want to use them.
	if desk.ids("country.hills").is_empty() and desk.survey.has("relief"):
		var flat: Label = look.label(_say("hills.flat"), 13, look.INK)
		flat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(flat)

var _brush_pulls := {}


func _brush_turned() -> void:
	for f in _brush_pulls:
		if is_instance_valid(_brush_pulls[f]) and _brush_pulls[f].value != desk.brush_value(f):
			_brush_pulls[f].value = desk.brush_value(f)
	hand.view.refresh_over()


# Who looks, while "Sight" is on.
func _fill_side_of_sight() -> void:
	if not eyes.on or not view.visible or mode == "dry":
		return
	_side_box.visible = true
	parts.clear(_side_box)
	var row: HBoxContainer = look.row(6)
	_side_box.add_child(parts.padded(row, 12, 6, 6))
	var name: Label = look.label(_say("sight.who"), 13, look.SOFT)
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name)
	row.add_child(parts.choice([["", _say("sight.chosen")]] + side_choices(), eyes.side, func(value: String) -> void:
		eyes.side = value
		_show_hint()
		view.refresh_light()
		view.refresh_over(), true))
	_side_box.reset_size()


# One building or many, or what happens to those that the map has.
func _fill_side_of_houses() -> void:
	_side_box.visible = true
	parts.clear(_side_box)
	var row := _flowing()
	_side_box.add_child(parts.padded(row, 12, 6, 6))
	var add := func(choices: Array, now: Variant, done: Callable) -> void:
		var chosen := func(value: String) -> void:
			done.call(value)
			hand.stop()
			_show_hint()
			_fill_side.call_deferred()
		var named: Array = choices.map(func(c: String) -> Array: return [c, _say("many." + c)])
		var set_of: Control = parts.choice(named, now, chosen, true)
		var room: float = maxf(_middle.size.x - 60.0, 200.0)
		if set_of.get_combined_minimum_size().x > room:
			set_of.free()
			set_of = parts.choice(named, now, chosen)
			set_of.custom_minimum_size.x = room
		row.add_child(set_of)
	if desk.tool.layer == "changes":
		add.call(["damage", "gone"], desk.to_house, func(value: String) -> void: desk.to_house = value)
		add.call(["all", "half", "few"], desk.to_share, func(value: String) -> void: desk.to_share = value)
		if desk.to_house == "damage":
			var craters: Button = parts.check(_say("many.craters"), desk.to_craters, func(on: bool) -> void: desk.to_craters = on)
			craters.tooltip_text = _say("many.craters_tip")
			row.add_child(craters)
	elif desk.can_strew():
		add.call(["one", "row", "strewn"], {"one": "one", "street": "row", "area": "strewn"}[desk.rows.way], func(value: String) -> void: desk.rows.way = {"one": "one", "row": "street", "strewn": "area"}[value])
		if desk.rows.way == "street":
			add.call(["on", "both", "left", "right"], desk.rows.sides, func(value: String) -> void: desk.rows.sides = value)
		if desk.rows.way != "one":
			add.call(["tight", "usual", "wide"], desk.rows.gap, func(value: String) -> void: desk.rows.gap = value)
	else:
		add.call(["one", "street", "area"], desk.many.way, func(value: String) -> void: desk.many.way = value)
		if desk.many.way == "street":
			add.call(["both", "left", "right"], desk.many.sides, func(value: String) -> void: desk.many.sides = value)
		if desk.map_data.fields_of("buildings", {"kind": desk.tool.kind}).has("yard"):
			var yards: Dictionary = desk.map_data.w.fields.yard.choices
			var yard: OptionButton = parts.chooser(yards.keys().map(func(y: String) -> Array: return [y, _say("many.no_yard") if y == "none" else _say("what.yard." + y)]), desk.many.yard, func(value: String) -> void: desk.many.yard = value)
			yard.tooltip_text = _say("many.yard_tip")
			row.add_child(yard)
		if desk.many.way != "one":
			add.call(["tight", "usual", "wide"], desk.many.gap, func(value: String) -> void: desk.many.gap = value)
			var mixed: Button = parts.check(_say("many.mixed"), desk.many.mixed, func(on: bool) -> void: desk.many.mixed = on)
			mixed.tooltip_text = _say("many.mixed_tip")
			row.add_child(mixed)
			var road: Button = parts.check(_say("many.road"), desk.many.road, func(on: bool) -> void: desk.many.road = on)
			road.tooltip_text = _say("many.road_tip")
			row.add_child(road)
	_let_flow(row, _side_box)


# A row that goes on below where the window is narrow or the words are long.
func _flowing() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 14)
	row.add_theme_constant_override("v_separation", 6)
	return row


func _let_flow(row: HFlowContainer, box: Control = _side_box) -> void:
	var room: float = maxf(_middle.size.x - 60.0, 200.0)
	# As wide as its longest line, or it would cover land with nothing in it.
	var longest := 0.0
	var line := 0.0
	for child: Control in row.get_children():
		# A sentence that is longer than the map is wide goes on in the next line.
		if child is Label and child.get_combined_minimum_size().x > room:
			child.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			child.custom_minimum_size.x = room
		var wide: float = child.get_combined_minimum_size().x
		line = wide if line == 0.0 or line + 14.0 + wide > room else line + 14.0 + wide
		longest = maxf(longest, line)
	row.custom_minimum_size.x = minf(ceilf(longest) + 1.0, room)
	box.reset_size()


func side_choices() -> Array:
	return symbols.sides.map(func(n: String) -> Array: return [n, n.replace("_", " ").capitalize()])


## Says where a layer of the land comes from, because that decides what a change does.
func _fill_land_note() -> void:
	var which: String = desk.layer
	_land_note.visible = desk.has_by_itself(which) and not _side_box.visible and not is_made_land()
	if not _land_note.visible:
		return
	parts.clear(_land_note)
	var row := _flowing()
	_land_note.add_child(parts.padded(row, 12, 6, 6))
	var text: Label = look.label(_say("land.drawn" if desk.is_drawn(which) else "land.code"), 13, look.SOFT)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	if desk.is_drawn(which):
		row.add_child(parts.button(_say("land.back"), func() -> void: desk.give_back(which), "", _say("land.back_tip")))
	if not desk.is_all_drawn():
		row.add_child(parts.button(_say("land.all"), desk.own_all, "", _say("land.all_tip")))
	elif not desk.is_drawn(which):
		text.custom_minimum_size.y = 32
	_let_flow(row, _land_note)


func _fill_list() -> void:
	_fill_rows()
	_bring_row.call_deferred()


# What was chosen on the map comes into sight in the list, once. After that the maker scrolls as they like.
func _bring_row() -> void:
	var now: String = desk.chosen[-1] if not desk.chosen.is_empty() else ""
	if now == _row_brought or not is_inside_tree():
		return
	_row_brought = now
	await get_tree().process_frame
	for row in _list.get_children():
		if row.has_meta("id") and row.get_meta("id") == now and not row.is_queued_for_deletion():
			var over: Node = _list.get_parent()
			while over != null and not over is ScrollContainer:
				over = over.get_parent()
			if over != null:
				over.ensure_control_visible(row)
			return

var _row_brought := ""


func _fill_rows() -> void:
	parts.clear(_list)
	_tabs.visible = desk.work == "map"
	_find.get_parent().visible = _list_kind == "things"
	if desk.edits == null:
		return
	if _list_kind == "pieces":
		_fill_pieces()
		return
	var wanted := _find.text.strip_edges().to_lower()
	var all: Array = []
	if wanted == "":
		all = desk.ids(desk.layer)
		if desk.work == "mission" and not desk.layer in mission.ON_MAP and not desk.layer in mission.ALONE:
			var new_one: Button = parts.button(_say("new." + kind_of_new()), begin_entry.bind(kind_of_new()), "plus")
			new_one.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 38, 5))
			_list.add_child(new_one)
			if desk.layer == "triggers":
				var ready_one: Button = parts.button(_say("ready.open"), ready_made.open, "plus", _say("ready.open_tip"))
				ready_one.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 38, 5))
				_list.add_child(ready_one)
	elif desk.work == "mission":
		all = _found_in_mission(wanted)
		if _says(mission.briefing(), wanted, 0):
			_list.add_child(parts.button(_say("layer.briefing"), desk.take_layer.bind("briefing")))
	else:
		for which in desk.ORDER:
			all.append_array(desk.ids(which).filter(func(id: String) -> bool: return desk.title_of(id).to_lower().contains(wanted) or id.contains(wanted)))
	if desk.work == "mission" and all.any(func(id: String) -> bool: return mission.folder(id) != ""):
		_fill_folders(all)
		return
	for id in all.slice(0, MOST_ROWS):
		_list.add_child(_thing_row(id))
	if desk.layer == "people" and wanted == "":
		_fill_shared()
	if all.is_empty() and not desk.layer in mission.ALONE and not (desk.layer == "people" and wanted == "" and not mission.shared.is_empty()):
		_list.add_child(parts.padded(look.paragraph(_say("list.nothing" if wanted != "" else ("list.empty_story" if desk.has_sheet(desk.layer) or desk.layer == "people" else "list.empty")), 4, 13, look.FAINT), 8, 6))
	elif all.size() > MOST_ROWS:
		_list.add_child(parts.padded(look.label(_say("list.more", {"count": all.size() - MOST_ROWS}), 13, look.FAINT), 8, 6))


# Those whom the pack brings along and this mission hasn't changed.
func _others_known() -> Array:
	return mission.shared.keys().filter(func(p: Variant) -> bool: return not mission.all_of("people").has(p))


## People whom all missions of the campaign know. A click brings one in here to be changed, and that then counts everywhere.
func _fill_shared() -> void:
	for p in _others_known():
		var row: Button = parts.button(mission.title("people." + str(p)), func() -> void:
			if mission.own_person(str(p)):
				desk.choose(["people." + str(p)]), "", _say("campaign.person_tip") if missions.is_there() else "")
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_font_size_override("font_size", 13)
		row.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 8, 2))
		row.custom_minimum_size.y = 27
		var after: Label = look.label(_say("mission.shared"), 12, look.FAINT)
		after.set_anchors_preset(Control.PRESET_FULL_RECT)
		after.offset_right = -10
		after.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		after.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(after)
		_list.add_child(row)


## Everything in the mission that has these words in its name, its texts or its notes.
func _found_in_mission(wanted: String) -> Array:
	var out := []
	for row in mission.PARTS:
		for id in mission.ids(row):
			if desk.title_of(id).to_lower().contains(wanted) or id.contains(wanted) or _says(desk.entry(id), wanted, 0):
				out.append(id)
	return out


const READ := ["say", "text", "note", "about", "card", "sub", "mark", "why"]

## All that is said and written in one entry of the mission, for the list at Ctrl+K.
func words_in(value: Variant, deep := 0) -> String:
	var out := PackedStringArray()
	if value is Dictionary and deep < 12:
		for key in value:
			if value[key] is String:
				if key in READ:
					out.append(files.words(value[key]))
			else:
				out.append(words_in(value[key], deep + 1))
	elif value is Array and deep < 12:
		for one in value:
			out.append(words_in(one, deep + 1))
	return " ".join(out)


func _says(value: Variant, wanted: String, deep: int) -> bool:
	if value is Dictionary and deep < 12:
		return value.keys().any(func(key: Variant) -> bool: return key in READ and value[key] is String and files.words(value[key]).to_lower().contains(wanted) or _says(value[key], wanted, deep + 1))
	return value is Array and deep < 12 and value.any(func(one: Variant) -> bool: return _says(one, wanted, deep + 1))


func _fill_folders(all: Array) -> void:
	var by := {}
	for id in all:
		var folder: String = mission.folder(id)
		if not by.has(folder):
			by[folder] = []
		by[folder].append(id)
	var names: Array = by.keys().filter(func(n: String) -> bool: return n != "")
	if by.has(""):
		names.append("")
	var left := MOST_ROWS
	for n in names:
		var open: bool = not _folded.has(n)
		var title: Button = parts.button(n if n != "" else _say("list.no_folder"), func() -> void:
			if open:
				_folded[n] = true
			else:
				_folded.erase(n)
			_fill_list.call_deferred(), "down" if open else "right")
		title.custom_minimum_size.y = 27
		title.add_theme_font_size_override("font_size", 13)
		title.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 30, 2))
		for state in ["hover", "pressed"]:
			title.add_theme_stylebox_override(state, look.box(Color(1, 1, 1, 0.05), 30, 2))
		title.get_meta("sign").colour = look.FAINT
		title.get_meta("sign").offset_left = 6
		title.get_meta("sign").offset_right = 24
		_list.add_child(title)
		for id in by[n].slice(0, left) if open else []:
			_list.add_child(_thing_row(id, 18))
			left -= 1
	if left <= 0:
		_list.add_child(parts.padded(look.label(_say("list.more", {"count": all.size() - MOST_ROWS}), 13, look.FAINT), 8, 6))

var _folded := {}


func _thing_row(id: String, deep := 0) -> Button:
	var row: Button = parts.button(desk.title_of(id), func() -> void:
		if Input.is_key_pressed(KEY_SHIFT):
			choose_up_to(id)
		elif Input.is_key_pressed(KEY_CTRL):
			desk.choose_also(id)
		else:
			choose_thing(id))
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = true
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.custom_minimum_size.y = 27
	row.add_theme_font_size_override("font_size", 13)
	row.add_theme_stylebox_override("normal", look.box(Color(look.ACCENT, 0.16) if id in desk.chosen else Color.TRANSPARENT, 8, 2))
	row.add_theme_stylebox_override("hover", look.box(Color(look.ACCENT, 0.22) if id in desk.chosen else Color(1, 1, 1, 0.05), 8, 2))
	row.add_theme_stylebox_override("pressed", look.box(Color(1, 1, 1, 0.13), 8, 2))
	row.set_meta("id", id)
	if desk.work == "mission":
		_dress_row(row, id, deep)
	elif desk.where_is(id) != "":
		row.text = ""
		var both: HBoxContainer = look.row(8)
		both.set_anchors_preset(Control.PRESET_FULL_RECT)
		both.offset_left = 8
		both.offset_right = -8
		both.mouse_filter = Control.MOUSE_FILTER_IGNORE
		both.add_child(look.label(desk.title_of(id), 13, look.INK))
		var where: Label = look.label(desk.where_is(id), 12, look.FAINT)
		where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		where.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		where.clip_text = true
		where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		both.add_child(where)
		row.add_child(both)
		row.tooltip_text = "%s: %s" % [desk.title_of(id), desk.where_is(id)]
	return row


## With Shift in a list: everything between the last one chosen and this one, in the order of the list.
func choose_up_to(id: String) -> void:
	var all: Array = in_order(desk.ids(desk.row_of(id)))
	var from := all.find(desk.chosen[-1]) if not desk.chosen.is_empty() else -1
	var to := all.find(id)
	if from < 0 or to < 0:
		desk.choose_also(id)
		return
	var some: Array = all.slice(mini(from, to), maxi(from, to) + 1)
	desk.choose(desk.chosen.filter(func(one: String) -> bool: return not one in some) + some.filter(func(one: String) -> bool: return one != all[from]) + [all[from]])


## As the lists show them: folder by folder, and those without one last.
func in_order(all: Array) -> Array:
	var by := {}
	for id in all:
		var folder: String = mission.folder(id) if mission.part_of(id) != "" else ""
		if not by.has(folder):
			by[folder] = []
		by[folder].append(id)
	var out := []
	for f in by:
		if f != "":
			out += by[f]
	return out + by.get("", [])


## In front the colour of its side, behind it a small word: who leads it, or that it's off.
func _dress_row(row: Button, id: String, deep: int) -> void:
	var side: String = mission.side_of(id)
	var left := 8 + deep
	var ink: Color = look.OURS if side == _players_side() else look.THEIRS
	if side != "" and id.begins_with("groups.") and symbols.is_clear():
		# What kind of unit it is, as its box on the map says it.
		var kind: String = mission.drawn(id).get("base", "")
		var sign := Control.new()
		sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sign.position = Vector2(left - 1, 6)
		sign.size = Vector2(22, 16)
		sign.draw.connect(func() -> void:
			var pointed: bool = symbols.is_pointed(side)
			var box := Rect2(5, 1, 12, 14) if pointed else Rect2(1, 1, 20, 14)
			var around: PackedVector2Array = symbols.frame(box, pointed)
			sign.draw_colored_polygon(around.slice(0, -1), Color(ink, 0.14))
			symbols.unit(sign, kind, box, ink)
			if pointed:
				sign.draw_polyline(around, ink, 1.4, true)
			else:
				sign.draw_rect(box, ink, false, 1.4))
		row.add_child(sign)
		left += 28
	elif side != "" and id.begins_with("people.") and symbols.is_clear():
		var figure: Control = parts.sign_of("people", ink)
		figure.position = Vector2(left - 1, 5)
		row.add_child(figure)
		left += 24
	elif side != "":
		var spot := ColorRect.new()
		spot.color = ink
		spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spot.position = Vector2(left, 9)
		spot.size = Vector2(9, 9)
		row.add_child(spot)
		left += 17
	var about: String = mission.about(id)
	var after: Label = look.label(about, 12, look.FAINT)
	if helper_mark(id) != "":
		after = look.label(helper_mark(id), 12, _marks.ON_DARK, 560)
	var room := minf(after.get_combined_minimum_size().x * 1.05 + 2, 110.0)
	after.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	after.set_anchors_preset(Control.PRESET_FULL_RECT)
	after.anchor_left = 1.0
	after.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	after.offset_left = -8 - room
	after.offset_right = -8
	after.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(after)
	for state in ["normal", "hover", "pressed"]:
		row.get_theme_stylebox(state).content_margin_left = left
		row.get_theme_stylebox(state).content_margin_right = 14 + room
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			if not id in desk.chosen:
				desk.choose([id])
			open_entry_menu.call_deferred(row.get_global_rect().position + event.position))


## From a list, a problem or a sentence: choose it, and show where it is.
func choose_thing(id: String, spot := "") -> void:
	if (mission.part_of(id) != "") != (desk.work == "mission"):
		set_work("mission" if mission.part_of(id) != "" else "map")
	stop_picking()
	desk.choose([id])
	# The trigger that is open already: from now on Del means all of it, no longer the step that was chosen in it.
	if spot != "" or not desk.spots.is_empty():
		desk.spots = [spot] if spot != "" else []
		desk.chosen_changed.emit()
	if not desk.has_sheet(desk.layer):
		look_at_thing(id)


## What the button for something new makes in the open row. Two kinds share the row with the sounds.
func kind_of_new() -> String:
	return _mission_sheet.media.new_kind() if desk.layer == "music" else desk.layer


## "New goal" asks which one, because the text and what it needs follow from that. The others begin empty.
func begin_entry(row: String) -> void:
	if row == "goals":
		quick.ask_goal()
	else:
		new_entry(row)


## A new trigger, person and so on, with a name to begin with.
func new_entry(row: String) -> void:
	_let_go()
	if row == "unit_types":
		_ask_unit_type()
		return
	if row == "music":
		_ask_music()
		return
	if row == "sounds":
		desk.take_layer("music")
		_mission_sheet.around.ask_new()
		return
	if row == "talks":
		_begin_talk()
		return
	var called := _say("one." + mission.ONES[mission.PARTS[row][0]])
	var made := {}
	match row:
		"triggers": made = {"name": _say("new.trigger_name"), "do": []}
		"people": made = {"name": _say("new.person_name"), "side": _players_side() if _players_side() != "" else desk.side}
		"goals":
			made = {"do": "story", "text": _say("new.goal_name")}
			var led: Array = mission.led_by_players()
			if led.size() > 1:
				made["side"] = desk.side if desk.side in led else led[0]
		"values": made = {"type": "switch", "start": false}
		"seats":
			var sides: Array = mission.led_by_players()
			made = {"side": desk.side if desk.side in sides or sides.is_empty() else sides[0]}
			made["name"] = mission.new_seat_name(made.side)
			called = made.name
		"endings":
			made = {"result": "won", "title": _say("new.ending_name")}
			called = made.title
		"achievements":
			made = {"title": _say("new.achievement_name"), "ending": "won"}
			called = made.title
		"posts": made = {"name": _say("new.post_name"), "side": desk.side, "held_by": []}
	var id: String = mission.add(mission.PARTS[row][0], made, called)
	if id == "":
		toast(desk.edits.why)
		return
	if row == "triggers":
		filling(id)
	desk.choose([id])
	if row == "triggers":
		_mission_sheet.begin(id)
	else:
		_details.focus_name.call_deferred()


## A unit of one's own begins as a copy of one that is there, so that is all it asks.
func _ask_unit_type() -> void:
	blank.choose_from(Rect2(_root.size * 0.5 - Vector2(165, 200), Vector2.ZERO), mission.options("unit"), _say("unit.from_which"), func(from: String) -> void:
		var name := _say("new.unit_name", {"unit": mission.unit_name(from)}).left(48)
		var id: String = mission.add("unit_types", {"from": from, "name": name}, name)
		if id == "":
			toast(desk.edits.why)
			return
		_find_own_units()
		desk.choose([id])
		_details.focus_name.call_deferred())


## A talk begins with its first line, whose first words become its name.
func _begin_talk() -> void:
	blank._begin_talk("", func(called: String) -> void:
		desk.choose(["talks." + called])
		_mission_sheet.now().write_line.call_deferred("talks." + called, 0))


## Music begins with its file, and is called like it.
func _ask_music() -> void:
	_mission_sheet.media.tab("music").ask_tracks(Rect2(_root.size * 0.5 - Vector2(165, 200), Vector2.ZERO), func(some: Array) -> void:
		if _mission_sheet.media.tab("music").begin_with(some) != "":
			_details.focus_name.call_deferred())


## What can be done with an entry of a list.
func open_entry_menu(at: Vector2) -> void:
	if desk.chosen.is_empty():
		return
	var id: String = desk.chosen[0]
	var all := [["menu.rename", _details.focus_name], ["menu.duplicate", duplicate_chosen], ["menu.used", show_used.bind(id)]]
	if quick.can_happen(id):
		all.append(["group.when", quick.when_this.bind(Rect2(at, Vector2.ZERO))])
	if quick.can_be_goal(id):
		all.append(["group.goal", quick.ask_goal.bind(Rect2(at, Vector2.ZERO), id)])
	if mission.part_of(id) == "goals":
		all.append(["goal.next", quick.ask_goal_after.bind(id, Rect2(at, Vector2.ZERO))])
	if desk.chosen.size() > 1:
		all = [["menu.duplicate", duplicate_chosen]]
	if same_for.can(desk.chosen):
		all.append(["same_for.open", same_for.open])
	open_list_menu(at, all + [["menu.remove", remove_chosen]])


## `all`: [[key of its text, what it does], ...]. `at` in the window.
func open_list_menu(at: Vector2, list: Array) -> void:
	_close_menu()
	_menu = parts.floating()
	var all: VBoxContainer = look.column(0)
	_menu.add_child(parts.padded(all, 4, 4))
	for one in list:
		var b: Button = parts.button(_say(one[0]), func() -> void:
			_close_menu()
			one[1].call())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(200, 30)
		b.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 12, 4))
		all.add_child(b)
	_root.add_child(_menu)
	_menu.reset_size()
	_menu.position = at.min(_root.size - _menu.size - Vector2(8, 8))


# --- What the triggers do, on the map -------------------------------------------------------------

const MOST_ARROWS := 12
const PROBLEMS_HIGH := 200.0
const PROBLEMS_BRIEF := 116.0        # while something is chosen, because its panel needs the room
const TELL := 46

## [{"group", "from", "to", "text"}]: every order in a trigger that leads somewhere. Worked out from the triggers, never kept.
func arrows() -> Array:
	if _arrows_known:
		return _arrows
	_arrows_known = true
	_arrows = []
	var events: Dictionary = mission.all_of("events")
	var chains := {}
	for n in events:
		chains[n] = quick.led_by_chain("events." + str(n))
	for id in mission.ids("groups"):
		if mission.entry(id).get("order") is Dictionary:
			_find_arrows([{"order": mission.name_of(id)}.merged(mission.entry(id).order)], {}, "1" if mission.name_of(id) in chains.values() else _say("order.first"), 0)
	for n in events:
		if _arrows.size() >= 400 or not events[n] is Dictionary:
			break
		var at := _after_first_orders(events[n].get("when"))
		var when: String = tell.plain(tell.condition(events[n].get("when"), "when"))
		var before := _arrows.size()
		if chains[n] != "":
			for i in events[n].do.size():
				_find_arrows([events[n].do[i]], at, str(i + 2), 0)
		else:
			_find_arrows(events[n].get("do"), at, when if when.length() <= TELL else mission.title("events." + str(n)), 0)
		for i in range(before, _arrows.size()):
			_arrows[i]["event"] = "events." + str(n)
	return _arrows

var _arrows := []
var _arrows_known := false


# A trigger that waits until a group has done its order finds it where that order led.
func _after_first_orders(when: Variant) -> Dictionary:
	var out := {}
	for name in _named_with(when, "arrived", 0):
		var e: Variant = mission.entry("groups." + name)
		if e is Dictionary and e.get("order") is Dictionary:
			var end: Variant = quick._end_of(e.order)
			if end is Vector2:
				out[name] = end
	return out


static func _named_with(c: Variant, word: String, deep: int) -> Array:
	var out := []
	if deep > 12 or not (c is Dictionary or c is Array):
		return out
	if c is Dictionary and c.get(word) is String:
		out.append(c[word])
	for v in c.values() if c is Dictionary else c:
		out.append_array(_named_with(v, word, deep + 1))
	return out


func _find_arrows(list: Variant, at: Dictionary, text: String, deep: int) -> void:
	for step in list if list is Array and deep < 8 else []:
		if not step is Dictionary:
			continue
		var group: Variant = step.get("order")
		if group is String and mission.entry("groups." + group) != null:
			var from: Variant = at.get(group, mission.stands("groups." + group))
			var to := PackedVector2Array()
			for key in ["along", "place"]:
				if step.get(key) is String:
					to.append_array(desk.points_of("places." + step[key]))
			if from is Vector2 and not to.is_empty():
				_arrows.append({"group": "groups." + group, "from": from, "to": to, "text": text})
				at[group] = to[-1]
		for key in tell.inside(step):
			if key != "aside":
				_find_arrows(step.get(key), at, text, deep + 1)


# With many of them, only those of the chosen groups.
func _draw_arrows(on: Control, plan: Control = null, shown: Control = plan) -> void:
	if mode == "dry" and plan == null:
		dry.draw_ways(on)
		return
	if desk.edits == null or plan == null and (desk.work != "mission" or desk.hidden.has("groups")):
		return
	if plan == null:
		_draw_moving_areas(on, shown)
		_draw_sounds(on, shown)
	var all := arrows()
	var few := all.filter(func(a: Dictionary) -> bool: return view.chosen.has(a.group))
	if few.is_empty() and all.size() <= MOST_ARROWS:
		few = all
	var told := {}
	var seen := Rect2(Vector2.ZERO, on.size).grow(40.0)
	var edge := PackedVector2Array([seen.position, Vector2(seen.end.x, seen.position.y), seen.end, Vector2(seen.position.x, seen.end.y)])
	for a in few.slice(0, 40):
		var line: PackedVector2Array = shown.on_screen(PackedVector2Array([a.from]) + a.to)
		var colour: Color = symbols.side_colour(mission.side_of(a.group))
		if link.tools.marks.has(a.get("event", "")):
			colour = _marks.ON_PAPER
		var strong: bool = view.chosen.has(a.group)
		colour.a = 0.95 if strong else 0.5
		var first := line[0].direction_to(line[1])
		if line[0].distance_to(line[1]) < 40.0:
			continue
		line[0] += first * 26.0
		for i in line.size() - 1:
			# In 3D a line can be a million pixels long: thousands of dashes that nobody sees.
			for part in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([line[i], line[i + 1]]), edge):
				on.draw_dashed_line(part[0], part[-1], colour, 2.0, 8.0)
		var back := line[-1].direction_to(line[-2])
		if back != Vector2.ZERO and seen.has_point(line[-1]):
			on.draw_colored_polygon(PackedVector2Array([line[-1], line[-1] + back.rotated(0.42) * 14.0, line[-1] + back.rotated(-0.42) * 14.0]), colour)
		var spot := Vector2i(line[0].lerp(line[1], 0.5) / 24.0)
		if (strong or few.size() <= 6) and shown.zoom > 0.4 and not told.has(spot):
			told[spot] = true
			var text: String = a.text
			# How far and how long, where there is room for it.
			if strong and line[0].distance_to(line[1]) > look.px(190):
				var long: float = desk.map_data.length_of(PackedVector2Array([a.from]) + a.to)
				var units: Variant = _table(desk.entry(a.group)).get("units")
				text = "%s, %d m, %s" % [text, roundi(long), desk.time_for(long, units is Array and not units.is_empty() and units.all(mission.is_vehicle), true)]
			shown.say_along(on, line, text, colour.darkened(0.25) if strong else Color(colour.darkened(0.3), 0.8), strong)


# How far a sound is heard, around the area it comes from, while that one or a trigger that names it is chosen.
func _draw_sounds(on: Control, shown: Control) -> void:
	if desk.chosen.size() != 1:
		return
	var id: String = desk.chosen[0]
	var some := []
	if mission.part_of(id) == "places":
		some = _mission_sheet.sounds_at(mission.name_of(id)).map(func(s: String) -> Array: return [s, mission.name_of(id)])
	elif mission.part_of(id) in ["events", "own_steps"]:
		var asked := JSON.stringify(mission.entry(id))
		for n in mission.all_of("sounds"):
			var e: Variant = mission.entry("sounds." + str(n))
			if e is Dictionary and e.get("at") is String and asked.contains('"%s"' % n):
				some.append(["sounds." + str(n), e.at])
	for one in some.slice(0, 4):
		var place: Variant = mission.entry("places." + one[1])
		if not place is Dictionary or not desk.map_data.is_point(place.get("at")):
			continue
		var reach: Variant = mission.entry(one[0]).get("reach")
		var r: float = desk.map_data.width_of("places", place) * 0.5 + clampf(float(reach) if reach is float or reach is int else 200.0, 1.0, 2000.0)
		var ring := PackedVector2Array()
		for i in 65:
			ring.append(desk.map_data.point(place.at) + Vector2.from_angle(TAU * i / 64.0) * r)
		var line: PackedVector2Array = shown.on_screen(ring)
		var colour: Color = Color(symbols.INK, 0.6)
		var seen := Rect2(Vector2.ZERO, on.size).grow(20.0)
		for i in line.size() - 1:
			if i % 2 == 0 and not i in [46, 48] and (seen.has_point(line[i]) or seen.has_point(line[i + 1])):
				on.draw_line(line[i], line[i + 1], colour, 1.8, true)
		if line.size() > 50:
			shown.say_along(on, PackedVector2Array([line[47], line[49]]), say_heard(one[0]), colour, true)


func say_heard(sound_: String) -> String:
	return _say("around.heard_to_here", {"what": mission.title(sound_)})


# An area that goes along with somebody isn't on the map by itself. How far it reaches is shown around them while it, the
# group or a trigger that asks about it is chosen.
func _draw_moving_areas(on: Control, shown: Control) -> void:
	if desk.chosen.size() != 1:
		return
	var id: String = desk.chosen[0]
	var places: Dictionary = mission.all_of("places")
	var asked := JSON.stringify(mission.entry(id)) if mission.part_of(id) in ["events", "own_steps", "goals"] else ""
	for n in places:
		if not places[n] is Dictionary or not places[n].get("around") is String:
			continue
		var who: String = places[n].around
		var group: String = "groups." + who if mission.entry("groups." + who) != null else mission.group_with(who)
		if group == "" or not id in ["places." + str(n), group, "people." + who] and not asked.contains('"%s"' % n):
			continue
		var stands: PackedVector2Array = desk.points_of(group)
		if stands.is_empty():
			continue
		var r: float = desk.map_data.width_of("places", places[n]) * 0.5
		var ring := PackedVector2Array()
		for i in 49:
			ring.append(stands[0] + Vector2.RIGHT.rotated(TAU * i / 48.0) * r)
		var line: PackedVector2Array = shown.on_screen(ring)
		for i in range(0, 48, 2):
			on.draw_line(line[i], line[i + 1], symbols.side_colour(mission.side_of(group)), 2.0, true)


# --- Quick ways to a trigger ---------------------------------------------------------------------

## What a blank can also take inside the open trigger: whoever set it off, who was noticed, and the blanks of an own step.
## Names for several groups are among them where this `field` of a word can ask about all of them at once.
func blanks_for(kind: String, field := "", about := {}) -> Array:
	if desk.chosen.size() != 1:
		return []
	var e: Variant = mission.entry(desk.chosen[0])
	if e == null:
		return []
	var out := []
	if field != "" and field in about.get("lists", []):
		for n in mission.lists():
			out.append([n, mission.readable(n), _say("lists.one"), "", "whole"])
	if mission.part_of(desk.chosen[0]) == "own_steps":
		for n in e.blanks if e.get("blanks") is Dictionary else {}:
			if str(e.blanks[n]) == kind or kind in ["who", "groups", "group_or_side"] and str(e.blanks[n]) == "group" or kind == "anything":
				out.append(["$" + str(n), str(n).replace("_", " "), _say("blank.of_step")])
	elif mission.part_of(desk.chosen[0]) == "events" and _asks(e.get("when"), "notices", 0):
		if kind in ["who", "group", "group_or_side"]:
			out.append(["$seen", tell.value_text("group", "$seen"), ""])
		elif kind == "place":
			out.append(["$seen_at", tell.value_text("place", "$seen_at"), ""])
	return out


static func _asks(c: Variant, word: String, deep: int) -> bool:
	if c is Dictionary and deep < 12:
		return c.has(word) or c.values().any(func(v: Variant) -> bool: return _asks(v, word, deep + 1))
	return c is Array and deep < 12 and c.any(func(v: Variant) -> bool: return _asks(v, word, deep + 1))


func show_used(id: String) -> void:
	var all: Array = mission.used_by(id)
	if all.is_empty():
		toast(_say("used.nowhere", {"what": desk.title_of(id)}))
		return
	var seen := {}
	for one in all:
		seen[one.id] = true
	ask_people(_say("used.title", {"what": desk.title_of(id)}), "\n".join(seen.keys().slice(0, 12).map(func(one: String) -> String: return desk.kind_name(mission.part_of(one), "") + ": " + desk.title_of(one) if mission.part_of(one) != "" else (_say("layer.briefing") if one == "briefing" else _say("lists.title")))), [[_say("close"), Callable()]])


## Deletes what is chosen. If triggers or others name it, that is said first, because they will have a gap afterwards.
func _some_names(all: Array) -> String:
	return ", ".join(all.slice(0, 6).map(desk.title_of)) + (" …" if all.size() > 6 else "")


## Also what makes no sense without it (`with_it.gd`), in one step back.
func _remove_with_it(some: Array, plan: Dictionary) -> void:
	mission._as_one(_say("do.remove", {"count": some.size() + plan.gone.size()}), func() -> void:
		for id in plan.changed:
			mission.put(id, plan.changed[id])
		mission.remove(some + plan.gone))
	desk.choose([])


func remove_chosen() -> void:
	if desk.work == "mission" and desk.chosen.size() > 0 and not desk.chosen_locked():
		var gone: Array = desk.chosen
		var users := {}
		for id in gone:
			for one in mission.used_by(id):
				if not one.id in gone:
					users[one.id] = true
		if not users.is_empty():
			var text := _say("used.remove_text", {"by": _some_names(users.keys())})
			var plan: Dictionary = late.call("with_it").new().plan(desk.edits.scenario, gone, desk.edits.mentions, desk.map_data)
			var answers := [[_say("used.remove_only"), desk.remove], [_say("pick.cancel"), Callable()]]
			if plan.steps > 0 or not plan.gone.is_empty():
				var goes := []
				if plan.steps > 0:
					goes.append(_say("used.steps_one" if plan.steps == 1 else "used.steps", {"count": plan.steps, "in": _some_names(plan.changed.keys())}))
				if not plan.gone.is_empty():
					goes.append(_some_names(plan.gone))
				text += "\n\n" + _say("used.with_it", {"what": ", ".join(goes)})
				answers.push_front([_say("used.remove_all"), _remove_with_it.bind(gone.duplicate(), plan)])
			ask_people(_say("used.remove", {"what": desk.title_of(gone[0]) if gone.size() == 1 else _say("many.count", {"count": gone.size()})}), text, answers)
			return
	desk.remove()


# The player's own pieces first, then those that come with the Box.
func _fill_pieces() -> void:
	var own: Array = desk.pieces.list(pieces_folder)
	_fill_piece_rows(own)
	var ready := _ready_pieces()
	_list.add_child(parts.padded(look.heading(_say("pieces.ready"), look.SOFT), 8, 12, 8, 4))
	_fill_piece_rows(ready.filter(func(one: Dictionary) -> bool: return not one.get("land", false)))
	_list.add_child(parts.padded(look.heading(_say("pieces.land"), look.SOFT), 8, 12, 8, 4))
	_fill_piece_rows(ready.filter(func(one: Dictionary) -> bool: return one.get("land", false)))
	if own.is_empty():
		_list.add_child(parts.padded(look.paragraph(_say("pieces.none"), 6, 13, look.FAINT), 8, 12))


func _ready_pieces() -> Array:
	var ready: Array = desk.pieces.list(home.path_join("pieces"))
	for one in ready:
		var key: String = "map.piece." + one.file.get_file().get_basename()
		if look.words.has(key):
			one.name = look.say(key)
			one.about = look.say(key + ".about")
	return ready


## Every piece that can be placed: the player's own, then those that come with the Box.
func all_pieces() -> Array:
	return (desk.pieces.list(pieces_folder) + _ready_pieces()).filter(func(one: Dictionary) -> bool: return not one.get("broken", false))


# What the ready-made ones are for. One that is in no list comes last.
const PURPOSES := {"hold": ["strongpoint", "roadblock", "walled_farm", "ridge_and_pass"], "near": ["gully", "shelled_crossroads", "orchard", "wooded_knoll", "horseshoe", "valley", "column"],
	"look": ["depot", "hay_field", "farmland", "pond_and_marsh"]}

## All pieces in one list, by what they are for. The chosen one goes into the hand.
func choose_piece(near: Rect2) -> void:
	var all := []
	var own: Array = desk.pieces.list(pieces_folder).filter(func(one: Dictionary) -> bool: return not one.get("broken", false))
	for one in own:
		all.append([one.file, one.name, "", _say("list.pieces"), _picture_in.bind(one.file)])
	var ready := _ready_pieces().filter(func(one: Dictionary) -> bool: return not one.get("broken", false))
	for purpose in PURPOSES:
		for name in PURPOSES[purpose]:
			for one in ready:
				if one.file.get_file().get_basename() == name:
					all.append([one.file, one.name, one.get("about", ""), _say("pieces.for." + purpose), _picture_in.bind(one.file)])
	for one in ready:
		if not all.any(func(row: Array) -> bool: return row[0] == one.file):
			all.append([one.file, one.name, "", _say("pieces.ready"), _picture_in.bind(one.file)])
	blank.choose_from(near, all, _say("list.search"), hold_piece)


## Takes the piece in this file into the hand, so that the next click places it.
func hold_piece(file: String) -> void:
	var read: Dictionary = desk.pieces.read(file)
	if not read.get("piece") is Dictionary or read.piece.is_empty():
		toast(_say("pieces.broken", {"what": file.get_file().get_basename(), "why": ""}))
		return
	_toast_left = minf(_toast_left, 0.4)         # what to do with the piece stands in the same place
	hand.hold_copy(read.piece, true, ALONG.get(file.get_file().get_basename(), -1) if file.begins_with(home) else -1)
	_show_hint()

# These are made for a road, and so it runs in them, in degrees.
const ALONG := {"roadblock": 0, "column": 90}


func _fill_piece_rows(all: Array) -> void:
	for one in all:
		if one.get("broken", false):
			var why: Array = one.get("found", [])
			_list.add_child(parts.padded(look.paragraph(_say("pieces.broken", {"what": one.name, "why": str(why[0].get("text", "")) if not why.is_empty() else ""}), 4, 13, look.WARN), 8, 6))
			continue
		var row := Button.new()
		row.focus_mode = Control.FOCUS_NONE
		row.custom_minimum_size.y = 64
		row.tooltip_text = look.plain(one.get("about", ""), 200)
		row.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT))
		row.add_theme_stylebox_override("hover", look.box(Color(1, 1, 1, 0.06)))
		row.add_theme_stylebox_override("pressed", look.box(Color(1, 1, 1, 0.1)))
		var inside: HBoxContainer = look.row(10)
		inside.set_anchors_preset(Control.PRESET_FULL_RECT)
		inside.offset_left = 8
		inside.offset_top = 5
		inside.offset_bottom = -5
		row.add_child(inside)
		var read: Dictionary = desk.pieces.read(one.file)
		if not read.get("piece") is Dictionary or read.piece.is_empty():
			continue
		inside.add_child(_picture_of(read.piece))
		var words: VBoxContainer = look.column(1)
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name: Label = look.label(one.name, 14, look.INK, 540)
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(name)
		words.add_child(look.label(_say("pieces.size_one" if int(one.get("things", 0)) == 1 else "pieces.size", {"count": int(one.get("things", 0)), "wide": roundi(one.size[0]), "deep": roundi(one.size[1])}), 12, look.FAINT))
		inside.add_child(words)
		row.pressed.connect(hold_piece.bind(one.file))
		_list.add_child(row)


func _picture_in(file: String) -> Control:
	var read: Dictionary = desk.pieces.read(file)
	return _picture_of(read.piece) if read.get("piece") is Dictionary and not read.piece.is_empty() else null


func _picture_of(piece: Dictionary) -> Control:
	var made: Control = scripts.map_view.new()
	made.look = look
	made.symbols = symbols
	made.map_data = desk.map_data
	made.plain = true
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.custom_minimum_size = Vector2(72, 54)
	var laid = desk.lay_out(piece, 0, false)
	var things := []
	var area := Rect2()
	for id in laid.ids():
		var which: String = desk.layer_of(id)
		things.append([id, which, laid.entry(id)])
		var one: Rect2 = desk.map_data.bounds_of(which, laid.entry(id))
		area = one if things.size() == 1 else area.merge(one)
	made.things = func() -> Array: return things
	made.resized.connect(func() -> void: made.fit(area, 6.0))
	return made


func _fit_problems() -> void:
	_problem_scroll.custom_minimum_size.y = minf(_problems.get_combined_minimum_size().y, PROBLEMS_HIGH if _problems_for.is_empty() else PROBLEMS_BRIEF)


func _fill_problems() -> void:
	parts.clear(_problems)
	var some: Array = found.filter(func(f: Dictionary) -> bool: return not first_steps.covers(f))
	# While the maker works on something, the panel above needs the room. Then the others say in one line that they are there.
	var brief: bool = not desk.chosen.is_empty() and some.size() > 1
	_problems_for = desk.chosen.duplicate()
	_helped = {}
	var whole := 0
	for f in some.slice(0, 60):
		var own: bool = str(f.get("id", "")) in desk.chosen and whole == 0
		whole += 1 if own else 0
		_problems.add_child(_problem_row(f, brief and not own))
	if some.is_empty():
		_problems.add_child(parts.padded(look.paragraph(_say("problem.no_map" if not first_steps.is_done("map") else "problems.good" if desk.work == "map" else ("problems.good_mission" if found.is_empty() else "problems.good_so_far")), 3, 13, look.FAINT), 8, 2))
	var waits := _left_in_mission()
	if desk.work == "map" and waits > 0:
		_problems.add_child(parts.button(_say("problems.to_mission", {"count": waits}), set_work.bind("mission"), "", "Ctrl+2"))


# What a mission still needs, seen from the side of the map: the steps of the list while there is one, or else its mistakes.
var _no_map: Label

# Empty paper where the land will be: says what is missing.
func _show_no_map(on: bool) -> void:
	if _no_map == null:
		if not on:
			return
		_no_map = look.paragraph(_say("problem.no_map"), 4, 16, Color(0.2, 0.22, 0.25), 600)
		_no_map.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_no_map.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_no_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_no_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 60)
		view.add_child(_no_map)
	_no_map.visible = on


func _left_in_mission() -> int:
	return maxi(first_steps.left(), 1) if _mission_errors > 0 and desk.edits != null and first_steps.is_beginning() else _mission_errors


var _helped := {}                # what is missing and has its buttons in the list already
var _problems_for := []            # what was chosen when they were listed

func _problem_row(f: Dictionary, brief := false) -> Control:
	var row := PanelContainer.new()
	var usual: StyleBoxFlat = look.box(Color.TRANSPARENT, 8, 2 if brief else 6)
	var lit: StyleBoxFlat = look.box(Color(1, 1, 1, 0.06), 8, 2 if brief else 6)
	row.add_theme_stylebox_override("panel", usual)
	var inside: HBoxContainer = look.row(10)
	row.add_child(inside)
	var mark = parts.Sign.new()
	mark.kind = "" if f.level == "note" else "warn"
	mark.colour = {"error": look.THEIRS, "warning": look.WARN}.get(f.level, look.FAINT)
	mark.custom_minimum_size = Vector2(18, 18)
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(mark)
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(words)
	var id := str(f.get("id", ""))
	if f.has("test"):
		words.add_child(look.label(_say("problems.test", {"name": mission.readable(f.test)}), 13, look.SOFT, 560))
	elif id != "" and desk.entry(id) != null:
		words.add_child(look.label(desk.title_of(id), 13, look.SOFT, 560))
	elif id.begins_with(desk.LAND):
		words.add_child(look.label(_say("layer." + desk.layer_of(id)), 13, look.SOFT, 560))
	elif f.get("where", "") != "":
		var row_there: String = _row_for(f)
		words.add_child(look.label(_say("layer." + row_there) if row_there != "" else desk.called("work." + str(f.where), str(f.where)), 13, look.SOFT, 560))
	var text: Label = look.paragraph(f.get("text", ""), 5, 13, look.INK)
	text.custom_minimum_size.x = 240
	words.add_child(text)
	if brief:
		var both := PackedStringArray(words.get_children().map(func(one: Label) -> String: return one.text))
		parts.clear(words)
		var one_line: Label = look.label(": ".join(both).replace("\n", " "), 13, look.SOFT)
		one_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(one_line)
		row.tooltip_text = ": ".join(both)
	# What is missing in many places is mended for all of them at once, so the first one has the buttons.
	var lost: String = mend.lost_by(f) if not brief else ""
	var some: Control = mend.buttons(f) if not brief and not _helped.has(lost) else null
	if lost != "":
		_helped[lost] = true
	if some != null:
		words.add_child(look.gap(2))
		words.add_child(some)
	if id != "" or f.get("at") is Array or _row_for(f) != "" or f.has("test"):
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.mouse_entered.connect(func() -> void: row.add_theme_stylebox_override("panel", lit))
		row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", usual))
		row.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_go_to_problem(f))
	return row


# What is wrong with a mission as a whole, or with a seat, has no place of its own: the list where it can be mended.
func _row_for(f: Dictionary) -> String:
	var part := str(f.get("where", "")).get_slice(".", 0).get_slice("[", 0)
	return WHERE_ELSE.get(part, "") if desk.work == "mission" else ""


func _go_to_problem(f: Dictionary) -> void:
	if f.has("test"):
		dry_run(f.test)
		return
	var id := str(f.get("id", ""))
	if id.begins_with("sides."):
		_go_to_side(f)
		return
	var known: bool = id != "" and desk.entry(id) != null
	if not known and _row_for(f) != "":
		_let_go()
		desk.take_tool("", "")
		desk.choose([])
		desk.take_layer(_row_for(f))
		if _row_for(f) == "music" and _mission_sheet.media != null:
			_mission_sheet.media.show_tab("music")
	elif id != "" and desk.entry(id) != null:
		var which: String = desk.row_of(id)
		if desk.hidden.has(which):
			desk.show_layer(which, true)
		desk.take_tool("", "")
		choose_thing(id, _step_of(str(f.get("spot", ""))))
	elif symbols.is_point(f.get("at")):
		show_spot(Vector2(f.at[0], f.at[1]))


# A side stands on no list: its goals and roles do, and the rest is among the settings of the mission.
func _go_to_side(f: Dictionary) -> void:
	_let_go()
	desk.take_tool("", "")
	desk.choose([])
	set_work("mission")
	var raw := str(f.get("raw", ""))
	if raw.contains("has no goal"):
		desk.take_layer("goals")
	elif raw.contains("has no seat"):
		desk.take_layer("seats")
	else:
		_details.mission_details.settings_open = true
		_details.fill()


## The step or condition that a spot lies in: "do.1.then.0" for "do.1.then.0.place".
func _step_of(spot: String) -> String:
	while spot != "" and not mission.last_of(spot).is_valid_int() and spot != "when":
		spot = mission.parent_of(spot)
	return spot


func look_at_thing(id: String) -> void:
	if mission.part_of(id) == "people":
		id = mission.group_with(mission.name_of(id))
	var which: String = desk.layer_of(id)
	if id == "" or desk.points_of(id).is_empty():
		return
	var area: Rect2 = desk.map_data.bounds_of(which, desk.drawn(id))
	if which == "groups":
		area = area.grow(20.0)
	if shows_3d():
		_send_camera(area.get_center())
	if view.visible and (not view.seen(-30.0).encloses(area) or maxf(area.size.x, area.size.y) * view.zoom < 12.0):
		view.zoom = clampf(view.zoom, 0.8, 3.0) if area.size.length() * view.zoom < view.size.y * 0.8 else view.zoom
		if (area.size * view.zoom).x > view.size.x or (area.size * view.zoom).y > view.size.y:
			view.fit(area)
		view.go_to(area.get_center())


## Goes there and puts a ring around it for a moment, for places that can't be chosen.
func show_spot(p: Vector2, reach := 0.0) -> void:
	if reach > 0.0:
		go_to_area(Rect2(p, Vector2.ZERO).grow(maxf(reach * 1.6, 160.0)))
	else:
		go_to(p)
	_spot = {"at": p, "reach": maxf(reach, 12.0)}
	var now := _spot
	_refresh_spot()
	_root.get_tree().create_timer(SPOT_SECONDS).timeout.connect(func() -> void:
		if is_same(_spot, now):
			_spot = {}
			_refresh_spot())

const SPOT_SECONDS := 3.0
var _spot := {}


func _refresh_spot() -> void:
	view.refresh_over()
	if hand.view != view:
		hand.view.refresh_over()


# The ring lies on the ground, so in 3D it is an ellipse.
func _draw_spot(on: Control, there: Control) -> void:
	if _spot.is_empty():
		return
	var ring := PackedVector2Array()
	for i in 65:
		ring.append(there.to_screen(_spot.at + Vector2.from_angle(TAU * i / 64.0) * _spot.reach))
	on.draw_polyline(ring, Color(symbols.PAPER, 0.9), 6.0, true)
	on.draw_polyline(ring, look.ACCENT, 3.0, true)


func go_to(p: Vector2) -> void:
	if shows_3d():
		_send_camera(p)
	if view.visible:
		view.zoom = maxf(view.zoom, 1.2)
		view.go_to(p)


# --- What the desk says --------------------------------------------------------------------------

func _mark_chosen() -> void:
	view.chosen = {}
	for id in desk.chosen:
		view.chosen[id] = true
		if mission.part_of(id) == "people":
			view.chosen[mission.group_with(mission.name_of(id))] = true
	field_view.chosen = view.chosen
	field_view.refresh()
	_overview.map.chosen = view.chosen


func _chosen_changed() -> void:
	var here_too: bool = not desk.more_comes and not _all_comes
	if _no_longer_writing():
		check.call_deferred()
	hand.point = -1
	_mark_chosen()
	view.refresh()
	if found.size() > 1 and _problems_for != desk.chosen:
		_fill_problems.call_deferred()          # later, because the click may have been on one of them
	if here_too:
		_details.fill()
	if here_too and _mission_sheet.visible:
		_mission_sheet.fill()
	for row in _list.get_children():
		if row.has_meta("id"):
			var on: bool = row.get_meta("id") in desk.chosen
			row.get_theme_stylebox("normal").bg_color = Color(look.ACCENT, 0.16) if on else Color.TRANSPARENT
			row.get_theme_stylebox("hover").bg_color = Color(look.ACCENT, 0.22) if on else Color(1, 1, 1, 0.05)
	_show_hint()


func _layer_changed() -> void:
	if _all_comes:
		return
	_fill_mission(not desk.more_comes)
	_fill_layers()
	_fill_strip()
	_fill_list()
	if not desk.more_comes:
		_details.fill()
	_show_field()
	view.refresh()
	if mode == "walking":
		_show_hint()
	_show_row()


# The row at work can lie further down, when Ctrl+K, a problem or a sentence has led there.
func _show_row() -> void:
	if not is_inside_tree():
		return
	for i in 2:
		await get_tree().process_frame           # until the rows have their places
	var row: Variant = _layer_rows.get(desk.layer)
	if is_instance_valid(row) and row is Control and row.is_visible_in_tree():
		_layers_in.ensure_control_visible(row)


func _tool_changed() -> void:
	hand.draft.clear()
	if desk.tool.layer != "" and hand.measuring:
		hand.stop()
	# What a tool said to do is over with it, and a new tool says what to do in the same place. Something said
	# together with taking the tool stays.
	if (_toast_of_tool if desk.tool.layer == "" else Time.get_ticks_msec() - _toast_since > 1500):
		_toast_left = minf(_toast_left, 0.4)
	_fill_strip()
	_details.fill()
	view.mouse_default_cursor_shape = Control.CURSOR_ARROW if desk.tool.layer == "" else Control.CURSOR_CROSS
	view.refresh_over()


func _show_where(p: Vector2) -> void:
	_where_text.text = "%d, %d" % [roundi(p.x), roundi(p.y)]
	_where.visible = not _mission_sheet.visible
	if eyes.on:
		if not eyes.has_eyes():
			view.refresh_light()
		view.refresh_over()


## "1 step left" was pressed: the first one that is missing begins, or the trigger opens that still has empty blanks.
func _go_to_step(which: String) -> void:
	if desk.entry(which) != null:
		choose_thing(which)
		return
	_let_go()
	first_steps.do_it(which)

var _count_leads_to := ""        # a step of the list of what comes next, or a trigger, "" while the button shows the problems


func _show_hint() -> void:
	_fill_hint()
	_hint.tooltip_text = _hint.text          # a small window or a long language cuts it


func _fill_hint() -> void:
	if not _pick.is_empty():
		_hint.text = ""              # the bar above says it
		return
	if by_keys.part != null:
		_hint.text = _say("hint.by_keys")
		return
	if aim.hint() != "":
		_hint.text = _say(aim.hint())
		return
	if hand.measuring:
		_hint.text = _say("hint.measure")
		return
	if eyes.on and not is_in_3d() and hand.placing.is_empty() and desk.tool.layer == "" and not _mission_sheet.visible:
		_hint.text = _say("hint.sight_side" if eyes.side != "" else "hint.sight" if desk.chosen.is_empty() else "hint.sight_chosen")
		return
	var key := "hint.select"
	if is_in_3d() and desk.work == "map" and hand.placing.is_empty() and desk.tool.layer == "" and desk.chosen.is_empty():
		key = "hint.walking_land" if desk.is_land(desk.layer) else "hint.walking"
	elif mode == "dry":
		key = "hint.dry"
	elif is_in_3d() and desk.work == "mission" and hand.placing.is_empty() and desk.tool.layer == "" and desk.chosen.is_empty() and not _mission_sheet.visible:
		key = "hint.walking_mission"
	elif not hand.placing.is_empty():
		key = "hint.copy"
	elif _mission_sheet.visible:
		_hint.text = _mission_sheet.hint()
		return
	elif desk.tool.layer == "changes":
		key = "hint.changes" if desk.to_house == "damage" else "hint.changes_gone"
	elif desk.tool.layer == "country.fords":
		key = "hint.ford"
	elif desk.tool.layer == "country.hills":
		key = "hint.hollow" if desk.tool.kind == "hollow" else "hint.hill"
	elif desk.tool.layer == "country.fields":
		key = "hint.field"
	elif desk.tool.layer == "country.lakes":
		key = "hint.marsh" if desk.tool.kind == "marsh" else "hint.lake"
	elif desk.plans_many():
		key = ("hint.street" if desk.way_of_many() == "street" else "hint.houses_area") if desk.tool.layer == "buildings" else "hint.row" if desk.way_of_many() == "street" else "hint.strewn"
	elif desk.tool.layer == "props" and desk.tool.kind == "clearing":
		key = "hint.clearing"
	elif desk.crosses():
		key = "hint.bridge"
	elif desk.tool.layer != "":
		key = {"line": "hint.line", "area": "hint.area", "circle": "hint.circle"}.get(desk.tool_shape(), "hint.spot")
		if key == "hint.spot" and desk.tool.layer != "groups" and not desk.map_data.fields_of(desk.tool.layer, {"kind": desk.tool.kind}).has("facing"):
			key = "hint.spot_only"     # a tree has no front
	elif desk.chosen.size() == 1 and desk.layer_of(desk.chosen[0]) == "country.hills":
		key = "hint.hill_chosen"
	elif desk.chosen.size() == 1 and desk.layer_of(desk.chosen[0]) == "country.lakes":
		key = "hint.lake_chosen"
	elif desk.chosen.size() == 1 and desk.shape_of(desk.chosen[0]) in ["line", "area"]:
		key = "hint.bend"
	elif desk.work == "mission" and not desk.chosen.is_empty():
		key = "hint.person" if desk.layer == "people" else ("hint.group" if desk.layer == "groups" else "hint.place")
	elif desk.work == "mission":
		key = "hint.mission"
	elif not desk.chosen.is_empty():
		key = "hint.chosen"
	_hint.text = _say(key)


func _name_on_map(id: String) -> String:
	var entry = desk.entry(id)
	if not entry is Dictionary:
		return dry.name_of(id, "") if mode == "dry" and desk.layer_of(id) == "groups" else ""        # somebody above brought them in
	if desk.layer_of(id) == "country.starts":
		return str(entry.get("side", "")).replace("_", " ").capitalize()
	if desk.layer_of(id) == "country.hills":
		if desk.chosen == [id]:
			return ""       # its arrow says how high it is
		# How high it really gets, because it gives way to houses and roads.
		var high := roundi(hills.height(desk.map_data.middle_of("country.hills", entry)))
		return "%d m" % high if high > 0 and entry.get("kind") != "hollow" else ""
	if mode == "dry" and desk.layer_of(id) == "groups":
		return dry.name_of(id, desk.title_of(id))
	if desk.layer_of(id) == "groups":
		return desk.title_of(id) + (", " + _say("mission.waits") if mission._yes(entry.get("waits")) else "")
	if desk.layer_of(id) == "places" or entry.has("name"):
		return desk.title_of(id)
	return ""


## Says something in the place of the hint below the map, so that it lies on nothing. A long one has the whole foot for that while.
## On the first page, which has no foot, it lies at the lower edge.
func toast(text: String, seconds := 4.0) -> void:
	_put_toast_away()
	_toast_text.text = look.plain(text, 300)
	_toast_left = seconds
	_toast_since = Time.get_ticks_msec()
	_toast_of_tool = desk.tool.layer != ""
	_toast.modulate.a = 1.0
	_toast.visible = true
	if _empty != null:
		_toast.reparent(_root, false)
		_toast.add_theme_stylebox_override("panel", parts.floating().get_theme_stylebox("panel").duplicate())
		_toast.get_theme_stylebox("panel").set_content_margin_all(14)
		_toast_text.custom_minimum_size.x = 460
		_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_toast.offset_bottom = -26
		_toast.reset_size()
		_root.move_child(_toast, -1)
		return
	var place := _hint.get_parent()
	_toast_text.custom_minimum_size.x = 0
	_toast.add_theme_stylebox_override("panel", _toast_here)
	if _toast.get_parent() != place:
		_toast.reparent(place, false)
	place.move_child(_toast, _hint.get_index() + 1)
	_hint.visible = false
	var wide: float = _toast_text.get_theme_font("font").get_string_size(_toast_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	# Words don't fill their lines to the end, so there is some room left over.
	_toast_is_long = wide > (_hint.size.x - 27.0) * 1.8
	_map_foot.visible = _foot_has_switches and not _toast_is_long


func _put_toast_away() -> void:
	_toast_left = 0.0
	_toast.visible = false
	_hint.visible = true
	if _toast_is_long:
		_toast_is_long = false
		_map_foot.visible = _foot_has_switches
		_fit_foot.call_deferred()


# Where the mouse was last on the flat map.
func _pointer() -> Variant:
	if hand.view != view:
		return field_view.to_map(hand.pointer) if beside and desk.pointer_inside else null
	return view.to_map(hand.pointer) if Rect2(Vector2.ZERO, view.size).has_point(hand.pointer) else null


# What is in the hand shows in both views, and a ring in the other one says where the mouse is.
func _draw_hand(on: Control, shown: Control) -> void:
	_draw_spot(on, shown)
	if hand.view == shown:
		hand.draw(on)
		if hand.view == view:
			aim.draw(on)
	elif beside:
		hand.draw_beside(on, shown)
		var p: Vector2 = hand.view.to_map(hand.pointer)
		if desk.pointer_inside and (shown != field_view or field_view.is_ahead(p)):
			on.draw_arc(shown.to_screen(p), 7.0, 0, TAU, 24, Color(symbols.INK, 0.6), 4.0, true)
			on.draw_arc(shown.to_screen(p), 7.0, 0, TAU, 24, Color.WHITE, 2.0, true)


func _draw_over(on: Control) -> void:
	if desk.edits == null:
		return
	if link.on:
		_marks.draw(on, view)
	eyes.draw_answer(on, view, _pointer())
	if beside:
		scripts.overview.mark(on, view.put(), field_view.where(), look.ACCENT, symbols.INK, 0.18)
		if hand.view == view:
			on.draw_rect(Rect2(0, 0, on.size.x, 2), look.ACCENT)
	_draw_hand(on, view)
	# How long a stretch on the map is.
	var step: float = view.grid_step()
	while step * view.zoom < 70.0:
		step *= 2.0
	var from := Vector2(18, on.size.y - 18)
	var wide: float = step * view.zoom
	on.draw_polyline(PackedVector2Array([from + Vector2(0, -6), from, from + Vector2(wide, 0), from + Vector2(wide, -6)]), Color(symbols.PAPER, 0.9), 4.0, true)
	on.draw_polyline(PackedVector2Array([from + Vector2(0, -6), from, from + Vector2(wide, 0), from + Vector2(wide, -6)]), symbols.INK, 1.6, true)
	view.write(on, from + Vector2(wide * 0.5, -9), "%d m" % roundi(step), 12)
	if view.stale and not view.on_ground:
		hand.write_on_dark(on, Vector2(on.size.x * 0.5, on.size.y - 40), _say("land.working"), look.SOFT)


# --- An assistant works on it, too ---------------------------------------------------------------

func _begin_link() -> void:
	add_child(link)
	make_link.call()
	_marks = scripts["assistant/marks.gd"].new()
	_marks.tools = link.tools
	_marks.look = look
	_marks.symbols = symbols
	_helper_panel = scripts["assistant/panel.gd"].new()
	_helper_panel.look = look
	_helper_panel.parts = parts
	_helper_panel.link = link
	_helper_panel.window = self
	link.changed.connect(_fill_helper)


func _open_helper() -> void:
	_helper_panel.box.visible = not _helper_panel.box.visible
	_fill_helper()


func _fill_helper() -> void:
	if _helper == null:
		return
	_helper_panel.fill_button(_helper)
	if not _is_pressing():
		_helper_panel.fill()
		_helper_panel.fill_bar(_helper_bar)
		_place_helper_bar()
		if _details != null and desk.edits != null and desk.chosen.is_empty() and not _is_writing():
			_details.fill()
	else:
		_helper_late = true
	view.refresh_over()

var _helper_late := false


## Over the map it lies at the top left, and at the bottom left over a sheet, whose head is at the top.
func _place_helper_bar() -> void:
	if not _helper_bar.visible:
		_side_box.position.y = 12
		_dry_note.position.y = 12
		return
	_helper_bar.reset_size()
	var high: float = _helper_bar.get_parent().size.y
	_helper_bar.position = Vector2(12, 12) if not _mission_sheet.visible else Vector2(12, high - _helper_bar.size.y - 12)
	var below := 12 + (_helper_bar.size.y + 8 if not _mission_sheet.visible else 0.0)
	_side_box.position.y = below
	_dry_note.position.y = below


# It may have stopped without a word, and the pointer moves.
func _follow_helper(seconds: float) -> void:
	if _marks.go_on(seconds):
		view.refresh_over()
	var now := "%s %s %s %s %s" % [link.on, link.is_working(), link.held, _mission_sheet.visible, _helper_bar.get_parent().size]
	if now != _helper_was:
		_helper_was = now
		_fill_helper()


func fill_helper_side(into: VBoxContainer) -> bool:
	return _helper_panel.fill_side(into)


## "new" or "changed", if an assistant did that and the maker hasn't looked at it yet.
func helper_mark(id: String) -> String:
	var how: String = link.tools.marks.get(id, "") if link != null and link.tools != null else ""
	return _say("help.mark_" + how) if how != "" else ""


## Nothing may be changed while the maker is in the middle of something.
func hands_busy() -> bool:
	return desk.edits != null and (_is_writing() and _last_key < 5.0 or hand.busy() or _is_pressing() or blank.is_open() or _menu != null or _sheet != null or _picker != null or _empty != null or mode == "loading")


# What was typed belongs to the thing it was typed for, also when the next one is clicked already.
func _finish_details() -> void:
	var at := get_viewport().gui_get_focus_owner()
	if at != null and _details.is_ancestor_of(at):
		_let_go()


func _is_writing() -> bool:
	var at := get_viewport().gui_get_focus_owner()
	return at is LineEdit or at is TextEdit


## A field that was left open is taken over as it is, so that nothing typed is lost.
func finish_writing() -> void:
	if _is_writing():
		get_viewport().gui_get_focus_owner().release_focus()
	_mission_sheet.settle()


## The script reader, as this mission needs it: with its values, its own steps and what its campaigns remember.
func script_now() -> RefCounted:
	script_text.know(desk.edits.scenario, files.as_pack(desk.edits.scenario).remembered(files.check_name()))
	return script_text


## The assistant changed these. The view goes there only if nothing of it is seen and the maker is doing nothing.
func helper_changed(ids: Array, what: String) -> void:
	var area: Rect2 = link.tools.spots_of(ids)
	if mode == "map" and _untouched > 4.0 and area.has_area() and not view.seen().intersects(area):
		go_to_area(area)
	if area.has_area():
		_marks.point_at(area.get_center())
	_things_dirty = true
	if not _helper_bar.visible:
		toast("%s: %s" % [helper_name, what], 5.0)
	view.refresh_over()


func go_to_area(area: Rect2) -> void:
	if not area.has_area():
		return
	if shows_3d():
		_send_camera(area.get_center())
	if view.visible and (not view.seen(-30.0).encloses(area) or area.size.length() < view.seen().size.length() * 0.5):
		view.fit(area.grow(60.0))


## The same plan once more, for a picture.
func copy_of_view() -> Control:
	var made: Control = scripts.map_view.new()
	made.look = look
	made.symbols = symbols
	made.map_data = desk.map_data
	made.survey = view.survey
	made.hills = hills
	made.half = view.half
	made.things = desk.things
	made.names_of = _name_on_map
	made.both = true
	made.draw_arrows = func(on: Control) -> void: _draw_arrows(on, made)
	made.draw_over = func(on: Control) -> void: _marks.draw(on, made, false)
	return made


# --- Mouse and keys ------------------------------------------------------------------------------

func _view_input(event: InputEvent) -> void:
	if mode == "dry" and dry.map_input(event):
		view.accept_event()
		return
	if desk.edits == null or (mode != "map" and not flat and not beside):
		return
	_work_in(view)
	if event is InputEventMouseButton and event.pressed:
		_close_menu()
		_let_go()
		if not _pick.is_empty() and event.button_index == MOUSE_BUTTON_LEFT:
			_picked(event.position)
			view.accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			link.clicked(view.to_map(event.position))
	if event is InputEventMouse:
		aim.leave(event.position)
	if hand.input(event):
		view.accept_event()
	if beside:
		field_view.refresh_over()


func _input(event: InputEvent) -> void:
	_untouched = 0.0
	if beside and event is InputEventMouseButton:
		_keep_pull(event)
	if event is InputEventKey:
		_last_key = 0.0
	elif event is InputEventMouseButton and event.pressed and by_keys.part != null:
		by_keys.leave()            # the mouse leads again
		_show_hint()
	if not visible or not event is InputEventKey or seen_by_players.is_open():
		return
	if event.keycode == KEY_SPACE and hand != null and by_keys.part == null:
		hand.hold_space(event.pressed)
	if event.keycode == KEY_ALT:
		view.refresh_over()
	if not event.pressed:
		return
	var focus := get_viewport().gui_get_focus_owner()
	var writing := focus is LineEdit or focus is TextEdit
	if _key(event, writing):
		get_viewport().set_input_as_handled()
		if beside:
			view.refresh_over()
			field_view.refresh_over()


func _key(event: InputEventKey, writing: bool) -> bool:
	var ctrl := event.ctrl_pressed or event.meta_pressed
	if handbook.is_open():
		if event.keycode in [KEY_ESCAPE, KEY_F1]:
			handbook.close()
			return true
		return by_keys.key(handbook.over(), event)
	if listen.is_on() and (event.keycode == KEY_ESCAPE or event.keycode == KEY_SPACE and not writing):
		if event.keycode == KEY_ESCAPE:
			listen.stop()
		else:
			listen.go_on()
		return true
	if event.keycode == KEY_F1 and _sheet == null:
		_close_menu()
		handbook.open()
		return true
	# A list can lie over a sheet, for its blanks.
	if blank.is_open() and _sheet != null:
		return blank.key(event)
	if _sheet != null or _picker != null or _empty != null:
		if event.keycode == KEY_ESCAPE:
			_escape_over()
			return true
		return by_keys.key(_sheet if _sheet != null else _picker if _picker != null else _empty, event)
	if desk.edits == null:
		return false
	if blank.is_open():
		return blank.key(event)
	if event.keycode == KEY_F4 and not event.alt_pressed and hand.doing == "":
		if by_keys.part == null:
			_close_menu()
			if not _left.visible:
				show_panels(true)
		by_keys.go_round([_right, _left, _strip_box, _bar], event.shift_pressed)
		_show_hint()
		return true
	if by_keys.part != null and not ctrl:
		if event.keycode == KEY_ESCAPE:
			by_keys.leave()
			_show_hint()
			return true
		if by_keys.in_part(event, writing):
			return true
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			return false
	if event.keycode == KEY_F6:
		dry_run()
		return true
	if mode == "dry" and event.keycode == KEY_F5:
		play_it()
		return true
	if mode == "dry" and not writing and not ctrl:
		if event.keycode == KEY_ESCAPE:
			leave_dry_run()
			return true
		return dry.key(event)
	if mode == "dry" and not writing and event.keycode != KEY_S:
		return true
	# While something hangs at the mouse, only what lets go of it or turns it: the rest would pull it away under the hand.
	if hand.doing != "" and not (event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_R, KEY_M, KEY_PLUS, KEY_EQUAL, KEY_MINUS, KEY_KP_ADD, KEY_KP_SUBTRACT] and not ctrl or ctrl and event.keycode == KEY_Z and not event.shift_pressed):
		return true
	if ctrl and event.keycode == KEY_K and anything.can_open():
		anything.open()
		return true
	if ctrl and event.keycode in [KEY_1, KEY_2] and not event.shift_pressed:
		set_work("map" if event.keycode == KEY_1 else "mission")
		return true
	if ctrl and event.shift_pressed and _mission_sheet.visible and event.keycode in [KEY_1, KEY_2, KEY_3]:
		_mission_sheet.show_as(["lines", "nodes", "script"][event.keycode - KEY_1])
		return true
	if ctrl and event.keycode == KEY_S:
		_let_go()
		save()
		return true
	if event.keycode == KEY_F5:
		play_it()
		return true
	# "Sounds and faces" is a page of buttons, so the keys lead through it like through a question.
	if _mission_sheet.visible and desk.layer == "music" and not ctrl:
		var on := get_viewport().gui_get_focus_owner()
		if on is BaseButton and _mission_sheet.is_ancestor_of(on) and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			return false                 # it is pressed
		if (on == null or _mission_sheet.is_ancestor_of(on)) and by_keys.key(_mission_sheet, event):
			return true
	if writing:
		if event.keycode == KEY_ESCAPE:
			get_viewport().gui_get_focus_owner().release_focus()
			return true
		return false
	if _mission_sheet.visible and _mission_sheet.key(event):
		return true
	if event.keycode == KEY_T and not ctrl and desk.work == "mission" and desk.chosen.size() == 1 and quick.can_happen(desk.chosen[0]):
		quick.when_this()
		return true
	if event.keycode == KEY_T and not ctrl and desk.work == "mission" and desk.chosen.is_empty():
		quick.ask_what_happens()
		return true
	if event.keycode == KEY_T and not ctrl and desk.work == "mission" and desk.chosen.size() > 1 and desk.chosen.any(func(id: String) -> bool: return mission.part_of(id) == "groups"):
		ready_made.open()
		return true
	if event.keycode == KEY_G and not ctrl and desk.work == "mission" and (desk.chosen.is_empty() or desk.chosen.size() == 1 and quick.can_be_goal(desk.chosen[0])):
		quick.ask_goal(quick._middle(), "" if desk.chosen.is_empty() else desk.chosen[0])
		return true
	if event.keycode == KEY_G and not ctrl and desk.work == "mission" and quick.can_destroy_all(desk.chosen):
		quick.destroy_all(desk.chosen)
		return true
	if event.keycode == KEY_G and not ctrl and desk.work == "mission" and desk.chosen.size() == 1 and mission.part_of(desk.chosen[0]) == "goals":
		quick.ask_goal_after(desk.chosen[0])
		return true
	if ctrl:
		match event.keycode:
			KEY_Z:
				if hand.stop():
					pass
				elif event.shift_pressed:
					redo()
				else:
					undo()
			KEY_Y: redo()
			KEY_C: copy()
			KEY_X:
				if copy(true):
					remove_chosen()
			KEY_V: paste()
			KEY_D: duplicate_chosen()
			KEY_A:
				if event.shift_pressed and desk.can_choose_alike():
					desk.choose_alike()
				else:
					desk.choose_all()
			KEY_F:
				show_panels(true)
				_find.grab_focus()
			KEY_G: _group()
			KEY_L: desk.line_up()
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
				if not is_in_3d() or mode != "walking" or desk.chosen.is_empty() or _mission_sheet.visible:
					return false
				desk.nudge(field_view.way_of(ARROWS[event.keycode]) * (10.0 if event.shift_pressed else 1.0))
			_: return false
		return true
	match event.keycode:
		KEY_ESCAPE:
			_escape()
			return true
		KEY_DELETE:
			if hand.point >= 0 and desk.chosen.size() == 1:
				desk.remove_point(desk.chosen[0], hand.point)
				hand.point = -1
			else:
				remove_chosen()
			return true
		KEY_F2:
			show_panels(true)
			_details.focus_name()
			return true
	if event.keycode == KEY_TAB and not event.shift_pressed and mode in ["map", "walking"] and (get_viewport().gui_get_focus_owner() == null or view.has_focus()) and desk.edits != null and not _mission_sheet.visible:
		if mode == "walking":
			look_flat(not flat)
		else:
			_walk_or_back()
		return true
	if event.keycode == KEY_U and not event.shift_pressed and mode in ["map", "walking"] and not _mission_sheet.visible:
		if not beside and not _has_room_beside():
			toast(_say("beside.no_room"))
		else:
			show_beside(not beside)
		return true
	if event.keycode == KEY_H and not event.shift_pressed and mode != "loading" and not _mission_sheet.visible:
		show_panels(not _panels.button_pressed)
		return true
	if mode == "loading" or _mission_sheet.visible:
		return false
	if event.keycode == KEY_N and not ctrl and not event.shift_pressed and mode != "dry":
		if hand.measuring:
			hand.stop()
			_show_hint()
		else:
			measure()
		return true
	if event.keycode == KEY_I and not ctrl and not event.shift_pressed and mode != "dry" and not hand.busy():
		var one: String = hand.thing_under(hand.pointer) if desk.pointer_inside else ""
		if one == "" and desk.chosen.size() == 1:
			one = desk.chosen[0]
		if one != "":
			desk.more_like(one)
		return true
	if event.keycode == KEY_O and not ctrl and not event.shift_pressed and mode == "map" and not hand.busy():
		if not event.echo:
			show_before(true)
		return true
	if event.keycode == KEY_L and not ctrl and view.visible:
		_sight.button_pressed = not _sight.button_pressed
		return true
	if event.keycode == KEY_L and not ctrl and is_in_3d():
		toast(_say("sight.flat_only"))
		return true
	if is_in_3d() and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_P, KEY_PLUS, KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
		return false            # these move the camera there, or mean nothing
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if not aim.enter():
				if hand.draft.is_empty():
					return false
				hand.finish_draft()
		KEY_BACKSPACE:
			if hand.measuring:
				if not hand.tape.is_empty():
					hand.tape.remove_at(hand.tape.size() - 1)
					hand.view.refresh_over()
			elif hand.draft.is_empty():
				remove_chosen()
			else:
				hand.undo_draft()
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			var way: Vector2 = ARROWS[event.keycode]
			if aim.arrow(way, event.shift_pressed):
				pass
			elif desk.chosen.is_empty():
				view.pan(-way * 60.0)
			else:
				desk.nudge(way * (10.0 if event.shift_pressed else 1.0))
		KEY_R:
			turn_by_key(event.shift_pressed)
		KEY_M:
			if hand.placing.is_empty():
				desk.mirror()
			else:
				hand.mirror_copy()
		KEY_X: desk.swap_facing()
		KEY_V: desk.take_tool("", "")
		KEY_P:
			if not link.on or not desk.pointer_inside:
				return false
			if event.shift_pressed:
				link.clear_pins()
			else:
				link.pin(hand.view.to_map(hand.pointer))
		KEY_HOME when shows_3d():
			_like_game.button_pressed = not _like_game.button_pressed
		KEY_J when shows_3d():
			show_marks(not _marks_on.button_pressed)
		KEY_B when shows_3d():
			stand(not _on_foot.button_pressed, true)
		KEY_F when beside and not desk.chosen.is_empty():
			_send_camera(desk.bounds_of_chosen().get_center())
			view.fit(desk.bounds_of_chosen().grow(20.0), 24.0)
		KEY_F when is_in_3d():
			if not desk.chosen.is_empty():
				look_at_thing(desk.chosen[0])
		KEY_F:
			view.fit(desk.bounds_of_chosen().grow(20.0) if not desk.chosen.is_empty() else view.whole(), 24.0)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: view.zoom_by(1.3, view.size * 0.5)
		KEY_MINUS, KEY_KP_SUBTRACT: view.zoom_by(1.0 / 1.3, view.size * 0.5)
		_:
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				var kinds: Array = desk.kinds(desk.layer)
				var i: int = event.keycode - KEY_1
				if i < kinds.size():
					desk.take_tool(desk.layer, kinds[i])
				return true
			return false
	return true


## The land as the map's code makes it, without anything that the maker drew or took away, while O or its button is held down.
## It comes from the copy of the map on this PC.
## The map as it is without the maker's changes, by its code alone.
func _map_before() -> Dictionary:
	var of: Dictionary = _table(desk.edits.scenario.get("map")).duplicate()
	for drawn in ["country", "buildings", "works", "changes", "props", "craters"]:
		of.erase(drawn)
	return of


## Whether all of this land was made for the scenario, so that the game has none of its own under this code.
func is_made_land() -> bool:
	return (makes_land or desk.map_data.across_of(_table(desk.edits.scenario.get("map"))) > 0) and desk.is_all_drawn() and (not find_survey.is_valid() or find_survey.call(_map_before()).is_empty())


func show_before(on: bool) -> void:
	if _before != null:
		_before.queue_free()
		_before = null
	if not on or not find_survey.is_valid() or not view.visible:
		return
	var of := _map_before()
	if find_survey.call(of).is_empty():
		toast(_say("before.none"))
		return
	_before = _little_map({"map": of}, false)
	var made: Control = _before
	_before.position = Vector2.ZERO
	_before.size = view.size
	_before.show_at(view.centre, view.zoom)
	view.add_child(_before)
	var what: Label = look.label(_say("before.title"), 14, look.INK, 600)
	var plate: PanelContainer = parts.sheet("all")
	plate.add_child(parts.padded(what, 12, 7))
	plate.position = Vector2(12, 12)
	_before.add_child(plate)
	made.made.connect(func() -> void: made.move_child(plate, -1))

var _before: Control = null


## How far something is. In the way of a tool, so it lets go of the one in hand.
func measure(from: Variant = null) -> void:
	hand.measure(from)
	_show_hint()


func turn_by_key(back: bool) -> void:
	if not hand.placing.is_empty():
		hand.turn_copy(-90 if back else 90)
	elif desk.can_turn():
		var step: float = 90.0 if desk.edits.turn_step(desk.chosen) >= 90 else 15.0
		desk.turn(-step if back else step)


# A field that is being filled in counts first.
func _let_go() -> void:
	var writing := get_viewport().gui_get_focus_owner()
	if writing is LineEdit or writing is TextEdit:
		writing.release_focus()
	if desk.edits != null:
		_mission_sheet.settle()


func _escape() -> void:
	if _menu != null:
		_close_menu()
	elif _views.visible:
		_close_views()
	elif stop_picking():
		pass
	elif _helper_panel.box.visible and hand.doing == "" and desk.tool.layer == "":
		_helper_panel.box.visible = false
	elif in_field() and hand.stop():
		_show_hint()
	elif in_field() and _on_foot.button_pressed:
		stand(false)
	elif in_field() and desk.tool.layer == "" and not desk.chosen.is_empty():
		desk.choose([])
	elif in_field() and _mission_sheet.visible:
		desk.take_layer("groups")
	elif is_in_3d():
		if desk.tool.layer != "":
			desk.take_tool("", "")
		else:
			said.emit({"m": "back"})
	elif hand.stop():
		_show_hint()
	elif desk.tool.layer != "":
		desk.take_tool("", "")
	elif _mission_sheet.visible and desk.chosen.is_empty():
		desk.take_layer("groups")          # back to the map
	elif flat and desk.chosen.is_empty():
		look_flat(false)
	else:
		desk.choose([])


func _escape_over() -> void:
	if _sheet != null:
		_drop_sheet()
	elif _picker != null:
		_close_picker()
	elif _empty != null:
		if desk.edits != null:
			_dropping = ""
			_drop_empty()
			if files.folder == "" and is_saved():
				_never_saved = true        # it was taken out of the list while it was open, so it lies in no file any more
				_unkept = true
				_fill_top()
		else:
			closed.emit()


# --- Copies --------------------------------------------------------------------------------------

## The clipboard holds a piece as text, so that it can go to another map, to a friend or to an assistant and back.
func copy(cut := false) -> bool:
	if desk.chosen.is_empty():
		return false
	if desk.work == "mission":
		var text: String = carry.text_of(desk.chosen)
		var going: int = desk.chosen.filter(func(id: String) -> bool: return mission.part_of(id) in carry.PARTS).size()
		if text == "" or cut and going < desk.chosen.size():
			toast(_say("copy.not_these"))
			return false
		_held = text
		if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			DisplayServer.clipboard_set(text)
		toast(_say("copy.held", {"count": going}), 3.0)
		return true
	var piece: Dictionary = desk.copy()
	var count := 0
	for which in desk.map_data.layers():
		count += desk.map_data.layer_in({"map": piece}, which).size()
	if count == 0:
		toast(_say("copy.not_these"))
		return false
	_copied = files.writer.to_text(piece)
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_copied)
	toast(_say("copy.done" if count == desk.chosen.size() else "copy.some", {"count": count, "all": desk.chosen.size()}), 2.0 if count == desk.chosen.size() else 5.0)
	return count == desk.chosen.size()


func paste() -> void:
	if desk.work == "mission":
		var what: Dictionary = carry.read(DisplayServer.clipboard_get() if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else _held)
		if what.is_empty():
			toast(_say("copy.held_nothing"))
			return
		var made: Array = carry.put(what, hand.view.to_map(hand.pointer) if desk.pointer_inside and not _mission_sheet.visible else Vector2.INF)
		if made.is_empty():
			toast(desk.edits.why)
			return
		var row: String = mission.row_of(made[0])
		if row != desk.layer and (desk.has_sheet(row) or _mission_sheet.visible):
			desk.take_layer(row)
		desk.choose(made)
		return
	if not mode in ["map", "walking"]:
		toast(_say("copy.not_here"))
		return
	var read: Dictionary = desk.pieces.from_text((DisplayServer.clipboard_get() if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) else _copied).left(1024 * 1024))
	if not read.get("piece") is Dictionary or read.piece.is_empty():
		var why: Array = read.get("found", [])
		toast(_say("copy.nothing") if why.is_empty() else _say("copy.wrong", {"why": why[0].text}))
		return
	hand.hold_copy(read.piece)
	_show_hint()


## With `to`, the middle of the copies comes to lie there, or else a little beside the first ones.
func duplicate_chosen(to := Vector2.INF) -> void:
	if desk.work == "mission":
		if desk.chosen.is_empty():
			return
		var on_map: Array = desk.chosen.filter(func(id: String) -> bool: return mission.part_of(id) in ["groups", "places"])
		var by := Vector2(20, 20)
		if to != Vector2.INF and not on_map.is_empty():
			var all: Rect2 = desk.map_data.bounds_of(desk.layer_of(on_map[0]), desk.drawn(on_map[0]))
			for id in on_map:
				all = all.merge(desk.map_data.bounds_of(desk.layer_of(id), desk.drawn(id)))
			by = to - all.get_center()
		desk.edits.begin(_say("menu.duplicate"))
		var made := []
		for id in desk.chosen:
			var one: String = mission.duplicate_entry(id)
			if one == "":
				toast(desk.edits.why)
				break
			made.append(one)
			if not id in on_map:
				continue
			# Whoever stands in an area by its name gets a spot of their own, or the copy would stay behind.
			if desk.entry(one).get("at") is String and to != Vector2.INF:
				mission.put_in(one, "at", desk.map_data.to_data(desk.map_data.bounds_of(desk.layer_of(id), desk.drawn(id)).get_center()))
			desk.edits.move([one], by)
		desk.edits.finish()
		if not made.is_empty():
			desk.choose(made)
		return
	var piece: Dictionary = desk.copy()
	if piece.is_empty():
		return
	var middle: Vector2 = desk.bounds_of_chosen().get_center()
	var ids: Array = desk.place_piece(piece, middle + Vector2(10, 10), 0, false)
	if not ids.is_empty():
		desk.choose(ids)


func _group() -> void:
	if desk.chosen.size() < 2 or desk.work == "mission":
		return
	var used := {}
	for id in desk.edits.ids():
		var part = desk.edits.entry(id)
		if part is Dictionary and part.has("part_of"):
			used[part.part_of] = true
	var i := 1
	while used.has("group_%d" % i):
		i += 1
	desk.set_fields({"part_of": "group_%d" % i})
	toast(_say("group.done"), 3.0)


func take_apart() -> void:
	desk.do(_say("do.apart"), func(all: Array) -> void:
		for id in all:
			desk.edits.change(id, {"part_of": null}))
	toast(_say("many.apart_done"), 3.0)


func save_piece() -> void:
	var piece: Dictionary = desk.copy()
	if piece.is_empty():
		return
	ask_for_text(_say("pieces.name_it"), "", _say("pieces.save"), func(text: String) -> void:
		piece["name"] = text
		if desk.pieces.save(pieces_folder, piece) == "":
			toast(desk.pieces.why)
			return
		_list_kind = "pieces"
		_fill_list()
		toast(_say("pieces.saved", {"what": text})))


# --- The menu of the right mouse button ----------------------------------------------------------

func _open_menu(at: Vector2, p: Vector2) -> void:
	_close_menu()
	_menu = parts.floating()
	var all: VBoxContainer = look.column(0)
	_menu.add_child(parts.padded(all, 4, 4))
	var line := func() -> void:
		if all.get_child_count() > 0:
			all.add_child(parts.padded(look.rule(), 8, 4))
	var add := func(key: String, keys: String, press: Callable, on := true, name := "") -> void:
		var b: Button = parts.button(name if name != "" else _say(key) if look.words.has("map." + key) else key, func() -> void:
			_close_menu()
			press.call())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(230, 30)
		b.add_theme_stylebox_override("normal", look.box(Color.TRANSPARENT, 12, 4))
		b.disabled = not on
		var hint: Label = look.label(keys, 12, look.FAINT)
		hint.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		hint.grow_vertical = Control.GROW_DIRECTION_BOTH
		hint.offset_right = -12
		b.add_child(hint)
		if keys != "":
			b.custom_minimum_size.x = maxf(230.0, b.get_combined_minimum_size().x + hint.get_combined_minimum_size().x + 24.0)
		all.add_child(b)
	var any: bool = not desk.chosen.is_empty()
	# A click on empty ground beside something that takes no orders is about the ground.
	if any and desk.work == "mission" and desk.thing_at(p, 9.0 / view.zoom) == "" and not desk.is_outside(p) and not desk.chosen.any(func(id: String) -> bool: return mission.part_of(id) == "groups"):
		any = false
	var free: bool = any and not desk.chosen_locked()
	if desk.work == "mission":
		var there: String = desk.thing_at(p, 9.0 / view.zoom)
		var other: bool = there != "" and not there in desk.chosen
		if free and not there in desk.chosen and desk.chosen.all(func(id: String) -> bool: return mission.part_of(id) == "groups"):
			all.add_child(parts.padded(look.label(desk.title_of(desk.chosen[0]) if desk.chosen.size() == 1 else _say("ready.many", {"count": desk.chosen.size()}), 12, look.FAINT), 12, 4))
			if other and mission.part_of(there) == "groups":
				_offer_seats(add, there)
			_offer_orders(add, p)
		# A player's group takes no orders here, so a click beside it is about the ground.
		if there == "" and any and not desk.is_outside(p) and desk.chosen.all(func(id: String) -> bool: return mission.part_of(id) == "groups" and mission.leader(mission.entry(id)) == "player"):
			any = false
		if other:
			# Whoever clicks on something means that. So nothing here turns or deletes what was chosen before.
			add.call(_say("menu.choose", {"what": desk.title_of(there)}), "", func() -> void: desk.choose([there]))
		elif any:
			if desk.chosen.size() == 1 and quick.can_be_goal(desk.chosen[0]):
				add.call("group.goal", "G", quick.ask_goal.bind(quick._middle(), desk.chosen[0]))
			if desk.chosen.size() == 1 and quick.can_happen(desk.chosen[0]):
				add.call("menu.when", "T", quick.when_this)
			elif desk.chosen.size() > 1 and desk.chosen.any(func(id: String) -> bool: return mission.part_of(id) == "groups"):
				add.call("menu.ready", "T", ready_made.open)
			add.call("menu.used", "", show_used.bind(desk.chosen[0]), desk.chosen.size() == 1)
			line.call()
			if desk.chosen.size() == 1 and desk.row_of(desk.chosen[0]) in ["groups", "areas"]:
				add.call("menu.like", "I", desk.more_like.bind(desk.chosen[0]))
			add.call("menu.duplicate", "Ctrl+D", duplicate_chosen)
			add.call("menu.turn", "R", turn_by_key.bind(false), desk.can_turn())
			add.call("menu.remove", _say("key.delete"), remove_chosen, free)
	elif any:
		add.call("menu.copy", "Ctrl+C", copy)
		add.call("menu.duplicate", "Ctrl+D", duplicate_chosen)
		if desk.chosen.size() == 1:
			add.call("menu.like", "I", desk.more_like.bind(desk.chosen[0]))
		line.call()
		add.call("menu.turn", "R", turn_by_key.bind(false), desk.can_turn())
		add.call("menu.mirror", "M", desk.mirror, free)
		if desk.chosen.any(func(id: String) -> bool: return desk.layer_of(id) == "works"):
			add.call("menu.swap", "X", desk.swap_facing, free)
		if desk.chosen.size() > 1:
			add.call("menu.group", "Ctrl+G", _group, free)
		if desk.movable().size() > 2:
			add.call("menu.line_up", "Ctrl+L", desk.line_up, free)
		line.call()
		if desk.can_choose_alike():
			add.call("menu.alike", "Ctrl+Shift+A", desk.choose_alike)
		add.call("menu.piece", "", save_piece)
		add.call("menu.remove", _say("key.delete"), desk.remove, free)
	line.call()
	if link.on:
		add.call("menu.pin", "P", link.pin.bind(p))
	if desk.work == "map":
		add.call("menu.paste", "Ctrl+V", paste)
	if not any:
		if not desk.is_outside(p):
			place_here.offer(add, Rect2(view.get_global_position() + at, Vector2.ZERO), p)
		add.call("menu.all", "Ctrl+A", desk.choose_all)
	elif desk.work == "mission" and mission.row_of(desk.thing_at(p, 9.0 / view.zoom)) in ["", "areas"] and not desk.is_outside(p):
		# Whoever clicks a house in a town means the house, although the whole town is an area.
		if not (desk.chosen.size() == 1 and desk.is_just_a_building(desk.chosen[0])):
			place_here.offer_building(add, Rect2(view.get_global_position() + at, Vector2.ZERO), p)
		add.call("menu.place_here", "", func() -> void:
			desk.choose([])
			_open_menu(at, p))
	add.call("menu.measure", "N", measure.bind(p))
	if beside and hand.view == view:
		add.call("menu.look_here", "", _send_camera.bind(p, true))
	var here: Array = desk.things_here(p, 9.0 / hand.view.zoom).filter(func(id: String) -> bool: return not id in desk.chosen)
	if not here.is_empty():
		var over: Label = look.heading(_say("menu.here"))
		all.add_child(parts.padded(over, 12, 8, 2))
		for id in here.slice(0, MOST_HERE):
			add.call("", _say("key.alt_click") if id == here[0] else "", desk.choose.bind([id]), true, desk.title_of(id) + ("" if desk.where_is(id) == "" else ", " + desk.where_is(id)))
	hand.view.add_child(_menu)
	_menu.reset_size()
	_menu.position = at.min(hand.view.size - _menu.size - Vector2(8, 8)).max(Vector2.ZERO)


## A right click on a vehicle lets those who are chosen sit in it from the start, also a player's.
func _offer_seats(add: Callable, carrier: String) -> void:
	var some: Array = desk.chosen.duplicate()
	if some.all(func(id: String) -> bool: return carrier in mission.can_carry(id) and mission.side_of(id) == mission.side_of(carrier) and not mission.entry(id).get("units", []).any(mission.is_vehicle)):
		add.call(_say("menu.start_in", {"what": desk.title_of(carrier)}), "", func() -> void:
			mission._as_one(_say("group.rides"), func() -> void:
				for id in some:
					mission.change(id, {"rides": mission.name_of(carrier), "at": null}))
			toast(_say("menu.start_in_done", {"what": desk.title_of(carrier)})))


## A right click with groups chosen says where they go first: into the area or along the route under the pointer, or to a
## new area on empty ground.
func _offer_orders(add: Callable, p: Vector2) -> void:
	var some: Array = desk.chosen.duplicate()
	# Players give their groups orders of their own. What the game's AI leads changes over to the triggers.
	if some.any(func(id: String) -> bool: return mission.leader(mission.entry(id)) == "player"):
		if some.size() == 1:
			add.call("menu.bring_here", "", func() -> void: _bring_here(some[0], p))
		add.call("menu.go_alone", "", func() -> void:
			mission._as_one(_say("do.order"), func() -> void:
				var place := _place_at(p, some)
				if place != "":
					for id in some:
						mission.change(id, {"owner": "story", "seat": null})
					_first_order(some, "move", {"place": place})))
		return
	var there := _under(p)
	# What is offered after the first order has the keys, because that is what one does again and again.
	var goal := _goal_at(p)
	var by_road: bool = there.route == "" and quick.has_road_to(some, goal)
	if by_road:
		add.call("menu.by_road" if some.all(func(id: String) -> bool: return quick.way_of(id).is_empty()) else "menu.by_road_then", _say("key.shift_right") if _is_convoy(some) else "",
			_drive.bind(some, goal))
	elif there.route == "" and not desk.survey.is_empty() and not some.any(quick.drives):
		add.call("menu.under_cover" if some.all(func(id: String) -> bool: return quick.way_of(id).is_empty()) else "menu.under_cover_then", "", _sneak.bind(some, goal))
	if some.all(func(id: String) -> bool: return not quick.way_of(id).is_empty()):
		if there.route != "":
			add.call("menu.walk_route_then", "", _then_order.bind(some, "move", p))
		for one in [["menu.go_then", "move"], ["menu.hold_then", "hold"], ["menu.attack_then", "attack"]]:
			add.call(one[0], _say("key.shift_right") if _next_word(some) == one[1] and not (by_road and _is_convoy(some)) else "", _then_order.bind(some, one[1], p, true))
		if some.all(quick.can_go_round):
			add.call("menu.go_round", "", _go_round.bind(some))
	if there.route != "":
		add.call("menu.walk_route", "", _first_order.bind(some, "move", {"along": there.route}))
		add.call("menu.patrol_route", "", _first_order.bind(some, "patrol", {"along": there.route}))
		if there.area == "":
			return
	for one in [["menu.go_first", "move"], ["menu.hold_first", "hold"], ["menu.attack_first", "attack"]]:
		add.call(one[0], _say("key.shift_right") if one[1] == "move" and not (by_road and _is_convoy(some)) and some.all(func(id: String) -> bool: return quick.way_of(id).is_empty()) else "", func() -> void:
			mission._as_one(_say("do.order"), func() -> void:
				var place := _place_at(p, some)
				if place != "":
					_first_order(some, one[1], {"place": place})))


# The middle of the area there, or the spot itself.
func _goal_at(p: Vector2) -> Vector2:
	var area: String = _under(p).area
	return desk.map_data.point(desk.entry("places." + area).at) if area != "" and desk.map_data.is_point(desk.entry("places." + area).get("at")) else p.round()


# Trucks and carriers take the road without being told.
func _is_convoy(some: Array) -> bool:
	return some.all(quick.drives.bind(["truck", "apc"]))


func _drive(some: Array, to: Vector2) -> void:
	var why: String = quick.drive_to(some, to)
	toast(why if why != "" else _say("hint.by_road"))


func _sneak(some: Array, to: Vector2) -> void:
	var got: Array = quick.sneak_to(some, to)
	toast(got[0] if got[0] != "" else _say("hint.under_cover", {"seen": roundi(got[1] / 10.0) * 10, "straight": roundi(got[2] / 10.0) * 10}), 8.0)


## The names of the route and the area under a point, or "".
func _under(p: Vector2) -> Dictionary:
	var out := {"route": "", "area": ""}
	for thing in desk.things():
		if desk.row_of(thing[0]) == "routes" and desk.map_data.is_hit("places", thing[2], p, 9.0 / view.zoom):
			out.route = desk.name_of(thing[0])
		elif desk.row_of(thing[0]) == "areas" and p.distance_to(desk.map_data.point(thing[2].at)) <= desk.map_data.width_of("places", thing[2]) * 0.5:
			out.area = desk.name_of(thing[0])
	return out


# The goal to bring a player's group to this spot.
func _bring_here(id: String, p: Vector2) -> void:
	mission._as_one(_say("do.add", {"what": _say("one.goal")}), func() -> void:
		var place := _place_at(p, [id])
		if place != "":
			quick._new_goal({"do": "reach", "group": mission.name_of(id), "place": place, "share": "all"}, true))


# The area there, or a new one for these groups. "" when there is no room for more.
func _place_at(p: Vector2, some: Array) -> String:
	var area: String = _under(p).area
	if area != "":
		return area
	# In the middle of a town the whole town is meant.
	area = desk.name_of(desk.middle_of_town(p))
	if area != "":
		return area
	var made: Dictionary = desk.map_data.fresh("places", "", p.round())
	var called: String = desk.name_near(p)
	if called != "":
		made["name"] = called
	area = desk.name_of(mission.add("places", made, called if called != "" else _say("order.point", {"who": desk.title_of(some[0])})))
	if area == "":
		toast(desk.edits.why)
	return area


# What a Shift and right click gives: the same as the order before it, so that an attack goes on as one.
func _next_word(some: Array) -> String:
	var way: Array = quick.way_of(some[0])
	return str(way[-1].do) if not way.is_empty() and str(way[-1].get("do", "")) in ["move", "attack", "hold", "withdraw", "search"] else "move"


## Shift and a right click with groups chosen: where they go after all that they have to do already.
func order_next(p: Vector2) -> void:
	var some: Array = desk.chosen.duplicate()
	if desk.is_outside(p):
		toast(_say("hint.outside"))
		return
	if _next_word(some) == "move" and _under(p).route == "" and _is_convoy(some) and not some.any(quick.can_go_round) and quick.has_road_to(some, _goal_at(p)):
		_drive(some, _goal_at(p))
		return
	_then_order(some, _next_word(some), p)


func _then_order(some: Array, word: String, p: Vector2, to_area := false) -> void:
	var there := _under(p)
	if there.area != "" and some.all(func(id: String) -> bool: return quick.can_go_round(id) and quick.way_of(id)[0].place == there.area):
		_go_round(some)
		return
	var why := [""]
	mission._as_one(_say("do.order"), func() -> void:
		var where := {"along": there.route} if there.route != "" and there.area == "" and not to_area and word in ["move", "withdraw"] else {}
		# Asked before a new area is made, so that a refusal leaves none behind.
		why[0] = quick.why_no_order(some)
		if why[0] != "":
			return
		if where.is_empty():
			var place := _place_at(p, some)
			if place == "":
				return
			where = {"place": place}
		why[0] = quick.then_order(some, word, where))
	if why[0] != "":
		toast(why[0])


func _go_round(some: Array) -> void:
	quick.go_round(some)
	toast(_say("order.round_now", {"who": desk.title_of(some[0])}))


func _first_order(some: Array, word: String, where: Dictionary) -> void:
	if mission.first_order(some, word, where):
		toast(_say("hint.led_by_triggers"))


func _close_menu() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null


# --- Sheets over the window ----------------------------------------------------------------------

## Larger text makes everything larger, as a smaller window would. So the whole window is drawn larger, and whoever compares
## with a place in the picture of the 3D view has to ask `get_global_transform_with_canvas`.
func _fit_window() -> void:
	var viewport := get_viewport()
	scale = Vector2.ONE * look.larger
	_root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_root.position = Vector2.ZERO
	_root.size = viewport.get_visible_rect().size / look.larger
	if look.larger > 1.0 and visible:
		viewport.oversampling_override = viewport.get_stretch_transform().get_scale().y * look.larger        # or letters are blurred
	_is_narrow = _root.size.x < SAYS_LESS
	if _title != null:
		_fill_top()
		_fit_layers()


func _give_sharpness_back() -> void:
	if look.larger > 1.0:
		get_viewport().oversampling_override = _was_sharp


# In a low window the rows above leave room for the list below.
func _fit_layers() -> void:
	if _layers_in != null:
		_layers_in.custom_minimum_size.y = minf(_layers.get_combined_minimum_size().y, maxf(_root.size.y - 52.0 - 250.0, 130.0))


func _over() -> Control:
	var cover := ColorRect.new()
	cover.color = Color(0.02, 0.025, 0.03, 0.7)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(cover)
	return cover


## A question with at most three answers. `answers`: [[text, what to do], ...], the usual one first.
## `for_good`: nothing brings back what it takes away. Then no answer stands out, and Enter takes the last one, which does nothing.
func ask_people(title: String, text: String, answers: Array, for_good := false) -> void:
	_drop_sheet()
	_sheet = _over()
	var all := _sheet_inside(title, text)
	var row := _answers(answers, for_good)
	all.add_child(row)
	by_keys.ready(row.get_child(0 if for_good else -1))


func ask_for_text(title: String, usual: String, go: String, done: Callable) -> void:
	_drop_sheet()
	_sheet = _over()
	var all := _sheet_inside(title, "")
	var field: LineEdit = parts.field(usual, Callable(), "", 60)
	field.custom_minimum_size.y = 38
	all.add_child(field)
	all.add_child(look.gap(4))
	var take := func() -> void:
		var text := look.plain(field.text, 60) as String
		if text == "":
			field.grab_focus()
			return
		_drop_sheet()
		done.call(text)
	field.text_submitted.connect(func(_t: String) -> void: take.call())
	var row: HBoxContainer = look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(parts.button(_say("pick.cancel"), _drop_sheet))
	row.add_child(parts.main_button(go, take))
	all.add_child(row)
	field.grab_focus()
	field.select_all()


func _sheet_inside(title: String, text: String) -> VBoxContainer:
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.add_child(middle)
	var pane: PanelContainer = parts.floating()
	middle.add_child(pane)
	var all: VBoxContainer = look.column(12)
	all.custom_minimum_size.x = 480
	pane.add_child(parts.padded(all, 26, 22))
	all.add_child(look.paragraph(title, 2, 20, look.INK, 640))
	if text != "":
		all.add_child(look.paragraph(text, 8, 15, look.SOFT))
		all.add_child(look.gap(6))
	return all


func _answers(answers: Array, for_good := false) -> Control:
	var row: HBoxContainer = look.row(8)
	row.alignment = BoxContainer.ALIGNMENT_END
	for i in range(answers.size() - 1, -1, -1):
		var press := func() -> void:
			_drop_sheet()
			if answers[i][1].is_valid():
				answers[i][1].call()
		row.add_child(parts.main_button(answers[i][0], press) if i == 0 and not for_good else parts.button(answers[i][0], press))
	return row


func _drop_sheet() -> void:
	if _sheet != null:
		_sheet.queue_free()
		_sheet = null


func _drop_empty() -> void:
	if _empty != null:
		_empty.queue_free()
		_empty = null


func _close_over() -> void:
	_drop_sheet()
	_drop_empty()
	_close_picker()
	_close_menu()


## Makes the file for others, once everything is saved.
## Whether it is far enough for others. It can be shared before that, too, but nobody is led there.
func can_be_shared() -> bool:
	return first_steps.left() == 0 and _errors_in(found) == 0


func share_it() -> void:
	share.open()


func _rename_scenario() -> void:
	ask_for_text(_say("top.rename"), files.words(desk.edits.scenario.get("title", "")), _say("ok"), func(text: String) -> void:
		desk.edits.set_part(["title"], text)
		_changed([]))


## What to do with changes that aren't saved, before something else opens.
func _ask_leave(then: Callable) -> void:
	_let_go()
	if desk.edits == null or is_saved():
		then.call()
		return
	if _is_copy and desk.edits.is_saved() and _mission_sheet.unfinished().is_empty():
		_dropping = files.kept_file()       # an example that was only looked at
		then.call()
		return
	ask_people(_say("leave.title"), _say("leave.text" if _mission_sheet.unfinished().is_empty() else "leave.text_script"), [
		[_say("top.save"), save.bind(then)],
		[_say("leave.drop"), func() -> void:
			_dropping = files.kept_file()
			then.call()],
		[_say("leave.stay"), Callable()]])

## The safety copy of what the maker said they don't want to save. It goes once something else is opened or the editor
## is left. Until then Esc still leads back to the changes.
var _dropping := ""


func _drop_changes() -> void:
	if _dropping != "":
		files.forget_kept(_dropping)
		_dropping = ""


## The first page: new, the maker's own, and examples to take apart.
func show_start() -> void:
	leave_dry_run()
	if mode != "map":
		said.emit({"m": "back"})
	_close_over()
	_empty = _over()
	_empty.color = parts.DEEP
	# Like the Scenarios page, from which one comes.
	var all: VBoxContainer = look.page_column()
	_empty.add_child(all)
	var head: HBoxContainer = look.head(_say("start.title"))
	for one in [["start.guided", func() -> void: begin.open("guided")], ["start.book", func() -> void: handbook.open()]]:
		var more: Button = look.button(_say(one[0]))
		more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		more.pressed.connect(one[1])
		head.add_child(more)
	all.add_child(head)
	all.add_child(look.gap(26))
	var halves: HBoxContainer = look.row(40)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(halves)
	var left: VBoxContainer = look.column(0)
	var own: Array = files.own()
	# Whoever has missions of their own wants to read their names, with large text too.
	left.custom_minimum_size.x = 340 if _is_narrow and own.is_empty() else 430
	halves.add_child(left)
	var new_one: Button = look.button(_say("start.new"), true)
	new_one.pressed.connect(make_new)
	left.add_child(new_one)
	by_keys.ready(new_one)
	left.add_child(look.gap(12))
	left.add_child(look.paragraph(_say("start.about"), 6, 14, look.SOFT))
	left.add_child(look.gap(22))
	var lost: Array = files.kept_new().filter(func(one: Dictionary) -> bool: return one.file != _dropping)
	left.add_child(look.group(_say("start.mine")))
	left.add_child(look.gap(8))
	if not lost.is_empty():
		_fill_lost(left, lost)
	var rows: VBoxContainer = look.column(4)
	left.add_child(parts.scroll(rows))
	for one in own.slice(0, 100):
		if one.campaign != "" and (rows.get_child_count() == 0 or rows.get_meta("folder", "") != one.folder):
			rows.add_child(_campaign_head(one))
		rows.set_meta("folder", one.folder)
		var line: HBoxContainer = look.row(4)
		line.add_child(_start_card(one, false))
		line.add_child(parts.button("", _copy_own.bind(one), "copy", _say("start.copy")))
		line.add_child(parts.button("", _ask_remove_own.bind(one), "trash", _say("start.remove_this")))
		for i in [1, 2]:
			line.get_child(i).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rows.add_child(line)
	if own.is_empty():
		# Whoever has nothing yet sees at once with what it can begin.
		if lost.is_empty():
			rows.add_child(look.paragraph(_say("start.none"), 3, 14, look.FAINT))
			rows.add_child(look.gap(6))
		for one in begin.choices():
			rows.add_child(_start_row(one[1], one[2], begin.open.bind(one[0])))
	if not _removed.is_empty():
		var back: Button = parts.button(_say("start.back", {"what": look.plain(_removed.title, 40)}), func() -> void:
			if _removed.has("new"):
				if not files.take_new_back(_removed.from, _removed.to):
					toast(_say("start.not_removed"))
			elif not files.take_back(_removed.from, _removed.to):
				toast(_say("start.not_removed"))
			elif _removed.edits != null and _removed.edits == desk.edits and files.folder == "":
				_belongs_to(_removed.to)
			_removed = {}
			show_start(), "undo")
		back.alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(look.gap(6))
		left.add_child(back)
	var right: VBoxContainer = look.column(0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(right)
	right.add_child(look.group(_say("start.examples")))
	right.add_child(look.gap(8))
	var some: VBoxContainer = look.column(8)
	right.add_child(parts.scroll(some))
	var grid: GridContainer = null
	var folder := ""
	for one in files.by_campaign(files.in_folders(examples)).slice(0, 100):
		if one.campaign != "" and one.folder != folder:
			some.add_child(_campaign_head(one))
			grid = null
		elif folder != "" and one.campaign == "":
			some.add_child(parts.padded(look.label(_say("start.single"), 13, look.SOFT, 560), 0, 10, 0, 2))
			grid = null
		folder = one.folder if one.campaign != "" else ""
		if grid == null:
			grid = GridContainer.new()
			grid.columns = 1 if _is_narrow else 2
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			some.add_child(grid)
		grid.add_child(_start_card(one, true))
	if grid != null and grid.columns == 2 and grid.get_child_count() == 1:
		var beside := Control.new()             # so that a card alone is as wide as those above it
		beside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		beside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(beside)
	all.add_child(look.gap(20))
	var foot: HBoxContainer = look.row(18)
	all.add_child(foot)
	var out: Button = look.button(_say("start.leave"))
	out.pressed.connect(func() -> void:
		if desk.edits != null and _dropping != "":
			_drop_changes()
			_mission_sheet.forget()
			_mark_saved()
		closed.emit())
	foot.add_child(out)
	foot.add_child(look.keys(_say("start.keys")))


# The name of a campaign above its missions, with a button that copies all of them.
func _campaign_head(one: Dictionary) -> Control:
	var head: HBoxContainer = look.row(8)
	var called: Label = look.label(_say("start.campaign", {"what": look.plain(one.campaign, 60)}), 13, look.SOFT, 560)
	called.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	called.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	called.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(called)
	head.add_child(parts.button(_say("start.copy_campaign"), _copy_campaign.bind(one), "copy", _say("start.copy_campaign_tip")))
	return head


# A row with a name and a line about it.
func _start_row(title: String, about: String, press: Callable) -> Button:
	var made: Button = look.list_row(54)
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(press)
	var text: VBoxContainer = look.column(1)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text.offset_left = 14
	text.offset_right = -10
	text.add_child(look.paragraph(title, 1, 15, look.INK, 560))
	text.add_child(look.paragraph(about, 1, 13, look.FAINT))
	made.add_child(text)
	made.tooltip_text = about
	return made


# A scenario on the first page: its map, its name, and what it is about or when it was saved.
func _start_card(one: Dictionary, copy_: bool) -> Button:
	var made: Button = look.list_row(LITTLE.y + 12.0)
	made.focus_mode = Control.FOCUS_NONE
	made.set_meta("scenario", one.name)
	var called: String = ("%d. %s" % [one.number, one.title]) if one.campaign != "" else one.title
	made.tooltip_text = called + ("\n" + look.say("state.fork") if one.fork else "")
	made.pressed.connect(func() -> void: open_file(one.folder, one.name, copy_))
	made.add_child(_little_map(one.scenario, not copy_))
	var text: VBoxContainer = look.column(3)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text.offset_left = LITTLE.x + 20.0
	text.offset_right = -10
	text.add_child(look.paragraph(called, 1 if copy_ else 2, 16, look.INK, 560))
	if copy_:
		# Here somebody looks for a thing to learn from. The story comes once it is open.
		var shows: String = "page.demo." + str(one.name)
		var words: String = look.say("page.demo_shows", {"what": look.say(shows)}) if look.words.has(shows) else one.about
		text.add_child(look.paragraph(words, 2, 13, look.FAINT))
	else:
		text.add_child(look.paragraph(Time.get_datetime_string_from_unix_time(one.date + Time.get_time_zone_from_system().bias * 60, true).left(16), 1, 12, look.FAINT))
	made.add_child(text)
	return made


# A second one to try something on, with its own name. Nothing is written before it is saved.
func _copy_own(one: Dictionary) -> void:
	if _open_now(one.folder, one.name, true):
		desk.edits.set_part(["title"], _say("mission.copy_of", {"what": one.title}).left(60))


# All missions of a campaign at once, with what leads from one to the other. It is written right away, because it's more than the
# window can hold.
func _copy_campaign(one: Dictionary) -> void:
	if one.folder == files.folder and desk.edits != null and not is_saved():
		toast(_say("start.is_open"))
		return
	var title: String = _say("mission.copy_of", {"what": one.campaign}).left(60)
	if files.copy_pack(one.folder, title) == "":
		toast(_say(files.why, {"what": look.plain(one.campaign, 40)}), 8.0)
		return
	show_start()
	toast(_say("start.copied_campaign", {"what": look.plain(title, 60)}), 6.0)


func _ask_remove_own(one: Dictionary) -> void:
	if one.folder == files.folder and desk.edits != null and not is_saved():
		toast(_say("start.is_open"))
		return
	var with: Array = files.own().filter(func(other: Dictionary) -> bool: return other.folder == one.folder)
	ask_people(_say("start.remove_ask", {"what": one.title}) if with.size() == 1 else _say("start.remove_ask_all", {"what": ", ".join(with.map(func(o: Dictionary) -> String: return o.title))}), _say("start.remove_text"),
		[[_say("start.remove"), _remove_own.bind(one)], [_say("pick.cancel"), Callable()]])


func _remove_own(one: Dictionary) -> void:
	var was_open: bool = one.folder == files.folder
	if was_open:
		files.let_go()                # What is in the window becomes a new one, should they go back to it
	var to: String = files.put_aside(one.folder)
	if to == "":
		toast(_say("start.not_removed"))
		if was_open:
			_belongs_to(one.folder)
	else:
		if was_open:
			files.follow(to)
		_removed = {"title": one.title, "from": to, "to": one.folder, "edits": desk.edits if was_open else null}
	show_start()


# What is open lies in this pack of the maker's again. Its safety copy as one without a file goes, and one for that file follows.
func _belongs_to(folder: String) -> void:
	var before: String = files.kept_file()
	files.follow(folder)
	if files.folder == "":
		return
	files.forget_kept(before)
	if _dropping == before:
		_dropping = files.kept_file()
	_unkept = not is_saved()


var _removed := {}                 # the last one taken out of the list, as long as the editor is open


# Scenarios that were never saved, above the ones that were.
func _fill_lost(into: Control, lost: Array) -> void:
	var rows: VBoxContainer = look.column(2)
	for one in lost.slice(0, 20):
		var b: Button = parts.button(_say("start.kept", {"what": look.plain(one.title, 40)}), func() -> void:
			var scenario: Dictionary = files.take_kept(one.file)
			if not scenario.is_empty():
				work_on(scenario, false)
				if not mission.all_of("groups").is_empty():
					set_work("mission")
				_fit_opened()
				_take_scripts(one.file))
		b.custom_minimum_size.y = 40
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_theme_font_size_override("font_size", 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line: HBoxContainer = look.row(6)
		line.add_child(b)
		if one.file != files.kept_file():
			line.add_child(parts.button("", _remove_lost.bind(one), "trash", _say("start.remove_this")))
		rows.add_child(line)
	into.add_child(rows)
	into.add_child(look.gap(10))


# Nothing is asked, because one press brings it back.
func _remove_lost(one: Dictionary) -> void:
	var to: String = files.put_new_aside(one.file)
	if to == "":
		toast(_say("start.not_removed"))
	else:
		_removed = {"title": one.title, "from": to, "to": one.file, "new": true}
	show_start()


func _little_map(of: Dictionary, with_groups: bool) -> Control:
	var made: Control = scripts.little_map.new()
	made.look = look
	made.symbols = symbols
	made.map_data = desk.map_data
	made.view_script = scripts.map_view
	made.hills_script = scripts.hills
	made.scenario = of if files.wrong_shape(of) == "" else {}          # nothing that would stop the window
	made.find = find_survey
	made.with_groups = with_groups
	made.says_unknown = true
	made.position = Vector2(6.0, 6.0)
	made.size = LITTLE
	return made


# --- Choosing a map ------------------------------------------------------------------------------

func open_picker() -> void:
	_close_picker()
	_picker = late.call("picker").new()
	_picker.look = look
	_picker.parts = parts
	_picker.desk = desk
	_picker.view_script = scripts.map_view
	_picker.symbols = symbols
	_picker.seen = _maps_seen
	var across: int = desk.map_data.across_of(_table(desk.edits.scenario.get("map")))
	if across > 0:
		_picker.chosen["size"] = across
	var now := str(_table(desk.edits.scenario.get("map")).get("code", ""))
	_picker.is_own = is_same(desk.survey.get("own"), true)
	_picker.has_things = desk.edits.ids().any(func(id: String) -> bool: return not id.begins_with("places") and not (_picker.is_own and id.begins_with("country."))) \
		or _picker.is_own and not _maps_seen.any(func(one: Dictionary) -> bool: return one.code == now and one.survey.country == desk.edits.scenario.map.get("country"))
	_picker.ask.connect(func(message: Dictionary) -> void: said.emit(message))
	_picker.closed.connect(_close_picker)
	_picker.taken.connect(_take_map)
	_picker.ready_to_take.connect(func(button: Button) -> void:
		var on: Control = get_viewport().gui_get_focus_owner()
		if on == null or not _picker.is_ancestor_of(on):
			by_keys.ready(button))
	_root.add_child(_picker)
	if _picker.is_own and _table(desk.edits.scenario.map.get("country")).size() > 0:
		_picker.begin_with(now, desk.survey.merged({"country": desk.edits.scenario.map.country.duplicate(true)}, true))
	elif now != "" and not desk.survey.is_empty() and _table(desk.edits.scenario.map.get("country")).is_empty():
		_picker.add(now, desk.survey)
	else:
		_picker.show_again(now)


## Maps that are one city are made in another way. Nothing can be drawn on them, and they have only the size of their code.
func can_resize() -> bool:
	return mode == "map" and desk.map_data.half_of({"code": _table(desk.edits.scenario.get("map")).get("code")}) > 0.0


func _close_picker() -> void:
	if _picker != null:
		_picker.queue_free()
		_picker = null


func _take_map(code: String, survey: Dictionary) -> void:
	_close_picker()
	var is_first: bool = begin.has_no_map(desk.edits.scenario)
	var is_same_land: bool = is_same(survey.get("own"), true) and survey.country == desk.edits.scenario.map.get("country")
	desk.edits.begin(_say("do.map"))
	desk.edits.set_part(["map", "code"], code)
	if survey.has("across") or desk.edits.scenario.map.has("across"):
		desk.edits.set_part(["map", "across"], survey.get("across"))
	desk.edits.set_part(["map", "game"], str(survey.get("game", "")))
	desk.edits.set_part(["map", "land"], desk.map_data.fingerprint(survey))
	# Land drawn for another map would lie across this one. Land that no game made is all drawn, so it comes along whole.
	if survey.get("own") == true:
		desk.edits.set_part(["map", "country"], survey.country.duplicate(true))
	elif desk.edits.scenario.map.get("country") != null:
		desk.edits.set_part(["map", "country"], null)
	# A mission that was made without a map, such as a half-finished one or an example, finds its place now.
	var put: String = begin.put_on_map(survey, true) if is_first else ""
	_shown_code = code
	_shown_across = desk.map_data.across_of(desk.edits.scenario.map)
	desk.edits.finish()
	_take_survey(survey)
	view.fit(view.whole(), 24.0)
	_changed([])
	if put != "":
		set_work("mission")
		desk.take_layer("groups")
		_fit_opened()
		toast(put, 9.0)
	elif not is_first and not is_same_land and begin.has_things():
		ask_people(_say("begin.move"), _say("begin.move_text"), [
			[_say("begin.move_yes"), func() -> void:
				toast(begin.put_on_map(survey), 9.0)
				refresh_all()],
			[_say("begin.move_no"), Callable()]])


## Daylight or dusk, from the panel of the map and from Ctrl+K.
## Whether this map can be seen by day and at dusk.
func has_light() -> bool:
	return desk.map_data.in_light(str(_table(desk.edits.scenario.get("map")).get("code", "")), true) != ""


## The choice between the two, for both sides of the editor.
func light_row() -> Control:
	var light: Control = parts.choice([[false, _say("light.day_short")], [true, _say("light.dusk_short")]], desk.map_data.is_dusk(str(_table(desk.edits.scenario.get("map")).get("code", ""))), set_dusk, true)
	light.tooltip_text = _say("light.tip")
	return parts.pair(_say("light.title"), light)


func set_dusk(on: bool) -> void:
	if not desk.set_dusk(on):
		toast(_say("light.none"))
		return
	_changed([])
	toast(_say("light.dusk" if on else "light.day"), 7.0)


func ask_survey() -> void:
	if str(_table(desk.edits.scenario.get("map")).get("code", "")) == "":
		return
	_ask += 1
	_late_survey = null
	_waiting_survey = true
	view.stale = true
	view.refresh()
	said.emit({"m": "survey", "ask": _ask, "map": desk.edits.scenario.map.duplicate(true)})


func _take_survey(survey: Dictionary) -> void:
	desk.take_survey(survey)
	view.survey = survey
	var before: float = view.half
	view.half = desk.map_data.half_of(desk.edits.scenario.map, survey)
	view.stale = false
	desk.forget()
	_ask_picture()
	_place_overview()
	refresh_all()
	if before <= 0.0 and view.half > 0.0:
		view.fit(view.whole(), 24.0)
	_wait_check = 0.0


# --- To a battle and back ------------------------------------------------------------------------

## Starts what is open here, saved or not. The window waits behind the battle (`step_aside` in editor.gd).
## Normal, or on another `level`. In the first role, or in the one called `seat`.
func play_it(level := "normal", from := {}, seat := "") -> void:
	if desk.edits != null and _no_longer_writing(true):
		check()
	if desk.edits == null or mode == "loading" or _sheet != null or _picker != null or _empty != null:
		return
	_dry_back = {"plan": dry.plan.duplicate(true), "test": dry.test, "time": dry.run.t, "seen": _seen_before} if mode == "dry" and not from.is_empty() else {}
	if not _dry_back.is_empty():
		_seen_before = []           # the map stays as it is until the dry run goes on
	if not from.is_empty():
		_walk_next = false
	leave_dry_run()
	_let_go()
	_put_down()
	stop_picking()
	_close_menu()
	var made: Dictionary = files.to_play(desk.edits.scenario)
	if not made.wrong.is_empty():
		set_work("mission")
		check()
		_say_not_yet(_in_our_words(str(made.wrong[0].text)))
		return
	keep()
	if mode == "walking":
		# The game can't begin a battle on the map it shows. So it's left first, and "left" comes back here.
		_play_next = level
		_play_next_as = seat
		said.emit({"m": "back"})
		return
	said.emit({"m": "play", "reader": made.reader, "scenario": files.check_name(), "difficulty": level, "before": missions.for_battle()}.merged({} if seat == "" else {"seat": seat}).merged(from))


## What is missing, and a button that leads on: to the next step of a new mission, or to the first mistake.
func _say_not_yet(text: String) -> void:
	_problem_box.visible = true
	var answers := [[_say("walk.stay"), Callable()]]
	var step: String = first_steps.next()
	var wrong := found.filter(func(f: Dictionary) -> bool: return f.level == "error" and not f.get("goes_on", false))
	if step in first_steps.NEEDED:
		# What stands in the way of a later step would only confuse here.
		text = _say("problem.no_map") if step == "map" else _say("next.short", {"what": first_steps.called(step)}) + "\n\n" + first_steps.about(step)
		answers.push_front([_say("next.do_" + step), first_steps.do_it.bind(step)])
	elif not wrong.is_empty():
		# The one that the button leads to, with its name in front.
		var id := str(wrong[0].get("id", ""))
		text = str(wrong[0].text)
		if id != "" and desk.entry(id) != null and not text.contains(desk.title_of(id)):
			text = "%s: %s" % [desk.title_of(id), text]
		answers.push_front([_say("play.show_me"), _go_to_problem.bind(wrong[0])])
	ask_people(_say("play.not_yet"), text, answers)


# --- The dry run ---------------------------------------------------------------------------------

## Begins it or leads back out. With the name of a saved one, that one is played.
func dry_run(test := "", back := {}) -> void:
	if mode == "dry" and test == "":
		leave_dry_run()
		return
	if mode == "walking" and desk.edits != null and _sheet == null:
		# It is played on the flat map, so that comes first.
		_let_go()
		_put_down()
		_dry_next = true
		said.emit({"m": "back"})
		return
	var seen := Rect2(view.to_map(Vector2.ZERO), Vector2.ZERO).expand(view.to_map(view.size)) if desk.edits != null else Rect2()
	# Whoever comes from a list or a trigger didn't look at the map. Then it shows where the mission takes place.
	if desk.edits != null and _mission_sheet.visible:
		seen = _where_it_happens()
	if desk.edits == null or not mode in ["map", "dry"] or _sheet != null or _picker != null or _empty != null:
		_fill_top()
		return
	_let_go()
	hand.stop()
	stop_picking()
	_close_menu()
	set_work("mission")
	if test != "":
		dry.look_at_test(test)
	else:
		dry.open(back.get("plan", {}), back.get("test", ""))
	if not dry.on:
		_fill_top()
		check()
		var wrong := found.filter(func(f: Dictionary) -> bool: return f.level == "error" and not f.get("goes_on", false))
		_say_not_yet(wrong[0].text if not wrong.is_empty() else "")
		return
	desk.choose([])
	_put_toast_away()           # what was said about the map or a sheet is over with it
	_problems_were = _problem_box.visible
	_problem_box.visible = false
	_details.visible = false
	_left_side.visible = false
	var as_if: String = missions.as_if(dry.plan)
	mission.dead_before = Array(dry.plan.gone) if dry.plan.get("gone") is Array else (dry.plan.gone.keys() if dry.plan.get("gone") is Dictionary else [])
	_dry_about.text = _say("dry.about") + ("" if as_if == "" else "\n" + _say("dry.as_if", {"what": as_if}))
	_dry_note.reset_size.call_deferred()
	_dry_note.visible = true
	_set_mode("dry")
	view.refresh()
	if back.is_empty():
		_keep_in_view(seen)
	else:
		_seen_before = back.get("seen", [])
	if dry.on and not back.is_empty():
		dry.go_to(back.time)

# The panels of the dry run take room from the map. What was to be seen before stays so.
func _keep_in_view(seen: Rect2) -> void:
	var was := _ground()
	for i in 2:
		await get_tree().process_frame
	# Whoever has moved the map meanwhile looks at something.
	if mode == "dry" and is_instance_valid(view) and view.size.x > 1.0 and not is_in_3d() and not _is_pressing() and _ground().is_equal_approx(was):
		view.fit(seen, 0.0)
		_seen_before = [seen, _ground()]


# The view goes back to what it was, unless the maker has moved it meanwhile.
func _view_back(was: Array) -> void:
	for i in 2:
		await get_tree().process_frame
	if mode == "map" and not _is_pressing():
		view.fit(was[0], 0.0)

var _seen_before := []

# Which ground lies in the corner of the window, and how large. A panel that comes or goes doesn't change that, the maker does.
func _ground() -> Vector3:
	var corner: Vector2 = view.to_map(-view.get_global_rect().position)
	return Vector3(snappedf(corner.x, 2.0), snappedf(corner.y, 2.0), view.zoom)


var _problems_were := true


## Back to the mission, with this trigger open if one is named.
func leave_dry_run(id := "") -> void:
	if mode != "dry":
		return
	var was := _seen_before
	var unmoved: bool = was.size() == 2 and _ground().is_equal_approx(was[1])
	_seen_before = []
	dry.close()
	_problem_box.visible = _problems_were
	_details.visible = true
	_left_side.visible = true
	mission.dead_before = []
	_dry_note.visible = false
	_set_mode("map")
	if id != "" and mission.entry(id) != null:
		choose_thing(id)
	else:
		if unmoved:
			_view_back(was)
	refresh_all()


## A text in which others name things as the file does, in the maker's own names.
func named(text: String) -> String:
	return _in_our_words(text, true)


# Back from the battle, or it never began.
func _played(message: Dictionary) -> void:
	var dry_back := _dry_back
	_dry_back = {}
	if str(message.get("text", "")) != "":
		_walk_next = false
		ask_people(_say("play.failed"), str(message.text), [[_say("close"), Callable()]])
		return
	played = true
	var text := _say("play.left", {"time": look.clock(message.seconds)})
	if message.get("ended", false):
		text = _say("play.won" if message.won else "play.lost", {"time": look.clock(message.seconds)})
	var outcome := text
	last_try.take(message.get("log", []), outcome, message)
	# Whoever lost or left hasn't seen the rest, so what didn't run is no news then. The right side has it.
	var silent: Array = last_try.silent().map(func(n: Variant) -> String: return mission.title("events." + str(n)))
	if not silent.is_empty() and message.get("won", false):
		var some: String = ", ".join(silent.slice(0, 3)) + (_say("play.more") if silent.size() > 3 else "")
		text += " " + _say("play.never_ran_one" if silent.size() == 1 else "play.never_ran", {"count": silent.size(), "what": some})
	_details.to_top()
	refresh_all()
	toast(text, 10.0)
	if _walk_next:
		_walk_next = false
		_told_after = text
		_start_walk()
	elif not dry_back.is_empty():
		dry_run("", dry_back)
	elif message.get("ended", false):
		var next: Dictionary = missions.next_after(message.merged({"result": "won" if message.won else "lost"}))
		if not next.is_empty():
			ask_people(_say("campaign.go_on", {"what": next.title}), text + " " + _say("campaign.go_on_text"), [
				[_say("campaign.go_on_play"), missions.go_on.bind(next, play_it)], [_say("campaign.stay"), Callable()]])

## "Play it" was pressed in the walk view.
## A battle that began at a moment of the dry run leads back to that moment, with the same plan.
var _dry_back := {}
var _play_next := ""             # the level, while the map is left for a battle
var _play_next_as := ""          # and the role

## The battle began there, so it leads back there, with this said once more.
var _walk_next := false
var _told_after := ""
var _saw_whole := false          # whoever saw the whole map before the walk view sees it afterwards, too
var _looked := {}                # what the walk view showed when it was left

## Was it tried since it was opened?
var played := false


# --- To the walk view and back -------------------------------------------------------------------

# Whoever draws a road and presses "Back to the map" or "Play it" wants to have it. Esc and undo are there for the others.
func _put_down() -> void:
	if not hand.draft.is_empty():
		hand.finish_draft()
	hand.stop()


func _walk_or_back() -> void:
	_let_go()
	_put_down()
	if mode == "walking":
		said.emit({"m": "back"})
		return
	if not first_steps.is_done("map"):
		open_picker()             # nothing to look at yet
		return
	check()
	# A trigger that isn't finished keeps nothing from being built.
	if _map_errors > 0:
		_problem_box.visible = true
		ask_people(_say("walk.problems"), _say("walk.problems_text"), [[_say("walk.stay"), func() -> void: _above_next = false], [_say("walk.anyway"), _start_walk]])
	else:
		_start_walk()


func _start_walk() -> void:
	keep()
	if _mission_sheet.visible:
		desk.take_layer("groups")            # or the list of triggers would lie over the view
	_built = {}
	_land_shown = _land_drawn()
	_again.visible = false
	_set_mode("loading")
	_cover_text.text = _say("walk.loading")
	# What isn't drawn follows what is: after a new river, the map's own roads lie elsewhere. The lines on the ground have to be
	# where the roads are, and the game can't look at a map while it shows one.
	if _wait_survey >= 0.0 or _waiting_survey:
		if _wait_survey >= 0.0:
			_wait_survey = -1.0
			ask_survey()
		_look_first = LOOK_FIRST
		return
	_walk_there()


const LOOK_FIRST := 5.0          # seconds that the walk waits for the newest look of the map
var _look_first := -1.0

func _walk_there() -> void:
	_look_first = -1.0
	_saw_whole = view.half > 0.0 and view.seen(4.0).encloses(view.whole())
	# The picture that the maker left here, as long as they didn't go elsewhere on the flat map.
	var message := {"m": "walk", "scenario": desk.edits.scenario, "at": _pair(view.centre), "facing": 0, "survey": desk.survey}
	if _looked.has("centre") and _looked.centre.distance_to(view.centre - view.gone_along) < 0.1:
		message.merge(_looked.picture, true)
	else:
		# About as much as the flat map shows, and what is chosen in the middle.
		message["away"] = roundi(clampf(view.size.y / view.zoom * 0.7, 45.0, 220.0))
		var chosen: Rect2 = desk.bounds_of_chosen() if not desk.chosen.is_empty() else Rect2()
		if not desk.chosen.is_empty() and (view.zoom < 1.5 or view.seen().encloses(chosen)):
			message["at"] = _pair(chosen.get_center())
		elif desk.chosen.is_empty() and view.size.y / view.zoom * 0.7 > 220.0:
			# The flat map shows far more than fits into the picture, so the middle would often be an empty meadow.
			for which in ["groups", "country.towns"]:
				# A group may stand at a place instead of at a point.
				var spots: Array = desk.ids(which).map(desk.points_of).filter(func(line: PackedVector2Array) -> bool: return not line.is_empty()).map(func(line: PackedVector2Array) -> Vector2: return line[0])
				if not spots.is_empty():
					spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(view.centre) < b.distance_squared_to(view.centre))
					message["at"] = _pair(spots[0])
					break
	said.emit(message)


## Towns, roads, rivers, woods and high ground can't change on a map that stands. So the map is left, made anew, and the maker
## is where they were.
## Names what is only see-through in 3D so far, the newest first.
func _what_waits() -> String:
	var waits: Dictionary = field_view.land_waits()
	if waits.is_empty():
		return _say("walk.land_nearly" if field_view.ground_shows_all() else "walk.land_later")
	var names := []
	for id in waits:
		names.append(_say("walk.taken_away", {"what": look.plain(desk.name_of(id).replace("_", " ").capitalize(), 24)}) if waits[id] else look.plain(desk.title_of(id), 24))
	names.reverse()
	var some := ", ".join(names.slice(0, 3))
	if names.size() > 3:
		some = _say("walk.and_more", {"some": some, "count": names.size() - 3})
	return _say("walk.land_waits", {"what": some})


func build_again() -> void:
	if mode != "walking":
		return
	_let_go()
	_put_down()
	_again_next = true
	said.emit({"m": "back"})


var _again_next := false
var _dry_next := false
var _ground_follows := false     # the World Editor program shows drawn land at once
var _land_shown := ""            # the drawn land that the walk view was built from

func _land_drawn() -> String:
	return JSON.stringify(_table(desk.edits.scenario.get("map")).get("country"), "", true)


func _set_mode(now: String) -> void:
	mode = now
	_cover.visible = mode == "loading"
	_fill_mission()
	if now != "walking":
		_leave_flat()
	if now == "map":
		_above_next = false
	_above_switch.visible = mode == "walking"
	_above_switch.set_pressed_no_signal(flat)
	_show_field()
	_middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_top()
	_show_hint()


## While the maker looks at the real battlefield, everything is worked on there with the same hand as on the map.
func _show_field() -> void:
	_lay_beside()
	var on := shows_3d() and desk.edits != null
	view.visible = mode in ["map", "dry"] or flat or beside
	_look_choice.visible = mode in ["map", "dry"] or beside          # from above it is the battlefield itself, and Tab leads back
	_fit.visible = view.visible
	_sight.visible = view.visible
	if not beside:
		if (hand.view == field_view) != on:
			hand.stop()
		hand.view = field_view if on else view
	field_view.has_arrows = is_in_3d()
	field_view.visible = on
	view.marked = desk.layer if desk.work == "map" and desk.is_land(desk.layer) else ""
	field_view.with_lines = view.marked == "country.hills" and on
	_views_open.visible = on
	if not on:
		_close_views()
	_fit_foot()
	_again.visible = _again.visible and mode == "walking"
	_place_overview()
	field_view.chosen = view.chosen
	_overview.map.chosen = view.chosen
	desk.pointer_inside = on


# On the flat map it is only there while less than a third of the map is in the picture.
func _place_overview() -> void:
	_overview.map.survey = view.survey
	_overview.map.half = view.half
	_overview.map.work = desk.work
	var stage: Vector2 = view.get_parent().size
	var wide := clampf(minf(stage.y * 0.36, stage.x * 0.26), 130.0, 260.0) * (0.8 if is_in_3d() else 0.7)
	_overview.size = Vector2(wide, wide)
	_overview.position = Vector2(stage.x - wide - 12.0, 12.0)
	# What a tool can be set to needs the top edge more.
	for over: Control in [_side_box, _land_note]:
		if over != null and over.visible and over.get_rect().end.x > _overview.position.x - 8.0:
			_overview.position.y = over.get_rect().end.y + 8.0
	_with_overview.visible = not beside              # the map beside it is one
	_overview.visible = _with_overview.button_pressed and desk.edits != null and not beside and (is_in_3d() or _is_close())
	_overview.refresh()


func _is_close() -> bool:
	return (mode == "map" or flat) and view.half > 0.0 and view.seen().intersection(view.whole()).get_area() < view.whole().get_area() * 0.3


func show_overview(on: bool) -> void:
	_overview_wish = on
	_with_overview.set_pressed_no_signal(on)
	_show_field()


# In a small window, or with longer words, what is needed least makes room. Otherwise the row would push "Play it" out of the window.
func _fit_foot() -> void:
	if not is_inside_tree() or _foot == null or _toast_is_long:
		return
	var room: float = _root.size.x
	for side in [_left, _right]:
		if side != null and side.visible:
			room -= side.get_combined_minimum_size().x
	# The hint gets a line of its own before it is cut to two words. That depends on the window and never on what it says, or the map
	# would move under the hand.
	var row: Control = _map_foot.get_parent()
	var wide := 0.0
	for one: Control in _map_foot.get_children():
		if one.visible:
			wide += one.get_combined_minimum_size().x + 6.0
	# With large text in a language with longer words the switches take two rows.
	_map_foot.custom_minimum_size.x = clampf(wide - 6.0, 0.0, maxf(room - 20.0, 100.0))
	var alone := room - 20.0 - (wide if _map_foot.visible else 0.0) < LEAST_HINT
	if alone != (_hint.get_parent() != row):
		_hint.reparent(row.get_parent() if alone else row, false)
		_hint.get_parent().move_child(_hint, 0)
		_hint.custom_minimum_size.y = 36.0 if alone else TWO_LINES
		_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Is the hand at work in the 3D view? With both side by side, that is where the mouse was last.
func is_in_3d() -> bool:
	return shows_3d() and not (beside and hand.view == view)


## Is the 3D view there, alone or beside the map?
func shows_3d() -> bool:
	return mode == "walking" and not flat


# --- The flat map and the 3D view side by side ----------------------------------------------------

## Both have the same desk and the same hand, so whatever changes in one is in the other with the next picture. The battlefield
## still fills the window behind them: the map covers a part of it, and the camera puts its middle into the rest.
func show_beside(on: bool) -> void:
	wants_beside = on
	said.emit({"m": "beside", "on": on})
	if on and mode == "map":
		_walk_or_back()
	elif on and flat:
		look_flat(false)
	_show_field()
	_show_hint()
	refresh_views()


func refresh_views() -> void:
	view.refresh()
	field_view.refresh()


func _has_room_beside() -> bool:
	return view.get_parent().size.x >= (STILL_BESIDE if beside else LEAST_BESIDE)


func _lay_beside(may := true) -> void:
	var now: bool = may and wants_beside and shows_3d() and desk.edits != null and _has_room_beside()
	_beside_switch.visible = _has_room_beside() and mode in ["map", "walking"] and not flat
	_beside_switch.set_pressed_no_signal(now)
	if now == beside:
		return
	hand.stop()
	beside = now
	field_view.beside = now
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	_border.mouse_filter = Control.MOUSE_FILTER_STOP
	_border.visible = now
	_beside_eye = {}
	_beside_map = []
	_beside_on_way = 0.0
	# What was in the middle of the map stays there, or the 3D view would have to look elsewhere.
	var middle := [view.centre, view.gone_along]
	var was_whole: bool = view.half > 0.0 and view.seen(4.0).encloses(view.whole())
	_share_out()
	if was_whole:
		view.fit(view.whole(), 24.0)        # whoever saw all of the map still does, in half the room or in all of it again
	view.gone_along = middle[1]
	view.go_to(middle[0])


func _share_out() -> void:
	view.set_anchor_and_offset(SIDE_RIGHT, _share if beside else 1.0, 0.0)
	field_view.set_anchor_and_offset(SIDE_LEFT, _share if beside else 0.0, 0.0)
	_border.set_anchor_and_offset(SIDE_LEFT, _share, -4.0)
	_border.set_anchor_and_offset(SIDE_RIGHT, _share, 4.0)


func _make_border(stage: Control) -> void:
	_border = Control.new()
	_border.set_anchors_preset(Control.PRESET_FULL_RECT)
	_border.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	_border.visible = false
	_border.draw.connect(func() -> void: _border.draw_rect(Rect2(2, 0, 4, _border.size.y), parts.DEEP))
	_border.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.double_click:
			_share = 0.5
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_share = clampf((_border.position.x + event.position.x) / stage.size.x, 0.3, 0.7)
		else:
			return
		_share_out())
	stage.add_child(_border)


# The mouse is over this one now. A line that is being drawn goes on there, because it lies on the ground and not on the screen.
func _work_in(which: Control) -> void:
	if not beside or hand.view == which or hand.doing != "":
		return
	hand.view = which
	hand.snapped = {}
	field_view.has_arrows = is_in_3d()
	_show_hint()
	view.refresh_over()
	field_view.refresh_over()


# Something is pulled in the 3D view. Without this the map would take the mouse away as soon as it comes over there.
func _keep_pull(event: InputEventMouseButton) -> void:
	var rests: bool = event.pressed and (field_view.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, field_view.size)).has_point(event.position)
	if rests or hand.doing == "" or not event.pressed and event.button_mask == 0:
		for one: Control in [view, _border]:
			one.mouse_filter = Control.MOUSE_FILTER_IGNORE if rests else Control.MOUSE_FILTER_STOP


func _send_camera(p: Vector2, as_high := false) -> void:
	_beside_on_way = 1.5
	said.emit({"m": "go", "at": _pair(p), "as_high": as_high})


# The spot in the middle of the 3D view is always somewhere on the map. Whichever of the two the maker moves, the other one comes
# along once it has to, and not before, or it would never be still.
func _keep_together(seconds: float) -> void:
	_beside_on_way = maxf(_beside_on_way - seconds, 0.0)
	_beside_since += seconds
	if _beside_since < 0.05:
		return
	_beside_since = 0.0
	var eye: Dictionary = field_view.where()
	if eye.is_empty():
		return
	var turned: bool = eye != _beside_eye
	_beside_eye = eye
	if turned:
		view.refresh_over()
	if hand.doing != "":
		return
	# A panel or a second line at the foot shifts the middle, too. That is nobody who looks elsewhere.
	var stands := [(view.centre - view.gone_along).snappedf(0.01), view.zoom]
	var moved: bool = not _beside_map.is_empty() and _beside_map != stands
	_beside_map = stands
	var at := Vector2(eye.at[0], eye.at[1]).clamp(view.whole().position, view.whole().end)
	if view.seen(-24.0).has_point(at):
		return
	if moved:
		if not _on_foot.button_pressed:
			_send_camera(view.centre, true)
	elif turned and _beside_on_way <= 0.0:
		view.go_to(at)
		_beside_map = [(view.centre - view.gone_along).snappedf(0.01), view.zoom]


## Between the 3D view and the flat map over the same battlefield. Place, size, what is chosen and the tool in hand stay.
func look_flat(on: bool) -> void:
	if mode != "walking" or on == flat or field_view.camera == null:
		return _above_switch.set_pressed_no_signal(flat)
	hand.stop()
	if on:
		_lay_beside(false)
		if _on_foot.button_pressed:
			stand(false)
		var shown: Dictionary = field_view.shown()
		view.zoom = clampf(view.get_viewport().get_visible_rect().size.y / maxf(shown.tall, 1.0) / view.get_global_transform_with_canvas().get_scale().y, view.LEAST_ZOOM, view.MOST_ZOOM)
		view.go_to(shown.at)
		flat = true
		_look_before = ground.now
		ground.live = true
		ground.choose("field")
		field_view.flat = view
		said.emit({"m": "flat", "on": true})
	else:
		var tall: float = view.get_viewport().get_visible_rect().size.y / view.get_global_transform_with_canvas().get_scale().y / view.zoom
		_leave_flat()
		said.emit({"m": "flat", "on": false, "at": _pair(view.centre), "tall": snappedf(tall, 0.1)})
	_set_mode("walking")
	view.refresh()


func _choose_look(to: String) -> void:
	_look_before = to
	ground.choose(to)
	_ask_picture()
	_overview.refresh()
	said.emit({"m": "map_look", "to": to})
	if to == "field" and mode == "map" and not ground.has_picture() and str(_table(desk.edits.scenario.get("map")).get("code", "")) != "":
		ask_people(_say("foot.no_picture"), _say("foot.no_picture_text"), [
			[_say("foot.picture_now"), func() -> void:
				_above_next = true
				_walk_or_back()],
			[_say("foot.picture_later"), Callable()]])


func _ask_picture() -> void:
	if desk.edits != null and (mode != "walking" or beside):
		ground.ask(_table(desk.edits.scenario.get("map")))


func _show_look() -> void:
	for i in ground.LOOKS.size():
		if ground.LOOKS[i] == ground.now:
			_look_choice.select(i)


func _leave_flat() -> void:
	if flat:
		flat = false
		ground.live = false
		ground.choose(_look_before)
		_ask_picture()
	field_view.flat = null


func in_field() -> bool:
	return is_in_3d() and desk.edits != null


func _field_input(event: InputEvent) -> bool:
	if not shows_3d() or desk.edits == null:
		return false
	_work_in(field_view)
	if beside:
		view.refresh_over()
	if event is InputEventMouseButton and event.pressed:
		_close_menu()
		_close_views()
		_let_go()
		if not _pick.is_empty() and event.button_index == MOUSE_BUTTON_LEFT:
			_picked(event.position)
			return true
	return hand.input(event)


## Everything that the game layer answers.
func hear(message: Dictionary) -> void:
	if desk.edits == null:
		return
	match message.get("m"):
		"played":
			_played(message)
		"settings", "rolled":
			if _picker != null:
				_picker.hear(message)
		"surveyed":
			if int(message.get("ask", 0)) == _ask:
				_late_survey = message.survey
		"loading":
			if mode == "loading":
				_cover_text.text = _say("walk.loading") + "\n%d %%" % roundi(clampf(float(message.get("share", 0.0)), 0.0, 1.0) * 100.0)
		"foot":
			_on_foot.set_pressed_no_signal(message.get("on") == true)
			_marks_on_foot(message.get("on") == true)
		"walking":
			_ground_follows = message.get("follows") == true
			_like_game.set_pressed_no_signal(false)
			_on_foot.set_pressed_no_signal(false)
			_marks_on_foot(false)
			if not _ground_follows:
				field_view.land_built(desk.land)
			_set_mode("walking")
			if _told_after != "":
				toast(_told_after, 10.0)       # the map took longer to load than that was to be read
				_told_after = ""
			if _above_next:
				look_flat(true)
			_above_next = false
		"built":
			_built[str(message.get("id", ""))] = message
			field_view.refresh()
			if message.get("state") == "later":
				toast(_say("walk.later"))
			elif message.get("like") == true:
				toast(_say("walk.like"))
			elif message.get("state") == "refused":
				_wait_check = CHECK_AFTER
		"pictured":
			ground.forget()
			_ask_picture()
		"left":
			var was_flat := flat
			_set_mode("map")
			view.stale = _wait_survey >= 0.0
			if not was_flat and symbols.is_point(message.get("at")):
				if _saw_whole:
					view.fit(view.whole(), 24.0)
				else:
					view.go_to(Vector2(message.at[0], message.at[1]))
				_looked = {"centre": view.centre - view.gone_along, "picture": {"at": message.at, "facing": message.get("facing", 0)}}
				for n in ["away", "tilt"]:
					if message.has(n):
						_looked.picture[n] = message[n]
			desk.forget()
			refresh_all()
			var play_now := _play_next
			_play_next = ""
			var again := _again_next
			_again_next = false
			var dry_now := _dry_next
			_dry_next = false
			if str(message.get("warning", "")) != "":
				ask_people(_say("walk.warning"), str(message.warning), [[_say("close"), Callable()]])
			elif play_now != "":
				_walk_next = true
				play_it(play_now, {}, _play_next_as)
				_walk_next = _walk_next and _sheet == null
			elif again:
				_start_walk.call_deferred()
			elif dry_now:
				dry_run()
		"problem":
			if _picker != null:
				_picker.hear(message)
			elif mode == "loading" and _look_first < 0.0:
				_set_mode("map")
				ask_people(_say("walk.failed"), str(message.get("text", "")), [[_say("close"), Callable()]])
			elif mode == "walking":
				toast(str(message.get("text", "")), 6.0)
			elif _waiting_survey and int(message.get("ask", _ask)) == _ask:
				_waiting_survey = false
				view.stale = false
				view.refresh()
				toast(str(message.get("text", "")), 8.0)


static func _pair(p: Vector2) -> Array:
	return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)]


static func _table(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
