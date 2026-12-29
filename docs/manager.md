# Working with our mod manager

[Defilade Mod Management](https://github.com/NotInTheBand/Defilade-Mod-Manager) is our mod manager. The Scenario Box needs nothing from it: without it, no button is missing and nothing is worse. With it, some things take fewer steps. This page is for people who change either side.

**Tried only outside the game (December 2026).** Except for Edit: on 29 December 2026 the manager opened missions in the World Editor and in the real game (0.1.277) on a Windows PC, one of the player's own and somebody else's, and both were saved. Not tried there: Edit while the game is closed.

## What goes between them

Small files in `<user data>/scenario_box/manager`. Nothing goes over the network. Each side reads them as if a stranger had written them, because every mod can write there.

| File | Written by | |
| --- | --- | --- |
| `manager.json` | manager, at each start of the game | `{"rules": 1, "version": "0.6.1", "at": 1766480000}`. It is there. Counts for 90 days |
| `wish.json` | manager | What the player asked for. The Box looks once a second at the main menu, does it once and deletes it. After 10 minutes it is forgotten |
| `lobbies.json` | Box, after each search, and only if the manager is there | The lobbies there were |
| `tips.json` | Box | `{"on": false}`: the player has hidden the tips |

The manager also lists the scenarios in `<user data>/scenario_box/mine` and `added`. It only reads there. What counts if one is also in the mods folder is in [sharing.md](sharing.md#where-it-lies).

Times are seconds since 1970.

A wish is one of these. None of them starts a battle, joins a lobby or takes away a window that is open:

- `{"what": "scenario", "pack": "<id>", "scenario": "<name>", "at": ...}` opens the Scenarios page with this one chosen.
- `{"what": "edit", "pack": "<id>", "scenario": "<name>", "mine": true, "at": ...}` opens this one in the editor. `mine` means the one in the player's own missions, which can have the same id as the mod they made of it. Anything else opens as a copy, and its files stay as they are. If it isn't there, the Scenarios page opens.
- `{"what": "lobbies", "at": ...}` opens the window for playing together.
- `{"what": "find", "at": ...}` searches once for lobbies. Steam does one search at a time and a new one ends the last, so it waits until neither the game nor our window can be in the middle of one.

## The World Editor

The manager can also start the [World Editor](world-editor.md) with a scenario, without the game:

```
<program> -- --data=<Defilade's folder for user data> --pack=<folder of the pack> --scenario=<name>
```

`--data` makes sure that both look in the same place, so what is saved there shows up in the manager's list. It counts only if it ends in `Godot/app_userdata/Defilade` and is there. A pack in `scenario_box/mine` below it is worked on itself, every other one as a copy.

The player shows the manager where the program is. We leave no note of it, because any mod could write another program into that.

## Lobbies

`lobbies.json`: `{"rules": 1, "at": ..., "lobbies": [...]}`. Each lobby has `title`, `about`, `minutes`, `people`, `seats`, `versus`, `state`, `locked`, `same_game`, `have` (the scenario is here already) and `needs` (`[{"id", "page"}]`, `page` is the mod's number on Nexus Mods or 0). Lobbies for invited players aren't in it, and neither are names of people or Steam's numbers.

The page number comes from `dmm-source.json`, which the manager puts beside a mod it installed. A stranger's lobby can name a wrong one, so nobody follows it without a click, and it only ever leads to a page for Defilade on Nexus Mods.

"Copy the list of ..." in a lobby puts the other player's mods on the clipboard, in the text form that the manager reads under Preset, Paste a list. It is text, so people can also just read it.

## Tips about the manager

The user wants the Box to recommend the manager wherever it adds something. `screens/tips.gd` makes the lines, and their words are in `text/en.json` under `tip.`.

- Only at a place where the manager really helps with what the player is doing there, and only what a published version of it can do.
- Never as if something needed it.
- Never during a battle, and one line at a time where possible.
- "Hide tips" hides all of them for good. The Mod manager button on the Scenarios page stays and can bring them back.
- With the manager there, `tip.<place>.have` says what to do in it. Without such a text there is no line.
- No link is opened, because a mod that opens web pages is what our own manager warns about. The address is copied instead.
