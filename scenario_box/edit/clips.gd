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


## An entry for this recording: {"gain", "from", "to"}, each only if it changes something. `levels` comes from
## `loudness_over_time` in media.gd with STEP, `peak` is the loudest moment in dB.
static func evened(levels: PackedFloat32Array, peak: float, seconds: float) -> Dictionary:
	var out := {}
	var part := speech(levels, seconds)
	if part.x > 0.0:
		out["from"] = snappedf(part.x, 0.01)
	if part.y < seconds:
		out["to"] = snappedf(part.y, 0.01)
	var gain := gain_for(levels, peak)
	if absf(gain) >= 1.0:
		out["gain"] = gain
	return out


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
static func gain_for(levels: PackedFloat32Array, peak: float) -> float:
	var now := average(levels)
	if now <= -70.0:
		return 0.0
	return snappedf(clampf(minf(WANTED - now, PEAK - peak), LEAST, MOST), 0.5)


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
