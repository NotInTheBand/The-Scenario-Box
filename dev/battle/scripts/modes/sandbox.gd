class_name Sandbox extends Node
var game: Game
var phase := 0
var units := []
var hand := SandboxHand.new()
var general
var mind := Node.new()
var orders := CanvasLayer.new()
var view := CanvasLayer.new()
var note := CanvasLayer.new()
var build := Node.new()
var _marks: MeshInstance3D
func setup(g: Game) -> void:
	game = g
	hand.setup(self)
	for n in [mind, orders, view, note, build]:
		add_child(n)
	_marks = MeshInstance3D.new()
	_marks.name = "DeployMarks"
	g.add_child(_marks)
func fighting() -> bool: return phase == 1
func apply() -> void: pass
func _open_near(want: Vector3, _t: int) -> Vector3: return want + Vector3(1, 0, 0)
func _set_pose(u: Node3D, at: Vector3, yaw: float) -> void:
	u.global_position = at
	u.rotation.y = yaw
func start() -> void:
	if phase == 1 or not game.cfg.sandbox_placed():
		return
	phase = 1
	game.begin_sandbox_fight()
	game.sandbox_hold(game.soldiers + game.vehicles + game.squads, false)
	if game.cfg.goals.values().any(func(k): return k != 1):
		general = FieldGeneral.new()
		add_child(general)
