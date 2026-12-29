extends CanvasLayer
## The achievements of one scenario, in the place of the Scenarios page until it is closed. It only shows.
## `entry` is that of the page. Its `achievements`: [{title, about, earned, secret}], those that were earned first.

signal closed

var look: RefCounted
var entry := {}

var _scroll: ScrollContainer


func _ready() -> void:
	layer = 52
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(look.shade())
	var all: VBoxContainer = look.page_column()
	add_child(all)
	all.add_child(look.head(entry.title, look.say("achievement.title")))
	all.add_child(look.gap(18))
	var list: Array = entry.get("achievements", [])
	var earned: int = list.filter(func(a: Dictionary) -> bool: return a.earned).size()
	all.add_child(look.paragraph(look.say("achievement.count", {earned = earned, all = list.size()}), 2, 16, look.INK))
	all.add_child(look.gap(18))
	_scroll = look.scroll()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(_scroll)
	var grid := GridContainer.new()
	grid.columns = 2 if look.big < 1.3 else 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_scroll.add_child(grid)
	for a: Dictionary in list:
		grid.add_child(look.achievement(a))
	all.add_child(look.gap(28))
	var foot: HBoxContainer = look.row(24)
	all.add_child(foot)
	var back: Button = look.button(look.say("page.back"))
	back.pressed.connect(func() -> void: closed.emit())
	foot.add_child(back)
	foot.add_child(look.keys(look.say("achievement.keys")))
	back.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_ESCAPE:
			closed.emit()
		KEY_UP, KEY_W:
			_scroll.scroll_vertical -= 80
		KEY_DOWN, KEY_S:
			_scroll.scroll_vertical += 80
		KEY_PAGEUP:
			_scroll.scroll_vertical -= int(_scroll.size.y)
		KEY_PAGEDOWN:
			_scroll.scroll_vertical += int(_scroll.size.y)
		_:
			return
	if is_inside_tree():
		get_viewport().set_input_as_handled()
