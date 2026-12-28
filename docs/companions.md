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
- The Box doesn't carry messages of a companion between the computers yet. What the others have to see of your mod, your mod has to bring to them.
