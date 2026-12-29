# The World Editor: the editor without the game

A program of its own for Windows, Mac and Linux with the same editor as in the game: the map, the mission, triggers, checks and Claude. It opens in a second or two, because it never starts Defilade. It has a map from above and a simple 3D view. Playing a mission needs the game.

The code is in [`world_editor/`](../world_editor/), a small Godot project. The mod's own folder `scenario_box/` goes into the program as it is, and its scripts are compiled from text like in the game. So whatever is built into the editor is in both, and nothing of the editor may be written twice. The program only has what the game would have done.

**Tried in December 2026:** all of it on Linux, starting it and its own check on Windows 11, and the land that it makes with the game's own map maker outside the game. Never on a real Mac, and none of its missions in the real game.

## What a maker meets

1. **Start.** Beside our own example all Demo Missions can be opened as a copy. The page "Build" says where missions go. If Defilade was found, they are in the game's own list, and the other way round. If the mod in the game has another version, the page says so.
2. **New scenario, Choose a map.** *New land* and *Empty land* are made here. *Seen in Defilade* lists the maps that the editor inside the game has shown on this PC.
3. **Building** is as in the game.
4. **Look in 3D** shows the land, works, buildings and people in plain shapes of our own. Choosing, placing, moving and turning things works as in the game's walk view, and so does undo.
5. **Play it** says how to play the mission in Defilade, and offers to save first.

Our mod manager can start the program with a scenario (docs/manager.md, "The World Editor"). Then it opens at once, and the page "Build" comes when the maker goes back.

If Defilade comes to the PC later, the program offers to copy the missions made before into the game's folder. The old ones stay.

## Where things lie

| What | Where |
|---|---|
| Missions, pieces, the letterbox for Claude, copies of maps | `scenario_box` in Defilade's folder for user data. Without Defilade in our own |
| Safety copies of unsaved work | always in our own, so that game and program never take each other's |

Our own folder is `Scenario Box World Editor`, on Windows in `%APPDATA%`. `home.gd` finds Defilade's: on Linux in Steam's folders for Proton, also on other disks. It writes only inside `scenario_box`.

## Land

There are three kinds, and `stand_in.gd` answers the messages of [`map.md`](map.md) for all of them.

- **Made here** (`scenario_box/edit/own_land.gd`, which the game's editor uses for maps with a size of their own). All six layers of it are drawn land in the scenario, so the game builds it as it stands and needs nothing from us. Its survey has `"own": true`, and the window then puts the country into the scenario together with the code. It has no `houses`, because Defilade fills towns by itself. The 3D view shows pale blocks there and says that they are a guess.
- **Seen in the game.** `scenario_box/format/atlas.gd` keeps a copy of every survey that the game's side sends to the editor, in `user://scenario_box/maps`: `<CODE>.json`, for drawn land `<CODE>_<fingerprint>.json`, at most 200 of each. **These copies come from the game. They stay on the player's PC and never go into a pack, a lobby, this repository or a download.** `pictures/` holds up to 30 pictures of battlefields from above (`format/photos.gd`), so that the map can show the real ground here, too. `about.json` says which versions made them. A copy counts for the same map at another time of day, too, because no land depends on that.
- **Unknown.** A mission on a map from a code that nobody on this PC has looked at. The program says to open it in the game's editor once. It never guesses land.

If only a part of the land is drawn, the copy of the bare map is used with the drawn parts on top. Houses near a town that changed are left out. The game also lays some roads, woods and high ground anew then, which only it can show, and the list of problems says so.

## The 3D view

It is `game/walk.gd` of the mod, with stand-ins for what needs the game: `view/field.gd` for the battlefield, `view/land.gd` and `view/scenery.gd` for the ground and everything on it, `view/war.gd` for the saved war. `view/shapes.gd` makes the meshes. Nothing in it is copied from the game. Where things lie is right. How high and how they look is only about right. Groups, areas and routes are moved there with the same hand as on the map (docs/walk-view.md). Whether something really fits, only the game can say.

Tab and "From above" work here, too: the same land from straight above, as a map. So does U, "Side by side".

When `walk.gd` calls something new, it needs an answer here too.

## Words

`words.json` has the sentences that differ from the game's, under the same keys as `scenario_box/text/en.json`, and those that only exist here.

## Trying it

`self_check.gd` is in the download and looks whether the program works on a PC, without anybody at the mouse. It also draws a hill, a lake and a street, puts a ready-made farm down, looks from straight above and plays the mission through. Its top says how to start it.

```
godot --headless --no-header --path . --script dev/tests/world_editor.gd        # copies, folders, land and answers
python3 dev/world_editor.py [folder for pictures]        # the whole program, with a made-up Defilade
godot --path world_editor -- --box=$PWD/scenario_box --home=/nowhere --own=<folder>        # use it yourself
```

`--only=manager` behind the second tries being started by our mod manager. `--home` stands in for the user's folder, so that no real missions are touched. `dev/check.py` runs the first two. `--only=sizes` behind the second tries the narrowest and the widest map (800 and 4,000 m), in every view, and changes one into the other.

## Making the downloads

`python3 world_editor/pack.py <Godot 4.7.1>` makes three zips in `build/`. Beside the program lie `How to.html` (from `how_to/`, its pictures come from `dev/world_editor.py --how-to`) and the Claude helper, as a file and as a folder, because some versions of the Claude app for Windows install only the folder. `--with-mod` adds the mod for somebody who tries both together. The first time it fetches Godot's own programs, about 150 MB, and compares them with the SHA-256 that is written in the script. A new Godot needs new ones. The programs aren't signed by a company, so Windows and macOS warn at the first start, and `Read me first.txt` explains it.

**Publishing them needs the user's yes, like every release.** The version is the mod's own, from `scenario_box/mod.json`.
