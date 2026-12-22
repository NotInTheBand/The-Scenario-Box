class_name SandboxTest extends RefCounted
static var on := false
static func set_guard(u, guard_on: bool) -> void:
	on = on or guard_on
	if guard_on:
		u.set_meta(&"guard", true)
	else:
		u.remove_meta(&"guard")
static func reset() -> void: on = false
