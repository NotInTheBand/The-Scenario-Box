extends RefCounted
## Looks after the player's saved war. Our battles don't write it, but losing one hurts, so it is copied
## before every scenario, compared afterwards, and put back if the player asks for that.

const FILE := "user://campaigns/front.json"
const COPIES := "user://scenario_box/war"
const KEEP := 5

var file := FILE
var copies := COPIES
var _before := ""        # fingerprint, "" if there was no war
var _copy := ""


## False if there is a war that couldn't be copied: then better don't start.
## `same`: the scenario begins anew. If the war was changed meanwhile, the copy from before the first time is still the one to offer.
func remember(same := false) -> bool:
	if same and can_put_back() and _copy != "" and _print_of(_copy) == _before:
		return true
	_before = _print_of(file)
	_copy = ""
	if _before == "":
		return not FileAccess.file_exists(file)
	DirAccess.make_dir_recursive_absolute(copies)
	_copy = copies.path_join("%s.json" % _before.left(16))
	if _print_of(_copy) != _before:
		DirAccess.copy_absolute(file, _copy)
	if _print_of(_copy) != _before:
		_copy = ""
		return false
	_tidy()
	return true


func unchanged() -> bool:
	return _print_of(file) == _before


func had_one() -> bool:
	return _before != ""


func can_put_back() -> bool:
	return had_one() and not unchanged()


## Puts the war back as it was before the scenario. The one that is there now is kept beside the copies.
## If it can't be kept, nothing is put back, because it may be the one the player wants.
func put_back() -> bool:
	if _copy == "" or _print_of(_copy) != _before:
		return false
	if unchanged():
		return true
	if FileAccess.file_exists(file):
		var now := _print_of(file)
		var kept := copies.path_join("replaced.json")
		DirAccess.copy_absolute(file, kept)
		if now == "" or _print_of(kept) != now:
			return false
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var part := file + ".part"
	if DirAccess.copy_absolute(_copy, part) != OK or _print_of(part) != _before:
		DirAccess.remove_absolute(part)
		return false
	return DirAccess.rename_absolute(part, file) == OK and unchanged()


func _print_of(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


# The newest few are kept. Only our own copies are ever deleted.
func _tidy() -> void:
	var all := []
	for n in DirAccess.get_files_at(copies):
		if n.length() == 21 and n.ends_with(".json"):
			all.append(copies.path_join(n))
	all.sort_custom(func(a, b): return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	for path in all.slice(KEEP):
		if path != _copy:
			DirAccess.remove_absolute(path)
