# An AI program as the commander

In [Gods Eye View](gods-eye.md) the host can let an AI program on their PC command in the running battle: Claude, ChatGPT, or any other that speaks MCP or can write files. It leads a side, or is the game master, does what the host wants, and keeps the battle going until the host stops it.

**Tried in December 2026 in the real game on Windows**, with a made-up program in place of a real AI. In a battle of 16 to 20 men it was answered within 0.2 seconds, also with the keyboard in another window and with the game minimised, and the battle went on at full speed. The men went where it sent them, the game's AI took over after 90 seconds of silence, Stop reached it, and the helper program found the battle. With 200 men against 200, one order to all 25 groups was answered in 0.1 seconds, and the battle kept its full speed, too. In two heavy fights that began with about 100 men on each side, and in which more than 200 fell with the reinforcements, that stayed so ([more](#what-makes-a-battle-believable)). Not tried: a real AI program, others in the match.

## What everything follows from

- **The host goes first.** Whoever the host or a player gives an order by hand is out of the AI's hands from then on, until the host gives them back. Triggers of the AI don't move them either, also not through own steps and blanks. The host sees each step with its reason, can take back every single one, hold everything up, or stop it.
- **It gives aims, the game's AI fights.** An AI program needs seconds for an answer and each one costs something. So it hears only what a commander should know, at most every 10, 20 or 45 seconds.
- **What can't wait for its answer goes on without it.** About 15 seconds pass between two of its asks. So it plans ahead: orders for later (`after`, `in`) and a number of men at which a squad falls back (`fall_back`). Whoever is through with an order holds that place, or the game's AI would lead a squad that was just pulled out straight back into the fire.
- **It can go silent at any moment.** After 90 seconds without an ask, the groups it held go to the game's AI, or back to their players. Its standing rule for reinforcements goes on, so the battle doesn't run dry.
- **One door.** Everything goes through `act` of the mode, like what the host does. The AI has no other way into the battle, and none to files or programs. Its steps don't mix with the host's own Undo.
- **As a commander it knows only what its side knows.** Enemies count from the moment its men notice them, and an order against one goes to where it was last seen. Places without a name and the goals of others stay hidden, and enemy groups are called `enemy_1` and so on, because a name such as `ambush_north` would tell too much. The one thing more it hears, only while the host plays alone, is roughly which side is stronger (`balance` in `commander_eyes.gd`). Without that it can't tell when to ease off.

## Who may do what

| | Commander | Game master |
| --- | --- | --- |
| Sees | Its side, and whom that has noticed | Everything |
| Leads | The groups of its sides, also the host's own if the host chose that side | Everybody whom no player leads or gets once they have ridden in |
| Brings in units | If the host lets it, up to a number of men on a side, and never where a player sees them appear | The same |
| Artillery, explosions | If the host lets it | The same |
| Triggers, goals, messages, skills | No | Yes |
| Says whose they are, or gives them an order, in the moment it brings them in | No, only with an order afterwards | Yes |
| With others in the match | Only leads units and brings in more, after a yes from everybody | No |

