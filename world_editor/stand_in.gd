extends Node
## Answers the editor in the game's place (docs/map.md). What a map looks like comes from the copies that the game left on this
## PC, or from the scenario itself, if all of its land is drawn. Where neither helps, it says so instead of guessing.

signal told(message: Dictionary)

const LAYERS := ["towns", "roads", "rivers", "woods", "plateaus", "hills", "lakes", "fords", "fields", "starts"]
const SEASONS := {"W": "Winter", "A": "Autumn", "D": "Desert"}
const SIZES := {1: "1.1 km", 2: "1.5 km", 3: "2.2 km"}
const FEW := ["Few", "Some", "Many"]
const AROUND_TOWN := 60.0            # metres past the edge of a town where its last houses stand

var atlas: RefCounted                # format/atlas.gd
var own_land: RefCounted
var map_data: RefCounted
var walk: Node                       # game/walk.gd, with our own view in the game's place
var say: Callable                    # our own words
var seeds := RandomNumberGenerator.new()


func hear(message: Dictionary) -> void:
	# The window goes on first, as it does when the game answers.
	await get_tree().process_frame
	match message.get("m"):
		"settings":
			told.emit({"m": "settings", "rows": rows(message.get("settings", {}))})
		"roll":
			_answer(message, _roll(message))
		"survey":
			var map: Dictionary = message.get("map", {})
			var survey := survey_of(map)
			_answer(message, _no(_why_unknown(map)) if survey.is_empty() else {"m": "surveyed", "survey": survey})
		"walk":
			var map: Dictionary = message.scenario.get("map", {})
			if survey_of(map).is_empty():
				told.emit(_no(_why_unknown(map)))
			else:
				walk.hear(message)
		_:
			walk.hear(message)


func _answer(message: Dictionary, answer: Dictionary) -> void:
	if message.has("ask"):
		answer["ask"] = message.ask
	told.emit(answer)


static func _no(text: String) -> Dictionary:
	return {"m": "problem", "text": text}


# --- Choosing a map

## The first row decides about the others: land made here, nothing at all, or a map that the game has shown.
func rows(chosen: Dictionary) -> Array:
	var seen: Array = atlas.codes()
	var kinds := [["own", "New land"], ["empty", "Empty land"]]
	if not seen.is_empty():
		kinds.append(["seen", "Seen in Defilade"])
	var out := [_row("land", "Land", "own", kinds)]
	if chosen.get("land", "own") == "seen" and not seen.is_empty():
		out.append(_row("map", "Map", seen[0], seen.map(func(code: String) -> Array: return [code, _in_words(code)])))
		return out
	out.append(_row("size", "Size", 2, SIZES.keys().map(func(n: int) -> Array: return [n, SIZES[n]])))
	out.append(_row("season", "Season", "W", SEASONS.keys().map(func(n: String) -> Array: return [n, SEASONS[n]])))
	out.append(_row("dusk", "Time of day", 0, [[0, "Day"], [1, "Dusk"]]))
	if chosen.get("land", "own") == "own":
		out.append(_row("towns", "Towns", 1, _numbered(FEW)))
		out.append(_row("rivers", "Rivers", 1, _numbered(["None", "One", "Two"])))
		out.append(_row("hills", "High ground", 1, _numbered(["None", "Some", "Much"])))
		out.append(_row("woods", "Woods", 1, _numbered(FEW)))
	return out


static func _row(name: String, text: String, usual: Variant, choices: Array) -> Dictionary:
	return {"name": name, "text": text, "usual": usual, "choices": choices.map(func(c: Array) -> Dictionary: return {"value": c[0], "text": c[1]})}


static func _numbered(texts: Array) -> Array:
	return range(texts.size()).map(func(i: int) -> Array: return [i, texts[i]])


static func _in_words(code: String) -> String:
	var size: Variant = SIZES.get(code.substr(1, 1).to_int())
	return "%s, %s: %s" % [SEASONS[code[0]], size, code] if SEASONS.has(code[0]) and size != null else code


func _roll(message: Dictionary) -> Dictionary:
	var typed := str(message.get("code", "")).strip_edges().to_upper()
	var settings: Dictionary = message.get("settings", {})
	if typed != "" or settings.get("land") == "seen":
		var code: String = typed if typed != "" else str(settings.get("map", ""))
		var survey: Dictionary = atlas.of_code(code)
		return {"m": "rolled", "code": code, "survey": survey} if not survey.is_empty() else _no(say.call("land.unknown_code", {"code": code.left(40)}))
	# Whatever is missing is as usual.
	var full := {}
	for row in rows(settings):
		full[row.name] = settings.get(row.name, row.usual)
	for name in ["towns", "rivers", "hills", "woods"]:
		full[name] = full.get(name, 0)
	# Another season or light over the land that is there, with all that the maker has drawn on it.
	if message.get("like") is Dictionary:
		var same: Dictionary = own_land.in_light(message.like, str(full.season), int(full.dusk) == 1)
		if not same.is_empty():
			return {"m": "rolled", "code": same.code, "survey": same}
	var dice := seeds.randi_range(1, 60000000)
	var made: Dictionary = own_land.empty(full, dice) if full.land == "empty" else own_land.make(full, dice)
	return {"m": "rolled", "code": made.code, "survey": made}


