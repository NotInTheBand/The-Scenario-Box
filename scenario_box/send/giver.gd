extends RefCounted
## The host's side. It offers one parcel, and sends only what a player asks for: at a set pace, never more than
## `WINDOW` ahead of what has arrived, and nothing but files of the parcel.
## The owner of this object calls `offer` only for players in our own lobby whom the game has let in.

const LOBBY_EACH := 200 * 1024       # bytes a second for one player. Steam sends at most 256 KB/s to each
const LOBBY_ALL := 600 * 1024        # and for all of them
const BATTLE_ALL := 32 * 1024        # while a battle runs
const WINDOW := 128 * 1024
const WINDOW_BATTLE := 32 * 1024
const OFFER_AGAIN := 20.0           # seconds without any answer until the offer is sent once more. A connection that broke off may have lost it
const MOST_TIMES := 3                # how often a player may fetch the whole parcel

var letters
var post: Callable                   # (to: int, bytes) -> bool. False: Steam didn't take it, try again later
var bytes_of_file: Callable          # (path) -> PackedByteArray
var parcel := {}
var in_battle := false               # not used for now: our connection is closed during a match (online/room.gd)
var guests := {}                     # id -> see offer()

var _tokens := 0.0
var _turn := 0
var _open := {}                      # path -> bytes, the files being sent now


func setup(new_parcel: Dictionary) -> void:      # also when the host picks another scenario or saves a change
	parcel = new_parcel
	_open = {}
	for id in guests.keys():
		offer(id)


func offer(id: int) -> void:
	guests[id] = {"ask": 0, "queue": [], "at": 0, "sent": 0, "got": 0, "asked": 0, "fetched": 0, "tokens": 0.0, "state": "offered", "told": false, "quiet": 0.0}


func leave(id: int) -> void:
	guests.erase(id)


func hear(from: int, bytes: PackedByteArray) -> void:
	if guests.has(from):
		take(from, letters.read(bytes))


## The same for a message that was read already.
func take(from: int, d: Dictionary) -> void:
	if not guests.has(from):
		return
	var g: Dictionary = guests[from]
	if not d.get("print") is String or d.print != parcel.print:           # about a parcel that isn't offered any more, or nonsense
		return
	match d.get("m"):
		"want":
			_want(g, d)
		"got":
			var n = d.get("bytes")
			var ask = d.get("ask")
			if (n is float or n is int) and (ask is float or ask is int) and ask == g.ask and n > g.got and n <= g.sent:
				g.got = int(n)
		"state":
			if d.get("state") in ["asked", "no", "getting", "checking", "ready", "refused"]:
				g.state = d.state


## Share of what this player asked for that has arrived.
func share(id: int) -> float:
	var g: Dictionary = guests.get(id, {})
	return float(g.got) / g.asked if not g.is_empty() and g.asked > 0 else 0.0


func tick(seconds: float) -> void:
	var all := BATTLE_ALL if in_battle else LOBBY_ALL
	_tokens = minf(_tokens + all * seconds, all * 0.25)
	var ids := guests.keys()
	for id in ids:
		var g: Dictionary = guests[id]
		if not g.told:
			g.told = post.call(id, letters.text({"m": "offer", "print": parcel.print, "parcel": parcel}))
			g.quiet = 0.0
		elif g.state == "offered":
			g.quiet += seconds
			g.told = g.quiet < OFFER_AGAIN
		g.tokens = minf(g.tokens + LOBBY_EACH * seconds, LOBBY_EACH * 0.25)
	# Round and round, one piece each, so that nobody waits for somebody else's large file.
	var idle := 0
	while not ids.is_empty() and idle < ids.size() and _tokens > 0.0:
		_turn = (_turn + 1) % ids.size()
		idle = 0 if _send_piece(ids[_turn]) else idle + 1


func _want(g: Dictionary, d: Dictionary) -> void:
	var files = d.get("files")
	var ask = d.get("ask")
	if not (ask is float or ask is int) or ask != int(ask) or ask < 1 or ask > 255 or not files is Array or files.size() > parcel.files.size():
		return
	var queue := []
	var sum := 0
	for i in files:
		if not (i is float or i is int) or i != int(i) or i < 0 or i >= parcel.files.size() or int(i) in queue:
			return
		queue.append(int(i))
		sum += int(parcel.files[int(i)][1])
	var whole := 0
	for f in parcel.files:
		whole += int(f[1])
	if g.fetched + sum > whole * MOST_TIMES:
		return
	# A new request replaces the old one, and counting begins anew.
	g.ask = int(ask)
	g.queue = queue
	g.at = 0
	g.sent = 0
	g.got = 0
	g.asked = sum
	g.fetched += sum
	if g.state != "ready":
		g.state = "getting"


func _send_piece(id: int) -> bool:
	var g: Dictionary = guests[id]
	if g.queue.is_empty() or g.tokens <= 0.0 or g.sent - g.got >= (WINDOW_BATTLE if in_battle else WINDOW):
		return false
	var i: int = g.queue[0]
	var f: Array = parcel.files[i]
	if in_battle and f[0].get_extension() != "json":     # voices and pictures wait until the battle is over
		return false
	if not _open.has(f[0]):
		if _open.size() >= 8:
			_open.erase(_open.keys()[0])
		_open[f[0]] = bytes_of_file.call(f[0])
	var b: PackedByteArray = _open[f[0]]
	if b.size() != int(f[1]):                            # changed on the disk since the parcel was made
		g.queue = []
		return false
	var part: PackedByteArray = b.slice(g.at, g.at + letters.PIECE_BYTES)
	if not post.call(id, letters.piece(g.ask, i, g.at, part)):
		return false
	g.at += part.size()
	g.sent += part.size()
	g.tokens -= part.size()
	_tokens -= part.size()
	if g.at >= b.size():
		g.queue.pop_front()
		g.at = 0
	return true
