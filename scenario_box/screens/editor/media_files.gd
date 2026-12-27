extends RefCounted
## The tab "Files" of the sheet "Sounds and faces": everything in the pack's `media` folder, with who uses it.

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
	var used: Dictionary = media.used_files()
	var some: Array = files.media()
	var sounds: Label = look.heading(say("media.sounds"))
	sounds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	all.add_child(sounds)
	_rows(all, some.filter(func(f: Dictionary) -> bool: return f.sound), used)
	all.add_child(look.gap(12))
	all.add_child(look.heading(say("media.faces")))
	all.add_child(look.paragraph(say("media.about_faces"), 5, 14, look.SOFT))
	_rows(all, some.filter(func(f: Dictionary) -> bool: return not f.sound), used)


func _rows(all: VBoxContainer, some: Array, used: Dictionary) -> void:
	if some.is_empty():
		all.add_child(look.paragraph(say("media.none"), 2, 14, look.FAINT))
	for f in some.slice(0, 200):
		var row: HBoxContainer = media.panel(all, false)
		if f.sound:
			row.add_child(media.play_button(f.file))
		else:
			row.add_child(media.face(f.file))
		var words: VBoxContainer = look.column(1)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(words)
		words.add_child(look.paragraph(f.file.get_file(), 1, 15, look.INK, 560))
		var about: String = look.clock(ceilf(f.seconds)) if f.sound else "%d × %d" % [f.size.x, f.size.y]
		var by: Array = used.get(f.file, [])
		words.add_child(look.paragraph(about + " · " + (say("value.used", {"by": ", ".join(by.slice(0, 4)) + (" …" if by.size() > 4 else "")}) if not by.is_empty() else say("value.unused")), 2, 13, look.SOFT if not by.is_empty() else look.FAINT))
		var why: String = files.why_not_media(f.file)
		if why == "" and f.bytes > files.most_to_send(f.kind):
			why = say("media.too_large_to_send", {"mb": int(files.most_to_send(f.kind) / 1048576)})
		if why != "":
			words.add_child(look.paragraph(why, 3, 13, look.WARN))
		if by.is_empty() and files.is_mine():
			row.add_child(parts.button("", ask_remove.bind(f.file), "trash", say("menu.remove")))
	if some.size() > 200:
		all.add_child(look.label(say("list.more", {"count": some.size() - 200}), 14, look.FAINT))


func ask_remove(file: String) -> void:
	window.ask_people(say("media.remove", {"what": file.get_file()}), say("media.remove_text"), [[say("menu.remove"), func() -> void:
		window.sound.let_go()
		if files.remove_media(file):
			media.fill()
		else:
			window.desk.tell(say("saved.failed"))], [say("pick.cancel"), Callable()]], true)
