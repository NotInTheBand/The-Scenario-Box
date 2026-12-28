extends RefCounted
## Clips that just came from the maker's PC, and the lines they are for, before anything is written. clips_in.gd shows it and hands on
## what the maker changes. It knows neither window nor game.
##
## There are two cases. Either each clip is one line. Or a few long ones hold many lines, and are cut at their pauses.

const PATIENCE := 1500               # milliseconds for finding out which text a recording holds
const BETWEEN := 2.0                # seconds of silence that are put between two long recordings, so that a cut comes there

var lines_gd: GDScript              # edit/lines.gd
var cut: GDScript                   # format/cut.gd

var clips := []                     # [{"name", "data", "kind", "seconds", "voice", "loud"}], in the order in which they were made
var lines := []                     # all lines that a clip may go to
var by_voice := {}                  # voice of the clips ("" for unknown) -> the person who speaks with it, or "" for everybody
var names := {}                     # person -> voice, from earlier times
var asked_for := ""                 # whose text the maker copied last, so these are probably theirs
var texts := []                     # what went out as texts of their own: [{"who", "lines": [names]}], see `went_out`
var only := {}                      # name of a line -> true: the recording holds one of these texts, so no other line. {} for all
var together := false               # long recordings with many lines each
var read_aloud := false             # the words for a pause were spoken, and are left out
var with_done := false              # also lines that have a clip which fits
var left_out := {}                  # name of a line -> true: it isn't in the recording
var rows := []                      # [{"line", "clip", "from", "to"}]: `clip` is -1 for none, `from` and `to` count only for `together`

var _starts := []                   # where each long recording begins, when all are laid one after the other
var _pauses := []
var _loud := PackedFloat32Array()


func setup(lines_script: GDScript, cut_script: GDScript, all_lines: Array, said: Dictionary, names_: Dictionary) -> void:
	lines_gd = lines_script
	cut = cut_script
	names = names_
	lines = all_lines.map(func(l: Dictionary) -> Dictionary: return l.merged({"state": lines_gd.state(l, said)}, true))


## What went out as texts: [{"who", "lines": {name: what it said}}], the last one at the end. Other missions have lines of the same
## names, so a text only counts here if most of its lines still say the same.
func went_out(all: Array) -> void:
	var now := {}
	for l in lines:
		now[l.called] = lines_gd.as_said(l.text)
	texts = []
	asked_for = ""
	for t in all:
		var same: Array = t.lines.keys().filter(func(n: String) -> bool: return now.get(n) == t.lines[n])
		if same.size() * 2 > t.lines.size():
			texts.append({"who": t.who, "lines": same})
			asked_for = t.who


## `some`: as `clips`, in any order.
func take(some: Array) -> void:
	var by_name := {}
	for c in some:
		by_name[c.name] = c
	clips = lines_gd.in_order(by_name.keys()).map(func(n: String) -> Dictionary: return by_name[n])
	together = _looks_long()
	by_voice = {}
	for c in clips:
		if not by_voice.has(c.voice):
			by_voice[c.voice] = ""
	var gone := []
	for v in by_voice:
		by_voice[v] = _who_speaks(v, gone)
		gone.append(by_voice[v])
	set_together(together)


## Do they hold many lines each?
func set_together(yes: bool) -> void:
	together = yes
	only = {}
	left_out = {}
	if together:
		_which_text()
	else:
		_same_number()
	settle()


# As many clips as the last text had lines: they are for these, although others wait, too.
func _same_number() -> void:
	if texts.is_empty() or not by_voice.values().all(func(who: String) -> bool: return who in ["", texts[-1].who]):
		return
	var sent := open_lines("").filter(func(l: Dictionary) -> bool: return l.called in texts[-1].lines)
	if sent.size() == clips.size() and sent.size() < open_lines(by_voice.values()[0] if by_voice.size() == 1 else "").size():
		for l in sent:
			only[l.called] = true


