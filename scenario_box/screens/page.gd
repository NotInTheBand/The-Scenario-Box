extends CanvasLayer
## The Scenarios page: what there is to play on the left, the chosen one on the right.
##
## It gets `entries`, a list of Dictionaries, and asks nothing else of anyone:
##   pack, scenario     names, handed back by `play`
##   title, about, group   text; `group` is the heading above it in the list
##   minutes, players   numbers of minutes and of the players it was tried with, may be missing
##   picture            Texture2D, or missing: then a sketch is drawn from `plan` (see plan.gd)
##   mods               names of other mods it needs
##   levels             ["easy", "normal", "hard"], or empty if there is only one
##   levels_say         level -> what the maker says about it, may be missing
##   begins, which      the level the scenario names to begin with, and whose it is (`level_for` in settings.gd). Missing if it names none
##   problems           why it can't be played; empty when it can
##   checking           its pack isn't checked yet: "now", "waits" or "stopped" by the player. Missing once it is. Goes with `problems`
##   lacks              names of those of `mods` that aren't there or are off, may be missing
##   stopped            why it didn't start a moment ago, when it may well start now. Goes with the next try
##   progress           {won, times, best, last, endings: [{title, seen}]}, may be missing. `last`: when it was begun last
##   achievements       [{title, about, earned, secret}], those that were earned first. A secret one has no text before. May be missing
##   saved              {slot, time, changed, count}: the newest battle saved in the middle that can go on, at `time`. `changed`: none can, because
##                      the scenario is another one since. `count`: how many saves there are, 1 if missing. May be missing
##   campaign           {title, last}: a campaign goes on with this one, since `last`. May be missing
##   seats              how many people it has places for
##   ours               it comes with the Box, may be missing
##   versus             whether they play against each other, may be missing
##   alone_as           [{seat, name}], as whom somebody alone can play. Only if there are several
##   roles              names of the roles, if there are several. May be missing
##   aims               the goals that are known before the battle: [{text, optional}], may be missing
##   chapter            {campaign (title), number, of}: which mission of a campaign it is. May be missing
##   mine               the player made it, may be missing
##   version, by        which version it is, and who made it. May be missing or "". The list has a folder for each maker (`_folder_of`)
##   page               the number of its page on Nexus Mods, 0 or missing if nobody knows
##   added              {before}: the player added it here, so it can be removed here. `before`: the version it replaced, or ""
##   received           {keep, days}: it came from another player and goes away in so many days, unless it is kept. Missing for all others

signal play(pack: String, scenario: String)     # with what `picks` says
## "easy", "normal" or "hard"
signal level_picked(entry: Dictionary, to: String)
signal closed
## The player wants a pack to be checked now, or not to wait for it.
signal check(pack: String, yes: bool)
## To the battle that was saved in the middle, and away with it.
signal go_on(pack: String, scenario: String)
signal forget(pack: String, scenario: String)
## All saves in one place. `pack` and `scenario`: only that one's at first, or "" for all.
signal saves(pack: String, scenario: String)
## All achievements of this entry.
signal achievements(entry: Dictionary)
## The player wants to make a scenario of their own.
signal build
# This one in the editor: one of ours as a copy, one of the player's own as it is.
signal edit(pack: String, scenario: String, copy: bool)
## Lobbies of our own, with others.
signal together
## Only for what came from another player.
signal keep(pack: String, yes: bool)
signal delete(pack: String)
## Add one from a file.
signal add
## Only for what was added that way.
signal remove(pack: String)
signal go_back(pack: String)
## What our mod manager adds.
signal manager
signal options

const LIST_WIDE := 420.0
const FILTERS := ["all", "new", "several", "mine"]

var look: RefCounted
var plan_script: GDScript
var land := Callable()          # for plan.gd
var tips: RefCounted
var before_all: Control        # what the player should know first (notice.gd), or null
var entries := []
## Shown instead of Play when nothing can be started at all, for example after an update of the game.
var blocked := ""

## What just happened, at the top of the page: {"text", "button", "does"}. `button` is a key and `does` what it is for, both may be missing.
var notice := {}
## Which folders the player has opened or closed: key of `_folder_of` -> bool. Whoever makes the page may keep it for the next one.
var folders_open := {}
var level := "normal"        # the difficulty that is chosen for the entry that is shown
var level_of := Callable()   # (entry) -> its level

var _root: Control
var _notice: VBoxContainer
var _list: VBoxContainer
var _middle: HBoxContainer
var _nothing: Control         # in the place of list and details when there is no scenario at all
var _blocked: Control
var _blocked_words: Label
var _keys: Label
var _tip: Control             # the line about our mod manager at the bottom
var _detail: Control
var _story: ScrollContainer   # around what is said about the chosen one, only with large text
var _search: LineEdit
var _chips: HFlowContainer
var _filter := "all"
var _rows: Array[Button] = []
var _shown: Array[int] = []  # for each row, which of `entries` it is. The one played last has two rows
var _heads := {}             # key of a folder in the list -> its button
var _narrowed := false       # whether a search or a filter leaves some out
var _narrowed_by := []
var _shut := {}              # folders that were closed since then. There all others are open, because the player looks for something
var _has_top := false        # whether the first row is the one played last
var _opened_for := ""        # the folder that was opened only because the page began in it
var _in_list := {}           # what `_list` holds: what a part of it says -> the parts that say it. `fill` makes only what is new
var _from_before := {}       # the same during `fill`, for what wasn't used again yet
var _so_far := 0             # and how many parts are in their place
var _sheet_is := 0           # what the sheet at the right was made from, 0 to make it anew
var _chosen := -1           # which of `entries`
var _at := -1               # which row
var _touched := false       # whether the player has done anything here yet
var _brings := {}           # [pack, scenario] -> {value: answer}, what is taken along alone
var _as := {}               # [pack, scenario] -> the role somebody alone plays, if they picked another than the first
var _chosen_name := []      # pack and scenario, because `entries` may be new


