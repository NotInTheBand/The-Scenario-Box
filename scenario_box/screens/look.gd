extends RefCounted
## Colours, type and the few shapes that all our screens share.
##
## The font comes from outside (`use_font`), so ours follows the game's. Everything here
## is drawn by us. Text from a scenario only ever goes into a Label made here: never into
## a RichTextLabel, whose tags can load files.

## Variables, because a player can ask for more contrast: `follow` sets them.
var INK := Color(0.94, 0.95, 0.96)
var SOFT := Color(0.76, 0.79, 0.82)
var FAINT := Color(0.58, 0.62, 0.66)
var GOLD := Color(0.88, 0.74, 0.46)
## Whatever can be pressed or is chosen, and the words on it.
var ACCENT := Color(0.435, 0.69, 1.0)
var ON_ACCENT := Color(0.03, 0.05, 0.08)
var OURS := Color(0.55, 0.72, 0.98)
var THEIRS := Color(0.95, 0.5, 0.44)
var GOOD := Color(0.55, 0.8, 0.6)
var WARN := Color(0.95, 0.66, 0.36)
var LINE := Color(1, 1, 1, 0.12)
var GLASS := Color(0.03, 0.038, 0.046, 0.9)

const STRONG := {
	"INK": Color.WHITE, "SOFT": Color(0.93, 0.95, 0.97), "FAINT": Color(0.82, 0.85, 0.88), "GOLD": Color(1.0, 0.86, 0.5),
	"ACCENT": Color(0.6, 0.82, 1.0), "ON_ACCENT": Color.BLACK, "OURS": Color(0.68, 0.84, 1.0), "THEIRS": Color(1.0, 0.68, 0.6),
	"GOOD": Color(0.66, 0.95, 0.72), "WARN": Color(1.0, 0.78, 0.45), "LINE": Color(1, 1, 1, 0.45), "GLASS": Color(0, 0, 0, 0.98),
}

## Sizes are for a window 900 high. The game scales its interface to the real one.
const EDGE := 72.0

var words := {}
## How large the player wants text, 1 for normal. Every size goes through `px`.
var big := 1.0
## Nothing may move or fade by itself. `appear` and `leave` ask for it, and whoever moves something has to ask, too.
var calm := false
var strong := false
## How much longer the player wants to have for reading, 1 for normal.
var pace := 1.0
var _usual := {}
var _base: Font
var _fonts := {}
var _tag := {}


func _init() -> void:
	var ts := TextServerManager.get_primary_interface()
	_tag = {weight = ts.name_to_tag("wght"), size = ts.name_to_tag("opsz")}
	for colour in STRONG:
		_usual[colour] = get(colour)


## Takes over what the player has set (settings.gd). What is on the screen already has to be built anew.
func follow(settings: RefCounted) -> void:
	big = settings.value("text_size") / 100.0
	calm = settings.value("calm")
	pace = settings.value("reading") / 100.0
	strong = settings.value("contrast")
	for colour in STRONG:
		set(colour, STRONG[colour] if strong else _usual[colour])


## Another one with the same words, for the editor: its panels are made for the usual size of text.
func twin() -> RefCounted:
	var made = get_script().new()
	made.words = words
	return made


## Before the twin's screens open: the font may have come since.
func share(other: RefCounted) -> void:
	other.use_font(_base)


## A size of text, or a height that holds text, as large as the player wants it. Titles are large already and grow less.
func px(size: float) -> int:
	return roundi(size + minf(size, 24.0) * (big - 1.0))


## Shows something, at once if the player wants no motion.
func appear(what: CanvasItem, seconds := 0.18) -> void:
	if calm:
		what.modulate.a = 1.0
		return
	what.modulate.a = 0.0
	what.create_tween().tween_property(what, "modulate:a", 1.0, seconds)


## Hides something after `wait` seconds.
func leave(what: CanvasItem, wait: float, seconds := 0.6) -> void:
	var away := what.create_tween()
	away.tween_interval(maxf(wait, 0.01))
	if not calm:
		away.tween_property(what, "modulate:a", 0.0, seconds)
	away.tween_callback(what.hide)


## Takes the font of one of the game's own controls. Without one, a system font is used.
func use_font(font: Font) -> void:
	while font is FontVariation and font.base_font != null:
		font = font.base_font
	_base = font
	_fonts.clear()


func font(weight := 450, spacing := 0) -> Font:
	var key := [weight, spacing]
	if not _fonts.has(key):
		var made := FontVariation.new()
		if _base != null and not _base is SystemFont:
			made.base_font = _base
			made.variation_opentype = {_tag.weight: weight, _tag.size: 20}
		else:
			var system := SystemFont.new()
			system.font_names = ["Inter", "Segoe UI", "Helvetica Neue", "Noto Sans"]
			system.font_weight = weight
			made.base_font = system
		made.spacing_glyph = spacing
		_fonts[key] = made
	return _fonts[key]


