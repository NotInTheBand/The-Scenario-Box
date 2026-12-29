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
## Goals and victory, and nothing else.
var GOLD := Color(0.88, 0.74, 0.46)
## The light blue of the Box: whatever can be pressed, has the focus or is chosen, and the words on it.
var ACCENT := Color(0.435, 0.69, 1.0)
var ON_ACCENT := Color(0.043, 0.102, 0.173)
var OURS := Color(0.55, 0.72, 0.98)
var THEIRS := Color(0.95, 0.5, 0.44)
## For a third side and those after it. The player's own is always OURS, and the first of the others THEIRS.
var MORE := [Color(0.62, 0.82, 0.46), Color(0.95, 0.76, 0.36), Color(0.78, 0.62, 0.95), Color(0.42, 0.82, 0.8)]
var GOOD := Color(0.55, 0.8, 0.6)
var WARN := Color(0.95, 0.66, 0.36)
var LINE := Color(1, 1, 1, 0.12)
var GLASS := Color(0.026, 0.04, 0.058, 0.92)

const STRONG := {
	"INK": Color.WHITE, "SOFT": Color(0.93, 0.95, 0.97), "FAINT": Color(0.82, 0.85, 0.88), "GOLD": Color(1.0, 0.86, 0.5),
	"ACCENT": Color(0.6, 0.82, 1.0), "ON_ACCENT": Color.BLACK, "OURS": Color(0.68, 0.84, 1.0), "THEIRS": Color(1.0, 0.68, 0.6),
	"GOOD": Color(0.66, 0.95, 0.72), "WARN": Color(1.0, 0.78, 0.45), "LINE": Color(1, 1, 1, 0.45), "GLASS": Color(0, 0, 0, 0.98),
}

## Sizes are for a window 900 high. The game scales its interface to the real one.
const EDGE := 72.0

static var _odd: RegEx           # a letter that `plain` may have to change

var words := {}
var language: RefCounted          # format/language.gd, null for English only
## How large the player wants text, 1 for normal. Every size goes through `px`.
var big := 1.0
var larger := 1.0                 # only for a twin: see `share`
## Nothing may move or fade by itself. `appear` and `leave` ask for it, and whoever moves something has to ask, too.
var calm := false
var strong := false
## Enemies are to be known by their shape, too, not only by their colour. Who draws signs hands it to symbols.gd.
var shapes := false
## How much longer the player wants to have for reading, 1 for normal.
var pace := 1.0
## Where our drawn pictures lie (the mod's folder `art`), "" for none. Everything looks right without them, too.
var art_home := ""
## Does the player want them? With false every screen looks as it did before there were any.
var art := true
var _usual := {}
var _base: Font
var _fonts := {}
var _signs: SystemFont
var _tag := {}


## The colour of a side for a player of `own`. `sides`: all of the battle, in the order of the scenario.
func side_colour(side: String, own: String, sides: Array) -> Color:
	if side == own:
		return OURS
	var i: int = sides.filter(func(n): return str(n) != own).find(side)
	return THEIRS if i < 1 else (MORE[(i - 1) % MORE.size()] as Color).lightened(0.25 if strong else 0.0)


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
	art = settings.value("pictures")
	shapes = settings.value("side_shapes")
	for colour in STRONG:
		set(colour, STRONG[colour] if strong else _usual[colour])


## Another one with the same words, for the editor: its panels are made for the usual size of text.
func twin() -> RefCounted:
	var made = get_script().new()
	made.words = words
	made.language = language
	made.art_home = art_home
	made.art = art
	return made


## Before the twin's screens open: the font may have come since, and the player may have set something else. The twin's sizes
## stay the usual ones, and whoever has it draws the whole window `larger`.
func share(other: RefCounted) -> void:
	other.use_font(_base)
	other.larger = big
	other.calm = calm
	other.strong = strong
	other.art = art
	other.shapes = shapes
	for colour in STRONG:
		other.set(colour, get(colour))


const MOST_ART := 12 * 1024 * 1024         # pixels of our pictures that stay in memory
static var _art := {}                      # path -> Texture2D, or null. The longest unused stands first