func _ready() -> void:
	_touched = not _chosen_name.is_empty()
	layer = 51
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_root.add_child(look.shade())
	var all: VBoxContainer = look.page_column()
	_root.add_child(all)
	# Other ways to go from here stand at the top, what belongs to this page at the bottom.
	var head: HBoxContainer = look.head(look.say("page.title"))
	all.add_child(head)
	var more: Button = look.button(look.say("page.add"))
	more.pressed.connect(func() -> void: add.emit())
	var others: Button = look.button(look.say("page.together"))
	others.pressed.connect(func() -> void: together.emit())
	others.add_child(look.badge(look.say("page.experimental")))
	var own: Button = look.button(look.say("page.build"))
	own.pressed.connect(func() -> void: build.emit())
	var kept: Button = look.button(look.say("saves.button"))
	kept.pressed.connect(func() -> void: saves.emit("", ""))
	for b in [kept, more, others, own]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(b)
	all.add_child(look.gap(24))
	if before_all != null:
		all.add_child(before_all)
		all.add_child(look.gap(20))
	_notice = look.column()
	all.add_child(_notice)
	show_notice(notice)
	_blocked = look.column(16)
	all.add_child(_blocked)
	var why: PanelContainer = look.told(look.WARN)
	_blocked.add_child(why)
	_blocked_words = look.paragraph("", 3, 15, look.INK)
	why.add_child(_blocked_words)
	_blocked.add_child(look.gap())
	_middle = look.row(40)
	_middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(_middle)
	_nothing = _no_scenarios()
	all.add_child(_nothing)
	var left: VBoxContainer = look.column(10)
	_middle.add_child(left)
	_search = look.field("", 60)
	_search.text_changed.connect(func(_text: String) -> void:
		fill()
		# Enter plays what is chosen, so it has to be the one whose name was typed.
		if not _rows.is_empty() and not _words().is_empty() and _is_named(entries[_shown[0]]) and not _is_named(entries[_chosen]):
			_choose_row(0))
	left.add_child(_search)
	_chips = look.flow()
	left.add_child(_chips)
	left.add_child(look.gap(4))
	var scroll: ScrollContainer = look.scroll()
	scroll.custom_minimum_size.x = LIST_WIDE
	left.add_child(scroll)
	_list = look.column(2)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	# A line above or below the list comes and goes, and the chosen row stays in sight.
	scroll.resized.connect(func() -> void: _keep_in_sight.call_deferred())
	_detail = look.column()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_middle.add_child(_detail)
	all.add_child(look.gap(14))
	_tip = tips.line("blocked" if blocked != "" else "page")
	all.add_child(_tip)
	all.add_child(look.gap(14))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	var back: Button = look.button(look.say("page.back"))
	back.pressed.connect(close)
	foot.add_child(back)
	_keys = look.keys("")
	foot.add_child(_keys)
	var how: Button = look.button(look.say("page.options"))
	how.pressed.connect(func() -> void: options.emit())
	foot.add_child(how)
	var ours: Button = look.button(look.say("page.manager"))
	ours.pressed.connect(func() -> void: manager.emit())
	foot.add_child(ours)
	fill()


func show_notice(what: Dictionary) -> void:
	notice = what
	if _notice == null:
		return
	for child in _notice.get_children():
		_notice.remove_child(child)
		child.queue_free()
	_notice.visible = not what.is_empty()
	# One line at a time. With large text there is no room for two.
	if _tip != null and not what.is_empty():
		tips.rest(_tip, true)
	if what.is_empty():
		return
	var line: HBoxContainer = look.row(16)
	var text: Label = look.paragraph(what.text, 2, 15, look.INK, 520)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(text)
	if what.has("button"):
		var does: Button = look.button(what.button)
		does.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		does.pressed.connect(what.does)
		line.add_child(does)
	var pane: PanelContainer = look.told()
	pane.add_child(line)
	_notice.add_child(pane)
	_notice.add_child(look.gap(16))


## Shows `entries` anew and keeps the chosen one. If it is gone, its neighbour, and at first the one played last if it
## isn't finished, or else the first that isn't.
func fill() -> void:
	# While packs are still being checked, the best place to begin may come last. What the page chose by itself may change.
	if not _touched and _chosen >= 0:
		_chosen = -1
		_chosen_name = []
	if not _touched:
		folders_open.erase(_opened_for)
		_opened_for = ""
	var before := _chosen
	var was_at_top := _at == 0 and _has_top
	var name_before := _chosen_name
	var head_before = _heads.find_key(get_viewport().gui_get_focus_owner()) if is_inside_tree() else null
	if _at >= 0 and _at < _rows.size():
		look.choose_row(_rows[_at], false)
	_from_before = _in_list
	_in_list = {}
	_so_far = 0
	_rows.clear()
	_shown.clear()
	_heads.clear()
	_chosen = -1
	_at = -1
	_has_top = false
	_middle.visible = not entries.is_empty()
	_nothing.visible = entries.is_empty()
	_keys.text = look.say("page.keys_empty" if entries.is_empty() else "page.keys")
	_blocked.visible = blocked != ""
	_blocked_words.text = look.plain(look.again(blocked))
	_search.placeholder_text = look.say("page.search_one") if entries.size() == 1 else look.say("page.search", {count = entries.size()})
	_fill_chips()
	if entries.is_empty():
		_drop_the_rest()
		_empty_detail()
		tips.rest(_tip, true)
		_nothing.get_meta("first").grab_focus.call_deferred()
		return
	var was_narrowed := _narrowed
	_narrowed = _filter != "all" or not _words().is_empty()
	if _narrowed_by != [_filter, _words()]:
		_narrowed_by = [_filter, _words()]
		_shut = {}
	var last := -1 if _narrowed or entries.size() < 2 else _played_last()
	var folders := _in_folders()
	if folders.is_empty():
		_drop_the_rest()
		_show_nothing_found()
		return
	var order := [last] if last >= 0 else []
	for folder: Dictionary in folders:
		order.append_array(folder.has)
	var chosen := _same_in(order, name_before)
	var stays := chosen >= 0 and before >= 0 and not was_narrowed
	if chosen < 0:
		chosen = clampi(before, 0, entries.size() - 1) if before >= 0 and not _narrowed else _to_begin_with(order)
	# Only a folder that the player closed over the chosen one stays closed.
	if not _narrowed and not stays and chosen != last:
		var key := _folder_of(entries[chosen])
		if not _is_open(key, folders.size()):
			folders_open[key] = true
			if not _touched:
				_opened_for = key
	if last >= 0:
		_has_top = true
		_put_heading(look.say("page.campaign" if _goes_on(entries[last]) else "page.last"))
		_add_row(last)
		_put_gap(20)
	for folder: Dictionary in folders:
		_add_folder(folder, _is_open(folder.key, folders.size()))
	_drop_the_rest()
	var row := _shown.find(chosen)
	if row == 0 and _has_top and stays and not was_at_top:
		row = maxi(0, _shown.rfind(chosen))
	if head_before != null and _heads.has(head_before):
		_heads[head_before].grab_focus()
	if row >= 0:
		_choose_row(row)
	else:
		_show(chosen)


# The one that was chosen before, or -1. In the place of a pack that is checked now stands its first scenario.
func _same_in(order: Array, was: Array) -> int:
	var first := -1
	for i: int in order if not was.is_empty() else []:
		if [entries[i].pack, entries[i].scenario] == was:
			return i
		if first < 0 and was[1] == "" and entries[i].pack == was[0]:
			first = i
	return first


