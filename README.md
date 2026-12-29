# The Scenario Box

A planned mod for [Defilade](https://store.steampowered.com/app/5246700/) for building and playing your own scenarios and campaigns. It is an unofficial community project.

> [!IMPORTANT]
> **The Scenario Box needs Defilade - Radio and Dismount.**
> Radio plays all of its sound: music, voices and the custom sounds in missions. This is our own mod and isn't out yet. Both come out together, so this holds from the first version, 0.1.0, on.
>
> [Dismount](https://github.com/NotInTheBand/Defilade-Dismount) shows who sits in your vehicles and lets men out one by one, in missions whose maker turned that on. It is our own mod, too, and isn't out yet either. Without it you can still play everything.
>
> **You don't need our mod manager for either.** It's only needed to add your own songs to the radio.

**Status: being tested. There is nothing to download or install yet.** In December 2026 missions have started, run and ended in the real game on one PC, and the editor has opened there. Much of the rest was only tried outside the game, and playing together has never been tried with a second person. So what stands below is a goal, not a promise. Parts may change or turn out not to be possible.

## The idea

Defilade gives you battles. The Scenario Box should let you tell a story with them: who is where, what happens when, who says what, and what comes next. The inspiration is the editors of StarCraft 2, Warcraft 3 and Arma.

### For players

- A **Scenarios** button in the main menu, with scenarios and campaigns to choose from. They are meant to come from players: what comes with the mod are **Demo Missions**, made to learn from and to show what is possible.
- Missions with goals, briefings, people who talk to each other, text on the screen and surprises.
- Campaigns that remember what you did in earlier missions.
- Add a scenario by dropping its .zip onto the game's window. Update it, go back to the version before, or remove it on the same page. Built, but tried outside the game only.
- Scenarios to play together, in a menu and lobby list of their own, so they never mix with normal matches. Mostly players against the AI, perhaps also against each other, and perhaps with uneven sides such as 7 against 1, or with up to six sides, each against all others. It is built and will be in the first version as **experimental**: it has never been tried with a second person, so expect matches that don't start or that break off.

### For scenario makers

- An editor inside the game: place groups, mark places and routes, and choose who leads each group: a player, the story or the AI.
- Events that read like sentences: *when* this happens, *only if* that is true, *do* these things in order. No programming needed.
- Conversations written like a script, with choices for the player.
- The same editor as a program of its own, which opens without the game, with a map from above and a simple 3D view. Playing needs Defilade. Built, and tried on Linux only, with no download yet.
- A quick way to test: start your scenario from the editor and come straight back to it.
- Generated maps you can keep and change. A map editor is being built: trenches, buildings, towns, roads and rivers of your own. No part of it has run in the game yet.
- Triggers in three ways: as sentences with blanks to fill in, as nodes, or as a short script. All three show the same trigger. Built, but tried outside the game only.
- An easy way in: a guided first mission, eight half-finished missions to begin from that find their own place on your map, and a guide inside the editor. Built, but tried outside the game only.
- Your own AI assistant can join in: you tell Claude "put a commander with a few guards in this village", and it appears in the open editor, where you can undo it. In a running battle it can command a side for you, and so can other AI programs that speak MCP. Off unless you turn it on. The Claude app needs a small helper for it, a separate download. Tried outside the game only.
- One button makes a .zip to send to friends, with a text for a page on Nexus Mods. Tried outside the game only.
- Scenarios saved as readable text files, so you can also write them by hand or with an AI assistant, and check them for mistakes without starting the game.

### For mod developers

- A base to build on: your mod could add new kinds of events and steps, which scenario makers then use without programming.
- Ready-made test scenarios that put your mod into a certain situation, so you can try the same thing again after each change.
- Help from [Defilade Mod Management](https://github.com/NotInTheBand/Defilade-Mod-Manager), our mod manager, for example to turn on the mods a scenario needs, or to see which lobbies are open. This would be an extra. Everything in The Scenario Box should work without it.

How these fit together is still being planned.

## What you would need

- Defilade on Steam.
- [Defilade Script Extender (DefiladeSE)](https://www.nexusmods.com/defilade/mods/3), which loads mods.

- Defilade - Radio, our own mod for all the sound. It isn't out yet, and its address will stand here.
- [Dismount](https://github.com/NotInTheBand/Defilade-Dismount), our own mod that shows who sits in a vehicle. It isn't out yet.

No mod manager will be required. Installing by hand should always work.

## Scenarios from other people

A scenario should hold only data: text, sounds and pictures, never program code. That way, trying a stranger's scenario doesn't mean running a stranger's program.

## Look at the draft

[`docs/format.md`](docs/format.md) describes the scenario file and [`docs/words.md`](docs/words.md) every condition, step and goal. **Don't build real scenarios with it yet,** because the format may still change.

With the free [Godot 4.7](https://godotengine.org/download) program you can already check a scenario for mistakes, and play its story as text without a battle:

```
godot --headless --no-header --path . --script scenario_box/box.gd -- check dev/tests/night_bridge
godot --headless --no-header --path . --script scenario_box/box.gd -- dry dev/tests/night_bridge hold
```

"0 errors" means that the files fit together. It doesn't mean that a scenario is fun, can be won, or works in the game.

The Demo Missions are in [`scenario_box/examples/`](scenario_box/examples/README.md). In the game, each has a button that opens a copy in the editor, to take apart and change. Seven of them are for several players, with roles to pick: four together, three against each other. How building in the editor works is in the [maker's guide](scenario_box/makers-guide.md). For AI assistants there is a [guide](scenario_box/assistant-guide.md) to writing a scenario.

## Ideas and questions

Open an [issue](https://github.com/NotInTheBand/The-Scenario-Box/issues). What scenario would you like to make, and what would you need for it?

## Licence

Copyright (C) 2026 NotInTheBand. This mod is free software under the [GNU General Public License, version 3](LICENSE), like our [mod manager](https://github.com/NotInTheBand/Defilade-Mod-Manager). You can use, change and share it, as long as versions you share stay under the same licence and come with their source. It comes without any warranty.

The licence is for what is in this repository. A scenario you write yourself is yours.

The tables for unpacking `.m4a` recordings (`scenario_box/edit/m4a_tables.gd`) come from [FFmpeg](https://ffmpeg.org), Copyright (c) 2005-2006 Oded Shimon and 2006-2007 Maxim Gavrilov, LGPL 2.1 or later.
