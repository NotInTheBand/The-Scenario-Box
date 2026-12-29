extends RefCounted
## What men carry, and helping up the badly wounded. Everything it needs from the game is in NEEDS.

const LOW := 0.25          # of all the ammunition that a group's men set out with

const NEEDS := {
	"units/soldier.gd": ["ammo", "spare_mags", "cls", "resupply", "revive", "downed", "dead", "surrendered"],
	"units/soldier_class.gd": ["mag_size", "mags", "grenades"],
}

var works := true          # false if this version of the game lacks something
var field


func setup(field_: RefCounted) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## Whether these men together have less than a quarter left. Nobody has nothing, so then it isn't true.
func is_low(men: Array) -> bool:
	var left := 0.0
	var full := 0.0
	for m in men:
		if is_instance_valid(m) and not (m.dead or m.downed or m.surrendered):
			left += rounds(m)
			full += m.cls.mags * m.cls.mag_size
	return full > 0.0 and left < full * LOW


func rounds(m) -> int:
	return m.ammo + m.spare_mags * m.cls.mag_size if works else 0


## Everything the game itself would give them at a supply point. How many are there to take it.
func fill(men: Array) -> int:
	var there: Array = field.able(men)
	for m in there:
		m.resupply(m.cls.mags, maxi(m.cls.grenades, 1))
	return there.size()


## Whoever lies badly wounded gets up, as if a medic had been there. How many there were.
func help_up(men: Array) -> int:
	var lying := men.filter(field.may_get_up)
	for m in lying:
		m.revive()
	return lying.size()
