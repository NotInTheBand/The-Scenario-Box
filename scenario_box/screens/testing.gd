extends CanvasLayer
## The small bar over a battle that was started from the editor: again, or back to where the maker was.

signal again
signal back
signal grown

var look: RefCounted
var steer: RefCounted                # steer.gd: whether the maker hears the music of the mission

var _pane: PanelContainer
var _clock: Label
var _silent: Label
var _buttons: Array[Button] = []


func _ready() -> void:
	layer = 13
	process_mode = Node.PROCESS_MODE_ALWAYS
	var pane: PanelContainer = look.pane(10, look.ACCENT)
	pane.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pane.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# Below the line that tells what is being loaded.
	pane.offset_top = 164
	pane.resized.connect(grown.emit)
	_pane = pane
	add_child(pane)
	var both: VBoxContainer = look.column(4)
	pane.add_child(both)
	var row: HBoxContainer = look.row(12)
	both.add_child(row)
	row.add_child(_text(look.say("testing.title"), look.ACCENT))
	_clock = _text(look.clock(0.0), look.SOFT)
	_clock.custom_minimum_size.x = 52
	row.add_child(_clock)
	for one in [["testing.again", again], ["testing.back", back]]:
		var made: Button = look.button(look.say(one[0]))
		# The keys belong to the battle.
		made.focus_mode = Control.FOCUS_NONE
		made.pressed.connect(func() -> void:
			for b in _buttons:
				b.disabled = true
			one[1].emit())
		_buttons.append(made)
		row.add_child(made)
	_silent = look.paragraph(look.say("testing.silent"), 2, 13, look.WARN)
	both.add_child(_silent)
	steer.changed.connect(_tell_silent)
	_tell_silent()


## Down to where it reaches, with a gap.
func bottom() -> float:
	return _pane.offset_top + _pane.size.y + 10.0 if _pane != null else 0.0


# Their radio may be set to keep their own music in every mission. Whoever forgot that looks for a mistake in the mission.
func _tell_silent() -> void:
	_silent.visible = steer.answer() == "no" and steer.wishes().music


func tick(battle_time: float) -> void:
	_clock.text = look.clock(battle_time)


func _text(text: String, colour: Color) -> Label:
	var made: Label = look.label(text, 15, colour, 560)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made
