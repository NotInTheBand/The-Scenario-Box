class_name Soldier extends Node3D
var team := 0
var cls := Cls.new()
var dead := false
var downed := false
var surrendered := false
var held := false
var hp := 100.0
var carrier: Vehicle
var brain: Node = SoldierBrain.new()
var game: Game
class Cls:
	var kind := 0
func _ready() -> void:
	brain.soldier = self
	add_child(brain)
func take_damage(amount: float, _from: Node) -> void:
	if SandboxTest.on and has_meta(&"guard"):
		return
	hp -= amount
	if hp <= 0.0 and not dead:
		dead = true
		visible = true
		game.soldiers.erase(self)
		game.retired.append(self)
func live(delta: float) -> void:
	if carrier != null:
		global_position = carrier.global_position
		return
	if not held and brain.goal != Vector3.INF:
		global_position = global_position.move_toward(brain.goal, delta * 4.0)