# Whose lines are in these recordings, and which of them? A person with many lines gets several texts, and a recording holds one of
# these. So each text that could have gone out is tried: cut into its lines, how well do the pieces fit? The one that fits best counts.
func _which_text(whose_lines := []) -> void:
	var there := {}
	for l in lines:
		there[l.called] = l
	var tries := []
	for t in texts:
		var some: Array = t.lines.filter(func(n: Variant) -> bool: return there.has(n) and _counts(there[n]))
		if some.size() > 1:
			tries.append({"who": t.who, "lines": some.map(func(n: String) -> Dictionary: return there[n]), "off": -0.15})      # these surely went out
	tries.reverse()
	var heard := {}
	for voice in by_voice:
		if voice != "" and by_voice[voice] != "" and names.get(by_voice[voice], "").to_lower() == voice.to_lower():
			heard[by_voice[voice]] = true
	var people: Array = whose_lines if not whose_lines.is_empty() else (heard.keys() if not heard.is_empty() else [""] + speakers())
	tries = tries.filter(func(t: Dictionary) -> bool: return whose_lines.is_empty() or t.who in whose_lines)
	for who in people:
		var all := open_lines(who)
		for kind in ["tags", "breaks"]:
			var parts_: Array = lines_gd.for_program(all, kind)
			for part in parts_ if kind == "tags" or parts_.size() > 1 else []:
				tries.append({"who": who, "lines": part.lines, "off": 0.0})
	var chosen := {}
	var whose := {}
	var used := {}
	var off := 0.0
	var began := Time.get_ticks_msec()
	for c in clips:
		var length: float = c.loud.size() * cut.STEP
		var gaps: Array = cut.pauses(c.loud)
		var speaks := length
		for p in gaps:
			speaks -= p[1] - p[0]
		var least := INF
		var found := -1
		for k in tries.size():
			if used.has(k) or Time.get_ticks_msec() - began > PATIENCE:
				continue
			var should: Array = tries[k].lines.map(func(l: Dictionary) -> float: return lines_gd.seconds_for(l.text))
			var x: float = absf(log(maxf(speaks, 0.1) / maxf(should.reduce(func(a: float, b: float) -> float: return a + b, 0.0), 0.1)))
			if x > 0.7 or tries[k].lines.any(func(l: Dictionary) -> bool: return chosen.has(l.called)):
				continue                 # so many words don't fit into this time, or another recording has them
			var made: Dictionary = cut.best(length, gaps, should)
			var without: Array = cut.said_between(length, gaps, should) if clips.size() == 1 else []
			if without.is_empty():
				x = x * 0.3 + made.off + _pauses_inside(made.pieces, gaps) + tries[k].off
			else:
				x = cut.best(length, without, should).off + tries[k].off      # the words for a pause were spoken, too
			if x < least - 0.001:
				least = x
				found = k
		if found < 0:
			return
		used[found] = true
		off = maxf(off, least)
		whose[tries[found].who] = true
		for l in tries[found].lines:
			chosen[l.called] = true
	if off > 1.0:
		return
	var person: String = whose.keys()[0] if whose.size() == 1 else ""
	if whose_lines.is_empty():
		for voice in by_voice:
			by_voice[voice] = person
	if chosen.size() < open_lines(person).size():
		only = chosen


# A text with too few lines leaves pauses inside of them that are as long as those in between.
func _pauses_inside(pieces: Array, gaps: Array) -> float:
	var between := INF
	var inside := []
	for p in gaps:
		if pieces.any(func(one: Array) -> bool: return one[0] < p[0] and p[1] < one[1]):
			inside.append(p[1] - p[0])
		elif not pieces.is_empty() and p[0] >= pieces[0][1] - 0.02 and p[1] <= pieces[-1][0] + 0.02:
			between = minf(between, p[1] - p[0])
	return 0.3 * inside.filter(func(long: float) -> bool: return long > between).size() / maxf(pieces.size(), 1.0)


