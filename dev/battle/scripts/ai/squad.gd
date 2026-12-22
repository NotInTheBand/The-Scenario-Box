class_name Squad extends Node
var team := 0
var members := []
var waypoints := []
var cmd := 0
var cmd_at := Vector3.ZERO
var objective := Vector3.ZERO
var breach := 0
var breach_at := Vector3.INF
var breach_into := Vector3.INF
var drill := Drill.new()
var sent_alone := {}
var field_order
var held := false
class Drill:
	var firm := false
func alive() -> Array: return members.filter(func(b): return is_instance_valid(b) and not b.soldier.dead)
func centre() -> Vector3: return members[0].soldier.global_position if not members.is_empty() else Vector3.ZERO
func order_move(at: Vector3, _face := Vector3.ZERO) -> void:
	cmd = 1
	cmd_at = at
	objective = at
	for b in alive():
		b.goal = at
func _physics_process(_delta: float) -> void:
	if cmd == 6:
		for b in alive():
			b.goal = objective
