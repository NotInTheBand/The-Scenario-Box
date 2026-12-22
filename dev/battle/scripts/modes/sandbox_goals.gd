class_name SandboxGoals extends RefCounted
static func set_kind(cfg: MatchConfig, t: int, k: int) -> void: cfg.goals[t] = k
static func mark_mine(_c: MatchConfig) -> void: pass
static func hold_squad(sq) -> void:
	sq.cmd = 2
	for m in sq.members:
		m.goal = Vector3.INF
