extends Control
## A trigger as nodes: what sets it off on the left, then one card for each step, and lines that only say what comes next.
## Without a chosen trigger, every trigger is a card, and the lines between them are found by `story/links.gd`.
##
## Cards arrange themselves. One that was dragged keeps its own place, in `desk.nodes` of the scenario.

const WIDE := 226.0
const GAP := Vector2(46, 30)
const HEAD := 29.0
const IN_ROW := 3                   # steps in one row, beside "When"
const CARD := Vector2(262, 128)     # in the overview all are the same size, so that only those in view have to be made
const FRAME := 38.0
const BETWEEN := 22.0               # between two frames, and between two columns of them
const BESIDE := 60.0
const SHAPE := 1.35                 # as wide to its height as the room for it in a usual window
const COLOURS := {"when": Color(0.17, 0.25, 0.36), "if": Color(0.29, 0.24, 0.15), "": Color(0.155, 0.17, 0.185)}
const YES := Color(0.55, 0.8, 0.6)
const ELSE := Color(0.95, 0.66, 0.36)
const LINE := Color(0.78, 0.81, 0.84)
const MOST_CARDS := 300
const LEAST_ZOOM := 0.15
const FAR := 0.6                    # below this a card in the overview shows only its name, large enough to read
const MOST_ZOOM := 1.6

var sheet: Control
var zoom := 1.0
var pan := Vector2(24, 24)

var _world: Control                # everything that moves with the camera
var _lines: Control
var _over: Control
var _cards := {}                   # spot or id -> {"at", "size", "card", ...}
var _wires := []                   # {"from", "to", "colour", "text", "list", "at", "branch"}
var _folders := []                 # {"name", "rect", "closed"}
var _closed := {}
var _shown := "-"
var _links := []
var _held := {}                    # what the mouse holds: {"kind": "pan"|"card"|"wire", ...}
var _pointer := Vector2.ZERO
var _told := ""
var _too_many := false             # the trigger has more steps than are drawn
var _of: RefCounted              # the mission they belong to
var _cameras := {}                 # where the maker looked in each trigger


func say(key: String, values := {}) -> String:
	return sheet.say(key, values)


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	draw.connect(_draw_ground)
	_world = Control.new()
	_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_world)
	_lines = Control.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	_world.add_child(_lines)
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	resized.connect(_moved)


func tools() -> Array:
	return [sheet.parts.button(say("nodes.tidy"), tidy, "", say("nodes.tidy_tip"))]


func left() -> void:
	_held = {}


func hint() -> String:
	if _too_many:
		return say("nodes.too_many", {"count": MOST_CARDS})
	return say("hint.all_nodes" if sheet.id == "" else "hint.nodes")


func tidy() -> void:
	if sheet.id != "":
		sheet.mission.set_nodes(sheet.id, null, say("nodes.tidy"))
	else:
		_closed = {}
	fill()
	show_all()


func fill() -> void:
	if size.x < 10.0:
		fill.call_deferred()
		return
	# Another mission has triggers with the same names, but not in the same places.
	if _of != sheet.window.desk.edits:
		_of = sheet.window.desk.edits
		_cameras = {}
		_closed = {}
		_shown = "-"
	var fresh: bool = _shown != sheet.id
	if fresh and _shown != "-":
		_cameras[_shown] = [pan, zoom]
	_shown = sheet.id
	for one in _cards.values():
		if one.card != null:
			one.card.queue_free()
	_cards = {}
	_wires = []
	_folders = []
	var were_too_many := _too_many
	_too_many = false
	if sheet.id == "":
		_lay_out_all()
	else:
		var e: Dictionary = sheet.mission.entry(sheet.id)
		var x := 0.0
		if sheet.mission.part_of(sheet.id) == "events":
			var bits := _condition_lines(e.get("when"), "when")
			if e.has("stays_true"):
				bits.append([{"text": say("nodes.stays")}, {"spot": "stays_true", "field": "stays_true", "kind": "time", "value": e.stays_true}])
			_card("when", say("nodes.when"), bits, Vector2.ZERO, "when")
			x = WIDE + GAP.x
		_steps(e.get("do"), "do", Vector2(x, 0), false, "when" if x > 0.0 else "", LINE, true)
		_own_places()
	if fresh:
		if _cameras.has(sheet.id):
			pan = _cameras[sheet.id][0]
			zoom = _cameras[sheet.id][1]
		else:
			show_all()
	_moved()
	if _too_many != were_too_many:
		sheet.window._show_hint()


# --- Laying out one trigger ----------------------------------------------------------------------