## One of our own pictures, such as "pages/box" for art/pages/box.png, or null. Null always means: draw it the way it was
## before, so whoever asks keeps that way. Never for a picture out of a scenario, which goes through format/media.gd.
func picture(called: String) -> Texture2D:
	if not art or art_home == "":
		return null
	var path := art_home.path_join(called + ".png")
	var made: Texture2D = _art.get(path)
	if not _art.has(path):
		var image := Image.new()
		if FileAccess.file_exists(path) and image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			image.generate_mipmaps()           # most are shown much smaller than they are
			made = ImageTexture.create_from_image(image)
	_art.erase(path)
	_art[path] = made
	var pixels := 0
	for other in _art.values():
		pixels += other.get_width() * other.get_height() if other != null else 0
	for other in _art.keys():
		if pixels <= MOST_ART or other == path:
			break
		pixels -= _art[other].get_width() * _art[other].get_height() if _art[other] != null else 0
		_art.erase(other)
	return made


## The picture of somebody in a scenario, from its own pack, or null. Without our drawn pictures, the people of the missions that come
## with the mod are drawn by `portrait.gd` again. A picture that a maker chose always stays. `media` is format/media.gd.
func face(media: RefCounted, reader: RefCounted, file: Variant) -> Texture2D:
	if not art and art_home != "" and reader != null and reader.folder.begins_with(art_home.get_base_dir().path_join("examples") + "/"):
		return null
	return media.picture(reader, file)


## The same as `picture`, ready to be put on a screen, whole and as large as fits into `size`. Null if there is none.
func picture_box(called: String, size: Vector2) -> TextureRect:
	var texture := picture(called)
	if texture == null:
		return null
	var made := TextureRect.new()
	made.texture = texture
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.custom_minimum_size = size
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


## The cover of a mission that comes with the mod, or null. `pack` is its folder: a mission of somebody else can have the same
## name, and has no cover.
func cover(pack: Variant, scenario: Variant) -> Texture2D:
	if art_home == "" or str(pack).simplify_path().get_base_dir() != art_home.get_base_dir().path_join("examples") or not str(scenario).is_valid_filename():
		return null
	return picture("pages/" + str(scenario))


## A drawn picture that stands on the lower edge of its place, as large as fits in. A small one gets a lighter `ground`,
## or a dark wood is only a dark patch there.
func stand(texture: Texture2D, size := Vector2.ZERO, ground := Color.TRANSPARENT) -> Control:
	var made := OurStand.new()
	made.texture = texture
	made.ground = ground
	made.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	made.custom_minimum_size = size
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class OurStand extends Control:
	var texture: Texture2D
	var ground := Color.TRANSPARENT

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), ground)
		var whole := texture.get_size()
		var drawn := whole * minf(size.x / whole.x, size.y / whole.y)
		draw_texture_rect(texture, Rect2(Vector2((size.x - drawn.x) * 0.5, size.y - drawn.y), drawn), false)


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
		# A sign that the game's font lacks, such as a tick, is looked for in all fonts of the PC, and that anew for each text. One that is
		# named here is found at once. What isn't in it either is looked for as before.
		if _signs == null:
			_signs = SystemFont.new()
			_signs.font_names = ["Segoe UI Symbol", "Apple Symbols", "DejaVu Sans"]
			_signs.allow_system_fallback = false
		var others: Array[Font] = made.base_font.fallbacks.duplicate()
		others.append(_signs)
		made.fallbacks = others
		_fonts[key] = made
	return _fonts[key]


## Our own words, from `text/<language>.json`. A missing one shows its key, so it gets noticed.
func say(key: String, values := {}) -> String:
	return str(words.get(key, key)).format(values)


## What another part of the Box said in English, in the player's language.
func again(text) -> String:
	return language.again(text) if language != null else str(text)


## Makes text from a scenario fit to show: one paragraph style, no invisible characters
## that could hide or reorder words, and never endless.
static func plain(text: Variant, most := 600) -> String:
	if _odd == null:
		_odd = RegEx.create_from_string("[^\\x{20}-\\x{7e}\\x{a0}-\\x{200a}\\x{2010}-\\x{2027}\\x{202f}-\\x{205f}\\x{2070}-\\x{fefe}\\x{ff00}-\\x{10ffff}]")
	var short := str(text).left(most)
	if _odd.search(short) == null:      # nearly every text, and letter by letter takes long
		return short.strip_edges()
	var out := ""
	for c in short:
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


