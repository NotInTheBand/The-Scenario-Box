extends RefCounted
## The tab "Sounds around" of the sheet "Sounds and faces": rain, sirens, thunder.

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
	all.add_child(look.paragraph(say("media.none"), 2, 14, look.FAINT))
