# Write a scenario for The Scenario Box: guide for AI assistants

You are an AI assistant, and somebody wants a scenario or a campaign for the game Defilade. You write text files, a checker tells you what is wrong with them, and a dry run plays the story without the game. Everything you need is on this page. People can use it just as well.

**If the mission is open in the editor and you have the tools `look`, `change` and `try`,** use them instead of files and commands. They know the map, so what is said here about not seeing it doesn't hold then. This page still tells you what a mission can hold.

**The state of things:** the format isn't final before the first release. Tell your person that a mission which passes every check here still has to be tried in the game, because you can't see the map or judge a fight.

- [What a scenario is](#what-a-scenario-is)
- [How to work](#how-to-work)
- [A whole mission to copy](#a-whole-mission-to-copy)
- [The files](#the-files)
- [Events: when and do](#events-when-and-do)
- [Goals and endings](#goals-and-endings)
- [People and talks](#people-and-talks)
- [Groups, orders and who leads them](#groups-orders-and-who-leads-them)
- [Places and the map](#places-and-the-map)
- [Dry runs](#dry-runs)
- [Chapters, own steps, briefings and campaigns](#chapters-own-steps-briefings-and-campaigns)
- [Every entry a file may have](#every-entry-a-file-may-have)
- [What makes a good mission](#what-makes-a-good-mission)
- [Mistakes that are easy to make](#mistakes-that-are-easy-to-make)
- [Before you hand it over](#before-you-hand-it-over)
- [Every word you may use](#every-word-you-may-use)

## What a scenario is

A battle with a story: who stands where, what happens when, who says what, and how it can end. It is **data, never code**. You can't write scripts, formulas or new kinds of steps. If a wish can't be said with [the words at the end](#every-word-you-may-use), tell your person so and offer the nearest thing that can. Never invent a word.

The soldiers think for themselves. They look for cover, shoot, retreat and die on their own, and no battle goes the same way twice. You decide the plan, not the footsteps. So write events that react to what happened, not to the second in which you hope it will happen.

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
6. **Read the story aloud** as the dry run lists it. Does it still make sense if a fight took much longer, or a speaker is dead?
7. **Hand it over** with [the list of what only a person can check](#before-you-hand-it-over).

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
  "map": { "code": "NOT-CHOSEN-YET", "game": "0.1.261" },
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
- **Names** are small letters, digits and `_`, and begin with a letter. A group, a side and a seat can't share one.
- **Texts** are written `"@well.title"` and looked up in `text/en.json`. Put every word there, so that the mission can be translated.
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
- **Two different waits.** `"stays_true": "0:30"` beside `when`: the condition must hold that long without a break ("the enemy has held the farm for 30 seconds"). The step `wait`: it has happened, now give it a moment.
- **There is no "if" in a list of steps.** Where the story splits, write one event for each way.
- **`send` waits** until the group is on the field and has its first order. So an order right after `send` replaces that first order. Sending a group twice does nothing, and neither does an order for a group that isn't on the field.
- **An event can repeat:** `"repeat": { "most": 3, "rest": "1:30" }` beside `when`. `rest` is needed, `most` isn't.
- **When two events become true in the same moment,** the one that stands first in the file runs first. Don't build on it. Give the later one a `stays_true`.
- **Several events may run at the same time.** They don't know of each other. To make one wait for another, use `{ "after": "0:30", "since": "surprise" }`, a goal, or a switch in `values`.
- **`started` stays true** after the goal is done. For "open and not done yet", write `{ "all": [{ "started": "x" }, { "not": { "done": "x" } }] }`.
- **Nothing is true of a group that hasn't been sent yet:** not `gone`, not `half`.

Switches and numbers for what the mission has to remember:

```json
"values": {
  "alarm": { "type": "switch", "start": false },
  "waves": { "type": "number", "start": 0, "least": 0, "most": 5 }
}
```

Set them with `{ "set": "alarm", "to": true }` and `{ "add": "waves", "by": 1 }`, read them with `{ "value": "alarm" }` and `{ "value": "waves", "at_least": 2 }`.

### Choosing, repeating and counting

```json
{ "if": { "alive": "guards" }, "then": [ { "order": "guards", "do": "hold", "place": "mill" } ], "else": [ { "set": "alarm", "to": true } ] },
{ "repeat": [ { "fire": "mill" }, { "wait": "=30 + 10 * round" } ], "times": 3, "as": "round" },
{ "each": ["guards", "reserve"], "as": "g", "do": [ { "order": "$g", "do": "withdraw", "place": "ridge" } ] },
{ "let": "left", "to": "=men(\"guards\") + men(\"reserve\")" },
{ "if": { "is": "=left < 10" }, "then": [ { "return": true } ] }
```

- `if` asks once. To wait for something, use `wait_until`, or a second event with its own `when`. An event is nearly always better than a `while`.
- What `as` and `let` name is written `$round` by itself and `round` in a sum. It is known only in the same list of steps, after it, and in the lists inside. It can't be changed, and no other event sees it. For that, use `values`.
- A sum is a text that begins with `=`. A number by itself is neither true nor false: write `waves > 0`, not `waves`.
- Lists of steps go up to 8 deep.

## Goals and endings

A goal is what the player sees in the list. It opens at the start, after another goal (`"after": "take_well"`), or, with `"waits": true`, when an event starts it. `"optional": true` makes it a bonus. A `story` goal is decided only by your steps `finish` and `fail`. Those two work on every goal, but `start` it first, or the player is told about a goal they never saw.

**`reach` without a `group` counts anyone on the players' side**, also people who are already there. In a rescue, name the group that has to come.

There are two ways to end. Choose one:

| `ends_by` | Ends when | Good for |
| --- | --- | --- |
| `"goals"`, also when you leave it out | All goals that aren't optional are done: `won`. One of them failed: `lost`. An `end` step ends it earlier | Simple missions |
| `"events"` | Only an `end` step ends it | Several endings, a last talk before the end |

A mission is also `lost`, about 10 seconds later, when the player has nobody left to lead and nobody is still to come. Groups that the story or the AI leads don't count, **unless an event that hasn't run yet could still hand them to the player.** An event that waits for something that can't happen any more doesn't count, such as "we found them" when the squad that had to find them is dead. An event that only waits for time does. To end sooner, or with words of your own, write an event for it, such as `{ "all": [{ "gone": "squad" }, { "gone": "carrier" }] }`, and end it there. If the trucks may drive home alone, turn the rule off with `"wiped_out": "goes_on"`.

Endings of your own:

```json
"endings": { "at_a_price": { "result": "won", "title": "@end.price.title", "text": "@end.price" } }
```

`result` is `won` or `lost`; there is nothing in between, so let the text say how bitter it was. One ending has one text: for another text, declare another ending.

Then `{ "end": "at_a_price" }`. For `won` and `lost`, say why: `{ "end": "lost", "why": "@end.farm_lost" }`.

## People and talks

People are in `pack.json`. Set `"soldier": true` for someone who is on the field, and put them into a group with `"people": ["imre"]`. **Anyone on the field can die**, so say in `if_dead` who takes over their lines: another person, `"nobody"` (the line is left out) or `"protected"` (they can't die; use it rarely).

**The other person says the very same words.** "I told her you'd come" turns into nonsense when she is the one who says it. In lines of someone who can die, avoid "I" with a story behind it, and in all lines be careful with names of people who may be dead by then.

A named person is one of the men in their group's units, the first name the first man. A group needs at least as many men as it has names. To choose what someone carries, or to make them tougher, give them a group with a [unit type of your own](#your-own-unit-types).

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
| `frozen` | Stands still and doesn't react |

- **One seat may have several groups.** A group with a seat may start with another owner and come to the player later: `"seat": "leader", "owner": "story"`, then `{ "owner": "stranded", "to": "player" }`. That is how people are rescued and ambushes are sprung. A group without a seat can't be handed to a player.
- **Reinforcements** have `"waits": true`, and an event sends them. Place them out of sight and at least 250 metres away.
- **Hand an attack over to the AI** when it has reached the fight: `{ "owner": "riders", "to": "ai", "place": "well" }`. It fights better than fixed orders. Keep `story` for marches, convoys and scenes.
- **A new order replaces the old one.** An order step doesn't hold up the next step unless it has `"and_wait": true`.
- **Riding:** `"rides": "carrier"` puts a group into the vehicle group `carrier` at the start. Order the vehicles to move, later order the men to `unload`.
  Nothing tells you whether a group is aboard. Ask where it is. A player gets their men into vehicles with the game's own controls.
- **Vehicles have crews,** and the crew counts as men. A group with nothing but vehicles is counted in vehicles, for `gone`, `half`, `share` and `kill`. In a mixed group, men and crews are counted. So keep vehicles in a group of their own, and ask with `vehicles`: `{ "vehicles": "trucks", "at_least": 3 }`.
- **There are no broken, burning or empty vehicles.** For a truck that has broken down, take a `truck` that is `frozen`, let somebody say so, and put its people beside it.

**How many?** Every man costs computing time. Under 150 in total is comfortable for most missions, and 300 is a lot. These are guesses until they have been measured.

### Your own unit types

When the units in the list don't fit, make one from them. Write only what differs:

```json
"unit_types": {
  "guard": { "from": "rifles", "name": "@unit.guard", "men": ["gunner", "medic", "rifleman", "rifleman"], "skill": "seasoned" },
  "riker": { "from": "guard", "name": "@unit.riker", "men": ["rifleman"], "skill": "elite", "health": 200 }
}
```

They go into `pack.json` (for every mission) or into one scenario, and are used like any other: `"units": ["guard", "guard:6"]`. `from` can also be another type of yours.

- **100 is the normal unit** for everything in percent, also when `from` is a type with other values.
- **Change little.** 120 to 150 percent is felt. At 250 percent a man seems broken.
- **Make it seen.** The player can't read these numbers. Give a stronger unit its own `uniform` or `mark`, and let somebody say it: "Those aren't conscripts."
- A higher `skill` already means better shooting, sight and reactions. Try it before single values.
- You can't invent weapons, vehicles or models. If your person asks for one, say so and offer the nearest.

Every field is in [Unit types](#unit-types).

## Places and the map

A place is a point with a radius, `{ "at": [0, 0], "radius": 40 }`, or a path, `{ "path": [[-400, 0], [-140, 0]] }`. Numbers are metres.

**You can't see the map.** Never make up a map code, a village name or where a house stands. Ask your person for the map's code and for the spots that matter. If they haven't chosen one, write `NOT-CHOSEN-YET`, put the places at sensible distances, and say in a `note` what kind of map it needs: "a farm in the middle, open ground to the east, a road to the south". They move the places later.

`x` grows to the east and `z` to the south, from the middle of the map. A map whose code begins like `W2-` reaches 726 metres in each direction, with a 1 it is 560, with a 3 it is 1118.

**You can add things to the map** when your person asks for them. The kinds and their sizes are under "Things on the map" in the lists below:

```json
"map": {
  "code": "NOT-CHOSEN-YET",
  "works": {
    "north_trench": { "kind": "trench", "side": "west", "points": [[-40, 0], [0, 5], [42, 3]], "facing": 0 },
    "mg_left": { "kind": "gun_nest", "side": "west", "at": [-20, 8], "facing": 0 }
  },
  "buildings": { "shed": { "kind": "barn", "at": [60, 40], "size": [12, 7.5], "facing": 180 } }
}
```

- `facing` is where the enemy is, in degrees clockwise from north: 90 is east, 180 is south. Buildings stand only at 0, 90, 180 or 270, and theirs is the side with the door.
- `damage` from 0 to 100 is for blocks of flats. Other buildings have 0, or 100 for collapsed.
- `country` replaces the map's own towns, roads, rivers, woods, plateaus or starting places, a whole kind at a time. Leave it out unless your person wants to draw the land.
- The checker finds what stands in each other's way. It can't know the houses and roads that the map has by itself, so say that your person has to look at the spots in the editor or the game.
- `box.gd -- map <pack folder>` tells in words what is on the map.
- This part is new, and nobody has tried it in the game.

Distances to plan with: men need very roughly a minute for 150 metres when nobody shoots (a guess, so give them more). Nobody has measured vehicles yet. Give them half the time of men on a road, and not less. A radius of 30 to 60 metres suits a farm or a crossroads. Below 15, men may never quite stand inside.

## Dry runs

A dry run plays your events without a battle. Groups do what they are ordered, evenly along their way in the time you give as `travel`, and nobody fights. **You say who dies and when.** It finds stories that get stuck, not fights that are unfair.

These go into the list `then`:

- `{ "at": "4:00", "kill": "guards" }` removes a group. With `"leave": 5`, five are left.
- `{ "at": "5:00", "die": "imre" }` is for one person.
- `{ "at": "3:00", "put": "squad", "place": "well" }` moves a group into a place at once. Groups that ride in a vehicle come along with it, but killing the vehicle doesn't kill them. The player's groups don't move by themselves, so `put` them where the player would go.

Beside `then`:

- `answers` has the name of the talk and the number of the answer, from 1: `"answers": { "found_them": 2 }`. Without it, nobody answers.
- `expect` says what must come true: `ending`; `ran` and `never`, lists of events; `done` and `failed`, lists of goals; `within`, the time by which it is over. (The step `expect` is something else: it is for tests in the game.)

Write at least these: the player does well, each ending, each answer, nobody answers, an important speaker dies early, and **the player does nothing at all**. The last one must still come to an end.

## Chapters, own steps, briefings and campaigns

A first mission needs none of these. They can be written and checked. Ask your person whether their version of the Box already plays them.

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

What is in `remember` is used in the missions like something in `values`. `to` is a mission, `"retry"` or `"end"`. Say where every way leads after `won` and after `lost`. `if_dead` is `gone`, `wounded` or `replaced`.

## Every entry a file may have

The checker mentions entries it doesn't know. All of these are in a scenario, at the top level:

| Entry | What is in it |
| --- | --- |
| `format`, `version`, `title`, `about`, `minutes` | `format` is 1. `version` is in quotes |
| `tried_with` | Numbers of players it was really played with, such as `[1, 2]`. Empty until then |
| `needs` | `["fog"]` or `["bases"]`, if it can't do without |
| `map` | `code`, `game`, and perhaps `works`, `buildings`, `craters`, `changes`, `country`, see [Places and the map](#places-and-the-map) |
| `ends_by`, `wiped_out` | See [Goals and endings](#goals-and-endings) |
| `stages`, `briefing` | Lists, see above |

These hold named entries, each with:

| In | An entry may have |
| --- | --- |
| `sides` | `led_by`, `name` |
| `seats` | `side`, `name`, `if_empty` |
| `places` | `at` and `radius`, or `path`; `name` |
| `groups` | `side`, `units`, `at`, `people`, `seat`, `owner`, `order`, `waits`, `rides`, `name` |
| `values` | `type` (`switch`, `number` or `word`), `start`, `least`, `most`, `of` (the words a `word` can be) |
| `goals` | `do`, `text`, `optional`, `after`, `waits`, `heard_by`, and what its kind needs |
| `talks` | `kind`, `heard_by`, `lines`, `then_ask` |
| `events` | `when`, `do`, `stays_true`, `repeat`, `stage`, `off` (starts turned off) |
| `endings` | `result`, `title`, `text` |
| `own_steps` | `blanks`, `do` |
| `unit_types` | `from`, `name`, `about`, and what differs, see [Unit types](#unit-types). Also in `pack.json`, for all missions |
| `people` | `name`, `side`, `soldier`, `if_dead`, `voice`, `picture`. Also in `pack.json`, for all missions |

- A line in a talk has `who`, `say`, `by`, and perhaps `look` (a place) and `voice` (such as `"media/riders_1.ogg"`).
- `share` is `"any"`, `"half"` or `"all"`.
- `heard_by` is a side or a seat. Without it, a goal is for the players' side and a talk for everybody.

## What makes a good mission

- **Something to do within the first minute.** Set the scene in two to five short lines, then let them play.
- **One surprise that was hinted at before.** In *The Last Truck*, a doctor mentions that Column Two's survivors came in overnight. Later Column Two calls on the radio. Who listened, knows.
- **A choice where both answers are right.** Something is won and something lost either way, and the ending shows it. "Good or evil" isn't a choice.
- **Quiet between fights.** A minute or two to move men and hear people talk.
- **Lines of one or two short sentences.** Nobody reads a paragraph under fire. Aim for under 120 letters. Say things once.
- **People want something.** A doctor who wants three minutes is better than a doctor who gives you facts. Give each a way of speaking.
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
7. **Speech during chaos.** Three `story` talks set off at once are said one after the other and lag behind the battle. Use `battle` for warnings.
8. **Exact seconds.** A walk that takes 60 seconds in your head may take three minutes under fire.
9. **A bare number for a time:** `"wait": 40` is wrong, `"wait": "0:40"` is right.

## Before you hand it over

Tell your person honestly what you did and didn't check:

- The checker's result, and the dry runs with their endings.
- What nobody has tried yet: the fights, the difficulty, how long it really takes, and whether the places fit the map.
- What they should look at in the game: does every group stand somewhere sensible, can the player reach every goal, is each attack too weak or too strong, are the lines readable while fighting?
- `tried_with` stays empty until people have played it. Then it lists with how many players.

Longer examples are in `examples/`: *The Last Truck* (a choice and several endings), and in *Small Battles* an ambush (groups change hands), a last stand (waves and an optional goal) and a convoy (vehicles, riding, two ways to win).

## Every word you may use

<!-- words: made by dev/assistant_guide.py from format/words.json, don't change it here -->
A `?` marks what can be left out.

### Conditions

Used in `when`, `wait_until`, `if`, `while` and `expect`.

| Word | Meaning | Also in it | Example |
| --- | --- | --- | --- |
| `after` | This much battle time has passed since the start, or since an event last ran. With `since`, it isn't true as long as that event has never run. | `since`? | `{"after": "0:30", "since": "ambush"}` |
| `enters` | Men of a group or side are in the place, or this person is. One man is enough unless `share` or `at_least` asks for more. `share` is of those still left. Not true for a group that isn't on the field. | `who`, `share`?, `at_least`? | `{"enters": "bridge", "who": "column", "share": "half"}` |
| `holds` | This side has men in the place and no other side does. | `side` | `{"holds": "bridge", "side": "west"}` |
| `gone` | The group was on the field and has nobody left who can fight. Not true for a group that hasn't been sent yet, or that was removed. |  | `{"gone": "guards"}` |
| `half` | Half of the group or less is left, compared with what it had at the start. Stays true when it is gone. Not true for a group that isn't on the field. |  | `{"half": "column"}` |
| `alive` | The group is on the field and has somebody left. |  | `{"alive": "column"}` |
| `men` | The group is on the field and has this many men who can fight. | `at_least`?, `at_most`? | `{"men": "platoon", "at_most": 6}` |
| `vehicles` | The group is on the field and has this many vehicles that work. | `at_least`?, `at_most`? | `{"vehicles": "trucks", "at_least": 3}` |
| `dead` | This person has died. Somebody who lies wounded isn't dead yet. |  | `{"dead": "orlov"}` |
| `arrived` | The group has carried out the last order it got: it is there, or it has taken the place. A new order makes it untrue until that one is done. |  | `{"arrived": "column"}` |
| `gave_up` | The group couldn't carry out the last order it got, because it found no way. |  | `{"gave_up": "column"}` |
| `started` | The goal was opened. Stays true after it is done or has failed. |  | `{"started": "hold_bridge"}` |
| `done` | The goal is done. |  | `{"done": "take_bridge"}` |
| `failed` | The goal has failed. |  | `{"failed": "save_orlov"}` |
| `said` | The talk is over, with the answer to its question. Which answer it was stands in the switches that the choices set. |  | `{"said": "bridge_taken"}` |
| `value` | A switch is on, or a number or word is what you ask for. | `equals`?, `at_least`?, `at_most`? | `{"value": "waves", "at_least": 2}` |
| `chance` | True this many times out of a hundred. The dice are thrown once for each run of the event. |  | `{"chance": 30}` |
| `all` | Every one of these is true. |  | `{"all": [{"gone": "guards"}, {"after": "2:00"}]}` |
| `any` | At least one of these is true. |  | `{"any": [{"gone": "guards"}, {"after": "2:00"}]}` |
| `not` | This isn't true. |  | `{"not": {"gone": "platoon"}}` |
| `is` | A sum or comparison comes true, or a step before gave a result. For what can stand in it, see Sums. 0, `false` and an empty result count as no. |  | `{"is": "=men(\"platoon\") > waves + 1"}` |

### Steps

Used in `do`, one after the other. `"meanwhile": true` lets the next step begin without waiting for this one.

| Word | Meaning | Also in it | Example |
| --- | --- | --- | --- |
| `wait` | Waits before the next step. With `up_to`, a random time between the two. | `up_to`? | `{"wait": "0:05", "up_to": "0:10"}` |
| `wait_until` | Waits until this is true, or until `give_up` has passed. If it is true already, the next step begins at once. | `give_up`? | `{"wait_until": {"gone": "guards"}, "give_up": "2:00"}` |
| `talk` | People speak. The next step waits until they are finished, and until a question at the end is answered. |  | `{"talk": "bridge_taken"}` |
| `card` | A title across the screen, for 5 seconds unless you say otherwise. | `sub`?, `for`? | `{"card": "@bridge.title", "sub": "@bridge.time"}` |
| `mark` | Words on the map, at a place. They stay. Only the players see them. | `place`, `ink`? | `{"mark": "@mark.column", "place": "ridge", "ink": "red"}` |
| `look` | A marker, and a key to look there. The camera stays with the player. | `text`? | `{"look": "ridge"}` |
| `send` | A group that waits comes onto the field, and its first order begins. The next step waits until it is there. Sending it twice does nothing. | `by`? | `{"send": "column"}` |
| `order` | Gives an order, which replaces the one before. The next step begins at once, unless `and_wait` is true: then it waits until the order is done or has failed. A group that isn't on the field, or that a player or the AI leads, doesn't follow it. | `do`, `place`?, `along`?, `vehicle`?, `forced`?, `spread`?, `and_wait`?, `give_up`? | `{"order": "column", "do": "attack", "place": "bridge"}` |
| `owner` | Hands the group to the story, the AI, its player, or freezes it. Does nothing if it isn't on the field. | `to`, `place`? | `{"owner": "column", "to": "ai", "place": "bridge"}` |
| `remove` | Takes the group off the field. Nobody counts as dead, and it doesn't count as `gone`. |  | `{"remove": "column"}` |
| `explode` | One explosion. | `size`? | `{"explode": "bridge", "size": "large"}` |
| `fire` | Artillery on the place. It hits everybody there, whatever their side. | `size`?, `for`? | `{"fire": "bridge", "for": "0:30"}` |
| `smoke` | Smoke on the place. Soldiers don't see through it. | `for`? | `{"smoke": "ridge"}` |
| `start` | Opens a goal that waits. Does nothing if it is open already. |  | `{"start": "hold_bridge"}` |
| `finish` | The goal is done. Does nothing if it is done or has failed already. |  | `{"finish": "warn_hale"}` |
| `fail` | The goal has failed. Does nothing if it is done or has failed already. |  | `{"fail": "warn_hale"}` |
| `set` | Set a switch, number or word. | `to` | `{"set": "alarm", "to": true}` |
| `add` | Add to a number. It stays within its limits. | `by` | `{"add": "waves", "by": 1}` |
| `event` | Turns another event on or off. One that is under way goes on. | `on` | `{"event": "pressure", "on": false}` |
| `stage` | Goes to another stage. Events of the old one stop listening; steps that are under way go on. |  | `{"stage": "attack"}` |
| `use` | Runs one of your own steps, with its blanks filled in. The next step waits until it is through. |  | `{"use": "fall_back", "who": "column", "to": "ridge"}` |
| `expect` | Only counts in a test: passes if this becomes true in time. It changes nothing in the battle. | `within`? | `{"expect": {"alive": "column"}, "within": "0:20"}` |
| `end` | The battle is over. | `why`? | `{"end": "won_at_a_price", "why": "@end.price"}` |
| `if` | Goes one way or the other, once, now. It doesn't wait. | `then`, `else`? | `{"if": {"alive": "lookout"}, "then": [{"set": "alarm", "to": true}], "else": [{"wait": "0:30"}]}` |
| `repeat` | Does these steps this many times. With `as`, the steps can use the number of the round, from 1. | `times`, `as`? | `{"repeat": [{"add": "waves", "by": 1}, {"wait": "1:00"}], "times": 5}` |
| `each` | Does these steps for each group in turn. | `as`, `do` | `{"each": ["guards", "reserve"], "as": "g", "do": [{"order": "$g", "do": "withdraw", "place": "forest_road"}]}` |
| `while` | Does these steps again and again as long as this is true. It rests at least a quarter of a second between two rounds, and ends after 1,000. | `do` | `{"while": {"alive": "guards"}, "do": [{"fire": "bridge"}, {"wait": "1:00"}]}` |
| `let` | Notes a result for the steps after it. It can't be changed later, and other events don't see it. | `to` | `{"let": "left", "to": "=3 - lost_posts"}` |
| `return` | Leaves this event or own step. No step stands after it. |  | `{"return": true}` |
| `break` | Leaves the nearest `repeat`, `each` or `while`. No step stands after it. |  | `{"break": true}` |
| `aside` | Steps that are set aside. They never run. |  | `{"aside": [{"smoke": "ridge"}]}` |

### Goals

The `do` of a goal.

| Word | Meaning | Also in it |
| --- | --- | --- |
| `take` | The players' side holds the place. | `place` |
| `hold` | The players' side holds the place for this long. The time stops while an enemy is in it, and it fails if, after they held it once, only enemies are there for 30 seconds. | `place`, `for` |
| `reach` | The group, or anyone of the players' side, is in the place. | `place`, `group`?, `share`? |
| `destroy` | The group is gone. | `group` |
| `survive` | This much time passes with someone of the players' side alive. | `for` |
| `keep_alive` | Done when the battle ends and they are alive. Fails when they die. | `person`?, `group`? |
| `story` | Only `finish` and `fail` decide. |  |

### Orders

The `do` of an order.

| Word | Meaning | Needs |
| --- | --- | --- |
| `move` | Go to the place, or along a path to its end. With `forced` they don't stop to fight. | `place` or `along` |
| `attack` | Take the place. Done when they are there and no enemy is. | `place` |
| `hold` | Stay in the place and fight from it. `spread` is how far they may go, in metres. | `place` |
| `withdraw` | Get back to the place and avoid fighting. | `place` or `along` |
| `ride` | Climb aboard. `vehicle` is a group with room for them. Then order that group to move. | `vehicle` |
| `unload` | Climb out where they are. |  |

### Sums

A text that begins with `=` can stand wherever a number, a time or true/false is expected. In the script it is written without quotes and `=`.

| In a sum | Meaning |
| --- | --- |
| `1.5` | Numbers, texts in quotes, `true` and `false`. |
| `waves` | The name of a value. A result of a step or a counter as well, without `$`. |
| `+ - * / %` | Dividing by zero gives 0. |
| `== ~= < <= > >=` | Comparing. `~=` is "not the same". |
| `and or not` | Joining. |
| `men("platoon")` | How many men the group has. 0 if it isn't on the field. |
| `vehicles("trucks")` | How many vehicles. |
| `math.min(a, b)` | The smaller one. |
| `math.max(a, b)` | The bigger one. |
| `math.floor(a)` | Rounded down. |
| `math.abs(a)` | Without a minus. |
| `math.random(1, 6)` | By chance, a whole number from the first to the second. |

### Units

`"rifles"` is a whole one, `"rifles:6"` is one with exactly 6 men. How many men a whole one has may differ in the game.

| Word | Meaning |
| --- | --- |
| `rifles` | Rifle squad |
| `mg` | Machine gun team |
| `at` | Anti-tank team |
| `recon` | Scouts |
| `engineers` | Engineers |
| `mortar` | Mortar team |
| `snipers` | Sniper team |
| `medic` | Medic |
| `truck` | Truck |
| `apc` | Armoured carrier |
| `ifv` | Infantry fighting vehicle |
| `tank` | Tank |

### Unit types

What an entry under `unit_types` may change, beside `from`, `name` and `about`. How they work is in [Your own unit types](#your-own-unit-types). In percent, 100 is the normal unit.

| Field | Meaning | For | It can be |
| --- | --- | --- | --- |
| `health` | How much it takes. More doesn't stop a shot that destroys a vehicle at once | men and vehicles | 25 to 250 percent |
| `speed` | How fast it moves | men and vehicles | 50 to 150 percent |
| `skill` | How experienced the men or the crew are | men and vehicles | a skill |
| `special` | Special forces: as skilled as anybody can be, and with more equipment. `skill` then does nothing | men | true or false |
| `men` | Who is in it, from the first to the last | men | a list of roles, 1 to 12 men |
| `uniform` | Which of the side's uniforms everybody wears | men | 1 to 5 |
| `mark` | The sign on the map | men | a mark |
| `sight` | How far they see | men | 25 to 200 percent |
| `accuracy` | How closely they shoot | men | 50 to 400 percent |
| `fire_rate` | How fast they shoot | men | 40 to 250 percent |
| `damage` | How much their bullets do | men | 25 to 300 percent |
| `reaction` | How quickly they react | men | 25 to 400 percent |
| `nerve` | How well they bear being shot at | men | 50 to 300 percent |
| `aggression` | How eager they are to attack | men | 0 to 200 percent |
| `discipline` | How well they hold their fire and their place | men | 0 to 200 percent |
| `magazines` | Spare magazines for each man | men | 0 to 40 |
| `grenades` | Hand grenades for each man | men | 0 to 12 |
| `smokes` | Smoke grenades for each man | men | 0 to 6 |
| `rockets` | Rockets for each man with a launcher | men | 1 to 12 |
| `model` | Which vehicle it is, for either side | vehicles | a vehicle |

- **Roles:** `rifleman`: Rifleman. `gunner`: Machine gunner. `marksman`: Marksman. `medic`: Medic. `support`: Support. `rocket`: Man with an anti-tank rocket launcher. `anti_air`: Man with an anti-aircraft launcher. `engineer`: Engineer. `drone`: Drone operator. `mortar`: Mortar, two men. `missile`: Anti-tank missile, two men. `sniper`: Sniper and spotter, two men.
- **Skills,** from the lowest: `green`: As new men are. `trained`: Knows the basics. `seasoned`: Has been in several fights. `veteran`: Has seen nearly everything. `elite`: The highest.
- **Marks:** `rifles`, `mg`, `at`, `recon`, `engineers`, `mortar`, `snipers`, `anti_air`, `missile`, `support`.
- **Vehicles:** `maxxpro` (from `truck`), `kozak` (from `truck`), `stryker` (from `apc`), `bradley` (from `ifv`), `bmp` (from `ifv`), `leopard` (from `tank`), `t90` (from `tank`).

### Things on the map

How they work is in [Places and the map](#places-and-the-map). Metres, and degrees clockwise from north.

| Part of `map` | `kind` | Meaning | In it |
| --- | --- | --- | --- |
| `works` | `trench` | Fire trench | `points`, `side`? (a side), `facing`? (0 to 359), `shape`? (`"as_drawn"` or `"zigzag"` or `"bays"`) |
| `works` | `comm_trench` | Communication trench | `points`, `side`? (a side), `facing`? (0 to 359), `shape`? (`"as_drawn"` or `"zigzag"` or `"bays"`) |
| `works` | `sap` | Sap | `points`, `side`? (a side) |
| `works` | `ditch` | Anti-tank ditch | `points`, `side`? (a side) |
| `works` | `wire` | Barbed wire | `points`, `side`? (a side) |
| `works` | `mines` | Minefield | `points`, `side` (a side), `rows`? (1 to 5), `facing`? (0 to 359) |
| `works` | `tank_traps` | Tank traps | `points`, `side`? (a side) |
| `works` | `wall` | Concrete wall | `points`, `side`? (a side) |
| `works` | `net` | Camouflage net | `points`, `side`? (a side) |
| `works` | `foxhole` | Foxhole | `at`, `side`? (a side), `facing`? (0 to 359) |
| `works` | `dugout` | Dugout | `at`, `side`? (a side), `facing`? (0 to 359) |
| `works` | `gun_nest` | Gun nest | `at`, `side` (a side), `facing`? (0 to 359) |
| `works` | `sandbags` | Sandbags | `at`, `side`? (a side) |
| `buildings` | `house` | House | `at`, `size` ([front, depth], 6 x 6.5 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (1 to 2), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `farm` | Farmhouse | `at`, `size` ([front, depth], 9 x 8 to 12 x 11 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `barn` | Barn | `at`, `size` ([front, depth], 11 x 7 to 13 x 8 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `church` | Church | `at`, `size` ([front, depth], 10 x 9 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `block` | Block of flats | `at`, `sections` (1 to 8), `facing`? (0, 90, 180 or 270), `floors`? (2 to 12), `seed`? (1 to 2147483647), `damage`? (0 to 100) |
| `changes` |  | Change to a building | `at`, `damage` (0 to 100) |
| `craters` |  | Crater | `at`, `radius` (1 to 12) |
| `country.starts` |  | Starting place | `at`, `side`? (a side) |
| `country.towns` | `town` | Town | `at`, `radius` (40 to 90), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `city` | City | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `industry` | Industrial town | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.roads` |  | Road | `points` |
| `country.rivers` |  | River | `points`, `width` (12 to 26) |
| `country.woods` |  | Wood | `outline`, `density`? (20 to 100) |
| `country.plateaus` |  | Plateau | `outline`, `level` (1 to 2), `ramps`? (list of `{ "at": [x, z], "width": 14 }`, 8 to 40 m wide) |

### Short lists

- **Owner of a group:** `story`: Does what the events order, and defends itself. `ai`: The game's AI leads it. `player`: The player whose seat it has. `frozen`: Doesn't move or react.
- **Who leads a side, `led_by`:** `players`: People, by seat. `story`: The events. `ai`: The game's AI leads every group without another owner.
- **What a scenario `needs`:** `bases`: Bases and buying. `fog`: Fog of war.
- **Sizes:** small, medium, large. **Inks:** blue, red, black.

### Limits

A scenario from a stranger mustn't freeze the game, so there are upper limits.

| What | At most |
| --- | --- |
| file kb | 2048 |
| text letters | 600 |
| name letters | 48 |
| groups | 200 |
| units in group | 40 |
| men | 600 |
| places | 300 |
| path points | 100 |
| events | 1000 |
| steps in list | 200 |
| talks | 500 |
| lines in talk | 100 |
| choices | 4 |
| own step depth | 8 |
| condition depth | 12 |
| values | 300 |
| goals | 60 |
| steps in moment | 500 |
| events in moment | 256 |
| waiting | 256 |
| works | 500 |
| buildings | 200 |
| changes | 200 |
| craters | 500 |
| line points | 64 |
| line metres | 1000 |
| map points | 16000 |
| towns | 25 |
| roads | 80 |
| rivers | 4 |
| woods | 500 |
| plateaus | 24 |
| pieces | 100 |
| step depth | 8 |
| times | 100 |
| while rounds | 1000 |
| groups in list | 40 |
| watched groups | 60 |
| sum letters | 1000 |
| people on field | 40 |
| posts | 20 |
| people in post | 6 |
| desk positions | 2000 |
| unit types | 60 |
| men in type | 12 |
<!-- /words -->
