extends RefCounted
## Works out how a recording can be evened out: where its silence ends and begins, and how much louder or softer it has to be to
## fit the others. Knows neither window nor game, and changes no file: what comes out is an entry of "clips" in pack.json.

const STEP := 0.01                  # seconds between two looks at the loudness
const WANTED := -20.0               # dB, how loud a voice is on average while it speaks
const PEAK := -1.0                  # dB, nothing gets louder than this
const LEAST := -24.0
const MOST := 12.0
const BEFORE := 0.06                # seconds of silence that stay in front of the first word
const AFTER := 0.18                 # and behind the last, where a word dies away
const AT_AN_END := 15               # steps that tell how quiet it is there
const TOO_SOFT := 3.5               # dB below the others that somebody notices
const APART := 6.0                  # dB, so much softer all tracks may get for the sake of one
const WORTH_IT := 0.12              # shorter silence stays
const FADES_AWAY := 0.05            # seconds that stay behind the end of a sound with a kind
const SHORTEST := 0.12              # and so much of it always stays


## An entry for this recording: {"gain", "from", "to"}, each only if it changes something. `about` has "levels",
## "peak" and "peaks" from `loudness_over_time` in media.gd with STEP. Only what stays counts for how loud it gets: the click of
## the button before the first word is cut off, so it may not keep the voice soft.
static func evened(about: Dictionary, seconds: float) -> Dictionary:
	var out := {}
	var part := speech(about.levels, seconds)
	var stays := within(about, part.x, part.y)
	if part.x > 0.0:
		out["from"] = snappedf(part.x, 0.01)
	if part.y < seconds:
		out["to"] = snappedf(part.y, 0.01)
	var gain := gain_for(stays.levels, stays.peak)
	if absf(gain) >= 1.0:
		out["gain"] = gain
	return out


## The same for a sound with a kind, such as a step or a shot: it begins at once, because it belongs to something that happens now,
## and is about as loud as all others of its kind. `level` stands in words.json under `sound_kinds`. `loops`: one that goes on without
## a gap keeps its ends.
static func standard(about: Dictionary, seconds: float, level: float, loops := false) -> Dictionary:
	var out := {}
	var part := Vector2(0.0, seconds) if loops else sounding(about.levels, seconds)
	var stays := within(about, part.x, part.y)
	if part.x > 0.0:
		out["from"] = snappedf(part.x, 0.01)
	if seconds - part.y > 0.005:                  # a Vector2 rounds a little
		out["to"] = snappedf(part.y, 0.01)
	var gain := gain_for(stays.levels, stays.peak, level)
	if absf(gain) >= 1.0:
		out["gain"] = gain
	return out


## From where to where there is something to hear, in seconds, however short it is. Everything if it is silent.
static func sounding(levels: PackedFloat32Array, seconds: float) -> Vector2:
	var loudest: float = Array(levels).max() if not levels.is_empty() else -80.0
	if loudest <= -60.0:
		return Vector2(0.0, seconds)
	var line := maxf(loudest - 40.0, -60.0)
	var first := 0
	while levels[first] < line:
		first += 1
	var last := levels.size() - 1
	while levels[last] < line:
		last -= 1
	var from := maxf(0.0, (first - 1) * STEP)
	var to := minf(seconds, (last + 1) * STEP + FADES_AWAY)
	if to - from < SHORTEST:                      # pack.json allows no less
		to = minf(seconds, from + SHORTEST)
		from = maxf(0.0, to - SHORTEST)
	return Vector2(from if from >= 0.02 else 0.0, to if seconds - to >= WORTH_IT else seconds)


## Which sounds of a scenario have a kind: file -> {"kind", "level", "loops"}. One that two entries use goes by the first, and has
## "also" if the other kind differs.
static func with_kind(sounds: Variant, kinds: Dictionary) -> Dictionary:
	var out := {}
	for n in sounds if sounds is Dictionary else {}:
		var e: Variant = sounds[n]
		var kind: Variant = kinds.get(e.get("kind")) if e is Dictionary and e.get("kind") is String else null
		if not kind is Dictionary:
			continue
		var files: Array = e.files if e.get("files") is Array else [e.get("file")]
		for file in files:
			if file is String and file != "":
				var loops: bool = files.size() == 1 and is_same(e.get("repeat"), true) and not e.has("pause") and not e.has("pause_up_to")
				both(out, {file: {"kind": e.kind, "level": float(kind.level), "loops": loops}})
	return out


## Adds what `more` says of files to `all`, both as from `with_kind`. A file that goes on without a gap anywhere keeps its ends everywhere.
static func both(all: Dictionary, more: Dictionary) -> void:
	for file in more:
		if not all.has(file):
			all[file] = more[file]
			continue
		all[file].loops = all[file].loops or more[file].loops
		if all[file].kind != more[file].kind or more[file].has("also"):
			all[file]["also"] = true