## Like `row`, but what doesn't fit goes on in the next line: for small buttons, whose words can be long.
func flow(space := 6) -> HFlowContainer:
	var made := HFlowContainer.new()
	made.add_theme_constant_override("h_separation", space)
	made.add_theme_constant_override("v_separation", space)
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
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, ON_ACCENT if main else INK)
	made.add_theme_color_override("font_disabled_color", FAINT)
	var fill := ACCENT if main else Color(1, 1, 1, 0.07)
	var plain_box := box(fill, 24, 12)
	var lit := box(fill.lightened(0.18) if main else Color(1, 1, 1, 0.13), 24, 12)
	var off := box(Color(1, 1, 1, 0.04), 24, 12)
	for b in [plain_box, lit, off]:
		b.set_border_width_all(1)
		b.border_color = LINE if strong else Color(1, 1, 1, 0.14)
	if strong:                       # what can't be pressed has no frame, or it looks like the others
		off.border_color = Color.TRANSPARENT
	made.add_theme_stylebox_override("normal", plain_box)
	made.add_theme_stylebox_override("hover", lit)
	made.add_theme_stylebox_override("pressed", lit)
	made.add_theme_stylebox_override("disabled", off)
	# Drawn on top of the others, so it is only a frame.
	var ring := box(Color.TRANSPARENT, 24, 12)
	ring.set_border_width_all(2)
	ring.set_expand_margin_all(3)
	ring.border_color = INK if main else ACCENT
	made.add_theme_stylebox_override("focus", ring)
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
	focus.border_color = ACCENT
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


## A mission in the row of a campaign: its number on a line that goes on to the ones before and after it. `state`: "done", "next" or "".
func stage(number: int, state: String, from_above: bool, goes_on: bool) -> Control:
	var made := Stage.new()
	made.look = self
	made.number = number
	made.state = state
	made.from_above = from_above
	made.goes_on = goes_on
	made.custom_minimum_size.x = px(28)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class Stage extends Control:
	var look: RefCounted
	var number := 0
	var state := ""
	var from_above := false
	var goes_on := false

	func _draw() -> void:
		var c := size * 0.5
		var r: float = size.x * 0.5 - 1.0
		var line := Color(look.ACCENT, 0.35)
		if from_above:
			draw_line(Vector2(c.x, 0), Vector2(c.x, c.y - r), line, 2.0)
		if goes_on:
			draw_line(Vector2(c.x, c.y + r), Vector2(c.x, size.y), line, 2.0)
		if state == "done":
			draw_circle(c, r, Color(look.GOOD, 0.2), true, -1, true)
			draw_polyline([c + Vector2(-0.48, 0.04) * r, c + Vector2(-0.12, 0.4) * r, c + Vector2(0.52, -0.4) * r], look.GOOD, 2.0, true)
			return
		if state == "next":
			draw_circle(c, r, look.ACCENT, true, -1, true)
		else:
			draw_arc(c, r, 0, TAU, 32, Color(look.ACCENT, 0.5), 1.5, true)
		var high: int = look.px(14)
		draw_string(look.font(660), Vector2(0, c.y + high * 0.36), str(number), HORIZONTAL_ALIGNMENT_CENTER, size.x, high, look.ON_ACCENT if state == "next" else look.SOFT)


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
			"star", "star_open":                 # an achievement, earned or not yet
				var points := PackedVector2Array()
				for i in 11:
					points.append(c + Vector2.UP.rotated(TAU * i / 10.0) * s * (0.48 if i % 2 == 0 else 0.21) + Vector2(0, s * 0.03))
				if kind == "star":
					draw_colored_polygon(points.slice(0, 10), colour)
				draw_polyline(points, colour, 1.4, true)
			"folder", "folder_open":
				var tab := [Vector2(0.04, 0.84), Vector2(0.04, 0.18), Vector2(0.38, 0.18), Vector2(0.48, 0.3), Vector2(0.88, 0.3)]
				if kind == "folder":
					var whole := PackedVector2Array(tab + [Vector2(0.96, 0.3), Vector2(0.96, 0.84)])
					draw_colored_polygon(Transform2D.IDENTITY.scaled(Vector2(s, s)) * whole, Color(colour, 0.3))
					whole.append(whole[0])
					draw_polyline(Transform2D.IDENTITY.scaled(Vector2(s, s)) * whole, colour, 1.6, true)
				else:
					var front := PackedVector2Array([Vector2(0.04, 0.84), Vector2(0.2, 0.44), Vector2(1.0, 0.44), Vector2(0.86, 0.84)])
					draw_colored_polygon(Transform2D.IDENTITY.scaled(Vector2(s, s)) * front, Color(colour, 0.3))
					front.append(front[0])
					draw_polyline(Transform2D.IDENTITY.scaled(Vector2(s, s)) * front, colour, 1.6, true)
					draw_polyline(Transform2D.IDENTITY.scaled(Vector2(s, s)) * PackedVector2Array(tab + [Vector2(0.88, 0.44)]), colour, 1.6, true)
			"more", "less":                      # closed: points to the right, open: down
				var way := [Vector2(-0.18, -0.36), Vector2(0.2, 0), Vector2(-0.18, 0.36)]
				draw_polyline(PackedVector2Array(way.map(func(p: Vector2) -> Vector2: return c + (Vector2(-p.y, p.x) if kind == "less" else p) * s)), colour, 2.0, true)
			"radio":
				draw_circle(Vector2(s * 0.12, s * 0.5), s * 0.11, colour, true, -1, true)
				for r in [0.38, 0.68]:
					draw_arc(Vector2(s * 0.12, s * 0.5), s * r, -0.8, 0.8, 12, colour, 1.6, true)
			_:
				draw_arc(c, s * 0.5 - 1.0, 0, TAU, 28, colour, 1.6, true)


