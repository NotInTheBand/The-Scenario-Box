extends SceneTree
## Everybody who lies in wait gets a hide of his own. Needs nothing from the game: trench, trees and cover are made up here.
## Run it after a change to `hides_near`, `share_hides`, `lie_in_wait` or `call_back` in game/field.gd.

class Brain extends Node:
	var stance := 0
	var _sprung := false
	var to := Vector3.INF
	var held := false
	func take_order(at: Vector3) -> void: to = at
	var order_radius := 11.0
	func hold_here() -> void: held = true
	static func hides(id: StringName) -> bool: return id != &"bare"


class Man extends Node3D:
	var brain := Brain.new()
	var dead := false
	var downed := false
	var surrendered := false
	var concealed := false
	var carrier = null
	var team := 0
	var on_gun = null
	var halted := false
	var moving := false
	func halt() -> void: halted = true
	func is_moving() -> bool: return moving


class Trench extends Node:
	var area := Rect2()
	func contains_point(p: Vector3) -> bool: return area.has_point(Vector2(p.x, p.z))


class Growth extends Node:
	var trees := []           # [name, x, z, how far its branches reach]
	func trees_near(at: Vector3, reach: float) -> Array:
		return trees.map(func(t): return {"id": t[0], "p": Vector3(t[1], 0, t[2]), "crown": t[3]}).filter(func(t): return t.p.distance_to(at) <= reach)


class Arena extends Node:
	var growth := Growth.new()


class Game extends Node:
	var trench := Trench.new()
	var arena := Arena.new()
	var soldiers := []


class Field extends "res://scenario_box/game/field.gd":
	var fake: Game
	var cover := []
	var knows := true
	func game() -> Node: return fake
	func script(_path: String) -> GDScript: return Brain
	func value(_path: String, _list: String, n: String) -> int: return {"ATTACK_MOVE": 0, "AMBUSH": 2}.get(n, -1)
	func _can(needs: Dictionary) -> bool: return knows or needs == AMBUSH_NEEDS
	func cover_near(at: Vector3, radius: float, _foe := Vector3.INF, _trees := true) -> Array: return cover.filter(func(p): return p.distance_to(flat(at)) <= radius)
	func stand(u, at: Vector3, _degrees: float) -> void: u.position = at


var _failed := 0


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	_failed += int(not good)


func _men(f: Field, many: int, at := Vector3.ZERO) -> Array:
	var out := []
	for i in many:
		var m := Man.new()
		m.position = at + Vector3(i % 4, 0, i / 4)
		root.add_child(m)
		out.append(m)
	f.fake.soldiers.append_array(out)
	return out


func _begin() -> Field:
	var f := Field.new()
	f.fake = Game.new()
	root.add_child(f.fake)
	return f


func _apart(spots: Array) -> float:
	var least := INF
	for i in spots.size():
		for k in i:
			least = minf(least, spots[i].distance_to(spots[k]))
	return least


func _initialize() -> void:
	_try.call_deferred()