func _to_begin_with(order: Array) -> int:
	for i: int in order:
		if not entries[i].has("checking") and (entries[i].has("campaign") or not _progress(entries[i]).get("won", false)):
			return i
	return order[0]


## Whose folder it lies in. Ours is known by where it lies, never by a name that anybody can write into a file.
func _folder_of(entry: Dictionary) -> String:
	if entry.get("ours", false):
		return "ours"
	if entry.get("mine", false):
		return "mine"
	var by := _maker(entry)
	return "by " + by.to_lower() if by != "" else "received" if entry.get("received") is Dictionary else "unknown"


func _maker(entry: Dictionary) -> String:
	return look.plain(entry.get("by", ""), 60).strip_edges()


func _name_of_folder(entry: Dictionary) -> String:
	var key := _folder_of(entry)
	return _maker(entry) if key.begins_with("by ") else look.say({mine = "page.yours", received = "page.received"}.get(key, "folder." + key))


# What is to be shown: [{key, name, has: [which of `entries`]}]. First the player's own, then the makers by their names, and ours last, as
# there are many of them. While somebody searches, those with the words in a name come first, in the list and in each folder.
func _in_folders() -> Array:
	var found := range(entries.size()).filter(func(i: int) -> bool: return _fits(entries[i], _filter) and _is_found(entries[i]))
	var searches := not _words().is_empty()
	if searches:
		found = found.filter(func(i: int) -> bool: return _is_named(entries[i])) + found.filter(func(i: int) -> bool: return not _is_named(entries[i]))
	var by_key := {}
	for i: int in found:
		var key := _folder_of(entries[i])
		if not by_key.has(key):
			by_key[key] = {key = key, name = _name_of_folder(entries[i]), has = []}
		by_key[key].has.append(i)
	var out := by_key.values()
	if not searches:
		var place := func(folder: Dictionary) -> int: return ["mine", "", "unknown", "received", "ours"].find("" if folder.key.begins_with("by ") else folder.key)
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var at := [place.call(a), place.call(b)]
			return at[0] < at[1] if at[0] != at[1] else a.name.naturalnocasecmp_to(b.name) < 0)
	return out


# A single folder is open from the start: there is nothing to choose between.
func _is_open(key: String, count: int) -> bool:
	return not _shut.has(key) if _narrowed else folders_open.get(key, count == 1)


func _turn_folder(key: String, open: bool) -> void:
	_touched = true
	if not _narrowed:
		folders_open[key] = open
	elif open:
		_shut.erase(key)
	else:
		_shut[key] = true
	fill()


func _add_folder(folder: Dictionary, open: bool) -> void:
	var all: Array = folder.has
	var won := all.filter(func(i: int) -> bool: return _progress(entries[i]).get("won", false)).size()
	var under: String = look.say("folder.one" if all.size() == 1 else "folder.count", {count = all.size()})
	if won > 0:
		under = look.say("folder.won", {count = all.size(), won = won})
	if folder.key == "ours":
		under = look.say("page.demos") + "   ·   " + under
	var head: Button = _put(["folder", folder.key, folder.name, under, open], _head.bind(folder.key, folder.name, under, open))
	_heads[folder.key] = head
	_put_gap(6)
	if not open:
		return
	if folder.key == "ours":
		var words: String = look.say("page.demos_about")
		_put(["demos", words], func() -> Control: return look.paragraph(words, 5, 14, look.SOFT))
		_put_gap(10)
	# The name of a mod says something new only where a mod has several, or where it isn't the name of the folder.
	var groups := all.map(func(i: int) -> String: return entries[i].get("group", ""))
	var headings := all.any(func(i: int) -> bool: return entries[i].has("chapter")) \
		or groups.any(func(group: String) -> bool: return group != folder.name and groups.count(group) > 1)
	var group = null
	for i: int in all:
		if headings and entries[i].get("group", "") != group:
			if group != null:
				_put_gap(14)
			group = entries[i].get("group", "")
			_put_heading(_name_of_group(i))
		_add_row(i)
	_put_gap(14)


func _head(key: String, title: String, under: String, open: bool) -> Button:
	var made: Button = look.folder_row(title, under, open)
	made.set_meta("folder", key)
	made.set_meta("open", open)
	made.pressed.connect(func() -> void: _turn_folder(key, not open))
	return made


# The next part of the list. One that says the same was perhaps there before, and then it only comes to its new place: with hundreds of
# scenarios, making all of them anew takes long, and the page is filled again whenever another pack is checked.
func _put(says: Array, make: Callable) -> Control:
	var same: Array = _from_before.get(says, [])
	var made: Control = make.call() if same.is_empty() else same.pop_front()
	if made.get_parent() == null:
		_list.add_child(made)
	if made.get_index() != _so_far:
		_list.move_child(made, _so_far)
	_so_far += 1
	_in_list.get_or_add(says, []).append(made)
	return made


func _put_gap(high: int) -> void:
	_put(["gap", high], func() -> Control: return look.gap(high))


func _put_heading(text: String) -> void:
	_put(["group", text], func() -> Control: return look.group(text))
	_put_gap(6)


# Whatever of the list wasn't used again.
func _drop_the_rest() -> void:
	for parts in _from_before.values():
		for part: Control in parts:
			_list.remove_child(part)
			part.queue_free()
	_from_before = {}


# A campaign says that it is one, and how far the player has come.
func _name_of_group(first: int) -> String:
	var entry: Dictionary = entries[first]
	if not entry.has("chapter"):
		return entry.get("group", "")
	var missions := entries.filter(func(e: Dictionary) -> bool: return _same_campaign(e, entry))
	# Where the way forks, two missions have the same number, and one of them is enough.
	var won := {}
	for e: Dictionary in missions:
		if _progress(e).get("won", false):
			won[e.chapter.number] = true
	return look.say("page.of_campaign" if not won.is_empty() else "page.a_campaign", {title = entry.chapter.campaign, count = entry.chapter.of, won = won.size()})


func _add_row(i: int) -> void:
	var entry: Dictionary = entries[i]
	var bad := not (entry.get("problems", []) as Array).is_empty() and not entry.has("checking")
	var won: bool = _progress(entry).get("won", false)
	var stage := []
	if entry.has("chapter"):
		var next: bool = entry.has("campaign") or _is_the_beginning(entry)
		# The line to the missions before and after it, where they stand beside it in the list.
		var beside := _filter == "all" and _words().is_empty() and not (_rows.is_empty() and _is_twice(i))
		stage = [int(entry.chapter.number), "next" if next else "done" if won else "",
			beside and i > 0 and _same_campaign(entry, entries[i - 1]), beside and i + 1 < entries.size() and _same_campaign(entry, entries[i + 1])]
	# All that a row shows has to be in here.
	var says := ["row", str(entry.title), _state(entry), bad or entry.has("stopped"), not bad and won and stage.is_empty(), stage]
	var made: Button = _put(says, _row.bind(says))
	_rows.append(made)
	_shown.append(i)