## An achievement as every list has it: {title, about, earned, secret, new}. A secret one without a title says only that it is there.
func achievement(a: Dictionary) -> PanelContainer:
	var earned: bool = a.get("earned", false)
	var made := pane(14, GOLD if earned else LINE)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := row(14)
	made.add_child(line)
	line.add_child(mark("star" if earned else "star_open", GOLD if earned else FAINT, 26))
	var both := column(2)
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(both)
	var hidden: bool = str(a.get("title", "")) == ""
	both.add_child(paragraph(say("achievement.secret") if hidden else a.title, 2, 17, INK if earned else SOFT, 620))
	var about: String = say("achievement.secret_help") if hidden else str(a.get("about", ""))
	if about != "":
		both.add_child(paragraph(about, 3, 14, SOFT if earned else FAINT))
	if a.get("new", false):
		both.add_child(heading(say("achievement.new"), GOLD))
	return made


## How long a scenario takes and for how many it is, in one line. `entry` as on the page. `short`: for a row of a list.
func facts(entry: Dictionary, short := false) -> String:
	var out := PackedStringArray()
	if int(entry.get("minutes", 0)) > 0:
		out.append(say("page.minutes_short" if short else "page.minutes", {count = int(entry.minutes)}))
	var players: Array = entry.get("players", [])
	if players.size() > 0:
		var most := int(players.max())
		if most <= 1:
			out.append(say("page.one_player"))
		else:
			var least := int(players.min())
			out.append(say("page.exactly" if most == least else "page.two_players" if most - least == 1 else "page.players", {least = least, most = most}))
			if entry.has("versus") and not short:
				out.append(say("page.versus" if entry.versus else "page.same_side"))
	return "   ·   ".join(out)


## The roles of a scenario: which there are, and what each leads if there is room for it. `entry` as on the page.
func add_roles(into: VBoxContainer, entry: Dictionary, most := 6, scrolls := false) -> void:
	var roles: Array = entry.roles
	var sides := {}                # side -> its roles, without their side
	for role in roles:
		sides.get_or_add(role.side, []).append([role.name, role.leads])
	# Where all sides have the same roles, once is enough.
	var alike: bool = sides.size() > 1 and sides.values().all(func(s): return s == sides.values()[0])
	if alike:
		roles = roles.slice(0, sides.values()[0].size())
	var box := column(0)
	into.add_child(box)
	box.add_child(heading(say("page.roles_each" if alike else "page.roles")))
	box.add_child(gap(4))
	var side := ""
	for role in roles.slice(0, most):
		if entry.get("versus", false) and not alike and role.side != side:
			box.add_child(gap(4))
			box.add_child(label(role.side, 14, ACCENT))
		side = role.side
		box.add_child(paragraph(role.name, 2, 15, INK))
		if role.leads != "" and roles.size() <= (most if scrolls else 3) and big < 1.25:
			box.add_child(paragraph(role.leads, 2, 14, FAINT))
			box.add_child(gap(5))
	if roles.size() > most:
		box.add_child(label(say("page.more_problems", {count = roles.size() - most}), 14, FAINT))