## What is heard of a recording between these two times: {"levels", "peak"}. Without "peaks" the loudest moment of all counts.
static func within(about: Dictionary, from: float, to: float) -> Dictionary:
	var first := maxi(0, floori(from / STEP + 0.001))
	var last := ceili(to / STEP - 0.001)
	var peaks: PackedFloat32Array = about.get("peaks", PackedFloat32Array()).slice(first, last)
	if peaks.is_empty():
		return {"levels": about.levels, "peak": about.peak}
	return {"levels": about.levels.slice(first, last), "peak": Array(peaks).max()}


## Where somebody speaks: from x to y, in seconds. Everything if silence can't be told from the rest.
static func speech(levels: PackedFloat32Array, seconds: float) -> Vector2:
	var all := Vector2(0.0, seconds)
	var line := quiet_below(levels)
	if line <= -80.0:
		return all
	var first := -1
	var last := -1
	for i in levels.size():
		# Three in a row, so that a click of the mouse isn't taken for a word.
		if levels[i] > line and (i + 1 >= levels.size() or levels[i + 1] > line) and (i + 2 >= levels.size() or levels[i + 2] > line):
			if first < 0:
				first = i
			last = mini(i + 3, levels.size())
	if first < 0:
		return all
	var from := maxf(0.0, first * STEP - BEFORE)
	var to := minf(seconds, last * STEP + AFTER)
	return Vector2(from if from >= WORTH_IT else 0.0, to if seconds - to >= WORTH_IT else seconds)


## Below this many dB there is only the room. It follows the recording: 35 dB under its loud moments, but above the noise that is
## there all the time.
static func quiet_below(levels: PackedFloat32Array) -> float:
	if levels.is_empty():
		return -80.0
	var sorted := levels.duplicate()
	sorted.sort()
	var loud := sorted[int((sorted.size() - 1) * 0.95)]
	if loud < -60.0:
		return -80.0
	var room := sorted[int((sorted.size() - 1) * 0.05)]
	# Between words there can be less than before the first: some programs cut a pause out altogether. So the ends count, too, as
	# far as nobody speaks there.
	for end in [levels.slice(0, AT_AN_END), levels.slice(-AT_AN_END)]:
		end.sort()
		if end[end.size() / 2] < loud - 18.0:
			room = maxf(room, end[end.size() / 2])
	return minf(maxf(clampf(loud - 35.0, -60.0, -30.0), room + 6.0), loud - 12.0)


## By how many dB a recording has to change. Pauses don't count, or somebody who speaks slowly would get too loud.
static func gain_for(levels: PackedFloat32Array, peak: float, wanted := WANTED) -> float:
	var now := average(levels)
	if now <= -70.0:
		return 0.0
	return snappedf(clampf(minf(wanted - now, PEAK - peak), LEAST, MOST), 0.5)


## Why a voice stays softer than the others even when it is evened out: "far", it was recorded too softly, "click", something loud
## in it leaves no room, or "" if it is fine.
static func stays_soft(levels: PackedFloat32Array, peak: float) -> String:
	var now := average(levels)
	var gain := gain_for(levels, peak)
	if now <= -70.0 or WANTED - now - gain < TOO_SOFT:
		return ""
	return "far" if gain >= MOST else "click"


## By how many dB each of several pieces has to change so that all are about as loud as their middle, or a little less if one of
## them would crackle there. One that is very soft with a single loud moment stays softer, or it would take all others down with it. `all`: [{"levels", "peak"}]. What is silent, or changes by less than anybody hears, gets 0.
static func alike(all: Array) -> Array:
	var loud := all.map(func(x: Dictionary) -> float: return average(x.levels))
	var heard := range(all.size()).filter(func(i: int) -> bool: return loud[i] > -70.0)
	var wanted := 0.0
	for i: int in heard:
		wanted += loud[i] / heard.size()
	var least := wanted - APART
	for i: int in heard:
		wanted = minf(wanted, loud[i] + PEAK - minf(all[i].peak, PEAK))
	wanted = maxf(wanted, least)
	return range(all.size()).map(func(i: int) -> float:
		var gain := snappedf(clampf(minf(wanted - loud[i], maxf(0.0, PEAK - all[i].peak)), LEAST, MOST), 0.5) if i in heard else 0.0
		return gain if absf(gain) >= 1.0 else 0.0)


## How loud it is while there is something to hear, in dB.
static func average(levels: PackedFloat32Array) -> float:
	var line := -70.0
	var now := -80.0
	for round_ in 2:
		var sum := 0.0
		var count := 0
		for level in levels:
			if level > line:
				sum += pow(10.0, level / 10.0)
				count += 1
		if count == 0:
			return now
		now = 10.0 * log(sum / count) / log(10.0)
		line = now - 10.0
	return now
