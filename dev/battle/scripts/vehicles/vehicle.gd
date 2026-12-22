class_name Vehicle extends Node3D
enum Kind { TANK = 0, LEOPARD = 7, BMP = 8, BRADLEY = 9, T90 = 12, STRYKER = 19, KOZAK = 21, MAXXPRO = 22 }
var bay := TroopBay.new()
var crew := Crew.new()
class Crew extends RefCounted:
	func seats() -> int: return 2
	func has(_role: int) -> bool: return true
var team := 0
var kind := 0
var dead := false
var heli: Node
var held := false
var goal := Vector3.INF
func stop() -> void: goal = Vector3.INF
func cancel_orders() -> void: goal = Vector3.INF
func order_to(at: Vector3) -> void: goal = at
func _ready() -> void:
	bay.vehicle = self
	add_child(bay)
func live(delta: float) -> void:
	bay.live()
	if not held and goal != Vector3.INF:
		global_position = global_position.move_toward(goal, delta * 6.0)