static func clock(seconds: float) -> String:
	var whole := maxi(ceili(seconds), 0)
	if whole >= 3600:
		return "%d:%02d:%02d" % [whole / 3600, whole / 60 % 60, whole % 60]
	return "%d:%02d" % [whole / 60, whole % 60]


## How many days ago, by the player's own calendar, not by 24 hours.
static func days_ago(made: float) -> int:
	var shift := int(Time.get_time_zone_from_system().bias) * 60
	return (int(Time.get_unix_time_from_system()) + shift) / 86400 - (int(made) + shift) / 86400


## "2026-12-28 14:02", by the player's own clock.
static func at_clock(made: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(made) + int(Time.get_time_zone_from_system().bias) * 60, true).left(16)


## "Today, 14:02". A clock that was changed since can make it later than now; then it says the date.
func when(made: float) -> String:
	var at := at_clock(made)
	match days_ago(made):
		0:
			return say("saves.at_today", {time = at.substr(11)})
		1:
			return say("saves.at_yesterday", {time = at.substr(11)})
	return at


# --- What all pages are made of ---------------------------------------------------------------------------

## Darkens what lies behind. A page covers the menu, a sheet lies over a page and lets more of it through.
const PAGE := 0.84
const SHEET := 0.74

func shade(strength := PAGE) -> ColorRect:
	var made := ColorRect.new()
	made.color = Color(0.012, 0.022, 0.036, maxf(strength, 0.94) if strong else strength)
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	return made


## The column in which a whole page stands, with the same edges everywhere.
func page_column() -> VBoxContainer:
	var made := column()
	made.set_anchors_preset(Control.PRESET_FULL_RECT)
	made.offset_left = EDGE
	made.offset_right = -EDGE
	made.offset_top = 44
	made.offset_bottom = -34
	return made


## The head of a page: our box, a small line above, and the title. More can be added at the right.
## The title's Label is in the meta "title", the line above it in "over".
func head(title: String, over := "") -> HBoxContainer:
	var made := row(18)
	var sign := box_sign(false)
	sign.custom_minimum_size = Vector2(52, 52)
	sign.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.add_child(sign)
	var both := column(0)
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.alignment = BoxContainer.ALIGNMENT_CENTER
	made.add_child(both)
	var small := heading(over if over != "" else say("box.name"), ACCENT)
	var large := label(title, 34, INK, 740, 1)
	for l in [small, large]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		both.add_child(l)
	made.set_meta("title", large)
	made.set_meta("over", small)
	return made


## What stands in the place of a list or a page when there is nothing to show: a picture, what is the case, and what to do.
## Buttons and more can be added below. `busy`: it is still being looked for. `drawn`: the picture for `picture`, if there is one.
func empty(title: String, text := "", busy := false, side := 132.0, drawn := "") -> VBoxContainer:
	var made := column(8)
	made.alignment = BoxContainer.ALIGNMENT_CENTER
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sign: Control = picture_box(drawn, Vector2(side, side)) if drawn != "" else null
	if sign == null:
		sign = box_sign(true)
		sign.busy = busy
		sign.custom_minimum_size = Vector2(side, side)
	sign.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	made.add_child(sign)
	made.add_child(gap(6))
	for w in [[title, 2, 22, INK, 640], [text, 6, 15, SOFT, 450]]:
		if w[0] != "":
			var l := paragraph(w[0], w[1], w[2], w[3], w[4])
			l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			l.custom_minimum_size.x = 460
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			made.add_child(l)
	return made


## A place that scrolls, with a thin bar.
func scroll() -> ScrollContainer:
	var made := ScrollContainer.new()
	made.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	made.follow_focus = true
	var bar := made.get_v_scroll_bar()
	for x in [["scroll", Color(1, 1, 1, 0.04)], ["scroll_focus", Color(1, 1, 1, 0.04)], ["grabber", Color(1, 1, 1, 0.24)], ["grabber_highlight", Color(1, 1, 1, 0.4)], ["grabber_pressed", ACCENT]]:
		var b := box(x[1], 8, 0)
		# Its left part stays empty, so that no text touches the bar.
		b.border_width_left = 10
		b.border_color = Color.TRANSPARENT
		bar.add_theme_stylebox_override(x[0], b)
	return made


