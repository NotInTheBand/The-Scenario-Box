extends SceneTree
## Whoever is told to pull back out of a fight really goes. Needs nothing from the game: squads and their drill are made up here.
## Run it after a change to `_fall_back`, `walk_on`, `stay` or `call_back` in game/field.gd.

class Drill extends RefCounted:
	static var begun := 0
	static func can(sq) -> bool: return not sq.medical
	static func in_contact(sq) -> bool: return sq.fight
	static func retreating(sq) -> bool: return sq.retreat != null
	static func stop(sq) -> void: sq.retreat = null
	class Op extends RefCounted:
		var T = null
		var dest := Vector3.INF
		func begin(_game, _sq, to: Dictionary) -> void:
			dest = to.at
			T.begun += 1
		func step() -> void: pass


class Brain extends Node:
	var squad
	var body
	var to := Vector3.INF
	var through := false
	func take_order(at: Vector3, _slot = null, _radius := 0.0, direct := false) -> void:
		to = at
		through = direct
	func clear_order(_all := false) -> void: to = Vector3.INF


class Man extends Node3D:
	var brain := Brain.new()
	var dead := false
	var downed := false
	var surrendered := false
	var carrier = null
	var on_gun = null


class Squad extends Node:
	var men := []
	var medical := false
	var fight := false
	var retreat = null
	var field_order = null
	var drill = null
	var cmd := 0
	var cmd_at := Vector3.ZERO
	var objective := Vector3.ZERO
	var waypoints := []
	var breach := 0
	var breach_at := Vector3.INF
	var breach_into := Vector3.INF
	var sent_alone := {}
	var held := 0
	func alive() -> Array: return men.map(func(m): return m.brain)
	func centre() -> Vector3: return men[0].position
	func order_move(at: Vector3) -> void:
		cmd = 1
		cmd_at = at


class Holding:
	static func hold_squad(sq) -> void:
		sq.held += 1
		sq.cmd = 0


class Field extends "res://scenario_box/game/field.gd":
	var knows := true
	func game() -> Node: return null
	func script(path: String) -> GDScript: return Drill if path.contains("retreat") else Holding
	func value(_path: String, _list: String, n: String) -> int: return {"MOVE": 1, "WITHDRAW": 2, "ASSAULT": 3}.get(n, -1)
	func _can(needs: Dictionary) -> bool: return knows or needs != BACK_NEEDS


const HOME := Vector3(0, 0, 150)
var _failed := 0


func _check(what: String, good: bool) -> void:
	print(("ok      " if good else "FAILED  ") + what)
	_failed += int(not good)


func _squad(fight: bool, at := Vector3.ZERO) -> Squad:
	var sq := Squad.new()
	sq.fight = fight
	root.add_child(sq)
	for i in 4:
		var m := Man.new()
		m.position = at + Vector3(i, 0, 0)
		m.brain.squad = sq
		m.brain.body = m
		root.add_child(m)
		sq.men.append(m)
	return sq


func _initialize() -> void:
	_try.call_deferred()


func _try() -> void:
	var f := Field.new()
	var calm := _squad(false)
	var pinned := _squad(true)
	var both := calm.men + pinned.men
	f.go(both, "WITHDRAW", HOME)
	_check("who is in a fight fights their way back, to our place", pinned.retreat != null and pinned.retreat.dest == HOME and pinned.retreat.T == Drill)
	_check("the others just go", calm.retreat == null and calm.cmd == 2 and calm.cmd_at == HOME)
	f.walk_on(both, "WITHDRAW", HOME)
	f.go(both, "WITHDRAW", HOME)
	_check("told once more, they don't begin anew", Drill.begun == 1)
	calm.fight = true
	f.walk_on(both, "WITHDRAW", HOME)
	_check("who meets somebody on the way does the same", calm.retreat != null and Drill.begun == 2)
	f.go(pinned.men, "WITHDRAW", Vector3(90, 0, 0))
	_check("another place counts at once", pinned.retreat.dest == Vector3(90, 0, 0) and Drill.begun == 3)

	calm.retreat = null
	f.stay(both, true)
	_check("those who are there stay, the others go on", calm.held == 1 and pinned.held == 0 and f.fall_back_still(both))
	f.stay(both)
	_check("an order to stop ends it", pinned.retreat == null and pinned.held == 1 and not f.fall_back_still(both))
	for how in ["MOVE", "ASSAULT"]:
		f.go(pinned.men, "WITHDRAW", HOME)
		f.go(pinned.men, how, Vector3(5, 0, 0))
		_check("and so does %s" % how, pinned.retreat == null)
	f.go(pinned.men, "MOVE", HOME)
	_check("only pulling back is done this way", pinned.retreat == null and pinned.cmd == 1)

	var there := _squad(true, HOME + Vector3(0, 0, 10))
	f.walk_on(there.men, "WITHDRAW", HOME)
	_check("nobody does it who is nearly there", there.retreat == null and there.cmd == 2)
	var medics := _squad(true)
	medics.medical = true
	f.go(medics.men, "WITHDRAW", HOME)
	_check("who can't, goes the usual way", medics.retreat == null and medics.cmd == 2)
	f.knows = false
	var old := _squad(true)
	f.go(old.men, "WITHDRAW", HOME)
	_check("and so do all if the game has changed", old.retreat == null and old.cmd == 2)

	f.knows = true
	var gone := _squad(true, HOME)
	gone.men[3].position = Vector3.ZERO
	f.call_back(gone.men, HOME, 40.0, true)
	_check("one who stayed behind is called, and doesn't stop for a fight", gone.men[3].brain.through and f.flat(gone.men[3].brain.to).distance_to(f.flat(HOME)) < 20.0 and not gone.men[0].brain.to.is_finite())
	print("All good." if _failed == 0 else "%d failed." % _failed)
	quit(mini(_failed, 1))