## Our own words, from `text/<language>.json`. A missing one shows its key, so it gets noticed.
func say(key: String, values := {}) -> String:
	return str(words.get(key, key)).format(values)


## Makes text from a scenario fit to show: one paragraph style, no invisible characters
## that could hide or reorder words, and never endless.
static func plain(text: Variant, most := 600) -> String:
	var out := ""
	for c in str(text).left(most):
		var u := c.unicode_at(0)
		if u == 10:
			out += "\n"
		elif u == 9:
			out += " "
		elif u < 32 or (u >= 0x7f and u < 0xa0) or (u >= 0x200b and u <= 0x200f) \
				or (u >= 0x2028 and u <= 0x202e) or (u >= 0x2060 and u <= 0x206f) or u == 0xfeff:
			continue
		else:
			out += c
	return out.strip_edges()


func label(text: Variant, size := 15, colour := INK, weight := 450, spacing := 0) -> Label:
	var made := Label.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.text = plain(text)
	made.add_theme_font_override("font", font(weight, spacing))
	made.add_theme_font_size_override("font_size", px(size))
	made.add_theme_color_override("font_color", colour)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## A label that wraps, and ends in "..." after `lines` lines.
func paragraph(text: Variant, lines: int, size := 15, colour := INK, weight := 450) -> Label:
	var made := label(text, size, colour, weight)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.max_lines_visible = lines
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return made


func heading(text: String, colour := FAINT) -> Label:
	var made := label(text, 12, colour, 600, 2)
	made.uppercase = true
	return made


func gap(height := 0.0, width := 0.0) -> Control:
	var made := Control.new()
	made.custom_minimum_size = Vector2(width, height)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func rule() -> ColorRect:
	var made := ColorRect.new()
	made.color = LINE
	made.custom_minimum_size.y = 1
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func column(space := 0) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.add_theme_constant_override("separation", space)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


func row(space := 0) -> HBoxContainer:
	var made := HBoxContainer.new()
	made.add_theme_constant_override("separation", space)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


static func box(fill: Color, left := 16.0, top := 9.0) -> StyleBoxFlat:
	var made := StyleBoxFlat.new()
	made.bg_color = fill
	made.set_corner_radius_all(2)
	made.content_margin_left = left
	made.content_margin_right = left
	made.content_margin_top = top
	made.content_margin_bottom = top
	return made


## `main` is for the one button that people most likely want.
func button(text: String, main := false) -> Button:
	var made := Button.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.text = text.to_upper()
	made.add_theme_font_override("font", font(650 if main else 580, 1))
	made.add_theme_font_size_override("font_size", px(15))
	var dark := Color(0.08, 0.075, 0.06)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, dark if main else INK)
	made.add_theme_color_override("font_disabled_color", FAINT)
	var fill := GOLD if main else Color(1, 1, 1, 0.07)
	var plain_box := box(fill, 24, 12)
	var lit := box(fill.lightened(0.18) if main else Color(1, 1, 1, 0.13), 24, 12)
	var off := box(Color(1, 1, 1, 0.04), 24, 12)
	for b in [plain_box, lit, off]:
		b.set_border_width_all(1)
		b.border_color = LINE if strong else Color(1, 1, 1, 0.14)
	made.add_theme_stylebox_override("normal", plain_box)
	made.add_theme_stylebox_override("hover", lit)
	made.add_theme_stylebox_override("pressed", lit)
	made.add_theme_stylebox_override("disabled", off)
	# Drawn on top of the others, so it is only a frame.
	var ring := box(Color.TRANSPARENT, 24, 12)
	ring.set_border_width_all(2)
	ring.set_expand_margin_all(3)
	ring.border_color = INK if main else GOLD
	made.add_theme_stylebox_override("focus", ring)
	return made


## A small button for one of several choices. The chosen one has a tick, so nobody has to tell it by its colour.
func chip(text: String, on: bool) -> Button:
	var made := button(("✓  " if on else "") + text)
	made.add_theme_font_size_override("font_size", px(12))
	var usual := box(Color(1, 1, 1, 0.16 if on else 0.06), 12, 7)
	for state in ["normal", "pressed"]:
		made.add_theme_stylebox_override(state, usual)
	made.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.2), 12, 7))
	if strong:
		usual.set_border_width_all(2 if on else 1)
		usual.border_color = INK if on else LINE
	return made


## A line to write in.
func field(hint: String, most: int) -> LineEdit:
	var made := LineEdit.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.placeholder_text = hint
	made.max_length = most
	made.context_menu_enabled = false
	made.add_theme_font_override("font", font())
	made.add_theme_font_size_override("font_size", px(16))
	made.add_theme_color_override("font_color", INK)
	made.add_theme_color_override("font_placeholder_color", FAINT)
	made.add_theme_stylebox_override("normal", box(Color(1, 1, 1, 0.06), 14, 11))
	var focus: StyleBoxFlat = box(Color.TRANSPARENT, 14, 11)
	focus.set_border_width_all(1)
	focus.border_color = GOLD
	made.add_theme_stylebox_override("focus", focus)
	return made


