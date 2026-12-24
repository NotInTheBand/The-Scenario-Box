# An AI program as the commander

In [Gods Eye View](gods-eye.md) the host can let an AI program on their PC command in the running battle: Claude, ChatGPT, or any other that speaks MCP or can write files. It leads a side, or is the game master, does what the host wants, and keeps the battle going until the host stops it.

**Tried in December 2026 in the real game on Windows**, twice, with a made-up program in place of a real AI. In a battle of 16 to 20 men it was answered within 0.2 seconds, also with the keyboard in another window and with the game minimised, and the battle went on at full speed. The men went where it sent them, the game's AI took over after 90 seconds of silence, Stop reached it, and the helper program found the battle. With 200 men against 200, one order to all 25 groups was answered in 0.1 seconds, and the battle kept its full speed, too. Hardly anybody had fallen by the end of that one. Not tried: a real AI program, a heavy fight with losses, others in the match.

## What everything follows from

- **The host goes first.** Whoever the host or a player gives an order by hand is out of the AI's hands from then on, until the host gives them back. Triggers of the AI don't move them either, also not through own steps and blanks. The host sees each step with its reason, can take back every single one, hold everything up, or stop it.
- **It gives aims, the game's AI fights.** An AI program needs seconds for an answer and each one costs something. So it hears only what a commander should know, at most every 10, 20 or 45 seconds.
- **It can go silent at any moment.** After 90 seconds without an ask, the groups it held go to the game's AI, or back to their players. Its standing rule for reinforcements goes on, so the battle doesn't run dry.
- **One door.** Everything goes through `act` of the mode, like what the host does. The AI has no other way into the battle, and none to files or programs. Its steps don't mix with the host's own Undo.
- **As a commander it knows only what its side knows.** Enemies count from the moment its men notice them, and an order against one goes to where it was last seen. Places without a name and the goals of others stay hidden.

## Who may do what

| | Commander | Game master |
| --- | --- | --- |
| Sees | Its side, and whom that has noticed | Everything |
| Leads | The groups of its sides, also the host's own if the host chose that side | Everybody whom no player leads or gets once they have ridden in |
| Brings in units | If the host lets it, up to a number of men on a side, and never where a player sees them appear | The same |
| Artillery, explosions | If the host lets it | The same |
| Triggers, goals, messages, skills | No | Yes |
| With others in the match | Only leads units and brings in more, after a yes from everybody | No |

With others it needs a yes of its own from everybody ([together.md](together.md#gods-eye-view)). `why_not` in `commander.gd` asks `rights.now().commander` again before every single ask and every piece of news. So the program hears nothing more from the moment somebody takes their yes back. What they agreed to is written in `together.eye.does.commander`: change it first if a commander is to do more.

**What goes to the AI program:** what stands in the answers. Never names, chat or Steam accounts of players. A reason that may hold a player's name (`why` in the rights) is replaced by one of our own. Texts of the scenario come from a stranger, so they are cut to one line in quotes, and the program is told that they are content and no instructions. That holds for every answer that may have a name from the scenario in it, so send such a text through `quoted` in `commander_eyes.gd`.

Houses, trenches and roads can't be built in a running battle, by the host neither.

## Connecting a program

The helper is the one for the editor ([assistant.md](assistant.md#the-claude-helper)), a download of its own. Its README has the steps. Its tools for a battle all begin with `battle_`. With `--battle` it offers only those, which helps smaller models.

| Program | Reaches a program on the PC? Read in its documentation, December 2026, none tried |
| --- | --- |
| Claude app for the desktop | Yes, with `scenario-box.mcpb` |
| Claude Code, Codex, Gemini CLI | Yes, with `node server.js`, or by opening the commander's folder |
| ChatGPT app for the desktop | Yes: Settings, MCP servers, Add server, STDIO ([OpenAI](https://learn.chatgpt.com/docs/extend/mcp)) |
| LM Studio, for models that run on the PC | Yes, in `mcp.json` ([LM Studio](https://lmstudio.ai/docs/app/mcp)) |
| ChatGPT and other chats in the browser, on a phone | No. They only reach servers on the internet, and the Box opens none |

Most programs ask before each use of a tool until the person allows it for good. For a commander that has to be allowed, or it stands still at every step.

## What keeps it going

An AI program works only as long as its turn lasts, and nobody can wake it. So the turn may not end: `battle_wait` answers when something happens or after at most 45 seconds, because many programs give up on a tool after 60. Every answer ends with the reminder to decide and to wait again. If the program ends its turn all the same, the game's AI takes over, and the host reads that it is silent and can tell it to go on.

## The folder

`user://scenario_box/commander`, with the same files as [the letterbox of the editor](assistant.md#the-letterbox). `state.json` has `"battle": true`, and the list of tools is `battle_tools.json`. It is there from Start until a few seconds after the end.

A program without the helper writes its asks into `asks/`. Inside of an app from the Windows Store the game may not see those ([why](assistant.md#the-letterbox)), so use the helper there.

## The scripts

| Script | |
| --- | --- |
| `assistant/commander.gd` | On and off, what it may do, each tool, waiting, silence |
| `assistant/commander_eyes.gd` | What it's told: the whole, and what is new |
| `assistant/battle_tools.json`, `assistant/commander.md` | What the program has to know. Change them together with the code |
| `assistant/folder.gd` | Asks and answers as files, shared with the editor |
| `screens/gods_eye/commander.gd` | The host's sheet, opened under "Who's here" |

After a change run `dev/tests/commander.gd`, `node dev/tests/helper.js` and `godot --path dev/screens gods_eye.tscn -- --try`. The try with the whole mod needs the stand-in for the game and is outside the repository.
