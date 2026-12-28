extends RefCounted
## Our own tones, through Radio, which has the same ones.

var radio: RefCounted                # game/radio.gd


class OurTone:
	var kind := ""


func of(kind: String) -> RefCounted:
	var made := OurTone.new()
	made.kind = kind
	return made