## A row of a list: a button that others fill. `choose_row` marks the one that is chosen, also while the focus
## is elsewhere. `high` is for the usual size of text. `edge` is for one that matters without being chosen.
func list_row(high := 62.0) -> Button:
	var made := Button.new()
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.custom_minimum_size.y = high + px(19) + px(13) - 32
	made.clip_contents = true
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ring := box(Color.TRANSPARENT)
	ring.set_border_width_all(2 if strong else 1)
	ring.border_color = ACCENT
	made.add_theme_stylebox_override("focus", ring)
	choose_row(made, false)
	return made


## A folder in a list, open or closed. What lies in it are rows below, which others add.
func folder_row(title: String, under: String, open: bool) -> Button:
	var made := list_row(58.0)
	for x in [["normal", 0.09], ["hover", 0.14], ["pressed", 0.18]]:
		made.add_theme_stylebox_override(x[0], box(Color(1, 1, 1, x[1])))
	var inside := row(14)
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 14
	inside.offset_right = -14
	made.add_child(inside)
	for sign_ in ["folder_open" if open else "folder", "", "less" if open else "more"]:
		if sign_ == "":
			inside.add_child(two_lines(title, under))
			continue
		var drawn := mark(sign_, ACCENT if sign_.begins_with("folder") else SOFT, 24.0 if sign_.begins_with("folder") else 14.0)
		drawn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inside.add_child(drawn)
	return made


func choose_row(made: Button, yes: bool, edge := Color.TRANSPARENT) -> void:
	if yes and edge.a == 0.0:
		edge = ACCENT
	for x in [["normal", 0.03], ["hover", 0.07], ["pressed", 0.1], ["disabled", 0.02]]:
		var b := box(Color(ACCENT, 0.13 + x[1] * 0.6) if yes else Color(1, 1, 1, x[1]))
		b.border_width_left = 3 if edge.a > 0.0 else 0
		b.border_color = edge
		made.add_theme_stylebox_override(x[0], b)


## The two lines of most rows, one above the other, each cut where the row ends.
func two_lines(title: String, under: String, tone := FAINT) -> VBoxContainer:
	var made := column(1)
	made.alignment = BoxContainer.ALIGNMENT_CENTER
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for l in [label(title, 19, INK, 560), label(under, 13, tone, 480)]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		made.add_child(l)
	return made


## The heading of a group in a list.
func group(text: String) -> Label:
	var made := heading(text, ACCENT.lerp(FAINT, 0.35))
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return made


## Goals the way every list has them: what wins the battle first, then the extras, both in the maker's order.
func main_first(goals: Array) -> Array:
	return goals.filter(func(goal: Dictionary) -> bool: return not goal.get("optional", false)) \
		+ goals.filter(func(goal: Dictionary) -> bool: return goal.get("optional", false))


## A small sign on the upper edge of a button. It takes no room and stays clear of the button's own words.
func badge(text: String) -> PanelContainer:
	var made := PanelContainer.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_stylebox_override("panel", box(WARN, 6, 1))
	var word := label(text, 10, ON_ACCENT, 700, 1)
	word.uppercase = true
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.add_child(word)
	made.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	made.grow_horizontal = Control.GROW_DIRECTION_BOTH
	made.grow_vertical = Control.GROW_DIRECTION_BEGIN
	made.offset_top = 6
	made.offset_bottom = 6
	return made


## A small button for one of several choices. The chosen one has a tick, so nobody has to tell it by its colour.
func chip(text: String, on := false) -> Button:
	var made := button(("✓  " if on else "") + text)
	made.add_theme_font_size_override("font_size", px(12))
	light_chip(made, on)
	return made


func light_chip(made: Button, on: bool) -> void:
	for x in [["normal", 0.0], ["hover", 0.08], ["pressed", 0.12], ["hover_pressed", 0.12]]:
		var b := box(Color(ACCENT, 0.2 + x[1]) if on else Color(1, 1, 1, 0.06 + x[1]), 12, 7)
		b.set_border_width_all(2 if on and strong else 1)
		b.border_color = (INK if on else LINE) if strong else Color(ACCENT, 0.7) if on else Color(1, 1, 1, 0.1)
		made.add_theme_stylebox_override(x[0], b)


## Something that is said in a page and doesn't belong to its list: a bar at the left in the colour of how much it matters.
func told(tone := ACCENT) -> PanelContainer:
	var made := PanelContainer.new()
	var back := box(Color(tone, 0.09), 16, 11)
	back.border_width_left = 3
	back.border_color = tone
	made.add_theme_stylebox_override("panel", back)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return made


