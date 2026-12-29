extends RefCounted
## Everything that calls the game during a battle: starts one, places units, gives orders, hands groups to
## the AI and back, ends the battle and clears the field. It knows units and places, but nothing of stories.
## After an update of the game, this is the file to mend. `missing` says what is no longer there.

const BATTLE := 7        # the kind of battle that holds only what somebody puts into it
const GROUND := 8        # its ground comes from a map code
const STAY := 1          # its goal for a side: stay where you are
const SQUAD := 12        # most men in one squad
const FULL := &"scenario_health"
const RIM := 12.0          # metres from the edge of the map where nobody is put
const CLOSE := 40.0      # metres from which a squad storms. The game ends a storm by itself after a short while


## Men of each kind of unit, in the order in which they are taken when a scenario asks for fewer.
const MEN := {
	"rifles": [0, 0, 1, 0, 3, 0, 4, 0], "mg": [1, 0, 4, 0], "at": [5, 0, 5, 0], "recon": [0, 2, 0, 0],
	"engineers": [10, 10, 10, 10, 10, 10], "mortar": [7, 8, 0, 0], "snipers": [16, 17], "medic": [3],
}
## The game adds the second man itself when the first is placed.
const BRINGS := {7: 8, 14: 15, 16: 17}
## Vehicles of the first and the second faction, by the game's names for them.
const HULLS := {"truck": ["MAXXPRO", "KOZAK"], "apc": ["STRYKER", "STRYKER"], "ifv": ["BRADLEY", "BMP"], "tank": ["LEOPARD", "T90"],
	"artillery": ["ARTILLERY", "GRAD"], "air_defence": ["SAM", "SAM"], "gunship": ["HIND", "HIND"], "helicopter": ["BLACKHAWK", "BLACKHAWK"]}
# Which kind to ask for to get one of these: each side gets its own of it.
const ASK_FOR := {"BTR": "STRYKER", "MTLB": "APC", "T72": "TANK", "BM13": "GRAD", "APACHE": "HIND"}
# Others that come nearest to a word, for vehicles that were there before us.
const ALSO := {"T90M": "tank", "M1A2": "tank", "TANK": "tank", "APC": "truck", "KA52": "gunship", "TOS": "artillery"}
const FLIES := ["HIND", "BLACKHAWK", "KA52"]

const NEEDS := {
	"core/match_config.gd": ["set_factions", "forget_sandbox_spawns", "set_sandbox_spawn", "sandbox_spawn", "sandbox_armies", "mapgen", "teams", "mode", "map_seed", "auto_battle", "graphics", "fps_cap"],
	"core/army.gd": ["total_men"],
	"core/load_slices.gd": ["build"],
	"core/squad_book.gd": ["form", "detach_hull"],
	"modes/sandbox.gd": ["setup", "start", "fighting", "hand", "_open_near", "_set_pose", "game", "phase", "units", "_squads", "_lifted", "_lift_from"],
	"modes/sandbox_ground.gd": ["configure"],
	"modes/sandbox_goals.gd": ["set_kind", "hold_squad", "mark_mine"],
	"modes/sandbox_hand.gd": ["setup", "squad", "drop", "remove"],
	"modes/sandbox_test.gd": ["set_guard", "reset"],
	"ai/field_general.gd": ["setup_group", "idle_step", "storm_at"],
	"ai/squad.gd": ["order_move", "alive", "centre", "cmd", "cmd_at", "objective", "waypoints", "player", "breach", "breach_at", "breach_into", "drill", "sent_alone"],
	"ai/soldier_brain.gd": ["squad", "clear_order"],
	"units/soldier.gd": ["team", "dead", "downed", "surrendered", "brain", "carrier"],
	"vehicles/vehicle.gd": ["team", "dead", "bay", "crew", "order_to", "has_orders", "stop", "cancel_orders"],
	"vehicles/troop_bay.gd": ["order_aboard", "embark", "unload", "release_claims", "can_take", "claimed"],
	"vehicles/vehicle_crew.gd": ["seats", "has", "men"],
	"ui/command.gd": ["select_units", "selected_squad", "selected_men", "selected_vehicles"],
	"ui/fog_of_war.gd": ["setup", "reveal_all", "show_markers"],
	"ui/fog_shroud.gd": ["setup", "reveal_all"],
	"ui/match_end.gd": ["enabled"],
	"fx/smoke_cloud.gd": ["ignite"],
	"world/map_gen.gd": ["from_code"],
	"weapons/mortar_bomb.gd": ["launch"],
	"weapons/shell.gd": ["launch"],
	"weapons/heavy_artillery_shell.gd": ["launch"],
}
## Only for saving in the middle and going on from there.
const SAVE_NEEDS := {
	"core/save_game.gd": ["can_save", "save_now", "load_game", "busy", "last", "pending"],
	"core/save_store.gd": ["root", "use_root", "generations", "delete"],
	"core/game.gd": ["soldiers", "vehicles"],
}
## After a war of the player's the game may go on saving it for a moment, in a second program. Without this nobody waits for that.
const WAR_NEEDS := {"core/solo_split.gd": ["saving_war"]}
const WAR_SAVED := 25.0          # seconds, then it isn't coming any more
## What only a battle with more than two sides needs. The game's own skirmishes have up to six.
const SIDES_NEEDS := {"core/match_config.gd": ["factions", "third_side"], "core/game.gd": ["three_sides_on"]}
## In a match nobody but our own story may place units, see `only_we_place`.
const PLACES := {"squad": 3, "drop": 4, "preset": 3, "drop_rest": 2, "scatter": 4}      # how much each is told
const PLACER := """extends "%s"
var our_turn := false

func squad(t: int, picks: Array, at: Vector3) -> Array:
	return super(t, picks, at) if our_turn else []

func drop(t: int, card: Dictionary, at: Vector3, n: int) -> Array:
	return super(t, card, at, n) if our_turn else []

func preset(t: int, def: int, at: Vector3) -> Array:
	return super(t, def, at) if our_turn else []

func drop_rest(t: int, at: Vector3) -> Array:
	return super(t, at) if our_turn else []

func scatter(t: int, card: Dictionary, c: Vector3, r: float) -> Array:
	return super(t, card, c, r) if our_turn else []
"""
const KEY_NEEDS := {"core/save_ids.gd": ["key_of", "_stamp"]}
const QUIET_HAS := "net_game"           # of the game object, for `clear` in a second program
# Marks and smoke that a window draws by itself. One that an update took away stays until the battle is left, and nothing else happens.
const LAST_ONE := ["_impacts", "_strikes", "_collapse_dust_fx", "_building_fire", "_muzzles", "_plumes", "_barrel_smoke", "_barrel_smoke_below",
	"_cookoffs", "_ricochets", "_lights", "_explosions", "radio", "shouts"]
const FOG_NEEDS := {"ui/fog_shroud.gd": ["_img", "settle", "restore_found"]}
const STORY := &"scenario_story"        # the story, on what the game saves with the battle
const GENERAL := &"scenario_general"    # the group that an AI leads
const GAME_NEEDS := ["_show_loading", "_settle_first_frames", "_open_pause_menu", "_quit_to_tester_menu", "_spawn_round",
	"sandbox_hold", "net_forfeit", "register_smoke", "human_team"]
## What only a skirmish needs that we take over.
const TAKEN_NEEDS := {"core/squad_book.gd": ["make_whole"], "vehicles/vehicle.gd": ["setup", "player", "bay"], "ai/squad.gd": ["player", "objective", "members"]}
const TAKEN_GAME_NEEDS := ["_spawn_squad", "_free_vehicle_spot", "remove_body", "spawn_helicopter"]
const KEPT := &"scenario_kept"
## What the game itself has to hold. Without one of these, an entry that isn't there would be set or read without a word.
const GAME_HAS := ["sandbox", "arena", "tester_menu", "cfg", "hud", "command", "fog", "shroud", "player_team", "sim_time", "winner", "win_reason", "score",
	"_menu_backdrop"]
## Values that are looked up by name, because their numbers can change with an update.
const VALUES := {
	"ai/squad.gd": {"Cmd": ["MOVE", "ASSAULT", "WITHDRAW"]},
	"vehicles/vehicle.gd": {"Kind": ["MAXXPRO", "KOZAK", "STRYKER", "BRADLEY", "BMP", "LEOPARD", "T90", "ARTILLERY", "GRAD", "SAM", "HIND", "BLACKHAWK"]},
}

## For showing a place. Without them a scenario is played all the same, only less conveniently.
const HEIGHT_NEEDS := {"world/terraces.gd": ["y_at"]}
## For finding cover near a point. Without them the AI commander's groups go to the point itself.
const COVER_NEEDS := {"core/game.gd": ["cover"], "ai/cover_system.gd": ["near"], "ai/cover_point.gd": ["position", "protection_from", "is_tree", "carrier"]}
const BEHIND := 0.5              # how much a place has to be turned towards somebody to give cover from them, 0 to 1
## For lying in wait. Without them whoever should hold their fire holds the place like anybody else.
const AMBUSH_NEEDS := {"ai/soldier_brain.gd": ["stance", "hold_here", "_sprung"], "units/soldier.gd": ["concealed"]}
## For finding everybody who lies in wait a place where nobody sees them. Without them each stays where he stands.
const HIDE_NEEDS := {"core/game.gd": ["trench", "arena"], "world/arena.gd": ["growth"], "world/terrain_props.gd": ["trees_near"], "world/trench.gd": ["contains_point"],
	"ai/soldier_brain.gd": ["take_order", "hides"]}
