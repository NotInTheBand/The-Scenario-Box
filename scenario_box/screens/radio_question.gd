extends PanelContainer
## The question whether the mission's music may play in place of the player's radio, on the page of the briefing. Until the page is
## closed they can choose anew. What they said last time counts and stands there in words. Only what they press now is ticked. Nobody has to answer: no answer is a no.

const MOST := 48                    # letters of the mission's name

var look: RefCounted
var steer: RefCounted                # steer.gd
var mission := ""                    # its name, ready to read

var _yes: Button
var _no: Button
var _under: Label


func _ready() -> void:
	var back: StyleBoxFlat = look.box(Color(look.GOLD, 0.07), 16, 14)
	back.set_border_width_all(1)
	back.border_color = Color(look.GOLD, 1.0 if look.strong else 0.55)
	add_theme_stylebox_override("panel", back)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var wishes: Dictionary = steer.wishes()
	var short := mission if mission.length() <= MOST else mission.left(MOST - 1).strip_edges() + "…"      # or it pushes the question out
	var all: VBoxContainer = look.column(8)
	add_child(all)
	all.add_child(look.paragraph(look.say("radio.ask.music" if wishes.music else "radio.ask.hide", {mission = short}), 2, 16, look.INK, 640))
	_under = look.paragraph("", 3, 14, look.SOFT)
	all.add_child(_under)
	var both: HFlowContainer = look.flow(8)
	all.add_child(both)
	_no = look.chip("")
	_yes = look.chip("")
	for one: Button in [_no, _yes]:
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		one.pressed.connect(_choose.bind(one == _yes))
		both.add_child(one)
	steer.changed.connect(_show)         # also when Radio goes, or the player answers there
	_show()


func _choose(yes: bool) -> void:
	steer.decide(yes)
	_show()


func _show() -> void:
	visible = steer.may_choose()
	var wishes: Dictionary = steer.wishes()
	var said: Variant = {"yes": true, "no": false}.get(steer.answer())
	for one in [[_no, false, "radio.ask.no" if wishes.music else "radio.ask.no_hide"], [_yes, true, "radio.ask.yes"]]:
		var on: bool = is_same(said, one[1]) and not steer.is_from_before
		one[0].text = ("✓  " if on else "") + look.say(one[2]).to_upper()
		look.light_chip(one[0], on)
	var under := "under" if wishes.music else "under_hide"
	if said != null:
		under = ("before_" if steer.is_from_before else "then_") + ("yes" if said else "no")
	_under.text = look.say("radio.ask." + under)
