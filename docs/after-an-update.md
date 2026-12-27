# When Defilade gets an update

The Scenario Box calls parts of Defilade that weren't made for mods. An update can change them on any day. This page says what players see then, and what we do. It is for people who work on the mod.

## What players see

- The mod looks up every name it needs, the first time the Scenarios page opens. A part that lacks something is off, and the page says which, in words: "own unit types", "playing together". Scenarios that don't need it can still be played, and one that does says why it doesn't start. Two things are only left out, with a word at the start of the battle: mines that are laid during it, and what easy and hard change.
- If battles can't be started at all, the page says that and nothing starts. Building and checking in the editor still work.
- The released game leaves out a call that no longer fits, without a word. So the mod also works out a **mark**: a few letters that change when a function we use takes something else than before. If a mark isn't in `TRIED` in `care/health.gd`, the page says that Defilade has changed and most things should work. It never keeps anybody from playing.
- If loading makes no step for five minutes, it is given up, with a way back to the menu.
- "Copy report" in the Options puts the versions, the mark, what is off, the mods and our last notes on the clipboard. Nothing is sent.

`TRIED` is empty until the mod has run in the real game. Until then there is no line about marks.

## What we do

1. **Compare.** A private tool (not here, because it reads the game's scripts) looks for every name and every call in the new version, and lists the functions we use that have changed inside. A function can keep its name and do something else, so those have to be read. Four of our scripts are laid on top of one of the game's (`WATER`, `LAND`, `WOOD` and `CAUSEWAY` in `game/`). If the game's gets a variable that ours has, too, ours no longer compiles, although no name is missing. The tool looks for that as well.
2. **Mend** in `scenario_box/game/`. Nothing outside that folder calls the game, apart from `send/steam_line.gd` and `main.gd`.
3. **Run the try in the real game,** in a separate copy. The most important steps first: start a battle on empty ground, play one mission to its end, leave it, and see that the saved war is as before.
4. **Add the mark** from the report of that run to `TRIED`, with the version of the game.
5. Release with the smallest step in the version, once the user says yes. Until it is out, a note on the mod's page says what is off.

Nobody has to hurry because of a name that is gone: the mod has already switched that part off. A changed mark without anything missing is the case to look at first.

## After a crash

`care/diary.gd` writes what is going on into `<user data>/scenario_box/report/now.txt`, line by line. When the game closes the usual way, the last line is "closed". If it isn't, and a battle, the editor or a lobby of ours was open, the page says at the next start that the game stopped during it. It doesn't say whose fault it was, because nobody can tell from there. The notes of that run stay in `stopped.txt` and go into the report.

- A new thing that can be going on needs its line in `_going_on` in `main.gd`.
- Write to the diary through `_note` in `main.gd`, or `log_line` of the parts. Never put the name of a player or a text from a lobby into it, because players paste the report in public.
- Two copies of the game at the same time share these files, so the second may tell of a crash that wasn't one.