const ALONE := 1.8               # metres between two who hide
const AT_TRUNK := 1.5            # and from a tree. Closer to it a man takes the trunk for his cover, and there he never counts as hidden
const EDGE := 0.6                # from the side of a trench
const CROWN := 2.0               # a smaller tree hides nobody
const WIDE := 3.0                # and one like this is taken first
## For keeping a man in his hide. Left to himself he looks for cover all around his post, and one walked out of a good hide that
## way, to a cover where nobody can hide (seen in the real game, December 2026). So his post is only as large as the hide.
const POST_NEEDS := {"ai/soldier_brain.gd": ["order_radius"]}
const POST := 0.3                # metres
const USUAL_POST := 7.0          # once he fights, he may take cover around it again
const SLIP := 0.1                # metres a hidden man may slip from his spot before he is moved back
const SLIP_BACK := 0.25          # so far at a time, or it would show
const WALKS := &"scenario_walks" # on a man who walks: where he was at the last look, and for how many looks he hasn't moved
const SPOT := &"scenario_spot"   # on a man: where he was when he became hidden
const LOOK_AROUND := [6.0, 18.0] # so far beyond the place somebody may go for a hide. Farther only if there are too few
const IN_IT := 0.7               # whoever is this close to a hide stays where he is
const LOOK_NEEDS := {"core/game.gd": ["look_at_ground"]}
## For an attack from far away. Without them the men only walk there, and stop where they meet somebody.
const ATTACK_NEEDS := {"ai/field_order.gd": ["give_attack", "let_squad_go"], "ai/squad.gd": ["field_order", "team"]}
## For stopping somebody in the middle of a step.
const HALT_NEEDS := {"units/soldier.gd": ["halt", "stop_aiming"]}
## For a prisoner of the scenario, who has his hands up so that nobody shoots at him. Without it he only stands still.
const CAPTIVE_NEEDS := {"units/soldier.gd": ["surrender_now", "release_captivity", "surrendered"]}
const CAPTIVE := &"box_captive"         # the mark on such a man. Whoever gives up in the fight hasn't got it
## For the game's own signs above units, so that our names make way for them. Without it they may lie behind one.
const MARK_NEEDS := {"ui/command.gd": ["_unit_marks"], "ui/unit_marks.gd": ["rects"]}
## For manning the guns that a scenario has built. Without them these stay empty, unless a player sends somebody.
const GUN_NEEDS := {"core/game.gd": ["nests"], "units/mg_nest.gd": ["manned", "order_to_man", "stand_down", "gunner", "walker", "team"], "units/soldier.gd": ["on_gun"]}
## For sending each man by himself when an attack has come to a halt. Without it the squad is only told once more.
const PUSH_NEEDS := {"ai/soldier_brain.gd": ["take_order", "clear_order"]}
## For pulling out of a fight. Without it they are only told where to go, and whoever is under fire stays there.
const BACK_NEEDS := {"ai/tactical_retreat.gd": ["can", "stop", "retreating", "in_contact"], "ai/squad.gd": ["retreat", "rescuer"], "ai/soldier_brain.gd": ["take_order", "clear_order"]}
const BACK_THERE := 25.0         # metres from the place where nobody has to fight their way back any more
const BACK_FIGHT := 180.0        # metres to an enemy they know of: closer than this, going back is a fight
const BACK_SMOKE := 7.0          # seconds at most until the smoke is out
const BACK_COVER := 9.0          # so long one half fires while the other runs
const BACK_ASK := 7.0            # seconds between two looks for those who don't get nearer
const BACK_MOST := 120.0         # after this long it ends, wherever they are
const PUSHED := &"scenario_pushed"     # on a squad whose men have an order each: where to
const OWN_PLACE := 11.0          # metres around it in which each of them may look for cover
const BESIDE := 4.0              # metres between their places
const SENT_TO := &"scenario_attack"    # on an order to attack that is ours: where to
## For `wheel_place`. Without them the goals stay where they are.
const WHEEL_PLACE_NEEDS := {"ui/command.gd": ["_build_ring"], "ui/build_ring.gd": ["open", "_centre", "_r_out"]}
## For the wheel at B, see `colour_wheel`. Without them it stays as it is.
const WHEEL_NEEDS := {"ui/build_ring.gd": ["_look_cols"], "ui/hud_look.gd": [], "ui/dossier.gd": []}
## Its colours: what each is for -> whose colour it is, that one's name, and how solid.
const WHEEL := {
	"COL_BACK": ["ui/hud_look.gd", "SMOKE", -1.0], "COL_EDGE_HOT": ["ui/hud_look.gd", "GOLD", 0.95], "COL_CURRENT": ["ui/hud_look.gd", "GOLD", 0.85],
	"COL_COST": ["ui/hud_look.gd", "GOLD", -1.0], "COL_TRAIN": ["ui/hud_look.gd", "GOLD", -1.0], "COL_TEXT": ["ui/dossier.gd", "INK", -1.0],
	"COL_TEXT_DIM": ["ui/dossier.gd", "DIM", -1.0], "COL_NOTE": ["ui/dossier.gd", "DIM", -1.0], "COL_TEXT_POOR": ["ui/dossier.gd", "MUTE", -1.0],
	"COL_TRAIN_HELD": ["ui/dossier.gd", "MUTE", -1.0], "COL_COST_POOR": ["ui/dossier.gd", "WARN", -1.0]}

var get_game: Callable
var tree: SceneTree
var factions := [0, 1]
var _three_before = null         # whether the player had three sides in the menu for skirmishes, null if nothing was noted

var used := {}            # path -> {name: true}: everything that `missing` was asked for, for care/health.gd
var _scripts := {}
var _has := {}            # what `_can` was asked: list of names -> whether they are all there
var _generals := []
var _back := {}           # squad's id -> {"at", "step", "since", "begun", "first", "asked"}: who is fighting their way back, see `fall_back`
var _guest_on = null      # the ground of a match that somebody else hosts
var _ours = null          # the battle we started. The player can load one of their own over it from the pause menu
var _placer: GDScript     # PLACER, once it was needed
var _lent = null          # in a skirmish that we took over: some of the sandbox's tools, which don't exist there. Units are placed another way
var _ground = null        # and the ground of that skirmish
var _marks = null         # what its tools draw on the ground. It doesn't lie inside of the battle, so it would stay
var _no_saving = null     # see no_saving
var _saves := false       # our own save is being written
var _falling := []        # artillery under way: {from, gap, left, next, place, radius, size}. Each shell is thrown when it is due
var _clock_from := 0.0    # where the game's own clock stood when ours was at zero


## The game, or null once it is gone. Never one that was deleted: the released game crashes when a function with a type returns that.
func game() -> Node:
	var g = get_game.call()
	return g if is_instance_valid(g) else null


## "world/thing.gd", or "world/thing.gd:Part" for a class inside it.
func script(path: String) -> GDScript:
	if not _scripts.has(path) and ":" in path:
		var outer := script(path.get_slice(":", 0))
		_scripts[path] = outer.get_script_constant_map().get(path.get_slice(":", 1)) as GDScript if outer != null else null
	elif not _scripts.has(path):
		var full := "res://scripts/" + path
		_scripts[path] = ResourceLoader.load(full) if ResourceLoader.exists(full) else null
	return _scripts[path]


## What this needs and the game doesn't have. Empty is good. Nothing is started otherwise.
## land.gd asks with lists of its own.
func missing(needs := NEEDS, values := VALUES, game_needs := GAME_NEEDS) -> Array:
	var out := []
	for path in needs:
		used.get_or_add(path, {}).merge(_as_keys(needs[path]))
		var s := script(path)
		if s == null:
			out.append(path)
			continue
		var has := []
		for list in [s.get_script_method_list(), s.get_script_property_list(), s.get_property_list(), s.get_script_signal_list()]:
			for x in list:
				has.append(x["name"])
		for n in needs[path]:
			if not n in has:
				out.append(path + ": " + n)
	for path in values:
		for list in values[path]:
			for n in values[path][list]:
				if script(path) != null and value(path, list, n) < 0:
					out.append("%s: %s.%s" % [path, list, n])
	var g := game()
	used.get_or_add("core/game.gd", {}).merge(_as_keys(game_needs))
	for n in game_needs:
		if g == null or not g.has_method(n):
			out.append("game: " + n)
	for n in GAME_HAS if game_needs == GAME_NEEDS else []:
		if g != null and not n in g:
			out.append("game: " + n)
	return out


static func _as_keys(names: Array) -> Dictionary:
	var out := {}
	for n in names:
		out[n] = true
	return out


## The number behind a name in one of the game's own lists, -1 if there is no such name.
func value(path: String, list: String, n: String) -> int:
	var all = script(path).get_script_constant_map().get(list)
	return all.get(n, -1) if all is Dictionary else -1


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


# --- Start -------------------------------------------------------------------------------------

func knows_code(code: String) -> bool:
	return script("world/map_gen.gd").from_code(code) != null


## Whether a battle can have more than two sides. The game knows that from its own skirmishes, up to six.
func missing_more_sides() -> Array:
	var lost := missing(SIDES_NEEDS, {}, [])
	return lost if not lost.is_empty() or script("core/game.gd").three_sides_on else ["more than two sides are switched off"]


## Loads the ground. False if the game didn't get there. `more`: the armies of the third side and those after it.
## `elsewhere` (settings, picture) -> bool may have another program build it. True: the window is there as a guest, see second.gd.
func start(code: String, words: String, first := 0, second := 1, more := [], elsewhere := Callable()) -> bool:
	var g := game()
	factions = [first, second] + more
	var c = script("core/match_config.gd").new()
	c.mode = BATTLE
	c.auto_battle = true
	c.map_seed = 1
	c.mapgen = code
	script("modes/sandbox_ground.gd").configure(c, GROUND, 0)
	c.set_factions(first, second)
	if not more.is_empty():
		c.factions = factions.duplicate()
		c.teams = factions.size()
		c.third_side = true
	c.sandbox_armies = _no_armies()
	c.graphics = g.cfg.graphics
	c.fps_cap = g.cfg.fps_cap
	script("modes/sandbox_goals.gd").mark_mine(c)
	g._menu_backdrop = false
	if is_instance_valid(g.tester_menu):
		if not more.is_empty():
			note_menu()
		g.tester_menu.queue_free()
	g.tester_menu = null
	if g.hud != null:
		g.hud.ui_on = true
	var card = g._show_loading(words)
	await frames(2)
	var away: bool = elsewhere.is_valid() and await elsewhere.call(c, card)
	if not away:
		await script("core/load_slices.gd").build(g, c)
		await g._settle_first_frames()
	if is_instance_valid(card):
		card.queue_free()
	if away:
		return true
	_ours = g.sandbox
	if not is_open():
		return false
	g._open_pause_menu()
	own_ending(true)
	colour_wheel()
	hide_tools()
	await frames(3)
	return is_open()


## The game's own pause menu. If an update changes it, there is only no bar of ours above it.
func pause_menu_is_open() -> bool:
	var g := game()
	var menu = g.get("pause_menu") if is_instance_valid(g) else null
	return is_instance_valid(menu) and menu.get("is_open") == true


## Whether it is open now. Without it nobody could end a pause of ours.
func open_pause_menu() -> bool:
	var menu = game().get("pause_menu") if is_open() else null
	if not pause_menu_is_open() and is_instance_valid(menu) and menu.has_method("open"):
		menu.open()
	return pause_menu_is_open()


## Before a battle starts over or ends by our buttons, so that the menu doesn't stay on top of it.
func close_pause_menu() -> void:
	if pause_menu_is_open() and game().pause_menu.has_method("close"):
		game().pause_menu.close()


## The game's own closing card stays away while a scenario shows its own.
func own_ending(ours: bool) -> void:
	script("ui/match_end.gd").enabled = not ours


## Gives the wheel at B its colours where they are plain black: a player saw a black disc with black words (real game, December
## 2026). A colour that is there stays, and so does one that we can't find.
func colour_wheel() -> void:
	if not _can(WHEEL_NEEDS):
		return
	var wheel := script("ui/build_ring.gd")
	var colours = wheel.get("_look_cols")
	if not colours is Dictionary or colours.is_read_only():
		return
	for part in WHEEL:
		var key = wheel.get(part)
		if not key is Color or not _is_black(colours.get(key)):
			continue
		var right = script(WHEEL[part][0]).get(WHEEL[part][1])
		if right is Color and not _is_black(right):
			colours[key] = right if WHEEL[part][2] < 0.0 else Color(right, WHEEL[part][2])


