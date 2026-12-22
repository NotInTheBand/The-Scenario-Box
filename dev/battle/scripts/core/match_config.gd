class_name MatchConfig extends RefCounted
var mode := 0
var auto_battle := false
var map_seed := 0
var mapgen := ""
var drones := false
var teams := 2
var backdrop := false
var sandbox_armies := []
var graphics := 1
var fps_cap := 60
var ground := 0
var goals := {}
var spawns := {}
func set_factions(_a: int, _b: int) -> void: pass
func forget_sandbox_spawns() -> void: spawns.clear()
func set_sandbox_spawn(t: int, at: Vector3) -> void: spawns[t] = at
func sandbox_spawn(t: int) -> Vector3: return spawns.get(t, Vector3.INF)
func sandbox_placed() -> bool: return spawns.size() == teams