func _try() -> void:
	var f := _begin()
	f.fake.trench.area = Rect2(-15, 6, 30, 3)
	var men := _men(f, 12)
	_check("they lie in wait", f.lie_in_wait(men, true, Vector3.ZERO, 14.0) and men.all(func(m): return m.brain.stance == 2))
	_check("and nobody looks for cover elsewhere", men.all(func(m): return m.brain.order_radius < 0.5))
	men[0].brain._sprung = true
	f.keep_hidden(men)
	_check("only who fights does", men[0].brain.order_radius > 5.0 and men[1].brain.order_radius < 0.5)
	men[0].brain._sprung = false
	f.lie_in_wait(men, false)
	_check("and everybody once they no longer lie in wait", men.all(func(m): return m.brain.order_radius > 5.0 and m.brain.stance == 0))
	f.lie_in_wait(men, true, Vector3.ZERO, 14.0)
	var to: Array = men.map(func(m): return f.flat(m.brain.to))
	_check("a trench has room for each of twelve", men.all(func(m): return m.brain.to.is_finite() and f.fake.trench.contains_point(m.brain.to)))
	_check("nobody shares a spot: %.1f m apart" % _apart(to), _apart(to) >= f.ALONE)
	f.put_in_hides(men, Vector3.ZERO, 14.0)
	_check("who is only being placed stands there at once", men.all(func(m): return f.fake.trench.contains_point(m.position)))
	for m in men:
		m.brain.to = Vector3.INF
	f.lie_in_wait(men, true, Vector3.ZERO, 14.0)
	_check("and nobody goes elsewhere", men.all(func(m): return m.halted and f.flat(m.brain.to).distance_to(f.flat(m.position)) <= f.IN_IT))
	for m in men:
		m.brain.to = Vector3.INF
		m.concealed = true
	f.lie_in_wait(men, true, Vector3.ZERO, 14.0)
	_check("whoever is hidden already isn't stirred", men.all(func(m): return m.brain.held and not m.brain.to.is_finite()))
	for m in men:
		m.concealed = false
		m.moving = true
	f.lie_in_wait(men, true, Vector3.ZERO, 14.0, true)
	_check("and whoever is still on the way goes on", men.all(func(m): return not m.brain.to.is_finite()))

	f = _begin()
	f.fake.arena.growth.trees = [[&"pine", 4, 4, 3.0], [&"bare", -4, 4, 4.0], [&"pine", -8, 0, 0.8], [&"pine", 17, 0, 3.0]]
	f.cover = [Vector2(-6, -6)]
	men = _men(f, 3)
	f.lie_in_wait(men, true, Vector3.ZERO, 8.0)
	to = men.map(func(m): return f.flat(m.brain.to))
	_check("under trees that hide somebody, or behind something, and a little beyond the place if it has too few: %s" % [to],
		to.all(func(p): return [Vector2(4, 4), Vector2(-6, -6), Vector2(17, 0)].any(func(h): return h.distance_to(p) < 1.6)) and _apart(to) > f.ALONE)
	men.append_array(_men(f, 1, Vector3(1, 0, 3)))
	for m in men.slice(0, 3):
		m.position = m.brain.to
		m.concealed = true
	f.lie_in_wait(men, true, Vector3.ZERO, 8.0, true)
	_check("nobody is sent to a hide that is taken: he holds where he is", men[3].brain.held and not men[3].brain.to.is_finite() and f.hidden(men) == [4, 3])
	f.cover.append(Vector2(1, 3))
	f.cover.append(Vector2(-3, -1))
	f.lie_in_wait(men, true, Vector3.ZERO, 8.0, true)
	_check("whoever is still seen looks for another spot than his own", f.flat(men[3].brain.to) == Vector2(-3, -1))

	f = _begin()
	men = _men(f, 3)
	men[0].concealed = true
	men[1].concealed = true
	for i in 60:
		f.keep_hidden(men)
		men[1].moving = i > 30
		for m in men:
			m.position.x += 0.05
	_check("a hidden man doesn't slip away: %.2f m" % men[0].position.x, men[0].position.x < 0.3)
	_check("whoever walks or is seen isn't held", men[1].position.x > 2.0 and men[2].position.x > 4.9)
	men[0].position = Vector3(9, 0, 9)
	f.keep_hidden(men)
	f.keep_hidden(men)
	_check("nor is anybody pulled back who was put elsewhere", men[0].position == Vector3(9, 0, 9))
	men = _men(f, 2)
	men[0].moving = true
	men[1].moving = true
	for i in 5:
		f.keep_hidden(men)
		men[1].position.x += 1.0
	_check("whoever walks and gets nowhere is stopped, the others aren't", men[0].halted and not men[1].halted)
	f = _begin()
	f.fake.arena.growth.trees = [[&"pine", 2, 2, 2.1], [&"pine", 7, 0, 4.0]]
	men = _men(f, 1)
	f.lie_in_wait(men, true, Vector3.ZERO, 8.0)
	_check("a wide tree goes before a nearer small one", f.flat(men[0].brain.to).distance_to(Vector2(7, 0)) < 1.6)

	f = _begin()
	men = _men(f, 8)
	men[7].position = Vector3(46, 0, 0)
	f.call_back(men, Vector3.ZERO, 20.0)
	_check("one who has strayed is called back, and only he", f.flat(men[7].brain.to).length() < 20.0 and men.slice(0, 7).all(func(m): return not m.brain.to.is_finite()))
	f.call_back(men, Vector3(0, 0, 200), 20.0)
	_check("but nobody is sent on if most of them stay elsewhere", men.slice(0, 7).all(func(m): return not m.brain.to.is_finite()))

	f = _begin()
	f.knows = false
	f.fake.trench.area = Rect2(-15, 6, 30, 3)
	men = _men(f, 2)
	_check("if the game has changed, they lie in wait where they stand", f.lie_in_wait(men, true, Vector3.ZERO, 14.0) and men.all(func(m): return m.brain.held and m.brain.stance == 2))
	f = _begin()
	f.fake.trench.area = Rect2(-40, -40, 80, 80)
	men = _men(f, 40)
	var from := Time.get_ticks_usec()
	f.share_hides(men, Vector3.ZERO, 40.0)
	_check("quick enough also for a large place: %.0f ms" % ((Time.get_ticks_usec() - from) / 1000.0), Time.get_ticks_usec() - from < 200000)
	print("All good." if _failed == 0 else "%d failed." % _failed)
	quit(mini(_failed, 1))
