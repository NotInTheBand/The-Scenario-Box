extends Node
## The switch for Gods Eye View in the lobby of a normal skirmish, without the game: mouse and keys, and a picture of everything it says.
##   godot --path dev/screens skirmish.tscn [-- --shots=<folder> --lobby=<picture of the game's lobby> --text=150 --contrast --calm]

var card: CanvasLayer
var look: RefCounted
var below: Button                    # a button of the game
var said := []
var shots := ""
var failed := 0


func _ready() -> void:
	look = _script("screens/look.gd").new()
	look.words = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../../scenario_box/text/en.json")))
	var lobby := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.get_slice("=", 1)
		if a.begins_with("--lobby="): lobby = a.get_slice("=", 1)
	var settings = _script("settings.gd").new()
	settings.file = "user://skirmish_card.json"
	settings.put("text_size", 150 if "--text=150" in OS.get_cmdline_user_args() else 100)
	settings.put("contrast", "--contrast" in OS.get_cmdline_user_args())
	settings.put("calm", "--calm" in OS.get_cmdline_user_args())
	look.follow(settings)
	var back := TextureRect.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if lobby != "": back.texture = ImageTexture.create_from_image(Image.load_from_file(lobby))
	add_child(back)
	below = Button.new()
	below.text = "START"
	below.position = Vector2(80, 780)
	add_child(below)
	card = _script("screens/gods_eye/skirmish_card.gd").new()
	add_child(card)
	card.setup(look)
	card.key = func() -> String: return "F7"
	card.said.connect(func(on: bool) -> void:
		said.append(on)
		_show("asking" if on else "off", on, 1, 3))
	await _all()
	print("All tries passed." if failed == 0 else "%d failed." % failed)
	get_tree().quit(mini(failed, 1))


func _show(state: String, wanted: bool, yes := 0, all := 0) -> void:
	card.show_state({"place": "lobby", "wanted": wanted, "state": state, "yes": yes, "all": all})


func _all() -> void:
	below.grab_focus()
	_show("off", false)
	await _shot("1-small")
	_check("the small button takes no focus from the game", below.has_focus())
	await _click(card._tag.get_global_rect().get_center())
	_check("a click opens the card", card.is_open() and card._first.has_focus())
	await _shot("2-off")
	await _key(KEY_ENTER)
	_check("Enter switches it on", said == [true] and card._first.has_focus())
	await _shot("3-asking")
	for state in ["yes", "no", "alone"]:
		_show(state, true, 3, 3)
		_check("the focus stays when news comes: " + state, card._first.has_focus())
		await _shot("4-" + state)
	await _key(KEY_ENTER)
	_check("Enter takes the wish back", said == [true, false])
	for state in ["nobody_asks", "elsewhere", "unfit"]:
		_show(state, false)
		await _shot("5-" + state)
		_check("nothing to switch, and the focus is on Close: " + state, card._first.has_focus() and card._first.text == look.say("eye.lobby.close").to_upper())
	await _key(KEY_ESCAPE)
	_check("Esc closes only the card", not card.is_open() and below.has_focus())
	card.toggle()
	await _wait(0.1)
	card.show_state({"place": "battle"})
	_check("it goes when the match begins, and leaves nothing", card.get_child_count() == 0 or await _until_empty())


func _until_empty() -> bool:
	await _wait(0.1)
	return card.get_child_count() == 0


func _script(file: String) -> GDScript:
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../../scenario_box").path_join(file))
	made.reload()
	return made


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.05)


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = get_viewport().get_screen_transform() * at
		e.global_position = e.position
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.05)


func _shot(what: String) -> void:
	await _wait(0.1)
	var size := get_viewport().get_visible_rect().size
	for n in card.find_children("*", "Control", true, false):
		if n.is_visible_in_tree() and not Rect2(Vector2.ZERO, size).grow(1).encloses(n.get_global_rect()):
			_check("%s: %s is inside of the window" % [what, n], false)
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join(what + ".png"))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(what: String, good: bool) -> void:
	if not good: failed += 1
	print("%s  %s" % ["ok    " if good else "FAILED", what])