## The main line goes right, the steps of a branch go down. Gives the lowest edge.
func _steps(list: Variant, spot: String, from: Vector2, down: bool, before: String, colour: Color, first_wire := false, text := "") -> float:
	var at := from
	var lowest := from.y
	for i in list.size() if list is Array else 0:
		if _cards.size() >= MOST_CARDS:
			_too_many = true
			break
		var here := "%s.%d" % [spot, i]
		var step: Variant = list[i]
		var word: String = sheet.tell.word_of(step, "steps")
		var title: String = sheet.tell.title(word, "steps") if word != "" else say("nodes.note" if step is Dictionary and step.has("note") else "nodes.unknown")
		if word == "use":
			title = sheet.mission.title("own_steps." + str(step.use)) if sheet.mission.all_of("own_steps").has(step.use) else sheet.mission.readable(str(step.use))
		var inside: Array = sheet.tell.inside(step)
		var branches := []
		for key in inside:
			if key != "else" or step.has("else"):
				branches.append([key, say("nodes." + ({"then": "yes", "else": "else", "aside": "aside"}.get(key, "each")))])
		if word == "if" and not step.has("else"):
			branches.append(["else", say("nodes.else")])
		var bits: Array = [sheet.tell.step(step, here).bits]
		var made := _card(here, ("%d  " % (i + 1) if not down else "") + title, bits, at, "if" if not inside.is_empty() else "", branches, sheet.parts.icons.for_word("steps", word, str(sheet.tell.about(word, "steps").get("under", ""))) if word != "" else "note")
		made["aside"] = word == "aside" or _cards.get(before, {}).get("aside", false) and down
		if before != "":
			_wires.append({"from": before, "to": here, "colour": colour, "list": spot, "at": i, "text": text if i == 0 else "", "branch": text if i == 0 and down else "", "down": down and i > 0 or _cards[before].get("turned", false) and i > 0})
		before = here
		var bottom: float = at.y + made.size.y
		var y := at.y
		for branch in branches:
			var kids: Variant = step.get(branch[0])
			if kids is Array and not kids.is_empty():
				var end := _steps(kids, here + "." + branch[0], Vector2(at.x + WIDE + GAP.x + 14, y), true, here, ELSE if branch[0] == "else" else YES, false, branch[0])
				bottom = maxf(bottom, end)
				y = end + GAP.y
		if down:
			at.y = bottom + GAP.y
		elif bottom > at.y + made.size.y or not branches.is_empty():
			# After a branch the main line goes on below it.
			made["turned"] = true
			at.y = bottom + GAP.y
		else:
			at.x += WIDE + GAP.x
		lowest = maxf(lowest, bottom)
		# Like words on a page: at the end of a row it goes on in the next one. So a long trigger can be read without moving it.
		if not down and at.x > from.x + (IN_ROW - (1.5 if sheet.window._is_narrow else 0.5)) * (WIDE + GAP.x):
			at = Vector2(from.x, lowest + GAP.y * 1.5)
	if first_wire and spot == "do":
		_cards["end"] = {"at": at, "size": Vector2(WIDE, 40), "card": null, "list": "do", "count": list.size() if list is Array else 0}
		var add: Button = sheet.parts.button(say("lines.add_step"), Callable(), "plus")
		add.pressed.connect(func() -> void: sheet.add_after(""))
		add.size = Vector2(WIDE, 36)
		_cards.end.card = add
		_world.add_child(add)
		add.position = at
	return lowest


func _condition_lines(c: Variant, spot: String) -> Array:
	for both in ["all", "any"]:
		if c is Dictionary and c.get(both) is Array and not c[both].is_empty():
			var out := []
			for i in c[both].size():
				var bits: Array = sheet.tell.condition(c[both][i], "%s.%s.%d" % [spot, both, i]).bits
				out.append(([{"text": say("lines.and" if both == "all" else "lines.or")}] if i > 0 else []) + bits)
			return out
	return [sheet.tell.condition(c, spot).bits]


func _card(spot: String, title: String, lines: Array, at: Vector2, kind := "", branches := [], sign_ := "") -> Dictionary:
	var card := Control.new()
	var name: Label = sheet.look.label(title, 14, sheet.look.INK, 620)
	var sign: Control = sheet.parts.sign_of(sign_, sheet.look.SOFT, 16.0)
	var left := 11.0 if sign == null else 33.0
	if sign != null:
		sign.position = Vector2(11, 7)
		card.add_child(sign)
	name.position = Vector2(left, 5)
	name.clip_text = true
	name.size = Vector2(WIDE - 11 - left, 20)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.add_child(name)
	var inner := Control.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(inner)
	var y := HEAD + 8
	for bits in lines:
		var words: Control = sheet.flow(bits, WIDE - 22, 14)
		words.position = Vector2(11, y)
		inner.add_child(words)
		y += words.size.y + 5
	var outs := {}
	for branch in branches:
		var text: Label = sheet.look.label(branch[1], 13, ELSE if branch[0] == "else" else YES)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		text.position = Vector2(11, y)
		text.size = Vector2(WIDE - 26, 18)
		inner.add_child(text)
		outs[branch[0]] = y + 9
		y += 22
	var bad: Array = sheet.problems_at(spot) if spot != "" else []
	var worst: String = bad[0].level if not bad.is_empty() else ""
	for f in bad.slice(0, 1):
		var why: Label = sheet.look.paragraph(f.text, 3, 13, sheet.look.THEIRS if f.level == "error" else sheet.look.WARN)
		var many := mini(ceili(sheet.look.font(450).get_string_size(why.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / (WIDE - 40)), 3)
		why.position = Vector2(11, y)
		why.size = Vector2(WIDE - 22, 18 * many)
		inner.add_child(why)
		y += 18 * many + 2
	card.size = Vector2(WIDE, y + 6)
	card.position = at
	var one := {"at": at, "size": card.size, "card": card, "outs": outs, "inner": inner}
	card.draw.connect(_draw_card.bind(card, kind, spot, worst, one))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card.bind(spot, card))
	_world.add_child(card)
	_cards[spot] = one
	return one


