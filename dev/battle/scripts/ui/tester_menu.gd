class_name TesterMenu extends CanvasLayer
signal play_pressed(map: int)
enum Map { TOWN, NEWMAP = 11 }
var map_idx: int = Map.NEWMAP
var gen_code := ""
var _buttons := []
var _lobby_btn: Button
var _focus := 0
func _init() -> void:
	var box := VBoxContainer.new()
	add_child(box)
	for text in ["PLAY", "LOBBY", "QUIT"]:
		var b := Button.new()
		b.text = text
		box.add_child(b)
		_buttons.append(b)
	_lobby_btn = _buttons[1]
