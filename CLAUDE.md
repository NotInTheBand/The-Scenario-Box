# The Scenario Box

A framework mod for the Steam game Defilade: build, test, play and share scenarios and campaigns. Its button in the main menu is called **Scenarios**. The user's models are the StarCraft 2 and Warcraft 3 editors, Arma 3 and Arma Reforger.

**State (December 2026): being built, not published.** One long run in the real game took place on December 24, with a version one day old at the time: scenarios started, played and ended there, and the player's saved war stayed as it was. What it showed and what is still open is in `docs/release.md`. Whatever isn't ticked there hasn't been seen in the game.

GitHub (`NotInTheBand/The-Scenario-Box`, branch `main`) is the source of truth. Work on a branch and open a pull request.

## This repository is public

Never commit any of these, or put them in an issue or pull request:

- Anything from inside the game's files: code, data, maps, lists of names, or descriptions of what is in there. Only things a player can see may be described.
- Other people's mods, or parts of them.
- Notes about faults in the game or in other people's mods. Tell the user, who decides whom to tell.
- Private planning notes. They are kept outside this repository and mix in all of the above, so never copy one in whole. Write what is needed here anew.
- The user's private email address. Commit with a GitHub noreply address.

Publishing a release, or anything on Nexus Mods, needs the user's yes each time.

## Layout

