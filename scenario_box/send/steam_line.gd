extends RefCounted
## Carries the messages through Steam's relays, on connections of our own, separate from the match's.
## ONLY RELAYED: both ends tell Steam not to share any internet address. The setting is made for each of our connections,
## never for all of Steam, so the match's own connection stays as it is.
## The host calls, the player listens. So the host's computer never waits for calls from anybody.
## The only script here that knows Steam. Not tried with the real Steam yet: `missing` says what isn't there.

const PORT := 757                    # a number inside Steam's connections, not a port of the PC
const OPTIONS := {104: 0}            # what to share for a direct connection: nothing
const RELAYED := 16                  # in a connection's "info_flags"
const RELIABLE := 8
const PATIENCE := 4000               # microseconds in a frame for all that comes in. The rest waits, so that nobody can make the game stand still
const AGAIN := 5.0                   # seconds until the host calls once more
const NEEDS := ["createListenSocketP2P", "connectP2P", "acceptConnection", "closeConnection", "closeListenSocket", "sendMessageToConnection",
	"receiveMessagesOnConnection", "getConnectionInfo"]
const CHANGED := "network_connection_status_changed"

var may_talk: Callable               # (id: int) -> bool: in our lobby, has the Box, and the game lets this player sit
var heard: Callable                  # (from: int, bytes)
var steam: Object

var _lines := {}                     # id -> {"handle", "open", "again"}
var _listen := 0
var _turn := 0                       # who is heard first in this frame


static func missing(from: Object) -> Array:
	if from == null:
		return ["Steam"]
	var out := NEEDS.filter(func(n): return not from.has_method(n))
	if not from.has_signal(CHANGED):
		out.append(CHANGED)
	# Older versions want the options in another form. Then nothing would say "only relayed", so there is no sending.
	for m in from.get_method_list():
		if m.name in ["createListenSocketP2P", "connectP2P"] and m.args[-1].type != TYPE_DICTIONARY:
			out.append(m.name + " with options")
	return out


func open(from: Object, listen: bool) -> void:
	steam = from
	steam.connect(CHANGED, _changed)
	if listen:
		var got = steam.call("createListenSocketP2P", PORT, OPTIONS)
		_listen = got if got is int else 0


## The host, for a player who may get the scenario.
func call_player(id: int) -> void:
	if steam == null or _lines.has(id) or not may_talk.call(id):
		return
	_lines[id] = {"handle": 0, "open": false, "again": 0.0}


func leave(id: int) -> void:
	if _lines.has(id):
		_hang_up(_lines[id])
		_lines.erase(id)


func close() -> void:
	if steam == null:
		return
	for id in _lines.keys():
		leave(id)
	if _listen != 0:
		steam.call("closeListenSocket", _listen)
	_listen = 0
	steam.disconnect(CHANGED, _changed)
	steam = null


func post(to: int, bytes: PackedByteArray) -> bool:
	var line: Dictionary = _lines.get(to, {})
	if steam == null or not line.get("open", false) or not may_talk.call(to):
		return false
	var got = steam.call("sendMessageToConnection", line.handle, bytes, RELIABLE)
	var result = got.get("result") if got is Dictionary else got
	return result is int and result == 1


func tick(seconds: float) -> void:
	if steam == null:
		return
	var ids := _lines.keys()
	_turn += 1
	var until := Time.get_ticks_usec() + PATIENCE
	for i in ids.size():
		var id: int = ids[(i + _turn) % ids.size()]
		if not _lines.has(id):
			continue
		var line: Dictionary = _lines[id]
		if not may_talk.call(id):
			leave(id)
			continue
		if line.handle == 0:
			line.again -= seconds
			if _listen == 0 and line.again <= 0.0:
				line.again = AGAIN
				var got = steam.call("connectP2P", id, PORT, OPTIONS)
				line.handle = got if got is int else 0
			continue
		_look(line)
		if not line.open:
			continue
		while Time.get_ticks_usec() < until and steam != null and line.handle != 0:
			var list = steam.call("receiveMessagesOnConnection", line.handle, 1)
			if not list is Array or list.is_empty():
				break
			for message in list:         # who it is from is known by the connection, whatever the message says
				var bytes = message.get("payload", message.get("data")) if message is Dictionary else null
				if bytes is PackedByteArray and heard.is_valid():
					heard.call(id, bytes)


func _look(line: Dictionary) -> void:
	var got = steam.call("getConnectionInfo", line.handle)
	var info: Dictionary = got if got is Dictionary else {}
	var state = info.get("connection_state", info.get("state"))
	if not state is int or state == 4 or state == 5 or state == 0:
		_hang_up(line)
		return
	# Nothing goes over a connection that Steam doesn't call relayed.
	line.open = state == 3 and info.get("info_flags") is int and (info.info_flags & RELAYED) != 0


func _hang_up(line: Dictionary) -> void:
	if line.handle != 0:
		steam.call("closeConnection", line.handle, 0, "", false)
	line.handle = 0
	line.open = false
	line.again = AGAIN


# Steam tells about every connection of the game. Only somebody who calls our own number is looked at.
func _changed(handle = null, info = null, _old = null, _more = null) -> void:
	if _listen == 0 or not handle is int or not info is Dictionary or not info.get("listen_socket") is int or info.listen_socket != _listen:
		return
	var state = info.get("connection_state", info.get("state"))
	if not state is int or state != 1:
		return
	var id := _id(info.get("identity"))
	if id == 0 or not may_talk.call(id):
		steam.call("closeConnection", handle, 0, "", false)
		return
	if _lines.has(id):
		_hang_up(_lines[id])
	_lines[id] = {"handle": handle, "open": false, "again": 0.0}
	steam.call("acceptConnection", handle)


# GodotSteam's versions differ: a number, or a text with it.
static func _id(x) -> int:
	if x is int:
		return x
	if x is String:
		var digits: String = x.trim_prefix("steamid:")
		return digits.to_int() if digits.is_valid_int() else 0
	return 0