## Where the wheel at B is open on the screen: x and y of its middle, z how far it reaches. z is 0 while there is none.
func wheel_place() -> Vector3:
	var g := game()
	var command = g.get("command") if is_instance_valid(g) else null
	if not is_instance_valid(command) or not _can(WHEEL_PLACE_NEEDS):
		return Vector3.ZERO
	var wheel = command.get("_build_ring")
	if not is_instance_valid(wheel) or wheel.get("open") != true:
		return Vector3.ZERO
	var at: Vector2 = wheel.get_global_transform_with_canvas() * wheel.get("_centre")
	return Vector3(at.x, at.y, float(wheel.get("_r_out")))


static func _is_black(c) -> bool:
	return c is Color and c.r == 0.0 and c.g == 0.0 and c.b == 0.0


## In the second program the game itself has loaded the ground for a battle of ours (second.gd).
func take_ground(first: int, second: int, more := []) -> bool:
	factions = [first, second] + more
	_ours = game().sandbox
	own_ending(true)
	hide_tools()
	return is_open()


## In the battle of a host, on another computer. Nothing here was started by us, but its ground is ours to build on.
func is_guest() -> void:
	_guest_on = game().arena
	colour_wheel()


## Whether our battle is still the one on the field.
func is_open() -> bool:
	var g := game()
	if _guest_on != null:
		return is_instance_valid(g) and is_instance_valid(_guest_on) and is_same(g.arena, _guest_on)
	if _lent != null:
		return is_instance_valid(g) and is_same(g.arena, _ground) and g.match_over != true
	return g != null and is_instance_valid(g) and is_instance_valid(g.sandbox) and is_same(g.sandbox, _ours) and g.arena != null


func _no_armies() -> Array:
	var army := script("core/army.gd")
	return factions.map(func(_f): return army.new())


## Hides the game's tools for placing units, with their keys.
func hide_tools() -> void:
	var sb = game().sandbox
	if not is_instance_valid(sb):
		return
	for n in ["", "mind", "orders", "view", "note", "build"]:
		var part = sb if n == "" else sb.get(n)
		if not is_instance_valid(part) or not part is Node:
			continue
		part.set_process(false)
		part.set_process_input(false)
		part.set_process_unhandled_input(false)
		part.set_process_unhandled_key_input(false)
		part.set_process_shortcut_input(false)
		for layer in [part] + part.get_children():
			if layer is CanvasLayer:
				layer.visible = false
				layer.set_process(false)
				layer.set_process_input(false)
	if is_instance_valid(sb.get("_marks")):
		_marks = sb._marks
		_marks.visible = false


# --- A battle that somebody else started ---

# What has the sandbox's tools: our own battle, or what lies beside a skirmish.
func _stage():
	return _lent if _lent != null else game().sandbox


## Whether a normal battle runs that isn't ours.
# Never on a joined computer: whatever it changed there, the host wouldn't know of.
func foreign_battle() -> bool:
	var g := game()
	var net := script("core/net.gd")
	return net != null and net.has_method("is_client") and not net.is_client() and is_instance_valid(g) and g.arena != null and not is_instance_valid(g.sandbox) and g.match_over != true and not menu_is_up()


## Whether this program only shows a battle that runs somewhere else: at another player, or in a second process on this computer.
## Whatever we changed here would be gone with the next picture.
func only_shown() -> bool:
	var net := script("core/net.gd")
	return net != null and net.has_method("is_client") and net.is_client()


func led_by_people(team: int) -> bool:
	return game().human_team(team)


## From now on we may place and lead units in the battle that runs. It goes on as it is.
func adopt() -> bool:
	if not foreign_battle() or only_shown():
		return false
	_ground = game().arena
	_lent = script("modes/sandbox.gd").new()
	_lent.game = game()
	_lent.phase = value("modes/sandbox.gd", "Phase", "FIGHT")
	for t in game().cfg.teams:
		_lent.units.append([])
		_lent._squads.append([])
		_lent._lifted.append(true)      # nobody waits for a starting place, so the game doesn't move one
		_lent._lift_from.append(Vector3.INF)
	_lent.hand = script("modes/sandbox_hand.gd").new()
	_lent.hand.setup(_lent)
	return true


## The code from which the land of this battle was made, or "" if it's one of the game's own maps.
func map_code() -> String:
	return str(game().cfg.mapgen).strip_edges()


## Lets go of it. Everything stays as it is, and the game's own general may lead everybody on its sides again.
func release() -> void:
	if is_instance_valid(game()):
		for sq in game().squads:
			if is_instance_valid(sq) and sq.has_meta(KEPT):
				sq.remove_meta(KEPT)
				sq.remove_meta(&"stage_hold")
	if is_instance_valid(_lent):
		_lent.free()
	_lent = null
	_ground = null
	_generals.clear()
	_back.clear()
	_falling.clear()


## In a skirmish: whether the game's own general keeps its hands off these. It leads everybody on a side that no person leads, and
## for vehicles there is no way to tell it.
func keep_from_general(units: Array, on: bool) -> void:
	for sq in squads_of(there(units)):
		if on and not sq.has_meta(&"stage_hold"):
			sq.set_meta(&"stage_hold", true)
			sq.set_meta(KEPT, true)
		elif not on and sq.has_meta(KEPT):
			sq.remove_meta(&"stage_hold")
			sq.remove_meta(KEPT)


# One squad in a skirmish. The game tells joined players about it by itself.
func _squad_there(team: int, kinds: Array, at: Vector3) -> Array:
	var g := game()
	var were := {}
	for m in g.soldiers:
		were[m] = true
	var squads := {}
	for sq in g.squads:
		squads[sq] = true
	g._spawn_squad(team, g.squads.size(), free_near(at, team), kinds)
	for sq in g.squads:
		if not squads.has(sq):
			sq.objective = at
			if g.human_team(team):
				script("core/squad_book.gd").make_whole(g, sq)
				_for_a_person("person_squad", [g, sq])
	return g.soldiers.filter(func(m): return not were.has(m))


func _vehicle_there(team: int, kind: int, at: Vector3) -> Array:
	var g := game()
	if FLIES.any(func(hull): return value("vehicles/vehicle.gd", "Kind", hull) == asked_as(kind)):
		var own: bool = kind == value("vehicles/vehicle.gd", "Kind", "HIND")      # the one of this side
		var flies = g.spawn_helicopter(team, free_vehicle_spot(at), Vector3.INF, -1 if own else kind)
		return [flies] if flies != null else []
	var v = script("vehicles/vehicle.gd").new()
	g.add_child(v, true)
	v.setup(g, kind, team, free_vehicle_spot(at), Vector3(-at.x, 0.0, -at.z).normalized() if flat(at) != Vector2.ZERO else Vector3.FORWARD)
	v.player = g.human_team(team)
	g.vehicles.append(v)
	return [v]


func free_vehicle_spot(at: Vector3) -> Vector3:
	var p = game()._free_vehicle_spot(at, [])
	return p if p is Vector3 and p != Vector3.INF else at


# The game marks what a person leads, so that its own AI leaves it alone.
func _for_a_person(what: String, with: Array) -> void:
	var seat = game().get_script().get_script_constant_map().get("RTS_SEAT")
	if seat is GDScript and seat.has_method(what):
		seat.callv(what, with)


func _remove_there(units: Array) -> void:
	var g := game()
	for u in units:
		if is_man(u):
			g.remove_body(u)
			continue
		if is_instance_valid(u.bay):
			u.bay.release_everyone()
		g.vehicles.erase(u)
		if is_instance_valid(g.command):
			g.command.selected_vehicles.erase(u)
		u.queue_free()
	for sq in g.squads.duplicate():
		if is_instance_valid(sq) and sq.members.is_empty():
			g.squads.erase(sq)
			sq.queue_free()


## Everybody on the field: squads as lists of men, and vehicles one by one, as [[team, units]]. Without those that `but` is true for.
func squads_and_vehicles(but: Callable) -> Array:
	var out := []
	for sq in game().squads:
		if not is_instance_valid(sq):
			continue
		var men: Array = able(sq.alive().map(func(b): return b.body)).filter(func(u): return not but.call(u))
		if not men.is_empty():
			out.append([men[0].team, men])
	for v in able(game().vehicles):
		if not but.call(v):
			out.append([v.team, [v]])
	return out


## Takes a mark of ours from everybody.
func wipe(mark: StringName) -> void:
	for u in there(Array(game().soldiers) + Array(game().vehicles)):
		if u.has_meta(mark):
			u.remove_meta(mark)


## Whether the player at this computer leads this side.
func own_team() -> int:
	return int(game().player_team)


## Where the game's own signs above units lie on the screen, as Rect2.
func marks_there() -> Array:
	var g := game()
	if g == null or not is_instance_valid(g.command) or not _can(MARK_NEEDS) or not is_instance_valid(g.command._unit_marks):
		return []
	return g.command._unit_marks.rects()


## Lets the battle begin. Nobody has orders of their own: every side stays where it is.
func begin() -> bool:
	var g := game()
	for t in g.cfg.teams:
		if g.cfg.sandbox_spawn(t) == Vector3.INF:
			g.cfg.set_sandbox_spawn(t, Vector3.LEFT.rotated(Vector3.UP, TAU * t / g.cfg.teams) * 60.0)
		script("modes/sandbox_goals.gd").set_kind(g.cfg, t, STAY)
	g.sandbox.start()
	hide_tools()
	return g.sandbox.fighting()


## Battle time. It stands still in a pause. The game's own clock never goes back: not on the same ground, not in the next battle.
## The story and the screens count from the beginning of a scenario, so `set_clock` says where they are.
func clock() -> float:
	return float(game().sim_time) - _clock_from


func set_clock(at: float) -> void:
	_clock_from = float(game().sim_time) - at


# --- Looking -----------------------------------------------------------------------------------

func _can(needs: Dictionary) -> bool:
	if not _has.has(needs):
		_has[needs] = missing(needs, {}, []).is_empty()
	return _has[needs]


## How high the ground is there, 0 if the game can't say.
func height_at(at: Vector3) -> float:
	return float(script("world/terraces.gd").y_at(Vector3(at.x, 0.0, at.z))) if _can(HEIGHT_NEEDS) else 0.0


func can_look() -> bool:
	return _can(LOOK_NEEDS)


func knows_cover() -> bool:
	return _can(COVER_NEEDS)