func _played_last() -> int:
	var out := -1
	var when := 0.0
	for i in entries.size():
		var at := maxf(float(_progress(entries[i]).get("last", 0.0)), float(entries[i].get("campaign", {}).get("last", 0.0)))
		if at > when:
			out = i
			when = at
	return out


# Whether a campaign waits here, and nothing was begun since.
static func _goes_on(entry: Dictionary) -> bool:
	return entry.has("campaign") and entry.campaign.last >= float(_progress(entry).get("last", 0.0))


static func _fits(entry: Dictionary, filter: String) -> bool:
	match filter:
		"new":
			return _progress(entry).is_empty()
		"several":
			return int(entry.get("seats", 1)) > 1
		"mine":
			return entry.get("mine", false)
	return true


func _words() -> PackedStringArray:
	return _search.text.to_lower().split(" ", false)


# Whether the words are in the name itself. Those come first.
func _is_named(entry: Dictionary) -> bool:
	return Array(_words()).all(func(word: String) -> bool: return word in str(entry.title).to_lower())


# Every word has to be in there somewhere, in any order.
func _is_found(entry: Dictionary) -> bool:
	var text := ("%s\n%s\n%s\n%s" % [entry.title, entry.get("about", ""), entry.get("group", ""), _name_of_folder(entry)]).to_lower()
	for word in _words():
		if not word in text:
			return false
	return true


# A filter that would show nothing isn't offered. If the one in use has run out, everything is shown again.
func _fill_chips() -> void:
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	var good := FILTERS.filter(func(f: String) -> bool: return entries.any(func(e: Dictionary) -> bool: return _fits(e, f)))
	if not _filter in good:
		_filter = "all"
	_chips.visible = good.size() > 1
	for f in good:
		var made: Button = look.chip(look.say("filter." + f), f == _filter)
		made.set_meta("filter", f)
		made.pressed.connect(func() -> void:
			_filter = f
			fill())
		_chips.add_child(made)


func _show_all() -> void:
	_filter = "all"
	_search.text = ""
	fill()


func _show_nothing_found() -> void:
	_empty_detail()
	_detail.add_child(look.empty(look.say("page.nothing_found"), look.say("page.nothing_found_help")))
	var all: Button = look.button(look.say("page.show_all"))
	all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.pressed.connect(_show_all)
	_put(["all"], func() -> Control: return all)


# A row that says this. It may stand for another scenario later, so it asks each time which one it is now.
func _row(says: Array) -> Button:
	var made: Button = look.list_row()
	var inside: HBoxContainer = look.row(12)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 16
	inside.offset_right = -14
	made.add_child(inside)
	if not says[5].is_empty():
		inside.add_child(look.stage(says[5][0], says[5][1], says[5][2], says[5][3]))
	inside.add_child(look.two_lines(says[1], says[2], look.WARN if says[3] else look.FAINT))
	if says[4]:
		var tick: Control = look.mark("done", look.GOOD, 20)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(tick)
	made.focus_entered.connect(func() -> void: _choose_row(_rows.find(made)))
	made.pressed.connect(func() -> void:
		var row := _rows.find(made)
		if row < 0:
			return
		_choose_row(row)
		if _was_double(_shown[row]):
			_play())
	return made


# Whether this row is the one at the top, for the scenario that was played last.
func _is_twice(i: int) -> bool:
	return entries.size() > 1 and _played_last() == i


static func _same_campaign(one: Dictionary, other: Dictionary) -> bool:
	return one.has("chapter") and other.has("chapter") and one.pack == other.pack and one.chapter.campaign == other.chapter.campaign


var _last_click := [-1, 0]

func _was_double(i: int) -> bool:
	var now := Time.get_ticks_msec()
	var yes: bool = _last_click[0] == i and now - _last_click[1] < 400
	_last_click = [i, now]
	return yes


func _state(entry: Dictionary) -> String:
	if entry.has("checking"):
		return look.say("state.checking_" + entry.checking)
	if not (entry.get("problems", []) as Array).is_empty():
		return look.say("state.problem" if (entry.get("lacks", []) as Array).is_empty() else "state.lacks")
	if entry.has("stopped"):
		return look.say("state.stopped")
	if _is_saved(entry):
		return look.say("state.saved", {time = look.clock(entry.saved.time)})
	if entry.has("campaign"):
		return look.say("state.campaign")
	var progress := _progress(entry)
	if progress.get("won", false):
		return look.say("state.won", {time = look.clock(progress.best)}) if progress.has("best") else look.say("state.won_only")
	if not progress.is_empty():
		return look.say("state.tried")
	if _is_the_beginning(entry):
		return look.say("state.begin")
	if entry.has("chapter") and entry.chapter.get("fork", false):
		return look.say("state.fork")
	var facts: String = look.facts(entry, true)
	return facts if facts != "" else look.say("state.new")


# The first mission of the first campaign, as long as nothing was played.
func _is_the_beginning(entry: Dictionary) -> bool:
	if not entry.has("chapter") or entry.chapter.number != 1 or entries.any(func(e: Dictionary) -> bool: return not _progress(e).is_empty()):
		return false
	var first: Dictionary = entries.filter(func(e: Dictionary) -> bool: return e.has("chapter") and e.chapter.number == 1)[0]
	return first.pack == entry.pack and first.scenario == entry.scenario


# Whether there is a saved battle that can go on.
static func _is_saved(entry: Dictionary) -> bool:
	return entry.get("saved") is Dictionary and not entry.saved.get("changed", false)


# Whether going on with it is what the player most likely wants. After a victory it is the mission from its start.
static func _goes_on_first(entry: Dictionary) -> bool:
	return _is_saved(entry) and not entry.saved.get("before_win", false)


static func _progress(entry: Dictionary) -> Dictionary:
	var progress = entry.get("progress")
	return progress if progress is Dictionary else {}


# The page may have been filled anew since this was asked for.
func _focus(row: Variant) -> void:
	if is_instance_valid(row) and row.is_inside_tree():
		row.grab_focus()


## One of `entries`. If the search or a filter hides it, everything is shown again.
func choose(i: int) -> void:
	if i == _chosen or i < 0 or i >= entries.size():
		return
	_touched = true
	if not i in _shown:
		_chosen = i
		_chosen_name = [entries[i].pack, entries[i].scenario]
		_filter = "all"
		_search.text = ""
		folders_open[_folder_of(entries[i])] = true
		fill()
	_choose_row(_shown.find(i))