## A dark sheet with one cut corner. `mark` colours the short line at its top.
func pane(padding := 20.0, mark := Color.TRANSPARENT, fill := Color.TRANSPARENT) -> PanelContainer:
	var made := Pane.new()
	made.mark = mark
	made.fill = GLASS if fill == Color.TRANSPARENT else Color(fill, 1.0) if strong else fill
	made.edge = LINE if strong else made.edge
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(padding)
	made.add_theme_stylebox_override("panel", empty)
	return made


class Pane extends PanelContainer:
	var cut := 14.0
	var mark := Color.TRANSPARENT:
		set(value):
			mark = value
			queue_redraw()
	var fill := Color.BLACK
	var edge := Color(1, 1, 1, 0.13)
	## A thin line along the lower edge, from 1 (full) to 0. Shows how much time is left.
	var left := 0.0:
		set(value):
			left = value
			queue_redraw()
	var left_colour := Color.WHITE

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var shape := PackedVector2Array([Vector2.ZERO, Vector2(w - cut, 0), Vector2(w, cut), Vector2(w, h), Vector2(0, h)])
		draw_colored_polygon(shape, fill)
		shape.append(Vector2.ZERO)
		draw_polyline(shape, edge, 1.0, true)
		if mark.a > 0.0:
			draw_rect(Rect2(0, 0, 44, 2), mark)
		if left > 0.0:
			draw_rect(Rect2(0, h - 2, w * left, 2), left_colour)


## Small marks: goals, and the wave beside someone who speaks by radio.
func mark(kind: String, colour: Color, side := 16.0) -> Control:
	var made := Mark.new()
	made.kind = kind
	made.colour = colour
	made.custom_minimum_size = Vector2(px(side), px(side))
	made.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class Mark extends Control:
	var kind := ""
	var colour := Color.WHITE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := Vector2(s, s) * 0.5
		match kind:
			"done":
				draw_circle(c, s * 0.5, Color(colour, 0.2), true, -1, true)
				draw_polyline([c + Vector2(-0.24, 0.02) * s, c + Vector2(-0.06, 0.2) * s, c + Vector2(0.26, -0.2) * s], colour, 2.0, true)
			"failed":
				draw_circle(c, s * 0.5, Color(colour, 0.2), true, -1, true)
				for d in [Vector2(0.2, 0.2), Vector2(0.2, -0.2)]:
					draw_line(c - d * s, c + d * s, colour, 2.0, true)
			"radio":
				draw_circle(Vector2(s * 0.12, s * 0.5), s * 0.11, colour, true, -1, true)
				for r in [0.38, 0.68]:
					draw_arc(Vector2(s * 0.12, s * 0.5), s * r, -0.8, 0.8, 12, colour, 1.6, true)
			_:
				draw_arc(c, s * 0.5 - 1.0, 0, TAU, 28, colour, 1.6, true)


## How long a scenario takes and for how many it is, in one line. `entry` as on the page.
func facts(entry: Dictionary) -> String:
	var out := PackedStringArray()
	if int(entry.get("minutes", 0)) > 0:
		out.append(say("page.minutes", {count = int(entry.minutes)}))
	var players: Array = entry.get("players", [])
	if players.size() > 0:
		var most := int(players.max())
		if most <= 1:
			out.append(say("page.one_player"))
		else:
			var least := int(players.min())
			out.append(say("page.two_players" if most - least == 1 else "page.players", {least = least, most = most}))
	return "   ·   ".join(out)


static func clock(seconds: float) -> String:
	var whole := maxi(ceili(seconds), 0)
	if whole >= 3600:
		return "%d:%02d:%02d" % [whole / 3600, whole / 60 % 60, whole % 60]
	return "%d:%02d" % [whole / 60, whole % 60]


## Easy, normal and hard side by side. Picking one marks it at once and calls `picked` with its name.
func levels(all: Array, now: String, picked: Callable) -> HFlowContainer:
	var made := HFlowContainer.new()
	made.add_theme_constant_override("h_separation", 6)
	made.add_theme_constant_override("v_separation", 6)
	_fill_levels(made, all, now, picked)
	return made


func _fill_levels(into: HFlowContainer, all: Array, now: String, picked: Callable) -> void:
	for b in into.get_children():
		into.remove_child(b)
		b.queue_free()
	for one: String in all:
		var b := chip(say("level." + one), one == now)
		b.set_meta("level", one)
		b.pressed.connect(func() -> void:
			_fill_levels(into, all, one, picked)
			for other in into.get_children():
				if other.get_meta("level") == one and into.is_inside_tree():
					other.grab_focus()
			picked.call(one))
		into.add_child(b)