## The places around a point where a man can get behind something, as [Vector2], or none if the game can't say. `foe`: only
## those that help against somebody there. It only reads. Vehicles drive off, so what is beside them doesn't count.
func cover_near(at: Vector3, radius: float, foe := Vector3.INF, trees := true) -> Array:
	var out := []
	if not knows_cover() or game() == null or game().cover == null:
		return out
	for p in game().cover.near(at, radius):
		if is_instance_valid(p.carrier) or flat(p.position).distance_to(flat(at)) > radius or not trees and p.is_tree():
			continue
		if not foe.is_finite() or p.is_tree() or p.protection_from(foe) >= BEHIND:      # a man goes round a tree as he needs it
			out.append(flat(p.position))
	return out


## Turns the player's view to a place: when a battle begins, and later only when the player asks for it.
func look_at(at: Vector3) -> void:
	if can_look() and game() != null:
		game().look_at_ground(Vector3(at.x, 0.0, at.z))


# --- Units -------------------------------------------------------------------------------------

## Which men "rifles:6" are: a list of squads, each a list of kinds.
## `own` are the kinds of a unit type that chose its men.
static func squads_for(kind: String, count: int, own := []) -> Array:
	var all: Array = MEN.get(kind, []) if own.is_empty() else own
	if all.is_empty():
		return []
	if count <= 0:
		count = all.size()
	var men := []
	for i in count:
		men.append(all[i] if i < all.size() else 0)
	var parts := ceili(float(count) / SQUAD)
	var out := []
	var from := 0
	for i in parts:
		var to := (i + 1) * count / parts
		if to < count and BRINGS.get(men[to - 1], -1) == men[to]:     # two who belong together stay together
			to += 1
		out.append(men.slice(from, to))
		from = to
	return out


## One squad. They stand still until they are let go.
func place_squad(team: int, kinds: Array, at: Vector3) -> Array:
	if _lent != null:
		return _landed(_squad_there(team, kinds, at))
	var picks := []
	var brought := []
	for k in kinds:
		if k in brought:
			brought.erase(k)
			continue
		picks.append([{"kind": k, "hull": -1, "men": 1}, 1])
		if BRINGS.has(k):
			brought.append(BRINGS[k])
	return _landed(_by_us("squad", [team, picks, free_near(at, team)]))


## `hull` is one of the names in HULLS, for either side. Without it, each side gets its own.
func place_vehicle(team: int, kind: String, at: Vector3, hull := "") -> Array:
	return place_hull(team, hull_number(team, kind, hull), at)


## What the game calls the vehicle that this side gets for a word such as "tank".
func hull_number(team: int, kind: String, hull := "") -> int:
	return value("vehicles/vehicle.gd", "Kind", hull if hull != "" else HULLS[kind][1 if factions[team] == 1 else 0])


## What has to be asked for so that a vehicle of this kind comes.
func asked_as(number: int) -> int:
	for hull in ASK_FOR:
		if value("vehicles/vehicle.gd", "Kind", hull) == number:
			return value("vehicles/vehicle.gd", "Kind", ASK_FOR[hull])
	return number


## The word that comes nearest to this kind of vehicle.
func word_for(number: int) -> String:
	var kind := asked_as(number)
	for word in HULLS:
		if HULLS[word].any(func(hull): return asked_as(value("vehicles/vehicle.gd", "Kind", hull)) == kind):
			return word
	for hull in ALSO:
		if value("vehicles/vehicle.gd", "Kind", hull) == kind:
			return ALSO[hull]
	return "truck"


func _by_us(how: String, with: Array) -> Array:
	var hand = _stage().hand
	var kept: bool = hand.get("our_turn") is bool
	if kept:
		hand.our_turn = true
	var made: Array = hand.callv(how, with)
	if kept:
		hand.our_turn = false
	return made


## For a match with others, before the story places anybody: units come only from it and from whoever may use Gods Eye View. Not
## in a battle alone, because the game's own saves don't know this part. False if this version of the game has it differently.
func only_we_place() -> bool:
	var sb = _stage()
	var theirs := script("modes/sandbox_hand.gd")
	if not is_instance_valid(sb) or sb.get("hand") == null or theirs == null:
		return false
	var know := {}
	for one in theirs.get_script_method_list():
		know[one.name] = one.args.size()
	if not PLACES.keys().all(func(n: String) -> bool: return know.get(n) == PLACES[n]):
		return false
	if sb.hand.get("our_turn") is bool:
		return true
	if _placer == null:
		_placer = GDScript.new()
		_placer.source_code = PLACER % theirs.resource_path
		if _placer.reload() != OK:
			_placer = null
			return false
	var ours = _placer.new()
	for one in sb.hand.get_property_list():          # it goes on from where the game's own was
		if one.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			ours.set(one.name, sb.hand.get(one.name))
	sb.hand = ours
	for units in sb.units:          # the story hasn't placed anybody yet, so whoever stands there isn't from us
		if not units.is_empty():
			sb.hand.remove(units.duplicate())
	return true


## False for a few kinds that can be in a battle, but can't be placed.
func can_place(number: int) -> bool:
	return _lent != null or asked_as(number) in script("core/army.gd").get_script_constant_map().get("HULL_KIND", [])


## `number` is what the game calls this kind of vehicle.
func place_hull(team: int, number: int, at: Vector3) -> Array:
	if _lent != null:
		return _landed(_vehicle_there(team, number, at))
	var rows: Array = script("core/army.gd").get_script_constant_map().get("HULL_KIND", [])
	var row := rows.find(asked_as(number))
	if row < 0:
		return []
	return _landed(_by_us("drop", [team, {"kind": 0, "hull": row, "men": 1}, free_near(at, team), 1]))


## Before the fight the game keeps the sides apart. Later whoever sends somebody means the very place, also close to the enemy.
func free_near(at: Vector3, team: int) -> Vector3:
	if _lent != null or _stage().fighting():
		return open_near(at)
	var p = game().sandbox._open_near(at, team)
	return p if p is Vector3 and p != Vector3.INF else at


## Who arrives during the fight is held still at first, too.
func _landed(units: Array) -> Array:
	if _lent != null:
		stay(units)                # nobody holds them here
		return units
	if _stage().fighting():
		hold_still(units, false)
		stay(units)
	if _lent != null:
		_lent.units = _lent.units.map(func(_x): return [])     # or removing somebody would move where a side comes from
	return units


## The nearest place where somebody can stand: on the map, not in a wall, not in water. The same place if there is none.
func open_near(at: Vector3, room := 0.0) -> Vector3:
	at = inside(at)
	if is_open_ground(at, room):
		return at
	for ring in range(1, 16):
		var n := maxi(8, ring * 6)
		for i in n:
			var p := inside(at + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / n) * ring * 2.5)
			if is_open_ground(p, room):
				return p
	return at


func is_open_ground(at: Vector3, room := 0.0) -> bool:
	var g := game()
	if g.arena != null and _waters(g.arena).any(func(w) -> bool: return is_instance_valid(w) and w.has_method("wet") and w.wet(flat(at), maxf(room, 1.0))):
		return false
	var map = g.get("map")
	if map == null or not map.has_method("is_solid_world"):
		return true
	if map.is_solid_world(at):
		return false
	return room <= 0.0 or range(8).all(func(i): return not map.is_solid_world(at + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * room))


# All the water on the map, in case there is ever more than one.
static func _waters(arena) -> Array:
	return arena.water_views() if arena.has_method("water_views") else [arena.get("water")]


## The same place, or the nearest one on the map.
func inside(at: Vector3) -> Vector3:
	var half = game().arena.get("half") if game().arena != null else null
	var most: float = half - RIM if half is float or half is int else INF
	return Vector3(clampf(at.x, -most, most), at.y, clampf(at.z, -most, most))


## Remembers how healthy they were when they came, so that healing gives them no more and no less. Own unit types and
## the difficulty change it.
func note_health(units: Array) -> void:
	for u in there(units):
		u.set_meta(FULL, u.hp)


static func full_health(u) -> float:
	return u.get_meta(FULL, u.hp)


## Everybody on the field who isn't dead, whoever brought them.
func on_field() -> Array:
	return there(Array(game().soldiers) + Array(game().vehicles)).filter(func(u): return not u.dead)


func hold_still(units: Array, on: bool) -> void:
	var here := there(units)
	var all := here + squads_of(here)
	# Whoever is let go in a skirmish would belong to the game's AI from then on.
	var led := all.map(func(x): return x.get("player"))
	game().sandbox_hold(all, on)
	if _lent != null and not on:
		for i in all.size():
			if led[i] != null:
				all[i].player = led[i]
	# Whoever was walking would go on to where they were told last.
	if on and _can(HALT_NEEDS):
		for u in able(here):
			if is_man(u) and not is_instance_valid(u.carrier):
				u.halt()
				u.stop_aiming()


## Prisoners from the start: hands up, and to the game nobody whom a guard has to fight. `on` false sets them free, with their weapon.
func hold_captive(units: Array, on: bool) -> void:
	if not _can(CAPTIVE_NEEDS):
		return
	for u in there(units):
		if not is_man(u) or u.dead:
			continue
		if on and not u.downed and not is_instance_valid(u.carrier) and not (u.surrendered and not u.has_meta(CAPTIVE)):
			u.set_meta(CAPTIVE, true)
			u.surrender_now()
		elif not on and u.has_meta(CAPTIVE):
			u.remove_meta(CAPTIVE)
			u.release_captivity(true)


## Whether this man has given up in the fight, so that he is lost to his group. A prisoner of the scenario isn't.
static func gave_up(u) -> bool:
	return u.surrendered and not u.has_meta(CAPTIVE)


## Units that still exist, dead or not.
static func there(units: Array) -> Array:
	return units.filter(func(u): return is_instance_valid(u) and not u.is_queued_for_deletion())


## Units that can still fight.
static func able(units: Array) -> Array:
	var out := []
	for u in units:
		if is_instance_valid(u) and not u.is_queued_for_deletion() and not u.dead and not (is_man(u) and (u.downed or gave_up(u))):
			out.append(u)
	return out


## Whether this man lies wounded and could still be helped up.
static func may_get_up(u) -> bool:
	return is_instance_valid(u) and not u.is_queued_for_deletion() and is_man(u) and u.downed and not u.dead and not gave_up(u)


static func is_man(u) -> bool:
	return "brain" in u


## The game puts riflemen in the seats of dead crews. Such a man counts in his own group, not here again.
static func crew_of(vehicle) -> int:
	if vehicle.crew == null or not is_instance_valid(vehicle.crew):
		return 0
	return range(vehicle.crew.seats()).filter(func(i): return vehicle.crew.has(i) and not _is_ours(vehicle.crew.men[i])).size()


static func _is_ours(man) -> bool:
	return is_instance_valid(man) and man.has_meta(&"scenario_group")


# At the wheel or the gun, not a passenger.
static func _is_crew(man) -> bool:
	var v = man.carrier
	return is_instance_valid(v) and v.crew != null and is_instance_valid(v.crew) and man in v.crew.men


static func squads_of(units: Array) -> Array:
	var out := []
	for u in units:
		if is_man(u) and is_instance_valid(u.brain):
			var sq = u.brain.squad
			if is_instance_valid(sq) and not sq in out:
				out.append(sq)
	return out


