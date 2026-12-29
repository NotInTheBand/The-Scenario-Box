extends RefCounted
## Who has which role of the scenario in our lobby, and what they picked inside of it. Players only wish, and the host
## decides. So two people who want the same role, a swap and a change by the host are all the same thing. The host writes
## the outcome on the lobby, and everybody reads it from there. Knows neither the game, nor Steam, nor a window.
##
## What comes in was written by other computers, the host's included. So nothing counts that isn't in the scenario.

const MOST_PLAYERS := 10             # in a match, the host included. The one place for this number, and there is none for a side
const MOST_WISH := 400               # letters. The longest names with three choices need 359
const MOST_CAST := 6000              # ten of the longest names, each with three choices
const MOST_LIST := 1500              # for the list of lobbies
const MOST_ROLES := 12              # of a scenario (`seats` in words.json)
const NAME := 24
const REST := 1.0                    # seconds until another wish of the same person is looked at

var by_host := false                 # only the host gives out roles
var others_above := false            # whether players who joined can have a role with Gods Eye View
var roles := {}                      # role -> {"id", "picks": {choice: answer}, "kept": the host gave it, "set": the host picked inside of it}

var _seats := {}
var _values := {}
var _teams := {}
var _print := ""                     # the scenario as on the lobby: fingerprint, `.` and name, so that old marks don't count for a new one
var _seen := {}                      # id -> the wish that was looked at last
var _next := {}                      # id -> when another one may be looked at
var _without := {}                   # those whom the host wants to have no role


## `teams`: side -> its number, from 0 on, as the game counts them.
func begin(scenario: Dictionary, teams: Dictionary, print_: String) -> void:
	_seats = scenario.get("seats", {})
	_values = scenario.get("values", {})
	_teams = teams
	_print = print_
	roles = {}
	_seen = {}
	_next = {}
	_without = {}


func role_of(id: int) -> String:
	for n in roles:
		if roles[n].id == id:
			return n
	return ""


func side_of(role: String) -> String:
	return str(_seats.get(role, {}).get("side", ""))


func team_of(role: String) -> int:
	return _teams.get(str(_seats.get(role, {}).get("side", "")), 0)


## A role made for Gods Eye View (`gods_eye` in `seats`). Nobody gets one without having asked for it.
func has_eye(role: String) -> bool:
	return _seats.get(role, {}).has("gods_eye")


## One of those without a side: it leads no soldiers and counts for nobody.
func is_above(role: String) -> bool:
	return has_eye(role) and side_of(role) == ""


## Whether a role that leads from above has nobody of its own at the start, by the scenario alone: every window asks this before it has
## the battle. Also true for one with a side whose men all belong to others. battle.gd has the same for a running battle.
static func only_from_above(scenario: Dictionary, role: String) -> bool:
	var seat: Dictionary = scenario.get("seats", {}).get(role, {})
	if not seat.has("gods_eye"):
		return false
	var side := str(seat.get("side", ""))
	return side == "" or not scenario.get("groups", {}).values().any(func(g): return str(g.get("side", "")) == side \
		and str(g.get("seat", role)) == role and (is_same(g.get("players"), true) or not g.has("players") and _is_for_players(g)))


static func _is_for_players(g: Dictionary) -> bool:
	return str(g.get("owner", "player" if g.has("seat") else "")) == "player"


# The maker made it for whoever hosts.
func is_hosts(role: String) -> bool:
	return is_same(_seats.get(role, {}).get("host"), true)


## Whether this person may take the role by themselves. The host can give away more than that.
func is_open_to(role: String, id: int, host: int) -> bool:
	return id == host or not is_hosts(role) and (others_above or not has_eye(role))


## The side on which somebody without a role, or above all of them, watches: `wished` if somebody plays there, otherwise the first where somebody does.
## Never one that the AI leads, because the game would take it for a person's.
func team_to_watch(wished: int) -> int:
	var played := roles.keys().filter(func(n): return not is_above(n)).map(team_of)
	return wished if wished in played else played[0] if not played.is_empty() else 0


## Every choice of a role with its answer. What nobody picked is as the scenario begins.
func picks_of(role: String) -> Dictionary:
	var out := {}
	for c in _choices(role):
		out[c] = roles.get(role, {}).get("picks", {}).get(c, _values.get(_choices(role)[c].value, {}).get("start", ""))
	return out


## For the battle: {value: word}.
func chosen() -> Dictionary:
	var out := {}
	for n in roles:
		var picks := picks_of(n)
		for c in picks:
			out[_choices(n)[c].value] = picks[c]
	return out


## Whether one more person can have a role. `id` doesn't count, because they would leave their old one.
func has_room(role: String, id := 0) -> bool:
	return roles.keys().filter(func(n): return n != role and roles[n].id != id).size() < MOST_PLAYERS


