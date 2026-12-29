# Mods that play along

A scenario is only data. If it needs something that the Box can't do, such as bags, a shop or enemies of its own kind, another mod can do that and play along. This page says how the two find each other, what the mod hears, and how its part gets into a save.

Tried outside the game only (December 2026).

## In the scenario

```json
"with_mods": { "my_mod": { "scene": "yard", "rubles": 5 } },
"saved_as": "notes"
```

- `with_mods` names the mods by the `id` in their `mod.json`, at most 8. Each gets what stands behind its id. The Box doesn't read that: it only refuses more than 64 KB, 5,000 values or 16 levels. Without one of these mods the scenario can't be started, and the Scenarios page says which is missing.
- `saved_as` says how a battle of this scenario is saved:

| | `"battle"` (without the line) | `"notes"` |
| --- | --- | --- |
| What is saved | Defilade saves the whole battle, and the story lies inside | The story, where each group was and with how many, who is dead, and what the mods hand over |
| Going on | Every man and every crater is where it was | The map is built anew, groups stand around the middle of where they were, orders are given once more |
| Lost | Nothing we know of | Ruins and craters, ammunition, wounds, each man's exact place. A mod can bring back what is its own |
| Good for | Most missions | Missions in which a mod keeps the important things itself, and long ones with many men, because it takes far less room |

Both show up in the same places, "Continue" on the scenario's page and "Your saves", and five of them fit for each scenario. What was changed in Gods Eye View can't be saved in notes, and the player is told.

## For mods

The two find each other by DefiladeSE's events, whichever is loaded first:

```gdscript
var box                          # the door, or null

func _mod_init(api):
	api.on("scenario_box_here", func(found): _join(found.box))
	var ask := {}
	api.emit("scenario_box_connect", ask)      # answered at once
	if ask.has("box"):
		_join(ask.box)

func _join(door):
	box = door
	var why: String = box.join("my_mod", self)
	if why != "":
		push_warning(why)

func _mod_unload():
	if box != null:
		box.leave("my_mod")
```

`ask.version` is the number of this interface, 1 for now. When the Box is reloaded, the door sends `closed`, and a new one comes with `scenario_box_here`.

Your object can have these functions. All of them may be missing.

| Function | When |
| --- | --- |
| `battle_ready(about) -> String` | Everybody stands, and the clock hasn't begun. Give `""`, or a sentence for the player why it can't begin: then nothing starts. It may wait (`await`) |
| `battle_step(time, passed)` | After each step of the story, in seconds of battle time. Not in a pause |
| `battle_ended(message)` | The story has ended, with `result` or `results` as in [messages.md](messages.md) |
| `battle_left()` | Once, on every way out: left, started again, another save loaded, a problem, the Box switched off. Put everything back here |
| `save() -> Dictionary` | What has to be in a save. It is also asked whenever the battle comes to a pause, so it has to be quick |

`about` has `data` (yours from the scenario), `saved`, `state`, `scenario`, `seat`, `seats`, `difficulty`, `clock`, `players` and `test` (a try from the editor).

The door has:

| Function | Gives |
| --- | --- |
| `men(group)` | The men and vehicles of a group that are still able, always in the same order |
| `number(man)` | A number that a man keeps in a save as `"battle"`, so you know who is who after loading. In `"notes"` everybody is new: go by the group and the order |
| `person(name)` | The man who is this person of the story, or null |
| `time()` | Battle time |
| `may_save()`, `save()` | Saves as if the player had pressed the button, for example at a campfire. The player sees how it went |

## Your part of a save

- Give plain data: texts, numbers, `true` and `false`, `null`, points and colours, lists and dictionaries of these. At most 1,000,000 letters as text, 200,000 values and 32 levels. An object, a function or `NAN` is refused, and so is `-INF`. Then nothing is saved, and the player reads whose part it was.
- Put a number of your own in it, such as `"version": 1`, and raise it when an older save can't go on with your newer mod. The Box keeps no version for you.
- On going on, `about.saved` is true and `about.state` has what you gave. **Don't trust it.** It comes from a file that may be old, damaged or somebody else's. Look through all of it before you change anything, and if something doesn't fit, give a sentence that says so. The player is then back at the menu, and the save stays.
- If the scenario itself was changed after the save, except for its words, it can't go on. The Box says so before you are asked.
- Save who somebody is by what the game keeps for good, never by a name on the screen.