# Longer than anybody needs for the longest line, or far fewer clips than their length has lines.
func _looks_long() -> bool:
	var open_ := open_lines("")
	if open_.size() < 2 or clips.is_empty() or not clips.all(func(c: Dictionary) -> bool: return cut.can_cut("x." + c.kind)):
		return false
	# One file came back for the text that went out last.
	if clips.size() == 1 and not texts.is_empty():
		var sent := open_.filter(func(l: Dictionary) -> bool: return l.called in texts[-1].lines)
		if sent.size() > 1 and clips[0].seconds > sent.reduce(func(a: float, l: Dictionary) -> float: return a + lines_gd.seconds_for(l.text), 0.0) * 0.7 \
				and cut.pauses(clips[0].loud).size() >= sent.size() - 1:
			return true
	var over := _over(open_).size()
	return over > 0 and over * 2 >= clips.size()


# The clips that are longer than anybody needs for the longest of these lines.
func _over(some: Array) -> Array:
	var longest := 0.0
	for l in some:
		longest = maxf(longest, lines_gd.seconds_for(l.text))
	return clips.filter(func(c: Dictionary) -> bool: return c.seconds > longest * 1.7 + 1.5)


## Is there a long recording of a kind that can't be cut?
func cant_cut() -> bool:
	return open_lines("").size() > 1 and _over(open_lines("")).any(func(c: Dictionary) -> bool: return not cut.can_cut("x." + c.kind))


## The lines of one person ("" for everybody) that wait for a clip.
func open_lines(who: String) -> Array:
	return lines.filter(func(l: Dictionary) -> bool: return (only.is_empty() or only.has(l.called)) and _counts(l) and (who == "" or (l.who if l.who is String else "") == who))


# Does this line wait for a clip, or does the maker want all of them? One that is heard as noises or not at all never does.
func _counts(l: Dictionary) -> bool:
	return lines_gd.waits(l.state) or with_done and l.state == "there"


## Everybody who has a line, with those first that have the most.
func speakers() -> Array:
	var count := {}
	for l in lines:
		if l.who is String and l.who != "":
			count[l.who] = count.get(l.who, 0) + 1
	var out := count.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return count[a] > count[b])
	return out


# By the name of the voice, if it was heard before. Then whose text went out last. Otherwise whose lines fit best.
func _who_speaks(voice: String, gone: Array) -> String:
	if voice != "":
		for who in names:
			if names[who].to_lower() == voice.to_lower() and not open_lines(who).is_empty():
				return who
	if asked_for != "" and not asked_for in gone and not open_lines(asked_for).is_empty() and (voice == "" or not names.has(asked_for)):
		return asked_for
	var mine := clips.filter(func(c: Dictionary) -> bool: return c.voice == voice).map(func(c: Dictionary) -> float: return c.seconds)
	var best := ""
	var least := INF
	for who in [""] + speakers():
		var some := open_lines(who)
		if some.is_empty() or who != "" and (who in gone or voice != "" and names.has(who)):
			continue
		var off := _how_far_off(mine, some.map(func(l: Dictionary) -> String: return l.text))
		if off < least - 0.01:
			least = off
			best = who
	return best


func _how_far_off(seconds_: Array, texts: Array) -> float:
	var should := texts.map(func(t: String) -> float: return lines_gd.seconds_for(t))
	if together:
		return absf(log((seconds_.reduce(func(a: float, b: float) -> float: return a + b, 1.0)) / (should.reduce(func(a: float, b: float) -> float: return a + b, 1.0))))
	var got: Array = lines_gd.pair(seconds_, texts)
	var off := 0.0
	for i in got.size():
		off += lines_gd.wrong_by(seconds_[i], should[got[i]]) if got[i] >= 0 else lines_gd.SKIP_CLIP
	return off + (texts.size() - got.filter(func(l: int) -> bool: return l >= 0).size()) * lines_gd.SKIP_LINE