func _choose_row(row: int) -> void:
	if row == _at or row < 0 or row >= _rows.size():
		return
	if _at >= 0 and _at < _rows.size():
		look.choose_row(_rows[_at], false)
	look.choose_row(_rows[row], true)
	_at = row
	# Whoever is writing in the search goes on writing, and whoever opens a folder stays there.
	if not _rows[row].has_focus() and not _search.has_focus() and not _heads.values().any(func(head: Button) -> bool: return head.has_focus()):
		_focus.call_deferred(_rows[row])
	_show(_shown[row])


# At the right. Its row may lie in a closed folder.
func _show(i: int) -> void:
	if i == _chosen:
		return
	_chosen = i
	_chosen_name = [entries[i].pack, entries[i].scenario]
	# While other packs are checked, the sheet stays as it is, also under a mouse button that is just being pressed.
	var is_now := [entries[i], blocked, notice.is_empty(), look.big, look.say("page.play")].hash()
	if is_now != _sheet_is or _detail.get_child_count() != 1:
		_empty_detail()
		_detail.add_child(_sheet(entries[i]))
		_sheet_is = is_now
	# One line about it is enough at a time.
	tips.rest(_tip, not notice.is_empty() or before_all != null and before_all.visible or look.big >= 1.3 or not (entries[i].get("lacks", []) as Array).is_empty() or blocked == "" and _played_last() < 0)


# Large text in a small window: there is only room for what the page is about.
func _is_small() -> bool:
	return look.big >= 1.3 and get_viewport().get_visible_rect().size.y < 900.0


func _keep_in_sight() -> void:
	if _at == 0:                   # with its heading
		(_list.get_parent() as ScrollContainer).scroll_vertical = 0
		return
	if _at >= 0 and _at < _rows.size() and is_instance_valid(_rows[_at]) and _rows[_at].is_inside_tree():
		(_list.get_parent() as ScrollContainer).ensure_control_visible(_rows[_at])


func _empty_detail() -> void:
	_sheet_is = 0
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()


func _sheet(entry: Dictionary) -> Control:
	var sheet: PanelContainer = look.pane(14)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var all: VBoxContainer = look.column()
	sheet.add_child(all)
	var picture: Control
	if entry.get("picture") is Texture2D:
		picture = TextureRect.new()
		picture.texture = entry.picture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		picture = plan_script.new()
		picture.look = look
		picture.land = land
		picture.content = entry.get("plan", {})
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Large text needs the room more than the picture does.
	picture.custom_minimum_size.y = 90 if look.big < 1.3 else 40
	all.add_child(picture)
	# With big text the lines about a save need its room, or "Back" would lie outside of a small window.
	# The same goes for a line above the list, which would leave two lines of what is said about the scenario.
	picture.visible = not _is_small() and not (look.big > 1.2 and (entry.get("saved") is Dictionary or before_all != null and before_all.visible))

	var frame := MarginContainer.new()
	for side in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 16)
	for side in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 22 if side == "top" else 12)
	all.add_child(frame)
	var under: VBoxContainer = look.column(22)
	frame.add_child(under)
	var halves: HBoxContainer = look.row(44)
	# Room for the usual amount of text, so the picture keeps its size from one scenario to the next.
	halves.custom_minimum_size.y = 196
	_story = null
	if look.big < 1.3:
		under.add_child(halves)
	else:
		# Large text may need more room than there is.
		_story = look.scroll()
		_story.custom_minimum_size.y = 120
		_story.size_flags_stretch_ratio = 3.0
		halves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_story.add_child(halves)
		under.add_child(_story)
		frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		frame.size_flags_stretch_ratio = 3.0

	var story: VBoxContainer = look.column(8)
	story.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	halves.add_child(story)
	if entry.has("chapter"):
		story.add_child(look.paragraph(look.say("page.chapter_fork" if entry.chapter.get("fork", false) else "page.chapter", entry.chapter), 2, 13, look.FAINT, 560))
	story.add_child(look.paragraph(entry.title, 2, 30, look.INK, 660))
	story.add_child(look.paragraph(look.facts(entry), 2, 14, look.ACCENT, 520))
	if entry.get("version", "") != "" or entry.get("by", "") != "":
		story.add_child(_version_line(entry))
	story.add_child(look.gap(2))
	story.add_child(look.paragraph(entry.get("about", ""), 5, 16, look.SOFT))
	if _story != null and _shows(entry) != "":
		story.add_child(look.paragraph(_shows(entry), 6, 14, look.SOFT))

	var problems: Array = entry.get("problems", [])
	var side: VBoxContainer = look.column(8)
	side.custom_minimum_size.x = 270
	halves.add_child(side)
	if entry.has("checking"):
		side.custom_minimum_size.x = 380
		side.add_child(look.heading(look.say("page.checking" if entry.checking != "stopped" else "page.not_checked"), look.ACCENT))
		side.add_child(look.paragraph(look.say("page.checking_help" if entry.checking != "stopped" else "page.not_checked_help"), 6, 14, look.INK))
	elif problems.is_empty() and entry.has("stopped"):
		side.custom_minimum_size.x = 380
		side.add_child(look.heading(look.say("page.stopped"), look.WARN))
		side.add_child(look.paragraph(look.again(entry.stopped), 6, 14, look.INK))
	elif problems.is_empty():
		if entry.has("campaign"):
			side.add_child(look.heading(look.say("page.campaign"), look.ACCENT))
			side.add_child(look.paragraph(look.say("page.goes_on", {title = entry.campaign.title}), 3, 15, look.INK))
			side.add_child(look.gap(6))
		if _progress(entry).is_empty() and not entry.get("roles", []).is_empty():
			look.add_roles(side, entry)
		elif _progress(entry).is_empty() and not entry.has("campaign") and not entry.get("aims", []).is_empty():
			_add_aims(side, entry.aims)
		else:
			_add_progress(side, _progress(entry))
		if not (entry.get("achievements", []) as Array).is_empty():
			_add_achievements(side, entry)
	else:
		side.custom_minimum_size.x = 380
		side.add_child(look.heading(look.say("page.problems"), look.WARN))
		for problem in problems.slice(0, 4):
			side.add_child(look.paragraph(look.again(problem), 3, 14, look.INK))
		if problems.size() > 4:
			side.add_child(look.label(look.say("page.more_problems", {count = problems.size() - 4}), 14, look.FAINT))

	# In large text or another language, a long line may not push the sheet out of the window.
	for child in side.get_children():
		if child is Label:
			child.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var stopped := blocked != "" or not problems.is_empty()
	if entry.get("received") is Dictionary:
		var received: HBoxContainer = look.row(12)
		under.add_child(received)
		_add_received(received, entry)

	if entry.get("saved") is Dictionary:
		var saved: HBoxContainer = look.row(12)
		under.add_child(saved)
		# Continue stays where it is while the player is asked about deleting, so that no button takes the place of another.
		var about_it: HBoxContainer = look.row(12)
		about_it.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		saved.add_child(about_it)
		_add_saved(about_it, entry)
		if _is_saved(entry):
			var on: Button = look.button(look.say("page.continue", {time = look.clock(entry.saved.time)}), _goes_on_first(entry))
			on.disabled = stopped
			on.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			on.pressed.connect(_play.bind(false, false, true))
			saved.add_child(on)
	if entry.get("added") is Dictionary:
		var own: HBoxContainer = look.row(12)
		under.add_child(own)
		_add_removing(own, entry)

	if not entry.has("checking") and (entry.get("ours", false) or entry.get("mine", false)):
		var to_editor: HBoxContainer = look.row(12)
		under.add_child(to_editor)
		_add_editing(to_editor, entry)

	if not (entry.get("lacks", []) as Array).is_empty() and not _is_small() and (look.big < 1.3 or notice.is_empty() and before_all == null):
		under.add_child(tips.line("needs"))
	if not stopped and not entry.has("checking") and not _goes_on_first(entry) and (entry.has("brings") or entry.has("alone_as")):
		_add_brings(under, entry)
	var foot: HBoxContainer = look.row(20)
	under.add_child(foot)
	var needs: Array = entry.get("mods", [])
	var words: String = look.say("page.data_only") if needs.is_empty() else look.say("page.needs_mods", {mods = ", ".join(needs)})
	if needs.is_empty() and (entry.get("ours", false) or not problems.is_empty()):
		# It is good to know about a stranger's, and nobody asks it about ours.
		# It may have been refused because it does hold code, so nothing good is said about it.
		words = ""
	if not (entry.get("lacks", []) as Array).is_empty():
		words = look.say("page.lacks_next")
	if words == "" and _needs_others(entry) and problems.is_empty():
		words = look.say("page.alone_ai" if entry.has("ai_leads") else "page.alone_help")
	var about_mods: Label = look.paragraph(words, 3, 14, look.FAINT if (entry.get("lacks", []) as Array).is_empty() else look.INK)
	about_mods.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(about_mods)
	var won: bool = _progress(entry).get("won", false)
	var checks: bool = entry.has("checking")
	var go: Button = look.button(look.say(("page.check" if entry.checking == "stopped" else "page.check_not") if checks else "page.from_start" if _goes_on_first(entry) else ("page.alone_play" if entry.has("ai_leads") else "page.alone") if _needs_others(entry) else "page.go_on" if entry.has("campaign") and won else "page.again" if won else "page.play"), entry.checking == "stopped" if checks else not _goes_on_first(entry) and not _needs_others(entry))
	go.custom_minimum_size.x = 170
	go.disabled = not checks and stopped
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(func() -> void:
		if checks:
			check.emit(entry.pack, entry.checking == "stopped")
		else:
			_play(true, true))
	if not go.disabled and not (entry.get("levels", []) as Array).is_empty():
		foot.add_child(_levels(entry))
	if int(entry.get("seats", 1)) > 1 and not checks and problems.is_empty() and blocked == "":
		# The lobby page keeps this one chosen. Where people play against each other it is the way to play.
		var with: Button = look.button(look.say("page.with_others"), _needs_others(entry))
		with.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		with.pressed.connect(func() -> void: together.emit())
		foot.add_child(with)
	foot.add_child(go)
	if _needs_others(entry) and go.get_index() > 1:
		foot.move_child(go, 1)              # the main button stands at the right
	return sheet


