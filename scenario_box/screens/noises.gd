extends RefCounted
## Talking as in an old game: a short noise for each syllable, while the text types itself. All of it is worked out here, so no
## recording comes with the mod. The noises of a line become one sound, which is played like a recording. So the rhythm stays
## right however slowly the game draws, and a pause stops them like a voice.
##
## It knows no scenario. Which lines have noises is decided in format/reader.gd (`talking_of`).

const RATE := 22050
const LETTER := 0.032         # seconds from one letter to the next, when nothing is in a hurry
const COMMA := 0.13           # and this much longer behind one of these
const STOP := 0.3
const REST := 0.35            # seconds at the end of a line in which all of it stands there, at the least
const BREATH := 0.3           # silence behind the last noise, before somebody else begins
const LOUDEST := 0.7          # of what a sound can hold
const EVEN := 0.17            # how loud each noise is on the whole
const MOST_KEPT := 600        # noises that are kept, about 4 KB each
const AT_ONCE := 1500         # microseconds in a frame for making noises before they are needed

## The noises. `high`: hertz at a pitch of 100. `long`: seconds. `moves`: how far the melody goes, in percent. `mouths`: how many different vowels it has.
## `loud`: against the others, because an ear hears breath louder than a short knock.
const KINDS := {
	"blip": {"high": 392.0, "long": 0.05, "moves": 100, "mouths": 1},
	"soft": {"high": 294.0, "long": 0.08, "moves": 100, "mouths": 2},
	"mumble": {"high": 122.0, "long": 0.1, "moves": 80, "mouths": 5, "size": 1.0},
	"gruff": {"high": 78.0, "long": 0.115, "moves": 60, "mouths": 5, "size": 0.86, "loud": 1.15},
	"squeak": {"high": 400.0, "long": 0.065, "moves": 120, "mouths": 5, "size": 1.5},
	"robot": {"high": 110.0, "long": 0.085, "moves": 0, "mouths": 5, "size": 1.0},
	"teletype": {"high": 1900.0, "long": 0.04, "moves": 0, "mouths": 4, "loud": 2.5},
	"whisper": {"high": 122.0, "long": 0.11, "moves": 0, "mouths": 5, "size": 1.1, "loud": 0.7},
}
## For people without one of their own.
const USUAL := ["mumble", "soft", "gruff", "blip"]
const PITCHES := [76, 92, 108, 124]
const ALIKE := 12             # percent of pitch, a guess: less than about two half notes
const MELODY := [-5, -3, -1, 0, 2, 4, 7]      # half notes from the middle, which is the fourth
const MIDDLE := 3
## Where a mouth resounds for a, e, i, o, u, in hertz.
const MOUTHS := [[750.0, 1200.0], [500.0, 1800.0], [300.0, 2200.0], [480.0, 880.0], [330.0, 750.0]]
const VOWELS := {
	"a": "aàáâãäåāăąæаяαά", "e": "eèéêëēėęěеэєεέη", "i": "iìíîïīįıyýÿиыіїιίυ", "o": "oòóôõöøōőœоёοόωώ", "u": "uùúûüūůűųую",
}

var _made := {}               # [kind, pitch, mouth, note, radio] -> the bytes of it
var _to_make := []            # such keys, for when there is time
var _mouth_of := {}           # letter -> which vowel


func _init() -> void:
	for i in 5:
		for letter in VOWELS.values()[i]:
			_mouth_of[letter] = i


## How somebody sounds: {"kind", "pitch"}. `person` is their entry, `who` their short name. Without a choice of the maker's
## it is worked out from that name alone, so that it is the same each time and on every computer. See `voices_of` for several.
static func voice_of(person: Dictionary, who: String) -> Dictionary:
	var by_chance := absi(who.hash())
	var kind: Variant = person.get("noise")
	var pitch: Variant = person.get("noise_pitch")
	var chosen: bool = kind is String and KINDS.has(kind)
	return {"kind": kind if chosen else USUAL[by_chance % USUAL.size()],
		"pitch": clampi(int(pitch), 50, 200) if pitch is float or pitch is int else PITCHES[by_chance / 7 % PITCHES.size()]}


