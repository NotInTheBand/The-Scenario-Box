class_name HeavyArtilleryShell extends Node3D
func launch(g: Node, _by: Node, _team: int, from: Vector3, _way: Vector3) -> void:
	g.rounds.append(["heavy_artillery_shell", from])
	queue_free()
