extends RefCounted
## The same triggers once more for others: what truck 1 does, trucks 2 to 5 do as well. The copies name the other group, person or
## area wherever the chosen triggers name this one, also in their names and texts. A switch, counter, talk or goal that belongs to
## it, such as "Truck 1 full", can get a copy for each, too. What comes out are plain triggers.
## If the other is on another side, the copy is turned round: where West holds the town and gets its tank, East holds it and gets
## its own.

const FOR := ["groups", "people", "places"]
const OWN := ["values", "talks", "goals"]
const TEXTS := ["name", "text", "say", "title", "sub", "mark", "card", "note"]
const MOST_SHOWN := 60

var window: CanvasLayer
var look: RefCounted:
	get: return window.look
var parts: RefCounted:
	get: return window.parts
var desk: RefCounted:
	get: return window.desk
var mission: RefCounted:
	get: return window.mission

var chosen := []                   # the triggers
var of := ""                       # id of the one that the others take the place of
var others := []                   # their names
var own := []                      # ids of what each gets a copy of
var _body: Control
var _foot: Control


func say(key: String, with := {}) -> String:
	return look.say("map.same_for." + key, with)


## Whether there is anything in these triggers that others could stand in for.
func can(some: Array) -> bool:
	return not some.is_empty() and some.all(func(id: String) -> bool: return mission.part_of(id) == "events") and not whom(some).is_empty()


## Groups, people and areas in these triggers of which there are others, what is named most first.
func whom(some: Array) -> Array:
	var times := {}
	for id in _named_in(some):
		if mission.part_of(id) in FOR and _instead_of(id).size() > 0:
			times[id] = times.get(id, 0) + 1
	var out: Array = times.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return times[a] > times[b] if mission.part_of(a) == mission.part_of(b) else FOR.find(mission.part_of(a)) < FOR.find(mission.part_of(b)))
	return out


func open() -> void:
	chosen = desk.chosen.filter(func(id: String) -> bool: return mission.part_of(id) == "events")
	if not can(chosen):
		return
	_take(whom(chosen)[0])
	window._drop_sheet()
	window._sheet = window._over()
	var all: VBoxContainer = window._sheet_inside(say("title"), "")
	all.custom_minimum_size.x = minf(760.0, window._root.size.x - 90.0)
	_body = look.column(10)
	all.add_child(_body)
	_foot = look.row(8)
	_foot.alignment = BoxContainer.ALIGNMENT_END
	all.add_child(_foot)
	_fill()


## Writes them, as one step for undo. Gives the ids of the new triggers.
func make() -> Array:
	var made := []
	mission._as_one(say("title"), func() -> void:
		for other in others:
			var some := _copies(other)
			if some.is_empty():
				return
			made.append_array(some)
			for id in some:
				_send_later(mission.entry(id))
		var order := []
		for n in mission.all_of("events").keys():
			if not "events." + n in made:
				order.append(n)
		var after: int = chosen.map(func(id: String) -> int: return order.find(mission.name_of(id))).max() + 1
		desk.edits.sort_part("events", order.slice(0, after) + made.map(mission.name_of) + order.slice(after)))
	window._drop_sheet()
	if made.is_empty():
		window.toast(desk.edits.why)
		return []
	desk.choose(made)
	window.toast(say("made_one" if made.size() == 1 else "made", {"count": made.size()}), 5.0)
	return made


# Whoever is sent in by a copy comes later, too, as deep in the steps as it may be.
func _send_later(value: Variant) -> void:
	if value is Dictionary and value.has("send"):
		window.quick.comes_later(value)
	for inside in value.values() if value is Dictionary else (value if value is Array else []):
		if inside is Dictionary or inside is Array:
			_send_later(inside)


# --- What becomes of it --------------------------------------------------------------------------

func _named_in(some: Array) -> Array:
	return desk.edits.mentions.of(desk.edits.scenario).filter(func(m: Dictionary) -> bool: return m.id in some).map(func(m: Dictionary) -> String: return m.to)


