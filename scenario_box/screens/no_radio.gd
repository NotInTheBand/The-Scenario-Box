extends CanvasLayer
## What is wrong with a mod that the Box requires, and what to do about it: Defilade - Radio, which plays all our sound, or Dismount
## (`of`) is missing, off, too old or didn't start. It keeps nobody from playing. Keeps the keys and the mouse until it is closed.

signal closed
signal report

## How many steps each has, with the mod manager and by hand: "radio.<trouble>.manager.1" and so on in text/en.json.
const STEPS := {
	"radio": {"missing": [3, 3], "off": [2, 2], "old": [3, 3], "broken": [2, 3]},
	"dismount": {"missing": [3, 3], "off": [2, 1], "broken": [2, 3]},
}

var look: RefCounted
var of := "radio"            # or "dismount"
var trouble := "missing"     # see `trouble` in game/radio.gd and game/dismount.gd
var version := ""            # of the one that is there, "" if nobody knows
var address := ""            # its page, "" while it has none
var folder := ""             # where mods lie

var _close: Button
var _rows: ScrollContainer


func _ready() -> void:
	layer = 53
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(look.shade(look.SHEET))
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var pane: PanelContainer = look.pane(32, look.WARN, Color(look.GLASS, 0.97))
	middle.add_child(pane)
	var all: VBoxContainer = look.column(12)
	all.custom_minimum_size.x = 1000
	pane.add_child(all)
	all.add_child(look.label(look.say("%s.%s.title" % [of, trouble]), 28, look.INK, 700))
	all.add_child(look.paragraph(look.say("%s.%s.about" % [of, trouble], {"version": version if version != "" else "?"}), 4, 16, look.SOFT))
	all.add_child(look.rule())
	# Larger text needs more room than a small window has. Then the steps can be scrolled, and the buttons stay.
	_rows = look.scroll()
	_rows.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	all.add_child(_rows)
	var both: HBoxContainer = look.row(36)
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_child(both)
	for i in 2:
		both.add_child(_way(["manager", "hand"][i], STEPS[of][trouble][i]))
	all.add_child(look.gap(4))
	all.add_child(look.paragraph(look.say(of + ".stays"), 2, 15, look.SOFT))
	all.add_child(look.gap(2))
	var foot: HBoxContainer = look.row(14)
	foot.alignment = BoxContainer.ALIGNMENT_END
	all.add_child(foot)
	if trouble == "broken":
		_add(foot, "care.copy", func() -> void: report.emit())
	if trouble != "off":
		_add(foot, "radio.folder", func() -> void: DisplayServer.clipboard_set(folder))
		if address != "":
			_add(foot, "radio.address", func() -> void: DisplayServer.clipboard_set("https://www." + address))
	_close = look.button(look.say("war.close"), true)
	_close.pressed.connect(func() -> void: closed.emit())
	foot.add_child(_close)
	get_viewport().size_changed.connect(_fit)
	_fit.call_deferred()
	_close.grab_focus.call_deferred()


# Copies something and says so on itself.
func _add(foot: HBoxContainer, key: String, does: Callable) -> void:
	var made: Button = look.button(look.say(key))
	made.pressed.connect(func() -> void:
		does.call()
		made.text = look.say("tip.copied").to_upper())
	foot.add_child(made)


func _way(way: String, steps: int) -> VBoxContainer:
	var out: VBoxContainer = look.column(10)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.add_child(look.heading(look.say("radio.way." + way), look.ACCENT))
	for i in range(1, steps + 1):
		var one: HBoxContainer = look.row(12)
		var number: Label = look.label("%d." % i, 16, look.ACCENT, 700)
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		one.add_child(number)
		one.add_child(look.paragraph(look.say("%s.%s.%s.%d" % [of, trouble, way, i]), 6, 16, look.INK))
		out.add_child(one)
	return out


func _fit() -> void:
	if not is_inside_tree():
		return
	_rows.custom_minimum_size.y = 0.0
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var pane: Control = _rows.get_parent().get_parent()
	var needs: float = _rows.get_child(0).get_combined_minimum_size().y
	var room := get_viewport().get_visible_rect().size.y - 40.0 - (pane.get_combined_minimum_size().y - _rows.get_combined_minimum_size().y)
	_rows.custom_minimum_size.y = clampf(needs, 0.0, maxf(room, 80.0))
	_rows.focus_mode = Control.FOCUS_ALL if needs > room else Control.FOCUS_NONE


# Before the page behind it, which listens for the same keys. The buttons still get theirs.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		closed.emit()
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		get_viewport().set_input_as_handled()
		_rows.scroll_vertical += int(_rows.size.y * 0.7) * (1 if event.keycode == KEY_PAGEDOWN else -1)