## The same for everybody: short name -> {"kind", "pitch"}. Nobody sounds like somebody before them as long as there is another
## way, first by the kind and then by the pitch. `shared`: whom the pack has for all its missions. They come first, so that they
## sound the same in each. `talks` of the mission: whoever speaks there goes before those who don't.
static func voices_of(people: Dictionary, shared: Array, talks: Variant) -> Dictionary:
	var speak := {}
	for talk in talks.values() if talks is Dictionary else []:
		for line in talk.lines if talk is Dictionary and talk.get("lines") is Array else []:
			if line is Dictionary and line.get("who") is String:
				speak[line.who] = true
	var out := {}
	var taken := {}                   # kind -> the pitches that are in use
	for group in 3:
		var some := people.keys().filter(func(who: Variant) -> bool: return who is String and people[who] is Dictionary and group == (0 if who in shared else 1 if speak.has(who) else 2))
		# By name, because a file can have them in another order. Those for whom the maker chose something go first.
		some.sort_custom(func(a: String, b: String) -> bool:
			var free := [_free(people[a]), _free(people[b])]
			return free[0] < free[1] if free[0] != free[1] else a < b)
		for who: String in some:
			out[who] = _another(people[who], voice_of(people[who], who), taken)
			if not taken.has(out[who].kind):
				taken[out[who].kind] = []
			taken[out[who].kind].append(out[who].pitch)
	return out


# How much of somebody's noises the maker has left open: 0 to 2.
static func _free(person: Dictionary) -> int:
	return int(not (person.get("noise") is String and KINDS.has(person.noise))) + int(not (person.get("noise_pitch") is float or person.get("noise_pitch") is int))


# `voice`, or what is next to it and isn't taken. The maker's choice stays.
static func _another(person: Dictionary, voice: Dictionary, taken: Dictionary) -> Dictionary:
	var kind: String = voice.kind
	if not (person.get("noise") is String and KINDS.has(person.noise)):
		for i in USUAL.size():
			var other: String = USUAL[(USUAL.find(voice.kind) + i) % USUAL.size()]
			if taken.get(other, []).size() < taken.get(kind, []).size():
				kind = other
	var pitch: int = voice.pitch
	if not (person.get("noise_pitch") is float or person.get("noise_pitch") is int):
		var most := -1
		for i in PITCHES.size():
			var other: int = PITCHES[(PITCHES.find(voice.pitch) + i) % PITCHES.size()]
			var apart: int = mini(ALIKE, taken.get(kind, []).reduce(func(least: int, one: int) -> int: return mini(least, absi(one - other)), ALIKE))
			if apart > most:
				most = apart
				pitch = other
	return {"kind": kind, "pitch": pitch}


