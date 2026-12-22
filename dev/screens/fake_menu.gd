extends CanvasLayer
## Stands in for the game's main menu: only what our button needs to find, drawn by us.

var _buttons: Array[Button] = []
var _focus := 0
var _lobby_btn: Button
var look: RefCounted


func _ready() -> void:
	layer = 50
	var page: VBoxContainer = look.column(2)
	page.position = Vector2(72, 284)
	add_child(page)
	for text in ["SINGLE PLAYER", "CAMPAIGN", "MULTIPLAYER", "REPLAYS", "WIKI", "OPTIONS", "CREDITS", "QUIT"]:
		var made := Button.new()
		made.text = text
		made.alignment = HORIZONTAL_ALIGNMENT_LEFT
		made.custom_minimum_size.x = 400
		made.add_theme_font_override("font", look.font(550, 1))
		made.add_theme_font_size_override("font_size", 21)
		made.add_theme_color_override("font_color", Color(0.74, 0.77, 0.8))
		if text == "CAMPAIGN":
			made.add_theme_color_override("font_color", Color(0.4, 0.43, 0.46))
		for state in ["normal", "hover", "pressed", "focus"]:
			var fill: StyleBoxFlat = look.box(Color(1, 1, 1, 0.07 if state == "focus" else 0.0), 14, 9)
			fill.border_width_left = 2 if state == "focus" else 0
			fill.border_color = look.GOLD
			made.add_theme_stylebox_override(state, fill)
		made.focus_entered.connect(func() -> void: _focus = _buttons.find(made))
		page.add_child(made)
		_buttons.append(made)
	_lobby_btn = _buttons[2]


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode in [KEY_UP, KEY_DOWN]:
		_focus = wrapi(_focus + (1 if event.keycode == KEY_DOWN else -1), 0, _buttons.size())
		_buttons[_focus].grab_focus()
		get_viewport().set_input_as_handled()