# --- What a map looks like

## {} if nobody here can know it.
func survey_of(map: Dictionary) -> Dictionary:
	var exact: Dictionary = atlas.find(map)
	if not exact.is_empty():
		return exact
	var country: Dictionary = map.country if map.get("country") is Dictionary else {}
	var base: Dictionary = atlas.of_code(map.get("code"))
	if base.is_empty():
		return _all_drawn(map, country)
	return _drawn_on(base, map, country)


# No "houses": the checks would believe that there are none.
func _all_drawn(map: Dictionary, country: Dictionary) -> Dictionary:
	var half: float = map_data.half_of(map)
	if half <= 0.0 or not LAYERS.all(func(n: String) -> bool: return "country." + n in map_data.ONLY_DRAWN or country.get(n) is Dictionary):
		return {}
	var out := _sound({"code": str(map.get("code", "")), "game": str(map.get("game", "")), "half": half, "country": country.duplicate(true), "streets": [],
		"bridges": own_land.bridges(country), "problems": []})
	# All of it is the maker's. Without this the check takes a road that leads nowhere for the map's own, and keeps quiet about it.
	return out.merged({"own": true}) if not out.is_empty() else out


# The scenario may be damaged or half done, and the 3D view believes everything in a survey. The check names what is left out here.
func _sound(survey: Dictionary) -> Dictionary:
	return atlas.sound(survey)


# The copy with what was drawn since. Houses stay where nothing near them has changed.
func _drawn_on(base: Dictionary, map: Dictionary, country: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	var before: Dictionary = base.country
	out.country = _sound({"half": base.half, "country": map_data.land(map, base).duplicate(true)}).country
	if country.has("roads") or country.has("rivers"):
		out.bridges = own_land.bridges(out.country)
	# The game lays what comes from the code anew around new towns, starting places and rivers. How, only the game knows.
	if ["towns", "starts", "rivers"].any(func(n: String) -> bool: return country.has(n)) and not ["roads", "woods", "plateaus"].all(func(n: String) -> bool: return country.has(n)):
		out.problems.append({"text": say.call("land.will_change")})
	var changed := []
	for n in before.towns.keys() + out.country.towns.keys():
		var a: Dictionary = _town(before.towns.get(n))
		var b: Dictionary = _town(out.country.towns.get(n))
		if a != b:
			changed.append_array([a, b].filter(func(t: Dictionary) -> bool: return not t.is_empty()))
	var stays := func(p: Vector2) -> bool:
		return changed.all(func(t: Dictionary) -> bool: return t.at.distance_to(p) > t.radius + AROUND_TOWN)
	out.houses = out.houses.filter(func(h: Dictionary) -> bool: return stays.call(map_data.point(h.at)))
	out.streets = out.streets.filter(func(s: Dictionary) -> bool: return s.points.all(func(p: Array) -> bool: return stays.call(map_data.point(p))))
	return out


func _town(entry: Variant) -> Dictionary:
	if not entry is Dictionary or not map_data.is_point(entry.get("at")):
		return {}
	return {"at": map_data.point(entry.at).snappedf(0.1), "radius": map_data.width_of("country.towns", entry) * 0.5, "kind": entry.get("kind"), "seed": int(entry.seed) if entry.get("seed") is float or entry.get("seed") is int else 0}


## Towns whose houses nobody here has seen.
func unseen_towns(survey: Dictionary) -> Dictionary:
	var out := {}
	for n in survey.country.towns:
		var town := _town(survey.country.towns[n])
		if not town.is_empty() and not survey.get("houses", []).any(func(h: Dictionary) -> bool: return map_data.point(h.at).distance_to(town.at) < town.radius):
			out[n] = survey.country.towns[n]
	return out


func _why_unknown(map: Dictionary) -> String:
	# The very first try of this program had maps that nothing else knows.
	if str(map.get("code", "")).contains("-MADE-UP-"):
		return say.call("land.first_try")
	return say.call("land.unknown_drawn" if map.get("country") is Dictionary else "land.unknown", {"code": str(map.get("code", "")).left(40)})