## Whether this person may pick for themselves.
func may_pick(id: int, host: int) -> bool:
	return id == host or not by_host and not _without.has(id) and not roles.get(role_of(id), {}).get("kept", false)


func _choices(role: String) -> Dictionary:
	return _seats.get(role, {}).get("choices", {})


# --- Wishes -----------------------------------------------------------------------------------------------

## What a player writes beside their name.
func wish(role: String, picks: Dictionary) -> String:
	return ";".join([_print, role] + picks.keys().map(func(c): return "%s=%s" % [c, picks[c]]))


## {"role", "picks"}, or {} if it is for another scenario or names something that isn't there.
func read_wish(text: String) -> Dictionary:
	var parts := text.left(MOST_WISH).split(";")
	if _print == "" or parts.size() < 2 or parts[0] != _print or not _seats.has(parts[1]):
		return {}
	return {"role": parts[1], "picks": _picks(parts[1], parts.slice(2))}


func _picks(role: String, parts: Array) -> Dictionary:
	var out := {}
	for p in parts:
		var c: String = p.get_slice("=", 0)
		if _choices(role).has(c) and _choices(role)[c].of.has(p.get_slice("=", 1)):
			out[c] = p.get_slice("=", 1)
	return out


# --- The host decides ---------------------------------------------------------------------------------------

## `people`: {id: their wish}, all who can have a role, in the order they came. `time` in seconds, from any start.
func look(people: Dictionary, host: int, time: float) -> void:
	for n in roles.keys():
		if not people.has(roles[n].id):
			roles.erase(n)
	for list in [_seen, _next, _without]:
		for id in list.keys():
			if not people.has(id):
				list.erase(id)
	for id in people:
		var text: String = people[id].left(MOST_WISH)
		if text != _seen.get(id, "") and time >= _next.get(id, 0.0):
			_seen[id] = text
			_next[id] = time + REST
			var w := read_wish(text)
			_take(id, w, may_pick(id, host) and is_open_to(w.get("role", ""), id, host))
		# Nobody has to pick anything to play. But whom the host left without a role stays so.
		if role_of(id) == "" and not _without.has(id) and (not by_host or id == host):
			var free := _first_free(id == host)
			if free != "":
				_put(free, id, {})


# On the side with the fewest people, so that two who come to play against each other don't end up together. The host gets the
# one made for the host, unless it has Gods Eye View: that one is only offered to them, like to everybody.
func _first_free(for_host: bool) -> String:
	if for_host:
		for n in _seats:
			if is_hosts(n) and not has_eye(n) and not roles.has(n):
				return n
	var best := ""
	var least := MOST_PLAYERS
	for n in _seats:
		if has_eye(n) or is_hosts(n):
			continue
		var there := roles.keys().filter(func(r): return not is_above(r) and team_of(r) == team_of(n)).size()
		if not roles.has(n) and there < least:
			best = n
			least = there
	return best


func _take(id: int, w: Dictionary, may: bool) -> void:
	if w.is_empty():
		return
	var now := role_of(id)
	if now == w.role:
		if not roles[now].set:
			roles[now].picks = w.picks
	elif may and not roles.has(w.role) and has_room(w.role, id):
		roles.erase(now)
		_put(w.role, id, w.picks)


func _put(role: String, id: int, picks: Dictionary, kept := false) -> void:
	roles[role] = {"id": id, "picks": picks, "kept": kept, "set": false}


## The host gives somebody a role, "" for none. Whoever has it gets theirs in exchange. False if nobody else can have one.
func give(id: int, role: String) -> bool:
	var old := role_of(id)
	if role == old and role != "":
		roles[role].kept = true
		return true
	if role == "":
		roles.erase(old)
		_without[id] = true
		return true
	if not _seats.has(role) or not roles.has(role) and not has_room(role, id):
		return false
	var other: int = roles[role].id if roles.has(role) else 0
	roles.erase(old)
	_without.erase(id)
	_put(role, id, {}, true)
	if other != 0 and old != "" and (others_above or not has_eye(old)):
		_put(old, other, {}, true)
	elif other != 0:
		# They stay with their side if it has another role. If not, `look` finds one.
		for n in _seats:
			if not roles.has(n) and not has_eye(n) and not is_hosts(n) and not is_above(role) and team_of(n) == team_of(role) and has_room(n):
				_put(n, other, {})
				break
	return true


## What another round could change: "sides" if every side with people has as many of them, otherwise "roles", and "" with
## nobody to change with.
func turns() -> String:
	var there := _by_side().filter(func(some): return not some.is_empty())
	if there.reduce(func(sum, some): return sum + some.size(), 0) < 2:
		return ""
	return "sides" if _by_side().size() > 1 and there.all(func(some): return some.size() == there[0].size()) else "roles"


