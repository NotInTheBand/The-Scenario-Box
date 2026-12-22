class_name Shell extends Node3D
func launch(g: Node, _by: Node, _team: int, from: Vector3, _way: Vector3) -> void:
	g.rounds.append(["shell", from])
	queue_free()