static func flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


static func middle(units: Array) -> Vector3:
	return average(able(units))


static func average(units: Array) -> Vector3:
	var sum := Vector3.ZERO
	for u in units:
		sum += u.global_position
	return sum / maxf(units.size(), 1.0)


## `degrees` clockwise from north, as on the map.
func turn(units: Array, degrees: float) -> void:
	for u in there(units):
		_stage()._set_pose(u, u.global_position, -deg_to_rad(degrees))


## Puts somebody at a place at once. `settle` afterwards moves them out of walls and off each other.
func stand(u, at: Vector3, degrees: float) -> void:
	_stage()._set_pose(u, at, -deg_to_rad(degrees))


func settle(units: Array) -> void:
	_stage()._settle(units)


## Their squads hear where these enemies are: [[man, place]]. watch.gd has the names this needs.
func tell(units: Array, known: Array) -> void:
	var now: float = script("core/sim_clock.gd").ms() * 0.001 if not known.is_empty() else 0.0
	for sq in squads_of(able(units)):
		for x in known:
			sq.report_contact(x[0], x[1], now, null)


## A person who may not die.
func protect(man, on: bool) -> void:
	script("modes/sandbox_test.gd").set_guard(man, on)


## Takes units away. Nobody counts as dead.
func remove(units: Array) -> void:
	if _lent != null:
		return _remove_there(there(units))
	_stage().hand.remove(there(units))


## Leaves only what the player may lead in their selection. True if they had chosen somebody and nobody is left.
func only_select(may: Callable) -> bool:
	var c = game().command
	if not is_instance_valid(c):
		return false
	var men: Array = c.selected_men.duplicate()
	var sq = c.selected_squad()
	if is_instance_valid(sq):
		men.append_array(sq.alive().filter(func(b): return not b in men))
	var keep_men := men.filter(func(b): return is_instance_valid(b) and may.call(b.body))
	var hulls: Array = c.selected_vehicles.duplicate()
	var keep_hulls := hulls.filter(func(v): return is_instance_valid(v) and may.call(v))
	if keep_men.size() < men.size() or keep_hulls.size() < hulls.size():
		c.select_units(keep_men, keep_hulls, false)
		return keep_men.is_empty() and keep_hulls.is_empty()
	return false


# --- Orders ------------------------------------------------------------------------------------

## With `but_back` those who are still fighting their way back go on.
func stay(units: Array, but_back := false) -> void:
	for sq in squads_of(able(units)):
		if but_back and _is_falling_back(sq):
			continue
		_let_go_of(sq)
		var on_foot: Array = sq.alive().filter(func(b): return not is_instance_valid(b.body.carrier)).map(func(b): return b.body)
		script("modes/sandbox_goals.gd").hold_squad(sq)
		# The game holds no squad of which somebody sits in a vehicle, and the others would walk on.
		if not on_foot.is_empty() and on_foot.size() < sq.alive().size():
			sq.order_move(average(on_foot))
	for u in able(units):
		if not is_man(u) and u.get("heli") == null:
			u.stop()


## Whoever of these men is farther than `radius` from a place comes back to where the others are. Gunners stay at their guns.
## `through`: they don't stop for a fight on the way.
func call_back(men: Array, at: Vector3, radius: float, through := false) -> void:
	if not _can(PUSH_NEEDS):
		return
	var here: Array = on_foot(men).filter(func(m): return is_instance_valid(m.brain) and m.get("on_gun") == null)
	var near: Array = here.filter(func(m): return flat(m.global_position).distance_to(flat(at)) <= radius)
	# If most stand elsewhere, that is where they are to be: the way to the place itself may be shut.
	if near.size() * 2 <= here.size():
		return
	for i in here.size():
		if not here[i] in near:
			var beside := Vector2.from_angle(i * 2.4) * minf(BESIDE, radius * 0.5)
			var to := Vector3(at.x + beside.x, 0.0, at.z + beside.y)
			if through:
				here[i].brain.take_order(to, null, OWN_PLACE, true)
			else:
				here[i].brain.take_order(to)


## Sends somebody of these men to every gun of theirs around this place that nobody has.
func man_guns(men: Array, at: Vector3, radius: float) -> void:
	if not _can(GUN_NEEDS):
		return
	var free: Array = on_foot(able(men)).filter(func(m): return m.on_gun == null)
	for gun in game().nests:
		if free.is_empty():
			return
		if not is_instance_valid(gun) or gun.team != free[0].team or gun.manned() or is_instance_valid(gun.walker) or \
				flat(gun.global_position).distance_to(flat(at)) > radius:
			continue
		# Whoever leads a squad goes only if nobody else is left.
		var best = null
		var least := INF
		for m in free:
			var far: float = m.global_position.distance_to(gun.global_position) + (10000.0 if _leads(m) else 0.0)
			if far < least:
				least = far
				best = m
		if gun.order_to_man(best, best.brain, true):
			free.erase(best)


static func _leads(man) -> bool:
	var sq = man.brain.squad if is_instance_valid(man.brain) else null
	return is_instance_valid(sq) and sq.get("leader") == man.brain


## Whoever of these men stands at a gun lets go of it, or they would stay behind.
func leave_guns(men: Array) -> void:
	if not _can(GUN_NEEDS):
		return
	for gun in game().nests:
		if is_instance_valid(gun) and is_instance_valid(gun.gunner) and gun.gunner in men:
			gun.stand_down()


## Where nobody sees a man who keeps still, around a place: in a trench, under a tree that has leaves or needles, or behind something. As [Vector2],
## with room between them and none where somebody else stands.
func hides_near(at: Vector3, radius: float, but := [], crown := CROWN) -> Array:
	var out := []
	if not _can(HIDE_NEEDS) or game().arena == null:
		return out
	var taken := {}               # square of ALONE -> [Vector2]
	for u in on_foot(Array(game().soldiers)):
		if not u in but:
			_has_room(taken, flat(u.global_position))
	var middle_ := flat(at)
	var trench = game().trench
	if is_instance_valid(trench):
		var steps := int(radius)
		for x in range(-steps, steps + 1):
			for z in range(-steps, steps + 1):
				var spot := middle_ + Vector2(x, z)
				if Vector2(x, z).length() <= radius and trench.contains_point(Vector3(spot.x, 0.0, spot.y)) \
						and _is_free_of(taken, spot) and _well_inside(trench, spot) and _has_room(taken, spot):
					out.append(spot)
	var growth = game().arena.growth
	if is_instance_valid(growth):
		for tree in growth.trees_near(Vector3(at.x, 0.0, at.z), radius):
			if tree.crown >= crown and script("ai/soldier_brain.gd").hides(tree.id):
				var trunk := flat(tree.p)
				var spot := trunk + (middle_ - trunk).normalized() * AT_TRUNK
				if _has_room(taken, spot):
					out.append(spot)
	for spot in cover_near(at, radius, Vector3.INF, false):      # who stands at a trunk never counts as hidden
		if _has_room(taken, spot):
			out.append(spot)
	return out


# Not at the very edge, where a man might stand above it.
static func _well_inside(trench, spot: Vector2) -> bool:
	return [Vector2(EDGE, 0), Vector2(-EDGE, 0), Vector2(0, EDGE), Vector2(0, -EDGE)].all(func(by):
		return trench.contains_point(Vector3(spot.x + by.x, 0.0, spot.y + by.y)))


# Notes the spot as taken if nobody is too close to it.
static func _has_room(taken: Dictionary, spot: Vector2) -> bool:
	if not _is_free_of(taken, spot):
		return false
	taken.get_or_add(Vector2i((spot / ALONE).floor()), []).append(spot)
	return true


static func _is_free_of(taken: Dictionary, spot: Vector2) -> bool:
	var square := Vector2i((spot / ALONE).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for other in taken.get(square + Vector2i(x, y), []):
				if spot.distance_to(other) < ALONE:
					return false
	return true


## A hide for each of these men around a place, the nearest first: man -> Vector2. Whoever isn't in it found none.
## `others`: where somebody stands now is no hide, because he is seen there.
func share_hides(men: Array, at: Vector3, radius: float, others := false) -> Dictionary:
	var out := {}
	var free := []
	for more in LOOK_AROUND:
		for crown in [WIDE, CROWN]:
			if free.size() < men.size():
				free = hides_near(at, radius + more, men, crown)
	# More than enough to choose from: those nearest to them.
	var about := flat(average(men)) if not men.is_empty() else flat(at)
	if free.size() > men.size() * 3 + 10:
		free.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(about) < b.distance_squared_to(about))
		free.resize(men.size() * 3 + 10)
	var pairs := []
	for i in men.size():
		var here := flat(men[i].global_position)
		for k in free.size():
			if others and here.distance_to(free[k]) < IN_IT:
				continue
			pairs.append([here.distance_squared_to(free[k]), i, k])
	pairs.sort()
	var given := {}
	for p in pairs:
		if not out.has(men[p[1]]) and not given.has(p[2]):
			out[men[p[1]]] = free[p[2]]
			given[p[2]] = true
			if out.size() == men.size():
				break
	return out


## Sets men who have just been placed down where they can hide, so that nobody has to walk there under the eyes of the enemy.
func put_in_hides(units: Array, at: Vector3, radius: float) -> void:
	var spots := share_hides(on_foot(units), at, radius)
	for m in spots:
		stand(m, Vector3(spots[m].x, 0.0, spots[m].y), -rad_to_deg(m.global_rotation.y))


## Men who hold still slip a little all the same, and one of them slipped out from under his tree that way (seen in the real
## game, December 2026: 1.3 m in half a minute). So whoever is hidden is kept where he was when he became so. He doesn't walk
## there, because whoever walks is seen. Another stood at his cover and still counted as walking, so he was never hidden: who
## walks without getting anywhere is stopped. Ask about once a second.
func keep_hidden(units: Array) -> void:
	if not _can(AMBUSH_NEEDS):
		return
	for m in on_foot(able(units)):
		var here := flat(m.global_position)
		var walks: bool = m.has_method(&"is_moving") and m.is_moving()
		if is_instance_valid(m.brain) and m.brain._sprung:
			_widen_post(m.brain)
		if walks and _can(HALT_NEEDS):
			var was: Array = m.get_meta(WALKS, [Vector2.INF, 0])
			var looks: int = was[1] + 1 if here.distance_to(was[0]) < SLIP else 0
			m.set_meta(WALKS, [here, looks])
			if looks >= 3:
				m.halt()
		else:
			m.remove_meta(WALKS)
		if walks or not m.concealed:
			m.remove_meta(SPOT)
			continue
		var spot: Vector2 = m.get_meta(SPOT, Vector2.INF)
		var off := here.distance_to(spot)
		if off > 1.0:                                   # somebody else has put him elsewhere
			m.set_meta(SPOT, here)
		elif off > SLIP:
			var to := here.move_toward(spot, SLIP_BACK)
			m.global_position = Vector3(to.x, m.global_position.y, to.y)


