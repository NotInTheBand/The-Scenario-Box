extends SceneTree
## Prisoners of a scenario have their hands up and still belong to their group. Needs nothing from the game: the men are made up here.
## Run it after a change to `hold_captive`, `gave_up` or `able` in game/field.gd, or to the group field `prisoner`.

class Man extends Node3D:
	var brain = null
	var dead := false
	var downed := false
	var surrendered := false
	var carrier = null
	var armed := true
	func surrender_now() -> void:
		surrendered = true
		armed = false
	func release_captivity(rearm: bool) -> void:
		surrendered = false
		armed = rearm

var failed := 0


func ok(what: String, yes: bool) -> void:
	failed += int(not yes)
	print("  %s  %s" % ["ok  " if yes else "FAIL", what])


func field(knows: bool) -> Object:
	var made := GDScript.new()
	made.source_code = """extends "res://scenario_box/game/field.gd"
var knows := true
func _can(_needs: Dictionary) -> bool: return knows
"""
	var why := made.reload()
	ok("the made-up field compiles", why == OK)
	var f = made.new()
	f.knows = knows
	return f


func _init() -> void:
	var f = field(true)
	var man := Man.new()
	f.hold_captive([man], true)
	ok("hands up, and still able", man.surrendered and not man.armed and f.able([man]).size() == 1 and not f.gave_up(man))
	f.hold_captive([man], true)
	f.hold_captive([man], false)
	ok("free, with the weapon", not man.surrendered and man.armed and not man.has_meta(f.CAPTIVE))
	man.surrendered = true
	f.hold_captive([man], true)
	ok("whoever gave up in the fight is none of ours", f.gave_up(man) and f.able([man]).is_empty())
	f.hold_captive([man], false)
	ok("and isn't set free by us", man.surrendered)
	var dead := Man.new()
	dead.dead = true
	f.hold_captive([dead], true)
	ok("the dead stay as they are", not dead.surrendered)
	var old = field(false)
	var other := Man.new()
	old.hold_captive([other], true)
	ok("without the game's part they only stand still", not other.surrendered)
	for x in [man, dead, other]:
		x.free()
	for x in [f, old]:
		if not x is RefCounted:
			x.free()
	print("%d failed" % failed if failed > 0 else "all good")
	quit(int(failed > 0))
