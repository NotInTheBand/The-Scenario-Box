extends RefCounted
## Short soft tones for what a player shouldn't miss while looking elsewhere: a goal, or a question that waits.
## They are worked out here, once for each kind, so no recording comes with the mod.

const RATE := 16000
## kind -> [begins after so many seconds, how high in hertz, how loud]. Upwards is good news, downwards isn't.
const NOTES := {
	"new": [[0.0, 587.33, 0.8], [0.14, 880.0, 1.0]],
	"done": [[0.0, 523.25, 0.8], [0.11, 659.26, 0.8], [0.22, 783.99, 1.0]],
	"failed": [[0.0, 392.0, 1.0], [0.18, 293.66, 1.0]],
	"ask": [[0.0, 783.99, 0.9], [0.2, 783.99, 0.9]],
}
const LONG := 0.5            # seconds that a note rings
const LOUDEST := 0.3         # of what a sound can hold

var _made := {}


## The sound for `kind`, or null for one that has none.
func of(kind: String) -> AudioStreamWAV:
	if not _made.has(kind) and NOTES.has(kind):
		_made[kind] = _make(NOTES[kind])
	return _made.get(kind)


static func _make(notes: Array) -> AudioStreamWAV:
	var ring := int(LONG * RATE)
	var all := PackedFloat32Array()
	all.resize(int(notes[-1][0] * RATE) + ring)
	for note: Array in notes:
		var from := int(note[0] * RATE)
		var turn := TAU * float(note[1]) / RATE
		var loud: float = note[2]
		for i in ring:
			# A bell: quick to come, slow to go, with a little of the octave that fades first.
			var left := 1.0 - float(i) / ring
			var body := minf(i / 80.0, 1.0) * left * left * left * loud
			all[from + i] += body * (sin(turn * i) + 0.25 * left * sin(2.0 * turn * i))
	var most := 0.01
	for x in all:
		most = maxf(most, absf(x))
	var bytes := PackedByteArray()
	bytes.resize(all.size() * 2)
	for i in all.size():
		bytes.encode_s16(i * 2, int(all[i] / most * LOUDEST * 32767.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	return made