func _draw_card(card: Control, kind: String, spot: String, worst: String, one: Dictionary) -> void:
	var on: bool = spot in sheet.desk.spots or spot == "when" and sheet.desk.spots.any(func(s: String) -> bool: return s.begins_with("when"))
	var box: StyleBoxFlat = sheet.look.box(Color(0.098, 0.112, 0.124), 0, 0)
	box.set_corner_radius_all(5)
	box.set_border_width_all(2 if on or worst == "error" else 1)
	box.border_color = sheet.look.ACCENT if on else (sheet.look.THEIRS if worst == "error" else (sheet.look.WARN if worst != "" else Color(1, 1, 1, 0.22)))
	card.draw_style_box(box, Rect2(Vector2.ZERO, card.size))
	var top: StyleBoxFlat = sheet.look.box(COLOURS[kind], 0, 0)
	top.corner_radius_top_left = 4
	top.corner_radius_top_right = 4
	card.draw_style_box(top, Rect2(2, 2, card.size.x - 4, HEAD - 2))
	card.modulate.a = 0.45 if one.get("aside", false) else 1.0


## Cards that were dragged stand where they were put.
func _own_places() -> void:
	var own: Dictionary = sheet.mission.nodes_of(sheet.id)
	for spot in own:
		if _cards.has(spot) and sheet.desk.map_data.is_point(own[spot]):
			_cards[spot].at = sheet.desk.map_data.point(own[spot])
			_cards[spot].card.position = _cards[spot].at


# --- All triggers --------------------------------------------------------------------------------

func _lay_out_all() -> void:
	var mission: RefCounted = sheet.mission
	var by := {}
	for id in mission.ids("triggers"):
		var folder: String = mission.folder(id)
		if not by.has(folder):
			by[folder] = []
		by[folder].append(id)
	_links = sheet.window.links.links(sheet.desk.edits.scenario)
	var names: Array = by.keys().filter(func(n: String) -> bool: return n != "")
	if by.has(""):
		names.append("")
	var y := 0.0
	var open := []                 # the size of each frame as if it were open
	for n in names:
		var closed: bool = _closed.has(n)
		var most := Vector2(CARD.x, 0)
		var places := _places(by[n])
		for id in by[n]:
			var at := Vector2(14 + places[id][0] * (CARD.x + 84), y + FRAME + places[id][1] * (CARD.y + 18))
			_cards[id] = {"at": at, "size": CARD, "card": null, "in": n}
			most = most.max(Vector2(at.x - 14 + CARD.x, at.y - y - FRAME + CARD.y))
		open.append(most + Vector2(28, FRAME + 16))
		if closed:
			for id in by[n]:
				_cards[id] = {"at": Vector2(14, y + 5), "size": Vector2(CARD.x, 28), "card": null, "in": n}
			most.y = -16
		_folders.append({"name": n, "count": by[n].size(), "closed": closed, "rect": Rect2(0, y, most.x + 28, most.y + FRAME + 16)})
		y += most.y + FRAME + 16 + 22
	_beside_each_other(open)
	for l in _links:
		var from := "events." + str(l.from)
		var to := "events." + str(l.to)
		if _cards.has(from) and _cards.has(to) and not (_cards[from].in == _cards[to].in and _closed.has(_cards[from].in)):
			_wires.append({"from": from, "to": to, "colour": LINE, "text": _link_text(l), "down": false})


# One frame below the other would be a tall, thin tower with many folders. So they stand in columns, read from top to bottom, as
# many as fill a window best. `open` decides that, so that closing one moves only those below it.
func _beside_each_other(open: Array) -> void:
	var tallest := 0.0
	var total := 0.0
	for one: Vector2 in open:
		tallest = maxf(tallest, one.y)
		total += one.y + BETWEEN
	var best := []
	var least := INF
	for i in 24:
		var columns := _columns(open, lerpf(tallest, total, i / 23.0))
		var whole := Vector2.ZERO
		for column: Array in columns:
			var high := 0.0
			var wide := 0.0
			for at: int in column:
				high += open[at].y + BETWEEN
				wide = maxf(wide, open[at].x)
			whole = Vector2(whole.x + wide + BESIDE, maxf(whole.y, high))
		var needs := maxf(whole.x / SHAPE, whole.y)
		if needs < least:
			least = needs
			best = columns
	var x := 0.0
	for column: Array in best:
		var up: float = _folders[column[0]].rect.position.y
		var wide := 0.0
		for at: int in column:
			wide = maxf(wide, _folders[at].rect.size.x)
		for at: int in column:
			# Frames of the same width look calmer.
			_folders[at].rect.size.x = wide
			_folders[at].rect.position += Vector2(x, -up)
			for one: Dictionary in _cards.values():
				if one.in == _folders[at].name:
					one.at += Vector2(x, -up)
		x += wide + BESIDE


