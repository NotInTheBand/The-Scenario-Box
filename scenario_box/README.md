# The mod's folder

Not usable yet. This becomes the folder that players copy into Defilade's `mods` folder. Everything the mod needs has to be in here, and nothing else.

The planned layout, from the bottom up:

| Path | What goes there | May use |
| --- | --- | --- |
| `format/` | Reads, checks and writes scenario files, their maps and reusable pieces. The same code runs in the game and outside it. `words.json` is the one list of conditions and steps, from which the editor, the checker and the guide for AI assistants are made | Nothing else |
| `edit/` | Every change that an editor can make to a scenario's map, with undo and redo, and finding places for a mission on another map. No windows in it | `format/` |
| `assistant/` | Lets an AI assistant such as Claude work on the mission that is open in the editor, when the maker turns it on ([`docs/assistant.md`](../docs/assistant.md)) | `edit/`, `format/`, `story/`, the editor's window |
| `story/` | The story engine: events, stages, talks, goals and what a campaign remembers. Knows nothing about Defilade, so it can run and be tested without the game. What it says to the others is in [`docs/messages.md`](../docs/messages.md) | `format/` |
| `game/` | The only part that touches Defilade: start a battle, place, order, end, clean up. After a game update, this is the place to mend. Also changes the map for a scenario, and holds the walk view of the map editor ([`docs/walk-view.md`](../docs/walk-view.md)) | Messages from `story/`, `format/` |
| `screens/` | The Scenarios button and page, dialogue, goals, closing screen, and the map editor's window in `screens/editor/`. Shows what it is told and decides nothing. The editor changes a scenario only through `edit/` | Messages from `story/` |
| `send/` | How a scenario gets from the host to a player who hasn't got it: the list with fingerprints, the messages, both sides, and where it is kept. See [`docs/sending.md`](../docs/sending.md) | `format/`. Only `steam_line.gd` knows Steam |
| `share/` | A scenario as a file: making the .zip, reading one, versions, and what the player added, updated or removed. See [`docs/sharing.md`](../docs/sharing.md) | `format/`, `send/` for its checks |
| `online/` | Playing together: what happens in our own lobbies, the story for everyone, comparing mods. Experimental: never tried with a second person | `send/` |
| `manager/` | The line to our mod manager, which may be there or not. See [`docs/manager.md`](../docs/manager.md) | Nothing else |
| `care/` | Notes what is going on, notices a crash or an update of the game that broke something, and makes the report that players copy ([`docs/after-an-update.md`](../docs/after-an-update.md)) | The lists in `game/` |
| `examples/` | The Demo Missions: made to learn from and to show what a scenario can do | |
| `starters/` | Half-finished missions that a maker can begin from in the editor | |
| `makers-guide.md` | How to build a mission in the editor, for people. The editor shows it at F1 | |
| `assistant-guide.md` | How to write a scenario, for AI assistants and people. What can be drawn on its map is in `assistant-guide-maps.md` | |
| `text/` | The mod's own words, one file per language | |
| `LICENSE` | A copy of the licence, because players get only this folder | |
| `box.gd` | Check, dry run, a look at the map, renaming and packing as commands, outside the game | `format/`, `share/`, `story/`, `edit/` |
| `mod.json`, `main.gd` | What DefiladeSE reads first. `main.gd` only starts the other parts | |

The story engine runs on one side only, the host, and sends its results to the screens as messages, also when somebody plays alone.
