# The Scenario Box

A framework mod for the Steam game Defilade: build, test, play and share scenarios and campaigns. Its button in the main menu is called **Scenarios**. The user's models are the StarCraft 2 and Warcraft 3 editors, Arma 3 and Arma Reforger.

**State (December 2026): just starting.** Nothing here has been tried in the game. First comes one finished mission that runs from a text file, then campaigns, the editor, playing together, and changing maps.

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
- `dev/`: tries and tools that players don't get. `words_page.py` makes `docs/words.md` from `scenario_box/format/words.json`, the one list of conditions, steps, goals and orders. Run it after every change to that list. `assistant_guide.py` puts the same list into `scenario_box/assistant-guide.md`, so run that too. `dev/screens` shows and tries every screen without the game: `godot --path dev/screens`.
- `docs/`: what several parts have to agree on. `messages.md` fixes what story engine, game layer and screens say to each other, `format.md` and `words.md` the scenario file. Where the draft in `format/` differs, these count.
- `test_scenarios/`: The Test Range, small scenarios for mod developers, each putting a mod into one situation. The first three are in `test_range/`.
- `scenario_box/examples/`: the missions that come with the mod. Their maps aren't chosen yet, and nobody has played them. After a change, run the checker and every file in `dry/`.
- `scenario_box/assistant-guide.md`: the guide from which an AI assistant can write a scenario without reading anything else. Keep it true and complete, and keep its example mission passing the checker.
- `format/`: draft of the scenario format, an example campaign, a checker in Python and its tests. The checker is a trial; the real one is meant to be the mod's own code, so that the game and the tools can't disagree.

Before pushing a change to `format/`: `python3 format/test_check.py`. Keep `format/README.md` and the example in step with the checker.

## Screens

- `screens.gd` is the only door: `show_page`, `begin_scenario`, `show(message)`, `tick(battle_time)`, `close_page`, `end_scenario`, and the signal `said(message)`. It decides nothing.
- `look.gd` holds colours, type and shapes. Make every label with `look.label` or `look.paragraph`, which keep text from scenarios harmless and untranslated.
- What runs out does so by battle time from `tick`, so it stands still in a pause. Only fading uses real time.
- `game/main_menu.gd` copies the look of the game's own button and borrows its font, so no file of the game is named or shipped.
- The scripts are compiled from text, one by one. So no `class_name` and no `preload` of our own files: `setup` hands them out.
- After a change, run `dev/screens` and look at the pictures it saves, also at 1280x720.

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
- **Never fail silently.** Name what is wrong and where, in words a player understands. If a game update breaks a part, switch that part off and say so. The player must never be left without a menu.
- Leave normal battles exactly as they were once a scenario is over.

## Licence

GPL 3.0 only, like the mod manager (the user's choice, December 2026). `scenario_box/LICENSE` is a copy of `LICENSE`, because players get only that folder. Don't add code, pictures, sounds or fonts from others unless their licence allows it here, and name them in the README.