func _widen_post(brain) -> void:
	if _can(POST_NEEDS) and brain.order_radius <= POST:
		brain.order_radius = USUAL_POST


## How many of these men lie in wait, and how many of those nobody sees: [all, hidden].
func hidden(units: Array) -> Array:
	var men := on_foot(units)
	return [men.size(), men.filter(func(m): return m.concealed).size()] if _can(AMBUSH_NEEDS) else [0, 0]


## Men who stand where they hold: they keep still and don't fire until an enemy is close or shoots at them. Then all of a squad
## do. The game's own soldiers can do this, if somebody tells them. False if this version of the game can't.
## With a place, each of them first goes to a hide of his own around it. `only_seen`: only those who aren't hidden yet.
func lie_in_wait(units: Array, on: bool, at := Vector3.INF, radius := 0.0, only_seen := false) -> bool:
	var hidden := value("ai/soldier_brain.gd", "Stance", "AMBUSH")
	var usual := value("ai/soldier_brain.gd", "Stance", "ATTACK_MOVE")
	if not _can(AMBUSH_NEEDS) or hidden < 0 or usual < 0:
		return false
	var men: Array = able(units).filter(is_man) if on else there(units).filter(is_man)      # whoever is down may get up again
	if only_seen:
		# Whoever is still on the way to a hide isn't hidden yet, but needs no other one.
		men = men.filter(func(m): return not m.concealed and not (m.has_method(&"is_moving") and m.is_moving()))
	var spots := share_hides(on_foot(men), at, radius, only_seen) if on and at.is_finite() else {}
	for u in men:
		if not is_instance_valid(u.brain):
			continue
		if on and not is_instance_valid(u.carrier):
			u.brain.stance = hidden
			# Told only to stay, somebody who was going elsewhere walks there first and then back, in the open (seen in the real
			# game, December 2026: one of 28 went up and down for half a minute). So he is stopped, and sent to where he is.
			if not u.concealed and _can(HALT_NEEDS):
				u.halt()
			if spots.has(u) and not (u.concealed and flat(u.global_position).distance_to(spots[u]) <= IN_IT):
				u.brain.take_order(Vector3(spots[u].x, 0.0, spots[u].y))
			else:
				u.brain.hold_here()
			if (spots.has(u) or u.concealed) and _can(POST_NEEDS):
				u.brain.order_radius = POST
		elif not on and u.brain.stance == hidden:
			_widen_post(u.brain)
			u.brain.stance = usual
			u.brain._sprung = false
			u.concealed = false
	return true


## Whether somebody of them lay in wait and fires now. When it's quiet again, those in cover hide by themselves, the others don't.
func has_sprung(units: Array) -> bool:
	return able(units).any(func(u): return is_man(u) and is_instance_valid(u.brain) and u.brain.has_method(&"ambush_sprung") and u.brain.ambush_sprung())


## `how` is one of the names under Cmd in VALUES.
func go(units: Array, how: String, at: Vector3) -> void:
	for sq in squads_of(able(units)):
		_send_squad(sq, how, at)
	for u in able(units):
		if not is_man(u):
			u.order_to(at)


# Whoever storms from far away stops halfway, so they advance until they are close. An order to walk isn't enough for that:
# with it they stop at the first enemy they meet and shoot it out there. The game's own order to attack goes on.
func _send_squad(sq, how: String, at: Vector3) -> void:
	if how == "WITHDRAW" and _is_falling_back(sq):
		var back: Dictionary = _back[sq.get_instance_id()]
		if flat(back.at).distance_to(flat(at)) >= 1.0:
			back.at = at
			back.asked = {}
			_aim_back(sq, back)
		return
	_let_go_of(sq)
	_forget_own_orders(sq)
	if how == "MOVE" or how == "ASSAULT" and not _close(sq, at):
		if how == "MOVE" or not _advance(sq, at):
			sq.order_move(at)
		return
	_set_command(sq, how, at)
	sq.sent_alone.clear()


func _set_command(sq, how: String, at: Vector3) -> void:
	sq.waypoints.clear()
	sq.breach = 0
	sq.breach_at = Vector3.INF
	sq.breach_into = Vector3.INF
	sq.cmd = value("ai/squad.gd", "Cmd", how)
	sq.cmd_at = at
	sq.objective = at
	if sq.drill != null:
		sq.drill.firm = false


## Whoever is told to pull back in the middle of a fight stays in it (seen in the real game, December 2026: a squad was lost to
## the last man where it stood). So they lay smoke as Defilade's own soldiers can, then half of them run while the others
## fire, then these run, too. Each man has an order of his own, because going back by turns all the way took more than three
## minutes for 160 m. Ask at every look, with the time of the battle. True as long as some of them are at it. Without a fight,
## or if this version of the game can't, nothing happens, and they go as they were told.
func fall_back(units: Array, at: Vector3, now: float, shot_at := false) -> bool:
	if not _can(BACK_NEEDS):
		return false
	var some := false
	for sq in squads_of(able(units)):
		if not _is_falling_back(sq) and not _begin_back(sq, at, now, shot_at):
			continue
		var back: Dictionary = _back[sq.get_instance_id()]
		var way := script("ai/tactical_retreat.gd")
		if back.step == "smoke" and (now - back.since >= BACK_SMOKE or not way.retreating(sq) or int(sq.retreat.phase) > 0):
			way.stop(sq)
			_aim_back(sq, back)
			var men := _can_run(sq)
			men.sort_custom(func(a, b): return flat(a.body.global_position).distance_squared_to(flat(back.at)) < flat(b.body.global_position).distance_squared_to(flat(back.at)))
			back.first = men.slice(0, men.size() if men.size() < 4 else men.size() / 2)
			back.step = "half"
			back.since = now
		elif back.step == "half" and now - back.since >= BACK_COVER:
			back.step = "all"
		if back.step != "smoke":
			_run_back(sq, back, now)
			var men := _can_run(sq)
			if now - back.begun > BACK_MOST or back.step == "all" and men.all(func(m): return flat(m.body.global_position).distance_to(flat(back.at)) <= BACK_THERE):
				_back.erase(sq.get_instance_id())
				continue
		some = true
	return some


func _begin_back(sq, at: Vector3, now: float, shot_at: bool) -> bool:
	var way := script("ai/tactical_retreat.gd")
	if flat(sq.centre()).distance_to(flat(at)) <= BACK_THERE or not way.can(sq) or not shot_at and not way.in_contact(sq, BACK_FIGHT):
		return false
	var kind = way.get_script_constant_map().get("Op")
	var op = kind.new() if kind is GDScript else null
	if op == null or not op.has_method("begin") or not op.has_method("step") or not ["T", "dest", "phase"].all(func(n): return n in op):
		return false
	_let_go_of(sq)
	_forget_own_orders(sq)
	op.T = way
	sq.retreat = op
	op.begin(game(), sq, {"at": at})
	_back[sq.get_instance_id()] = {"at": at, "step": "smoke", "since": now, "begun": now, "first": [], "asked": {}}
	return true


# From now on this is where the squad belongs, or it would go back to where it stood once the last order has ended.
func _aim_back(sq, back: Dictionary) -> void:
	if back.step != "smoke" or not script("ai/tactical_retreat.gd").retreating(sq):
		_set_command(sq, "WITHDRAW", back.at)


# Whoever helps up a wounded man finishes that first.
static func _can_run(sq) -> Array:
	var busy: Array = sq.rescuer.values()
	return sq.alive().filter(func(b): return not is_instance_valid(b.body.carrier) and not b.body.downed and not b in busy)


# Tells those whose turn it is, and later once more those who haven't come nearer since.
func _run_back(sq, back: Dictionary, now: float) -> void:
	var across := (flat(back.at) - flat(sq.centre())).orthogonal().normalized() * BESIDE
	var men := _can_run(sq)
	for i in men.size():
		var left := flat(men[i].body.global_position).distance_to(flat(back.at))
		var asked: Array = back.asked.get(men[i], [])
		if back.step == "half" and not men[i] in back.first or left <= BACK_THERE and not asked.is_empty() or not asked.is_empty() and now - asked[0] < BACK_ASK:
			continue
		if asked.is_empty() or asked[1] - left < 3.0:
			var to := across * (i - (men.size() - 1) / 2.0)
			men[i].take_order(back.at + Vector3(to.x, 0.0, to.y), null, OWN_PLACE, true)
		back.asked[men[i]] = [now, left]


func _is_falling_back(sq) -> bool:
	return _back.has(sq.get_instance_id())


## Whether some of these men are still fighting their way back.
func fall_back_still(units: Array) -> bool:
	return squads_of(able(units)).any(_is_falling_back)


## They were told something else, or somebody else leads them now.
func stop_falling_back(units: Array) -> void:
	for sq in squads_of(able(units)).filter(_is_falling_back):
		_let_go_of(sq)
		_forget_own_orders(sq)


# Whoever has an order of his own, from us or from a gun he stood at, wouldn't go with the others.
func _forget_own_orders(sq) -> void:
	sq.remove_meta(PUSHED)
	for m in sq.alive():
		m.clear_order(true)


# Sends every man to a place of his own beside the others. They still take cover, but don't stay for the fight.
func _push(sq, at: Vector3) -> void:
	_let_go_of(sq)
	_forget_own_orders(sq)
	var men: Array = sq.alive().filter(func(b): return not is_instance_valid(b.body.carrier) and not b.body.downed)
	var there := flat(at) - flat(sq.centre())
	var across := there.orthogonal().normalized() * BESIDE
	for i in men.size():
		var to := across * (i - (men.size() - 1) / 2.0)
		men[i].take_order(at + Vector3(to.x, 0.0, to.y), null, OWN_PLACE, true)
	sq.set_meta(PUSHED, at)


## The attack is over, so nobody goes on alone.
func stop_pushing(units: Array) -> void:
	for sq in squads_of(able(units)):
		if sq.has_meta(PUSHED):
			_forget_own_orders(sq)


func _advance(sq, at: Vector3) -> bool:
	if not _can(ATTACK_NEEDS):
		return false
	var given: Array = script("ai/field_order.gd").give_attack(game(), sq.team, sq.alive(), [sq], at)
	for x in given:
		x.set_meta(SENT_TO, at)
	return not given.is_empty()


## Whether this order to attack came from us and not from a player.
static func is_our_attack(order) -> bool:
	return is_instance_valid(order) and order.has_meta(SENT_TO)


# Compares with where we sent them, because that isn't always exactly where they end up going.
static func _advances(sq, at: Vector3) -> bool:
	var order = sq.get("field_order")
	return is_our_attack(order) and flat(order.get_meta(SENT_TO)).distance_to(flat(at)) < 1.0


static func _close(sq, at: Vector3) -> bool:
	return flat(sq.centre()).distance_to(flat(at)) <= CLOSE