# The frames in order, as many in a column as fit into `high`.
static func _columns(open: Array, high: float) -> Array:
	var columns := [[]]
	var y := 0.0
	for i in open.size():
		if y > 0.0 and y + open[i].y > high + 0.5:
			columns.append([])
			y = 0.0
		columns[-1].append(i)
		y += open[i].y + BETWEEN
	return columns


## Where each trigger stands, as [column, row]: right of all it waits for, and near them. Those without a line stand below,
## several beside each other.
func _places(ids: Array) -> Dictionary:
	var after := {}
	var before := {}
	for id in ids:
		after[id] = []
		before[id] = []
	for l in _links:
		var from := "events." + str(l.from)
		var to := "events." + str(l.to)
		if from != to and after.has(from) and after.has(to) and not to in after[from]:
			after[from].append(to)
			before[to].append(from)
	var linked: Array = ids.filter(func(id: String) -> bool: return not after[id].is_empty() or not before[id].is_empty())
	# Goes along every line once. A line that leads back to where it came from closes a circle and doesn't count.
	var order := []
	var state := {}               # 1 under way, 2 done
	var ahead := {}
	linked.sort_custom(func(a: String, b: String) -> bool:
		return ids.find(a) < ids.find(b) if before[a].is_empty() == before[b].is_empty() else before[a].is_empty())
	for first in linked:
		var way := [first] if not state.has(first) else []
		while not way.is_empty():
			var id: String = way[-1]
			if not state.has(id):
				state[id] = 1
				ahead[id] = []
			var next := ""
			for to in after[id]:
				if state.get(to, 0) != 1 and not to in ahead[id]:
					ahead[id].append(to)
					if not state.has(to):
						next = to
						break
			if next != "":
				way.append(next)
			else:
				state[id] = 2
				order.append(way.pop_back())
	order.reverse()
	var column := {}
	for id in order:
		column[id] = column.get(id, 0)
		for to in ahead[id]:
			column[to] = maxi(column.get(to, 0), column[id] + 1)
	# What waits for nothing stands just before the first that waits for it, so that no line crosses everything.
	for id in order:
		if before[id].is_empty() and not ahead[id].is_empty():
			column[id] = maxi(0, ahead[id].map(func(to: String) -> int: return column[to]).min() - 1)
	var out := {}
	var rows := {}
	var last := 0
	for c in range(0, linked.size()):
		var here: Array = linked.filter(func(id: String) -> bool: return column[id] == c)
		var wish := {}
		for id in here:
			var sum := 0.0
			var some: Array = before[id].filter(func(b: String) -> bool: return out.has(b))
			for b in some:
				sum += out[b][1]
			wish[id] = sum / some.size() if not some.is_empty() else 1000.0 + ids.find(id)
		here.sort_custom(func(a: String, b: String) -> bool: return wish[a] < wish[b] or wish[a] == wish[b] and ids.find(a) < ids.find(b))
		for id in here:
			var row: int = maxi(rows.get(c, 0), floori(wish[id]) if wish[id] < 1000.0 else 0)
			out[id] = [c, row]
			rows[c] = row + 1
			last = maxi(last, row + 1)
	var wide: int = maxi(4, column.values().max() + 1 if not column.is_empty() else 0)
	var alone: Array = ids.filter(func(id: String) -> bool: return not id in linked)
	if linked.is_empty() and alone.size() <= 4:
		wide = 1
	for i in alone.size():
		out[alone[i]] = [i % wide, last + floori(float(i) / wide)]
	return out


func _link_text(l: Dictionary) -> String:
	match l.why:
		"ran": return say("nodes.ran")
		"event": return say("nodes.on")
		"answer": return sheet.mission.shown("value", l.name)
		"value", "goal", "talk", "stage", "group": return sheet.mission.shown(l.why, l.name)
	return str(l.name)


