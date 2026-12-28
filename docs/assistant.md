# An AI assistant in the open editor

A maker talks to an assistant such as Claude in their own words, and the mission that is open in the editor changes in front of them. The assistant runs in a program of its own on the same PC. This page is for whoever connects one or works on this part. What the assistant itself has to know is in [`letterbox.md`](../scenario_box/assistant/letterbox.md) and the [guide](../scenario_box/assistant-guide.md).

**Tried in December 2026 outside the game only**, on Linux: the editor with a made-up map, the helper below with both generations of its protocol, and Claude Code finding it. Not tried: the real game, Windows, and installing the extension in the Claude app.

## Who may do what

- It is **off until the maker turns it on** with the button "Claude" at the top of the editor, and off again when the editor closes. The editor closes when a lobby or a match begins, so this can't change anything in a battle. For that there is the [AI commander](commander.md), which is switched on by itself.
- "Only let it look" refuses every change.
- **Wait**, in the bar over the map, refuses every change until the maker presses it again. **Stop** turns the assistant off.
- The Box opens no port and no connection. What an assistant reads goes to its maker's company like everything else a person tells it. The button says so.
- Every change can be undone, is checked before it counts, and isn't saved until the maker presses Save.
- While the maker tries the mission in a battle, the assistant can go on working. It changes the mission in the editor, not the battle, and each change is kept in the safety copy at once.

## Connecting

| | |
| --- | --- |
| The Claude app | Get the Claude helper. Then Settings, Extensions (in newer versions under "Desktop app", "Manage"), Advanced settings, Install Extension, and choose `scenario-box.mcpb` from it. Once is enough |
| Claude Code | Open the folder below. It finds `CLAUDE.md` there and writes asks as files. With the helper's `server.js` in the folder, turn Claude off and on in the editor. Then there is a `.mcp.json`, and it has the tools as its own |
| Other programs that speak MCP | Start `node server.js` from the helper. Its README has the steps for some of them |
| Anything that can write files | Write an ask, read the answer |

## The Claude helper

A small program that needs Node 18 (the Claude app brings its own). It is **a download of its own, not part of the Box**, because mod managers can't check program files and rightly ask every player about them (the user's decision, December 2026). The Box never brings it, fetches it or starts it.

It is in [`claude_helper/`](../claude_helper/). `python3 claude_helper/pack.py` makes the download in `build/`: `scenario-box.mcpb` for the Claude app, `server.js` for other programs, and a README. The program finds the letterbox by itself and takes the list of tools from there, so an older helper goes on working with a newer Box. Its page needs the user's yes, like every release.

## The letterbox

The folder is `user://scenario_box/assistant`, which on Windows is `%APPDATA%\Godot\app_userdata\Defilade\scenario_box\assistant`. The editor writes it anew each time it is turned on. The [World Editor](world-editor.md) uses the same one, or `Scenario Box World Editor/scenario_box/assistant` if Defilade isn't on the PC.

| File | What it is |
| --- | --- |
| `state.json` | `{"open": true, "at": <time>, "by": <window>, "mission": <title>}`, written every 2 seconds. Missing or older than 12 seconds: nobody listens. Of two open editors, the one that was turned on last has the folder |
| `asks/<name>.json` | `{"tool": "look", "with": {}}`. Names have letters, digits, `_` and `-`. At most 1 MB. The editor takes it away |
| `asks.txt` | The other way for an ask, which the helper uses: one line of `{"name": "<name>.json", "until": <time>, "tool": "look", "with": {}}` added at its end. The Box lays the file out empty and never writes into it. Never make it yourself: if it is missing, use `asks/`. After `until` an ask doesn't count any more |
| `answers/<the same name>.json` | `{"ok": true, "text": "..."}`. A picture adds `"picture"`, its path |
| `tools.json` | All tools with their fields, as MCP describes tools |
| `server.js` | Only if the maker put it there: the Claude helper, which hands asks and answers between MCP and this folder. By hand: `node server.js look` |
| `CLAUDE.md`, `AGENTS.md`, `GUIDE.md` | What the assistant has to know |

