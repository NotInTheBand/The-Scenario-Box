extends RefCounted
## Mines that a scenario lays during a battle. They are the game's own, so soldiers notice and engineers clear them as always,
## and the game itself tells the other players. Everything it needs is in NEEDS.
## (land.gd lays the minefields that are drawn on the map, before the battle.)

const NEEDS := {"world/trench.gd": ["mines", "place_mine", "cell_of", "centre_of", "_flush_mines"]}
const GRID := 3.6                # metres. One mine to a square
const MOST_THERE := 1000         # on the whole field. The game looks at each of them in every tick
const MOST_LOOKED := 1200        # squares that one step tries
const AWAY := 4.0                # metres from every man, so that none goes off in the moment it is laid
const AWAY_VEHICLE := 8.0

var works := true                # false if this version of the game lacks something
var field

var _laid := []                  # where we laid one in this battle


func setup(field_: RefCounted) -> void:
	field = field_


func missing() -> Array:
	return field.missing(NEEDS, {}, [])


## Lays up to `count` mines in this circle, spread by chance. Gives how many found room.
func lay(middle: Vector3, radius: float, team: int, count: int) -> int:
	var t = field.game().trench
	if not is_instance_valid(t):
		return 0
	count = mini(count, MOST_THERE - t.mines.size())
	var near := _near(middle, radius)
	var n := 0
	for cell in _cells(t, middle, radius):
		if n >= count:
			break
		var at: Vector2 = field.flat(t.centre_of(cell))
		if near.all(func(x: Array) -> bool: return x[0].distance_to(at) > x[1]) and t.place_mine(cell, team):
			_laid.append(cell)
			n += 1
	if n > 0:
		t._flush_mines()
	return n


## Takes up what we laid, before the same ground is used again.
func take_up() -> void:
	var g: Node = field.game()
	if works and not _laid.is_empty() and g != null and is_instance_valid(g.trench):
		for cell in _laid:
			g.trench.mines.erase(cell)
		g.trench._flush_mines()
	_laid = []


func forget() -> void:
	_laid = []


# The squares of a circle in any order. In a wide one only some, but from all over it.
func _cells(t, middle: Vector3, radius: float) -> Array:
	var out := {}
	var wide := ceili(radius / GRID)
	if (wide * 2 + 1) * (wide * 2 + 1) <= MOST_LOOKED:
		for x in range(-wide, wide + 1):
			for z in range(-wide, wide + 1):
				if Vector2(x, z).length() * GRID <= radius:
					out[t.cell_of(middle + Vector3(x, 0, z) * GRID)] = true
	else:
		for i in MOST_LOOKED:
			var way := Vector2.from_angle(randf() * TAU) * radius * sqrt(randf())
			out[t.cell_of(middle + Vector3(way.x, 0.0, way.y))] = true
	var all := out.keys()
	all.shuffle()
	return all


# Whoever stands there or close by: [[place, how far a mine has to be]].
func _near(middle: Vector3, radius: float) -> Array:
	var out := []
	for u in field.on_field():
		var at: Vector2 = field.flat(u.global_position)
		if at.distance_to(field.flat(middle)) < radius + AWAY_VEHICLE:
			out.append([at, AWAY if field.is_man(u) else AWAY_VEHICLE])
	return out
