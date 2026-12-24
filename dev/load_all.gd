extends SceneTree
# Compiles every script of the mod from text, as DefiladeSE does. pack.py runs it in the unpacked download.


func _init() -> void:
	var files := []
	_find("res://scenario_box", files)
	var bad := 0
	for path in files:
		var made := GDScript.new()
		made.source_code = FileAccess.get_file_as_string(path)
		if made.reload() != OK:
			bad += 1
			print("FAIL   %s doesn't load" % path)
	print("%d scripts, %d don't load" % [files.size(), bad])
	quit(1 if bad or files.is_empty() else 0)


func _find(folder: String, out: Array) -> void:
	for n in DirAccess.get_files_at(folder):
		if n.get_extension() == "gd":
			out.append(folder.path_join(n))
	for n in DirAccess.get_directories_at(folder):
		_find(folder.path_join(n), out)