**Why two ways:** Windows gives an app from its Store, such as the Claude app, a private copy of every *new* file that it or a program started by it makes under `AppData`. The game never sees those. Changes to a file that is there already do arrive ([Microsoft](https://learn.microsoft.com/en-us/windows/msix/desktop/desktop-to-uwp-behind-the-scenes), read in December 2026, not tried with the Claude app yet). So an assistant inside of such an app that writes files into `asks/` by hand is not heard there. With the helper it should be.

## The tools

| Tool | |
| --- | --- |
| `look` | The mission in short, and what the maker means by "here": pins, what is chosen, the last click, what the map is good for, and whether it is dusk there |
| `read` | Entries in full, triggers also as a [script](script.md). `voices` lists every line that can be recorded, and what its file has to be called ([voices.md](voices.md)). `media` lists the sounds and pictures of the pack, with their lengths |
| `ground` | What lies around a spot, how far one sees from it, what stands between two spots |
| `picture` | The plan from above |
| `change` | `put`, `set`, `drop`, `move`, `turn`, `rename` and `script`, all of a list or nothing, as one step. `build` lays a village, a row of trees or a field of craters, `ruin` and `clear` change the houses in an area, also those of the map |
| `take_back` | Takes back one of its own changes and leaves what came later |
| `try` | A dry run, with `through` also the players' part, as "Play it through" in the window does |
| `show` | Moves the maker's view |
| `words` | The words of a mission and the chapters of the guide |

The fields are in [`tools.json`](../scenario_box/assistant/tools.json), and only there.

## What the maker sees

- The button at the top says whether Claude can help, is working, or has made changes that nobody has looked at yet.
- While it works, a bar over the map says what it is doing. If it told how many changes are `left`, the bar counts them.
- What it made or changed has a violet frame on the map and "new" or "changed" in the lists. A cross marks where something was. A pointer goes to each change.
- While nothing is chosen, the list on the right has the wish in the maker's own words and a line for each change, which shows it or takes it back. **Undo all** takes back the whole wish as one step, and leaves what the maker changed since. The assistant hears of that with its next `look`.
- The marks go with **Keep all**, on saving, and when the next wish begins. What the maker changes themselves loses its mark. **Keep all** changes nothing else, because every change is in the mission already.

Changes belong to one wish if they carry the same `wish`. Only what it does in one `change` is one step.

## When both work at the same time

- There is one list of steps for undo. Each knows whether the maker or the assistant made it.
- An ask waits while the maker drags something, types, has a list open or answers a question, at most 10 seconds. Then it is refused with that reason.
- If the maker changed an entry after the assistant last looked, a change to it is refused, and the answer holds the entry as it is now. An entry that was told only in part counts as seen once it was read. This also holds for a list of groups and all of `lists`.
- While the maker writes the script of a trigger, the assistant can't change that trigger, rename what it names, or take back its own change of it.
- The step that the maker has chosen stays chosen when the assistant puts others before it. If it is gone, nothing is chosen, so that Delete never hits another one.
- A new mistake refuses the whole change, and the answer says how to mend it. `"unfinished": true` lets it through.
- The view goes to a change only if the maker has done nothing for 4 seconds and can't see it.

## The scripts

| Script | |
| --- | --- |
| `assistant/link.gd` | On and off, who may change what, pictures, pins |
| `assistant/folder.gd` | The folder: asks and answers as files. Also used in a battle ([commander.md](commander.md)) |
| `assistant/tools.gd` | What each tool does. Changes go through `edit/edits.gd` |
| `assistant/marks.gd`, `assistant/panel.gd` | What the maker sees of it: marks and pointer on the map; button, bar and lists |
| `edit/ground.gd` | Questions about the land, from the plan |

An ask is treated like a stranger's file. `tools.json`, `tools.gd` and `letterbox.md` say the same thing three times, so change them together. `godot --path dev/editor -- --only=assistant` tries all of it, and `-- --play --assistant=<folder>` opens the editor with its letterbox in a folder of your choice, for trying a real assistant.
