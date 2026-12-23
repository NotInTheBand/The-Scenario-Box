extends RefCounted
## Which mods are on, as fingerprints, so that players can see what differs between them. It works that out a file at a time,
## because some mods are large. Nothing of it leaves the computer before the player says so, and then only names,
## versions and fingerprints. Someone who changed this mod can lie here: it helps honest people find a difference.

const CODE := ["gd", "gdc", "pck", "zip", "tscn", "scn", "tres", "res", "gdshader", "gdextension", "dll", "so", "dylib"]     # what can change how a mod plays
const LARGE := 4 * 1024 * 1024       # of a larger file, only its size, beginning and end count
const PART := 256 * 1024
const MOST_MODS := 200
const MOST_FILES := 5000

var done := false                    # false also before `begin`
var code := ""                       # one short code for all of them, "" until done

var _begun := false
var _mods := []                      # [[id, name, version, print]]
var _files := []                     # [index of the mod, folder, path in it]
var _hashes := {}                    # index -> HashingContext


## `mods`: [{"id", "name", "version", "folder"}] of the mods that run, in load order. The list keeps that order, the code doesn't depend on it.
func begin(mods: Array) -> void:
	done = false
	_begun = true
	_mods = []
	_files = []
	_hashes = {}
	for m in mods.slice(0, MOST_MODS):
		var i := _mods.size()
		_mods.append([str(m.id).left(64), str(m.name).left(80), str(m.version).left(24), ""])
		_hashes[i] = HashingContext.new()
		_hashes[i].start(HashingContext.HASH_SHA256)
		_list(i, str(m.folder), "", 0)


## One file further. Call it once in every frame until `done`.
func step() -> void:
	if done or not _begun:
		return
	if not _files.is_empty():
		var f: Array = _files.pop_front()
		_hashes[f[0]].update((f[2].to_lower() + "\n").to_utf8_buffer() + _print_of(f[1].path_join(f[2])))
		return
	for i in _mods.size():
		_mods[i][3] = _hashes[i].finish().hex_encode().left(12)
	var sorted := _mods.duplicate()
	sorted.sort_custom(func(a, b): return a[0] < b[0])
	var all := ""
	for m in sorted:
		all += "%s %s\n" % [m[0], m[3]]
	code = all.sha256_text().left(12)
	_hashes = {}
	done = true


func list() -> Array:
	return _mods.duplicate(true)


## A list from another computer, or [] if anything in it is wrong.
static func read(x) -> Array:
	if not x is Array or x.size() > MOST_MODS:
		return []
	for m in x:
		if not m is Array or m.size() != 4 or not m.all(func(t): return t is String) or m[0] == "" or m[0].length() > 64 or m[1].length() > 80 or m[2].length() > 24 or m[3].length() > 12:
			return []
	return x


## What differs: [{"id", "name", "mine", "theirs", "kind"}]. `mine` and `theirs` are versions, "" for not there.
## `kind`: "missing" (only they have it), "extra" (only I have it), "version", "changed" (same version, other files).
static func differences(mine: Array, theirs: Array) -> Array:
	var out := []
	var here := {}
	for m in mine:
		here[m[0]] = m
	var there := {}
	for m in theirs:
		there[m[0]] = m
		if not here.has(m[0]):
			out.append({"id": m[0], "name": m[1], "mine": "", "theirs": m[2], "kind": "missing"})
		elif here[m[0]][3] != m[3]:
			out.append({"id": m[0], "name": here[m[0]][1], "mine": here[m[0]][2], "theirs": m[2], "kind": "version" if here[m[0]][2] != m[2] else "changed"})
	for m in mine:
		if not there.has(m[0]):
			out.append({"id": m[0], "name": m[1], "mine": m[2], "theirs": "", "kind": "extra"})
	return out


func _list(i: int, folder: String, inside: String, deep: int) -> void:
	var dir := DirAccess.open(folder.path_join(inside))
	if dir == null or deep > 8:
		return
	var names := Array(dir.get_files())
	names.sort()
	for n in names:
		if n.get_extension().to_lower() in CODE and _files.size() < MOST_FILES:
			_files.append([i, folder, inside.path_join(n)])
	var folders := Array(dir.get_directories())
	folders.sort()
	for n in folders:
		if not dir.is_link(n):
			_list(i, folder, inside.path_join(n), deep + 1)


static func _print_of(path: String) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray([0])
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var size := f.get_length()
	h.update(str(size).to_ascii_buffer())
	if size > LARGE:
		h.update(f.get_buffer(PART))
		f.seek(size - PART)
		h.update(f.get_buffer(PART))
	elif size > 0:
		h.update(f.get_buffer(size))
	return h.finish()