## The host turns the roles for another round: everybody goes to the next side, or gets the next role that somebody has.
## From then on everybody may pick again. What was picked inside of a role goes with the role.
func turn() -> void:
	var how := turns()
	var old := roles.duplicate(true)
	var to := {}                       # id -> role
	var there := _by_side()
	if how == "sides":
		var all := _by_side(true)
		for side in there.size():
			var next: int = (side + 1) % there.size()
			var over: Array = there[next] if not there[next].is_empty() else all[next]
			for i in mini(there[side].size(), over.size()):
				to[old[there[side][i]].id] = over[i]
	elif how == "roles":
		var ring := []
		for some in there:
			ring.append_array(some)
		for i in ring.size():
			to[old[ring[i]].id] = ring[(i + 1) % ring.size()]
	if to.is_empty():
		return
	for n in old:
		if not _stays(n):
			roles.erase(n)
	for id in to:
		_put(to[id], id, old.get(to[id], {}).get("picks", {}))


# Whoever changes the battle from above does so in the next round, too, and what is the host's stays the host's.
func _stays(role: String) -> bool:
	return has_eye(role) or is_hosts(role)


# The roles that somebody has, or `all`, for each side that has any roles, in the order of the scenario.
func _by_side(all := false) -> Array:
	var teams := []
	for n in _seats:
		if not _stays(n) and not team_of(n) in teams:
			teams.append(team_of(n))
	teams.sort()
	return teams.map(func(team): return _seats.keys().filter(func(n): return not _stays(n) and team_of(n) == team and (all or roles.has(n))))


## The host picks something inside of somebody's role.
func set_pick(id: int, choice: String, answer: String) -> void:
	var role := role_of(id)
	if role != "" and _choices(role).get(choice, {}).get("of", {}).has(answer):
		roles[role].picks = picks_of(role)
		roles[role].picks[choice] = answer
		roles[role].set = true


## The role stays theirs whatever they wish, or they pick for themselves again.
func keep(id: int, yes: bool) -> void:
	var role := role_of(id)
	if role != "":
		roles[role].kept = yes
		roles[role].set = roles[role].set and yes
	if not yes:
		_without.erase(id)


# --- On the lobby ---------------------------------------------------------------------------------------------

func text() -> String:
	var out := PackedStringArray([_print])
	for n in roles:
		var r: Dictionary = roles[n]
		out.append(";".join(["%s=%d%s%s" % [n, r.id, "!" if r.kept else "", "*" if r.set else ""]] + r.picks.keys().map(func(c): return "%s=%s" % [c, r.picks[c]])))
	for id in _without:
		out.append("-=%d" % id)
	return "|".join(out)


## For everybody but the host.
func read(from: String) -> void:
	roles = {}
	_without = {}
	var parts := from.left(MOST_CAST).split("|")
	if _print == "" or parts[0] != _print:
		return
	for p in parts.slice(1):
		var bits := p.split(";")
		var role := bits[0].get_slice("=", 0)
		var who := bits[0].get_slice("=", 1)
		var id := who.rstrip("!*").to_int()
		if role == "-" and _without.size() < 100:
			_without[id] = true
		elif _seats.has(role) and not roles.has(role) and id > 0 and role_of(id) == "" and has_room(role):
			roles[role] = {"id": id, "picks": _picks(role, bits.slice(1)), "kept": "!" in who, "set": "*" in who}


## The roles for the list of lobbies: [[name of the side, ["+Commander Riker", "-Tank platoon"]]], where "+" means taken.
## `names`: role -> [name of its side, its own].
func list_text(names: Dictionary) -> String:
	var sides := []
	for n in names:
		var at := sides.find_custom(func(s): return s[0] == names[n][0])
		if at < 0:
			at = sides.size()
			sides.append([names[n][0], []])
		sides[at][1].append(("+" if roles.has(n) else "-") + names[n][1].left(NAME))
	var out := JSON.stringify(sides)
	return out if out.length() <= MOST_LIST else ""


## The same for the window: [{"side", "roles": [{"name", "taken"}]}]. `shown` makes a stranger's text fit to show.
static func read_list(from: String, shown: Callable) -> Array:
	var json := JSON.new()
	if from.length() > MOST_LIST or from == "" or json.parse(from) != OK or not json.data is Array:
		return []
	var out := []
	for s in json.data.slice(0, 2):
		if s is Array and s.size() == 2 and s[0] is String and s[1] is Array:
			out.append({"side": shown.call(s[0], NAME), "roles": s[1].slice(0, MOST_ROLES).filter(func(n): return n is String and n.length() > 1)
				.map(func(n): return {"name": shown.call(n.substr(1), NAME), "taken": n[0] == "+"})})
	return out