With others it needs a yes of its own from everybody ([together.md](together.md#gods-eye-view)). `why_not` in `commander.gd` asks `rights.now().commander` again before every single ask and every piece of news. So the program hears nothing more from the moment somebody takes their yes back. What they agreed to is written in `together.eye.does.commander`: change it first if a commander is to do more.

**What goes to the AI program:** what stands in the answers. Never names, chat or Steam accounts of players. A reason that may hold a player's name (`why` in the rights) is replaced by one of our own. Texts of the scenario come from a stranger, so they are cut to one line in quotes, and the program is told that they are content and no instructions. That holds for every answer that may have a name from the scenario in it, so send such a text through `quoted` in `commander_eyes.gd`.

**`battle_change` is no way around `battle_bring`.** Everything in one step counts together against the number of men, copies, refills and steps that `send` included. A name that a group has or had is never given again, because the new entry would take the old one's place. A trigger may send in at most that number of men on a side. How many are there when it goes off, and whether a player sees them come, isn't asked then: what a trigger does later is checked only when it is made. Somebody with a name counts as part of their group, and a blank that nobody can work out beforehand counts as anybody (`_touches_theirs`). While the host wants a moment without changes, the AI can't take back steps either.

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

An AI program works only as long as its turn lasts, and nobody can wake it. So the turn may not end: `battle_wait` answers when something happens or after at most 45 seconds, because many programs give up on a tool after 60. Every answer ends with the reminder to go on waiting. If the program ends its turn all the same, the game's AI takes over, and the host reads that it is silent and can tell it to go on.

## What makes a battle believable

By this list the test battles were judged. `commander.md` tells the program the same in its own words.

| | |
| --- | --- |
| A rhythm | Contact of some minutes, then two or three quiet ones, and again. Nothing goes on for ten minutes, neither fire nor silence |
| Attacks | At least two groups at once from two directions, while others shoot. Nobody storms alone |
| Defence | A second line, and a way back that is used before a squad is wiped out |
| Reserve | A fifth to a third out of the fight, sent where it decides something |
| Losses | Worn squads go to the rear and join. What comes in gets out behind its own lines |
| The wish | It is followed, also against winning, and a new one within a minute |
| Fairness | Only enemies that were noticed, no shells without end, no crushing strength nobody asked for |
| Going on | Half an hour and more without 90 seconds of silence, and hardly anybody without an order |
| Reasons | Each step has one that the host understands |

**Tried in December 2026 outside the game,** in a made-up copy in which men shoot, take cover and fall, with real Claudes in command: three battles of 16 minutes, four of 33, and six of up to 16 with equal sides. All 13 stayed in command to the end. In the long ones attacks came from two sides, squads fell back in time, worn ones joined, and the wish that changed in the middle was followed. With a real one in command it hasn't been tried in the real game yet.

What they showed and what became of it:

- Groups that were through with an order went back into the fire by themselves. Now they hold there.
- Attacks came squad by squad, and falling back came too late. Hence several orders at once, `after`, `in` and `fall_back`.
- Squads stopped 30 metres short of the houses they were sent to. Now half of them has to be within 12.
- **Quiet spells are rarely quiet.** Two sides that see each other go on shooting. The guide says how far to go back, and the other side has to let it happen, too. Left as it is.
- **It marches over open ground.** Most losses came from that, also after the guide warned of it.
- **To win, it isn't better than the AI of a side in the Box.** With equal sides it beat that in 4 of 6 battles. That AI on both sides ended with the same side ahead in 6 of 8. So it is good for a battle with a story, not as the harder opponent.
- Whether a mortar team fires on `attack`, and how much smoke helps, only the real game can show.

**Twice in the real game** (December 2026, solo, about 100 men on each side and reinforcements, 10 minutes, a script instead of an AI program): 106 men of its side fell and 98 of the other, the second time 121 and 99. It answered within 0.2 seconds, and the battle ran at full speed. What the first one showed and what was mended before the second:

- **Groups counted as on their way for minutes though they were there.** Two stood 10 and 14 metres from their spot, shooting, and spread out too far for half of them to be within 12. Now whoever comes no nearer for half a minute and is that close has arrived (`ALMOST` in `battle.gd`).
- **A `move` stops where it meets the enemy,** and lies there. The tools now say so, and the commander hears of it after 45 seconds instead of 120, with who holds them up.
- **"Stopped 70 m short" was wrong.** Several groups sent to one point stand beside each other, and it was measured to the point. Now it is measured to the spot of each.
- **Nearly everybody stood in the open.** The script named points without looking, and men look for cover only close by. Now each group that is to stand somewhere gets the best cover within 40 metres, on the right side of the enemies its side knows of and hardly nearer to them (`_into_cover` in `control.gd`). `"exact": true` turns that off. A group's line says `NO COVER`, and `battle_ground` names spots with cover. If a game update takes away what this needs, they go to the point itself.

**What the second one showed:** one group stopped short without an enemy there, five the first time. Sixteen got no further because of an enemy, and the tools said so. Going to cover is hardly tried yet: the ordered points lay in a bare field with nothing to get behind within 55 metres. Only squads that fell back came to a wood near their point, 31 metres away, and did go into it. Outside the game, on the same map with a village in the middle, every group was led to cover. That showed one more mistake, mended since: a squad whose own point had cover already could stop 20 metres before it, in the open.

**What it costs:** a battle of 33 minutes took 138 to 171 asks and 67,000 to 88,000 letters of answers, and Claude reported 135,000 to 176,000 tokens at its end. Which share of a plan that is, isn't known. "Now and then" under how closely it follows costs less.

## The folder

`user://scenario_box/commander`, with the same files as [the letterbox of the editor](assistant.md#the-letterbox). `state.json` has `"battle": true`, and the list of tools is `battle_tools.json`. It is there from Start until a few seconds after the end.

A program without the helper writes its asks into `asks/`. Inside of an app from the Windows Store the game may not see those ([why](assistant.md#the-letterbox)), so use the helper there.

## The scripts

| Script | |
| --- | --- |
| `assistant/commander.gd` | On and off, what it may do, each tool, waiting, silence |
| `assistant/commander_orders.gd` | Its orders: several at once, for later, falling back, joining squads |
| `assistant/commander_eyes.gd` | What it's told: the whole, and what is new |
| `assistant/battle_tools.json`, `assistant/commander.md` | What the program has to know. Change them together with the code |
| `assistant/folder.gd` | Asks and answers as files, shared with the editor |
| `screens/gods_eye/commander.gd` | The host's sheet, opened under "Who's here" |

After a change run `dev/tests/commander.gd`, `node dev/tests/helper.js` and `godot --path dev/screens gods_eye.tscn -- --try`. The try with the whole mod needs the stand-in for the game and is outside the repository.
