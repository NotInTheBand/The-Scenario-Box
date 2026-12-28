<!-- Made by dev/assistant_guide.py from dev/guide.md and format/words.json. Don't change it here. -->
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
- [Who notices what, and what they do then](#who-notices-what-and-what-they-do-then)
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

1. **Ask your person** what they have in mind, if they haven't said it: attack, defence, ambush, rescue, something else? How long? Serious or light? On which map? Don't ask more than you need. Suggest something.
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

**Units go somewhere when another unit notices an enemy.**

```lua
event("lookout_sees_them", {
  when = notices("lookout", "west"),
  run = function(e)
    order("patrol", "move", "mill")
  end,
})
```

**Something happens when a commander dies.**

```lua
event("riker_is_dead", {
  when = dead("riker"),
  run = function(e)
    talk("riker_down")
    wait(10, 20)
    order("reserve", "attack", "bridge")
  end,
})
```

**A noise makes them look, a clear sight raises the alarm. `e.seen_at` is where they noticed something.**

```lua
event("something_out_there", {
  when = notices("guards", "west", { how = "heard" }) and not alarm,
  again = { most = 3, rest = 60 },
  run = function(e)
    order("guards", "search", e.seen_at, { and_wait = true, give_up = 90 })
    if not alarm and not notices("guards", "west") then
      resume("guards")
    end
  end,
})

event("they_are_sure", {
  when = notices("guards", "west") >= 3,
  stays_true = 2,
  run = function(e)
    alarm = true
  end,
})
```

**Warning the others takes a moment, so a quick player can prevent it.**

```lua
event("the_lookout_calls", {
  when = notices("lookout", "west"),
  run = function(e)
    wait(4)
    if alive("lookout") then
      warn({ "guards", "reserve" }, e.seen)
      talk("contact")
      alarm = true
    end
  end,
})
```

**An own step with blanks, used for two groups.**

```lua
---@param who group
---@param to place
function pull_back(who, to)
  smoke(to)
  order(who, "withdraw", to)
  wait_until(arrived(who) or gone(who), { give_up = 120 })
  order(who, "hold", to)
end

event("first_line_breaks", {
  when = half("first_line"),
  run = function(e)
    pull_back("first_line", "second_trench")
  end,
})

event("second_line_breaks", {
  when = half("second_line"),
  run = function(e)
    pull_back("second_line", "command_post")
  end,
})
```

**A counter-attack by whoever is nearest and still able. `riker_spot` is a place around him, `{ "around": "riker", "radius": 30 }`, and stays where he fell. His own guards aren't in the list, because they are there already.**

```lua
event("they_strike_back", {
  when = dead("riker"),
  run = function(e)
    local helper = nearest({ "patrol", "reserve" }, "riker_spot", { at_least = 6, calm = true })
    if helper then
      order(helper, "attack", "riker_spot")
    else
      talk("nobody_left")
    end
  end,
})
```

**Waves with a pause that grows. Names are written out in a list, never put together.**

```lua
wave = number(0, { least = 0, most = 3 })

event("waves", {
  when = after(180),
  run = function(e)
    for _, group in ipairs({ "wave_1", "wave_2", "wave_3" }) do
      wave = wave + 1
      send(group)
      wait_until(half(group), { give_up = 240 })
      wait(30 + 10 * wave)
    end
  end,
})
```

**The deputy takes over after a while. If nobody is left, everybody leaves.**

```lua
event("voss_takes_over", {
  when = held("east_command", "voss"),
  run = function(e)
    talk("voss_leads")
    owner("reserve", "ai", "bridge")
  end,
})

event("nobody_leads_them", {
  when = vacant("east_command"),
  stays_true = 60,
  run = function(e)
    for _, group in ipairs(groups_of("east")) do
      order(group, "withdraw", "forest_road")
    end
  end,
})
```

**Take somebody alive: his guard is nearly gone and our men stand around him. `riker_spot` is a place with `"around": "riker"`, and stays where he fell, so ask whether he is dead. In `people` he has `"protected": "full"`, or somebody shoots him first; the wounded can't give up. If he may die in your story, leave that out and give him a `class` with more `health`.**

```lua
event("riker_is_cornered", {
  when = men("guards") <= 2 and enters("riker_spot", "west", { at_least = 4 }) and not dead("riker") and not wounded("riker"),
  stays_true = 5,
  run = function(e)
    surrender("riker")
    finish("take_riker_alive")
  end,
})
```

**Count over the whole mission, then ask the player. Each answer of the talk sets a switch.**

```lua
event("a_place_falls", {
  when = holds("bridge", "west") or holds("mill", "west") or holds("village", "west"),
  again = { most = 3, rest = 20 },
  run = function(e)
    lost_places = lost_places + 1
  end,
})

event("time_to_decide", {
  when = lost_places >= 2,
  run = function(e)
    talk("press_on_or_not")
  end,
})

event("we_go_home", {
  when = go_home,
  run = function(e)
    end_battle("won")
  end,
})
```

**Stop under fire, then go on. `trucks` is one of the scenario's `lists`, each truck in a group of its own.**

```lua
stopped = false

event("trucks_are_shot_at", {
  when = shot_at("trucks") and not stopped,
  again = { rest = 5 },
  run = function(e)
    stopped = true
    for _, truck in ipairs(groups_in("trucks")) do
      order(truck, "stop")
    end
    talk("contact")
  end,
})

event("quiet_again", {
  when = stopped and not shot_at("trucks"),
  stays_true = 20,
  again = { rest = 5 },
  run = function(e)
    stopped = false
    for _, truck in ipairs(groups_in("trucks")) do
      resume(truck)
    end
  end,
})
```

**Endless waves: one group that comes again and again, each time from another side, and more often when many play.**

```lua
wave = number(0, { least = 0, most = 99 })

event("first_raid", {
  when = after(300),
  run = function(e)
    send("wave_1")
  end,
})

event("next_raid", {
  when = gone("wave_1"),
  again = { rest = 10 },
  run = function(e)
    wave = wave + 1
    if players("west") >= 2 then
      wait(20)
    else
      wait(60)
    end
    local where = pick_place({ "forest_road", "command_post" })
    send("wave_1", { anew = true, at = where })
  end,
})
```

**Hold until the helicopters come: a countdown on the screen. Losing the first line costs a minute more.**

```lua
time_left = number(0, { least = 0, most = 900 })

event("call_them", {
  when = after(60),
  run = function(e)
    countdown("time_left", 300)
    show("time_left", "@t", { like = "time" })
  end,
})

event("delay", {
  when = gone("first_line"),
  run = function(e)
    time_left = time_left + 60
  end,
})

event("they_are_here", {
  when = ran_out("time_left"),
  run = function(e)
    hide("time_left")
    card("@t")
  end,
})
```

**The player calls for help: smoke as long as the first line lives, at most three times, and a few men more once.**

```lua
event("smoke_on_the_road", {
  when = called("@t") and alive("first_line"),
  again = { rest = 120, most = 3 },
  run = function(e)
    smoke("forest_road", 40)
  end,
})

event("fresh_men", {
  when = called("@t") and after(300),
  run = function(e)
    send("wave_1")
  end,
})
```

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

**A named commander** is a person like any other, with more said about them:

```json
"riker": { "name": "Cdr. Riker", "side": "east", "soldier": true, "skill": "veteran", "temper": "steady", "leader": true, "protected": "no", "sign": "when_noticed", "if_dead": "voss" }
```

- `talking`: How their lines are heard: noises like in an old game, recordings, or neither. Left out: as `talking` of the scenario says. One line can say something else. `voices`: The recording of a line is played. A line without one is only text. `noises`: Each line has noises, in time with its text. Recordings aren't used. `mixed`: The recording where there is one, and noises for every other line. `text`: Nothing is heard.
- `noise`: What their noises sound like. Left out: made from their short name, and unlike the others in the mission. `mumble`: Somebody talks in an ordinary voice, without words. `gruff`: The same, deep and rough. `squeak`: The same, small and quick. `whisper`: The same, only breath. `soft`: Round, soft tones. `blip`: Short, hard tones, as from an old console. `robot`: A machine that talks, all on one note. `teletype`: Keys that strike paper.
- `noise_pitch`: How high their noises are, in percent of the usual. Left out: like `noise`.
- `skill`: How well they shoot, see and keep their head. Goes before the skill of their `class`. Left out: like the others of their group. `green`: As new men are `trained`: Knows the basics `seasoned`: Has been in several fights `veteran`: Has seen nearly everything `elite`: The highest
- `temper`: What they are like in a fight. Left out: by chance. `steady`: Keeps calm under fire. `cautious`: Stays back and in cover. `bold`: Goes forward early. `jumpy`: Shoots early and ducks for long. `patient`: Waits for a good shot.
- `protected`: Whether they can be killed. `no`: Like any other soldier. `wounded_only`: Can be badly wounded, but doesn't die of it. An explosion right beside them can still kill them. `full`: Nothing hurts them.
- `leader`: Leads their squad from the start. One in each group.
- `sign`: Who sees their name above them. `own_side`: Only their own side sees it. `when_noticed`: Their own side always sees it, the enemy while they have them in sight. `always`: Everybody sees it. `never`: Nobody does.

For the player to go for him, let somebody say where he is, or mark the place. `"protected": "full"` until the last act keeps him for the finale; the step `protect` changes it.

**A post** says who takes over a command. While nobody holds it, the groups under it can stop, so that killing the commander is worth it:

```json
"posts": { "east_command": { "side": "east", "held_by": ["riker", "voss"], "takes": "0:20", "leads": ["guards"], "while_vacant": "hold" } }
```

- `held_by`: The people who can hold it, in order. The first one who can has it at the start. Nobody gets it back.
- `takes`: How long until the next one has taken over. Also how long somebody may lie wounded before they are out.
- `leads`: The groups under this command. Can be left out.
- `while_vacant`: `go_on`: nothing happens. `hold`: groups of `leads` that the AI leads stop and stay until somebody takes over. Those that the story leads take no notice.

**The other person says the very same words.** "I told her you'd come" turns into nonsense when she is the one who says it. In lines of someone who can die, avoid "I" with a story behind it, and in all lines be careful with names of people who may be dead by then.

A named person is one of the men in their group's units, the first name the first man. A group needs at least as many men as it has names.

**To choose what someone carries, or to make them tougher,** give them a `class`: a [unit type of your own](#your-own-unit-types), or a word from the list of units. Then they are one man more than the group's `units`, the first man of that type. So they can stand among their guards and still be tougher:

```json
"unit_types": { "commander": { "from": "rifles", "name": "@unit.commander", "men": ["marksman"], "skill": "veteran", "health": 150 } },
"people": { "riker": { "name": "Cdr. Riker", "side": "east", "soldier": true, "class": "commander" } }
```

A `class` can't be a vehicle, and its first man can't be a `sniper`, `mortar` or `missile`, because those come in pairs. A group of one man, `"units": ["commander:1"]`, is only for somebody who stands alone.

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
| `frozen` | Stands in the open, notices nobody and doesn't shoot back |

- **One seat may have several groups.** A group with a seat may start with another owner and come to the player later: `"seat": "leader", "owner": "story"`, then `{ "owner": "stranded", "to": "player" }`. That is how people are rescued.
- **`"players": true`** lets all players of the side give the group orders, whoever leads it; their first one takes it over. `false`: nobody can. The step `may_lead` changes it.
- **An ambush of `frozen` men hides nobody.** They are shot at from afar, and `notices` never comes true for them. Lay it with `"owner": "story"` and the order `{ "do": "hold", "place": "wood", "quiet": true }`, in a place with leafy trees, firs, walls or a trench: each man gets a hide of his own there, and a bare winter tree is none. Hand it over when `enters` says that the enemy is close, or when `shot_at` says that it was found.
- **Whoever only drives past is gone in seconds.** Give the player time: let the column stop for a while with the order `stop`, and go on with `resume`.
- **A `truck` is armed.** It has a gun on its roof and shoots at whoever it sees. A `frozen` one doesn't.
- **Reinforcements** have `"waits": true`, and an event sends them. Place them out of sight and at least 250 metres away.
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

**Ready-made reactions.** Use them like an [own step](#chapters-own-steps-briefings-and-campaigns):

- `take_a_look` (`who`: group, `at`: place): They go and look, and return to what they did if they find nobody.
- `fall_back` (`who`: group, `to`: place): Smoke, back to the place, and hold it.
- `raise_alarm` (`who`: group, `other`: group, `enemy`: group, `after`: time): After some seconds the one who saw it warns another group, if still alive.
- `counter_attack` (`first`: group, `second`: group, `at`: place): The nearer of two groups that isn't under fire attacks the place, and holds it.
- `guard_person` (`who`: group, `near`: place): They stay around somebody, wherever that person goes. The place has to be one with `around`.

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

- `{ "at": "2:00", "notice": "lookout", "what": "squad", "how": "seen", "count": 3 }` lets them notice somebody, and `"how": "no"` lets them lose sight. Nobody notices anything by themselves in a dry run.
- `{ "at": "2:20", "shoot_at": "guards" }`.
- `{ "at": "3:30", "run_low": "squad" }` leaves them with little ammunition until a `resupply`.
- `{ "at": "3:40", "ruin": "depot" }` brings down the buildings in a place, whether it has any or not.
- `{ "at": "4:00", "call": "smoke" }` presses the button of the event `smoke`, which waits for `called`. Nobody presses it by themselves.
- `{ "at": "3:00", "wound": "imre" }`.
- `{ "at": "3:10", "capture": "imre" }`.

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

The checker mentions entries it doesn't know. All of these are in a scenario, at the top level:

| Entry | What is in it |
| --- | --- |
| `format`, `version`, `title`, `about`, `minutes` | `format` is 1. `version` is in quotes |
| `tried_with` | Numbers of players it was really played with, such as `[1, 2]`. Empty until then |
| `needs` | `["fog"]` or `["bases"]`, if it can't do without |
| `map` | `code`, `game`, and perhaps `works`, `buildings`, `craters`, `changes`, `country`, see [Places and the map](#places-and-the-map) |
| `difficulty` | What easy and hard change, or `"none"`, see [Difficulty](#difficulty) |
| `gods_eye` | `"no"` keeps the host from changing the running battle from above, a list such as `["units", "messages"]` allows only that. Leave it out unless the mission needs it |
| `with_mods`, `saved_as` | `{ "mod_id": {...} }`: other mods that this mission can't do without, each with data only it reads. `"saved_as": "notes"` saves without the game, see that mod's own guide. Leave both out otherwise |
| `ends_by`, `wiped_out` | See [Goals and endings](#goals-and-endings) |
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
| `music` | `file` or `files`, `shuffle`, `fade`, `pause`, `loudness`, `once`, `for`, see [Sound and faces](#sound-and-faces) |
| `sounds` | See [Sound and faces](#sound-and-faces) |
| `own_steps` | `blanks`, `do` |
| `people` | `name`, `side`, `soldier`, `class`, `if_dead`, `voice`, `picture`, `talking`, `noise`, `noise_pitch`. Also in `pack.json`, for all missions |
| `people`, more | `face`, `skill`, `temper`, `protected`, `leader`, `sign`, see [People and talks](#people-and-talks) |
| `unit_types` | `from`, `name`, `about`, and what differs, see [Unit types](#unit-types). Also in `pack.json`, for all missions |
| `posts` | `side`, `held_by`, `takes`, `leads`, `while_vacant` |

- A line in a talk has `who`, `say`, `by`, and perhaps `look` (a place) and `voice` (such as `"media/riders_1.ogg"`).
- `heard_by` is a side or a seat. Without it, a goal is for its side and a talk for everybody.

## Sound and faces

You can't record anything, so only name files that the maker has. Every text has to work without sound.

- **Recordings:** `"voice": "media/riders_1.ogg"` in a line of a talk or the briefing, or in an ending with `text`. One file for each line, up to 3 minutes. The line stays as long as the recording lasts, and `radio` makes it sound like a radio.
- **Noises instead of voices, as in an old game:** `"talking": "noises"` at the top level, for a person or in a line. It needs no file. `mixed` plays recordings where there are some. A person can choose `"noise": "gruff"` and `"noise_pitch": 80`, or gets their own by themselves.
- **Louder or shorter:** `"clips": { "media/riders_1.ogg": { "gain": 3, "from": 0.4, "to": 5.2 } }` in `pack.json` (decibels, seconds). The editor sets this for recordings by itself.
- **Faces:** `"picture": "media/riker.png"` for a person.
- **Music:** `"music": { "attack": { "file": "media/attack.ogg" }, "night": { "file": "media/night.ogg", "for": ["briefing", "battle"], "loudness": 60 } }`, and the step `{ "music": "attack" }`. `files` in place of `file` is a queue: `{ "files": ["media/a.ogg", "media/b.ogg"], "shuffle": true, "pause": "1:00" }`. The step takes `"after": true` (when this track is over) and `"back": true` (once, then the one before goes on).
- **The player's radio:** some players have a mod that plays their own music, and they may say no to yours. So never tell anything by music alone. `{ "music": "radio" }` gives their radio back for a while. See `radio` below.
- **Surroundings:** `"sounds": { "siren": { "file": "media/siren.ogg", "at": "town", "reach": 400, "repeat": 3 } }`, and the steps `sound` and `stop_sound`. For a storm take `files` with `"shuffle": true`, `"repeat": true`, `"pause": "0:20"`, `"pause_up_to": "0:50"`. `"one": true` plays one of them each time. For steps, shots, doors and the like give a `kind`, see [Kinds of sounds](#kinds-of-sounds). `scenario_box/sounds/` has some to copy into `media/`.

## Roles

A seat is a player's role: a character, a class, a faction. Give each something only it can do. At most 3 people play on a side, other roles go to `if_empty` (`"ai"`, `"leave_out"`, another seat).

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

Longer examples are in `examples/`: *The Last Truck* (a choice, several endings) and *Small Battles*: an ambush (groups change hands), a last stand (waves), a convoy (riding), a tank attack (a danger in one of two places), a hunt for one man (taken alive, killed or gone), a defence (`pick` for attacks in another order).

To begin from: eight short missions with dry runs in `starters/` (take, hold, convoy, rescue, hunt, a tank, waves, two players). Your person has a guide of their own, `makers-guide.md` (F1 in the editor).

## Every word you may use

A `?` marks what can be left out. In brackets stands what goes in: first the thing itself, then its other fields.

The examples are in the script's way of writing. In the file, `enters("bridge", "column", "half")` is `{ "enters": "bridge", "who": "column", "share": "half" }`: the word with the thing itself, then each field by its name, with times as `"0:30"`.

### Conditions

For `when`, `wait_until`, `if`, `while` and `expect`.

- **`after`** (time, `since`? (event)) This much battle time has passed since the start, or since an event last ran. With `since`, it isn't true as long as that event has never run. `after(30, "ambush")`
- **`enters`** (place, `who` (who or list), `share`? (any or half or all), `at_least`? (number: 1 to 600)) Men of a group or side are in the place, or this person is. One man is enough unless `share` or `at_least` asks for more. `share` is of those still left. Not true for a group that isn't on the field. If the place goes along with somebody, their own group doesn't count for its side. `enters("bridge", "column", "half")`
- **`holds`** (place, `side` (side)) This side has men in the place and no other side does. `holds("bridge", "west")`
- **`gone`** (group or side or list) The group was on the field and has nobody left who can fight. Not true for a group that hasn't been sent yet, or that was removed. `gone("guards")`
- **`half`** (group or side or list) Half of the group or less is left, compared with what it had at the start. Stays true when it is gone. Not true for a group that isn't on the field. `half("column")`
- **`alive`** (group or side or list) The group is on the field and has somebody left. `alive("column")`
- **`men`** (group or side or list, `at_least`? (number: 0 to 600), `at_most`? (number: 0 to 600)) The group is on the field and has this many men who can fight. `men("platoon") <= 6`
- **`vehicles`** (group or side or list, `at_least`? (number: 0 to 600), `at_most`? (number: 0 to 600)) The group is on the field and has this many vehicles that work. `vehicles("trucks") >= 3`
- **`dead`** (person) This person has died. Somebody who lies wounded isn't dead yet. `dead("orlov")`
- **`arrived`** (group) The group has carried out the last order it got: it is there, or it has taken the place. A new order makes it untrue until that one is done. `arrived("column")`
- **`gave_up`** (group) The group couldn't carry out the last order it got. It found no way, took too long, or nobody was left. `gave_up("column")`
- **`played`** (seat) A player has this seat or role now. Not true if nobody took it, or if its player has left. `played("medic")`
- **`called`** (text, `to`? (hearer)) Gives the player something to call for, such as smoke or help, and is true at the moment they press it. It only stands in the `when` of an event. The player can press it whenever the event listens and everything else in its `when` is true, so `repeat` says how often and how soon again. Turning the event off with `event` takes it away. `called("@well.smoke")`
- **`players`** (side, `at_least`? (number: 0 to 12), `at_most`? (number: 0 to 12)) How many players a side has now. `players("west") >= 2`
- **`started`** (goal) The goal was opened. Stays true after it is done or has failed. `started("hold_bridge")`
- **`done`** (goal) The goal is done. `done("take_bridge")`
- **`failed`** (goal) The goal has failed. `failed("save_orlov")`
- **`said`** (talk) The talk is over, with the answer to its question. Which answer it was stands in the switches that the choices set. `said("bridge_taken")`
- **`value`** (value, `equals`? (anything), `at_least`? (number), `at_most`? (number)) A switch is on, or a number or word is what you ask for. `waves >= 2`
- **`chance`** (percent: 0 to 100) True this many times out of a hundred. The dice are thrown once for each run of the event. `chance(30)`
- **`all`** (conditions) Every one of these is true. `gone("guards") and after(120)`
- **`any`** (conditions) At least one of these is true. `gone("guards") or after(120)`
- **`not`** (condition) This isn't true. `not gone("platoon")`
- **`notices`** (who or list, `what`? (who or list), `how`? (heard or seen), `at_least`? (number: 1 to 20), `kind`? (any or men or vehicles)) This group, side or person has noticed an enemy. `seen`: one of them has the enemy in sight. `heard`: they know roughly where one is, from a sound, a shot or a warning, or they saw one a moment ago. Somebody who isn't on the field notices nothing. `notices("lookout", "west", { how = "seen" }) >= 3`
- **`shot_at`** (who or list) Bullets hit them or passed close by in the last 3 seconds, whether they know the shooter or not. `shot_at("patrol")`
- **`wounded`** (person) This person lies on the ground badly wounded. A medic can bring them back; without help they die. `wounded("riker")`
- **`ruined`** (place) There are buildings in this place, and none of them stands any more. Buildings of the map count like your own. One of which a part still stands isn't down yet. `ruined("depot")`
- **`captured`** (who or list) This person has given up, or everybody who is left of the group or side has. `captured("riker")`
- **`warned`** (group) A `warn` step has reached this group. Stays true. `warned("reserve")`
- **`low_ammo`** (who or list) Their men together have less than a quarter of their ammunition left. Shells and rounds of vehicles don't count. `low_ammo("platoon")`
- **`vacant`** (post) Whoever held this post is out, and nobody has taken over yet. Stays true when nobody is left who could. `vacant("east_command")`
- **`held`** (post, `by`? (person)) Somebody holds this post, or this person does. `held("east_command", "voss")`
- **`ran_out`** (value) The countdown of this number has reached 0. Not true before a countdown has begun, and not any more once it begins anew. `ran_out("time_left")`
- **`is`** (sum) A sum or comparison comes true, or a step before gave a result. For what can stand in it, see Sums. 0, `false` and an empty result count as no. `men("platoon") > waves + 1`

### Steps

For `do`. `"meanwhile": true` lets the next step begin without waiting for this one.

- **`wait`** (time, `up_to`? (time)) Waits before the next step. With `up_to`, a random time between the two. `wait(5, 10)`
- **`wait_until`** (condition, `give_up`? (time)) Waits until this is true, or until `give_up` has passed. If it is true already, the next step begins at once. `wait_until(gone("guards"), 120)`
- **`talk`** (talk) People speak. The next step waits until they are finished, and until a question at the end is answered. `talk("bridge_taken")`
- **`card`** (text, `sub`? (text), `for`? (time), `to`? (hearer)) A title across the screen, for 5 seconds unless you say otherwise. `card("@bridge.title", "@bridge.time")`
- **`music`** (music, `fade`? (time), `to`? (hearer), `after`? (yes no), `back`? (yes no)) Plays an entry of `music` in place of the one before, or `none`. The next step doesn't wait. If it plays already, it just goes on. Heard only by players who let the mission use their radio. `music("attack", 4)`
- **`sound`** (sound, `at`? (place), `loudness`? (number: 1 to 100), `delay`? (time), `fade`? (time), `to`? (hearer)) Plays a sound of the surroundings. The next step doesn't wait. If it already plays there without end, only its loudness changes. `sound("siren", "town", { delay = 3 })`
- **`stop_sound`** (sound or all, `at`? (place), `fade`? (time), `to`? (hearer)) Ends a sound everywhere, or all of them. `stop_sound("siren", { fade = 4 })`
- **`next_track`** (yes no, `fade`? (time), `to`? (hearer)) Goes on to the next track, or to what waits for the end of this one. A single file begins again. `next_track(true)`
- **`music_loudness`** (number: 0 to 100, `fade`? (time), `to`? (hearer)) Makes all music softer or louder from now on. `music_loudness(40, 3)`
- **`radio_widget`** (shown|hidden|locked, `to`? (hearer)) Shows or hides the radio on the player's screen, or keeps it from skipping songs. Only for players who let the mission use their radio. They can bring it back and take it back at any time. `radio_widget("hidden")`
- **`mark`** (text, `place` (place), `ink`? (ink), `to`? (hearer)) Words on the map that stay. New ones at the same place, for the same people, take the place of the old ones. `mark("@mark.column", "ridge", "red")`
- **`look`** (place, `text`? (text), `to`? (hearer)) A marker, and a key to look there. The camera stays with the player. `look("ridge")`
- **`send`** (group, `at`? (place), `anew`? (yes no)) A group that waits comes onto the field, and its first order begins. The next step waits until it is there. A second time does nothing, unless `anew` is set: then a group that has nobody left comes once more, as fresh as the first time. `send("column")`
- **`order`** (group, `do` (order), `place`? (place), `along`? (path), `vehicle`? (group), `and_wait`? (yes no), `give_up`? (time), `for`? (time), `rounds`? (number: 1 to 100), `quiet`? (yes no)) Gives an order, which replaces the one before. The next step begins at once, unless `and_wait` is true: then it waits until the order is done or has failed. Does nothing for a group that isn't on the field. Not for a group that a player leads. One that the AI leads takes the place of `move`, `attack` or `hold` as its aim, and goes for enemies it knows of first. With any other order it changes over to the story. `order("column", "attack", "bridge")`
- **`owner`** (group, `to` (owner), `place`? (place), `seat`? (seat), `lend`? (yes no)) Hands the group to the story, the AI, its player, or freezes it. Does nothing if it isn't on the field. `owner("column", "ai", "bridge")`
- **`may_lead`** (group, `on` (yes no)) Whether players of its side may give this group orders, whoever leads it now. Their first order takes it over. Does nothing if it isn't on the field. `may_lead("column", false)`
- **`put`** (group, `at` (place), `facing`? (number: 0 to 359)) The group stands somewhere else at once, without going there. Whoever rides in it comes along, and whoever rides in a vehicle of another group gets out. It forgets the order it had and stays; one that the AI leads goes on for its aim from there. Does nothing if it isn't on the field, or if there is no room. `put("platoon", "forest_road", 90)`
- **`remove`** (group) Takes the group off the field. Nobody counts as dead, and it doesn't count as `gone`. `remove("column")`
- **`explode`** (place, `size`? (size)) One explosion. `explode("bridge", "large")`
- **`fire`** (place, `size`? (size), `for`? (time)) Artillery on the place, for 20 seconds unless you say otherwise. `fire("bridge", { seconds = 30 })`
- **`collapse`** (place) The buildings in the place come down. They shake for a moment first, and soldiers inside run out if they can. At most 40 at once. `collapse("depot")`
- **`lay_mines`** (place, `side` (side), `count`? (number: 1 to 60)) Mines lie in the place from now on, spread by chance. They go off under men and vehicles of every other side. None is laid where somebody stands, on a building, in a trench or in water, so fewer may find room. With 1000 mines on the field no more are laid. `lay_mines("forest_road", "east", 20)`
- **`smoke`** (place, `for`? (time)) Smoke on the place. Soldiers don't see through it. `smoke("ridge")`
- **`start`** (goal) Opens a goal that waits. Does nothing if it is open already. `start("hold_bridge")`
- **`finish`** (goal) Players see the goal ticked off. Does nothing if it is done or has failed already. `finish("warn_hale")`
- **`fail`** (goal) Players see the goal crossed out. Does nothing if it is done or has failed already. `fail("warn_hale")`
- **`drop`** (goal) Takes away a goal that no longer matters. It counts neither as done nor as failed, nor do goals that only wait for it. Does nothing if it is done or has failed already. `drop("warn_hale")`
- **`countdown`** (value, `for`? (time), `on`? (yes no)) A number counts down by one each second until it is 0. The steps after it go on at once. `ran_out` says when it is over, and `show` puts it on the screen. `countdown("time_left", 300)`
- **`show`** (value, `text` (text), `like`? (number or time), `of`? (number: 1 to 1000000), `to`? (hearer)) Shows a number beside the goals until `hide`, and keeps it up to date. `show("time_left", "@well.time_left", "time")`
- **`hide`** (value) Takes a number off the screen that `show` put there. It goes on counting. `hide("time_left")`
- **`set`** (value, `to` (anything)) Set a switch, number or word. `alarm = true`
- **`add`** (value, `by` (number)) Add to a number. It stays within its limits. `waves = waves + 1`
- **`event`** (event, `on` (yes no)) Turns another event on or off. One that is under way goes on. `switch_event("pressure", false)`
- **`cancel`** (event) Ends the steps that an event has under way, wherever they are. The event can run again if it has a `repeat`. A talk that has begun is still said, and orders that were given go on. `cancel("countdown")`
- **`stage`** (stage) Goes to another stage. Events of the old one stop listening; steps that are under way go on. `stage("attack")`
- **`use`** (own step) Runs one of your own steps, with its blanks filled in. The next step waits until it is through. `fall_back("column", "ridge")`
- **`expect`** (condition, `within`? (time)) Only counts in a test: passes if this becomes true in time. It changes nothing in the battle. `expect(alive("column"), 20)`
- **`end`** (ending, `why`? (text), `side`? (side)) The battle is over. `end_battle("won_at_a_price", "@end.price")`
- **`warn`** (groups or list, `about` (who)) Tells these groups where that enemy is, as far as the group that set off the event knows it. They know it as if they had heard it, and `warned` is true for them from then on. They forget it after some seconds, like everything they hear. `warn({ "guards", "reserve" }, e.seen)`
- **`resume`** (group) Goes on with the order it had before the last one. A patrol goes on from the nearest point of its path. Does nothing if there was none. `resume("patrol")`
- **`nearest`** (groups or list, `to` (place), `at_least`? (number: 1 to 600), `calm`? (yes no)) Finds the group of these that is closest to the place. With `calm`, only one that isn't being shot at. Gives an empty result if none fits. `as` names the result: with `"as": "helper"` the steps after it write `$helper`. `local helper = nearest({ "reserve_1", "reserve_2" }, "bridge", 6, { calm = true })`
- **`pick`** (groups or list, `only`? (there or waiting or away)) Takes one of these groups by chance. Gives an empty result if none fits. `as` names the result: with `"as": "wave"` the steps after it write `$wave`. `local wave = pick({ "wave_north", "wave_south" }, "waiting")`
- **`pick_place`** (places) Takes one of these places by chance. `as` names the result: with `"as": "where"` the steps after it write `$where`. `local where = pick_place({ "north_road", "south_road" }, {})`
- **`protect`** (person, `how` (protection)) Changes how well this person is protected. `protect("riker", "no")`
- **`resupply`** (who) Their men get all their ammunition, grenades and smoke back, wherever they are. Not for vehicles. `resupply("platoon")`
- **`revive`** (who) Whoever of them lies badly wounded gets up again, as if a medic had helped. The dead stay dead. `revive("platoon")`
- **`surrender`** (who) They give up. Does nothing for vehicles, and for a person who lies badly wounded. `surrender("riker")`
- **`kill`** (person) This person dies now, protected or not. `kill("riker")`
- **`if`** (condition, `then` (steps), `else`? (steps)) Goes one way or the other, once, now. It doesn't wait. `{"if": {"alive": "lookout"}, "then": [{"set": "alarm", "to": true}], "else": [{"wait": "0:30"}]}`
- **`repeat`** (steps, `times` (number: 0 to 100), `as`? (name)) Does these steps this many times. With `as`, the steps can use the number of the round, from 1. `{"repeat": [{"add": "waves", "by": 1}, {"wait": "1:00"}], "times": 5}`
- **`each`** (groups, `as` (name), `do` (steps)) Does these steps for each group in turn. `{"each": ["guards", "reserve"], "as": "g", "do": [{"order": "$g", "do": "withdraw", "place": "forest_road"}]}`
- **`while`** (condition, `do` (steps)) Does these steps again and again as long as this is true. It rests at least a quarter of a second between two rounds, and ends after 1,000. `{"while": {"alive": "guards"}, "do": [{"fire": "bridge"}, {"wait": "1:00"}]}`
- **`let`** (name, `to` (anything)) Notes a result for the steps after it. It can't be changed later, and other events don't see it. `local left = 3 - lost_posts`
- **`return`** (yes no) Leaves this event or own step. No step stands after it. `return`
- **`break`** (yes no) Leaves the nearest `repeat`, `each` or `while`. No step stands after it. `break`

### What goes in

- group: The name of a group, from `groups`. Also `$it`, `$seen` or another blank for a group.
- groups: A list of names of groups: `["guards", "reserve"]`. In `each` also `{"of": "east"}` for all groups of a side, and `{"list": "trucks"}` for one of `lists`.
- group or side: A group. Or a side, for all of its groups together.
- list: The name of one of `lists`: several groups under one name.
- who: A group, a side or a person.
- person: The short name of a person, from `people`.
- hearer: `everyone`, a side or a seat.
- place: The name of a place with a middle, from `places`. Also `$seen_at`.
- places: A list of names of places: `["north", "south"]`.
- path: The name of a place that is a path.
- time: Minutes and seconds in quotes: `"2:30"`, `"0:05"`. In the script, seconds: `150`. Or a sum in seconds: `"=30 + 10 * wave"`.
- text: What players read. `"@bridge.title"` is looked up in `text/en.json`. During the battle, `{waves}` in it becomes the number of that value, and `{time_left:time}` minutes and seconds.
- number: A number, or a sum such as `"=waves + 1"`.
- percent: A number from 0 to 100.
- yes no: `true` or `false`, without quotes.
- anything: `true`, `false`, a number or a word, or a sum.
- sum: Text that begins with `=`, see Sums.
- name: A name of your own for a result, in small letters. Used later with `$` before it.
- value: The name of a switch, number or word, from `values` or the campaign's `remember`.
- seat: The name of a seat, from `seats`. Roles are seats, too.
- music: The name of an entry in `music`, or `none`, or `radio`.
- sound: The name of an entry in `sounds`.
- sound or all: The name of an entry in `sounds`, or `all`.
- ending: `won`, `lost` or the name of one of `endings`.

### Sums

A text that begins with `=` can stand wherever a number, a time or true/false is expected. In the script it is written without quotes and `=`.

- `1.5`: Numbers, texts in quotes, `true` and `false`.
- `waves`: The name of a value. A result of a step or a counter as well, without `$`.
- `+ - * / %`: Dividing by zero gives 0.
- `== ~= < <= > >=`: Comparing. `~=` is "not the same".
- `and or not`: Joining.
- `men("platoon")`: How many men the group has. 0 if it isn't on the field. This and the next five also take a side or a list, for all of its groups together.
- `vehicles("trucks")`: How many vehicles.
- `men_at_start("platoon")`: How many men it had when it came onto the field. 0 before that. More than half are lost: `men("platoon") < men_at_start("platoon") / 2`.
- `vehicles_at_start("trucks")`: How many vehicles it had then.
- `men_lost("east")`: How many men it has lost so far, also before it was sent `anew`.
- `vehicles_lost("trucks")`: How many vehicles it has lost.
- `players("west")`: How many players a side has.
- `notices("lookout", "west")`: How many enemies they have in sight.
- `math.min(a, b)`: The smaller one.
- `math.max(a, b)`: The bigger one.
- `math.floor(a)`: Rounded down.
- `math.abs(a)`: Without a minus.
- `math.random(1, 6)`: By chance, a whole number from the first to the second.

### Goals

The `do` of a goal.

| Word | Meaning | Also in it |
| --- | --- | --- |
| `take` | Its side holds the place. | `place` |
| `hold` | Its side holds the place for this long. The time stops while an enemy is in it. It fails if, once held, only enemies are there for 30 seconds. | `place`, `for` |
| `reach` | The group is in the place, or anyone of the goal's side. | `place`, `group`?, `share`? |
| `destroy` | Nobody of the group is left who can fight. Of a side or a list: of all their groups that have come, and none of them can still be sent. | `group`, `count`? |
| `survive` | This much time passes with someone of its side alive. | `for` |
| `keep_alive` | Done when the battle ends and they are alive. Fails when they die. | `person`?, `group`? |
| `story` | Only `finish` and `fail` decide. | `place`?, `unless_failed`? |

### Orders

The `do` of an order.

| Word | Meaning | Needs |
| --- | --- | --- |
| `move` | Go to the place, or along a path to its end. Once there, they stay. | `place` or `along` |
| `attack` | Take the place. Done when they are there and no enemy is. | `place` |
| `hold` | Go to the place, stay there and fight from it. They also man the machine guns that their side has there. | `place` |
| `withdraw` | Get back to the place and avoid fighting. In a fight they lay smoke, then some fire while the others run. | `place` or `along` |
| `ride` | Climb aboard. `vehicle` is a group with room for them. Then order that group to move. | `vehicle` |
| `unload` | Climb out where they are. |  |
| `search` | Go there carefully and look around for a while. Done when the time is over, or as soon as they see an enemy. | `place` |
| `patrol` | Walk the path to its end and back, or to the place and back to where they are now. Without `rounds` it never ends, so don't wait for it. | `along` or `place` |
| `stop` | Stop where they are and defend themselves. It isn't an arrival, so `arrived` stays untrue. `resume` goes on with the order before. |  |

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
| `artillery` | Artillery |
| `air_defence` | Air defence |
| `gunship` | Attack helicopter |
| `helicopter` | Transport helicopter |

### Unit types

What an entry under `unit_types` may change, beside `from`, `name` and `about`, see [Your own unit types](#your-own-unit-types). In percent, 100 is the normal unit. What isn't written stays as in `from`.

- `health` (25 to 250 percent, also for vehicles): How much it takes. More doesn't stop a shot that destroys a vehicle at once
- `speed` (50 to 150 percent, also for vehicles): How fast it moves
- `skill` (skill, also for vehicles): How experienced the men or the crew are. For men it already changes how they shoot, see and react, and the percentages below count from there
- `special` (yes no): Special forces: as skilled as anybody can be, and with more equipment. `skill` then does nothing
- `men` (roles): Who is in it, from the first to the last. If a group asks for more, the rest are riflemen
- `uniform` (1 to 5): Which of the side's uniforms everybody wears. Without it, a mix as usual
- `mark` (mark): The sign on the map. Without it, the game chooses one
- `sight` (25 to 200 percent): How far they see
- `accuracy` (50 to 400 percent): How closely they shoot
- `fire_rate` (40 to 250 percent): How fast they shoot
- `damage` (25 to 300 percent): How much their bullets do
- `reaction` (25 to 400 percent): How quickly they react
- `nerve` (50 to 300 percent): How well they bear being shot at
- `aggression` (0 to 200 percent): How eager they are to attack
- `discipline` (0 to 200 percent): How well they hold their fire and their place
- `magazines` (0 to 40): Spare magazines for each man
- `grenades` (0 to 12): Hand grenades for each man
- `smokes` (0 to 6): Smoke grenades for each man
- `rockets` (1 to 12): Rockets for each man with a launcher. Others can't get any
- `model` (model, only for vehicles): Which vehicle it is, for either side. It has to be of the same kind as `from`

- **Roles:** `rifleman`, `gunner`, `marksman`, `medic`, `support`, `rocket`, `anti_air`, `engineer`, `drone`, `mortar` (two men), `missile` (two men), `sniper` (two men).
- **Skills,** from the lowest: `green`, `trained`, `seasoned`, `veteran`, `elite`.
- **Marks:** `rifles`, `mg`, `at`, `recon`, `engineers`, `mortar`, `snipers`, `anti_air`, `missile`, `support`.
- **Vehicles:** `maxxpro` (from `truck`), `kozak` (from `truck`), `stryker` (from `apc`), `bradley` (from `ifv`), `bmp` (from `ifv`), `leopard` (from `tank`), `t90` (from `tank`).
- **Common mistakes:** `"health": 1.5` is refused. Half as much again is `150`. `"men": 4` doesn't set how many come. `men` is a list of roles; how many come stands in the group, as in `"units": ["guard:4"]`. A type made from one with `"health": 150` doesn't add to it: `"health": 200` is twice the normal unit, not twice the other type.

### The player's radio

Optional. What a mission wishes of the player's radio, the mod Defilade - Radio. The player is asked once, and only a yes lets the mission's music play in place of theirs. Without `radio`, a mission that has `music` asks to take over. Whoever says no hears their own music, and still every voice and every sound. So never let music alone tell something.

| Field in `radio` | It can be | Meaning |
| --- | --- | --- |
| `take_over`? | yes no | The mission's music plays in place of the player's. Left out: yes, if the scenario has `music`. |
| `hide_widget`? | yes no | The radio isn't on the screen while the mission runs. A key brings it back. |
| `station`? | music | An entry of `music` that everybody finds as a station on their radio while the mission runs, also after a no. |
| `name`? | text | What the station is called. Left out: the title of the scenario. |
| `dial`? | number, 30 to 87.5 | Where on the dial the station would like to be, in steps of 0.5. If that is taken, it gets the next free place. |

An example: `"radio": {"take_over": true, "hide_widget": false, "station": "night", "name": "Night watch", "dial": 54.5}`

### Gods Eye View

Gods Eye View: whoever plays alone, or the host of a lobby, can change the running battle from above. Every scenario allows it without saying so. `"gods_eye": "no"` forbids it, and a list allows only these parts. In a lobby it is off until the host switches it on, and everybody in it is asked before the match.

| Part | What the host can do with it |
| --- | --- |
| `units` | Bring in soldiers and vehicles, move them, heal them, take them away |
| `control` | Give orders to every unit, decide who leads it, and let the AI lead a side |
| `triggers` | Add events to the running mission, and start or stop them |
| `effects` | Shells, smoke, fire and explosions |
| `messages` | Messages, goals and marks for the players |

An example: `"gods_eye": ["units", "messages"]`

### Difficulty

The player picks one of three levels before the battle, in a lobby the host. Every scenario has them without saying so, and a value `difficulty` that tells which it is. `difficulty` in a scenario says what easy and hard change, in percent, for `ours` (the side that players lead) and `theirs`. It can change every field of a unit type that is a percentage. A level that isn't there changes what stands under `usual`. `normal` is always the battle as it was made. `"difficulty": "none"` leaves only that one, and so do players on both sides.

| Level | Meaning | What it changes by itself |
| --- | --- | --- |
| `easy` | Our side takes more, and the enemy shoots worse and reacts later | `{"ours": {"health": 130, "nerve": 130}, "theirs": {"accuracy": 75, "reaction": 75}}` |
| `normal` | The battle as its maker built it | Nothing, ever |
| `hard` | The enemy shoots better, reacts faster and holds out longer | `{"theirs": {"accuracy": 130, "reaction": 130, "nerve": 120}}` |

An example: `{"easy": {"ours": {"health": 150}}, "hard": {"theirs": {"accuracy": 140, "health": 120}}, "says": {"hard": "Their guns are better, and a second truck comes"}}`

- A value of your own can't be called `difficulty`, and no step can change it.
- `"hard": {}` changes nobody. That is right if only groups and events differ, with `"with": { "difficulty": "hard" }` and `{ "value": "difficulty", "equals": "hard" }`.
- `says` tells the player who picks a level what is different there. It changes nothing by itself.

### Kinds of sounds

The `kind` of an entry in `sounds`. It fills in what the entry leaves out, so that sounds from many places fit together. The numbers are guesses until somebody has listened to them in the game.

| `kind` | Meaning | `loudness` | `reach` | `vary` | Heard at once |
| --- | --- | --- | --- | --- | --- |
| `steps` | Somebody walks, runs or crawls. | 45 | 30 | 8 | 4 |
| `voice` | A call, a scream, a murmur, without anything the story needs. | 80 | 60 | 0 | 4 |
| `creature` | An animal, or something that isn't one. | 75 | 80 | 10 | 5 |
| `door` | A door, a gate, a shutter. | 60 | 40 | 4 | 3 |
| `thing` | Something falls, clicks or clatters. | 55 | 50 | 6 | 4 |
| `breaking` | Glass, wood or a wall breaks. | 85 | 120 | 6 | 4 |
| `shot` | A shot or a burst. | 100 | 600 | 4 | 6 |
| `blast` | An explosion. | 100 | 1500 | 5 | 4 |
| `engine` | A car, a generator, a machine. | 70 | 200 | 0 | 4 |
| `alarm` | A siren, a horn, a bell, a car alarm. | 80 | 400 | 0 | 2 |

### Short lists

- **Owner of a group:** `story`: Does what the events order, and defends itself. `ai`: The game's AI leads it. `player`: The player whose seat it has. `frozen`: Doesn't move or react.
- **Who leads a side, `led_by`:** `players`: People, by seat. `story`: The events. `ai`: The game's AI leads every group without another owner.
- **What a scenario `needs`:** `bases`: Bases and buying. `fog`: Fog of war.
- **Sizes:** small, medium, large. **Inks:** blue, red, black.

### Limits

At most: file kb 2048, missions 200, with mods 8, mod data kb 64, mod data values 5000, seats 12, seats on side 6, kind letters 24, role letters 300, paragraphs 6, choices in role 3, answers in choice 6, text letters 600, level letters 90, name letters 48, groups 200, units in group 40, men 600, places 300, path points 100, events 1000, stages 100, blanks 200, steps in list 200, talks 500, music 20, sounds 40, files in sound 12, sound times 100, tracks 20, track fade 20, track pause 600, voice seconds 180, lines in talk 100, choices 4, calls 6, own step depth 8, condition depth 12, values 300, goals 60, steps in moment 500, events in moment 256, waiting 256, step depth 8, times 100, while rounds 1000, groups in list 40, lists 60, sum letters 1000, people on field 40, posts 20, people in post 6, unit types 60, men in type 12.

### Often written wrongly

- Not: `after` in the steps, to pause between two of them. But: The step `wait`. `after` is a question, not a pause.
- Not: `share` with a side. But: `at_least` with a number: nobody knows how many a side will still get.
- Not: Only `holds`, for a place that was fought over. But: Add `stays_true` beside `when`, such as `"0:15"`. Otherwise one man running through is enough.
- Not: The story only goes on when a big group is `gone`. But: `half`, or `men` with `at_most`. A single man who hides would hold everything up.
- Not: `alive` with a person. But: `{"not": {"dead": "riker"}}`, in the script `not dead("riker")`.
- Not: `at_most`: 0 for a group that was never sent. But: It isn't true for a group that isn't on the field. Ask for `gone` after sending it.
- Not: `dead` with a group. But: `gone`.
- Not: `arrived` for a player's group. But: `enters`. Players go where they like, without orders of yours.
- Not: `played` to ask who leads the groups of an empty seat. But: That is said by `if_empty` of the seat.
- Not: `called` in `wait_until` or `if`. But: An event of its own that begins with the call.
- Not: `started` for "open and not done yet". But: `all` of `started` and not `done`.
- Not: `said` with the answer that was given. But: Give each choice a `set` of its own, and ask for that switch with `value`.
- Not: An event on a switch being off, when it is off from the start. But: It runs at once. Use a second switch, or join it with something later.
- Not: `chance` alone in `when`. But: It is thrown once, at the start. Join it with what has to happen first, in an `all`.
- Not: An event on something that isn't so at the start, such as "no enemy in the farm". But: The same. Join it with a goal, a switch or `after`.
- Not: `notices` with the enemy's name first. But: First who notices, then who is noticed: `notices("lookout", "west")`.
- Not: `shot_at` to find out who shoots. But: `notices` tells that, with `$seen`.
- Not: A place that also reaches the houses next door. But: A small area around the one building, or it only comes true when all of them are down.
- Not: `vacant` for "the commander is dead". But: `dead` with the person. `vacant` ends as soon as the next one takes over.
- Not: A number alone, such as `"=waves"`. But: `"=waves > 0"`.
- Not: `{"wait": 40}`. But: `{"wait": "0:40"}`. In the script it is `wait(40)`.
- Not: No `give_up` when something can go wrong. But: Give it one, or the event may hang for the rest of the battle.
- Not: The line itself in `talk`. But: Its name. The lines stand in `talks`.
- Not: The file in `sound`. But: The name of an entry in `sounds`.
- Not: `send` to move a group that is on the field. But: `order` with `move`, or `put` to have it there at once.
- Not: An order to a group with the owner `player`, or an exact one to a group with `ai`. But: First `owner` with `story`, then the order.
- Not: `player` for a group without a seat. But: Name a `seat` in the step, or give the group one and start it with `"owner": "story"`.
- Not: `put` for a group that still waits. But: `send`, with `at` for another place than its own.
- Not: `explode` to bring a house down. But: `collapse`, with an `explode` before it for the bang. One explosion often leaves a house standing.
- Not: Mines that should lie there from the start, laid by an event. But: A minefield on the map, `works` with the kind `mines`.
- Not: Waiting for the number with `value` and `"at_most": 0`. But: `ran_out`. A number that starts at 0 would meet that before the countdown has begun.
- Not: `{"set": "waves", "to": "+1"}`. But: `{"add": "waves", "by": 1}`, in the script `waves = waves + 1`.
- Not: `event` to start another event. But: It only lets it listen. For steps you need in two places, make an own step and `use` it.
- Not: `cancel` to keep an event from running at all. But: `event` with `"on": false`. To end it for good, use both.
- Not: `end` right after a `card` or a `mark`. But: They don't hold up the next step. Put a `wait` between them. After a `talk` none is needed.
- Not: `warn` alone, to make them come. But: They only turn to the enemy. Give them an `order` too.
- Not: Using the result without asking whether there is one. But: `if` with `{"is": "=helper"}`, in the script `if helper then`.
- Not: Picking a group to `send` without `only`. But: `"only": "waiting"`. Otherwise only groups that are there already are looked at.
- Not: `surrender` when somebody is `wounded`. But: They can't any more. Ask for `not` `wounded` first.
- Not: `if` for something that happens later. But: An event of its own, or `wait_until` before it.
- Not: `repeat` in the steps, for an event that should run again. But: The `repeat` beside `when`, in the script `again`.
- Not: `while` to wait for something. But: `wait_until`.
- Not: `let` for something that changes or that other events need. But: A number or switch in `values`.