## Works out anew which clip is which line, from what the maker has said so far.
func settle() -> void:
	rows = []
	read_aloud = false
	if together:
		_cut()
		return
	var had := {}
	for voice in by_voice:
		var mine := range(clips.size()).filter(func(i: int) -> bool: return clips[i].voice == voice)
		var some := open_lines(by_voice[voice]).filter(func(l: Dictionary) -> bool: return not had.has(l.called))
		var got: Array = lines_gd.pair(mine.map(func(i: int) -> float: return clips[i].seconds), some.map(func(l: Dictionary) -> String: return l.text))
		for at in some.size():
			var i := got.find(at)
			had[some[at].called] = mine[i] if i >= 0 else -1
	for l in lines:
		if had.has(l.called):
			rows.append({"line": l, "clip": had[l.called], "from": 0.0, "to": 0.0})


## The maker says who speaks with this voice.
func choose(voice: String, who: String) -> void:
	by_voice[voice] = who
	left_out = {}
	only = {}
	if together:
		_which_text(by_voice.values())
	settle()


## Takes back that only one text counts, because the maker says so.
func take_all() -> void:
	only = {}
	left_out = {}
	settle()


func _cut() -> void:
	_loud = PackedFloat32Array()
	_starts = []
	for c in clips:
		_starts.append(_loud.size() * cut.STEP)
		_loud.append_array(c.loud)
		var quiet := PackedFloat32Array()
		quiet.resize(int(BETWEEN / cut.STEP))
		_loud.append_array(quiet)
	_pauses = cut.pauses(_loud)
	var who: Array = by_voice.values()
	var some := lines.filter(func(l: Dictionary) -> bool: return (only.is_empty() or only.has(l.called)) and _counts(l) and ("" in who or (l.who if l.who is String else "") in who))
	var there := some.filter(func(l: Dictionary) -> bool: return not left_out.has(l.called))
	var should := there.map(func(l: Dictionary) -> float: return lines_gd.seconds_for(l.text))
	var length: float = _loud.size() * cut.STEP
	var without: Array = cut.said_between(length, _pauses, should) if clips.size() == 1 else []
	read_aloud = not without.is_empty()
	if read_aloud:
		_pauses = without
	var got: Array = cut.best(length, _pauses, should).pieces
	var at := 0
	for l in some:
		var row := {"line": l, "clip": -1, "from": 0.0, "to": 0.0}
		if not left_out.has(l.called):
			if at < got.size():
				row.from = got[at][0]
				row.to = got[at][1]
				row.clip = _clip_at(row.from, row.to)
			at += 1
		rows.append(row)


# The recording that holds all of this piece, or -1.
func _clip_at(from: float, to: float) -> int:
	for i in clips.size():
		if from >= _starts[i] - 0.001 and to <= _starts[i] + clips[i].loud.size() * cut.STEP + 0.02:
			return i
	return -1


# --- What the maker changes ----------------------------------------------------------------------

## Gives this line another clip, or none with -1. Whoever had that clip gets the old one, so that none is lost.
func give(row: int, clip: int) -> void:
	for other in rows:
		if clip >= 0 and other.clip == clip:
			other.clip = rows[row].clip
	rows[row].clip = clip


## All clips from this line on go one line further (1) or one back (-1): a clip is missing, or one is too many.
func shift(row: int, by: int) -> void:
	if by > 0:
		for i in range(rows.size() - 1, row, -1):
			rows[i].clip = rows[i - 1].clip
		rows[row].clip = -1
	else:
		for i in range(row, rows.size() - 1):
			rows[i].clip = rows[i + 1].clip
		if not rows.is_empty():
			# One that lay in nobody's hands comes in at the end.
			var free := unused()
			rows[-1].clip = -1
			var last := rows.reduce(func(most: int, r: Dictionary) -> int: return maxi(most, r.clip), -1) as int
			for i in free:
				if i > last:
					rows[-1].clip = i
					break


## The numbers of the clips that belong to no line.
func unused() -> Array:
	return range(clips.size()).filter(func(i: int) -> bool: return not rows.any(func(r: Dictionary) -> bool: return r.clip == i))


