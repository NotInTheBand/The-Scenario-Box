extends VBoxContainer
## Players who ask the host to look (docs/gods-eye.md, "Somebody calls the host"), at the top of the middle. Each stays until
## the host has gone there or put it away, or for a minute. It takes no focus and no key.

signal said(message: Dictionary)

const MOST := 3
const MUTED := 10.0                  # seconds for which "no more calls" can be taken back

var kit: RefCounted
var look: RefCounted

var _shown := []                     # what is on the screen
var _can_mute := true                # the host's alone
var _quiet := {}                     # who -> {"name", "left"}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	set_process(false)


## `others`: as in the picture.
func show_calls(others: Dictionary) -> void:
	_can_mute = others.get("can_mute", true)
	var now: Array = others.get("calls", []).duplicate()
	now.sort_custom(func(a, b): return a.ago < b.ago)
	# The newest ones, but a new one below the others, so that no button moves away from under the mouse.
	now = now.slice(0, MOST)
	now.reverse()
	var rows := now.map(func(c): return [c.who, _name(c), c.has("at"), false])
	for who in _quiet:
		rows.append([who, _quiet[who].name, false, true])
	if rows == _shown:
		return
	_shown = rows
	for c in get_children():
		remove_child(c)
		c.queue_free()
	for r in rows:
		add_child(_row(r[0], r[1], r[2], r[3]))


static func _name(one: Dictionary) -> String:
	return str(one.name).left(24) if str(one.get("role", "")) == "" else "%s (%s)" % [str(one.name).left(24), str(one.role).left(24)]


func _row(who: int, who_name: String, somewhere: bool, muted: bool) -> Control:
	var pane: PanelContainer = look.pane(8, look.SOFT if muted else look.ACCENT, Color(look.GLASS, 0.94))
	pane.mouse_filter = Control.MOUSE_FILTER_STOP
	pane.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var all: VBoxContainer = look.column(6)
	pane.add_child(all)
	all.add_child(look.label(look.say("eye.called.muted" if muted else "eye.called", {"who": look.plain(who_name, 52)}), 15, look.INK))
	var line: HFlowContainer = look.flow(8)
	line.custom_minimum_size.x = look.px(290)
	all.add_child(line)
	if muted:
		_button(line, "undo", func() -> void:
			_quiet.erase(who)
			said.emit({"m": "call_mute", "who": who, "on": false}))
		return pane
	if somewhere:
		_button(line, "go", func() -> void: said.emit({"m": "call_go", "who": who}))
	_button(line, "seen", func() -> void: said.emit({"m": "call_go", "who": who, "stay": true}))
	if not _can_mute:
		return pane
	_button(line, "mute", func() -> void:
		_quiet[who] = {"name": who_name, "left": MUTED}
		set_process(true)
		said.emit({"m": "call_mute", "who": who, "on": true}))
	return pane


func _button(into: Control, what: String, does: Callable) -> void:
	var made: Button = kit.button(look.say("eye.called." + what))
	made.set_meta("id", "call_" + what)
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(does)
	into.add_child(made)


func _process(seconds: float) -> void:
	for who in _quiet.keys():
		_quiet[who].left -= seconds
		if _quiet[who].left <= 0.0:
			_quiet.erase(who)            # with the next picture it is gone
	set_process(not _quiet.is_empty())