func _overview_card(id: String) -> Control:
	var e: Dictionary = sheet.mission.entry(id)
	var told: Dictionary = sheet.in_short(id)
	var card := Control.new()
	card.size = CARD
	var about: String = sheet.mission.about(id)
	var name: Label = sheet.look.label(sheet.mission.title(id), 14, sheet.look.INK, 620)
	name.position = Vector2(11, 5)
	name.clip_text = true
	name.size = Vector2(CARD.x - 22 - (70 if about != "" else 0), 20)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.add_child(name)
	if about != "":
		var tag: Label = sheet.look.label(about, 12, sheet.look.FAINT)
		tag.position = Vector2(CARD.x - 92, 7)
		tag.size = Vector2(82, 18)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.clip_text = true
		card.add_child(tag)
	var bad: Array = sheet.window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id)
	var y := HEAD + 6
	var own: bool = sheet.mission.part_of(id) == "own_steps"
	for one in [["nodes.when", told.when], ["nodes.then", told.then]] if not own else [["nodes.does", told.then]]:
		var words: Label = sheet.look.paragraph(say(one[0]) + "  " + one[1], 2, 13, sheet.look.SOFT)
		words.position = Vector2(11, y)
		words.size = Vector2(CARD.x - 22, 37)
		card.add_child(words)
		y += 37
	if not bad.is_empty():
		var why: Label = sheet.look.label(bad[0].text, 12, sheet.look.THEIRS if bad[0].level == "error" else sheet.look.WARN)
		why.position = Vector2(11, CARD.y - 20)
		why.clip_text = true
		why.size = Vector2(CARD.x - 22, 16)
		why.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card.add_child(why)
	for one in card.get_children():
		one.set_meta("near", true)
	var large: Label = sheet.look.paragraph(sheet.mission.title(id), 3, 14, sheet.look.INK, 620)
	large.position = Vector2(11, 6)
	large.size = CARD - Vector2(20, 12)
	large.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	large.name = "Large"
	card.add_child(large)
	_from_afar(card)
	card.draw.connect(_draw_card.bind(card, "" if not own else "if", id, bad[0].level if not bad.is_empty() else "", {}))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card.bind(id, card))
	return card


# From far away the sentences are too small to read. Then the name fills the card.
func _from_afar(card: Control) -> void:
	var far: bool = zoom < FAR
	for one in card.get_children():
		one.visible = far != one.has_meta("near")
	if far:
		var large: Label = card.get_node("Large")
		var room := CARD - Vector2(20, 12)
		var letters := mini(roundi(sheet.look.px(12) / zoom), 40)
		if large.get_meta("letters", 0) != letters:
			large.set_meta("letters", letters)
			# A long name gets smaller letters, so that it stays on its card.
			while letters > 16 and large.get_theme_font("font").get_multiline_string_size(large.text, HORIZONTAL_ALIGNMENT_LEFT, room.x, letters).y > room.y:
				letters -= 2
			large.add_theme_font_size_override("font_size", letters)
		large.size = room


# --- The camera ----------------------------------------------------------------------------------

func seen() -> Rect2:
	return Rect2(-pan / zoom, size / zoom)


func show_all() -> void:
	var area := _whole()
	if not area.has_area():
		return
	zoom = clampf(minf((size.x - 48) / area.size.x, (size.y - 48) / area.size.y), 0.3 if sheet.id == "" else 0.62, 1.0)
	pan = Vector2(24, 24) - area.position * zoom
	# Something small stands in the middle of the height, as long as it fits.
	pan.y += clampf((size.y - 48 - area.size.y * zoom) * 0.3, 0.0, 120.0)
	_moved()


func _whole() -> Rect2:
	var area := Rect2()
	for one in _cards.values() + _folders.map(func(f: Dictionary) -> Dictionary: return {"at": f.rect.position, "size": f.rect.size}):
		var r := Rect2(one.at, one.size)
		area = r if not area.has_area() else area.merge(r)
	return area


func zoom_by(factor: float, at: Vector2) -> void:
	var before := zoom
	zoom = clampf(zoom * factor, LEAST_ZOOM, MOST_ZOOM)
	pan = at - (at - pan) * (zoom / before)
	_moved()


func _moved() -> void:
	if _world == null:
		return
	_world.position = pan
	_world.scale = Vector2(zoom, zoom)
	if _shown == "":
		var here := seen().grow(80.0)
		for id in _cards:
			var one: Dictionary = _cards[id]
			var wanted: bool = here.intersects(Rect2(one.at, one.size)) and not _closed.has(one.in) and sheet.mission.entry(id) != null
			if wanted and one.card == null:
				one.card = _overview_card(id)
				one.card.position = one.at
				_world.add_child(one.card)
			elif not wanted and one.card != null:
				one.card.queue_free()
				one.card = null
			elif wanted:
				_from_afar(one.card)
	else:
		for one in _cards.values():
			if one.has("inner"):
				one.inner.visible = zoom >= 0.45
	_lines.queue_redraw()
	_over.queue_redraw()
	queue_redraw()


func redraw_cards() -> void:
	for one in _cards.values():
		if one.card != null:
			one.card.queue_redraw()


func _draw_ground() -> void:
	var step := 22.0 * zoom
	if step < 9.0:
		return
	var y := fposmod(pan.y, step)
	while y < size.y:
		var x := fposmod(pan.x, step)
		while x < size.x:
			draw_rect(Rect2(x, y, 1, 1), Color(1, 1, 1, 0.09))
			x += step
		y += step


func _out_of(wire: Dictionary) -> Vector2:
	var one: Dictionary = _cards[wire.from]
	if wire.get("branch", "") != "":
		return one.at + Vector2(one.size.x, one.outs.get(wire.branch, HEAD))
	if wire.down:
		return one.at + Vector2(one.size.x * 0.5, one.size.y)
	return one.at + Vector2(one.size.x, minf(44, one.size.y * 0.5))