## Which keys do what, for the foot of a page.
func keys(text: String) -> Label:
	var made := paragraph(text, 2, 13, FAINT, 500)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


## Our box, closed for a head and open where nothing is in it.
func box_sign(open: bool) -> BoxSign:
	var made := BoxSign.new()
	made.open = open
	made.tone = ACCENT
	made.dark = ON_ACCENT
	made.calm = calm
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made


class BoxSign extends Control:
	var open := false
	var busy := false
	var calm := false
	var tone := Color.WHITE
	var dark := Color.BLACK

	func _process(_seconds: float) -> void:
		if busy and not calm:
			queue_redraw()

	func _draw() -> void:
		var u := minf(size.x, size.y) / 100.0
		draw_set_transform((size - Vector2(100, 100) * u) * 0.5, 0, Vector2(u, u))
		if open:
			_open()
		else:
			_closed()
		draw_set_transform(Vector2.ZERO)

	# With a thin line around it, because the edges of a filled shape aren't smoothed.
	func _side(points: PackedVector2Array, colour: Color) -> void:
		draw_colored_polygon(points, colour)
		points.append(points[0])
		draw_polyline(points, colour, 1.0, true)

	func _closed() -> void:
		_side([Vector2(6, 27), Vector2(22, 16), Vector2(96, 16), Vector2(80, 27)], tone.lightened(0.35))
		_side([Vector2(80, 27), Vector2(96, 16), Vector2(96, 74), Vector2(80, 87)], tone.darkened(0.35))
		draw_rect(Rect2(6, 27, 74, 60), tone)
		draw_line(Vector2(6, 43), Vector2(80, 43), dark, 2.5, true)
		draw_line(Vector2(80, 43), Vector2(96, 31), dark, 2.5, true)
		# Three lines of lettering, too small to read.
		for line in [[52, 28.0], [62, 56.0], [72, 22.0]]:
			draw_rect(Rect2(14, line[0], line[1], 6.5), dark)

	# Seen from above a corner, with its flaps out. While something is being looked for, three dots rise from it.
	func _open() -> void:
		var back := Vector2(50, 38)
		var left := Vector2(18, 52)
		var right := Vector2(82, 52)
		var front := Vector2(50, 66)
		var down := Vector2(0, 28)
		_side([back, right, front, left], dark.lightened(0.06))
		_side([left, back, back + down * 0.85, left + down * 0.35], tone.darkened(0.6))
		_side([back, right, right + down * 0.35, back + down * 0.85], tone.darkened(0.5))
		if busy:
			for i in 3:
				var way := 0.25 + i * 0.25 if calm else fposmod(Time.get_ticks_msec() / 1600.0 + i / 3.0, 1.0)
				draw_circle(Vector2(38 + i * 12, 50 - way * 40), 3.0, Color(tone.lightened(0.4), sin(way * PI)), true, -1, true)
		_side([left, front, front + down, left + down], tone)
		_side([front, right, right + down, front + down], tone.darkened(0.3))
		_side([back, left, Vector2(8, 40), Vector2(40, 26)], tone.darkened(0.22))
		_side([back, right, Vector2(92, 40), Vector2(60, 26)], tone.darkened(0.12))
		_side([left, front, Vector2(39, 78), Vector2(5, 63)], tone.lightened(0.28))
		_side([front, right, Vector2(95, 63), Vector2(61, 78)], tone.lightened(0.12))


## What a level means: in the words of the scenario's maker, or else in ours.
func level_help(level: String, says: Variant) -> String:
	var own: Variant = says.get(level) if says is Dictionary else null
	return plain(own, 90) if own is String and own != "" else say("level.%s_help" % level)


## Easy, normal and hard side by side. Picking one marks it at once and calls `picked` with its name.
func levels(all: Array, now: String, picked: Callable) -> HFlowContainer:
	var made := flow()
	for one: String in all:
		var b := chip(say("level." + one), one == now)
		b.set_meta("level", one)
		b.pressed.connect(func() -> void:
			for other: Button in made.get_children():
				var on: bool = other == b
				other.text = (("✓  " if on else "") + say("level." + other.get_meta("level"))).to_upper()
				light_chip(other, on)
			picked.call(one))
		made.add_child(b)
	return made
