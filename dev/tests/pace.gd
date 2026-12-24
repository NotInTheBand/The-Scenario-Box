extends RefCounted
## How fast this computer is, so that a speed test means the same on every one of them. The same work each time, with what
## our scripts do most: calls, dictionaries, lists and text.

const USUAL := 44.0       # milliseconds on the computer the limits were measured on (a cloud server, December 2026)


## 1 on that computer, 2 on one that takes twice as long. The best of five, because the computer has other things to do as well.
static func slowness() -> float:
	var best := INF
	for i in 5:
		var from := Time.get_ticks_usec()
		_work()
		best = minf(best, (Time.get_ticks_usec() - from) / 1000.0)
	return best / USUAL


static func _work() -> int:
	var things := {}
	var sum := 0
	for i in 40000:
		var n := "g%d" % (i % 400)
		if not things.has(n):
			things[n] = {"men": i % 10, "places": []}
		var thing: Dictionary = things[n]
		if _is_big(thing):
			thing.places.append(i)
			sum += thing.places.size()
		thing.men = (int(thing.men) + 3) % 11
	return sum


static func _is_big(thing: Dictionary) -> bool:
	return thing.get("men", 0) > 5 and thing.places is Array
