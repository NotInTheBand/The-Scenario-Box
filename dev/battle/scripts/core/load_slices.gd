class_name LoadSlices extends RefCounted
static func build(g: Game, c: MatchConfig) -> void:
	for i in 5:
		await g.get_tree().process_frame
	g._start_match(c)