# How difficult it will be, beside Play. What it means stands below.
func _levels(entry: Dictionary) -> Control:
	var levels: Array = entry.levels
	var says: Variant = entry.get("levels_say")
	if level_of.is_valid():
		level = level_of.call(entry)
	var both: VBoxContainer = look.column(6)
	both.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var help: Label = look.paragraph("", 3, 13, look.FAINT)
	var tell := func() -> void:
		help.text = look.level_help(level, says)
	var chips: HFlowContainer = look.levels(levels, level, func(to: String) -> void:
		level = to
		tell.call()
		level_picked.emit(entry, to))
	chips.custom_minimum_size.x = look.px(330)
	# Room for the longest of them, so that the buttons stay under the mouse.
	var now := level
	var font: Font = help.get_theme_font("font")
	for one in levels:
		level = one
		tell.call()
		var high: float = font.get_multiline_string_size(help.text, HORIZONTAL_ALIGNMENT_LEFT, look.px(330), look.px(13), help.max_lines_visible).y
		help.custom_minimum_size.y = maxf(help.custom_minimum_size.y, high)
	help.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	level = now
	tell.call()
	both.add_child(chips)
	both.add_child(help)
	return both


# Whoever hasn't played it yet reads here what it will be about.
func _add_aims(into: VBoxContainer, aims: Array) -> void:
	into.add_child(look.heading(look.say("page.aims")))
	for aim in look.main_first(aims).slice(0, 3):
		var line: HBoxContainer = look.row(10)
		line.add_child(look.mark("open", look.GOLD, 18))
		var both: VBoxContainer = look.column()
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(look.paragraph(aim.text, 3, 15, look.INK))
		if aim.optional:
			both.add_child(look.label(look.say("goals.extra"), 13, look.FAINT))
		line.add_child(both)
		into.add_child(line)
	if aims.size() > 3:
		into.add_child(look.label(look.say("page.more_problems", {count = aims.size() - 3}), 14, look.FAINT))


func _add_progress(into: VBoxContainer, progress: Dictionary) -> void:
	into.add_child(look.heading(look.say("page.progress")))
	if int(progress.get("times", 0)) == 0:
		into.add_child(look.label(look.say("page.not_played" if progress.is_empty() else "state.tried"), 15, look.SOFT))
		return
	if progress.has("best"):
		into.add_child(look.label(look.say("page.best", {time = look.clock(progress.best)}), 15, look.INK))
	if progress.get("level", "") in ["easy", "normal", "hard"]:
		into.add_child(look.label(look.say("page.won_on", {level = look.say("level." + progress.level)}), 15, look.INK))
	into.add_child(look.label(look.say("page.played_once" if int(progress.times) == 1 else "page.played", {count = int(progress.times)}), 15, look.INK))
	var endings: Array = progress.get("endings", [])
	if endings.size() > 1:
		into.add_child(look.gap(4))
		into.add_child(look.heading(look.say("page.endings")))
		for ending in endings.slice(0, 5):
			var line: HBoxContainer = look.row(10)
			var seen: bool = ending.get("seen", false)
			line.add_child(look.mark("done" if seen else "open", look.GOOD if seen else look.FAINT, 18))
			var name: Label = look.label(ending.title if seen else look.say("page.unseen"), 15, look.INK if seen else look.FAINT)
			name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(name)
			into.add_child(line)