- `README.md`: for players and scenario makers. Goals are worded as goals. Say that something works only after it was tried in the real game.
- `scenario_box/`: the mod, exactly as players will copy it into `mods`. Its README has the planned layout and says which part may use which. Keep the story engine free of anything from Defilade, and everything that touches Defilade in `game/`.
- `dev/`: tries and tools that players don't get. `words_page.py` makes `docs/words.md` from `scenario_box/format/words.json`, the one list of conditions, steps, goals and orders. After every change to that list run `script_examples.gd` (in Godot), then `words_page.py`, then `assistant_guide.py`, which makes `scenario_box/assistant-guide.md` from `dev/guide.md`, the list and `dev/recipes/`. Change the guide in `dev/guide.md`, and its page about maps in `dev/guide-maps.md`. `dev/screens` shows and tries every screen without the game: `godot --path dev/screens`.
- `scenario_box/assistant/`: lets Claude work on the mission that is open in the editor. Read `docs/assistant.md` before changing it. `tools.json`, `tools.gd` and `letterbox.md` have to say the same. After a change to `claude_helper/server.js`, run `node dev/tests/helper.js`. After a new word or field in a scenario, look whether `edit/mentions.gd` knows what it names. `_four_wishes` in `dev/editor/tries.gd` builds the mission this was made for, wish by wish.
- `scenario_box/assistant/commander.gd`: an AI program leads a side of a running battle for the host. Read `docs/commander.md` before changing it. It changes the battle only through `act` of Gods Eye View, tells the program no player's name, and does with others only what `together.eye.does.commander` says. `battle_tools.json`, `commander.md` and the code have to say the same. After a change run `dev/tests/commander.gd` and `node dev/tests/helper.js`.
- `pack.py`: makes the downloads in `build/`: the mod and the Claude helper. The same files give the same zip on every computer. `README-players.txt` becomes `README.txt` in it and has to name the version.
- `claude_helper/`: the small Node program that connects the Claude app with the open editor. It is a download of its own (the user's decision, December 2026), because no program file may be in `scenario_box/`. Its own `pack.py` makes the download, and the one in the main folder calls it.
- `world_editor/`: the same editor as a program of its own, without the game. Read `docs/world-editor.md` before changing it. It runs `scenario_box/screens/editor` and `game/walk.gd` unchanged, so whoever gives those a new message, or lets `walk.gd` ask the game something new, adds the answer in `stand_in.gd` or `view/`. `format/atlas.gd` keeps copies of the game's maps for it on the player's PC: never commit or share one. After a change run `dev/tests/world_editor.gd` and `dev/world_editor.py`. Its own `pack.py` makes the downloads, which the one in the main folder doesn't.
- `docs/`: what several parts have to agree on. `building.md` goes through the editor as a maker does and marks where they still get stuck. `map.md` is the map of a scenario and what the map editor's parts say to each other. `messages.md` fixes what story engine, game layer and screens say to each other, `format.md` and `words.md` the scenario file.
- `test_scenarios/`: The Test Range, small scenarios for mod developers, each putting a mod into one situation. The first five are in `test_range/`.
- `scenario_box/examples/`: the missions that come with the mod. Nobody has played them. After a change, run the checker and every file in `dry/`. `last_truck` is the campaign *Hold Your Fire* (it keeps the folder name of its oldest mission, because tests and tries use it); after a change there, also run `dev/tests/campaign.gd`. It draws its own land, and so do `side_by_side` and `face_to_face`. *Cold Engine*, two of the small battles and the test battles are on maps of the game, picked by pictures. `last_stand` in `small_battles` draws its own land.
- `scenario_box/starters/`: five half-finished missions for "New scenario", without a map. The page doesn't list them. They have to pass the checker and their dry runs, and each needs an entry in `edit/lands.json` with what its places want from the land (town, crossing, road, cover, open).
- `scenario_box/edit/fit.gd`: puts a mission on a map it wasn't made for. It knows no window and no game, and gives the same result every time. After a change to it, the starters or `lands.json` run `dev/tests/fit.gd`.
- `scenario_box/edit/sight.gd`: what can be seen from a spot, all around, by the rules of `line` in `edit/ground.gd`. Whatever new hides something goes into both. After a change run `dev/tests/sight.gd`.
- `scenario_box/makers-guide.md`: the guide for people, which the editor shows at F1 (`handbook.gd`). `<!-- here: row -->` under a heading says at which rows of the editor's list the chapter opens. Every row needs one, and `handbook` in `dev/editor` checks it. Only headings, paragraphs, lists, quotes and tables of two columns work there. So a change to what a maker sees changes this guide and `docs/building.md`, too.
- `scenario_box/assistant-guide.md`: the guide from which an AI assistant can write a scenario without reading anything else. Keep it true and complete, and keep its example mission passing the checker.
- `project.godot`: only there so that Godot can run the checks from this folder.

Story engine and checker, which run outside the game:

- `scenario_box/format/`: `reader.gd` opens a pack and trusts nothing in it, `checker.gd` finds mistakes, `words.json` is the list of words.
- `scenario_box/story/`: `engine.gd` runs events, talks, goals and endings; `dry_run.gd` plays a scenario without a battle. `tell.gd` says triggers as sentences and `links.gd` finds which leads to which; both only read, and `dev/tests/tell.gd` tests them.
- `scenario_box/story/play_through.gd` plays the players' part in a dry run, for "Play it through" in the editor and `box.gd -- through`. A new condition or goal that a player can bring about needs its line in `_make_true` or `_for_goal`. After a change there run `dev/tests/through.gd`, which plays every mission that comes with the mod.
- `scenario_box/box.gd`: check and dry run as commands. With `--json` for programs. Three of them write: `rename` changes a name in a scenario and its dry runs, `pack` makes the .zip for others, and `translate` a file for translators. A new kind of line in a dry run that names something needs its place in `IN_DRY_RUN` in `edit/mentions.gd`, and its words in `told` in `dry_view.gd`.
- `dev/tests/`: `story.gd` tests all of it, `night_bridge` is its example pack, `waves` the one for steps inside steps and sums, `lookout` the one for noticing and named soldiers, `two_sides` the one with players on both sides, `roles` the one for roles and what is picked inside of them.

```
godot --headless --no-header --path . --script scenario_box/box.gd -- check <pack folder>
godot --headless --no-header --path . --script scenario_box/box.gd -- dry <pack folder> [name]
godot --headless --no-header --path . --script dev/tests/story.gd [-- part of a test's name]
godot --headless --no-header --path . --script dev/tests/script.gd [-- part of a test's name]
```

`dev/tests/library.gd` tests what the Scenarios page gets to see (also of damaged and huge packs), the player's progress and the copy of their war, and the texts and notes of saves. `dev/tests/map.gd` does the same for maps, `dev/tests/manager.gd` for the files shared with our mod manager, and `dev/tests/settings.gd` for what the player can set. `box.gd -- map <pack folder>` tells what is on a map.

Before pushing, run `python3 dev/check.py` with Godot 4.7.1: every test, the check and dry runs of every pack, the screens, the editor and the download, several at a time (about 5 minutes on 4 cores). `--quick` leaves out the slow ones (about a minute), `--only story` runs one, `--list` names them. GitHub runs the same for every pull request, the quick part on Windows, too (`.github/workflows/check.yml`).

- A new file in `dev/tests/` and a new pack are found by themselves. What isn't a test but lies there goes into the exception for `pace` in `check.py`.
- A `SCRIPT ERROR` in the output counts as a failure, whatever the test says.
- `dev/tests/speed.gd` and `speed_start.gd` have limits in milliseconds, fitted to the computer by `pace.gd`. They notice when something gets slower. They don't say that it's fast enough in the game, which nobody has measured. Raise a limit only with a reason in the commit. The engine crept from 0.21 to 0.30 ms over ten changes in December 2026, because the old limit failed on slow computers anyway and nobody looked.

What to know before changing them:

- The engine keeps everything it has to remember in `_m`, as plain data, so that it can be saved at any moment. A test saves and loads in the middle and compares message by message. JSON gives numbers back a hair different, so compare times with a little room.
- A role is a seat with more fields (`docs/format.md`, "Roles"). What a player picks inside of it fills a value before the battle. `chosen_in` and `is_left_out` in the engine say which groups aren't there, for the engine, the dry run and `battle.gd` alike, so never work that out a second time.
- The engine trusts the scenario it gets, because the checker let it through. So the checker has to catch every wrong shape: a test damages the example in many ways and plays what gets through. In GDScript, comparing a text with a number is an error, so the checker compares unknown values with `_is`.
- `setup` makes a copy of the events in which sums are read and comments are empty entries, so every step keeps its place. A run remembers its place in nested steps as `in`: `[[2, "then"], [0, "do"]]`. The checker reads every sum and hands the trees on through the reader (`sums`), and it works out the kind of each result, so the engine never meets a wrong one.
- An event sleeps until something it asks about has changed or a time has come. So whoever changes something in `_m` that a condition reads calls `_wake` with its key, and a new condition gets its keys in `_asked_by`, and in `_next_after` if it depends on the time. `test_sleeping_changes_nothing` plays random battles with and without sleeping: put every new condition and step into it, because a forgotten key means an event that never runs.
- The game layer hears before the battle what it will be asked. So `_asked_by_steps` follows what every blank and result may stand for. A new way to name a group (like `each` or `nearest`) needs its place there, or `notices`, `shot_at` and `captured` never come true with it.
- `_led` has the sides that people lead, one or two. What counts for one of them asks `_side_of_goal` or goes through `_led`; `_players` is only the first. `_against` is true with two. Whoever wins, `_end` works out `results` for both.
- A group can be sent `anew`. `fell` in its state keeps how many were lost before, and `sent` the order that counts, because an answer to an older one may still come. What asks whether somebody may still come goes through `_may_come`. A field can't be called `again`: the script writes the `repeat` of an event that way.
- **Values in texts:** only the engine knows them, so `_with_values` puts those that a message needs into its `with`, and the screens and the dry run fill them in. A new field with text for players goes into `TOLD` in the engine, or its values stay as `{name}`. Countdowns fall in `_count_down`, and `_told_again` sends numbers and goals once more after a change.
- **Calls** (`called`): `_offer_calls` works out once a lap which buttons are there, by judging the event as if the player had just pressed (`_presume`). A new condition that throws dice or changes something when asked has to keep quiet then.
- `_all_under` gives the groups of a list or a side, `_all_in` only those of a list. A field that takes both has the kind `group_or_side`, and `lists` in `words.json`.
- Posts are worked out once a lap in `_posts`, not by events. A ready-made step comes into a scenario through `ready_steps` in the reader, only if it is used.
- What only a watching game layer can tell (`notices`, `shot_at`, `captured`, `where`) gives `null` without one, and the condition counts as not met. `_cause` works out `$it`, `$seen` and `$seen_at` once, when an event begins. A step may get a point `[x, z]` where it wants a place: send it with `_put_place`.
- `dev/tests/speed.gd` measures the engine with 400 men and 200 events. The aim is 0.1 ms a tick on average on a player's PC.
- A word that isn't built yet has `"soon": true` in `words.json`: the checker refuses it and the guide keeps quiet about it. Take that away in the pull request that builds it. How an entry is written is in `docs/word-list.md`, and `dev/tests/words.gd` tests that each is explained in full.
- A new word needs an entry in `words.json`, a `_step_...` function or a line in `_judge` in the engine, and a test. The checker and the page follow from the list.
- `scenario_box/format/script.gd` turns events into a text like Lua and back (`docs/script.md`). It never runs anything. Whatever a scenario holds has to come back exactly as it was, and a test tries that with random events, so a new word needs nothing there.
- Don't use `class_name` or `preload`: DefiladeSE loads the scripts from text.
- Remarks never push out a mistake: every file with an error keeps one in `found`, however full that is, because `stops` decides by it what the engine gets. `test_remarks_hide_no_mistakes` tries it.
- In the checker, don't join or copy lists of names for every step (`_names_of` keeps them), and look at an own step once (`_in_own`). `test_hostile_packs_are_quick` has files that took more than a minute before that.
- Packs are checked on a core of their own (`check_job.gd`), and `library.gd` says which: `entries` lists them, those that aren't done with `checking`, `tick` in every frame goes on, `checked` gives the finished job or null. Until then nobody may use anything of a pack. So never read and check one in the middle of a frame again. The checker may touch only its reader, itself and the list of words, which it never changes. Its long loops ask `r.stopped`. Whoever moves or deletes a pack calls `let_go_of` first, because Windows doesn't move a folder with an open file in it.
- The page checks every pack when it opens, also a stranger's. So a new part of a scenario needs a limit, and its name in the list in `_scenario` that stops the check when there are too many.
- Players' mod managers look for code that hides what it does. Letters put together from numbers (`char`, `String.chr`) and paths built with `+` look like that, so write them plainly. Our own manager makes no exception for us.

## Updates of the game, crashes and reports

- `docs/release.md` is the one list of what is missing for a release. Tick a point there in the pull request that finishes it, and only for what was seen to work.
- `docs/after-an-update.md` says what happens after an update of Defilade and what we do then. Keep it true.
- `care/health.gd` asks the `NEEDS` lists of the parts in `game/`. A new part with a list needs its line in `_asks`, a name in `PARTS` and `care.part.<name>` in `text/en.json`. What `field.gd` uses of the game object itself is in `GAME_HAS`.
- `care/diary.gd` keeps notes for the report that players copy. In `main.gd`, log with `_note` and `_note_error`, never with `api.log_...`. No names of players and no texts from lobbies in there.

## Maps

- `words.json` has everything about kinds, ranges and limits under `map`. A new kind goes there, and data, checks, editor and pages follow. Building it is the game layer's part.
- `format/map_data.gd` answers what a thing is, `format/map_check.gd` finds mistakes, `format/pieces.gd` handles reusable pieces, `format/writer.gd` writes files, `edit/edits.gd` makes every change with undo. None of them knows a window or the game.
- Checks complain only about what the maker drew, never about land that comes from the code. Every search over the map has an upper limit (`PATIENCE`), because a stranger's file may not stop the game. `test_cost` measures it.
- A `survey` (what a map looks like) comes from the game. Never commit one.
- `_d` and `_data` have no type, so `:=` with what they return doesn't compile. Write the type.

## Battles

- What keeps a scenario from being played is asked in one place, `stops` in `checker.gd`: its own mistakes and those outside of all scenarios. Page and battle both use it, so they never disagree.
- `main.gd` loads the parts from text and passes messages between them. `format/library.gd` finds packs, says what the page shows and keeps the player's progress.
- `_mod_unload` in `main.gd` runs when the mod is switched off or reloaded in a running game, and we are freed right after it. So whatever takes something from the game or the player needs a `let_go` that gives it back at once, without waiting for a frame. When the game closes it does nothing.
- The page finds packs in the mods folders by itself, because DefiladeSE only looks at the start and on Reload Mods. Packs with a script of their own wait for DefiladeSE.
- `game/battle.gd` plays one scenario: it holds the clock and the engine, places groups, follows each order until it is done or has failed, and answers the engine's questions. It never calls the game itself.
- `game/field.gd` calls the game during a battle, apart from `types.gd`, `watch.gd` and `people.gd` below. Everything it uses is in `NEEDS` and `GAME_NEEDS`. `missing` checks those before anything starts, because the released game skips a call that doesn't exist and says nothing. So add every new name there, and numbers from the game's own lists to `VALUES`, which looks them up by name.
- `game/types.gd` turns placed men and vehicles into a scenario's own unit types. It only sets values that each of them has anyway, never a script, so that saves and joined players' PCs see normal units. What can be changed, and how far, is in `words.json` under `unit_types`. A new field goes there, into `_man` or `_vehicle`, into `NEEDS`, and into a test. The reader follows `from` (`unit_types`), so that nobody else has to.
- **Difficulty:** `levels` in `reader.gd` works out what each level changes, `chosen_in` in the engine which one it is (value `difficulty`), and `harder` in `types.gd` changes the men and vehicles of a group as it is placed, after everything else. Normal must change nothing. What easy and hard do by themselves is in `words.json` under `difficulty`, guessed and not tried in the real game (December 2026).
- A person with a `class` is one man more than the group's `units`. `_place_men` puts them first in a squad, because the game keeps that order. `give_person` sets the type's skill, then makes the man the person, then sets the percentages. Keep this order: each step counts from the one before.
- A promotion in battle makes the game work out a man's senses anew. So such values go through `keep`, never set once.
- A group is a list of men and vehicles, never of squads: the AI makes squads of its own.
- `game/watch.gd` answers what the engine wants to be told about (`docs/messages.md`, "Watching instead of asking"): who noticed whom, who is shot at, who is where. It reads what soldiers know and changes nothing. It has 0.25 ms in a tick and stops when they are used up, so never look through everybody at once there.
- `game/people.gd` turns a man into a person of the story: name, skill, temper, protection, leading, sign. `game/supplies.gd` answers about ammunition, fills it up and helps up the wounded. All three files have `NEEDS` of their own. If something is missing, only scenarios that use it are refused.
- `game/hand_of_host.gd` sets men and vehicles of a running battle down somewhere else, heals them, and brings a removed group back as it was. `gods_eye/units.gd` decides what the host may do with that, gives every answer in words, and says how to undo it. Both reach the battle only through the story engine's own words: a placed unit is a group of the scenario that waits and is sent. `battle.brought` lets such a group come back man by man instead of from its `units`.
- Orders under way are followed one after the other, each with a time of its own (`look`), also within a limit per tick.
- An attack from far away goes through `_advance` in `field.gd`, and storms once it is close. An order to walk isn't enough: with it men stop at the first enemy they meet (seen in the real game, December 2026). Our own order carries a mark, so that `reins.gd` doesn't take it for a player's word.
- Whoever holds a place mans the guns there (`_gunners` in `battle.gd`), unless they lie in wait. `leave_guns` lets go of them with the next order.
- Frozen men are stopped in the middle of a step, and `watch.gd` lets them notice nobody.
- The game ends some orders by itself: a storm after a few seconds, a vehicle's drive for several reasons. `_press` in `battle.gd` gives them again. So never count on one order lasting until it is done. Every order has to end some time, too, or a mission waits for ever: `_ask_if_stuck` counts from `gained`, when they last came nearer, also in a fight, `_share_place` does it once they share the place with enemies, and `CHASE` ends what follows a moving place. After a change run `dev/tests/orders.gd`.
- The game's soldiers keep time by a clock of their own, not by battle time. Compare it only with itself.
- The game's battle clock never goes back, not on the same ground and not in the next battle. So `set_clock` in `field.gd` sets ours at every beginning and after loading. Whatever compares times with the story asks `clock()`, never the game's own number.
- The game hears a key before our nodes do, and asks for some in every frame. So `set_input_as_handled` doesn't keep keys from it: `begin_hands` in `game/aside.gd` does, for the briefing and for the second window of Gods Eye View.
- `is_open` in `field.gd` is true only for the battle we started. The player can load one of their own from the pause menu, and our story must leave that alone.
- `game/war.gd` copies the saved war before every scenario and compares it afterwards.
- Artillery is thrown shell by shell when it is due, and `MOST_FIRES` in `battle.gd` limits how much of it there is at once. A new step that puts something on the field needs such an end, because a stranger's scenario may ask for it in every tick.
- Whatever is switched in the game for a scenario has to be switched back in `give_back`, which also runs when the player leaves through the game's own menu.
- The tries for this part run outside the repository, because they need a stand-in for the game. After a change here, ask for them or run them before the pull request.
- `game/maps.gd` starts the map of a scenario, for battles and the walk view alike (`load_map`), and answers the map editor (`hear`, `told`): settings, a roll of the dice, a typed code, and what a map looks like. `game/country.gd` turns drawn towns, roads, rivers, woods, plateaus and starting places into land, and reads land back into a `survey`. Both look up what they need themselves, in `NEEDS`. If something is missing, only drawn maps are off.
- **Fords:** `format/fords.gd` finds the stretch of river that belongs to a ford, for everybody. `game/fords.gd` puts our own water in the place of the game's in the moment it is added to the map, before it is filled, so that bed, banks and ways are right from the start. It is only used on maps with fords. Tried with the game's water outside the game: heights, both banks as one land, no block for men or vehicles. Not tried in the real game (December 2026).
- **Lakes and marshes:** drawn with the brush for hills (`BRUSHED` in `map_data.gd`). `_lakes` in `country.gd` adds them to the water after the roads are fitted. A marsh goes through `format/fords.gd` and `game/fords.gd` like a ford, but only men get through. The same water plants the shore of both. After a change run `dev/tests/fords.gd`, `dev/tests/detour.gd` (roads led around the water, `edit/detour.gd`) and the parts `lakes` and `fords` of `dev/editor`. Not tried in the real game (December 2026).
- **Fields:** `game/fields.gd` changes what the ground shows and takes trees and bushes off, once the map stands (`end` in `maps.gd`), on every computer in a match for itself. In the walk view `surface.gd` hides the plants instead (`only_look`), so that they can come back. After a change run `dev/tests/fields.gd` and the part `fields` of `dev/editor`. Not tried in the real game (December 2026).
- **Hills:** `format/relief.gd` works out how high the land is, for everybody: checks, flat map, game, World Editor. It knows neither game nor window, so change slopes and what stays flat only there. `game/hills.gd` gives the game an object that answers with those heights, and builds the ground (`raise`, and `remake` on a standing map). No map code makes hills, so `country.hills` is never taken over, and a map without that part is still "all drawn". The height map in the editor (`screens/editor/hills.gd`) is worked out beside the window, never in a frame. After a change run `dev/tests/relief.gd`, `dev/tests/surface.gd` and the part `hills` of `dev/editor`. Tried with the game's map maker outside the game, not in the real game (December 2026). All hills together have one limit on how much is worked out (`PATIENCE`), what stays flat included, so count new kinds of flat things with `_near_line`. "Roll hills" is `edit/rolling.gd`; after a change to either run `dev/tests/rolling.gd`, too.
- A drawn map is put in between two frames, once the land is there and before anything is built on it. `begin` waits for that moment and `end` tells whether it came. If it didn't, the battle isn't started.
- The survey and the walk view get scenarios that no checker has seen. So `usable` in `country.gd` keeps only as much as `words.json` allows, and what would keep the game busy for long (winding rivers, dozens of bridges) is left out and named in `problems`.
- What isn't drawn stays as the code made it, unless something drawn is in its way or changes where it belongs. So the order in `draw` matters.
- `dev/tests/country.gd` tries what works without the game. The rest was tried outside the repository, never in the real game (December 2026).
- Not tried in the real game yet (December 2026): everything. Men per unit, vehicles, shells from above, riding, `again` on the same ground and unit types (the test battle `own_units`) are the ones to look at first.

## Changing the map

- `docs/walk-view.md` says what the walk view does and which messages it knows. Keep it true.
- `game/land.gd` is the only file that builds, digs or breaks something on the map. A new kind of thing needs a `_lay` and a `_take` function there, a check in `_wrong`, its names in `NEEDS`, and a test that builds it, takes it away and compares.
- The game draws shots and hits, keeps small details and hears only from its own camera. So `follow` in `land.gd` takes that camera along with ours, also its direction. A new view of ours has to do the same.
- While our camera looks, the game takes everything for near and draws every tree in full: 17 ms a picture over a town instead of 2.5 (real game, December 2026). `see_from` in `land.gd` keeps far trees and plants as simple as the game has them at that size, and `see_as_before` gives them back on every way out. What it costs now wasn't measured in the real game yet. After a change run `dev/tests/far_trees.gd`.
- `ghosts.gd` shows men and vehicles that aren't there yet, for the walk view (through `troops.gd`) and Gods Eye View. They are pictures from the game's own models and never take part in anything. What a game update took away is left out without a word, because rings and signs say the same.
- `screens/editor/view_3d.gd` is the flat map's twin in the walk view, and `hand.gd` works on both, for everything: `walk.gd` has the mouse only for the camera. What `hand.gd` or `_draw_arrows` needs from a view has to be in `map_view.gd` and `view_3d.gd` alike. Land is only added by the window, because it copies what the map's code made first.
- `screens/editor/plan.gd` shows drawn land that the ground doesn't have yet. A new kind of land that can't change on the standing map needs its shape there. After a change run `dev/tests/plan.gd`.
- `game/surface.gd` shows drawn roads and trees on the standing map, only for the walk view. It never changes what the game has planned, and `let_go` runs on every way out. If an update took something away, its layer goes back to the shapes of `plan.gd`. Tried in a stand-in only (December 2026).
- `carry` in `land.gd` moves the picture of a building while it is dragged. Nothing that clears something away for good (trees, for a building) may run before the hand lets go: `_can_wait` in `walk.gd`.
- `scenario_box/edit/street.gd` plans many buildings at once, along a line or in an area. It asks `map_check.gd` (`has_room`, `road_at`) what is in the way, so a new rule about where a house may stand goes there. The preview and what is built come from the same `plan` in `desk.gd`. It plans trees, cars and craters the same way (`row`, `strewn`), and the roads for new houses (`ways`, `joined`). `tools.gd` (`build`) uses it for Claude, too.
- `trouble` in `map_check.gd` says beforehand what the check would complain about, for the picture under the pointer. A new rule in `_building`, `_work`, `_prop` or `_crater` counts there by itself. A new layer needs its line.
- The houses that a map has by itself are things in the editor, too: `screens/editor/map_houses.gd` gives them ids (`houses.…`) that are never saved. `desk.own_chosen` turns one into two entries, `changes` with `gone` and a building of the maker's own, so ask `desk.now_called(id)` afterwards. `game/houses.gd` is the only file that takes one away in the game.
- `scenario_box/pieces/`: the ready-made pieces, with their names and texts under `map.piece.<file>` in `text/`. `test_ready_pieces` in `dev/tests/map.gd` checks them, and a try places them all.
- `game/buildings.gd` answers `ruined` and brings houses down for `collapse`, through the game's own way of condemning one, so that men inside are warned and the others in a match hear of it from the game. The game lets a church fall only one part at a time, so `tick` there and `_ruin_now` in `land.gd` go on until all of it is down, each part as an event of its own, or joined players would see another ruin. It counts a house as gone from the map by the mark `TAKEN`, which `houses.gd` and `land.gd` set, too. `_is_bare` in `map_check.gd` has to count the same houses, or the editor's warning is wrong. Try it with the part `falling` of the shared run, kept outside the repository.
- `game/minefields.gd` lays mines for `lay_mines`, a limited number and never beside a man, and takes them up before `again` on the same ground. `land.gd` lays the ones that are drawn on the map. The step `put` uses `hand_of_host.gd`, like Gods Eye View. Whoever is set down has no order any more, so `_set_down` in `battle.gd` drops it first. Both tried in a stand-in only (December 2026).
- The game draws windows, doors and shutters of all small houses together. So taking a house away goes through `close_up` in `houses.gd`, or they hang in the air (seen in the real game, December 2026), and `_own_in` in `land.gd` keeps what the first house brings for all others out of what goes with it.
- A house of the map that was gone or in ruins and is taken back can't be the old one before the map is built anew. So `_stand_again` in `land.gd` puts one like it there (`_like`), only in the walk view. For a small house of a village `as_made` in `houses.gd` finds the number from which the map made it, so it looks the same, and `yard_back` shows its fences and sheds again. Without room it waits in `_owed`, and so do more than `MOST_AGAIN` at once, until the map is built anew.
- What the editor calls a kind of thing and its fields stands in `text/en.json` under `map.kind.` and `map.what.`, with a kind of its own in between where it calls a field something else (`map.what.hollow.height`). `dev/tests/language.gd` names what is missing.
- `game/props.gd` builds trees, hedges, walls, fences, cars and the like for `land.gd`. Plants are one node for all of them, built anew in `finish`. What is solid goes through the game's own list, so ways, cover and sight follow. Bushes and hedges are only a picture: say so wherever they are offered.
- In a match every computer changes the houses for itself, after the game has compared the maps (`for_guest`, `_build` in `game/joined.gd`), and in the same order. So whatever `changes` or `buildings` do has to come out the same everywhere, and the game mustn't tell the others of it (`quiet` in `_bring_down`). A new layer that the game doesn't send by itself goes into `for_guest`.
- `lay` is for a start, `change` for the walk view. What can't be taken away on a standing map says `later`, never `there`.
- `game/aside.gd` switches the game's own keys and screen off for the walk view and for Gods Eye View, and puts them back on every way out. So add there whatever else has to rest. The same place lifts the fog, opens roofs over everybody's men, stops the blur at the edges, and leaves a scope or a drone.
- Not tried in the real game yet (December 2026): everything here.

## Screens

- `screens.gd` is the only door: `show_page`, `begin_scenario`, `show(message)`, `tick(battle_time)`, `close_page`, `end_scenario`, and the signal `said(message)`. It decides nothing.
- `docs/playing.md` has every way a player goes through these screens, and what holds everywhere. Keep it true.
- The page remembers what was chosen in `_last` in `screens.gd`, also for "Open a lobby". `main.gd` looks for new packs when the window gets the focus back, but only while the page is in front.
- In `page.gd` a row isn't an entry: the scenario played last has two rows, and search and filters leave some out. `_at` is the row, `_chosen` the place in `entries`, `_shown` leads from one to the other. `choose(i)` takes an entry and makes it visible.
- `look.gd` holds colours, type and shapes, and what all pages are made of: `head`, `page_column`, `shade`, `empty`, `list_row`, `chip`, `told`, `scroll`, `keys`. Build a new screen from these, never from a stylebox of its own. `ACCENT` is for what can be pressed or is chosen, `GOLD` only for goals and victory, `WARN` for what is wrong. Make every label with `look.label` or `look.paragraph`, which keep text from scenarios harmless and untranslated.
- `format/media.gd` is the only one that turns a pack's `.ogg` and `.png` into something to play or show. Godot's own reader believes what a sound says about itself: a tiny one can ask for a huge amount of memory (tried in 4.7.1). So `why_no_sound` looks through each file first, in our own code. Never hand bytes from a pack to the engine without it.
- `sound.gd` plays recordings and music on channels of its own, behind all of the game's, and takes them away in `let_go`. Never change one of the game's. It knows no scenario: which file and when is in `screens.gd`. A line lasts as long as its recording, and the host decides that, so nobody waits for a sound to end.
- `settings.gd` holds everything a player can set, for all parts: a line in `KNOWN`, a row in `ROWS` in `options.gd`, and its words. `look.follow` takes over what concerns the look.
- **Every screen has to work at 150% text, with strong contrast, without motion and without a mouse.** So: sizes of text, and heights that hold text, through `look.px`; colours from `look`, never as numbers and never as the only sign of something; `look.appear` and `look.leave` instead of fading by hand; room for words 40% longer than the English ones. Run `dev/screens` once with `--text=150 --contrast --calm`. With `--long` as well, and `dev/screens` names whatever sticks out of the window. `dev/check.py` runs exactly that at 1280x720.
- **Languages:** every word of ours stands in `text/en.json`. `format/language.gd` puts a translation over it key by key, and whatever is wrong in one is shown in English. Parts without a window go on speaking and logging English: their sentences stand in `en.json` as `why.*`, letter by letter, and `look.again` turns them round on the screen. After changing such a sentence run `dev/tests/language.gd`. `docs/translating.md` is for translators, keep it true. `dev/screens` with `--long` shows whether longer words fit, with `--language=de` the German ones. A new text needs no German: it is shown in English until somebody translates it. No native speaker has read the German one yet, so it calls itself `Deutsch (ungeprüft)` (December 2026).
- `editor.gd` loads the editor's other scripts in `load_all`, when it is first opened, because they are a third of the mod. So a new file of the editor goes into `FILES` or `OTHERS` there, never into `_load_parts` in `main.gd`.
- The editor has a `look` of its own (`twin`), which doesn't follow the settings.
- `signs.gd` puts names above people, and signs at places: open goals, words on the map (`mark`) and `look`, which points there from the edge of the window. Where a place is comes along as `spot` from `battle.gd`, because joined players don't know the places. It lies on layer -1, behind everything the game shows on the screen, and only a `sign` for this player's side, seat or everyone counts.
- `briefing.gd` shows the briefing over the battlefield that already stands, and keeps every key from the game meanwhile. Below the sketch lies the land (`land` in `plan.gd`, `little_map.gd` of the editor), without trenches and starting places. What a sketch may show comes from `plan_of` in `format/library.gd`: only places that players know before the battle, so that it gives no ambush away.
- `pause.gd` is the bar above the game's own pause menu, and what was said. `main.gd` asks in every frame whether that menu is open. The bar takes no focus, because the keys belong to the game's menu. Before `again` and `leave` `battle.gd` closes that menu, or it would stay on the screen.
- "Next" on the closing screen comes from `next_mission` in `format/library.gd`: a campaign's own way first, or else the next scenario in the list. `record` there is asked before `remember` writes the new result down. It also says who has died and doesn't come along (`gone`). Only `for_play` in the reader acts on that: it takes them out of their groups and leaves out lines of the briefing, so everybody who starts a battle hands it `start`.
- `format/campaign.gd` keeps how far a campaign has come, in `user://scenario_box/campaigns.json`. Nothing in that file is trusted. Only the mission at which the campaign stands takes it further, so that playing an old one again costs nobody their place.
- **Saving in the middle** (`docs/messages.md`, "A save"): the story lies as a text on the battle and is written anew in every pause (`_note_story` in `battle.gd`), because the game's own page can save at any time then. `format/saves.gd` makes and reads the text and has the notes for the page.
- Whatever `battle.gd`, `watch.gd`, `people.gd` or `types.gd` newly remembers about a running battle has to go into `_story` and come back in `_take_over`, or it is lost with a save. Same for a new field in `start` (`START` in `saves.gd`) and in an order (`ORDER` in `battle.gd`). If an old story can't go on with the new code, raise `VERSION`.
- What Gods Eye View changed is saved, too (`_with_live` in `battle.gd`, `save` and `_load` in `gods_eye/mode.gd`). `_written` is the maker's scenario and `_s` the one of this battle, so the engine gets `_written` and then the changes. A part of the mode that newly remembers something needs `save` and `load_state`, and trusts nothing that comes in there. A change in a pause has the story noted anew (`_note_in`).
- The game's save functions are called only in `field.gd`, from `SAVE_NEEDS`. If one is missing, only saving is off. `_in_folder` turns the game to our folder and back at once, so the player's own saves are never touched.
- Loads that the player starts on the game's own page arrive in `_hear_loading`. A battle without our story is left alone.
- After loading, `again` goes by way of the menu, because nobody can tell what the battle did to the ground.
- Saving was only tried in a stand-in, never in the real game (December 2026).
- Files with the player's progress are read with `own` and written with `save_own` in `format/writer.gd`: one that can't be read now is never written over, and a damaged one is kept as `.damaged`.
- What runs out does so by battle time from `tick`, so it stands still in a pause. Only fading uses real time.
- `game/main_menu.gd` copies the look of the game's own button and borrows its font, so no file of the game is named or shipped.
- The scripts are compiled from text, one by one. So no `class_name` and no `preload` of our own files: `setup` hands them out.
- The editor (`screens/editor/`): `editor.gd` is its door, `desk.gd` holds what is chosen and does the changes, `hand.gd` the mouse, `window.gd` the panels, `map_view.gd` and `symbols.gd` the drawing, `files.gd` the maker's own packs in `user://scenario_box/mine`. Everything is changed through the shared `edits`. Land comes from the map's code until its layer is taken over (`desk.own`). After a change, run `dev/editor`; its README lists the parts.
- The editor's mission side (the switch Map | Mission): `mission.gd` makes every change of a trigger, group, person, talk, goal or value, through `edits`. `mission_details.gd` is the panel on the right, `sheets.gd` the lists of talks, goals, posts and values, `role_sheet.gd` and `unit_sheet.gd` the sheets for a player role and for a unit type of one's own, `briefing_sheet.gd` the briefing, `difficulty_sheet.gd` what easy and hard change, `trigger_sheet.gd` the frame around one trigger, `blank.gd` the coloured blanks and the searchable list.
- `copy_pack` in `files.gd` copies a whole pack for "Copy all": what the reader let through, everything or nothing. A new kind of file in a pack needs its line there.
- A campaign is in a file of its own beside the open scenario. `missions.gd` is the only one that changes it, at once and with an undo of its own, and `campaign_sheet.gd` shows it. What it remembers is in `mission.remembered`: ask `value_of` for a switch or counter that may come from there. A person whom the pack shares stands in `pack.json`; at most one scenario has them as well, and saving that one brings both together (`_share_changes` in `files.gd`).
- Quick ways from the map to a goal, a trigger or a row of orders are in `quick.gd`, ready-made triggers in `ready.gd`. Both write plain entries through `mission.gd` and keep nothing of their own: a group's way is its first order and the trigger that `led_by_chain` knows by its shape. A new ready-made one needs a line in `ALL`, its `_make_` function, its texts, and values in `_ready_made` in `dev/editor/tries.gd`.
- `with_it.gd` works out what goes along when something is deleted: only what surely makes no sense any more. A new list of steps inside a step goes into its `LISTS`.
- `anything.gd` is the list at Ctrl+K. Rows, tools and things are in it by themselves; a new button of the window needs its line in `_to_do`.
- `carry.gd` is the clipboard of the mission side. Its text can come from a stranger, so `read` lets through only what it knows, and `put` renames with `edits.rename` in a small mission of its own.
- Other words for a condition or a step, which makers know from other editors, stand in `en.json` under `map.also.<word>`.
- `mend.gd` offers what mends a problem with one click. It knows a problem by a part of the checker's sentence (`raw`), so after changing such a sentence run `mended` in `dev/editor`.
- `last_try.gd` tells what ran in the last battle from the editor, from the story engine's notes. In `_note` a whole sentence with a full stop is something that didn't go as the maker wanted; `did` marks the step itself, which isn't shown.
- `trigger_all.gd` shows all triggers while none is open. `same_for.gd` writes triggers once more for other groups, people or areas: a small mission of its own does the renaming, so every new way to name something follows by itself (`mentions.gd`). `_long_mission` in `dev/editor` has it write again what the makers of an example wrote by hand.
- A trigger is stored once and shown three ways: `trigger_lines.gd`, `trigger_nodes.gd` and `trigger_script.gd` only read it and change it through `mission.gd`. So none of them may keep anything of its own, apart from script text with a mistake in it, which changes nothing until it's right. If the trigger was changed elsewhere meanwhile, `_take_over` asks instead of writing over it. Where a node lies is in `desk` in the scenario, and `_put_moved` lets it follow its step.
- Sentences, blanks and their kinds all come from `words.json` through `story/tell.gd`. A new word needs nothing in the editor, unless it brings a new kind of value (`blank.gd`).
- The land has three looks (`land_look.gd`): as on Defilade's own maps, a drawing (`game_look` in `symbols.gd`), and the battlefield itself, live or as a picture from `format/photos.gd`, which comes from the game and is never committed or shared (`docs/map.md`, "How the flat map looks"). Whatever draws land has to work in both, and asks `paper()` for the colour below it. After a change run `looks` in `dev/editor`.
- Every name on the map goes through `_draw_words` in `map_view.gd`, and what an arrow says through `say_along`, so that none lies on another or on a group's sign. A name without room stays away until its thing is chosen or the map is closer. `names_apart` in `dev/editor` tries it.
- Arrows on the map, lines between triggers (`story/links.gd`) and "used by" are worked out from the triggers each time, never saved.
- What the checker says goes through `_in_our_words` in `window.gd` first, because makers never see "event" or "seat". An assistant gets the checker's own words. `first_steps` in `dev/editor` tries it.
- Names and shapes in an open mission can be anything, because the maker may open a damaged file. `_strange_mission` in `dev/editor` looks at one in every view.
- `_follow_map` in `window.gd` notices another map code, also after undo or from an assistant, and asks for its land anew. Until December 2026 only drawn land did that, and the editor went on with the old map's size.
- DefiladeSE's "Mods" button lies above everything at the top left. `_make_room` lets the scenario's name begin behind it, wherever the player has moved it. `_mods_button` in `main.gd` says where it is, and the World Editor has none.
- The editor never saves over a file by itself. What isn't saved goes to `user://scenario_box/autosave`, also when the window has to go (`put_away`). A scenario without a file has a safety copy of its own (`new_<time>_<number>.json`), with the people and words of the pack it was copied from. A safety copy goes only once its work is saved, taken back, or given up by the maker and something else is open.
- `_nothing_lost` and `_kept_safe` in `dev/editor/tries.gd` try the ways in which a maker's work could vanish. A script with a mistake in it isn't in the scenario, so it goes into the safety copy beside it (`scripts`), and `is_saved` is false while there is one. Add to it whenever something new can close, replace or empty what is open.
- News may come while the maker writes (what the map looks like, what the check found). `fill` in `details.gd` waits until the field is left, or the letters after it would be lost or open lists. `_lost_while_typing` tries it.
- `media.gd` is the sheet "Sounds and faces" and the only place where files from the maker's PC come in: from the file window or dropped onto ours. `add_media` in `files.gd` looks through each one with `format/media.gd` before it's written, gives it a plain name, and writes only `.ogg` and `.png` into `media/`. Files on the disk aren't part of undo, so replacing or deleting one always asks, and one that any scenario of the pack uses can't be deleted.
- `files.gd` writes only through `_write`, and sounds and pictures through `_write_bytes`. Both refuse every path outside the maker's own pack. Names for files come from what the reader accepted, never from a raw `pack.json`. `_too_much` refuses files that would make the window stand still.
- The dry run (`dry_view.gd`, mode `dry`) plays `story/dry_run.gd` bit by bit. All that the maker lets happen goes into `plan`, which has the shape of a file in `dry/`, so going back means playing it anew. Nothing in it changes the mission. `dry_run.gd` puts what it tells a player's words for into `seen`, for the window, beside `told`, whose lines belong to `box.gd` and assistants.
- `dry_tests.gd` holds the saved ones in memory. They follow new names at once (`renamed` in `edits.gd`, also on undo) and their files on saving. Only its `drop` deletes a file, and only in the maker's own pack.
- "Play it" hands `main.gd` what is open, and the editor is only hidden during that battle, never closed (`step_aside`), so that undo and view stay. Every way out of the battle has to go through `_back_to_editor`. A battle with `test` in its start writes no progress.
- "Play from here" in the dry run hands `from` along (`moment` in `dry_run.gd`): `battle.gd` places groups as they were there (`_place_as_then`) and loads the engine's state instead of beginning the story. Whatever the dry run newly remembers about groups or people has to go into `moment`, too. Only a battle with `test` in its start gets it.
- `begin.gd` is the "New scenario" sheet, `guided.gd` the guided first mission. The guide works out its step from the scenario each time and changes nothing itself. If a button it points to moves, change it there; `guided` in `dev/editor` presses only what the ring shows. While it is on, `first_steps.gd` stays away.
- `first_steps.gd` works out the list of what comes next from the scenario each time. Nothing of it is saved in the scenario.
- Page and editor close by themselves when a lobby or match begins (`_make_room` in `main.gd`), so that nothing of ours lies over it.
- In the walk view nothing in the middle of the window may catch the mouse. A try checks it.
- After a change, run `dev/screens` and look at the pictures it saves, also at 1280x720.

## Gods Eye View

- The host changes the running battle from above. `docs/gods-eye.md` says how; keep it true.
- `act` in `gods_eye/mode.gd` is the only door for changes. A new action needs its line in `actions.gd` with the right it needs, `act_<name>` in its part, and an `undo` made of other actions, or `null`.
- Nothing from another player may ever become an action, and `rights.now()` is asked anew each time, never remembered.
- Whoever adds, changes or takes out a group, place, trigger, goal or message goes through `gods_eye/live_story.gd` (`add`, `take_out`, `add_all`, `do`). It checks the whole scenario with the Box's checker first, because the engine trusts what it gets. Then `live_parts` in `battle.gd` hears of it, then the engine's section "Live". Never write into `scenario()`.
- `_written` in `battle.gd` stays as the maker wrote it. In the engine, what was taken out stays in `s`, because steps and orders under way may name it; `scenario()` has only what is there.
- Whatever `setup` in the engine works out from the scenario has to be worked out in `_live_ready` too, or a change during a battle doesn't count.
- While the mode is closed it takes no key but its own and costs nothing.
- `game/spare.gd` keeps the view quick with hundreds of men in the picture. Never move a man that somebody can see less often unless the player chose it (the user's rule). Measure pictures a second over several seconds, never the middle value of single pictures: those with a step of the battle in them and those without take turns. After a change run `dev/tests/spare.gd`.
- Open, it draws only what changed. In `game/live_view.gd`, `_draw_still` has the places and the ways of groups, drawn anew when the camera moves or `_still` is emptied, so whatever they depend on has to empty it. Looks at all groups are spread over frames (`_look_at_some`, there and in `mode.gd`): never add one that asks everybody at once in every frame.
- Its screen is in `screens/gods_eye/`, and only `hand.gd` there decides what a click means, for the 3D view and for the map window (`second.gd`). A new key goes into `desk.gd` and into the list in `help.gd`. Try it with `godot --path dev/screens gods_eye.tscn -- --try`, also with `--text=150 --contrast --calm` and in a small window.
- What the others in a match have to hear goes through `online/gods_eye.gd`. Their files don't have what the host added, so a message about it has to carry everything the screen needs.
- In a normal skirmish DefiladeSE's own answer holds it back online, and only `gods_eye/skirmish.gd` may ask `api.is_online_mp()`, because a mod manager can change that answer after everybody's yes. Everything else in the Box asks `_online()` in `main.gd`. Add no second lock. `game/normal.gd` only reads the game's lobby, apart from `one_window`, which has to be given back on every way out.
- A skirmish alone may run in a second program, which no part of the mode reaches. `gods_eye/solo.gd` says beforehand where it is going to run and keeps the player's choice in DefiladeSE, for the Box and for scenarios that are only data, never for other mods. Don't add `"battle_process": "works"` to `mod.json`: F7 would then fail for everybody who never chose. Why the mode doesn't go there is in `docs/gods-eye.md`, "Alone, in the window or in a second program".
- With others it needs a yes from everybody in the battle (`gods_eye/agreement.gd`, `docs/together.md`). An answer counts only for exactly what was asked, so whatever changes what the host may do has to be a new question. No match is refused over it: it is only off.
- Who may order a group is asked in one place, `may_lead` in `battle.gd`. `game/reins.gd` only reads what units were told. It runs in every frame, so measure it after a change. Whatever gives a group to somebody else goes through the step `owner`, never straight to the game, or engine, queue and screen disagree.
- After a change run `dev/tests/gods_eye.gd`, `gods_eye_control.gd`, `gods_eye_story.gd`, `live.gd`, `gods_eye_view.gd`, `gods_eye_skirmish.gd` and `dev/tests/online.gd -- eye`, and for the lobby's part `dev/tests/online.gd` and `together.tscn`. Not tried in the real game yet (December 2026).

## Sending a scenario to joining players

- `docs/sending.md` has the messages and limits. `online/room.gd` starts and stops all of it.
- `parcel.gd`, `letters.gd`, `giver.gd`, `taker.gd` and `store.gd` know neither Steam nor the game. `steam_line.gd` is the only one that knows Steam, and was only tried with a made-up one (December 2026).
- **Only relayed.** Our connections ask Steam to share no internet address, and nothing is sent over one that Steam doesn't call relayed. Make that setting only for our own connections, never for all of Steam.
- Only data is sent. A new part of a scenario goes into the `.json` files, never into a new kind of file or folder, and its numbers get limits in the checker, because the receiver trusts nothing else.
- What the checker finds missing among `reader.absent` is no error: voices may come later or not at all.
- `store.gd` deletes only inside `incoming` and `received`, and never follows a link. Keep it so.
- After a change run `dev/tests/send.gd`.

## Sharing as a file

- `docs/sharing.md` has what players and makers see, the folders, versions and limits. Keep it true. `share/shelf.gd` is the only file that changes `added`, `replaced` and `adding`, and it never touches the mods folder.
- `throw_away` in `store.gd` deletes for both. The shelf hands it its own three folders, and it still refuses everything else and never follows a link.
- `box_version` in the words list comes from `main.gd` or `box.gd`, not from the reader. A test that needs it sets it.
- Our manager's check asks about the Box, because it unpacks files and compiles scripts from text. That is true, so don't write `unzip.gd` in a way that hides it. Every other question is a mistake of ours: look with the manager's `check_mods` example after a change.
- A pack's progress is kept by its id, and lobbies compare the bytes of its `.json` files. So packing changes neither.
- After a change run `dev/tests/share.gd`.

## Gods Eye View

- `gods_eye/keep.gd` notes what the host does from above (`did`), tells it as a diary, and writes it as a scenario of the host's own: from the start again, or from this moment on. It saves through the editor's `files.gd` (`copy_of`) and never writes over a file. Whatever the checker refuses in the result is left out and named to the player. After a change run `dev/tests/gods_eye_keep.gd`. A new kind of action needs its place in `_replay`, or a kept scenario misses it.

## Playing together

- `docs/together.md` has the rules, marks, messages and the way through a match. Keep it true.
- `game/lobby.gd` is the only file that touches the game's lobby. The game doesn't hear of our lobby until it has our label. Everything switched for that goes through `_hold`, so that `_give_back` finds it again. A normal lobby afterwards has to be exactly as without the mod: the tries compare values and connections.
- Never answer a password, a block or a version check in our own code. The window leads to the game's own page. Removing calls the game's own function (`remove` in `lobby.gd`), and only before a match.
- A new message from the window has to be in the list in `_said` in `main.gd`, or it never arrives. The window gets a person's `number`, never their Steam number.
- Our own connection (`send/steam_line.gd`) is never open during a match, on any computer. `_keep_line` in `room.gd` sees to that. Whatever has to be said during a match goes through `notes.gd`.
- **Only the host decides who has which role** (`online/cast.gd`). A player's Box writes a wish and reads the outcome. `seat_of` in `room.gd` is the one answer to who has which, and it has to stay the same for a whole match. Whatever comes from another computer is checked against the scenario in `read` and `read_wish`.
- `room.gd`, `cast.gd`, `story.gd`, `notes.gd` and `same.gd` know neither the game nor Steam. Every text and value from another computer goes through `parcel.shown`, `story.clean` or `same.read` first. A new message for the screens needs an entry in `KINDS`, or the others don't get it.
- The window gets a whole `view` at a time and builds only what has changed, so that news about others takes nobody's focus or text away.
- After a change run `dev/tests/online.gd` and `godot --path dev/screens together.tscn`. Hosting and joining with the whole mod is tried outside the repository, because it needs a stand-in for the game's lobby. Not tried with the real Steam or game yet (December 2026).

## Our mod manager

- `docs/manager.md` has the files that go between the Box and the manager, and the rules for tips about it. Keep it true: the manager's `scenarios.rs` reads and writes the same files.
- `manager/link.gd` is the only file that touches them, and `screens/tips.gd` makes every line about the manager. `_hear_manager` in `main.gd` does what the player asked for there.
- After a change run `dev/tests/manager.gd`. The wishes are tried with the whole mod outside the repository.
- Tips name things that only a coming version of the manager can do. So that version has to be out before the Box is.

## Rules for the mod

From the user:

- **It works without our mod manager.** Building, playing, sharing, installing and playing together all have to work for someone who installs by hand with DefiladeSE. The manager may only make things easier.
- **Multiplayer has its own menu and lobby list,** on the game's own networking through Steam. Its matches never mix with normal ones or change them. Don't go around any of the game's online checks.
- **Everyone in a match has the same mods and the same scenario,** and the mod checks this itself.
- **AI assistants can work with it:** readable files, a checker that answers in text, and a guide made from the same list of steps the mod uses.
- **Mod developers can build on it,** and our mod manager works together with it for them, with test scenarios for trying mods. How is still being planned. The first rule holds here too: the manager is an extra.
- Never change the game's own files.

Following from those, proposed in planning:

- **A scenario is data, never code.** It comes from a stranger, and a script in a mod can do anything on the player's PC. New kinds of steps come from normal mods that a scenario names as needed.
- **Treat every scenario, and every text from another player, as hostile.** Accept only the listed kinds of files (`.json`, `.ogg`, `.png`). Don't use Godot's `load` on them: read the bytes, check the size, then decode. File names must stay inside the pack: no `..`, no full paths, no links, and nothing starting with `\\`, because on Windows even looking for such a file can sign in to a stranger's server. Limit how much a scenario can ask for.
- **Show such text in plain labels only,** never in a `RichTextLabel` with BBCode, whose tags can load files.
- **Leave the player's own saves and campaign alone.** Progress in our campaigns goes in files of our own.
- **One side decides.** The host runs the events and tells the others what to show. Design every part that way from the start, also for one player.
- **Anything read from the game can be deleted already.** The released game shows no error then: `x is Node` silently ends the function, and a call on `x`, `x as Node`, returning it from a function typed `-> Node`, or putting it into an `Array[Node]` crashes the game. A Godot for developers only prints an error. So `is_instance_valid(x)` comes first, and such values stay without a type until then (tried with 4.7.1's release template, December 2026).
- **The Box never starts a program or opens a file or link outside the game.** Copy a path or an address instead. Checks for mods, ours too, ask every player about such calls.
- **Never fail silently.** Name what is wrong and where, in words a player understands. If a game update breaks a part, switch that part off and say so. The player must never be left without a menu.
- Leave normal battles exactly as they were once a scenario is over.

## Licence

GPL 3.0 only, like the mod manager (the user's choice, December 2026). `scenario_box/LICENSE` is a copy of `LICENSE`, because players get only that folder. Don't add code, pictures, sounds or fonts from others unless their licence allows it here, and name them in the README.
