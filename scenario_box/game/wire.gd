extends RefCounted
## The game's own connection of a match, for messages of mods that play along. The only file that knows it. A message goes as one
## more kind of the game's own packets, straight to one computer. The game gives such packets to whoever has asked for that
## kind and leaves out what nobody has asked for, so nothing changes for anybody else.
## Only while a match of ours runs. `close` puts everything back.

const KIND := 101                    # for mods. The game's own kinds end far below it. From 128 on a number means something else
const WAY := 102                     # between windows and battle (online/way_battle.gd)
const HOST := 1                      # the host's number in every match
const NEEDS := {"core/net.gd": ["session", "handlers", "send", "clients", "is_host", "is_client", "stage"], "core/net_game.gd": ["id_of", "obj"], "vehicles/vehicle.gd": []}

const LINK := {"core/net_link_room.gd": ["on", "rate", "_book"]}      # not in NEEDS: without it only `waits` can't tell

var kind := KIND                     # each user of this file has another one
var field                            # field.gd, for the game's scripts
var _heard: Callable                 # (peer, bytes)
var _link = null                     # what counts it, or false
var _on: Object                      # the session that has our function


func missing() -> Array:
	var out: Array = field.missing(NEEDS, {}, [])
	if out.is_empty():                   # lists aren't among the names that `missing` looks through
		var lists: Dictionary = field.script("core/net.gd").get_script_constant_map()
		if not lists.get("Msg") is Dictionary or not lists.get("Stage") is Dictionary or not lists.Stage.has("LIVE"):
			out.append("core/net.gd: Msg, Stage.LIVE")
	return out


## "" or why it can't be used here.
func open(heard: Callable) -> String:
	close()
	var lost := missing()
	if not lost.is_empty():
		return "This version of the game lacks " + ", ".join(lost)
	var net: GDScript = field.script("core/net.gd")
	var s = net.session
	if not is_instance_valid(s) or not (net.is_host() or net.is_client()):
		return "There is no match."
	if kind in net.get_script_constant_map().Msg.values() or s.handlers.has(kind):
		return "Something else uses our kind of message."
	_heard = heard
	_on = s
	s.handlers[kind] = _came
	return ""


func is_open() -> bool:
	return is_instance_valid(_on) and field.script("core/net.gd").session == _on


func close() -> void:
	if is_instance_valid(_on) and _on.handlers.get(kind) == _came:
		_on.handlers.erase(kind)
	_on = null
	_heard = Callable()


## Who is in the match now: number in the match -> Steam number. For a guest only the host is, with 0.
func peers() -> Dictionary:
	if not is_open():
		return {}
	var net: GDScript = field.script("core/net.gd")
	var live: int = net.get_script_constant_map().Stage.LIVE
	if net.is_client():
		return {HOST: 0} if _on.stage == live else {}
	var out := {}
	for peer in _on.clients if net.is_host() else {}:
		if _on.clients[peer].get("stage") == live:
			out[int(peer)] = int(_on.clients[peer].get("steam_id", 0))
	return out


## `sure`: certain and in order. Otherwise it may be lost, and an older one never comes after a newer one.
func send(peer: int, bytes: PackedByteArray, sure: bool) -> void:
	if not is_open():
		return
	var b := StreamPeerBuffer.new()
	b.put_u8(kind)
	b.put_data(bytes)
	_on.send(b, peer, not sure)


## How many seconds of data wait for this player on the host, by the game's own count. It is only read here. Less than 0: it can't be
## told, as in older versions of the game, without Steam, or before anything was sent. It knows what the game allows itself for each
## player, not how quick the host's home line is.
func waits(peer: int) -> float:
	if not is_open():
		return -1.0
	if _link == null:
		_link = field.script("core/net_link_room.gd") if field.missing(LINK, {}, []).is_empty() else false
	if not _link or not (_link.on is bool and _link.on) or not _link._book is Dictionary or not (_link.rate is int or _link.rate is float) or _link.rate <= 0:
		return -1.0
	var row = _link._book.get(peer)
	if not row is Array or row.size() < 2 or not (row[0] is int or row[0] is float) or not (row[1] is int or row[1] is float):
		return -1.0
	return maxf(float(row[0]) / _link.rate - maxf(Time.get_ticks_msec() - row[1], 0.0) / 1000.0, 0.0)


## The number that a man or vehicle has on every computer of the match, 0 if it has none.
func number_of(unit) -> int:
	var net = _game_of_match()
	return int(net.id_of(unit)) if net != null and is_instance_valid(unit) else 0


## The man or vehicle with this number, or null. On a guest's computer it can come a little later than its number.
func unit(number: int) -> Object:
	var net = _game_of_match()
	var it = net.obj(number) if net != null and number > 0 else null
	if not is_instance_valid(it):
		return null
	return it if field.is_man(it) or is_instance_of(it, field.script("vehicles/vehicle.gd")) else null


func _game_of_match():
	var game = field.game() if is_open() else null
	var net = game.net_game if game != null else null
	return net if is_instance_valid(net) else null


func _came(peer: int, b: StreamPeerBuffer) -> void:
	if _heard.is_valid() and (peer == HOST or not field.script("core/net.gd").is_client()):
		_heard.call(peer, b.data_array)