## Moves the beginning or the end of a piece to the next pause (1) or the one before (-1). If the neighbour touches it there, it follows.
func move_edge(row: int, edge: String, by: int) -> bool:
	var r: Dictionary = rows[row]
	if r.clip < 0:
		return false
	# A piece begins where a pause ends, and ends where one begins.
	var spots := _pauses.map(func(p: Array) -> float: return p[1] if edge == "from" else p[0])
	if edge == "from":
		spots.push_front(0.0)
	var now: float = r[edge]
	var to := -1.0
	for s in spots:
		if by > 0 and s > now + 0.005:
			to = s
			break
		if by < 0 and s < now - 0.005:
			to = s
	if to < 0.0:
		return false
	var beside := _neighbour(row, -1 if edge == "from" else 1)
	var touches := beside >= 0 and _same_pause(rows[beside]["to" if edge == "from" else "from"], now, edge)
	var from: float = to if edge == "from" else r.from
	var until: float = to if edge == "to" else r.to
	if until <= from or _clip_at(from, until) != r.clip:
		return false
	if beside >= 0 and rows[beside].clip >= 0:
		var b: Dictionary = rows[beside]
		var meets := _other_side(to, edge)
		if edge == "from" and (touches or b.to > to):
			if meets <= b.from:
				return false
			b.to = meets
		elif edge == "to" and (touches or b.from < to):
			if meets >= b.to:
				return false
			b.from = meets
	r[edge] = to
	return true


func _neighbour(row: int, by: int) -> int:
	var i := row + by
	while i >= 0 and i < rows.size():
		if rows[i].clip >= 0:
			return i
		i += by
	return -1


# Do an end and a beginning lie at the two sides of one pause?
func _same_pause(other: float, mine: float, edge: String) -> bool:
	return is_equal_approx(_other_side(mine, edge), other)


# For a beginning at a pause where that pause begins, and the other way round.
func _other_side(at: float, edge: String) -> float:
	for p in _pauses:
		if edge == "from" and is_equal_approx(p[1], at):
			return p[0]
		if edge == "to" and is_equal_approx(p[0], at):
			return p[1]
	return at


# --- What comes of it ----------------------------------------------------------------------------

func seconds(row: Dictionary) -> float:
	return 0.0 if row.clip < 0 else (row.to - row.from if together else clips[row.clip].seconds)


## Is this clip much shorter or longer than its line? Compared with the others here, because voices differ in speed.
func is_odd(row: Dictionary) -> bool:
	return row.clip >= 0 and lines_gd.is_odd(seconds(row), lines_gd.seconds_for(row.line.text, speed()))


func speed() -> float:
	var all := []
	for r in rows:
		var takes := seconds(r)
		if takes > 0.0:
			all.append(lines_gd.as_said(r.line.text).length() / maxf(takes - lines_gd.BEFORE_A_WORD, 0.1))
	all.sort()
	return clampf(all[all.size() / 2], 6.0, 30.0) if all.size() > 2 else lines_gd.LETTERS_A_SECOND


## The sound for a row, as it will lie in the pack. Empty if it can't be cut.
func sound_of(row: Dictionary) -> PackedByteArray:
	if row.clip < 0:
		return PackedByteArray()
	var c: Dictionary = clips[row.clip]
	if not together:
		return c.data
	var start: float = _starts[row.clip]
	var length: float = c.loud.size() * cut.STEP
	var before := 0.0
	var after := length
	for r in rows:
		if r.clip == row.clip and r != row:
			if r.to <= row.from:
				before = maxf(before, r.to - start)
			elif r.from >= row.to:
				after = minf(after, r.from - start)
	var air: Array = cut.with_air([[0.0, before], [row.from - start, row.to - start], [after, length]] , length)[1]
	return cut.cut(c.data, air[0], air[1])


## person -> voice, as far as the names of the clips told it.
func voices_heard() -> Dictionary:
	var out := {}
	for voice in by_voice:
		if voice != "" and by_voice[voice] != "" and rows.any(func(r: Dictionary) -> bool: return r.clip >= 0 and clips[r.clip].voice == voice):
			out[by_voice[voice]] = voice
	return out