# Only how many. What they are stands on a page of its own, because there can be many.
func _add_achievements(into: VBoxContainer, entry: Dictionary) -> void:
	var earned: int = entry.achievements.filter(func(a: Dictionary) -> bool: return a.earned).size()
	if into.get_child_count() > 0:
		into.add_child(look.gap(4))
	var all: Button = look.chip(look.say("achievement.button", {earned = earned, all = entry.achievements.size()}))
	all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	all.pressed.connect(func() -> void: achievements.emit(entry))
	into.add_child(all)


# What one of our demos is there to show. Which words these are goes by the name of its file.
func _shows(entry: Dictionary) -> String:
	var key: String = "page.demo." + str(entry.scenario)
	return look.say("page.demo_shows", {what = look.say(key)}) if entry.get("ours", false) and look.words.has(key) else ""


# The way into the editor, for whoever wants to see how it is made or go on with their own.
func _add_editing(into: HBoxContainer, entry: Dictionary) -> void:
	var copy: bool = not entry.get("mine", false)
	# With large text there is no room beside the button, so what it shows stands above, where it can be scrolled.
	var words: String = look.say("page.own_help") if not copy else _shows(entry) if _story == null else ""
	_fill_received(into, words, "", Callable(),
		"page.demo_open" if copy else "page.own_open", func() -> void: edit.emit(entry.pack, entry.scenario, copy))
	(into.get_child(0) as Label).max_lines_visible = 3


func _add_saved(into: HBoxContainer, entry: Dictionary) -> void:
	var words: String = look.say("saved.changed" if entry.saved.get("changed", false) else "saved.is", {time = look.clock(entry.saved.time)})
	if int(entry.saved.get("count", 1)) > 1:
		if _is_saved(entry):
			words = look.say("saved.several", {count = int(entry.saved.count), time = look.clock(entry.saved.time)})
		_fill_received(into, words, "", Callable(), "saved.all", func() -> void: saves.emit(entry.pack, entry.scenario))
		return
	_fill_received(into, words, "", Callable(), "saved.delete", func() -> void: _ask_forget(into, entry))


func _ask_forget(into: HBoxContainer, entry: Dictionary) -> void:
	_fill_received(into, look.say("saved.sure"), "received.yes", func() -> void: forget.emit(entry.pack, entry.scenario),
		"received.no", func() -> void: _add_saved(into, entry)).grab_focus()


func _add_received(into: HBoxContainer, entry: Dictionary) -> void:
	var kept: bool = entry.received.get("keep", false)
	var days := int(entry.received.get("days", 0))
	var words: String = look.say("received.kept") if kept else look.say("received.goes_soon") if days < 2 \
		else look.say("received.goes", {count = days})
	_fill_received(into, words, "received.unkeep" if kept else "received.keep", func() -> void: keep.emit(entry.pack, not kept),
		"received.delete", func() -> void: _ask_delete(into, entry))


# "Version 1.1 by Ann", and where its page is.
func _version_line(entry: Dictionary) -> Control:
	var by: String = look.plain(entry.get("by", ""), 60)
	var version: String = look.plain(entry.get("version", ""), 24)
	# In large text or another language, the button goes below, and a long name gives way.
	var line := HFlowContainer.new()
	line.add_theme_constant_override("h_separation", 12)
	line.add_theme_constant_override("v_separation", 4)
	var words: Label = look.label(look.say("version.by" if by != "" and version != "" else "version.only" if version != "" else "version.only_by", {version = version, name = by}), 14, look.FAINT, 480)
	words.custom_minimum_size.x = minf(ceilf(look.font(480).get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, look.px(14)).x) + 1.0, 440.0)
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL if int(entry.get("page", 0)) <= 0 else Control.SIZE_FILL
	line.add_child(words)
	if int(entry.get("page", 0)) > 0:
		var copy := Button.new()
		copy.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		copy.flat = true
		copy.text = look.say("version.copy")
		copy.add_theme_font_override("font", look.font(520))
		copy.add_theme_font_size_override("font_size", look.px(14))
		copy.add_theme_color_override("font_color", look.SOFT)
		copy.set_meta("id", "version.copy")
		copy.pressed.connect(func() -> void:
			DisplayServer.clipboard_set("https://www.nexusmods.com/defilade/mods/%d" % int(entry.page))
			copy.text = look.say("version.copied"))
		line.add_child(copy)
	return line


func _add_removing(into: HBoxContainer, entry: Dictionary) -> void:
	var before: String = look.plain(entry.added.get("before", ""), 24)
	_fill_received(into, look.say("added.here"), "added.back" if before != "" else "", func() -> void: go_back.emit(entry.pack),
		"added.remove", func() -> void: _ask_remove(into, entry), {version = before})


func _ask_remove(into: HBoxContainer, entry: Dictionary) -> void:
	var all := entries.filter(func(e: Dictionary) -> bool: return e.pack == entry.pack).size()
	_fill_received(into, look.say("added.sure" if all < 2 else "added.sure_all", {count = all}), "added.yes", func() -> void: remove.emit(entry.pack),
		"received.no", func() -> void: _add_removing(into, entry)).grab_focus()


# In the same place, so that nothing else moves. "No" lies where "Delete" was, so a double click does no harm.
func _ask_delete(into: HBoxContainer, entry: Dictionary) -> void:
	_fill_received(into, look.say("received.sure"), "received.yes", func() -> void: delete.emit(entry.pack),
		"received.no", func() -> void: _add_received(into, entry)).grab_focus()


# Gives the second button. Without a key there is no first one.
func _fill_received(into: HBoxContainer, words: String, one: String, does_one: Callable, two: String, does_two: Callable, values := {}) -> Button:
	_sheet_is = 0                  # a question may stand there now, so the sheet isn't kept
	for child in into.get_children():
		into.remove_child(child)
		child.queue_free()
	var text: Label = look.paragraph(words, 2, 14, look.SOFT)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	into.add_child(text)
	if one != "":
		var first: Button = look.button(look.say(one, values))
		first.pressed.connect(does_one)
		into.add_child(first)
	var second: Button = look.button(look.say(two))
	second.pressed.connect(does_two)
	into.add_child(second)
	return second


