extends CanvasLayer
## What our mod manager adds, where to get it, and whether to be told about it. Keeps the keys and the mouse until it is closed.

signal closed

const POINTS := ["mods", "saves", "lists", "lobbies", "updates", "check"]

var look: RefCounted
var tips: RefCounted
var address := ""
var version := ""            # of the manager that is there, or ""

var _close: Button
var _copy: Button


func _ready() -> void:
	layer = 53
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim: ColorRect = look.shade(look.SHEET)
	add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var pane: PanelContainer = look.pane(36, look.ACCENT, Color(look.GLASS, 0.97))
	pane.custom_minimum_size.x = 780
	middle.add_child(pane)
	var all: VBoxContainer = look.column(10)
	pane.add_child(all)
	all.add_child(look.label(look.say("manager.title"), 28, look.INK, 700))
	all.add_child(look.paragraph(look.say("manager.have", {"version": version}) if version != "" else look.say("manager.about"), 3, 16, look.SOFT))
	all.add_child(look.gap(4))
	for point in POINTS:
		var one: HBoxContainer = look.row(12)
		one.add_child(look.mark("done", look.ACCENT, 20))
		one.add_child(look.paragraph(look.say("manager." + point), 2, 16, look.INK))
		all.add_child(one)
	all.add_child(look.gap(6))
	if version == "":
		all.add_child(look.paragraph(look.say("manager.where", {"address": address}), 2, 15, look.SOFT))
	all.add_child(look.gap(6))
	var foot: HBoxContainer = look.row(14)
	all.add_child(foot)
	if version == "":
		_copy = look.button(look.say("manager.copy"), true)
		_copy.pressed.connect(func() -> void:
			DisplayServer.clipboard_set("https://www." + address)
			_copy.text = look.say("tip.copied").to_upper())
		foot.add_child(_copy)
	_close = look.button(look.say("war.close"), version != "")
	_close.pressed.connect(func() -> void: closed.emit())
	foot.add_child(_close)
	var room := Control.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(room)
	var want := CheckBox.new()
	want.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	want.text = look.say("manager.tips")
	want.button_pressed = tips.on
	want.add_theme_font_override("font", look.font())
	want.add_theme_font_size_override("font_size", look.px(15))
	want.add_theme_color_override("font_color", look.SOFT)
	want.toggled.connect(tips.want)
	foot.add_child(want)
	for i in foot.get_child_count():      # the main button at the far right, as on every page
		foot.move_child(foot.get_child(i), 0)
	(_copy if _copy != null else _close).grab_focus.call_deferred()


# Before the page behind it, which listens for the same keys. The buttons still get theirs.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
