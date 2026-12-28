extends RefCounted
## Whoever talks in noises, through Radio, which makes them with the same noises.gd as we have. Same functions as there.

var radio: RefCounted                # game/radio.gd


## The noises of one line, as every player in by_radio/ wants a sound.
class OurNoises:
	var text := ""
	var how := {}

	func of(there: RefCounted, _at_once := false) -> RefCounted:
		return there.noises(text, how)

	func seconds() -> float:
		return how.get("seconds", 0.0)


func line(text: String, voice: Dictionary, seconds: float, by := "near") -> RefCounted:
	var made := OurNoises.new()
	made.text = text
	made.how = {"kind": voice.kind, "pitch": voice.pitch, "by": by}
	if is_finite(seconds) and seconds > 0.0:
		made.how["seconds"] = seconds
	return made


func prepare(voice: Dictionary, by := "near") -> void:
	var there: RefCounted = radio.now() if radio != null else null
	if there != null:
		there.prepare_noises({"kind": voice.kind, "pitch": voice.pitch, "by": by})


## Radio makes them by itself.
func make_some() -> bool:
	return false
