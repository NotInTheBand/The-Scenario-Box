extends RefCounted
## The game's own lobbies and skirmishes, as far as Gods Eye View has to know about them. It only reads, apart from
## `one_window`. Our own lobbies are in lobby.gd and never come up here.

const NEEDS := {
	"core/net_lobby.gd": ["i", "link", "lobby", "state", "members", "rts", "i_am_host", "i_am_owner"],
	"core/steam_link.gd": ["lobby_data", "my_id"],
	"core/lobby_door.gd": ["lets_sit"],
	"core/quick_match.gd": ["is_room"],
	"core/mp_split.gd": ["on"],
	"core/net.gd": ["is_client"],
	"core/replay_play.gd": ["active"],
	"core/match_config.gd": ["mode", "teams"],
	"modes/rts_lobby.gd": ["infantry", "three"],
	"modes/benchmark.gd": ["active"],
	"modes/first_battle_gate.gd": ["on_in"],
}
# Only for words to the others. Without it everything else still works.
const CHAT_NEEDS := {"core/net.gd": ["session", "send_chat", "role"]}
const CHAT_VALUES := {"core/net.gd": {"Role": ["HOST"]}}
# For the page on which a skirmish is started. Without it everything else still works.
const PAGE_NEEDS := {"ui/tester_menu.gd": ["_on_side", "_net_role", "infantry", "three_sides", "many_sides"], "core/solo_split.gd": ["on"]}
const SEATS_NEEDS := {"ui/seats_page.gd": ["on", "lay"]}
const LINE := 120                     # letters the game takes in a line of its chat
const VALUES := {"core/match_config.gd": {"Mode": ["RTS"]}}

var field: RefCounted                # field.gd

var _page_works = null               # whether PAGE_NEEDS are there, and SEATS_NEEDS. Looked up once: the menu is a large script
var _seats_work := false
var _was_split = null                # what the game had before `one_window`


## What an update of the game took away. Then Gods Eye View keeps out of normal skirmishes.
func missing() -> Array:
	return field.missing(NEEDS, VALUES, [])


## What is gone of the page on which a skirmish alone is started. Then nothing is said beforehand.
func missing_page() -> Array:
	return field.missing(PAGE_NEEDS, {}, [])


# --- The lobby ---------------------------------------------------------------------------------

## The number of the normal lobby this player is in, or 0. Not ours, not a quick match, not at the password door.
func lobby() -> int:
	var lb = _lobby()
	return int(lb.lobby) if lb != null else 0


func _lobby():
	var script: GDScript = field.script("core/net_lobby.gd")
	var lb = script.get("i") if script != null else null
	if not is_instance_valid(lb) or not is_instance_valid(lb.link) or int(lb.lobby) == 0 or lb.link.lobby_data(lb.lobby, "game") != "defilade":
		return null
	if field.script("core/quick_match.gd").is_room(lb) or not field.script("core/lobby_door.gd").lets_sit(lb, lb.link.my_id):
		return null
	return lb


## What the match of this lobby is going to be: {"open": START wasn't pressed yet, "here": it runs on this PC, "leads": this player leads the lobby,
## "people": how many are in it, "fits": it's a skirmish of two sides}. Empty without a lobby.
func about_lobby() -> Dictionary:
	var lb = _lobby()
	if lb == null:
		return {}
	var modes: GDScript = field.script("modes/rts_lobby.gd")
	return {"open": lb.state == "open", "here": bool(lb.i_am_host()), "leads": bool(lb.i_am_owner()), "playing": lb.state == "playing", "people": lb.members.size(),
		"fits": bool(lb.rts()) and not modes.infantry(lb) and not modes.three(lb)}


## The page of the main menu on which a skirmish alone is started: {"second": it would run in a second program, "always_here": the game
## never does that with this kind, as with infantry only before version 0.1.275, "sides"}. Empty on every other page, and in a lobby.
func page() -> Dictionary:
	var g = field.game()
	var menu = g.get("tester_menu") if is_instance_valid(g) else null
	if not is_instance_valid(menu) or menu.is_queued_for_deletion() or not menu.visible:
		return {}
	if _page_works == null:
		_page_works = missing_page().is_empty()
		_seats_work = field.missing(SEATS_NEEDS, {}, []).is_empty()
	if not _page_works or menu._on_side != true or int(menu._net_role) != 0 or missing().is_empty() and lobby() != 0:
		return {}
	var sides := 3 if menu.three_sides or int(menu.many_sides) > 0 else 2
	if _seats_work and field.script("ui/seats_page.gd").on():
		sides = int(field.script("ui/seats_page.gd").lay.x)
	var second: GDScript = field.script("core/solo_split.gd")
	return {"second": bool(second.get("on")), "always_here": bool(menu.infantry) and second.get("infantry_on") != true, "sides": sides}


# --- The battle --------------------------------------------------------------------------------

## The normal battle that runs: "skirmish" of two sides, "three" sides, "other" for all else that isn't for us, "" for none.
func battle() -> String:
	# Also where the window only shows it, so that the player hears why the mode isn't for them.
	var g = field.game()
	if not is_instance_valid(g) or g.arena == null or is_instance_valid(g.sandbox) or g.match_over == true or field.menu_is_up():
		return ""
	if field.script("core/replay_play.gd").get("active") or field.script("modes/benchmark.gd").get("active") or field.script("modes/first_battle_gate.gd").on_in(g):
		return "other"
	if int(g.cfg.mode) != field.value("core/match_config.gd", "Mode", "RTS"):
		return "other"
	return "skirmish" if int(g.cfg.teams) == 2 else "three"


## This window only shows a battle that runs somewhere else: at another player, or in a second program on this PC.
func only_shown() -> bool:
	return bool(field.script("core/net.gd").is_client())


## Words of the host for everybody in the match, in the game's own chat: only that reaches players without the Box. False if it can't be.
func say(text: String) -> bool:
	if not field.missing(CHAT_NEEDS, CHAT_VALUES, []).is_empty():
		return false
	var net: GDScript = field.script("core/net.gd")
	var session = net.get("session")
	if not is_instance_valid(session) or int(net.get("role")) != field.value("core/net.gd", "Role", "HOST"):
		return false
	var said := false
	for line in lines(text):
		said = session.send_chat(line) != "" or said
	return said


## A text in pieces that fit into a line of the chat, cut between two words where there is a gap.
static func lines(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	text = " ".join(text.split("\n", false)).strip_edges()
	while text.length() > LINE:
		var at := text.rfind(" ", LINE)
		if at <= 0:
			at = LINE
		out.append(text.left(at).strip_edges())
		text = text.substr(at).strip_edges()
	if text != "":
		out.append(text)
	return out


# --- One window --------------------------------------------------------------------------------

## The game runs a match with others in a second program beside the host's window, and in there nobody could press a key. With this, the next
## match runs in the window itself. `false` puts back what was there.
func one_window(yes: bool) -> void:
	var script: GDScript = field.script("core/mp_split.gd")
	if script == null or yes == (_was_split != null):
		return
	if yes:
		_was_split = script.get("on")
		script.set("on", false)
	else:
		script.set("on", _was_split)
		_was_split = null


func let_go() -> void:
	one_window(false)