# The names of all that could stand in for this one. Those most like it come first.
func _instead_of(id: String) -> Array:
	var e: Variant = mission.entry(id)
	if e == null:
		return []
	var part: String = mission.part_of(id)
	var out: Array = mission.ids(mission.row_of(id)).filter(func(one: String) -> bool: return one != id and mission.part_of(one) == part).map(mission.name_of)
	if part != "groups":
		return out
	var like := func(n: String) -> int:
		var other: Dictionary = mission.entry("groups." + n)
		return (2 if other.get("side") == e.get("side") else 0) + (1 if JSON.stringify(other.get("units")) == JSON.stringify(e.get("units")) else 0)
	var best := out.filter(func(n: String) -> bool: return like.call(n) == 3)
	var good := out.filter(func(n: String) -> bool: return like.call(n) == 2)
	var opposite := out.filter(func(n: String) -> bool: return like.call(n) == 1)
	return best + good + opposite + out.filter(func(n: String) -> bool: return like.call(n) == 0)


func _take(id: String) -> void:
	of = id
	others = []
	own = _could_be_own().filter(_belongs_to_it)


func _could_be_own() -> Array:
	var out := []
	for id in _named_in(chosen):
		if mission.part_of(id) in OWN and not id in out and mission.entry(id) != null:
			out.append(id)
	return out


func _belongs_to_it(id: String) -> bool:
	return with_name(mission.name_of(id), mission.name_of(of), "_") != mission.name_of(id) or with_name(mission.title(id), mission.title(of), "_") != mission.title(id)


## This text with another name in it. "Truck 1" is not in "Truck 10".
static func with_name(text: String, old: String, now: String) -> String:
	if old == "":
		return text
	var out := ""
	var from := 0
	while true:
		var at := text.findn(old, from)
		if at < 0:
			return out + text.substr(from)
		var end := at + old.length()
		var whole: bool = (at == 0 or not _in_word(text[at - 1])) and (end >= text.length() or not _in_word(text[end]))
		out += text.substr(from, at - from) + (now if whole else text.substr(at, old.length()))
		from = end
	return out


static func _in_word(letter: String) -> bool:
	return letter != "_" and (letter.to_lower() != letter.to_upper() or letter.is_valid_int())


func _name_for(name: String, other: String) -> String:
	var out := with_name(name, mission.name_of(of), other)
	return mission.as_name(out if out != name else name.left(maxi(39 - other.length(), 8)) + "_" + other, "copy")


# The new triggers for one of the others. A mission of its own does the renaming, because everything that names something follows.
func _copies(other: String) -> Array:
	var part: String = mission.part_of(of)
	var small: RefCounted = desk.make_edits.call(desk.edits.scenario.duplicate(true))
	small.set_part([part, other], null)
	if small.rename(of, other) == "":
		desk.edits.why = small.why
		return []
	var turned := _turned(other)
	_turn(small, turned)
	var new_own := {}                  # its id -> its new name
	for id in own.filter(func(id: String) -> bool: return not turned.any(func(pair: Array) -> bool: return id in pair)):
		var name := _name_for(mission.name_of(id), other)
		new_own[id] = name
		var there: bool = mission.entry(mission.part_of(id) + "." + name) != null
		if there:
			small.set_part([mission.part_of(id), name], null)
		small.rename(id, name)
		if not there and mission.add(mission.part_of(id), _in_its_words(small.entry(mission.part_of(id) + "." + name), other), name) == "":
			return []
	# All get their names before one of them is taken, because they may switch each other on and off.
	var names := {}
	for id in chosen:
		names[id] = mission.free_name("events", _name_for(mission.name_of(id), other))
		small.rename(id, names[id])
	var out := []
	for id in chosen:
		var e: Dictionary = _in_its_words(small.entry("events." + names[id]), other)
		if _in_its_words(mission.title(id), other, "name") == mission.title(id):
			e["name"] = ("%s (%s)" % [mission.title(id).left(30), mission.title(part + "." + other)]).left(48)
		var made: String = mission.add("events", e, names[id])
		if made == "":
			return []
		out.append(made)
	return out


# The sides of this one and of the other if they aren't the same, the roles if each of the two has one, and what is there for
# each side: "Start of West" and "Start of East". [[id, id], ...]
func _turned(other: String) -> Array:
	var part: String = mission.part_of(of)
	var ours: String = mission.side_of(of)
	var theirs: String = mission.side_of(part + "." + other)
	if not part in ["groups", "people"] or ours == "" or theirs == "" or ours == theirs or not mission.all_of("sides").has_all([ours, theirs]):
		return []
	var out := [["sides." + ours, "sides." + theirs]]
	var seats := [ours, theirs].map(func(side: String) -> Array: return mission.ids("seats").filter(func(id: String) -> bool: return mission.side_of(id) == side))
	if seats[0].size() == 1 and seats[1].size() == 1:
		out.append([seats[0][0], seats[1][0]])
	for id in _named_in(chosen):
		if id == of or mission.entry(id) == null or not mission.part_of(id) in FOR + OWN or out.any(func(pair: Array) -> bool: return id in pair):
			continue
		for one in mission.ids(mission.row_of(id)):
			if one != id and one != part + "." + other and _is_opposite(id, one, ours, theirs):
				out.append([id, one])
				break
	return out


