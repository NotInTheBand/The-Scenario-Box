extends RefCounted
## The tab "Music" of the sheet "Sounds and faces".

var media: Control                 # media.gd, the sheet
var mission: RefCounted:
	get: return media.mission
var parts: RefCounted:
	get: return media.parts
var look: RefCounted:
	get: return media.look
var window: CanvasLayer:
	get: return media.window
var files: RefCounted:
	get: return media.files


func say(key: String, values := {}) -> String:
	return media.say(key, values)


func fill(all: VBoxContainer) -> void:
	var music: Array = mission.ids("music")
	if music.is_empty():
		all.add_child(look.paragraph(say("music.none_yet"), 4, 15, look.SOFT))
	for id in music.slice(0, 50):
		_entry(all, id)


func _entry(all: VBoxContainer, id: String) -> void:
	var e: Dictionary = mission.entry(id)
	var row: HBoxContainer = media.panel(all, id in window.desk.chosen)
	row.get_parent().gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			window._let_go()
			window.desk.choose.call_deferred([id]))
	row.add_child(media.play_button(e.get("file"), e.get("loudness", 100)))
	var words: VBoxContainer = look.column(1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(look.paragraph(mission.title(id), 1, 16, look.INK, 600))
	words.add_child(look.paragraph("%s · %s" % [media.called(e.get("file")), _when(id, e)], 2, 13, look.SOFT))
	for f in window.found.filter(func(f: Dictionary) -> bool: return str(f.get("id", "")) == id).slice(0, 3):
		words.add_child(look.paragraph(f.text, 2, 13, look.THEIRS if f.level == "error" else look.WARN))


func _when(id: String, e: Dictionary) -> String:
	var out: Array = media.moments_of(e).map(media.moment_name)
	if mission.used_by(id).any(func(one: Dictionary) -> bool: return mission.part_of(one.id) in ["events", "own_steps"]):
		out.append(say("goal.by_trigger"))
	return ", ".join(out) if not out.is_empty() else say("music.never")
