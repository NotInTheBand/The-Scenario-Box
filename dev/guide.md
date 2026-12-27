<!-- This is what scenario_box/assistant-guide.md is made from, by dev/assistant_guide.py. Change it here.
What stands between "with: x" and "/with" is only in the guide once the word x is built, and "without: x" the other way round. -->
# Write a scenario for The Scenario Box: guide for AI assistants

You are an AI assistant, and somebody wants a scenario or a campaign for the game Defilade. You write text files, a checker finds mistakes, and a dry run plays the story without the game.

**If the mission is open in the editor and you have the tools `look`, `change` and `try`,** use them instead of files and commands. They know the map, so what is said here about not seeing it doesn't hold then.

**The state of things:** the format isn't final before the first release. Tell your person that a mission which passes every check still has to be tried in the game, because you can't judge a fight.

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

A battle with a story: who stands where, what happens when, who says what, and how it can end. It is **data, never code**. Events can be written [as a script](#events-as-a-script), but that is only another way of writing the same data, and nothing of it runs. You can't make new kinds of steps. If a wish can't be said with [the words at the end](#every-word-you-may-use), say so and offer the nearest thing that can. Never invent a word. Weather, light and how far somebody sees can't change during a battle.

The soldiers think for themselves. They look for cover, shoot, retreat and die on their own, and no battle goes the same way twice. So write events that react to what happened, not to the second in which it should happen.

## How to work

1. **Ask your person** what they have in mind, if they haven't said it: attack, defence, ambush, rescue, something else? How long? Serious or light? On which map? Don't ask more than you need. Suggest something and go on.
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

**To give something another name,** don't look for every mention yourself. This changes the scenario and its dry runs: `box.gd -- rename <pack folder> <scenario> groups.guards sentries`. It works for one scenario, not for what stands in `pack.json`.

`godot` is the free Godot program, version 4.7 or newer; the game isn't needed. Run it in the folder that holds both `scenario_box` and your pack, usually the game's `mods` folder. Add `--json` for an answer that programs can read. The exit code is 0 when all is fine, 1 when there are mistakes, 2 when it couldn't start. With a name, the dry run tells the whole story line by line.

If you can't run commands, say so. Go through [the list of mistakes](#mistakes-that-are-easy-to-make) by hand and ask your person to run the checker.

## A whole mission to copy

Put these files in a folder named `the_well`. It is a small mission, but it has everything a mission needs: people, a goal, a surprise, and an end for every case.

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
  media/                 voices (.ogg) and pictures (.png), if there are any
  dry/<name>.json        dry runs, only for you
```

- The folder's name and `id` in `mod.json` are the same.
- Only `.json`, `.ogg` and `.png`. A `.txt` or `.md` may lie in the folder and is never read. A pack with any other kind of file isn't played.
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
- **`send` waits** until the group is on the field and has its first order. So an order right after `send` replaces that first order. Sending a group twice does nothing, unless you add `"anew": true` and nobody of it is left. Neither does an order for a group that isn't on the field.
- **The last goal ends the mission.** Enemies sent by `{ "done": "…" }` of the last goal that counts come too late. Give the mission another goal with `"after"`, such as holding the place they want back.
- **`put` sets a group down somewhere at once,** where the player isn't looking: behind a `card`, or far away. It forgets its order, and `resume` gives it back. A group that isn't on the field yet needs `send` with `at`.
- **`lay_mines` lays them at once, and nobody walks there.** For men who lay them: an `order` to `move` with `and_wait`, a `wait`, then `lay_mines`.
- **An event can repeat:** `"repeat": { "most": 3, "rest": "1:30" }` beside `when`. `rest` is needed, `most` isn't. It runs again when the rest is over **and its last steps are through,** so give every `wait_until` in it a `give_up`.
- **When two events become true in the same moment,** either may run first, up to a quarter of a second before the other. Give the later one a `stays_true`.
- **Several events may run at the same time.** They don't know of each other. To make one wait for another, use `{ "after": "0:30", "since": "surprise" }`, a goal, or a switch in `values`.
- **`started` stays true** after the goal is done. For "open and not done yet", write `{ "all": [{ "started": "x" }, { "not": { "done": "x" } }] }`.
- **Nothing is true of a group that hasn't been sent yet:** not `gone`, not `half`.
- **`half`, and `men` with `at_most`, are true when nobody is left, too.** For a radio call to those who are left, ask for both: `{ "all": [{ "men": "squad", "at_most": 8 }, { "alive": "squad" }] }`, in the script `men("squad") <= 8 and alive("squad")`. For "more than half are lost", whatever its size, the script says `men("squad") < men_at_start("squad") / 2 and alive("squad")`.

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

- `if` asks once. To wait for something, use `wait_until` or a second event. An event is nearly always better than a `while`.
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
- **Own steps** are functions: `function fall_back(who, to) ... end`, with a line `---@param who group` above for each blank.
- **Lua keeps some words for itself,** so these are spelled differently: `end` is `end_battle`, the step `event` is `switch_event`, the field `for` is `seconds`, `do` is `action`, and the `repeat` beside `when` is `again`.
- **Nothing else of Lua is there:** no `..` to put texts together, no tables that change, no `require`, no `repeat ... until`, no functions inside of steps. **Names are never put together from pieces,** because the checker has to know each one.

**In the open editor,** `put` takes the script as `"script"`, and `read` with `"script": true` shows how any trigger looks. Use whichever is easier: the script for a trigger with many steps or one your person wants to read along, `put` and `set` with entries for a small change.

To get the entries for the file, save the script as a text file outside of the pack:

```
godot --headless --no-header --script scenario_box/box.gd -- read <pack folder> <scenario> <text file> --json
```

It says what is wrong, line by line, or gives the `events`, `own_steps` and `values` to put into the scenario. `script` in place of `read`, without a text file, shows what is there as a script.

## Recipes

For things that people often want. Use your own names.

<!-- recipes -->

## Goals and endings

A goal is what the player sees in the list. It opens at the start, after another goal (`"after": "take_well"`), or, with `"waits": true`, when an event starts it. `"optional": true` makes it a bonus. A `story` goal is decided only by your steps `finish` and `fail`. Give it a `place` if it has to be done somewhere: the player then sees its sign there. With `"unless_failed": true` it is done at the end by itself if no `fail` came: "Stay unseen", "Lose no truck". Those two work on every goal, but `start` it first, or the player is told about a goal they never saw. When a choice makes a goal pointless, `drop` it, so that it doesn't end with a red cross.

**`reach` without a `group` counts anyone on the players' side**, also people who are already there. In a rescue, name the group that has to come.

There are two ways to end. Choose one:

| `ends_by` | Ends when | Good for |
| --- | --- | --- |
| `"goals"`, also when you leave it out | All goals that aren't optional are done: `won`. One of them failed: `lost`. An `end` step ends it earlier | Simple missions |
| `"events"` | Only an `end` step ends it | Several endings, a last talk before the end |

A mission is also `lost` when the player has nobody left to lead and nobody is still to come. That takes 10 seconds. Steps under way and talks are finished first, for a minute at most, so after 70 seconds it is over in any case. Groups that the story or the AI leads don't count, **unless an event that hasn't run yet could still hand them to the player.** An event that waits for something that can't happen any more doesn't count, such as "we found them" when the squad that had to find them is dead. An event that only waits for time does. To end sooner, or with words of your own, write an event for it, such as `{ "all": [{ "gone": "squad" }, { "gone": "carrier" }] }`, and end it there. If the trucks may drive home alone, turn the rule off with `"wiped_out": "goes_on"`.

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

Two to four answers. Exactly one has `otherwise`: it counts when nobody answers. **Give each answer its own switch** and write one event for each. An event on "`waiting` is false" would run at the start of the mission, long before the question.

## Groups, orders and who leads them

A group is one or more units that you name and order together. Every group has one leader at a time:

| `owner` | Meaning |
| --- | --- |
| `player` | The player of its `seat`. The default for a group with a seat |
| `story` | Does what your orders say, and defends itself |
| `ai` | The game's AI leads it towards the `place` you name |
| `frozen` | Stands in the open, notices nobody and doesn't shoot back |

- **One seat may have several groups.** A group with a seat may start with another owner and come to the player later: `"seat": "leader", "owner": "story"`, then `{ "owner": "stranded", "to": "player" }`. That is how people are rescued.
- **`"players": true`** lets all players of the side give the group orders, whoever leads it; their first one takes it over. `false`: nobody can. The step `may_lead` changes it.
- **An ambush of `frozen` men hides nobody.** They are seen, shot at from afar and don't defend themselves, and `notices` never comes true for them. Lay the ambush with `"owner": "story"` and the order `{ "do": "hold", "place": "wood", "quiet": true }`, in a place with trees or walls. Hand it over when `enters` says that the enemy is close, or when `shot_at` says that it was found. *The Quiet Road* in `examples/` does this.
- **Whoever only drives past is gone in seconds.** Give the player time: let the column stop for a while with the order `stop`, and go on with `resume`.
- **A `truck` is armed.** It has a gun on its roof and shoots at whoever it sees. A `frozen` one doesn't.
- **Reinforcements** have `"waits": true`, and an event sends them. Place them out of sight and at least 250 metres away.
- **Endless waves need one group:** an event with `{ "gone": "wave" }`, a `repeat` and `{ "send": "wave", "anew": true }`. See the recipe "Endless waves". `pick` and `pick_place` make each battle different.
- **Ask about a whole side** with its name instead of a group: `{ "men": "east", "at_most": 10 }`, or the goal `{ "do": "destroy", "group": "east", "count": true }`. It counts those who have come so far.
- **A countdown on the screen** is a number in `values`: `{ "countdown": "time_left", "for": "5:00" }`, then `{ "show": "time_left", "text": "@well.time_left", "like": "time" }`, and an event with `{ "ran_out": "time_left" }`. See the recipe "Hold until the helicopters come".
- **Values in texts:** `"Wave {waves} of 5"` in `text/en.json` shows the number that `waves` has. For seconds, `{time_left:time}`.
- **The player calls for something** (smoke, help, a pickup): an event with `{ "called": "@well.smoke" }` in `when`. It becomes a button. `repeat` with `rest` and `most` limits it. See the recipe "The player calls for help".
- **More players, more enemies:** ask with `players("west")` before you send something, and with `played` whether somebody has a role.
- **Hand an attack over to the AI** when it has reached the fight: `{ "owner": "riders", "to": "ai", "place": "well" }`. It decides by itself how to fight. It goes for enemies it knows of first, and for the `place` only once there are none, so don't make an event wait for the AI to arrive while enemies are about. Keep `story` for marches, convoys and scenes.
- **After an order they stay where they are** and defend themselves until the next one. So `move` needs no `hold` behind it. `hold` walks to the place as well, however far it is.
- **To stop somebody on the way,** order `stop`, and `resume` when they may go on. They then take up the order from before, along a path from where they are. `hold` would count as an arrival, `stop` doesn't. See the recipe "Stop under fire".
- **A new order replaces the old one.** An order step doesn't hold up the next step unless it has `"and_wait": true`.
- **Riding:** `"rides": "carrier"` puts a group into the vehicle group `carrier` at the start. Order the vehicles to move, later order the men to `unload`.
  Nothing tells you whether a group is aboard. Ask where it is. A player gets their men into vehicles with the game's own controls.
- **Vehicles have crews,** and the crew counts as men. A group with nothing but vehicles is counted in vehicles, for `gone`, `half`, `share` and `kill`. In a mixed group, men and crews are counted. So keep vehicles in a group of their own, and ask with `vehicles`: `{ "vehicles": "trucks", "at_least": 3 }`. When a whole side is asked for, as in `enters`, crews count as men.
- **A named driver isn't at the wheel.** Someone with a `class` stands beside the truck, so it isn't lost with them. If the real driver is shot, the truck stops, and a rifleman close by may take over.
- **Several groups under one name:** `"lists": { "trucks": ["truck_1", "truck_2"] }`. Where the lists of words say "or list", its name can stand like that of a group: `{ "vehicles": "trucks", "at_least": 2 }`, `{ "shot_at": "trucks" }`. An order goes to one group at a time, so go through the list: `{ "each": { "list": "trucks" }, "as": "g", "do": [{ "order": "$g", "do": "stop" }] }`, in the script `for _, g in ipairs(groups_in("trucks")) do`. That leaves out groups without anybody left. `gone` for a list doesn't wait for groups that are still to come.
- **There are no broken, burning or empty vehicles.** For a truck that has broken down, take a `truck` that is `frozen`, let somebody say so, and put its people beside it.

**How many?** Every man costs computing time. Under 150 in total is comfortable for most missions, and 300 is a lot. These are guesses until they have been measured.

<!-- with: notices -->
## Who notices what, and what they do then

Soldiers see, hear and get shot at by themselves. `notices` asks what they know:

| You want | Write |
| --- | --- |
| A noise makes them suspicious | `{ "notices": "guards", "how": "heard" }` |
| They are sure | `{ "notices": "guards", "at_least": 3 }`, with `"stays_true": "0:02"` beside `when` |
| The player's squad was spotted | `{ "notices": "east", "what": "squad" }` |
| All quiet again for a minute | `{ "not": { "notices": "guards", "how": "heard" } }`, with `"stays_true": "1:00"` |
| Somebody shoots at them | `{ "shot_at": "guards" }` |

- In such an event, `$it` is who noticed, `$seen` the group they noticed and `$seen_at` the place, which stays where it is.
- **They don't tell other groups.** That is what `warn` is for. Give the others an order as well: a warning alone only makes them look.
- **Nobody sees across the map,** and walls, woods, smoke and the night hide people. A lookout has to be near what they watch, and at the edge of a wood, not in it: the trees are in their way, too.
- **A place can move:** `"riker_spot": { "around": "riker", "radius": 30 }` goes where he goes. `hold` there makes a bodyguard, `attack` a hunt, and `enters` asks who is close to him. `{ "seen_by": "lookout", "radius": 40 }` is where the lookout last noticed somebody.
- **The place around somebody who dies stays where they fell.** So an attack on `riker_spot` after his death goes to where it happened, not to where he was meant to stand.
- **Nobody can ask who killed somebody,** or where a shot came from. The nearest thing is `notices` with `$seen`: whom they know of.
- Give reactions to groups with the owner `story`. A group that the AI leads fights in its own way: of an order it only takes the place, as its aim.

<!-- /with -->
<!-- with: ready -->
**Ready-made reactions.** Use them like an own step, `{ "use": "fall_back", "who": "guards", "to": "ridge" }`:

<!-- ready -->

<!-- /with -->
<!-- with: unit_types -->
### Your own unit types

When the units in the list don't fit, make one from them. Write only what differs:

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
- A higher `skill` already means better shooting, sight and reactions. Try it before single values.
- You can't invent weapons, vehicles or models. If your person asks for one, say so and offer the nearest.

Every field is in [Unit types](#unit-types).

<!-- /with -->
## Places and the map

A place is a point with a radius, `{ "at": [0, 0], "radius": 40 }`, or a path, `{ "path": [[-400, 0], [-140, 0]] }`. Numbers are metres.

**You can't see the map.** Never make up a map code, a village name or where a house stands. Ask your person for the map's code and for the spots that matter. `game` beside it is the version of the game in which the map was chosen. It changes nothing in the mission; a warning names it if the map looks different one day. The editor fills in both, and without the editor you can leave `game` out. If they haven't chosen a map, write `NOT-CHOSEN-YET`, put the places at sensible distances, and say in a `note` what kind of map it needs: "a farm in the middle, open ground to the east, a road to the south". They move the places later.

`x` grows to the east and `z` to the south, from the middle of the map. A map whose code begins like `W2-` reaches 726 metres in each direction, with a 1 it is 560, with a 3 it is 1118.

**You can add things to the map** when your person asks for them: trenches, buildings, craters, and even roads and woods. How to write them and every kind there is stands in `assistant-guide-maps.md`, beside this page. In the open editor, ask `words` about "Drawing on the map".

**Vehicles don't look for the road.** They drive from point to point of a path, around what is in the way, and cut the corners. Give the path a point in every bend.

Distances to plan with: men need very roughly a minute for 150 metres when nobody shoots (a guess, so give them more). Nobody has measured vehicles yet. Give them half the time of men on a road, and not less. A radius of 30 to 60 metres suits a farm or a crossroads. Below 15, men may never quite stand inside.

## Dry runs

A dry run plays your events without a battle. Groups do what they are ordered, evenly along their way in the time you give as `travel`, and nobody fights. **You say who dies and when.** It finds stories that get stuck, not fights that are unfair.

These go into the list `then`:

- `{ "at": "4:00", "kill": "guards" }` removes a group. With `"leave": 5`, five are left.
- `{ "at": "5:00", "die": "imre" }` is for one person.
- `{ "at": "3:00", "put": "squad", "place": "well" }` moves a group into a place at once. Groups that ride in a vehicle come along with it, but killing the vehicle doesn't kill them. The player's groups don't move by themselves, so `put` them where the player would go. Or let them walk, so that they also pass what lies in between: `{ "at": "1:00", "walk": "squad", "to": "well" }`, at 2.5 metres in a second, vehicles at 7. `to` is a place, a group or `[x, z]`.

<!-- with: notices -->
- `{ "at": "2:00", "notice": "lookout", "what": "squad", "how": "seen", "count": 3 }` lets them notice somebody, and `"how": "no"` lets them lose sight. Nobody notices anything by themselves in a dry run.
- `{ "at": "2:20", "shoot_at": "guards" }`.
<!-- /with -->
- `{ "at": "3:30", "run_low": "squad" }` leaves them with little ammunition until a `resupply`.
- `{ "at": "3:40", "ruin": "depot" }` brings down the buildings in a place. The dry run knows no buildings, so every place counts as having one.
- `{ "at": "4:00", "call": "smoke" }` presses the button of the event `smoke`, which waits for `called`. Nobody presses it by themselves.
<!-- with: wounded -->
- `{ "at": "3:00", "wound": "imre" }`.
<!-- /with -->
<!-- with: captured -->
- `{ "at": "3:10", "capture": "imre" }`.
<!-- /with -->

Beside `then`:

- `answers` has the name of the talk and the number of the answer, from 1: `"answers": { "found_them": 2 }`. Without it, nobody answers.
- `expect` says what must come true: `ending`; `ran` and `never`, lists of events; `done` and `failed`, lists of goals; `within`, the time by which it is over. (The step `expect` is something else: it is for tests in the game.)

Write at least these: the player does well, each ending, each answer, nobody answers, an important speaker dies early, and **the player does nothing at all**. The last one must still come to an end. If it ends in a victory, that proves nothing, because nobody fights in a dry run: write one more in which the enemy wins the fights.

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

Use it with `{ "use": "fall_back", "who": "riders", "to": "ridge" }`.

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

What is in `remember` is used in the missions like something in `values`. `to` is a mission, `"retry"` or `"end"`. Say where every way leads after `won` and after `lost`. People in `carry` who die stay dead (`gone`). `"if": { "value": "well_poisoned" }` makes a briefing entry depend on it. So does `{ "value": "difficulty", "equals": "hard" }`, to say what hard means here. Dry runs take `"remember": { ... }` and `"gone": ["imre"]`.

## Every entry a file may have

The checker mentions entries it doesn't know. All of these are in a scenario, at the top level:

| Entry | What is in it |
| --- | --- |
| `format`, `version`, `title`, `about`, `minutes` | `format` is 1. `version` is in quotes |
| `tried_with` | Numbers of players it was really played with, such as `[1, 2]`. Empty until then |
| `needs` | `["fog"]` or `["bases"]`, if it can't do without |
| `map` | `code`, `game`, and perhaps `works`, `buildings`, `craters`, `changes`, `country`, see [Places and the map](#places-and-the-map) |
| `difficulty` | What easy and hard change, or `"none"`, see [Difficulty](#difficulty) |
| `gods_eye` | `"no"` keeps the host from changing the running battle from above, a list such as `["units", "messages"]` allows only that. Leave it out unless the mission needs it |
| `ends_by`, `wiped_out` | See [Goals and endings](#goals-and-endings) |
| `stages`, `briefing` | Lists, see above |

These hold named entries, each with:

| In | An entry may have |
| --- | --- |
| `sides` | `led_by`, `name`, `shares`: `true`, and a player who has lost everybody gets a group from the others on that side after 20 seconds |
| `seats` | `side`, `name`, `if_empty`, and what players read about the role, see [Roles](#roles) |
| `places` | `at` and `radius`, or `path`; `name` |
| `groups` | `side`, `units`, `at`, `people`, `seat`, `owner`, `order`, `waits`, `rides`, `name`, `with`, `players` |
| `lists` | Not entries, but names of groups: `"trucks": ["truck_1", "truck_2"]` |
| `values` | `type` (`switch`, `number` or `word`), `start`, `least`, `most`, `of` (the words a `word` can be) |
| `goals` | `do`, `text`, `optional`, `after`, `waits`, `heard_by`, `side`, and what its kind needs |
| `talks` | `kind`, `heard_by`, `lines`, `then_ask` |
| `events` | `when`, `do`, `stays_true`, `repeat`, `stage`, `off` (starts turned off) |
| `endings` | `result`, `title`, `text`, `side`, `voice` (a recording of the text) |
| `music` | `file`, `loudness`, `once`, `for`, see [Sound and faces](#sound-and-faces) |
| `own_steps` | `blanks`, `do` |
| `people` | `name`, `side`, `soldier`, `class`, `if_dead`, `voice`, `picture`. Also in `pack.json`, for all missions |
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
- `share` is `"any"`, `"half"` or `"all"`.
- `heard_by` is a side or a seat. Without it, a goal is for its side and a talk for everybody.

## Sound and faces

You can't record anything, so only name files that the maker has. Every text has to work without sound.

- **Recordings:** `"voice": "media/riders_1.ogg"` in a line of a talk or the briefing, or in an ending with `text`. One file for each line, up to 3 minutes. The line stays as long as the recording lasts, and `radio` makes it sound like a radio.
- **Faces:** `"picture": "media/riker.png"` for a person.
- **Music:** `"music": { "attack": { "file": "media/attack.ogg" }, "night": { "file": "media/night.ogg", "for": ["briefing", "battle"], "loudness": 60 } }`, and the step `{ "music": "attack" }`.

## Roles

A seat is a role that a player takes: a character, a class, a faction. Give each something only it can do. At most 3 people play on a side; other roles are left to `if_empty` (`"ai"`, `"leave_out"`, another seat).

```json
"seats": { "riker": { "side": "west", "name": "Cmdr. Riker", "kind": "Character", "about": ["He lost this ridge last winter."], "person": "riker",
  "troops": "Two squads", "wins": "The ridge is yours", "strong": "Holding ground", "weak": "Armour", "if_empty": "ai",
  "choices": { "brings": { "name": "Riker brings", "value": "brings", "of": { "medic": { "name": "A medic" }, "sappers": { "name": "Engineers" } } } } } }
```

A choice needs a value with the same words: `"brings": { "type": "word", "start": "medic", "of": ["medic", "sappers"] }`. A group with `"with": { "brings": "sappers" }` is only there after that answer, and events ask with `{ "value": "brings", "equals": "sappers" }`. No goal may need such a group.

**Against each other:** two sides with `"led_by": "players"`. Each goal then needs a `"side"`, and `end` too. A side wins once its goals are done, or the other fails or has nobody left. Give `card`, `mark` and `look` a `"to"`, talks `heard_by`, questions `asked`, or the enemy sees them.

## What makes a good mission

- **Something to do within the first minute.** Set the scene in two to five short lines, then let them play.
- **One surprise that was hinted at before.** In *The Last Truck*, a doctor mentions that Column Two's survivors came in overnight. Later Column Two calls on the radio. Who listened, knows.
- **A choice where both answers are right.** Something is won and something lost either way, and the ending shows it. "Good or evil" isn't a choice.
- **Quiet between fights.** A minute or two to move men and hear people talk.
- **Lines of one or two short sentences.** Nobody reads a paragraph under fire. Aim for under 120 letters. Say things once.
- **People want something.** A doctor who wants three minutes is better than one who gives you facts. Give each a way of speaking.
- **Hard is more than stronger men.** Every mission has easy, normal and hard by itself. Better still, let a group come only with `"with": { "difficulty": "hard" }`, and tell the player: `"difficulty": { "says": { "hard": "A second truck" } }`. No goal may need it.
- **Losing makes sense.** Say why in one sentence, without scolding.
- **Danger is announced.** A new attack comes with a line that says from where.
- **Don't use real wars, units, people or places** unless your person asks for it, and don't copy missions from other games.

## Mistakes that are easy to make

1. **It gets stuck.** One man of a beaten group hides, and `gone` never comes true. Use `half` or `men` with `at_most` for the story to go on, and give important moments a second way, by time: `{ "any": [{ "half": "scouts" }, { "after": "3:45" }] }`.
2. **It can't be lost, or can't be won.** Check each by a dry run.
3. **An event runs too early.** "The enemy isn't at the farm" is true at the start. Tie such a condition to a goal or a switch.
4. **A group waits and nobody sends it.** The checker tells you.
5. **The same talk is needed twice.** An event runs once. Write a second event, or give it a `repeat`.
6. **Two endings race.** The trucks are home, and during the last talk the last truck is lost. Let the losing event ask whether the goal is already done.
7. **Speech during chaos.** Three `story` talks at once are said one after the other and lag behind. Use `battle` for warnings.
8. **Exact seconds.** A walk of 60 seconds may take three minutes under fire.
9. **A bare number for a time:** `"wait": 40` is wrong, `"wait": "0:40"` is right.
10. **Going on although nothing changed.** After a `wait_until` with `give_up`, ask again with `if`: perhaps only the time ran out, and they are still under fire.
11. **A line that is out of date.** A `story` talk waits its turn, and what you asked before it isn't asked again. Wait for the talk before it with `wait_until` and `said`, then ask, then talk.
12. **A stop that counts as an arrival.** `arrived` is about the last order, also when that was a `hold` on the way. Use `stop`, or ask `enters` for the place.

## Before you hand it over

Tell your person what you did and did not check:

- The checker's result, and the dry runs with their endings.
- What nobody has tried: the fights, the difficulty, the length, and whether the places fit the map.
- What to look at in the game: where groups stand, whether every goal can be reached, how strong each attack is, and whether lines can be read while fighting.
- `tried_with` stays empty until people have played it, then lists with how many.

Longer examples are in `examples/`: *The Last Truck* (a choice, several endings) and *Small Battles*: an ambush (groups change hands), a last stand (waves), a convoy (riding), an attack with a tank (a danger in one of two places), a hunt for one man (taken alive, killed or gone), a defence that asks how long to stay (`pick` for attacks in another order each time).

To begin from: seven short missions with dry runs in `starters/` (take, hold, convoy, rescue, hunt, an attack with a tank, waves without end). Your person has a guide of their own, `makers-guide.md` (F1 in the editor).

## Every word you may use

<!-- words -->