## When each letter of `text` appears, in seconds from the beginning of the line, which stays for `seconds` in all.
static func times(text: String, seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(text.length())
	var at := 0.0
	for i in text.length():
		out[i] = at
		var next := text[i + 1] if i + 1 < text.length() else ""
		at += LETTER * _takes(text.unicode_at(i))
		# Of several in a row, such as "...", only the last one counts.
		if next in [" ", "\n"] or text[i] in "。！？、，":
			at += STOP if text[i] in ".!?…:。！？" else COMMA if text[i] in ",;–—、，" else 0.0
	var most := maxf(seconds - REST, seconds * 0.6)
	if at > most and most > 0.0:
		for i in out.size():
			out[i] *= most / at
	return out


## One sound with the noises of the whole line, or null for a text without a letter. `by`: radio, near, shout, thought.
func line(text: String, voice: Dictionary, seconds: float, by := "near") -> AudioStreamWAV:
	var kind: Dictionary = KINDS[voice.kind]
	var bytes := PackedByteArray()
	for noise in _noises(text, times(text, seconds), kind.long + 0.008, voice.kind == "teletype"):
		var note := _note_of(kind, noise.note, by)
		var from := int(noise.at * RATE) * 2
		if from > bytes.size():
			bytes.resize(from)
		bytes.append_array(_noise(voice.kind, voice.pitch, noise.mouth % int(kind.mouths), note, by == "radio"))
	if bytes.is_empty():
		return null
	bytes.resize(bytes.size() + int(BREATH * RATE) * 2)
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made


## This voice will be needed soon. Its noises are then made bit by bit in `make_some`, so that no picture has to wait for them.
func prepare(voice: Dictionary, by := "near") -> void:
	var kind: Dictionary = KINDS[voice.kind]
	var notes := {}
	for note in MELODY.size():
		notes[_note_of(kind, note, by)] = true
	for note in notes:
		for mouth in int(kind.mouths):
			var key := [voice.kind, voice.pitch, mouth, note, by == "radio"]
			if not _made.has(key) and not key in _to_make and _made.size() + _to_make.size() < MOST_KEPT:
				_to_make.append(key)


## Once in a frame. False if there is nothing left to do.
func make_some() -> bool:
	var from := Time.get_ticks_usec()
	while not _to_make.is_empty() and Time.get_ticks_usec() - from < AT_ONCE:
		_noise.callv(_to_make.pop_front())
	return not _to_make.is_empty()


# What is left of the melody for this kind. Whoever shouts is one note higher.
static func _note_of(kind: Dictionary, note: int, by: String) -> int:
	return clampi(roundi(MIDDLE + (note - MIDDLE) * kind.moves / 100.0) + (1 if by == "shout" and kind.moves > 0 else 0), 0, MELODY.size() - 1)


# Where in the text there is a noise: [{"at", "mouth", "note"}]. Never two nearer than `apart`, because each needs its room.
func _noises(text: String, when: PackedFloat32Array, apart: float, each_letter: bool) -> Array:
	var out := []
	var small := text.to_lower()
	if small.length() != text.length():
		small = text                    # a few letters become two
	var in_word := 0
	var last_vowel := false
	var sentence := 0                 # the first noise of this sentence
	for i in small.length():
		var letter := small[i]
		var code := small.unicode_at(i)
		if letter in ".!?…。！？" and out.size() > sentence:
			_end_sentence(out, sentence, letter)
			sentence = out.size()
		if not _is_letter(letter, code):
			in_word = 0
			last_vowel = false
			continue
		in_word += 1
		var vowel: bool = _mouth_of.has(letter)
		var sounds := each_letter or in_word == 1 or vowel and not last_vowel or _is_sign(code) or _is_digit(code) or in_word % 3 == 1 and not _knows_vowels(code)
		last_vowel = vowel
		if not sounds or not out.is_empty() and when[i] < out[-1].at + apart:
			continue
		# The mouth is that of the vowel which comes, so "to" and "ti" differ.
		var mouth: int = code % 5
		for k in range(i, mini(i + 4, small.length())):
			if _mouth_of.has(small[k]):
				mouth = _mouth_of[small[k]]
				break
		out.append({"at": when[i], "mouth": mouth, "note": 2 + (code * 7 + i) % 3})
	return out


# A question goes up at its end, everything else goes down, and a cry begins higher.
static func _end_sentence(all: Array, from: int, sign_: String) -> void:
	var up := sign_ in "?？"
	for k in range(maxi(from, all.size() - 3), all.size()):
		var near := 3 - (all.size() - 1 - k)
		all[k].note = clampi(MIDDLE + near if up else MIDDLE + 1 - near, 0, MELODY.size() - 1)
	if sign_ in "!！":
		all[from].note = MELODY.size() - 2


static func _is_letter(letter: String, code: int) -> bool:
	return code > 0x2E7F and code < 0xFF00 or letter.to_upper() != letter or letter >= "0" and letter <= "9" or code >= 0x590 and code < 0x2000


# How many letters' time it takes to say this one, so that each sign and each digit has a noise of its own.
static func _takes(code: int) -> float:
	return 3.5 if _is_sign(code) else 3.0 if _is_digit(code) else 1.0


static func _is_digit(code: int) -> bool:
	return code >= 48 and code <= 57


# One that stands for a whole syllable or word, as in Chinese, Japanese and Korean.
static func _is_sign(code: int) -> bool:
	return code >= 0x3040 and code <= 0xD7FF


static func _knows_vowels(code: int) -> bool:
	return code < 0x530


# --- One noise -----------------------------------------------------------------------------------

func _noise(kind: String, pitch: int, mouth: int, note: int, radio: bool) -> PackedByteArray:
	var key := [kind, pitch, mouth, note, radio]
	if not _made.has(key):
		if _made.size() >= MOST_KEPT:
			_made.clear()
		var shape := _shape(kind, pitch / 100.0 * pow(2.0, MELODY[note] / 12.0), mouth)
		if radio:
			_through_radio(shape)
		_made[key] = _bytes_of(shape, KINDS[kind].get("loud", 1.0))
	return _made[key]


# `high`: how many times as high as usual.
static func _shape(kind: String, high: float, mouth: int) -> PackedFloat32Array:
	var about: Dictionary = KINDS[kind]
	var out := PackedFloat32Array()
	var many := int(about.long * RATE)
	out.resize(many)
	var hertz: float = about.high * high
	if kind == "blip" or kind == "soft":
		_bell(out, hertz * (1.0 if mouth == 0 else 1.06), kind == "blip")
		return out
	# Noise is the same each time, so that everybody hears the same.
	var chance := RandomNumberGenerator.new()
	chance.seed = 7 + mouth
	if kind == "teletype":
		_click(out, hertz * high * (1.0 + 0.07 * mouth), chance)
		return out
	_say(out, kind, hertz, mouth, about.size * pow(high, 0.25), chance)
	return out


static func _bell(out: PackedFloat32Array, hertz: float, square: bool) -> void:
	var step := hertz / RATE
	var turn := 0.0
	for i in out.size():
		var left := 1.0 - float(i) / out.size()
		turn = fmod(turn + step, 1.0)
		var wave := (1.0 if turn < 0.5 else -1.0) if square else sin(TAU * turn) + 0.3 * left * sin(2.0 * TAU * turn)
		out[i] = wave * minf(i / 60.0, 1.0) * (minf(left * 3.0, 1.0) if square else left * left)


# A key that strikes paper: a knock, and iron that rings shortly.
static func _click(out: PackedFloat32Array, hertz: float, chance: RandomNumberGenerator) -> void:
	for i in out.size():
		var time := float(i) / RATE
		out[i] = minf(i / 8.0, 1.0) * (chance.randf_range(-1.0, 1.0) * exp(-time * 420.0) + 0.45 * sin(TAU * hertz * time) * exp(-time * 170.0) + 0.7 * sin(TAU * 190.0 * time) * exp(-time * 120.0))
	_fade_out(out)


# Like a throat and a mouth: something that buzzes or blows, and two places where it resounds.
static func _say(out: PackedFloat32Array, kind: String, hertz: float, mouth: int, size: float, chance: RandomNumberGenerator) -> void:
	var step := hertz / RATE
	var turn := 0.0
	var one := _ring(MOUTHS[mouth][0] * size, 90.0)
	var two := _ring(MOUTHS[mouth][1] * size, 130.0)
	var a1 := 0.0
	var a2 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var before := 0.0
	var beat := 0
	var many := out.size()
	for i in many:
		var part := float(i) / many
		var source := 0.0
		if kind == "whisper":
			source = chance.randf_range(-0.5, 0.5)
		else:
			# A voice slides down a little within each syllable. A machine doesn't.
			turn += step * (1.06 - 0.12 * part if kind != "robot" else 1.0)
			if turn >= 1.0:
				turn -= 1.0
				beat += 1
			if kind == "robot":
				source = 0.5 if turn < 0.3 else -0.2
			else:
				source = (1.0 - turn * 2.5 if turn < 0.4 else 0.0) - 0.2
				if kind == "gruff":
					source = source * (1.0 if beat % 2 == 0 else 0.55) + chance.randf_range(-0.12, 0.12)
		# What is high in it carries the vowel, so it counts more.
		var sharp := source - 0.85 * before
		before = source
		var a := one[0] * sharp + one[1] * a1 - one[2] * a2
		a2 = a1
		a1 = a
		var b := two[0] * sharp + two[1] * b1 - two[2] * b2
		b2 = b1
		b1 = b
		out[i] = (a + 0.6 * b + 0.12 * source) * minf(part * 9.0, 1.0) * minf((1.0 - part) * 2.6, 1.0)
	if kind == "robot":
		for i in many:
			out[i] *= 0.65 + 0.35 * signf(sin(TAU * 55.0 * i / RATE))
	_fade_out(out)


# What makes `hertz` ring, `wide` hertz around it: how much goes in, and how much of the last two stays.
static func _ring(hertz: float, wide: float) -> Array[float]:
	var stays := exp(-PI * wide / RATE)
	return [1.0 - stays, 2.0 * stays * cos(TAU * minf(hertz, RATE * 0.45) / RATE), stays * stays]


# Neither the deep nor the high, and a little too loud for the set.
static func _through_radio(out: PackedFloat32Array) -> void:
	var most := 0.0001
	for x in out:
		most = maxf(most, absf(x))
	var deep := 0.0
	var high := 0.0
	for i in out.size():
		var x := out[i] / most * 3.0
		deep += 0.13 * (x - deep)
		high += 0.6 * (clampf(x - deep, -1.0, 1.0) - high)
		out[i] = high
	_fade_out(out)


# Without this, the sudden end of a noise can be heard as a crack.
static func _fade_out(out: PackedFloat32Array) -> void:
	var many := mini(110, out.size())
	for i in many:
		out[out.size() - 1 - i] *= float(i) / many


# All as loud as each other, whatever they are made of.
static func _bytes_of(all: PackedFloat32Array, loud: float) -> PackedByteArray:
	var most := 0.0001
	var sum := 0.0
	for x in all:
		most = maxf(most, absf(x))
		sum += x * x
	var by := minf(EVEN * loud / maxf(sqrt(sum / all.size()), 0.0001), LOUDEST / most) * 32767.0
	var bytes := PackedByteArray()
	bytes.resize(all.size() * 2)
	for i in all.size():
		bytes.encode_s16(i * 2, int(all[i] * by))
	return bytes
