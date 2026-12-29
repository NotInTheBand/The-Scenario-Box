extends RefCounted
## After an update of Defilade: which parts of the Box still find what they need in the game, and whether anything they use
## looks different from when it was last tried. It asks the lists that the parts in `game/` keep, so there is no list here.

## Marks of what we use in the game (`mark`), from versions in which the mod was tried and worked: {mark: "0.1.261"}.
## Empty until the first run in the real game is through. The mark is in every report.
const TRIED := {}

## Our word for each part (text/en.json, "care.part.<name>") and what asks for it. Without "battles" nothing else matters.
const PARTS := ["battles", "senses", "people", "supplies", "buildings", "mines", "moving", "leading", "colours", "unit_types", "map_works", "map_things", "bridges", "drawn_maps", "hills", "fords", "fields", "map_sizes", "walking", "together", "mods_talk", "gods_eye", "skirmish"]

var field
var _asks := {}
var _mark := ""
var _found := {}                 # part -> [what is gone], once asked


## `eye` is Gods Eye View, or null.
func setup(battle: Node, online: Node, eye: Node = null) -> void:
	field = battle.field
	_found = {}
	_asks = {"battles": battle.field.missing, "senses": battle.noticing.missing, "people": battle.people.missing, "supplies": battle.supplies.missing, "buildings": battle.buildings.missing, "mines": battle.mines.missing, "moving": battle.hand.missing, "leading": battle.reins.missing, "colours": battle.shades.missing, "unit_types": battle.types.missing,
		"map_works": battle.land.missing, "map_things": battle.land.missing_things, "bridges": battle.land.missing_bridges, "drawn_maps": battle.maps.missing.bind(true), "hills": battle.maps.missing_hills, "fords": battle.maps.missing_fords, "fields": battle.maps.missing_fields, "map_sizes": battle.maps.missing_size, "walking": battle.land.missing_for_looking, "together": online.lobby.missing, "mods_talk": online.carrier.wire.missing,
		"gods_eye": func() -> Array: return eye.view.missing() + eye.units.missing() if eye != null and eye.view != null and eye.units != null else [],
		"skirmish": func() -> Array: return eye.skirmish.normal.missing() + eye.skirmish.normal.missing_page() if eye != null and eye.skirmish != null else []}


## {part: [what is gone]}, only parts that lack something. The game's scripts don't change while it runs, so it looks once.
func gone() -> Dictionary:
	if _found.is_empty() and field.game() != null:
		field.used.clear()
		for part in PARTS:
			_found[part] = _asks[part].call()
		_mark = _mark_of(field.used)
	var out := {}
	for part in _found:
		if not _found[part].is_empty():
			out[part] = _found[part]
	return out


## Whether what we use differs from every version it was tried with. False while there is nothing to compare with.
func is_new() -> bool:
	return not TRIED.is_empty() and _mark != "" and not TRIED.has(_mark)


## A few letters that change when the game's functions we use take something else than before. A call that no longer fits
## is left out by the released game without a word, so names alone don't tell.
func mark() -> String:
	gone()
	return _mark


func _mark_of(used: Dictionary) -> String:
	var all := []
	for path in used:
		var s: GDScript = field.script(path)
		if s != null:
			for f in s.get_script_method_list():
				if used[path].has(f.name):
					all.append("%s %s %d %d" % [path, f.name, f.args.size(), f.default_args.size()])
	all.sort()
	return "\n".join(all).sha256_text().left(12)