func _in_to(wire: Dictionary) -> Vector2:
	var one: Dictionary = _cards[wire.to]
	return one.at + (Vector2(one.size.x * 0.5, 0) if wire.down else Vector2(0, minf(44, one.size.y * 0.5)))


func _draw_lines() -> void:
	for f in _folders:
		var box: StyleBoxFlat = sheet.look.box(Color(1, 1, 1, 0.018), 0, 0)
		box.set_corner_radius_all(6)
		box.set_border_width_all(1)
		box.border_color = Color(0.55, 0.72, 0.98, 0.4) if f.name != "" else Color(1, 1, 1, 0.16)
		_lines.draw_style_box(box, f.rect)
		var text: String = f.name if f.name != "" else say("list.no_folder")
		if f.closed:
			text += "  (%d)" % f.count
		_lines.draw_string(sheet.look.font(620), f.rect.position + Vector2(14, 25), text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, f.rect.size.x - 30, clampi(roundi(12.0 / zoom), 12, 26), sheet.look.FAINT)
	var here := seen().grow(60)
	var near: String = sheet.desk.chosen[0] if sheet.id == "" and not sheet.desk.chosen.is_empty() else ""
	var said := []
	for wire in _wires:
		if not _cards.has(wire.from) or not _cards.has(wire.to):
			continue
		var a := _out_of(wire)
		var b := _in_to(wire)
		if not here.intersects(Rect2(a, Vector2.ONE).expand(b).grow(30)):
			continue
		var colour: Color = wire.colour
		# Lines from one folder to another would hide the cards in a long mission, so they stand back until one of their ends is chosen.
		var across: bool = sheet.id == "" and _cards[wire.from].in != _cards[wire.to].in
		if near != "" and near != wire.from and near != wire.to:
			colour.a = 0.1 if across else 0.3
		elif near == "" and across:
			colour.a = 0.2
		if sheet.id != "" and not wire.down and b.x < a.x and b.y > a.y + HEAD:
			_to_next_row(_lines, a, b, _cards[wire.to].at.y - GAP.y * 0.75, colour)
		else:
			_curve(_lines, a, b, wire.down, colour)
		# The same words once for all lines out of one trigger, and never over a card.
		var words := [wire.from, wire.text]
		if sheet.id == "" and wire.text != "" and zoom > 0.4 and not words in said:
			said.append(words)
			var font: Font = sheet.look.font(520)
			var room: float = clampf(absf(b.x - a.x) - 14.0, 40.0, 130.0)
			var text: String = wire.text
			while text.length() > 3 and font.get_string_size(text + ("…" if text != wire.text else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > room:
				text = text.left(-1)
			if text != wire.text:
				text = text.strip_edges() + "…"
			var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var middle := a.lerp(b, 0.5) - Vector2(wide * 0.5, 0)
			_lines.draw_rect(Rect2(middle - Vector2(3, 20), Vector2(wide + 6, 18)), Color(0.05, 0.058, 0.066, 0.92))
			_lines.draw_string(font, middle - Vector2(0, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sheet.look.SOFT)


# Back to the left between two rows, never over a card.
func _to_next_row(on: Control, a: Vector2, b: Vector2, between: float, colour: Color) -> void:
	var out := 18.0
	var corners := [a, Vector2(a.x + out, a.y), Vector2(a.x + out, between), Vector2(b.x - out, between), Vector2(b.x - out, b.y), b]
	var points := PackedVector2Array([a])
	for i in range(1, corners.size() - 1):
		var here: Vector2 = corners[i]
		var from: Vector2 = here.move_toward(corners[i - 1], 9.0)
		var to: Vector2 = here.move_toward(corners[i + 1], 9.0)
		for k in 6:
			points.append(from.bezier_interpolate(here, here, to, k / 5.0))
	points.append(b)
	on.draw_polyline(points, colour, 2.0, true)
	on.draw_circle(a, 4.5, sheet.BACK)
	on.draw_arc(a, 4.5, 0, TAU, 16, colour, 1.6, true)
	on.draw_circle(b, 4.5, colour)


func _curve(on: Control, a: Vector2, b: Vector2, down: bool, colour: Color) -> void:
	var pull := clampf(a.distance_to(b) * 0.4, 14, 120)
	var way := Vector2(0, pull) if down else Vector2(pull, 0)
	var points := PackedVector2Array()
	for i in 21:
		points.append(a.bezier_interpolate(a + way, b - way, b, i / 20.0))
	on.draw_polyline(points, colour, 2.0, true)
	on.draw_circle(a, 4.5, sheet.BACK)
	on.draw_arc(a, 4.5, 0, TAU, 16, colour, 1.6, true)
	on.draw_circle(b, 4.5, colour)


func _draw_over() -> void:
	if _held.get("kind") == "wire":
		var to: Vector2 = (_pointer - pan) / zoom
		_over.draw_set_transform(pan, 0, Vector2(zoom, zoom))
		_curve(_over, _held.from, to, false, sheet.look.ACCENT)
		var on := _card_at(to)
		if on != "" and on != _held.get("spot"):
			_over.draw_rect(Rect2(_cards[on].at, _cards[on].size).grow(4), sheet.look.ACCENT, false, 2.0)
		_over.draw_set_transform(Vector2.ZERO)
	# The whole thing small, with a frame around what is seen, unless that is everything.
	var area := _whole()
	if _cards.size() < 15 or seen().grow(1).encloses(area):
		return
	var room := Rect2(size - Vector2(190, 126), Vector2(176, 112))
	_over.draw_rect(room, Color(0.05, 0.058, 0.066, 0.94))
	_over.draw_rect(room, sheet.look.LINE, false)
	var s := minf((room.size.x - 12) / area.size.x, (room.size.y - 12) / area.size.y)
	var from := room.get_center() - area.get_center() * s
	for spot in _cards:
		if spot == "end":
			continue
		var lit: bool = spot in sheet.desk.spots or spot in sheet.desk.chosen and sheet.id == ""
		_over.draw_rect(Rect2(from + _cards[spot].at * s, (_cards[spot].size * s).max(Vector2(2, 2))), sheet.look.ACCENT if lit else Color(1, 1, 1, 0.32))
	var here := seen()
	_over.draw_rect(Rect2(from + here.position * s, here.size * s).intersection(room), sheet.look.ACCENT, false, 1.0)


# --- Mouse ---------------------------------------------------------------------------------------

func _card_at(p: Vector2) -> String:
	for spot in _cards:
		if spot != "end" and Rect2(_cards[spot].at, _cards[spot].size).has_point(p):
			return spot
	return ""


## The dot under the pointer: {"from", "list", "at"} for the place in the trigger that it stands for.
func _dot_at(p: Vector2) -> Dictionary:
	var near := 11.0 / minf(zoom, 1.0)
	for spot in _cards:
		if spot == "end" or not Rect2(_cards[spot].at, _cards[spot].size).grow(near).has_point(p):
			continue
		var one: Dictionary = _cards[spot]
		if sheet.id == "":
			if sheet.mission.part_of(spot) == "events" and p.distance_to(one.at + Vector2(one.size.x, 44)) < near:
				return {"from": one.at + Vector2(one.size.x, 44), "spot": spot}
			continue
		for branch in one.get("outs", {}):
			var at: Vector2 = one.at + Vector2(one.size.x, one.outs[branch])
			if p.distance_to(at) < near:
				return {"from": at, "spot": spot, "list": spot + "." + branch, "at": 0}
		for at in [one.at + Vector2(one.size.x, minf(44, one.size.y * 0.5)), one.at + Vector2(one.size.x * 0.5, one.size.y)]:
			if p.distance_to(at) < near and not (at.x == one.at.x + one.size.x and not one.get("outs", {}).is_empty()):
				if spot == "when":
					return {"from": at, "spot": spot, "list": "do", "at": 0}
				return {"from": at, "spot": spot, "list": sheet.mission.parent_of(spot), "at": int(sheet.mission.last_of(spot)) + 1}
		if spot != "when" and (p.distance_to(one.at + Vector2(0, minf(44, one.size.y * 0.5))) < near or p.distance_to(one.at + Vector2(one.size.x * 0.5, 0)) < near):
			for wire in _wires:
				if wire.to == spot:
					return {"from": _out_of(wire), "spot": wire.from, "off": spot}
	return {}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var before := _pointer
		_pointer = event.position
		_drag(_pointer - before)
	elif event is InputEventMouseButton:
		_pointer = event.position
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					zoom_by(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.12, event.position)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if not event.pressed:
					_drop()
					return
				sheet.window._let_go()
				var p: Vector2 = (event.position - pan) / zoom
				if event.button_index == MOUSE_BUTTON_LEFT and _take_dot(p):
					return
				for f in _folders:
					if event.button_index == MOUSE_BUTTON_LEFT and Rect2(f.rect.position, Vector2(f.rect.size.x, 34)).has_point(p):
						if f.closed:
							_closed.erase(f.name)
						else:
							_closed[f.name] = true
						fill()
						return
				_held = {"kind": "pan", "still": true}
	accept_event()


func _take_dot(p: Vector2) -> bool:
	var dot := _dot_at(p)
	if dot.is_empty():
		return false
	_held = dot
	_held["kind"] = "wire"
	return true


func _on_card(event: InputEvent, spot: String, card: Control) -> void:
	# In the measure of this whole view, also while the card is drawn small.
	var at: Vector2 = pan + (card.position + event.position) * zoom if event is InputEventMouse else Vector2.ZERO
	if event is InputEventMouseMotion:
		var before := _pointer
		_pointer = at
		_drag(at - before)
	elif event is InputEventMouseButton:
		_pointer = at
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				zoom_by(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.12, at)
		elif not event.pressed:
			_drop()
		else:
			sheet.window._let_go()
			if event.button_index == MOUSE_BUTTON_LEFT and _take_dot((at - pan) / zoom):
				pass
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_held = {}
				var where: Vector2 = get_global_transform() * at
				if sheet.id == "":
					sheet.desk.choose.call_deferred([spot])
					sheet.window.open_entry_menu.call_deferred(where)
				elif spot != "when":
					sheet.open_step_menu.call_deferred(spot, where)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if sheet.id == "":
					_held = {}
					sheet.desk.choose.call_deferred([spot])
				else:
					_held = {"kind": "card", "spot": spot, "still": true, "from": card.position}
			else:
				_held = {"kind": "pan", "still": false}
	card.accept_event()


func _drag(by: Vector2) -> void:
	match _held.get("kind", ""):
		"pan":
			pan += by
			_held.still = false
			_moved()
		"card":
			var one: Dictionary = _cards[_held.spot]
			_held["far"] = _held.get("far", 0.0) + by.length()
			if _held.far > 4.0:
				_held.still = false
			if not _held.still:
				one.at += by / zoom
				one.card.position = one.at
				_lines.queue_redraw()
		"wire":
			_over.queue_redraw()


func _drop() -> void:
	var held := _held
	_held = {}
	_over.queue_redraw()
	match held.get("kind", ""):
		"pan":
			if held.still and not sheet.desk.spots.is_empty():
				sheet.desk.spots = []
				sheet.desk.chosen_changed.emit()
		"card":
			if held.still:
				var spot: String = held.spot
				var e: Variant = sheet.mission.entry(sheet.id)
				if spot == "when" and e.get("when") is Dictionary:
					for both in ["all", "any"]:
						if e.when.has(both):
							spot = "when.%s.0" % both
				sheet._choose_step(spot)
			else:
				var own: Dictionary = sheet.mission.nodes_of(sheet.id).duplicate(true)
				var at: Vector2 = _cards[held.spot].at.round()
				own[held.spot] = [at.x, at.y]
				sheet.mission.set_nodes(sheet.id, own)
		"wire":
			_drop_wire(held, _card_at((_pointer - pan) / zoom))


func _drop_wire(held: Dictionary, on: String) -> void:
	var mission: RefCounted = sheet.mission
	if sheet.id == "":
		if on != "" and on != held.spot and mission.part_of(on) == "events":
			mission.add_condition(on, {"after": "0:01", "since": mission.name_of(held.spot)}, true)
			sheet.window.toast(say("nodes.waits_for", {"what": mission.title(on), "first": mission.title(held.spot)}))
		return
	if held.has("off"):
		# Pulled off: what is behind it stays, but doesn't run.
		if on == "" and not sheet.tell.about("aside", "steps").get("soon", true):
			_set_rest_aside(held.off)
		return
	if on == "":
		if (_pointer - (pan + held.from * zoom)).length() > 12.0:
			sheet.add_step(held.list, held.at, Rect2(get_global_transform() * _pointer, Vector2.ZERO))
		return
	if on == held.spot or on == "when":
		return
	if held.spot == on or held.spot.begins_with(on + ".") or mission.parent_of(on) == held.list and int(mission.last_of(on)) < held.at:
		sheet.window.toast(say("nodes.circle"))
		return
	if mission.parent_of(on) == held.list and int(mission.last_of(on)) == held.at:
		return
	mission.move_rest(sheet.id, on, held.list, held.at)


func _set_rest_aside(spot: String) -> void:
	var mission: RefCounted = sheet.mission
	var list: String = mission.parent_of(spot)
	var all: Array = mission.at_spot(mission.entry(sheet.id), list)
	var from := int(mission.last_of(spot))
	var trigger: String = sheet.id
	var rest: Array = all.slice(from).map(func(s: Variant) -> Variant: return s.duplicate(true) if s is Dictionary else s)
	mission._as_one(say("do.aside"), func() -> void:
		mission.take_out(trigger, range(from, all.size()).map(func(i: int) -> String: return "%s.%d" % [list, i]))
		mission.insert(trigger, list, from, [{"aside": rest}]))


# --- For the sheet -------------------------------------------------------------------------------

func spots() -> Array:
	return _cards.keys().filter(func(s: String) -> bool: return s != "end")


func rect_of(spot: String) -> Rect2:
	return Rect2(get_global_transform() * (pan + _cards[spot].at * zoom), _cards[spot].size * zoom) if _cards.has(spot) else end_rect()


func end_rect() -> Rect2:
	return Rect2(get_global_transform() * (pan + _cards.end.at * zoom), Vector2(WIDE, 36) * zoom) if _cards.has("end") else get_global_rect()


func show_spot(spot: String) -> void:
	if _cards.has(spot) and not Rect2(Vector2.ZERO, size).grow(-20).encloses(Rect2(pan + _cards[spot].at * zoom, _cards[spot].size * zoom)):
		pan = size * 0.5 - (_cards[spot].at + _cards[spot].size * 0.5) * zoom
		_moved()


func show_problems() -> void:
	var now := JSON.stringify(sheet.window.found)
	if now != _told and _held.is_empty():
		_told = now
		fill()
