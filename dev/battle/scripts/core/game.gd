class_name Game extends Node3D
# Stands in for the game. The names are those that field.gd calls. What happens behind them is made up here.
var cfg := MatchConfig.new()
var soldiers: Array[Soldier] = []
var vehicles: Array[Vehicle] = []
var squads: Array[Squad] = []
var retired: Array[Soldier] = []
var crates := []
var mortars := []
var stretchers := []
var nests := []
var pits := []
var bombers := []
var _sinking := []
var _labels := []
var _corpse_at := {}
var arena
var cover
var net_game := NetGame.new()
var hud := Hud.new()
var tester_menu: TesterMenu
var pause_menu: Node
var fog: FogOfWar
var shroud: FogShroud
var sandbox: Sandbox
var command: CommandLayer
var player_team := 0
var match_over := false
var winner := -1
var win_reason := ""
var score := [0, 0]
var marks_left := 0          # for the test: what our side forgot to take away
var rounds := []             # for the test: every shell that was fired
var peace := false           # for the test: nobody shoots
var refuse := false          # for the test: the map doesn't load
var sim_time := 0.0
var _cam_pivot := Node3D.new()
var _menu_backdrop := true
var _menu_in_match := false
class NetGame:
	func fingerprint_now() -> Dictionary:
		return {"map": hash(MapGen.active.code()) if MapGen.active != null else 0}
class Hud extends Node:
	var ui_on := false
class Cover:
	var points := []
class Arena:
	var craters := {"count": 0}
func _ready() -> void:
	add_child(_cam_pivot)
	add_child(hud)
	var card := MatchEnd.new()
	card.game = self
	card.name = "MatchEnd"
	add_child(card)
	_menu()
func _menu() -> void:
	tester_menu = TesterMenu.new()
	tester_menu.name = "Menu"
	add_child(tester_menu)
	tester_menu.play_pressed.connect(_play)
	_menu_backdrop = true
func _play(_map: int) -> void:
	var c := MatchConfig.new()
	c.mapgen = tester_menu.gen_code
	tester_menu.queue_free()
	tester_menu = null
	_menu_backdrop = false
	await LoadSlices.build(self, c)
	for t in 2:
		for i in 10:
			_man(t, 0, Vector3(60 - 120 * t, 0, i * 3))
	_open_pause_menu()
func _apply_camera() -> void: pass
func _show_loading(_text: String) -> CanvasLayer:
	var card := CanvasLayer.new()
	add_child(card)
	return card
func _settle_first_frames() -> void:
	await get_tree().process_frame
func _open_pause_menu() -> void:
	pause_menu = Node.new()
	add_child(pause_menu)
func _start_match(c: MatchConfig) -> void:
	cfg = c
	if refuse:
		return
	MapGen.active = MapGen.new()
	MapGen.active.said = c.mapgen
	arena = Arena.new()
	cover = Cover.new()
	_menu_in_match = true
	if c.mode == 7:
		sandbox = Sandbox.new()
		sandbox.name = "Sandbox"
		add_child(sandbox)
		sandbox.setup(self)
	_spawn_round()
func _spawn_round() -> void:
	for u in soldiers + retired:
		if is_instance_valid(u):
			u.queue_free()
	for v in vehicles:
		v.queue_free()
	for s in squads:
		s.queue_free()
	soldiers.clear()
	retired.clear()
	vehicles.clear()
	squads.clear()
	sim_time = 0.0
	if OS.get_environment("STANDIN_LEAK") != "":
		for i in 40:
			var n := Node3D.new()
			n.name = "Leftover"
			add_child(n)
func _man(team: int, kind: int, at: Vector3) -> Soldier:
	var m := Soldier.new()
	m.team = team
	m.cls.kind = kind
	m.game = self
	add_child(m)
	m.global_position = at
	soldiers.append(m)
	return m
func sandbox_hold(nodes: Array, on: bool) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.held = on
func begin_sandbox_fight() -> void:
	if command == null:
		command = CommandLayer.new()
		command.name = "Command"
		add_child(command)
func register_smoke(c: SmokeCloud) -> void:
	rounds.append(["smoke", c.global_position])
func human_team(team: int) -> bool:
	return team == 0
func net_forfeit(win_team: int, reason: String) -> void:
	if match_over:
		return
	match_over = true
	winner = win_team
	win_reason = reason
	score[win_team] += 1
func _quit_to_tester_menu() -> void:
	_spawn_round()
	for n in [sandbox, command, pause_menu]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	for n in get_children():
		if n is MeshInstance3D and not n.is_queued_for_deletion():
			marks_left += 1
		if n is CanvasLayer and not n is MatchEnd:
			n.queue_free()
	sandbox = null
	command = null
	pause_menu = null
	arena = null
	match_over = false
	winner = -1
	_menu_in_match = false
	_menu()
func _physics_process(delta: float) -> void:
	if arena == null:
		return
	sim_time += delta
	if match_over:
		return
	for m in soldiers.duplicate():
		m.live(delta)
	for v in vehicles:
		v.live(delta)
	if not peace and Engine.get_physics_frames() % 30 == 0 and (sandbox == null or sandbox.fighting()):
		for m in soldiers.duplicate():
			for o in soldiers:
				if o.team != m.team and not o.dead and not m.dead and o.global_position.distance_to(m.global_position) < 60 and randf() < 0.05:
					o.take_damage(60.0, m)
					break
