class_name TroopBay extends Node
var vehicle: Vehicle
var inside := []
var claims := []
func can_take() -> bool: return inside.size() + claims.size() < 10
func embark(s: Soldier, _top := false, _walk := true) -> bool:
	inside.append(s)
	s.carrier = vehicle
	return true
func order_aboard(s: Soldier, _direct := false) -> bool:
	claims.append(s)
	s.brain.goal = vehicle.global_position
	return true
func release_claims() -> void: claims.clear()
func unload(_toward := Vector3.INF, only := []) -> int:
	var n := 0
	for s in inside.duplicate():
		if only.is_empty() or s in only:
			inside.erase(s)
			s.carrier = null
			n += 1
	return n
func live() -> void:
	for s in claims.duplicate():
		if s.global_position.distance_to(vehicle.global_position) < 4.0:
			claims.erase(s)
			embark(s)