## Keeps an attack going: squads that advanced storm once they are close, and with `again` also those whose storm is over.
## `led` is true for a group with a player. Then only squads that are still on our order are touched.
## `halted`: they have gained no ground for a while. Then each man gets an order of his own, if `alone` allows it. A player's
## men don't, because they would keep it when the player tells their squad something else.
## True if somebody began to storm.
func press(units: Array, at: Vector3, again: bool, led: bool, halted := false, alone := false) -> bool:
	var stormed := false
	var storm := value("ai/squad.gd", "Cmd", "ASSAULT")
	var walk := value("ai/squad.gd", "Cmd", "MOVE")
	for sq in squads_of(able(units)):
		var advances := _advances(sq, at)
		var pushed: bool = flat(sq.get_meta(PUSHED, Vector3.INF)).distance_to(flat(at)) < 1.0
		var ours: bool = advances or pushed or flat(sq.cmd_at).distance_to(flat(at)) < 1.0
		if sq.cmd == storm and ours or led and not ours:
			continue
		if _close(sq, at):
			if again or sq.cmd == walk and ours or pushed:
				_send_squad(sq, "ASSAULT", at)
				stormed = true
		elif again and (halted or pushed) and alone and _can(PUSH_NEEDS):
			_push(sq, at)
		# An attack under way may stand still for a moment. A squad that only holds never goes on by itself.
		elif again and (halted or not (advances or sq.cmd == walk and ours)):
			_send_squad(sq, "ASSAULT", at)
	return stormed


## Squads that have stopped for good on their way walk on. Whoever still walks is left alone.
func walk_on(units: Array, how: String, at: Vector3) -> void:
	var going := [value("ai/squad.gd", "Cmd", "MOVE"), value("ai/squad.gd", "Cmd", "WITHDRAW")]
	for sq in squads_of(able(units)):
		if not sq.cmd in going and not _is_falling_back(sq):
			_send_squad(sq, how, at)


## Sends on the vehicles that stopped before they were there.
func drive_on(units: Array, at: Vector3, radius: float) -> void:
	for u in able(units):
		if not is_man(u) and not u.has_orders() and flat(u.global_position).distance_to(flat(at)) > radius:
			u.order_to(at)


func _let_go_of(sq) -> void:
	if _back.erase(sq.get_instance_id()) and script("ai/tactical_retreat.gd").retreating(sq):
		script("ai/tactical_retreat.gd").stop(sq)
	if is_instance_valid(sq.get("field_order")):
		sq.field_order.let_squad_go()


## Gives a group to the game's AI. Hand what this returns to `from_ai` or `aim_ai`.
func to_ai(units: Array, team: int, at: Vector3) -> Node:
	# In a skirmish a side that no person leads has the game's own general already. Two of them would fight over the men.
	if _lent != null and not game().human_team(team):
		keep_from_general(units, false)
		var theirs := Node.new()
		theirs.set_meta(&"theirs", true)
		game().add_child(theirs)
		return theirs
	var general = script("ai/field_general.gd").new()
	(game() if _lent != null else _stage()).add_child(general)
	for sq in squads_of(able(units)):
		_forget_own_orders(sq)
	var men := []
	var hulls := []
	for u in able(units):
		if is_man(u):
			men.append(u.brain)
		else:
			hulls.append(u)
	general.setup_group(game(), team, men, hulls, at)
	_generals.append(general)
	_led_by_people(units, false)
	return general


# The game lets squads that a person leads wait for that person in some things: getting out of a vehicle, for example.
func _led_by_people(units: Array, on: bool) -> void:
	for sq in squads_of(able(units)):
		sq.player = on and game().human_team(sq.team)


## Takes a group back. The AI has made squads of its own, so they get fresh ones.
func from_ai(general, units: Array, team: int) -> void:
	_generals.erase(general)
	if is_instance_valid(general):
		general.queue_free()
		if general.has_meta(&"theirs"):
			return keep_from_general(units, true)
	var men := []
	for u in able(units):
		if is_man(u):
			men.append(u.brain)
		else:
			script("core/squad_book.gd").detach_hull(game(), u)
			u.cancel_orders()
	for i in range(0, men.size(), 8):
		script("core/squad_book.gd").form(game(), team, men.slice(i, i + 8), [])


## The marks of all who are chosen on this computer, each once.
func chosen(mark: StringName) -> Array:
	var c = game().command
	if not is_instance_valid(c):
		return []
	var out := {}
	var sq = c.selected_squad()
	for b in c.selected_men + (sq.alive() if is_instance_valid(sq) else []):
		if is_instance_valid(b) and is_instance_valid(b.body):
			out[b.body.get_meta(mark, "")] = true
	for v in c.selected_vehicles:
		if is_instance_valid(v):
			out[v.get_meta(mark, "")] = true
	return out.keys()


## Another aim for a group that the AI leads already. It goes on with what it is doing and turns there next.
func aim_ai(general, at: Vector3) -> void:
	if is_instance_valid(general):
		general.storm_at = Vector3(at.x, 0.0, at.z)


## The AI lets a group go, and nobody is told anything: a player has just given them an order.
func leave_ai(general, units: Array) -> void:
	_generals.erase(general)
	if is_instance_valid(general):
		general.queue_free()
	_led_by_people(units, true)
	for u in able(units):
		if not is_man(u):
			script("core/squad_book.gd").detach_hull(game(), u)


## Sends everyone who is on foot to these vehicles. Gives the number who are in one or on their way.
## `now` puts them inside at once.
func board(men: Array, vehicles: Array, now := false) -> int:
	var n := 0
	stop_falling_back(men)
	for m in able(men).filter(is_man):
		if is_instance_valid(m.carrier):
			n += int(m.carrier in vehicles)
			continue
		for v in able(vehicles):
			if is_instance_valid(v.bay) and v.bay.can_take() and (v.bay.embark(m, false, false) if now else v.bay.order_aboard(m, true)):
				n += 1
				break
	return n


## Passengers, without those in `but`. Whoever drives stays when the others get out.
static func aboard(units: Array, but := []) -> Array:
	return able(units).filter(func(u): return is_man(u) and is_instance_valid(u.carrier) and not u.carrier in but and not _is_crew(u))


## Whether the game hides from this player whom their side doesn't see.
func has_fog() -> bool:
	return is_instance_valid(game().get("fog"))


func is_shown(u) -> bool:
	return not u.fog_hidden if "fog_hidden" in u else u.visible


## Who sits in or on this vehicle.
static func riders(v) -> Array:
	return (Array(v.bay.inside) + Array(v.bay.on_top)).filter(func(m): return is_instance_valid(m)) if is_instance_valid(v.bay) else []


## Those who aren't in any vehicle, and whether one of them is on his way into one of these.
static func on_foot(units: Array) -> Array:
	return able(units).filter(func(u): return is_man(u) and not is_instance_valid(u.carrier))


static func coming(men: Array, vehicles: Array) -> bool:
	return able(vehicles).any(func(v): return is_instance_valid(v.bay) and men.any(func(m): return m in v.bay.claimed))


func climb_out(units: Array, but := []) -> void:
	var by := {}
	for m in aboard(units, but):
		if not by.has(m.carrier):
			by[m.carrier] = []
		by[m.carrier].append(m)
	for v in by:
		if is_instance_valid(v.bay):
			v.bay.release_claims()
			v.bay.unload(Vector3.INF, by[v])


## Every frame while the battle runs.
func step(budget_us := 1000) -> void:
	for general in _generals:
		if is_instance_valid(general):
			general.idle_step(budget_us)
	var now := clock()
	for x in _falling:
		while x.left > 0 and now >= x.next:
			var away: Vector2 = Vector2.from_angle(randf() * TAU) * x.radius * sqrt(randf())
			_drop(x.place + Vector3(away.x, 0.0, away.y), x.size)
			_next_shell(x)
	if _falling.any(func(x): return x.left <= 0):
		_falling = _falling.filter(func(x): return x.left > 0)


# --- Fire and smoke ----------------------------------------------------------------------------

## One shell now.
func explode(at: Vector3, size: String) -> void:
	_drop(at, size)


## Shells all over the place, for this long. Gives the battle time when the last one has landed.
func shell(at: Vector3, radius: float, size: String, seconds: float) -> float:
	var gap: float = {"small": 1.5, "medium": 2.5, "large": 4.0}.get(size, 2.5)
	var x := {"from": clock(), "gap": gap, "left": maxi(1, int(seconds / gap)) + 1, "next": 0.0, "late": minf(gap, seconds) * 0.5,
		"place": at, "radius": radius, "size": size}
	_next_shell(x)
	_falling.append(x)
	return clock() + seconds + 2.0


# When the one after this comes: at even times, each a little late.
func _next_shell(x: Dictionary) -> void:
	x.left -= 1
	x.next = x.from + randf() * x.late
	x.from += x.gap


func _drop(at: Vector3, size: String) -> void:
	var g := game()
	var from := at + Vector3.UP * 60.0
	var round_ = script({"small": "weapons/mortar_bomb.gd", "large": "weapons/heavy_artillery_shell.gd"}.get(size, "weapons/shell.gd")).new()
	g.add_child(round_)
	# A touch off the vertical: whatever points straight down can't be turned by an "up", and Godot warns of it in every picture.
	var down := Vector3(0.005, -1.0, 0.0).normalized()
	round_.launch(g, null, 1, from, down if size == "medium" else down * 60.0)


func smoke(at: Vector3, radius: float) -> void:
	var g := game()
	var clouds := clampi(int(radius / 8.0), 1, 7)
	# The game tells joined players of grenades by itself, but not of a cloud that somebody else makes.
	var others := script("core/net_vehicles.gd")
	for i in clouds:
		var away := Vector2.ZERO if i == 0 else Vector2.from_angle(TAU * i / (clouds - 1)) * radius * 0.6
		var c = script("fx/smoke_cloud.gd").new()
		g.add_child(c)
		c.ignite(at + Vector3(away.x, 0.0, away.y), 0)
		g.register_smoke(c)
		if others != null and others.has_method("smoked"):
			others.smoked(g, at + Vector3(away.x, 0.0, away.y), 0)


# --- Fog of war --------------------------------------------------------------------------------

func fog_on() -> void:
	var g := game()
	if is_instance_valid(g.fog):
		return
	g.fog = script("ui/fog_of_war.gd").new()
	g.fog.name = "Fog"
	g.add_child(g.fog)
	g.fog.setup(g, g.player_team)
	g.fog.show_markers = false
	g.shroud = script("ui/fog_shroud.gd").new()
	g.shroud.name = "Shroud"
	g.add_child(g.shroud)
	g.shroud.setup(g, g.player_team)


func fog_off() -> void:
	var g := game()
	for n in ["shroud", "fog"]:
		if is_instance_valid(g.get(n)):
			g.get(n).reveal_all()
			g.get(n).queue_free()
		g.set(n, null)


# --- End ---------------------------------------------------------------------------------------

