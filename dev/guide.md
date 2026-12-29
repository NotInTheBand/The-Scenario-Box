<!-- This is what scenario_box/assistant-guide.md is made from, by dev/assistant_guide.py. Change it here.
What stands between "with: x" and "/with" is only in the guide once the word x is built, and "without: x" the other way round. -->
# Write a scenario for The Scenario Box: guide for AI assistants

You are an AI assistant, and somebody wants a scenario or a campaign for the game Defilade. You write text files, a checker finds mistakes, and a dry run plays the story without the game.

**If the mission is open in the editor and you have the tools `look`, `change` and `try`,** use them instead of files and commands. They know the map, so what is said here about not seeing it doesn't hold then.

**The state of things:** the format isn't final before the first release. A mission that passes every check still has to be tried in the game, because you can't judge a fight. Tell your person.

- [What a scenario is](#what-a-scenario-is)
- [How to work](#how-to-work)
- [A whole mission to copy](#a-whole-mission-to-copy)
- [The files](#the-files)
- [Events: when and do](#events-when-and-do)
- [Events as a script](#events-as-a-script)
- [Recipes](#recipes)
- [Goals and endings](#goals-and-endings)
- [People and talks](#people-and-talks)
- [Groups, orders and who leads them](#groups-orders-and-who-leads-them)
<!-- with: notices -->
- [Who notices what, and what they do then](#who-notices-what-and-what-they-do-then)
<!-- /with -->
- [Places and the map](#places-and-the-map)
- [Dry runs](#dry-runs)
- [Chapters, own steps, briefings and campaigns](#chapters-own-steps-briefings-and-campaigns)
- [Every entry a file may have](#every-entry-a-file-may-have)
- [What makes a good mission](#what-makes-a-good-mission)
- [Mistakes that are easy to make](#mistakes-that-are-easy-to-make)
- [Before you hand it over](#before-you-hand-it-over)
- [Every word you may use](#every-word-you-may-use)

## What a scenario is

A battle with a story: who stands where, what happens when, who says what, and how it can end. It is **data, never code**. Events can be written [as a script](#events-as-a-script), but that is only another way of writing the same data, and nothing of it runs. If a wish can't be said with [the words at the end](#every-word-you-may-use), say so and offer the nearest thing that can. Never invent a word. Weather, light and how far somebody sees can't change during a battle.

The soldiers think for themselves, and no battle goes the same way twice. So let events react to what happened, not to an exact second.

## How to work

1. **Ask your person** what they have in mind, if they haven't said it: attack, defence, ambush, rescue, something else? How long? Serious or light? On which map? Suggest something.
2. **Write the story in five to eight lines** before any file: the start, what goes wrong, the choice if there is one, the endings. Show it to your person.
3. **Write the mission** from the example below.
4. **Run the checker** and mend what it finds:

   ```
   godot --headless --no-header --script scenario_box/box.gd -- check <pack folder>
   ```
5. **Write [dry runs](#dry-runs)** and run them. The checker in step 4 only looks for mistakes in the files in `dry/`; this command plays them:

   ```
   godot --headless --no-header --script scenario_box/box.gd -- dry <pack folder> [name]
   ```
   `box.gd -- through <pack folder> [scenario]` plays each scenario by itself, the straight way from goal to goal, and names what never ran. If it gets stuck there, a player might, too.
6. **Read the story aloud** as the dry run lists it. Does it still make sense if a fight took much longer, or a speaker is dead?
7. **Hand it over** with [the list of what only a person can check](#before-you-hand-it-over).

**To rename something** in a scenario and its dry runs: `box.gd -- rename <pack folder> <scenario> groups.guards sentries`. It doesn't rename what stands in `pack.json`.

`godot` is the free Godot program, version 4.7 or newer; the game isn't needed. Run it in the folder that holds both `scenario_box` and your pack, usually the game's `mods` folder. Add `--json` for an answer that programs can read. The exit code is 0 when all is fine, 1 when there are mistakes, 2 when it couldn't start. With a name, the dry run tells the whole story line by line.

If you can't run commands, say so. Go through [the list of mistakes](#mistakes-that-are-easy-to-make) by hand and ask your person to run the checker.

## A whole mission to copy

Put these files in a folder named `the_well`. It is small, but has everything a mission needs.

<!-- example -->
`mod.json`

```json
{
  "id": "the_well",
  "name": "The Well",
  "version": "1.0.0",
  "author": "Your name",
  "description": "A short mission for The Scenario Box.",
  "depends": ["scenario_box"]
}
```

`pack.json`

```json
{
  "format": 1,
  "needs_box": "0.1",
  "languages": ["en"],
  "campaigns": [],
  "scenarios": ["the_well"],
  "people": {
    "imre": { "name": "Sgt. Imre", "side": "west", "soldier": true, "if_dead": "base" },
    "base": { "name": "Base", "side": "west" }
  }
}
```

`scenarios/the_well.json`

```json
{
  "format": 1,
  "version": "1.0",
  "title": "@well.title",
  "about": "@well.about",
  "minutes": 6,
  "map": { "code": "NOT-CHOSEN-YET" },
  "sides": { "west": { "led_by": "players" }, "east": { "led_by": "story" } },
  "seats": { "leader": { "side": "west", "name": "@seat.leader" } },
  "places": {
    "start": { "at": [-200, 0], "radius": 30 },
    "well": { "at": [0, 0], "radius": 40 },
    "ridge": { "at": [250, 60], "radius": 30 }
  },
  "groups": {
    "squad": { "side": "west", "units": ["rifles", "mg"], "at": "start", "people": ["imre"], "seat": "leader" },
    "guards": { "side": "east", "units": ["rifles:5"], "at": "well", "order": { "do": "hold", "place": "well" } },
    "riders": {
      "side": "east",
      "units": ["apc", "rifles:6"],
      "at": "ridge",
      "waits": true,
      "order": { "do": "attack", "place": "well" }
    }
  },
  "goals": {
    "take_well": { "do": "take", "place": "well", "text": "@goal.take" },
    "beat_riders": { "do": "destroy", "group": "riders", "waits": true, "text": "@goal.riders" }
  },
  "talks": {
    "opening": {
      "kind": "story",
      "lines": [{ "who": "base", "say": "@opening.1", "by": "radio" }, { "who": "imre", "say": "@opening.2", "by": "radio" }]
    },
    "riders_seen": { "kind": "battle", "lines": [{ "who": "imre", "say": "@riders.1", "by": "shout" }] }
  },
  "events": {
    "opening": {
      "when": { "after": "0:03" },
      "do": [{ "card": "@well.title", "sub": "@well.time" }, { "talk": "opening" }]
    },
    "surprise": {
      "when": { "done": "take_well" },
      "do": [{ "start": "beat_riders" }, { "wait": "0:15" }, { "send": "riders" }, { "talk": "riders_seen" }]
    },
    "too_late": {
      "when": { "after": "12:00" },
      "do": [{ "end": "lost", "why": "@end.late" }]
    }
  }
}
```

`text/en.json`

```json
{
  "well.title": "The Well",
  "well.about": "The only water for a day's walk, and somebody else is sitting on it.",
  "well.time": "11:30, no shade anywhere",
  "seat.leader": "Squad leader",
  "goal.take": "Take the well",
  "goal.riders": "Beat back the attack",
  "opening.1": "Five men at the well, Sergeant. They look bored.",
  "opening.2": "Then let's give them something to do.",
  "riders.1": "Engines on the ridge! They weren't alone!",
  "end.late": "The water was gone before the well was yours."
}
```

`dry/it_works.json`

```json
{
  "scenario": "the_well",
  "seed": 1,
  "minutes": 15,
  "travel": "0:30",
  "then": [
    { "at": "2:00", "kill": "guards" },
    { "at": "2:10", "put": "squad", "place": "well" },
    { "at": "4:00", "kill": "riders" }
  ],
  "expect": { "ending": "won", "ran": ["surprise"], "never": ["too_late"] }
}
```
<!-- /example -->

It ends by its goals: `won` when both are done, `lost` when time runs out or nobody of the squad is left. `minutes` in the scenario is how long you think it takes. `minutes` in a dry run is when the dry run gives up.

## The files

```
the_well/
  mod.json               makes it a mod that needs The Scenario Box
  pack.json              people, and the lists of campaigns and scenarios
  scenarios/<name>.json  one mission each
  campaigns/<name>.json  only for a campaign
  text/<language>.json   every word a player reads
  media/                 sounds (.ogg, .mp3, .wav, .qoa) and pictures (.png), if there are any
  dry/<name>.json        dry runs, only for you
```

- The folder's name and `id` in `mod.json` are the same.
- Only `.json`, `.ogg`, `.mp3`, `.wav`, `.qoa` and `.png`. A `.txt` or `.md` may lie in the folder and is never read. A pack with any other kind of file isn't played.
- **Names** are small letters, digits and `_`, and begin with a letter. A group, a list, a side, a seat and a person can't share one: the commander is `riker`, his men are `riker_guards`.
- **Texts** are written `"@well.title"` and looked up in `text/en.json`. Put every word there, so that the mission can be translated: `translate <pack folder> <language>` (like `check`) makes `text/<language>.json` with empty texts to fill in, and `languages` in `pack.json` then names both, yours first.
- **Times** are minutes and seconds in quotes: `"2:30"`, `"0:05"`. Never a bare number.
- JSON has no comments. Any entry may have a `"note"` for yourself. Other people who get the scenario can read it.

## Events: when and do

An event waits until its condition **becomes** true. Then it runs its steps in order, once.

```json
"counterattack": {
  "when": { "all": [{ "done": "take_well" }, { "not": { "gone": "squad" } }] },
  "do": [{ "talk": "riders_seen" }, { "wait": "0:20" }, { "send": "riders" }]
}
```

- `all`, `any` and `not` can be put inside each other.
- **A talk, a wait and `wait_until` hold up the next step.** So people finish speaking before the attack begins. With `"meanwhile": true` on a step, the next one starts at once.
- **Two different waits.** `"stays_true": "0:30"` beside `when`: the condition must hold that long without a break. The step `wait`: it has happened, now give it a moment.
<!-- without: if -->
- **There is no "if" in a list of steps.** Where the story splits, write one event for each way.
<!-- /without -->
- **`send` waits** until the group is on the field and has its first order. So an order right after `send` replaces that first order. An order for a group that isn't on the field does nothing.
- **The last goal ends the mission.** Enemies sent by `{ "done": "…" }` of the last goal that counts come too late. Give the mission another goal with `"after"`, such as holding the place they want back.
- **`put` sets a group down somewhere at once,** where the player isn't looking: behind a `card`, or far away. `resume` gives it its order back. A group that isn't on the field yet needs `send` with `at`.
- **`lay_mines` lays them at once, and nobody walks there.** For men who lay them: an `order` to `move` with `and_wait`, a `wait`, then `lay_mines`.
- **An event can repeat:** `"repeat": { "most": 3, "rest": "1:30" }` beside `when`. `rest` is needed, `most` isn't. It runs again when the rest is over **and its last steps are through,** so give every `wait_until` in it a `give_up`.
- **When two events become true in the same moment,** either may run first, up to a quarter of a second before the other. Give the later one a `stays_true`.
- **Somebody who comes later is looked for from the start.** Say that they come and when, with a line or a `countdown` on the screen, and let their goal wait (`"waits": true`) until they are in sight.
- **Several events may run at the same time.** They don't know of each other. To make one wait for another, use `{ "after": "0:30", "since": "surprise" }`, a goal, or a switch in `values`.
- **Nothing is true of a group that hasn't been sent yet:** not `gone`, not `half`.
- **`half`, and `men` with `at_most`, are true when nobody is left, too.** For a radio call to those who are left, ask for both: `{ "all": [{ "men": "squad", "at_most": 8 }, { "alive": "squad" }] }`. For a part of its size, whatever that is, see `men_at_start` under [Sums](#sums).

Switches and numbers for what the mission has to remember:

```json
"values": {
  "alarm": { "type": "switch", "start": false },
  "waves": { "type": "number", "start": 0, "least": 0, "most": 5 }
}
```

Set them with `{ "set": "alarm", "to": true }` and `{ "add": "waves", "by": 1 }`, read them with `{ "value": "alarm" }` and `{ "value": "waves", "at_least": 2 }`.

<!-- with: if -->
### Choosing, repeating and counting

```json
{ "if": { "alive": "guards" }, "then": [{ "order": "guards", "do": "hold", "place": "mill" }], "else": [{ "set": "alarm", "to": true }] },
{ "repeat": [{ "fire": "mill" }, { "wait": "=30 + 10 * round" }], "times": 3, "as": "round" },
{ "each": ["guards", "reserve"], "as": "g", "do": [{ "order": "$g", "do": "withdraw", "place": "ridge" }] },
{ "let": "left", "to": "=men(\"guards\") + men(\"reserve\")" },
{ "if": { "is": "=left < 10" }, "then": [{ "return": true }] }
```

- `if` asks once. To wait, use `wait_until` or a second event, which is nearly always better than a `while`.
- What `as` and `let` name is `$round` by itself and `round` in a sum. It is known in the steps after it in the same list, and in the lists inside. It can't be changed, and no other event sees it. For that, use `values`.
- A sum is a text that begins with `=`. A number by itself is neither true nor false: write `waves > 0`.

<!-- /with -->
## Events as a script

The same events can be written in a small part of Lua's way of writing. It never runs: the Box reads it once and makes the entries of the file from it.

```lua
event("counterattack", {
  when = done("take_well") and not gone("squad"),
  stays_true = 5,
  run = function(e)
    talk("riders_seen")
    wait(20)
    send("riders")
    order("riders", "attack", "well", { and_wait = true })
  end,
})
```

- **In brackets:** first the thing itself, then what the word needs, then the first of what can be left out. All else with its name in a last `{ }`. The list at the end shows each word like this.
- **Names of groups, places and people stand in quotes.** Values, blanks and results stand without.
- **Times are seconds:** `wait(20)`.
- **`when = dead("imre")` isn't worked out while reading.** It is what the event waits for. Everything that happens stands inside of `run`.
- **`e.who`** is the group that set the event off, `$it` in the file.
- **Values:** `waves = number(0, { least = 0, most = 5 })` or `alarm = false` outside of events makes one. Inside, `waves = waves + 1` changes it, and `alarm` or `waves >= 2` asks for it.
- **Own steps** are functions: `function fall_back(who, to) ... end`, with a line `---@param who group` above for each blank, and `---@name ...` and `---@folder ...` if it has them.
- **Lua keeps some words for itself,** so these are spelled differently: `end` is `end_battle`, the step `event` is `switch_event`, the field `for` is `seconds`, `do` is `action`, and the `repeat` beside `when` is `again`.
- **Nothing else of Lua is there:** no `..` to put texts together, no tables that change, no `require`, no `repeat ... until`, no functions inside of steps. **Names are never put together from pieces,** because the checker has to know each one.

**In the open editor,** `put` takes the script as `"script"`, and `read` with `"script": true` shows any trigger as one. It is easier for many steps, or when your person reads along; `put` and `set` with entries for a small change.

To get the entries for the file, save the script as a text file outside of the pack:

```
godot --headless --no-header --script scenario_box/box.gd -- read <pack folder> <scenario> <text file> --json
```

It says what is wrong, line by line, or gives the `events`, `own_steps` and `values` to put into the scenario. `script` in place of `read`, without a text file, shows what is there as a script.

## Recipes

For things that people often want. Use your own names.

<!-- recipes -->

## Goals and endings

A goal is what the player sees in the list. It opens at the start, after another goal (`"after": "take_well"`), or, with `"waits": true`, when an event starts it. `"optional": true` makes it a bonus. `"once_open": true` on one that waits: it counts only if it was opened, such as by an answer, and keeps the mission going then. A `story` goal is decided only by your steps `finish` and `fail`. Give it a `place` if it has to be done somewhere: the player then sees its sign there. With `"unless_failed": true` it is done at the end by itself if no `fail` came: "Stay unseen", "Lose no truck". Those two work on every goal, but `start` it first, or the player is told about a goal they never saw. When a choice makes a goal pointless, `drop` it, so that it doesn't end with a red cross.

**`reach` without a `group` counts anyone on the players' side**, also people who are already there. In a rescue, name the group that has to come.

There are two ways to end. Choose one:

| `ends_by` | Ends when | Good for |
| --- | --- | --- |
| `"goals"`, also when you leave it out | All goals that aren't optional are done: `won`. One of them failed: `lost`. An `end` step ends it earlier | Simple missions |
| `"events"` | Only an `end` step ends it | Several endings, a last talk before the end |

A mission is also `lost` when the player has nobody left to lead and nobody is still to come. That takes 10 seconds, and up to a minute more for steps under way and talks. Groups that the story or the AI leads don't count, **unless an event that hasn't run yet could still hand them to the player.** An event that waits for something that can't happen any more doesn't count; one that only waits for time does. To end sooner, or with words of your own, write an event for it, such as `{ "all": [{ "gone": "squad" }, { "gone": "carrier" }] }`, and end it there. If the trucks may drive home alone, turn the rule off with `"wiped_out": "goes_on"`.

Endings of your own:

```json
"endings": { "at_a_price": { "result": "won", "title": "@end.price.title", "text": "@end.price" } }
```

`result` is `won` or `lost`; there is nothing in between, so let the text say how bitter it was. One ending has one text: for another text, declare another ending.

Then `{ "end": "at_a_price" }`. For `won` and `lost`, say why: `{ "end": "lost", "why": "@end.farm_lost" }`.

## People and talks

People are in `pack.json`. Set `"soldier": true` for someone who is on the field, and put them into a group with `"people": ["imre"]`. **Anyone on the field can die**, so say in `if_dead` who takes over their lines: another person, `"nobody"` (the line is left out) or `"protected"` (they can't die; use it rarely). A soldier's `name` has only letters, digits, spaces, dots, hyphens and apostrophes.
<!-- with: skill -->

**A named commander** is a person like any other, with more said about them:

```json
"riker": { "name": "Cdr. Riker", "side": "east", "soldier": true, "skill": "veteran", "temper": "steady", "leader": true, "protected": "no", "sign": "when_noticed", "if_dead": "voss" }
```

<!-- fields: people -->

For the player to go for him, let somebody say where he is, or mark the place. `"protected": "full"` until the last act keeps him for the finale; the step `protect` changes it.
<!-- /with -->
<!-- with: posts -->

**A post** says who takes over a command. While nobody holds it, the groups under it can stop, so that killing the commander is worth it:

```json
"posts": { "east_command": { "side": "east", "held_by": ["riker", "voss"], "takes": "0:20", "leads": ["guards"], "while_vacant": "hold" } }
```

<!-- fields: posts -->
<!-- /with -->

**The other person says the very same words.** "I told her you'd come" turns into nonsense when she is the one who says it. In lines of someone who can die, avoid "I" with a story behind it, and in all lines be careful with names of people who may be dead by then.

A named person is one of the men in their group's units, the first name the first man. A group needs at least as many men as it has names.
<!-- with: unit_types -->

**To choose what someone carries, or to make them tougher,** give them a `class`: a [unit type of your own](#your-own-unit-types), or a word from the list of units. Then they are one man more than the group's `units`, the first man of that type. So they can stand among their guards and still be tougher:

```json
"unit_types": { "commander": { "from": "rifles", "name": "@unit.commander", "men": ["marksman"], "skill": "veteran", "health": 150 } },
"people": { "riker": { "name": "Cdr. Riker", "side": "east", "soldier": true, "class": "commander" } }
```

A `class` can't be a vehicle, and its first man can't be a `sniper`, `mortar` or `missile`, because those come in pairs. A group of one man, `"units": ["commander:1"]`, is only for somebody who stands alone.
<!-- /with -->

A talk is a list of lines. `by` is `radio`, `near`, `shout` or `thought`. Its `kind` decides what happens when there is much going on:

| `kind` | Use it for |
| --- | --- |
| `story` | What the player has to hear. It waits its turn and is never dropped |
| `battle` | Warnings. Dropped if they would come 10 seconds late |
| `chatter` | Colour. Only when nobody else speaks |

A choice comes after the lines of a talk:

```json
"then_ask": {
  "text": "@choice.ask",
  "within": "0:30",
  "asked": "west",
  "choices": [
    { "say": "@choice.wait", "set": { "waiting": true } },
    { "say": "@choice.go", "set": { "leaving": true }, "otherwise": true }
  ]
}
```

Two to four answers. Exactly one has `otherwise`: it counts when nobody answers. **Give each answer its own switch** and write one event for each.

## Groups, orders and who leads them

A group is one or more units that you name and order together. Every group has one leader at a time:

| `owner` | Meaning |
| --- | --- |
| `player` | The player of its `seat`. The default for a group with a seat |
| `story` | Does what your orders say, and defends itself |
| `ai` | The game's AI leads it towards the `place` you name |
| `frozen` | Stands in the open, notices nobody and doesn't shoot back. With `"prisoner": true` hands up, nobody shoots |

- **One seat may have several groups.** A group with a seat may start with another owner and come to the player later: `"seat": "leader", "owner": "story"`, then `{ "owner": "stranded", "to": "player" }`, as in a rescue.
- **`"players": true`:** all players of the side can order the group, whoever leads it. The first takes it over. `false`: nobody. Step `may_lead` changes it. `"colours": "by_side"`: such units look like their own.
- **An ambush of `frozen` men hides nobody.** They are shot from afar, and `notices` never comes true for them. Lay it with `"owner": "story"` and the order `{ "do": "hold", "place": "wood", "quiet": true }`, in a place with leafy trees, firs, walls or a trench: each man gets a hide of his own there, and a bare winter tree is none. Hand it over when `enters` says that the enemy is close, or when `shot_at` says that it was found.
- **Whoever only drives past is gone in seconds.** Let the column stop with `stop` and go on with `resume`.
- **A `truck` is armed:** the gun on its roof shoots at whoever it sees. A `frozen` one doesn't.
- **Reinforcements** have `"waits": true`, and an event sends them. Place them out of sight, 250 metres away.
- **Ask about a whole side** with its name instead of a group: `{ "men": "east", "at_most": 10 }`, or the goal `{ "do": "destroy", "group": "east", "count": true }`. It counts those who have come so far.
- **Endless waves, a countdown on the screen, a button to call for something:** see [the recipes](#recipes) of that name. `pick` and `pick_place` make each battle different.
- **More players, more enemies:** ask with `players("west")` before you send something, and with `played` whether somebody has a role.
- **Hand an attack over to the AI** when it has reached the fight: `{ "owner": "riders", "to": "ai", "place": "well" }`. It decides by itself how to fight. It goes for enemies it knows of first, and for the `place` only once there are none, so don't make an event wait for the AI to arrive while enemies are about. Keep `story` for marches, convoys and scenes.
- **After an order they stay where they are** and defend themselves. So `move` needs no `hold` behind it, and `hold` walks to the place as well, however far it is.
- **To stop somebody on the way,** order `stop`, and `resume` when they may go on. They then take up the order from before, along a path from where they are. `arrived` is about the last order, so a `hold` on the way would count as an arrival. `stop` doesn't. See the recipe "Stop under fire".
- **Riding:** `"rides": "carrier"` puts a group into the vehicle group `carrier` at the start. Order the vehicles to move, later order the men to `unload`.
  Nothing tells you whether a group is aboard. Ask where it is. A player gets their men into vehicles with the game's own controls.
- **Vehicles have crews,** and the crew counts as men. A group with nothing but vehicles is counted in vehicles, for `gone`, `half`, `share` and `kill`. In a mixed group, men and crews are counted. So keep vehicles in a group of their own, and ask with `vehicles`: `{ "vehicles": "trucks", "at_least": 3 }`. When a whole side is asked for, as in `enters`, crews count as men.
- **A named driver isn't at the wheel.** Someone with a `class` stands beside the truck, so it isn't lost with them. If the real driver is shot, the truck stops, and a rifleman close by may take over.
- **Several groups under one name:** `"lists": { "trucks": ["truck_1", "truck_2"] }`. Where the lists of words say "or list", its name can stand like that of a group: `{ "vehicles": "trucks", "at_least": 2 }`, `{ "shot_at": "trucks" }`. An order goes to one group at a time, so go through the list with `{ "each": { "list": "trucks" }, "as": "g", "do": [ ... ] }`, as in the recipe "Stop under fire". That leaves out groups without anybody left. `gone` for a list doesn't wait for groups that are still to come.
- **There are no broken, burning or empty vehicles.** For one that has broken down, take a `frozen` truck, let somebody say so, and put its people beside it.

**How many?** Every man costs computing time. Under 150 in total is comfortable, 300 is a lot (guesses, not measured).

<!-- with: notices -->
## Who notices what, and what they do then

`notices` asks what soldiers know:

| You want | Write |
| --- | --- |
| A noise makes them suspicious | `{ "notices": "guards", "how": "heard" }` |
| They are sure | `{ "notices": "guards", "at_least": 3 }`, with `"stays_true": "0:02"` beside `when` |
| The player's squad was spotted | `{ "notices": "east", "what": "squad" }` |
| All quiet again for a minute | `{ "not": { "notices": "guards", "how": "heard" } }`, with `"stays_true": "1:00"` |
| Somebody shoots at them | `{ "shot_at": "guards" }` |

- In such an event, `$it` is who noticed, `$seen` the group they noticed and `$seen_at` the place, which stays where it is.
- **They don't tell other groups.** `warn` does. Give the others an order as well: a warning only makes them look.
- **Nobody sees across the map,** and walls, woods and smoke hide people. The darkest is dusk (`-FD-` for `-F-` in the code). A lookout has to be near what they watch, at the edge of a wood, not in it.
- **A place can move:** `"riker_spot": { "around": "riker", "radius": 30 }` goes where he goes. `hold` there makes a bodyguard, `attack` a hunt, and `enters` asks who is close to him. `{ "seen_by": "lookout", "radius": 40 }` is where the lookout last noticed somebody.
- **The place around somebody who dies stays where they fell.** So an attack on `riker_spot` after his death goes to where it happened, not to where he was meant to stand.
- **Nobody can ask who killed somebody,** or where a shot came from. The nearest is `notices` with `$seen`.
- Give reactions to groups with the owner `story`. A group that the AI leads fights in its own way: of an order it only takes the place, as its aim.

<!-- /with -->
<!-- with: ready -->
**Ready-made reactions.** Use them like an [own step](#chapters-own-steps-briefings-and-campaigns):

<!-- ready -->

<!-- /with -->
<!-- with: unit_types -->
### Your own unit types

Make one from a unit in the list. Write only what differs:

```json
"unit_types": {
  "guard": { "from": "rifles", "name": "@unit.guard", "men": ["gunner", "medic", "rifleman", "rifleman"], "skill": "seasoned" },
  "old_guard": { "from": "guard", "name": "@unit.old_guard", "skill": "elite", "health": 150 }
}
```

They go into `pack.json` (for every mission) or into one scenario, and are used like any other: `"units": ["guard", "guard:6"]`. `from` can also be another type of yours.

- **100 is the normal unit** for everything in percent, also when `from` is a type with other values.
- **Change little.** 120 to 150 percent is felt. At 250 percent a man seems broken.
- **Make it seen.** The player can't read these numbers. Give a stronger unit its own `uniform` or `mark`, and let somebody say it: "Those aren't conscripts."
- Try a higher `skill` before single values.
- You can't invent weapons, vehicles or models. Offer the nearest.

Every field is in [Unit types](#unit-types).

<!-- /with -->
## Places and the map

A place is a point with a radius, `{ "at": [0, 0], "radius": 40 }`, or a path, `{ "path": [[-400, 0], [-140, 0]] }`. In metres.

**You can't see the map.** Never make up a map code, a village name or where a house stands. Ask your person for the map's code and for the spots that matter. `game` beside it is the version of the game in which the map was chosen. It changes nothing in the mission; a warning names it if the map looks different one day. The editor fills in both, and without the editor you can leave `game` out. If they haven't chosen a map, write `NOT-CHOSEN-YET`, put the places at sensible distances, and say in a `note` what kind of map it needs: "a farm in the middle, open ground to the east, a road to the south". 

`x` grows to the east and `z` to the south, from the middle of the map. A map whose code begins like `W2-` reaches 726 metres in each direction, with a 1 it is 560, with a 3 it is 1118.

**You can add things to the map** when your person asks for them, from trenches to roads and woods: see `assistant-guide-maps.md`, beside this page. In the open editor, ask `words` about "Drawing on the map".

**Vehicles don't look for the road.** They drive from point to point of a path, around what is in the way, and cut the corners. Give the path a point in every bend.

Men need very roughly a minute for 150 metres when nobody shoots (a guess, so give them more). Vehicles aren't measured yet: give them half the time of men on a road, and not less. A radius of 30 to 60 metres suits a farm or a crossroads. Below 15, men may never quite stand inside.

## Dry runs

A dry run plays your events without a battle. Groups do what they are ordered, evenly along their way in the time you give as `travel`. **Nobody fights: you say who dies and when.** It finds stories that get stuck, not unfair fights.

These go into the list `then`:

- `{ "at": "4:00", "kill": "guards" }` removes a group. With `"leave": 5`, five are left.
- `{ "at": "5:00", "die": "imre" }` is for one person.
- `{ "at": "3:00", "put": "squad", "place": "well" }` moves a group into a place at once. Groups that ride in a vehicle come along with it, but killing the vehicle doesn't kill them. The player's groups don't move by themselves, so `put` them where the player would go. Or let them walk, so that they also pass what lies in between: `{ "at": "1:00", "walk": "squad", "to": "well" }`, at 2.5 metres in a second, vehicles at 7. `to` is a place, a group or `[x, z]`.

<!-- with: notices -->
- `{ "at": "2:00", "notice": "lookout", "what": "squad", "how": "seen", "count": 3 }` lets them notice somebody, and `"how": "no"` lets them lose sight. Nobody notices anything by themselves in a dry run.
- `{ "at": "2:20", "shoot_at": "guards" }`.
<!-- /with -->
- `{ "at": "3:30", "run_low": "squad" }` leaves them with little ammunition until a `resupply`.
- `{ "at": "3:40", "ruin": "depot" }` brings down the buildings in a place, whether it has any or not.
- `{ "at": "4:00", "call": "smoke" }` presses the button of the event `smoke`, which waits for `called`. Nobody presses it by themselves.
- `{ "at": "2:00", "above": "squads", "by": "god", "units": ["rifles"], "place": "wall", "as": "helpers" }` is a role with limits that does something and pays: `above` is the name under `can`, `as` names the group that comes. Give `units`, `place` or `group` as the action needs. What the limits don't allow fails the run, and `"refused": true` expects that.
<!-- with: wounded -->
- `{ "at": "3:00", "wound": "imre" }`.
<!-- /with -->
<!-- with: captured -->
- `{ "at": "3:10", "capture": "imre" }`.
<!-- /with -->

Beside `then`:

- `answers` has the name of the talk and the number of the answer, from 1: `"answers": { "found_them": 2 }`. Without it, nobody answers.
- `expect` says what must come true: `ending`; `ran` and `never`, lists of events; `done` and `failed`, lists of goals; `within`, the time by which it is over. (The step `expect` is something else: it is for tests in the game.)

Write at least these: the player does well, each ending, each answer, nobody answers, an important speaker dies early, and **the player does nothing at all**. The last one must still come to an end. A victory there proves nothing: write one more in which the enemy wins the fights.

## Chapters, own steps, briefings and campaigns

A first mission needs none of these.

**Stages** are chapters. An event with a `stage` only listens during it. The first one is where the mission begins:

```json
"stages": ["quiet", "attack"],
"events": {
  "alarm": { "stage": "quiet", "when": { "after": "3:00" }, "do": [{ "stage": "attack" }] }
}
```

**Own steps** are steps you need more than once, with blanks to fill in. A blank is a `group`, a `place` or another kind of name:

```json
"own_steps": {
  "fall_back": {
    "blanks": { "who": "group", "to": "place" },
    "do": [{ "smoke": "$to" }, { "order": "$who", "do": "withdraw", "place": "$to" }]
  }
}
```

`{ "use": "fall_back", "who": "riders", "to": "ridge" }` runs it.

**A briefing** is shown before the battle: lines like those in a talk, and drawings.

```json
"briefing": [
  { "say": "@brief.1", "who": "base", "look": "well" },
  { "draw": "arrow", "from": "start", "to": "well", "ink": "blue" }
]
```

**A campaign** joins missions. It is a file in `campaigns/`, named in the list `campaigns` of `pack.json`:

```json
{
  "format": 1,
  "title": "@campaign.title",
  "start": "first",
  "remember": { "well_poisoned": { "type": "switch", "start": false } },
  "carry": { "people": ["imre"], "if_dead": "gone" },
  "missions": {
    "first": { "scenario": "the_well", "next": [{ "ended": "won", "to": "second" }, { "ended": "lost", "to": "retry" }] },
    "second": { "scenario": "the_road", "next": [{ "ended": "won", "to": "end" }, { "ended": "lost", "to": "retry" }] }
  }
}
```

What is in `remember` is used in the missions like something in `values`. `to` is a mission, `"retry"` or `"end"`. Say where every way leads after `won` and after `lost`. People in `carry` who die stay dead (`gone`). `"if": { "value": "well_poisoned" }` makes a briefing entry depend on it. So does `{ "value": "difficulty", "equals": "hard" }`. Dry runs take `"remember": { ... }` and `"gone": ["imre"]`.

## Every entry a file may have

The checker mentions entries it doesn't know. These are in a scenario, at the top level:

| Entry | What is in it |
| --- | --- |
| `format`, `version`, `title`, `about`, `minutes` | `format` is 1. `version` is in quotes |
| `tried_with` | Numbers of players it was really played with, such as `[1, 2]`. Empty until then |
| `needs` | `["fog"]` or `["bases"]`, if it can't do without |
| `map` | `code`, `game`, and perhaps `works`, `buildings`, `craters`, `changes`, `country`, see [Places and the map](#places-and-the-map) |
| `difficulty` | What easy and hard change, or `"none"`, see [Difficulty](#difficulty) |
| `next` | The scenario of this pack offered after a victory |
| `gods_eye` | `"no"`: no changes from above by the host, `["units", "messages"]`: only that |
| `dismount` | `true`: a window shows who sits in vehicles |
| `ends_by`, `wiped_out` | See [Goals and endings](#goals-and-endings) |
| `losses` | `false`: not shown at the end |
| `stages`, `briefing` | Lists, see above |

These hold named entries, each with:

| In | An entry may have |
| --- | --- |
| `sides` | `led_by`, `name`, `shares` (`true`: who lost everybody gets a group) |
| `seats` | `side`, `name`, `if_empty`, and what players read about the role, see [Roles](#roles) |
| `places` | `at` and `radius`, or `path`; `name` |
| `groups` | `side`, `units`, `at`, `people`, `seat`, `owner`, `order`, `waits`, `rides`, `name`, `with`, `players` |
| `lists` | Not entries, but names of groups, see [Groups](#groups-orders-and-who-leads-them) |
| `values` | `type` (`switch`, `number` or `word`), `start`, `least`, `most`, `of` (the words a `word` can be) |
| `goals` | `do`, `text`, `optional`, `after`, `waits`, `heard_by`, `side`, and what its kind needs |
| `talks` | `kind`, `heard_by`, `lines`, `then_ask`, `name` (for the editor's list) |
| `events` | `when`, `do`, `stays_true`, `repeat`, `stage`, `off` (starts turned off) |
| `endings` | `result`, `title`, `text`, `side`, `voice` (a recording of the text) |
| `achievements` | Extras to collect: `title`, `about`, `secret`. Earned by `goal`, `ending` (`"won"`) or the step `award`, only if `within`, `level`, `lost_at_most` (men) |
| `music` | `file` or `files`, `shuffle`, `fade`, `pause`, `loudness`, `once`, `for`, see [Sound and faces](#sound-and-faces) |
| `sounds` | See [Sound and faces](#sound-and-faces) |
| `own_steps` | `blanks`, `do` |
| `people` | `name`, `side`, `soldier`, `class`, `if_dead`, `voice`, `picture`, `talking`, `noise`, `noise_pitch`. Also in `pack.json`, for all missions |
<!-- with: skill -->
| `people`, more | `face`, `skill`, `temper`, `protected`, `leader`, `sign`, see [People and talks](#people-and-talks) |
<!-- /with -->
<!-- with: unit_types -->
| `unit_types` | `from`, `name`, `about`, and what differs, see [Unit types](#unit-types). Also in `pack.json`, for all missions |
<!-- /with -->
<!-- with: posts -->
| `posts` | `side`, `held_by`, `takes`, `leads`, `while_vacant` |
<!-- /with -->

- A line in a talk has `who`, `say`, `by`, and perhaps `look` (a place) and `voice` (such as `"media/riders_1.ogg"`).
- `heard_by` is a side or a seat. Without it, a goal is for its side and a talk for everybody.

## Sound and faces

Name only files the maker has. Texts must do without sound.

- **Recordings:** `"voice": "media/riders_1.ogg"` in a line of a talk or the briefing, or in an ending with `text`. One file for each line, up to 3 minutes. The line lasts as long, and `radio` makes it sound like a radio.
- **Noises instead of voices, as in an old game:** `"talking": "noises"` at the top level, for a person or in a line. It needs no file. `mixed` plays recordings where there are some. A person can choose `"noise": "gruff"` and `"noise_pitch": 80`, or gets their own by themselves.
- **Louder or shorter:** `"clips": { "media/riders_1.ogg": { "gain": 3, "from": 0.4, "to": 5.2 } }` in `pack.json` (decibels, seconds). The editor sets this for recordings by itself.
- **Faces:** `"picture": "media/riker.png"` for a person.
- **Music:** `"music": { "attack": { "file": "media/attack.ogg" }, "night": { "file": "media/night.ogg", "for": ["briefing", "battle"], "loudness": 60 } }`, and the step `{ "music": "attack" }`. `files` in place of `file` is a queue: `{ "files": ["media/a.ogg", "media/b.ogg"], "shuffle": true, "pause": "1:00" }`. The step takes `"after": true` (when this track is over) and `"back": true` (once, then the one before goes on).
- **The player's radio:** some players have a mod that plays their own music, and they may say no to yours. So never tell anything by music alone. `{ "music": "radio" }` gives their radio back for a while. See `radio` below.
- **Surroundings:** `"sounds": { "siren": { "file": "media/siren.ogg", "at": "town", "reach": 400, "repeat": 3 } }`, and the steps `sound` and `stop_sound`. For a storm take `files` with `"shuffle": true`, `"repeat": true`, `"pause": "0:20"`, `"pause_up_to": "0:50"`. `"one": true` plays one of them each time. For steps, shots and doors see [Kinds of sounds](#kinds-of-sounds).

## Roles

A seat is a player's role: a character, a class, a faction. Give each something only it can do. At most 10 people play, on any sides. Other roles go to `if_empty` (`"ai"`, `"leave_out"`, another seat).

```json
"seats": { "riker": { "side": "west", "name": "Cmdr. Riker", "about": ["He lost this ridge last winter."], "person": "riker",
  "troops": "Two squads", "wins": "The ridge is yours", "strong": "Holding ground", "weak": "Armour", "if_empty": "ai",
  "choices": { "brings": { "name": "Riker brings", "value": "brings", "of": { "medic": { "name": "A medic" }, "sappers": { "name": "Engineers" } } } } } }
```

Its value has these words: `"brings": { "type": "word", "start": "medic", "of": ["medic", "sappers"] }`. A group with `"with": { "brings": "sappers" }` is only there after that answer. Events can ask for it. No goal may need such a group.

**A game master** has no `side`: `"god": { "name": "God", "gods_eye": "yes" }`.

**Limits from above:** in place of `"yes"`, a role (or the scenario) can say what may be done and what it costs. Nothing else can be done then.

```json
"values": { "supplies": { "type": "number", "start": 60, "least": 0, "most": 100 } },
"gods_eye": "no",
"seats": { "god": { "name": "God", "gods_eye": {
  "resources": { "supplies": { "name": "Supplies", "sign": "supplies", "each_minute": 5 } },
  "can": {
    "squads": { "do": "bring", "units": ["rifles"], "side": "west", "costs": { "supplies": 3 }, "for_each": "man", "places": ["wall"], "led_by": "ai", "enemy_at_least": 30 },
    "smoke": { "do": "smoke", "for": "0:25", "costs": { "supplies": 10 }, "most": 3, "rest": "1:00" }
  } } } }
```

A resource (at most 4) is a number in `values` with `least` 0, so events can `add` to it. `do` (at most 12 entries): `bring`, `order`, `move`, `heal`, `refill` (new men for the lost), `remove`, `smoke`, `explode`, `fire`, `lay_mines`, `say`. `for_each`: `time`, `man`, `vehicle`. `led_by`: `me`, `ai` or a role.

**Against each other:** 2 to 6 sides with `"led_by": "players"`. Each goal and `end` then needs a `"side"`. A side wins once its goals are done, or as the last one left: who fails or has no men is out. Give `card`, `mark` and `look` a `"to"`, talks `heard_by`, questions `asked`, or enemies see them.

## What makes a good mission

- **Something to do within the first minute,** after two to five short lines.
- **One surprise that was hinted at before.** In *The Last Truck*, a doctor mentions that Column Two's survivors came in overnight. Later it calls on the radio.
- **A choice where both answers are right.** Something is won and something lost either way, and the ending shows it.
- **Quiet between fights,** for a minute or two.
- **Lines of one or two short sentences.** Aim for under 120 letters.
- **People want something.** A doctor who wants three minutes is better than one who gives you facts. Each speaks their own way.
- **Hard is more than stronger men.** Every mission has easy, normal and hard. Better still, let a group come only with `"with": { "difficulty": "hard" }`, and tell the player: `"difficulty": { "says": { "hard": "A second truck" } }`. No goal may need it.
- **Losing makes sense.** Say why in one sentence.
- **Danger is announced,** with a line that says from where.
- **Don't use real wars, units, people or places** unless your person asks for it, and don't copy missions from other games.

## Mistakes that are easy to make

1. **It gets stuck.** One man of a beaten group hides, and `gone` never comes true. Use `half` or `men` with `at_most` for the story to go on, and give important moments a second way, by time: `{ "any": [{ "half": "scouts" }, { "after": "3:45" }] }`.
2. **It can't be lost, or can't be won.** Check each by a dry run.
3. **The same talk is needed twice.** An event runs once. Write a second event, or give it a `repeat`.
4. **Two endings race.** The trucks are home, and during the last talk the last truck is lost. Let the losing event ask whether the goal is already done.
5. **Speech during chaos.** Three `story` talks at once are said one after the other and lag behind. Use `battle` for warnings.
6. **Exact seconds.** A walk of 60 seconds may take three minutes under fire.
7. **Going on although nothing changed.** After a `wait_until` with `give_up`, ask again with `if`: perhaps only the time ran out, and they are still under fire.
8. **A line that is out of date.** A `story` talk waits its turn, and what you asked before it isn't asked again. Wait for the talk before it with `wait_until` and `said`, then ask, then talk.

## Before you hand it over

Tell your person what you did and did not check:

- The checker's result, and the dry runs with their endings.
- What nobody has tried: the fights, the difficulty, the length, and whether the places fit the map.
- What to look at in the game: where groups stand, whether every goal can be reached, how strong each attack is, and whether lines can be read while fighting.

Longer examples are in `examples/`: *The Last Truck* (a choice, several endings) and *Small Battles*: an ambush (groups change hands), a last stand (waves), a convoy (riding), a tank attack, a hunt for one man (taken alive, killed or gone), a defence (`pick` for attacks in another order).

To begin from: eight short missions with dry runs in `starters/` (take, hold, convoy, rescue, hunt, a tank, waves, two players). Your person has a guide of their own, `makers-guide.md` (F1 in the editor).

## Every word you may use

<!-- words -->