func _no_scenarios() -> Control:
	var made: VBoxContainer = look.empty(look.say("page.empty"), look.say("page.empty_help"), false, 190.0 if look.big < 1.3 else 90.0, "pages/empty")
	made.add_child(look.gap(12))
	var ways: HFlowContainer = look.flow(14)
	ways.alignment = FlowContainer.ALIGNMENT_CENTER
	made.add_child(ways)
	var more: Button = look.button(look.say("page.add"), true)
	more.pressed.connect(func() -> void: add.emit())
	ways.add_child(more)
	var own: Button = look.button(look.say("page.build"))
	own.pressed.connect(func() -> void: build.emit())
	ways.add_child(own)
	made.add_child(look.gap(18))
	var tip: Control = tips.line("empty", true)
	tip.custom_minimum_size.x = 460
	tip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	made.add_child(tip)
	var scroll: ScrollContainer = look.scroll()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(made)
	scroll.set_meta("first", more)
	return scroll


# Whether it takes somebody on the other side.
static func _needs_others(entry: Dictionary) -> bool:
	return entry.get("versus", false) == true and int(entry.get("seats", 1)) > 1


# Alone, somebody plays all roles of a side, so they pick for all of them. Each button goes on to the next answer.
func _add_brings(into: Control, entry: Dictionary) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	into.add_child(flow)
	var label: Label = look.label(look.say("page.brings"), 14, look.SOFT)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flow.add_child(label)
	if entry.has("alone_as"):
		flow.add_child(_as_whom(entry))
	for c in entry.get("brings", []):
		var at := func() -> int:
			var now: String = picks(entry.pack, entry.scenario).get(c.value, c.now)
			return maxi(0, c.of.find_custom(func(a: Dictionary) -> bool: return a.answer == now))
		var words := func() -> String:
			var answer: String = c.of[at.call()].name
			return (answer if c.name == "" else "%s: %s" % [c.name, answer]).to_upper() + "  ›"
		var made: Button = look.chip(words.call())
		made.set_meta("id", "brings_" + c.value)
		made.pressed.connect(func() -> void:
			var next: Dictionary = c.of[(at.call() + 1) % c.of.size()]
			_brings.get_or_add([entry.pack, entry.scenario], {})[c.value] = next.answer
			made.text = words.call())
		flow.add_child(made)


# As one of those who fight, or as somebody who leads from above.
func _as_whom(entry: Dictionary) -> Button:
	var all: Array = entry.alone_as
	var at := func() -> int: return maxi(0, all.find_custom(func(one: Dictionary) -> bool: return one.seat == seat_for(entry.pack, entry.scenario)))
	var words := func() -> String: return look.say("page.alone_as", {name = all[at.call()].name}).to_upper() + "  ›"
	var made: Button = look.chip(words.call())
	made.set_meta("id", "alone_as")
	made.pressed.connect(func() -> void:
		_as[[entry.pack, entry.scenario]] = all[(at.call() + 1) % all.size()].seat
		made.text = words.call())
	return made


## The role that was picked for a battle alone, or "": then it is the first one.
func seat_for(pack: String, scenario: String) -> String:
	return _as.get([pack, scenario], "")


## What was picked for a battle alone: value -> answer.
func picks(pack: String, scenario: String) -> Dictionary:
	return _brings.get([pack, scenario], {})


# On with the saved battle if there is one, unless it is to be from the start. Enter and a double click do what the main button does.
func _play(from_start := false, alone := false, from_save := false) -> void:
	if _chosen < 0:
		return
	var entry: Dictionary = entries[_chosen]
	if blocked == "" and (entry.get("problems", []) as Array).is_empty():
		entry.erase("stopped")
		if from_save or _goes_on_first(entry) and not from_start:
			go_on.emit(entry.pack, entry.scenario)
		elif _needs_others(entry) and not alone:
			together.emit()
		else:
			play.emit(entry.pack, entry.scenario)


func close() -> void:
	closed.emit()


func _input(event: InputEvent) -> void:
	if visible and event.is_pressed() and not event.is_echo():
		_touched = true
	# A sheet that lies over the page has the keys.
	if not visible or not event is InputEventKey or not event.pressed or ["_manager", "_add", "_options", "_no_radio"].any(func(sheet): return get_parent().get(sheet) != null):
		return
	var used := true
	if _search.has_focus():
		match event.keycode:
			KEY_ESCAPE:
				if _search.text != "":
					_search.text = ""
					fill()
				_leave_search()
			KEY_DOWN, KEY_UP, KEY_ENTER, KEY_KP_ENTER:
				_leave_search()
			_:
				return
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_F and event.is_command_or_control_pressed() and _search.visible:
		_search.grab_focus()
		_search.select_all()
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE:
			close()
		KEY_UP, KEY_W:
			_step(-1)
		KEY_DOWN, KEY_S:
			_step(1)
		KEY_LEFT, KEY_RIGHT:
			used = _fold(event.keycode == KEY_RIGHT)
		KEY_PAGEUP, KEY_PAGEDOWN:
			if is_instance_valid(_story):
				_story.scroll_vertical += int(_story.size.y * (0.8 if event.keycode == KEY_PAGEDOWN else -0.8))
		KEY_ENTER, KEY_KP_ENTER:
			# On a row, Enter plays. Elsewhere it presses the button that has the focus.
			used = _at >= 0 and _rows[_at].has_focus()
			if used and not event.echo:
				_play()
		_:
			used = false
	if used and is_inside_tree():
		get_viewport().set_input_as_handled()


func take_focus() -> void:
	if _at >= 0 and _at < _rows.size():
		_rows[_at].grab_focus()
	elif not _heads.is_empty():
		_heads.get(_folder_of(entries[_chosen]) if _chosen >= 0 else "", _heads.values()[0]).grab_focus()


# To the list, or to the button that shows everything if nothing was found.
func _leave_search() -> void:
	if _heads.is_empty():
		_list.get_child(-1).grab_focus()
	else:
		take_focus()


# Left on a row leads to its folder, left and right there close and open it. False if the key means nothing here.
func _fold(open: bool) -> bool:
	var has_it := get_viewport().gui_get_focus_owner()
	var key = _heads.find_key(has_it)
	if key != null:
		if has_it.get_meta("open") == open:
			return false
		_turn_folder(key, open)
		return true
	if open or _at < 0 or has_it != _rows[_at] or _at == 0 and _has_top:
		return false
	_heads[_folder_of(entries[_shown[_at]])].grab_focus()
	return true


# Rows and folders, one after the other as they stand in the list.
func _step(by: int) -> void:
	var stops: Array = _rows + _heads.values()
	if stops.is_empty():
		return
	stops.sort_custom(func(a: Button, b: Button) -> bool: return a.get_index() < b.get_index())
	var from := stops.find(get_viewport().gui_get_focus_owner())
	if from < 0:
		from = stops.find(_rows[_at] if _at >= 0 else _heads.get(_folder_of(entries[_chosen])))
	stops[wrapi(from + by, 0, stops.size())].grab_focus()
