extends SceneTree
## Whoever is told to pull back out of a fight really goes. Needs nothing from the game: squads and their drill are made up here.
## Run it after a change to `fall_back`, `walk_on`, `stay` or `call_back` in game/field.gd.

class Drill extends RefCounted:
	static var begun := 0
	static func can(sq) -> bool: return not sq.medical
	static func in_contact(sq, _near := 0.0) -> bool: return sq.fight
	static func retreating(sq) -> bool: return sq.retreat != null
	static func stop(sq) -> void: sq.retreat = null
	class Op extends RefCounted:
		var T = null
		var dest := Vector3.INF
		var phase := 0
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
	var rescuer := {}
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


# How many of them have an order of their own.
func _sent(sq: Squad) -> int:
	return sq.men.filter(func(m): return m.brain.to.is_finite()).size()


func _initialize() -> void:
	_try.call_deferred()


func _try() -> void:
	var f := Field.new()
	var calm := _squad(false)
	var pinned := _squad(true)
	var both := calm.men + pinned.men
	f.go(both, "WITHDRAW", HOME)
	_check("without a fight nothing happens", not f.fall_back(calm.men, HOME, 0.0) and calm.retreat == null and calm.cmd == 2 and calm.cmd_at == HOME)
	_check("who is in a fight lays smoke first", f.fall_back(both, HOME, 0.0) and pinned.retreat != null and pinned.retreat.dest == HOME and pinned.retreat.T == Drill and _sent(pinned) == 0)
	f.walk_on(both, "WITHDRAW", HOME)
	f.go(both, "WITHDRAW", HOME)
	f.fall_back(both, HOME, 0.5)
	_check("told once more, they don't begin anew", Drill.begun == 1 and pinned.retreat != null)
	pinned.men[0].position = Vector3(0, 0, 20)
	pinned.men[1].position = Vector3(0, 0, 10)
	pinned.retreat.phase = 1
	f.fall_back(both, HOME, 3.0)
	_check("then one half runs, those who are nearer to the place", pinned.retreat == null and _sent(pinned) == 2 and pinned.men[0].brain.through and pinned.men[1].brain.through)
	_check("and the squad belongs there from now on", pinned.cmd == 2 and pinned.cmd_at == HOME)
	f.fall_back(both, HOME, 13.0)
	_check("then the others", _sent(pinned) == 4)
	for m in pinned.men.slice(0, 3):
		m.position.z += 40.0
	for m in pinned.men:
		m.brain.to = Vector3.INF
	f.fall_back(both, HOME, 21.0)
	_check("whoever hasn't come nearer is told again", _sent(pinned) == 1 and pinned.men[3].brain.through)
	f.go(pinned.men, "WITHDRAW", Vector3(90, 0, 0))
	f.fall_back(pinned.men, Vector3(90, 0, 0), 21.5)
	_check("another place counts at once, without new smoke", _sent(pinned) == 4 and pinned.men[0].brain.to.x > 60.0 and Drill.begun == 1)
	f.stay(both, true)
	_check("those who are there stay, the others go on", calm.held == 1 and pinned.held == 0 and f.fall_back_still(both))
	for m in pinned.men:
		m.position = Vector3(88, 0, 0)
	_check("it ends when all are there", not f.fall_back(pinned.men, Vector3(90, 0, 0), 30.0) and not f.fall_back_still(both))
	f.fall_back(pinned.men, HOME, 40.0)
	f.stay(both)
	_check("an order to stop ends it", pinned.retreat == null and pinned.held == 1 and not f.fall_back_still(both))
	for how in ["MOVE", "ASSAULT"]:
		f.fall_back(pinned.men, HOME, 50.0)
		f.go(pinned.men, how, Vector3(80, 0, 0))
		_check("and so does %s" % how, pinned.retreat == null and not f.fall_back_still(both))
	f.fall_back(pinned.men, HOME, 50.0)
	f.fall_back(pinned.men, HOME, 60.0)
	f.stop_falling_back(pinned.men)
	_check("nobody goes on alone when somebody else leads them", _sent(pinned) == 0)
	f.fall_back(pinned.men, HOME, 100.0)
	_check("it doesn't last for ever", f.fall_back(pinned.men, HOME, 130.0) and not f.fall_back(pinned.men, HOME, 221.0))
	calm.fight = false
	_check("shots are enough, even if they don't know from where", f.fall_back(calm.men, HOME, 0.0, true) and calm.retreat != null)

	var there := _squad(true, HOME + Vector3(0, 0, 10))
	_check("nobody does it who is nearly there", not f.fall_back(there.men, HOME, 0.0) and there.retreat == null)
	var medics := _squad(true)
	medics.medical = true
	_check("nor who can't", not f.fall_back(medics.men, HOME, 0.0) and medics.retreat == null)
	var helps := _squad(true)
	helps.rescuer = {1: helps.men[0].brain}
	for now in [0.0, 8.0, 18.0]:
		f.fall_back(helps.men, HOME, now)
	_check("whoever helps up a wounded man finishes that first", _sent(helps) == 3 and not helps.men[0].brain.to.is_finite())
	f.knows = false
	var old := _squad(true)
	f.go(old.men, "WITHDRAW", HOME)
	_check("if the game has changed, they go the usual way", not f.fall_back(old.men, HOME, 0.0) and old.retreat == null and old.cmd == 2)

	f.knows = true
	var gone := _squad(true, HOME)
	gone.men[3].position = Vector3.ZERO
	f.call_back(gone.men, HOME, 40.0, true)
	_check("one who stayed behind is called, and doesn't stop for a fight", gone.men[3].brain.through and f.flat(gone.men[3].brain.to).distance_to(f.flat(HOME)) < 20.0 and not gone.men[0].brain.to.is_finite())
	print("All good." if _failed == 0 else "%d failed." % _failed)
	quit(mini(_failed, 1))