## With others in a match

- In `"notes"` the host can save a match, and a lobby can go on from it ([together.md](together.md#saving-a-match-and-going-on-with-it)). `save` and `battle_ready` are only asked on the host's computer, because the story runs there.
- `about.seats` has the roles with a player now, the host's first. They may be others than when it was saved, more or fewer. So keep in your state what belongs to which role, and cope with a role that is new or has nobody.
- The story runs on the host's computer only. What the others have to see of your mod, your mod sends them.

### Talking

The host's part of your mod can talk with your part on each other computer. Guests talk with the host only, never with each other. Everybody needs your mod for that. Whoever joins without it is told so and plays on without what it adds.

Your object can have these functions, too:

| Function | When |
| --- | --- |
| `guest_ready(about) -> String` | On a guest's computer, in place of `battle_ready`: the map stands. Give `""`, or a sentence for the player why your mod isn't part of it. Then the match goes on without your mod there. It may wait (`await`). Without this function your mod isn't part of a guest's match |
| `joined(who, seat, name)` | Both sides have said yes, so you can talk with them. `who` is 0 for the host. For the host the guests have numbers from 1 on, `seat` is their role and `name` what the screen may show. A guest gets `seat` as `""` |
| `came(who, bytes)` | Something arrived |
| `gone(who)` | They are out of the match, their mod is off, or they have another role now. Whoever comes back is `joined` anew, with a new `who` |

On a guest's computer `battle_left` comes at the end as well, but never `battle_step`, `battle_ended` or `save`. `about` has `data`, `scenario`, `seat`, `seats`, `difficulty` and `players` there. `joined`, `came` and `gone` come between two pictures, never in the middle of `battle_step`, and also while the battle is paused.

And the door has:

| Function | Does |
| --- | --- |
| `send(id, who, bytes, sure = true) -> bool` | Sends a `PackedByteArray`. `sure`: it arrives, and in order. With `false` it may be lost, and nothing older ever comes after something newer: right for a picture that is sent again in a moment. `false` as the answer means that nothing was sent: nobody is there, or it is too much for now. Keep it and try again |
| `drop(id, who)` | Doesn't talk with them any more in this match, for example because they have another version of your mod. They stay in the battle |
| `players(id)` | Those you can talk with now: `[{"who", "seat", "name"}]` |
| `names()` | Every role that somebody has in this match, your own player's too, with the name for the screen: `{"medic": "Kim"}`. The same on every computer, and `{}` alone. Whoever leaves is gone from it, so ask again when you draw. Never save or send these names |
| `match_number(man) -> int` | The number that a man or vehicle has on every computer of this match, 0 without one. The host sends it, a guest looks it up. It isn't the number of `number(man)`, and it means nothing in a save |
| `by_match_number(n)` | The man or vehicle with that number, or null. On a guest's computer he can come a moment later than his number, so ask again |

`id` is your mod's. An older Box doesn't have these functions, so ask `box.has_method("send")` first. `men`, `person` and `time` are for the host only, because a guest has no story.

```gdscript
func joined(who, _seat, _name):
	box.send("my_mod", who, var_to_bytes({"version": 3}))

func came(who, bytes):
	var x = bytes_to_var(bytes)                 # never bytes_to_var_with_objects
	if not x is Dictionary or not x.get("version") is int:
		return
	if x.version != 3:
		box.drop("my_mod", who)
```

- **How much:** one message has at most 64 KB from the host and 8 KB from a guest. For each player there are 200 messages and 32 KB in a second for all mods together, and up to 1,000 messages and 256 KB at once after a quiet time. It goes over the same line as the match, so send as little as you can, and only what has changed.
- **32 KB is the most, not a promise.** The line doesn't grow with it: what your mod sends, the match itself may lack, and your messages don't make way for it. In a try with made-up lines, a mod that sent 26 KB a second to each friend cost a large battle (about 265 men) 8 to 11 of 100 of the match's own updates, so men move less smoothly there. In a small battle (about 100 men) nothing was noticed. That was one run outside the game, never over a real line. So stay far below it in large battles: send what is near a player often, what is far away seldom, and nothing new while something old still waits.
- **Once the way between windows and battle is switched on** (it isn't yet), everything of the Box and all mods shares 32 KB a second for each friend and 96 for all friends together, so 24 each with four. A mod that fills its door then leaves nothing for others, and may have to wait itself.
- **Don't trust it.** What comes in was made on somebody else's computer, which may run a changed mod. Look at the type, size and range of everything before you use it. Never let a guest decide what is true: they send what they would like to do, and the host looks whether they may.
- **Don't send what a player mustn't see.** Whatever reaches their computer can be read there.
- The game's own recording of a match also has what mods send. So send no names and nothing else that is private.
- The Box checks from whom something comes, how large it is and how much comes. It doesn't look inside.

## Between your window and the battle

**Not switched on yet.** This comes with the update after 0.1.0. Until then `has_way()` is false or missing. Tried outside the game only (December 2026).

A battle can run in the program with the window, in a second program on the same PC, or on a friend's PC. So that you needn't know which, split your mod in two halves:

- **The battle's half** decides: who has what, what it costs, who may do it. It is the object that got `battle_ready`.
- **The window's half** shows and asks. It draws only from boards and never changes anything itself, also at the host.

In one program both halves are the same object. In two, the window beside the battle hears `guest_ready` like a guest's, with `about.leader` as `true`, and the battle's half gets `about.window` as `false`: it has nothing to draw on.

### In a program of its own

So far only a player alone can have that. A match with a mod that plays along keeps its battle in the host's program. For two programs your mod needs both `can_be_apart()` and `"battle_process": "works"` in its `mod.json`. The second is DefiladeSE's, counts for ordinary skirmishes as well, and is a promise: try both ways first. Without either, everything stays in one program and works as before.

- **Your mod runs in both programs,** each with an object of its own that has joined. The two share nothing: what the battle's half knows, the window has to be told, by boards, news or `send`.
- `battle_ready`, `battle_step`, `battle_ended`, `save` and `asked` come only over there. `guest_ready` comes only in the window, once `battle_ready` over there has given `""`. After it `joined(0, ...)` comes, and `send` and `came` work as with a friend: the window is a guest, the battle is the host.
- In the window `men`, `person` and `number` give nothing, as at a friend's. Use `match_number` and `by_match_number`.
- `save()` and `travel()` belong to the battle's half and work there. What is taken along may have at most 262,144 letters.
- Such a battle is always saved in notes, whatever the scenario says: see "Saving".
- **`send` has ten times the room there:** 320 KB in a second instead of 32, because both programs are on the same PC. One message still has at most 64 KB from the battle and 8 KB from the window, and there are still 200 in a second. With a friend it stays at 32, so whoever fills this line there needs a smaller view for a match. Requests and boards have no more room than in a match.
- "Again" usually stays in the same second program. Your half over there hears `battle_left`, then `battle_ready`, as with one program, so put everything back there. What still waits in one of your functions (`await`) goes on in both halves after `battle_left`, in the middle of the next battle: count your battles, and stop if it is another one by then. An `answer` to a request of the battle before reaches nobody. Going on from a save starts a new one, and "again" does if it can't be done over there. The window's object stays each time and hears `battle_left`, then `guest_ready`.
- **The second program ends without a word** when the player leaves, so don't count on `battle_left` there. If it breaks down, the window's half hears `gone` and `battle_left`, and the player reads what happened.
- Write no settings and no progress of the player from over there, because the window's program has the same files open.

```gdscript
# The battle's half
func battle_ready(_about):
	box.put_board("my_mod", "bags", {"from": func(who): return {"mine": bags.get(who.seat, {})}})
	return ""

func asked(who, verb, with, _ticket):
	if verb != "sell":
		return {"ok": false, "code": "no", "why": "The shop doesn't know that."}
	if not may_sell(who.seat, with.get("thing")):       # look at everything first, then change all of it or nothing
		return {"ok": false, "code": "gone", "why": "You don't have that any more."}
	sell(who.seat, with.thing)
	return {"ok": true}

# The window's half
func show_bags():
	box.want("my_mod", "bags")

func board_changed(name, _keys):
	if name == "bags":
		draw_bags(box.board("my_mod", "bags").get("mine", {}))

func press_sell(thing):
	box.ask("my_mod", "sell", {"thing": thing}, func(said): if not said.ok: show_line(said.why))
```

The door has:

| Function | Where | Does |
| --- | --- | --- |
| `has_way() -> bool` | both | Whether any of this can be used in this battle |
| `ask(id, verb, with = {}, done)` | window | Asks the battle's half. `done(answer)` comes exactly once and never at once |
| `want(id, board, on = true)` | window | Keeps a board up to date here, or no longer |
| `board(id, board)` | window | What lies on it, as last heard. Only for reading |
| `put_board(id, board, about)` | battle | `about.from(who)` gives what this person sees, `{key: {field: value}}`. `about.may(who)`: whether they may see it at all. `about.every`: seconds between two looks, 0.25 without it |
| `look_soon(id, board)` | battle | Something on it has changed. Only what is different is sent |
| `tell_all(id, to, what, with = {})` | battle | News: something that happened once, for example a shot. `to` is a number from `who.who`, `{"seat": "medic"}`, `{"side": "blue"}`, or `"everyone"` |
| `answer(ticket, said)` | battle | For an `asked` that gave `null` |

And your object can have these functions:

| Function | Where | When |
| --- | --- | --- |
| `asked(who, verb, with, ticket)` | battle | A window asks. Give an answer, or `null` and use `answer` later. It may wait (`await`) |
| `board_changed(board, keys)` | window | A board you want has changed at these keys |
| `heard(what, with)` | window | News |
| `window_save() -> Dictionary` | window | What this window wants to have again after a save, such as which page was open. At most 48 KB. It has two seconds. Without it nothing is kept |
| `window_back(kept)` | window | That, after going on from the save. It goes by the role, and nobody gets somebody else's |
| `can_be_apart() -> bool` | both | Whether your mod is made for a battle in a program of its own. Without it the answer is no, and battles with your mod stay in one program. Everything works there, too |

Requests and boards may be used from `battle_ready` and `guest_ready` on. What is asked before the line stands waits for it.

- **`who`** is made by the Box and can be believed: `who`, `seat`, `side`, `name`, `leader` and `own` (the window beside the battle). Everything in `with` is a stranger's word. Look at the type, size and range of each value.
- **Answers** have `ok`. A no has a `code` for your program and a `why` for the player. The Box's own codes: `wrong`, `not_yours`, `gone`, `no`, `busy`, `no_door` (nobody answers this), `lost` (the line broke, look at your board whether it was done) and `over`.
- **Nothing is done twice,** also if the line breaks in the middle. So do everything of one request within `asked`, a trade between two people for example: both sides of it, or none.
- **Names** of requests, boards and news are of letters, digits and `_`, and together with the id of your mod at most 75 letters long.
- **Plain data only,** and numbers come back as decimals: `3` arrives as `3.0`.
- What somebody who comes later has to know belongs on a board, never in news.
- `send` and `came` stay as they are, for whatever you want to pack yourself, such as places of many people twenty times a second.

## From one map to the next

**Comes with the same update.** Tried outside the game only (December 2026).

`box.travel(id, scenario, carry) -> String` ends the battle and begins another scenario of the same pack, without a closing screen. `""` means that it is on its way, anything else says why not. Only the battle's half can do that.

```gdscript
var why: String = box.travel("my_mod", "map_2", {"version": 1, "maps": kept_maps, "bags": bags})
```

- Over there your `battle_ready` finds `carry` in `about.carried`. It is `{}` if the battle began in any other way, also for every other mod that plays along. It may be as large as your part of a save, and the same kinds of data.
- **What a map remembers is yours.** Put what the old map was like into `carry` next to what all the other maps were like, and hand all of it on each time. The Box keeps nothing of a map that was left.
- The battle goes on for a moment, two seconds at most, until every window has handed over its part (`window_save`). Then `battle_left` comes as always.
- With others in a match, everybody comes back to the lobby for a moment and keeps their role if the new scenario has it, too. The next battle begins by itself as soon as all are there, after a minute without those who aren't. They can come in later. The host can choose something else meanwhile.
- `"again"` in the new battle begins with the same `carry`, and a save has it, too.
- **Nothing is saved by itself on the way.** Call `save()` first if a crash between two maps would lose too much. `travel` waits for a save that is under way.
- It isn't there in a try from the editor.
