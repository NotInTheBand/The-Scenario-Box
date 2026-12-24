extends Node
## Puts SCENARIOS into the game's main menu, and swaps the menu for our page and back.
##
## This touches the game's menu and nothing else. The menu is made anew every time it opens,
## so this looks for it twice a second. If an update of the game has changed the menu, no
## button appears and `works` stays false: then the key opens the page (see main.gd).

signal opened

const LOOK_EVERY := 0.5

var get_game: Callable
var text := "Scenarios":
	set(to):
		text = to
		if is_instance_valid(_button):
			_button.text = to.to_upper()
var works := false

var _button: Button
var _hidden: CanvasLayer
var _wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(seconds: float) -> void:
	_wait -= seconds
	if _wait > 0.0:
		return
	_wait = LOOK_EVERY
	var menu := _menu()
	if menu != null and not is_instance_valid(_button):
		_add(menu)


func _menu() -> CanvasLayer:
	var game = get_game.call()
	if game == null or not is_instance_valid(game):
		return null
	var menu = game.get("tester_menu")
	return menu if is_instance_valid(menu) and menu is CanvasLayer and menu.is_inside_tree() and not menu.is_queued_for_deletion() else null


func _add(menu: CanvasLayer) -> void:
	var above = menu.get("_lobby_btn")
	var order = menu.get("_buttons")
	if not above is Button or not is_instance_valid(above) or not order is Array or above.get_parent() == null:
		return
	# A copy of the button above brings its look along, but none of what it does.
	_button = above.duplicate(0)
	_button.name = "ScenarioBoxButton"
	_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_button.text = text.to_upper()
	_button.visible = true
	_button.disabled = false
	for child in _button.get_children():
		child.queue_free()
	_button.pressed.connect(open)
	_button.focus_entered.connect(func() -> void:
		var now = menu.get("_buttons")
		if now is Array:
			menu.set("_focus", now.find(_button)))
	_button.mouse_entered.connect(_button.grab_focus)
	above.add_sibling(_button)
	# The arrow keys follow this list. It only holds the main page's buttons while that page shows.
	var at: int = order.find(above)
	if at >= 0:
		order.insert(at + 1, _button)
	if menu.has_method("_place_hint"):
		menu.call_deferred("_place_hint")
	works = true


## The font of the game's own buttons.
func font() -> Font:
	return _button.get_theme_font("font") if is_instance_valid(_button) else null


func open() -> void:
	var menu := _menu()
	if menu == null or not menu.visible:
		return
	_hidden = menu
	menu.hide()
	opened.emit()


## Call this when our page closes. If a battle has begun meanwhile, there is no menu to bring back.
func give_back() -> void:
	if is_instance_valid(_hidden) and not _hidden.is_queued_for_deletion():
		_hidden.show()
		if is_instance_valid(_button):
			_button.grab_focus.call_deferred()
	_hidden = null


## The mod is being taken out: the menu comes back, without our button. The next copy of the mod adds its own.
func let_go() -> void:
	set_process(false)
	give_back()
	if is_instance_valid(_button):
		var menu := _menu()
		if menu != null and menu.get("_buttons") is Array:
			menu.get("_buttons").erase(_button)
		if _button.get_parent() != null:
			_button.get_parent().remove_child(_button)
		_button.queue_free()
	_button = null
	works = false


## The game made a new menu after a map that our editor had opened. The editor is still there, so hide it again.
func hide_new() -> void:
	var menu := _menu()
	if menu != null:
		_hidden = menu
		menu.hide()


## True if the game brought its menu back by itself, or opened a new one: then our page has to go.
func menu_is_back() -> bool:
	var menu := _menu()
	return menu != null and menu.visible