func _is_opposite(id: String, one: String, ours: String, theirs: String) -> bool:
	return with_name(mission.name_of(id), ours, theirs) == mission.name_of(one) or with_name(mission.title(id), mission.title("sides." + ours), mission.title("sides." + theirs)) == mission.title(one)


# Each takes the name of its opposite. Only the small mission hears of it.
func _turn(small: RefCounted, turned: Array) -> void:
	for pair in turned:
		var a: String = mission.name_of(pair[0])
		var b: String = mission.name_of(pair[1])
		var between: String = small.rename(pair[0], "between_the_two")
		if between != "" and small.rename(pair[1], a) != "":
			small.rename(between, b)


# The other's name in everything that people read.
func _in_its_words(value: Variant, other: String, key := "") -> Variant:
	if value is Dictionary:
		var out := {}
		for k in value:
			out[k] = _in_its_words(value[k], other, str(k))
		return out
	if value is Array:
		return value.map(func(one: Variant) -> Variant: return _in_its_words(one, other, key))
	if value is String and key in TEXTS:
		var words: String = mission.words_of.call(value) if value.begins_with("@") else value
		var now := with_name(words, mission.title(of), mission.title(mission.part_of(of) + "." + other))
		for pair in _turned(other):
			now = with_name(with_name(with_name(now, mission.title(pair[0]), "\u0001"), mission.title(pair[1]), mission.title(pair[0])), "\u0001", mission.title(pair[1]))
		return now if now != words else value
	return value


# --- The sheet -----------------------------------------------------------------------------------

func _fill() -> void:
	parts.clear(_body)
	_body.add_child(look.paragraph(say("about", {"count": chosen.size()}) if chosen.size() != 1 else say("about_one", {"what": mission.title(chosen[0])}), 3, 14, look.SOFT))
	var top: HBoxContainer = look.row(10)
	top.add_child(look.label(say("instead"), 15, look.INK))
	var list: OptionButton = parts.chooser(whom(chosen).map(func(id: String) -> Array: return [id, mission.title(id)]), of, func(now: String) -> void:
		_take(now)
		_fill.call_deferred())
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(list)
	_body.add_child(top)
	_body.add_child(look.label(say("for"), 15, look.INK))
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 3)
	var all := _instead_of(of)
	for n in all.slice(0, MOST_SHOWN):
		flow.add_child(parts.check(mission.title(mission.part_of(of) + "." + n), n in others, func(on: bool) -> void:
			others.erase(n)
			if on:
				others.append(n)
			_fill_foot()))
	var scroll: ScrollContainer = parts.scroll(flow)
	scroll.custom_minimum_size.y = minf(look.px(40) * ceilf(minf(all.size(), MOST_SHOWN) / 4.0), 190.0)
	_body.add_child(scroll)
	var could := _could_be_own()
	if not could.is_empty():
		_body.add_child(look.label(say("own"), 15, look.INK))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 10)
		row.add_theme_constant_override("v_separation", 3)
		for id in could:
			row.add_child(parts.check(mission.title(id), id in own, func(on: bool) -> void:
				own.erase(id)
				if on:
					own.append(id)))
		_body.add_child(row)
		_body.add_child(look.paragraph(say("own_about"), 2, 13, look.FAINT))
	_fill_foot()


func _fill_foot() -> void:
	parts.clear(_foot)
	for other in others:
		var turned := _turned(other)
		if not turned.is_empty():
			var told: Label = look.paragraph(say("turned", {"one": mission.title(turned[0][0]), "other": mission.title(turned[0][1])}), 2, 13, look.SOFT)
			told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_foot.add_child(told)
			break
	_foot.add_child(parts.button(look.say("map.pick.cancel"), window._drop_sheet))
	var count := chosen.size() * others.size()
	var go: Button = parts.main_button(look.say("map.ready.go") if count == 0 else say("go_one" if count == 1 else "go", {"count": count}), make)
	go.disabled = count == 0
	_foot.add_child(go)
