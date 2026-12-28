extends RefCounted
## What a mission wishes of the player's radio (the mod Defilade - Radio), at the end of the tab "Music": whether its music may play
## there, whether the radio is hidden, and a station of its own. Everything goes into the part `radio` of the scenario.

const USUAL := 54.5                  # as USUAL in steer.gd

var media: Control                   # the sheet


func say(key: String, values := {}) -> String:
	return media.say(key, values)


func fill(all: VBoxContainer) -> void:
	var look: RefCounted = media.look
	var parts: RefCounted = media.parts
	var now := entry()
	var pieces: Array = media.mission.ids_of("music")
	all.add_child(look.gap(12))
	all.add_child(look.heading(say("radio.title")))
	var row: HBoxContainer = media.panel(all, false)
	var box: VBoxContainer = look.column(4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	if not pieces.is_empty():
		box.add_child(parts.check(say("radio.take_over"), not is_same(now.get("take_over"), false), func(on: bool) -> void: change({"take_over": null if on else false})))
		if is_same(now.get("take_over"), false):
			box.add_child(look.paragraph(say("radio.not_heard"), 3, 13, look.WARN))
	box.add_child(parts.check(say("radio.hide"), is_same(now.get("hide_widget"), true), func(on: bool) -> void: change({"hide_widget": true if on else null})))
	if not pieces.is_empty():
		_station(box, now, pieces)
	box.add_child(look.gap(4))
	box.add_child(look.paragraph(say("radio.about"), 6, 13, look.SOFT))


func _station(box: VBoxContainer, now: Dictionary, pieces: Array) -> void:
	var parts: RefCounted = media.parts
	var choices := [[null, say("radio.no_station")]]
	for id: String in pieces:
		choices.append([media.mission.name_of(id), media.mission.title(id)])
	var chosen: Variant = now.get("station")
	if chosen != null and not choices.any(func(c: Array) -> bool: return is_same(c[0], chosen)):
		choices.append([chosen, media.look.plain(chosen, 40)])          # it is gone. The check says so
	var pick: OptionButton = parts.chooser(choices, chosen, func(to: Variant) -> void:
		change({"station": to} if to != null else {"station": null, "name": null, "dial": null}))
	box.add_child(parts.pair(say("radio.station"), pick))
	if chosen == null:
		return
	var limits: Dictionary = media.mission.words.radio.fields
	box.add_child(parts.pair(say("radio.name"), parts.field(media.mission.read(now.get("name", "")), func(text: String) -> void:
		change({"name": text.strip_edges() if text.strip_edges() != "" else null}), say("radio.name_hint"), int(limits.name.most))))
	var dial: Variant = now.get("dial")
	box.add_child(parts.pair(say("radio.dial"), parts.number(clampf(float(dial), limits.dial.least, limits.dial.most) if dial is float or dial is int else USUAL, limits.dial.least, limits.dial.most, 0.5, func(to: float) -> void:
		change({"dial": to if to != USUAL else null}))))


func entry() -> Dictionary:
	var e: Variant = media.mission.edits.scenario.get("radio")
	return e if e is Dictionary else {}


## Changes some of its fields. `null` takes one out, and without any the whole part goes.
func change(what: Dictionary) -> void:
	var e := entry().duplicate(true)
	for key in what:
		if what[key] == null:
			e.erase(key)
		else:
			e[key] = what[key]
	media.mission.edits.set_part(["radio"], e if not e.is_empty() else null)
	media.sheet.fill.call_deferred()
