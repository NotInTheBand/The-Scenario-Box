extends RefCounted
## Notes what the Box is doing, line by line, so that a crash can be told afterwards, and makes the report that a player can
## copy. Everything stays on this computer. Nothing is sent.
##
## A crash writes no last words. So the file says what is going on while it goes on, and "closed" when the game closes the
## usual way. If that is missing at the next start and something of ours was going on, the last run ended in the middle of it.
## That doesn't say whose fault it was, so the words on the screen don't either.

const MOST_LINES := 600          # in one run. A line that comes every second may not fill the disk
const IN_REPORT := 80            # the last lines, for each of both runs
const LONGEST := 400             # letters in one line
const CLOSED := "closed"
const DOING := "doing: "

var folder := "user://scenario_box/report"
## What was going on when the game stopped last time without closing, "" if it closed or nothing of ours was going on.
var stopped_in := ""

var _file: FileAccess
var _lines := 0
var _before := ""                # the last line, and how often it came
var _times := 0
var _doing := ""


## Opens the notes for this run and looks at how the last one ended.
func open() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var now := folder.path_join("now.txt")
	if FileAccess.file_exists(now):
		stopped_in = _what_was_on(_lines_of(now))
		# Kept until something goes wrong again, so that it can still be copied after a run that went well.
		if stopped_in != "":
			# Copied, not renamed: Windows refuses that while a second copy of the game has it open.
			DirAccess.copy_absolute(now, folder.path_join("stopped.txt"))
	_file = FileAccess.open(now, FileAccess.WRITE)


## The same line for DefiladeSE's log, whose view understands tags. Titles and names in it can come from strangers, so nothing
## in it may be a tag or begin a line of its own.
static func for_log(text: String) -> String:
	return text.replace("[", "(").replace("]", ")").replace("\r", " ").replace("\n", " ")


func note(text: String) -> void:
	text = text.replace("\n", " ").left(LONGEST)
	if text == _before:
		_times += 1
		return
	_repeated()
	_before = text
	_write(text)


## What the player would say is going on, "" for nothing: `The Last Truck, loading the map`.
func doing(what: String) -> void:
	what = what.replace("\n", " ").left(LONGEST)
	if what != _doing:
		_doing = what
		_repeated()
		_before = ""
		_write(DOING + what, true)


func close() -> void:
	if _file != null:
		_repeated()
		_write(CLOSED, true)
		_file.close()
		_file = null


## The whole report as text. `facts` is [[name, value], ...] and stands at the top.
func report(facts: Array) -> String:
	_repeated()
	var out := ["The Scenario Box, report", ""]
	for fact in facts:
		if str(fact[1]) != "":
			out.append("%s: %s" % [fact[0], fact[1]])
	if stopped_in != "":
		out.append("Last time the game stopped during: " + stopped_in)
	for part in [["stopped.txt", "The run that stopped"], ["now.txt", "This run"]]:
		var lines := _lines_of(folder.path_join(part[0]))
		if part[0] == "stopped.txt" and stopped_in == "":
			continue
		out.append_array(["", part[1] + ":"])
		if lines.size() > IN_REPORT:
			out.append("  (%d lines before this)" % (lines.size() - IN_REPORT))
		for line in lines.slice(-IN_REPORT):
			out.append("  " + line)
	return without_names("\n".join(out))


## Without the folders that name the person at the computer: the user folder of the game, and every home folder.
static func without_names(text: String) -> String:
	var ours := ProjectSettings.globalize_path("user://").trim_suffix("/")
	if ours.length() > 3:
		text = text.replacen(ours, "<the game's user folder>").replacen(ours.replace("/", "\\"), "<the game's user folder>")
	var home := RegEx.create_from_string("(?i)([a-z]:[/\\\\]users|/home|/users)[/\\\\][^/\\\\\\n]+")
	return home.sub(text, "<home>", true)


func _repeated() -> void:
	if _times > 0:
		_write("(the same %d more times)" % _times)
	_times = 0


# On the disk at once, because a crash takes along what waits.
func _write(text: String, always := false) -> void:
	if _file == null or _lines >= MOST_LINES and not always:
		return
	_lines += 1
	_file.store_line("%s  %s" % [_time(), text])
	if _lines == MOST_LINES:
		_file.store_line("Too many lines. Only what is going on is noted from here.")
	_file.flush()


static func _time() -> String:
	var s := Time.get_ticks_msec() / 1000
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60]


static func _what_was_on(lines: Array) -> String:
	if lines.is_empty() or str(lines.back()).ends_with("  " + CLOSED):
		return ""
	for i in range(lines.size() - 1, -1, -1):
		var at: int = str(lines[i]).find("  " + DOING)
		if at >= 0:
			return str(lines[i]).substr(at + 2 + DOING.length()).left(LONGEST)
	return ""


# Any mod can write there, so not more than we would have written ourselves.
static func _lines_of(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST_LINES * LONGEST * 5:
		return []
	return Array(f.get_buffer(f.get_length()).get_string_from_utf8().split("\n", false)).map(func(l): return l.left(LONGEST + 40))