## Stops the battle. `winner` is a team, or -1.
func stop(winner: int, why: String) -> void:
	game().net_forfeit(winner, why)


## Whether `clear` can keep the player's window in a battle that runs in a second program.
func can_clear_quietly() -> bool:
	var g := game()
	return g != null and QUIET_HAS in g and is_instance_valid(g.sandbox)


## Takes everything off the field, on the same ground, so that a battle can be placed anew.
## `quietly`: in a second program. The game would offer the emptied ground as a new match, and the player's window would be out of it.
## So it isn't told, and finds out by itself who has gone, as it does with whoever is removed during a battle.
func clear(quietly := false) -> void:
	var g := game()
	_let_go()
	if is_instance_valid(g.command):
		g.command.name = "CommandGone"
		g.command.queue_free()
	g.command = null
	var old = g.sandbox
	var keys := [_save_key(old), _save_key(_marks)]
	_take_marks()
	old.name = "SandboxGone"
	old.queue_free()
	var only_us: bool = old.get("hand") != null and old.hand.get("our_turn") is bool
	g.sandbox = null
	g.cfg.forget_sandbox_spawns()
	g.cfg.sandbox_armies = _no_armies()
	g.match_over = false
	g.winner = -1
	g.win_reason = ""
	for i in g.score.size():
		g.score[i] = 0
	var sb = script("modes/sandbox.gd").new()
	sb.name = "Sandbox"
	g.sandbox = sb
	_ours = sb
	g.add_child(sb)
	sb.setup(g)
	_give_save_key(sb, keys[0])
	_give_save_key(sb.get("_marks"), keys[1])
	if only_us:
		only_we_place()
	var told = g.get(QUIET_HAS) if quietly else null
	if quietly:
		g.set(QUIET_HAS, null)
	g._spawn_round()
	if quietly:
		g.set(QUIET_HAS, told)
	hide_tools()
	await frames(5)


## In a window whose battle begins anew in the second program: what only this window remembers of the last one. Men, vehicles and works
## go by themselves, as the game tells of them.
func forget_last(with_fog: bool) -> void:
	var g := game()
	if g == null:
		return
	for n in LAST_ONE:
		var kept = g.get(n)
		if is_instance_valid(kept) and kept.has_method("clear"):
			kept.clear()
	if "smokes" in g and g.smokes is Array:
		# Only clouds that were made for themselves. The game keeps others in stock to use them again, and crashes if one is gone.
		var own := script("fx/smoke_cloud.gd")
		for i in range(g.smokes.size() - 1, -1, -1):
			var cloud = g.smokes[i]
			if own != null and is_instance_valid(cloud) and cloud.get_script() == own:
				g.smokes.remove_at(i)
				cloud.queue_free()
	if with_fog:
		fog_off()
		fog_on()


## Back to the main menu, with everything as we found it.
func leave() -> void:
	if is_open():
		_let_go()
		_take_marks()
	if not menu_is_up():
		game()._quit_to_tester_menu()
	give_back()


## What has to be undone also when the player left through the game's own menu.
func give_back() -> void:
	_guest_on = null
	_take_marks()
	_generals.clear()
	_back.clear()
	_falling.clear()
	own_ending(false)
	script("modes/sandbox_test.gd").reset()


func _let_go() -> void:
	for general in _generals:
		if is_instance_valid(general):
			general.queue_free()
	_generals.clear()
	_back.clear()
	_falling.clear()
	fog_off()


# The marks of the tools for placing units go with the battle.
func _take_marks() -> void:
	if is_instance_valid(_marks):
		_marks.queue_free()
	_marks = null


# --- Saving in the middle ----------------------------------------------------------------------

## What saving needs and the game doesn't have. Asked in every frame, and the game stays the same while it runs.
func no_saving() -> Array:
	if _no_saving == null:
		_no_saving = missing(SAVE_NEEDS, {}, [])
	return _no_saving


func can_save() -> bool:
	return is_open() and no_saving().is_empty() and script("core/save_game.gd").can_save(game())


## Lays the story beside the battle, where the game takes it along whenever the battle is saved, also from its own page.
## The men and vehicles get their marks from those who know them. The AI's groups get theirs here.
func note(text: String, generals: Dictionary) -> void:
	for n in generals:
		if is_instance_valid(generals[n]):
			generals[n].set_meta(GENERAL, n)
	game().sandbox.set_meta(STORY, text)


## The story of the battle on the field, "" if there is none.
func noted() -> String:
	var g := game()
	var text = g.sandbox.get_meta(STORY, "") if is_instance_valid(g) and is_instance_valid(g.sandbox) else ""
	return text if text is String else ""


## Saves the battle in a folder of ours. "" if it is safe on the disk, otherwise why not.
func save(folder: String, slot: String, title: String) -> String:
	if not can_save():
		return "Defilade can't save this battle right now."
	_saves = true
	var said = await _in_folder(folder, func(): return await script("core/save_game.gd").save_now(game(), slot, title))
	_saves = false
	return "" if said is Dictionary and said.get("ok") == true else "Defilade couldn't save it: %s." % (str(said.get("why", "")).left(200) if said is Dictionary else "?")


## Begins to load a battle from a folder of ours. "" if it is on its way: then wait until `is_loading` is over.
## If the newest save is damaged, the one before is taken.
func load_saved(folder: String, slot: String) -> String:
	return await _in_folder(folder, func():
		var why := "it is gone"
		for generation in script("core/save_store.gd").generations(slot):
			why = str(script("core/save_game.gd").load_game(game(), slot, int(generation[0]))).left(200)
			if why == "":
				return ""
		return "Defilade can't load this save: %s." % why)


## False if it couldn't be deleted.
func delete_saved(folder: String, slot: String) -> bool:
	var said = await _in_folder(folder, func(): return script("core/save_store.gd").delete(slot))
	return said is Dictionary and said.get("ok") == true


# The player's own saves have a folder of their own. The game finds it again at once, whatever comes of this.
func _in_folder(folder: String, what: Callable):
	var store := script("core/save_store.gd")
	var was: String = store.root
	store.use_root(folder)
	var said = await what.call()
	store.use_root(was)
	return said


## Whether the game loads a saved battle now, from us or from its own page.
func is_loading() -> bool:
	return no_saving().is_empty() and script("core/save_game.gd").busy == true and not _saves


## The story of the battle that is being loaded, before it is built. null as long as the game hasn't got that far, "" if there is none.
func coming_story():
	var pending = script("core/save_game.gd").pending
	if not pending is Dictionary or pending.is_empty():
		return null
	var world = pending.get("world")
	for x in world.objs if world is Dictionary and world.get("objs") is Array else []:
		if x is Dictionary and x.get("m") is Dictionary and x.m.get(String(STORY)) is String:
			return x.m[String(STORY)]
	return ""


## After loading: why the battle isn't there, or "".
func not_loaded() -> String:
	var last = script("core/save_game.gd").last
	if last is Dictionary and last.get("restored") == true and is_instance_valid(game().sandbox) and game().arena != null:
		return ""
	return "Defilade couldn't bring this battle back: %s." % (str(last.get("why", "?")).left(200) if last is Dictionary else "?")


## The loaded battle is ours from now on. Gives its men and vehicles.
func take_loaded() -> Array:
	_let_go()
	_ours = game().sandbox
	if game().cfg.get("factions") is Array and game().cfg.factions.size() > 1:
		factions = Array(game().cfg.factions)
	own_ending(true)
	colour_wheel()
	hide_tools()
	return there(Array(game().soldiers) + Array(game().vehicles))


## The AI that led this group when it was saved, or null.
func general_of(n: String) -> Node:
	for child in game().sandbox.get_children():
		if str(child.get_meta(GENERAL, "")) == n and child.has_method("idle_step"):
			if not child in _generals:
				_generals.append(child)
			return child
	return null


## Shells that are still to come. The game knows nothing of them.
func falling() -> Array:
	return _falling.duplicate(true)


## Whether this has the shape of artillery that `shell` made.
static func is_artillery(x) -> bool:
	return x is Dictionary and ["from", "gap", "next", "late", "radius"].all(func(n): return x.get(n) is float and is_finite(x[n])) and x.gap >= 1.0 \
		and x.get("left") is int and x.get("place") is Vector3 and x.place.is_finite() and x.get("size") is String


func let_fall(shells: Array) -> void:
	_falling = shells.duplicate(true)
	for x in _falling:               # nothing falls for the time before, however old a save says it is
		x.from = maxf(x.from, clock())
		x.next = maxf(x.next, clock())


## The ground that the player's side has seen, as a text. "" without fog.
func seen_ground() -> String:
	var shroud = game().shroud
	if not is_instance_valid(shroud) or not missing(FOG_NEEDS, {}, []).is_empty():
		return ""
	shroud.settle()
	return Marshalls.raw_to_base64(shroud._img.save_png_to_buffer()) if shroud._img is Image else ""


func show_seen_ground(text: String) -> void:
	var image := Image.new()
	if text != "" and is_instance_valid(game().shroud) and missing(FOG_NEEDS, {}, []).is_empty() \
			and image.load_png_from_buffer(Marshalls.base64_to_raw(text)) == OK and game().shroud._img is Image:
		image.convert(game().shroud._img.get_format())
		game().shroud.restore_found(image)


# The game knows what it built itself by a key, and puts a saved battle back into the one it builds anew. `clear` makes
# such a part anew by hand, so it gets the key of the one before. Without this a battle after "Start over" can't be loaded.
func _save_key(node) -> String:
	return str(script("core/save_ids.gd").key_of(node)) if missing(KEY_NEEDS, {}, []).is_empty() and is_instance_valid(node) else ""


func _give_save_key(node, key: String) -> void:
	if key == "" or not is_instance_valid(node):
		return
	var ids := script("core/save_ids.gd")
	var meta = ids.get_script_constant_map().get("META")
	if meta != null:
		node.set_meta(meta, key)
		ids._stamp(node, key)


func saves_a_war() -> bool:
	return _can(WAR_NEEDS) and script("core/solo_split.gd").saving_war() == true


## Until the war that the player just left is written down. Otherwise it would look as if our battle had changed it.
func war_saved() -> void:
	var until := Time.get_ticks_msec() + int(WAR_SAVED * 1000.0)
	while saves_a_war() and Time.get_ticks_msec() < until:
		await tree.process_frame


## A battle with more than two sides leaves the menu for skirmishes on "three sides". So we note what the player had there
## before a battle, and put it back once the menu is there again.
func note_menu() -> void:
	var g := game()
	if g != null and is_instance_valid(g.tester_menu) and "three_sides" in g.tester_menu:
		_three_before = g.tester_menu.three_sides


func menu_as_before() -> void:
	if _three_before != null and menu_is_up():
		game().tester_menu.three_sides = _three_before
		_three_before = null


func menu_is_up() -> bool:
	var g := game()
	return g != null and is_instance_valid(g.tester_menu) and not is_instance_valid(g.sandbox)
