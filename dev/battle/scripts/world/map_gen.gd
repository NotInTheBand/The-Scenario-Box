class_name MapGen extends RefCounted
static var active: MapGen
var said := ""
static func from_code(code: String) -> RefCounted:
	return null if code.begins_with("BAD") else MapGen.new()
func code() -> String: return said
