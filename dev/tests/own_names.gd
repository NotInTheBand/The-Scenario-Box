extends SceneTree
## A class of ours with the name of one of Defilade's keeps its whole script from compiling, but only inside the game. An
## update can bring any name. So every new class, enum and the like begins with "Our", which no name of the game should.
## Those in OLDER were compared with the game in December 2026. Don't add to them.

const OLDER := ["Bits", "BoxSign", "Catcher", "Eye", "Fewer", "First", "Ground", "Is", "Mark", "Pane", "Parts", "Ring", "Room", "Scenery", "Shapes", "Shore", "Sign", "Stage",
	"Star", "Sum", "Tick", "UnitSign"]


func _initialize() -> void:
	var name_ := RegEx.create_from_string("(?m)^\\s*(?:static )?(?:class|const|enum|var|func|signal) +([A-Z]\\w*[a-z]\\w*)")
	var wrong := []
	var all := _scripts("res://scenario_box")
	for path in all:
		for found in name_.search_all(FileAccess.get_file_as_string(path)):
			if not found.get_string(1).begins_with("Our") and not found.get_string(1) in OLDER:
				wrong.append("%s in %s" % [found.get_string(1), path])
	print(("ok      " if wrong.is_empty() and all.size() > 100 else "FAILED  ") + "names that Defilade might have, too, in %d scripts: %s" % [all.size(), wrong])
	quit(int(not wrong.is_empty() or all.size() <= 100))


func _scripts(folder: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(folder):
		if f.ends_with(".gd"):
			out.append(folder.path_join(f))
	for f in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(f)))
	return out
