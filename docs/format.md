# The scenario file

Format 1, before the first release: it may still change. Every word for conditions, steps, goals, orders and units is in [words.md](words.md).

## A pack

```
night_bridge/
  mod.json               name, version, "depends": ["scenario_box"]
  pack.json              format, languages, people, campaigns, scenarios, pieces
  campaigns/<name>.json  the missions, the way between them, what is remembered
  scenarios/<name>.json  one mission
  pieces/<name>.json     reusable pieces of a map, for the editor only
  text/<language>.json   every word a player reads
  media/                 sounds (.ogg, .mp3, .wav, .qoa) and pictures (.png)
  dry/<name>.json        dry runs, for the maker only
```

Only data: a pack with any other kind of file isn't played. JSON has no comments, so every entry may have a `"note"` for yourself. It does nothing.

A pack that is copied into the `mods` folder while the game runs is meant to show up the next time the Scenarios page opens, and a changed one plays with its changes from its next start (not tried in the real game yet). A mod that a pack needs has to be running already.

### Sharing it as a download

The editor's **Publish** makes a .zip of it, which players install like any mod, or add in the game. `needs_box`, `pages` and `changes` in `pack.json` are for that: see [sharing.md](sharing.md).

### Sending it to joining players

A player who joins without the scenario is to get it from the host ([sending.md](sending.md), not in use yet). So everything a mission needs has to be inside these files.

- What is sent: `pack.json`, `campaigns/`, `scenarios/`, `text/`, and the voices and pictures that the scenario names. Others can read all of it, also every `"note"`.
- `"sending": "no"` in `pack.json` if you don't want that. Then players are only told its name.
- At most 4 MB of `.json` and 64 MB of voices, music and pictures for one scenario, 12 MB for one sound. The checker warns above that. What is too large among sounds and pictures stays behind, the largest first, and the joining player plays without it. Such a pack can still be played and shared as a download, up to 8 MB of `.json` for the whole pack.

## Rules for names, texts and times

- Names are small letters, digits and `_`, and begin with a letter. A group, a side and a seat may not share a name.
- A text is `"@bridge.title"`, looked up in `text/<language>.json`, or the words themselves. `languages` in `pack.json` names the files, the maker's own language first. Only that one has to be complete. See [translating.md](translating.md).
- A time is minutes and seconds: `"2:30"`. Always battle time.
- A position is `[x, z]` in metres from the middle of the map: `x` grows to the east, `z` to the south.

## People, in `pack.json` or in a scenario

```json
"orlov": { "name": "Sgt. Orlov", "side": "west", "soldier": true, "if_dead": "hale" }
```

`soldier` means that a man on the field is this person: put them into a group with `"people": ["orlov"]`. `if_dead` says what becomes of their lines: another person's name (they say it instead), `"nobody"` (the line is left out) or `"protected"` (they can't die, the older way of writing `"protected": "full"`).

A soldier can be more than a name: `skill`, `temper`, `protected` (`"no"`, `"wounded_only"`, `"full"`), `leader` (leads the squad from the start, one in each group) and `sign` (who sees the name above them). [words.md](words.md) explains the choices. At most 40 people with a name are on the field. Above a soldier the game shows only letters, digits, spaces, dots, hyphens and apostrophes of the name.

A person is one of the men in their group's `units`. With `"class": "commander"` they are a man of their own instead, made from that [unit type](#unit-types-in-packjson-or-in-a-scenario) or that word from the list of units:

- They come in addition to `units`, in the same squad if there is room. A group may consist of nothing but such people, with `"units": []`.
- They are the first man of the type. So its first man can't be a `sniper`, `mortar` or `missile`, who never come alone, and it can't be a vehicle.

## Unit types, in `pack.json` or in a scenario

```json
"unit_types": {
  "guard":     { "from": "rifles", "name": "@unit.guard", "men": ["gunner", "medic", "rifleman", "rifleman"], "skill": "seasoned", "uniform": 3 },
  "old_guard": { "from": "guard", "name": "@unit.old_guard", "skill": "veteran", "health": 150 },
  "ironclad":  { "from": "tank", "name": "@unit.ironclad", "health": 140, "speed": 80 }
}
```

- A group uses them like any other unit: `"units": ["guard", "old_guard:8", "ironclad"]`. With more men than the type names, the rest are riflemen. With fewer, the first ones come.
- `from` is a word from the list of units or another unit type. Only write what differs. Everything else comes from there, also when that changes later.
- Percentages are measured against the normal unit, not against the type in `from`: in the example, a type made from `old_guard` with `"health": 200` has twice the health of ordinary men.
- With `skill` or `special`, sight, accuracy, reaction, nerve and discipline are measured against a man of that skill.
- A scenario's entry goes before one with the same name in `pack.json`, as a whole. A name from the list of units can't be used.
- `"men": ["sniper"]` brings the spotter, too, and `mortar` and `missile` their second man. Each of these counts as two.
- Everything is data. A unit type can't bring a script, a new weapon or a new model.

What can be changed, and how far, is in [words.md](words.md#unit-types).

## The parts of a scenario

| Part | Holds |
| --- | --- |
| `format`, `version`, `title`, `about`, `minutes`, `tried_with`, `needs` | What it is. `needs` is `["fog"]` or `["bases"]` |
| `map` | `{ "code": "...", "game": "0.1.261" }`, and perhaps trenches, buildings, craters and land of its own: see [map.md](map.md) |
| `sides` | `"west": { "led_by": "players" }`. Up to six sides, each against all others. People can lead several: see [Players against each other](#players-against-each-other). With `"shares": true`, a player who has had nobody left for 20 seconds gets a group from the others: first one that the AI leads for an empty role, or else the last one, in the order of the scenario, of whoever has the most. Everybody keeps their last group, and groups with `people` stay where they are |
| `lists` | `"trucks": ["truck_1", "truck_2"]`: several groups under one name. `men`, `vehicles`, `gone`, `half`, `alive`, `shot_at`, `low_ammo`, `captured`, `notices` and `enters` ask about all of them as if they were one group, `each` goes through them, `nearest` picks one and `warn` tells them. Orders go to one group at a time. Of all that a list has in `notices`, those count that the one group sees that sees the most, because the game can't tell whether two groups see the same man |
| `seats` | `"assault": { "side": "west", "name": "@seat.assault", "if_empty": "support" }`. `if_empty` is another seat, `"ai"` or `"leave_out"`. Without it the groups go to the player on that side whose role has the fewest. A seat is a role, and can say much more: see [Roles](#roles) |
| `places` | `{ "at": [40, -120], "radius": 45 }` or `{ "path": [[40, 400], [38, 150]] }`. Two kinds move: `{ "around": "riker", "radius": 30 }` goes where a group or person goes, `{ "seen_by": "lookout", "radius": 40 }` is where that group last noticed an enemy. Nobody can start in one, and the briefing can't draw it. Only the editor shows the `name` of a place; players read the text of a `mark` |
| `groups` | `side`, `units`, `at`, and perhaps `people`, `seat`, `owner`, `order`, `waits`, `rides` (a group they sit in at the start), `prisoner` (`true` with `"owner": "frozen"`: hands up, nobody shoots at them until somebody leads them), `with` (only there if a player picked this, see [Roles](#roles)), `players` (see [Who may give orders](#who-may-give-orders)) |
| `unit_types` | Units of your own, see above |
| `difficulty` | What easy and hard change, or `"none"`: see [Difficulty](#difficulty) |
| `gods_eye` | What the host may do with Gods Eye View in this scenario: see [Gods Eye View](#gods-eye-view) |
| `dismount` | `true`: players have the window of our mod Dismount in this scenario, for the vehicles they lead. Left out, the window and its key rest while it runs. See [words.md](words.md#who-sits-in-a-vehicle) |
| `colours` | `"by_side"`: units that a player can't control look like their own. Left out, they have a friendly colour: see [Who may give orders](#who-may-give-orders) |
| `with_mods`, `saved_as` | Other mods that play along, each with its own data, and how a battle is saved, `"battle"` or `"notes"`: see [companions.md](companions.md) |
| `next` | Another scenario of this pack, by the name of its file: `"next": "the_mill"`. The closing screen offers it after a victory, also if it was won before. In a lobby it leads the host back there with that one chosen, and everybody stays together. In a campaign its own `next` goes first. Without it the next one of the pack that isn't won yet is offered |
| `posts` | Commands that somebody takes over, see below |
| `values` | Switches, numbers and words of this mission, see below |
| `goals` | What has to be done, see below |
| `talks` | What people say, see below |
| `events` | `when`, `do`, and perhaps `stays_true`, `repeat`, `stage`, `off` (starts turned off) |
| `own_steps` | `"fall_back": { "blanks": { "who": "group", "to": "place" }, "do": [...] }`. Inside, `"$who"` is what was filled in |
| `stages` | Chapters. The first is where it begins. An event with a `stage` only listens during it |
| `briefing` | Before the battle: lines and drawings in order. A line with `look` gets a number, which also stands at that place on the map. The goals known from the start and what the player leads are added by themselves. The map shows only where their groups start, where these goals are, and what the briefing names. Shown to somebody who plays alone (not tried in the real game yet, December 2026) |
| `endings`, `ends_by`, `wiped_out` | See below |
| `losses` | `false`: the closing screen leaves out how many men and vehicles each side lost. For a mission whose enemies aren't soldiers of the game, but come from a mod that plays along: the Box can't count those. Say your own numbers in the text of the ending |
| `achievements` | Extras for players to collect, see [Achievements](#achievements) |
| `music` | What plays in the background, see [Sound and pictures](#sound-and-pictures) |
| `radio` | What the mission wishes of the player's radio, see [The player's radio](#the-players-radio) |
| `sounds` | What the surroundings sound like, see [Sounds of the surroundings](#sounds-of-the-surroundings) |
| `hear_from` | `own`: each player hears them as their character, see [Hearing as one's own character](#hearing-as-ones-own-character) |

## Difficulty

The player picks easy, normal or hard before the battle, in a lobby the host. **Every scenario has these levels without saying so.** Normal is always the battle as you made it. What the others change, in percent for each man and vehicle, is in [words.md](words.md#difficulty). Not tried in the real game yet (December 2026), so nobody knows how much they feel like it.

```json
"difficulty": { "easy": { "ours": { "health": 150 } }, "hard": { "theirs": { "accuracy": 140, "health": 120 } } }
```

- `ours` is the side that players lead, `theirs` the other. Every percentage of a [unit type](#unit-types-in-packjson-or-in-a-scenario) can be written, and it counts on top of what a unit type or a person has. Vehicles take only `health` and `speed` from it.
- What stands there for a level replaces what the Box does by itself on that level. `"hard": {}` changes nobody.
- The value `difficulty` tells which level it is, so events, sums and `with` can ask for it: `{ "value": "difficulty", "equals": "hard" }`, `"with": { "difficulty": ["normal", "hard"] }`. No step can change it, and no value of your own can have this name.
- `says` holds a sentence for each level, at most 90 letters: `"says": { "hard": "A second truck comes" }`. The player reads it below the buttons, on the page and in the lobby. Say what is different in your mission. It changes nothing by itself, and a level without one gets the Box's own words.
- `"begins": "easy"` names the level that is chosen at first, on the page and in a lobby. Once the player picks another one, that one stays for this scenario, and it changes nothing for others. Without `begins` the level that was picked last anywhere is chosen.
- `"difficulty": "none"` means that there is only normal. The same goes for players against each other.
- A dry run picks with `"chosen": { "difficulty": "hard" }`. Write one for each level on which other groups or events are there.

## Achievements

Extras for players to collect. They are optional, never decide a battle, and have nothing to do with Steam's achievements. Tried outside the real game only (December 2026).

```json
"achievements": {
  "clean_hands": { "title": "Everybody comes home", "about": "Win without losing a man.", "ending": "won", "lost_at_most": 0 },
  "fast_bridge": { "title": "Before breakfast", "about": "Take the bridge within ten minutes, on hard.", "goal": "bridge", "within": "10:00", "level": "hard" },
  "old_well": { "title": "The old well", "about": "Find what lies in the well.", "secret": true }
}
```

- **What gives it:** a `goal` when it is done, an `ending` (`won` is every victory, `lost` every defeat), or the step `{ "award": "old_well" }` in an event. With `goal` and `ending` it takes both, at the end.
- **Limits:** `within` (time of the battle), `level` (this difficulty or a harder one) and `lost_at_most` (men of the side). They count at the moment it would be earned, also for `award`.
- **`secret`:** until somebody has it, the page only says that there is one more.
- **Who earns it:** everybody who plays on one side together. Between sides, a goal gives it to the side whose goal it is, and an ending to the sides that have won or lost by it. `award` gives it to everybody, or with `to` to one side or one role. Only those who earn it have it afterwards.
- **What players see:** a line on the screen when it is earned, a list on the closing screen, and "Achievements 2 / 6" on the Scenarios page. Each player's own PC remembers it, by the name in the file, so a renamed one has to be earned anew. Trying a mission from the editor earns nothing. What the host changes with Gods Eye View doesn't take one away.
- A scenario has at most 50.

## Gods Eye View

Whoever plays alone, or the host of a lobby, can change the running battle from above. **Every scenario allows it without saying so.** Not tried in the real game yet (December 2026).

```json
"gods_eye": ["units", "messages"]
```

- `"no"` forbids it, for example because a surprise or a puzzle would be spoiled. A list allows only these parts, which are in [words.md](words.md#gods-eye-view). [Limits](#limits) allow single things for a price.
- It is about fairness, not a lock: whoever has the file can change it.
- A role can have a `gods_eye` of its own: see [Roles that lead from above](#roles-that-lead-from-above).
- In a lobby it stays off until the host switches it on, and nobody is in such a battle without having agreed: see [together.md](together.md#gods-eye-view).

### Limits

For missions in which leading from above is the game itself: only so many men, only so many shells. In place of `"yes"` or a list stands an object, in the scenario or in a role.

```json
"values": { "infantry": { "type": "number", "start": 60, "least": 0, "most": 60 } },
"gods_eye": "no",
"seats": {
  "first": { "side": "west", "name": "First Squad" },
  "above": { "name": "Somebody up there", "gods_eye": {
    "resources": { "infantry": { "name": "Infantry", "sign": "men" } },
    "can": {
      "squads": { "do": "bring", "units": ["rifles", "mg"], "side": "west", "costs": { "infantry": 1 }, "for_each": "man",
                  "places": ["wall", "farm"], "led_by": { "wall": "first", "farm": "ai" }, "enemy_at_least": 30 },
      "smoke":  { "do": "smoke", "for": "0:25", "most": 2, "rest": "1:00" }
    }
  } }
}
```

- **Only what stands under `can` is there.** The rest isn't shown, and is refused. Looking around is always possible. All fields are in [words.md](words.md#limits).
- **A resource is a number of the scenario** with `least` 0. So `add` gives and takes, `{ "is": "=infantry < 10" }` asks, `{infantry}` stands in texts, and a save keeps it. `each_minute` goes by battle time and stands still in a pause. If two roles name the same resource, it is one number for both and comes back once; the larger `each_minute` counts.
- **Orders** (`"do": "order"`) go only to those who were brought in for this role, to whoever it has given an order before, and to the player's own men.
- **Limits in a role are that role's own,** also what it has used up. Limits in the scenario are one pool for everybody who has Gods Eye View without a role for it.
- **A role with limits doesn't take the free Gods Eye View from the host.** Write `"gods_eye": "no"` in the scenario if nobody else should have it.
- **When nobody is left:** men who could still be sent don't keep the battle going. Without `"wiped_out": "goes_on"` it is lost 10 seconds after the players have nobody left to lead. With it, let an event say when it is lost.
- **Taking back** gives back what was paid.
- **A help of your own** needs no word here: a `called` event for this role, with a condition such as `=supplies >= 20`, and `add` with -20 as its first step.
- **Harder or easier:** `set` the number at the start, by the value `difficulty`.

## Who may give orders

`players` in a group says whether people can choose it in battle and give it orders. It is about their orders only; `owner` still says who leads it at the start.

| `players` | Meaning |
| --- | --- |
| Left out | Only while its `owner` is `player` |
| `true` | Every player of its side, whoever leads it. The first order of a player takes it over: what the story or the AI had told it counts no longer, and it belongs to the players until a step gives it something else to do. With a `seat`, only the player in that seat, once it is handed to them |
| `false` | Nobody, even if its `owner` is `player`. An order that comes anyway is taken back within about half a second |

The step `may_lead` changes it during the battle. That stays so for a group that is sent `anew`. `frozen` groups can't be chosen whatever it says. On a side that nobody plays it means nothing. Tried outside the game only (December 2026).

**Colours.** A unit on the player's own side that they can't control at the moment has a friendly colour and a frame on its sign, in the list of units and on the small map. That is a friend's unit, one that the AI or the story leads, or one that is frozen. It changes within a second when control changes, and each player sees it from their own seat. The colour is yellow, the game's own for a second player, or another of the game's player colours if a side of the battle has nearly the same one. Units of other sides keep their side's colour, also frozen ones: there are no neutral units, so somebody who belongs to nobody has the colour of the side they are on. `"colours": "by_side"` in the scenario turns it off, for a mission in which players shouldn't be able to tell. Not tried in the real game yet (December 2026).

## Roles

Every seat is a role: a character, a class, a faction, whatever the scenario needs. Two against one or one against the AI is as good as three beside each other. `side` and `name` are enough. The rest is what players read before they take it, and what they can pick inside of it. The lobby shows all of it (not tried in the real game yet, December 2026).

```json
"seats": {
  "riker": {
    "side": "west", "name": "@role.riker", "kind": "@kind.character",
    "about": ["@role.riker.about", "@role.riker.past"], "person": "riker",
    "troops": "@role.riker.troops", "wins": "@role.riker.wins", "strong": "@role.riker.strong", "weak": "@role.riker.weak",
    "if_empty": "ai",
    "choices": {
      "brings": {
        "name": "@brings", "value": "brings",
        "of": { "medic": { "name": "@brings.medic", "about": "@brings.medic.about" }, "engineers": { "name": "@brings.engineers" } }
      }
    }
  }
},
"values": { "brings": { "type": "word", "start": "medic", "of": ["medic", "engineers"] } },
"groups": {
  "medics":   { "side": "west", "units": ["medic"], "at": "camp", "seat": "riker", "with": { "brings": "medic" } },
  "builders": { "side": "west", "units": ["engineers"], "at": "camp", "seat": "riker", "with": { "brings": "engineers" } }
}
```

- What each field means and how long it may be is in [words.md](words.md#seats).
- **A choice fills a value** of the type `word` before the battle, and its answers are exactly the words of this value. Each choice has a value of its own. What the value has as `start` counts when nobody has the role or nothing was picked.
- **`with`** on a group: it is only there if this was picked. A list allows several answers, and with several values all of them have to fit. It looks at the start of the battle only: setting the value later neither brings nor takes a group. A group that isn't there counts like one that was never sent: `alive` and `gone` are both untrue, `men` is 0, and orders and `send` do nothing.
- Events can ask for the value like for any other: `{ "value": "brings", "equals": "engineers" }`.
- At most 12 roles, on one side or on two, in any numbers: four together against the AI, or seven against one. **At most 10 people play in a match.** For roles without a player `if_empty` counts.
- The texts of all roles are on every player's computer, so none of them is secret.
- A dry run picks with `"chosen": { "brings": "engineers" }`. Without it, the start of each value counts.

`dev/tests/roles` is a small example.

### Roles that lead from above

Tried outside the game only (December 2026).

```json
"gods_eye": "no",
"seats": {
  "riker": { "side": "west", "name": "Commander Riker" },
  "god":   { "name": "Game master", "gods_eye": ["units", "messages"], "host": true }
}
```

- **`gods_eye`** in a role gives Gods Eye View to whoever has it: `"yes"`, a list of parts, or [limits](#limits). For them it goes before `gods_eye` of the scenario. So here nobody else has it, not even a host in another role.
- **Without a `side`** the role leads nobody. That works only together with `gods_eye`. No group can have it as its `seat`, and no `if_empty` can name it. The battle begins for its player in Gods Eye View, as it does for whoever has a side but nobody of their own to lead there.
- It counts for nothing on the field: it neither wins nor loses, and nobody waits for it. A question to `everyone` goes to those with a side, unless nobody else is there. The closing screen says who won. An achievement for everyone or for a side isn't theirs, only one that is given to this role. If only such roles are played, no side loses because nobody of it is left, and groups of the players are led by the AI.
- With a `side` and `gods_eye` it is both: a role with soldiers that can also change the battle.
- **`"host": true`** is for the role that belongs to the host of a lobby. They get it first, and others only if the host gives it to them. One role at most. It doesn't need `gods_eye`.
- Alone, the player picks on the page as whom they play: as the first role with a side, or as one with `gods_eye`.
- While they look from above, their numbers and `called` triggers stand under **Mission** in the panel at the left.
- With others nothing changes about the question: Gods Eye View is only on if everybody has agreed.

## Values

```json
"values": {
  "alarm": { "type": "switch", "start": false },
  "waves": { "type": "number", "start": 0, "least": 0, "most": 5 },
  "way":   { "type": "word", "start": "north", "of": ["north", "south"] }
}
```

A campaign's `remember` is written the same way (an entry there may also have a `name`, which only the editor shows), and its values are used the same way in every mission of it. No name may be in both. When a scenario of a campaign is played by itself, remembered values have their start value, unless the campaign goes on with it.

**Who died stays dead** if the campaign says so: `"carry": { "people": ["orlov"], "if_dead": "gone" }`. Those who aren't in the list are always back.

- `gone`: dead for the rest of the campaign. A nameless soldier takes their place, or nobody if they have a `class`. A group of nobody else isn't there. Their lines are said by whoever is in `if_dead`, and a goal to keep them alive doesn't open. `dead` is true of them from the start, so an event that mourns them should wait for such a goal to have `failed`.
- `replaced`: the same, but somebody without a name also comes for a person with a `class`.
- `wounded`: they were only wounded, and are back.

A line or drawing of the `briefing` can depend on what happened: `"if": { "value": "trucks_saved", "at_least": 3 }`, asked like in `next`. For "didn't happen", write `"equals": false`. It can also ask for the level: `"if": { "value": "difficulty", "equals": "hard" }`.

Where a mission leads is in `next`: `{ "ended": "won", "to": "second" }`. `ended` is `won`, `lost` or the name of an ending, and what is written for that very ending goes first. With `"if": { "value": "trucks_saved", "at_least": 3 }` a way holds only then, asked like the condition `value`. The first way that fits counts, so put the one without `if` last.

## Events

They can also be read and written as a script, see [script.md](script.md).

- An event runs when its condition **becomes** true, and once. `"repeat": { "most": 3, "rest": "1:30" }` lets it run again when the condition is true once more or still. The rest counts from the beginning of the last run, and all its steps have to be through, also those with `meanwhile`. A `wait_until` without `give_up` can hold that up for ever, so the checker warns about it. Without `most` there is no end.
- `"stays_true": "0:10"` beside `when`: the condition has to hold that long without a break. It isn't the same as a `wait` in the steps.
- "10 seconds after the alarm" is `"when": { "value": "alarm" }, "stays_true": "0:10"`.
- `"$it"` in a step is the group that set the event off: the one in the first condition that is met. With `enters` and a side, it is the first group of that side in the place.

## Steps inside steps

```json
{ "if": { "alive": "lookout" }, "then": [ ... ], "else": [ ... ] }
{ "repeat": [ ... ], "times": 5, "as": "i" }
{ "each": ["guards", "reserve"], "as": "g", "do": [ { "order": "$g", "do": "hold", "place": "mill" } ] }
{ "while": { "alive": "guards" }, "do": [ ... ] }
{ "let": "left", "to": "=3 - lost_posts" }
```

- `if` asks once, now. `while` asks before every round, rests at least a quarter of a second between two rounds, and ends after 1,000. `repeat` goes up to 100 times.
- `each` takes a list, or `{ "of": "east" }` for all groups of a side that are on the field and have somebody left.
- `{ "break": true }` leaves the nearest repetition, `{ "return": true }` the event or own step. Nothing may stand after them. `{ "aside": [ ... ] }` holds steps that never run.
- What `as` and `let` name can be used as `$i`, `$g` or `$left` in the steps after it, **inside the same list and the lists in it**. It can't be changed. What changes, or what other events have to see, is a value.
- An `order` with `"and_wait": true` can give a result, too: with `"as": "done"`, `$done` is true if it was carried out.
- An entry with nothing but `note` is a comment. `note` can stand anywhere, and events and own steps may have a `name` and a `folder`, talks a `name`, for the maker's lists. None of these change what happens. `desk` holds where the maker put things in the editor's window, and what each clip said when it was recorded ([voices.md](voices.md)).

## Sums

A text that begins with `=` is a sum, wherever a number, a time (then in seconds) or true/false is expected: `{ "wait": "=30 + 10 * wave" }`, `{ "is": "=men(\"platoon\") > waves + 1" }`. In texts for players, `=` is an ordinary letter.

- In it: numbers, `true`, `false`, words in quotes, values and results by their name, `+ - * / %`, `== ~= < <= > >=`, `and or not`, `men("group")`, `vehicles("group")`, `men_at_start("group")`, `vehicles_at_start("group")`, `men_lost("group")`, `vehicles_lost("group")`, `players("side")`, `math.min`, `math.max`, `math.floor`, `math.abs`, `math.random(1, 6)`.
- A number by itself is neither true nor false: write `waves > 0`.
- Dividing by zero gives 0. No sum gives more than 1,000,000 or less than minus that.
- `math.random` can't stand in a condition that is asked again and again (`when`, `wait_until`, `while`). Use `chance`, or throw the dice in a `let`.

## Numbers and countdowns on the screen

```json
{ "countdown": "time_left", "for": "5:00" },
{ "show": "time_left", "text": "@well.time_left", "like": "time" },
{ "wait_until": { "ran_out": "time_left" } },
{ "hide": "time_left" }
```

- `time_left` is a number in `values`. While it counts down, steps can change it with `add` and `set`: a minute more is `{ "add": "time_left", "by": 60 }`. After 0 it stays there until another `countdown` begins.
- `show` keeps any number up to date on the screen, also one that nothing counts down, such as `{ "show": "saved", "text": "@well.saved", "of": 12 }`.
- **Values in texts:** `"Wave {waves} is coming"` shows the number that `waves` has at that moment, and `{time_left:time}` writes seconds as minutes and seconds. That works in everything players read during the battle: titles, talks, questions, goals, words on the map and endings. A goal is brought up to date when the value changes, the others keep what they said. It has to be a number or a word from `values` or `remember`, not a result of a step.

## What the player can call for

```json
"smoke": {
  "when": { "all": [{ "called": "@well.smoke" }, { "alive": "mortar_team" }] },
  "repeat": { "rest": "2:00", "most": 3 },
  "do": [{ "smoke": "ridge", "for": "0:40" }]
}
```

- `called` puts a button beside the goals. When a player presses it, the event runs.
- Everything else comes from the event: `repeat` says how often and how soon again, `stage` and `off` when it is there at all. While something else in `when` isn't true, here because the mortar team is dead, the button can't be pressed.
- With `"to"` only one seat or side has the button. In a match any of its players can press, and it counts for all of them.
- It only stands in `when`, once in an event, not inside of `not` and not with `stays_true`. A scenario can have 6.

## Counting a group

- Men count who can fight: not the dead, the badly wounded or those who gave up. A medic can bring someone back, so `gone` and `half` can stop being true. An event that ran stays run. Where a short dip shouldn't count, add `stays_true`.
- A group with only vehicles is counted in vehicles, also for `gone`, `half` and `share`.
- Nothing is true of a group before it was sent, not even `gone` or `half`.
- `gone`, `half`, `alive`, `men`, `vehicles`, the same in sums, and the goal `destroy` also take a side. Then all of its groups that are on the field count together.
- `{ "send": "wave", "anew": true }` brings a group once more when nobody of it is left. `men` and `men_at_start` then count the new ones, `men_lost` everybody who has fallen so far. A group with `people` can't come again.
- A goal to `destroy` a side or a list stays open while an event may still send one of its groups. With an event that sends them again without an end, it is never done.

## Who plays

`{ "played": "medic" }` asks whether a player has a seat or role now, and `{ "players": "west", "at_most": 1 }` how many a side has. In sums it is `players("west")`. Players can come and go during a battle, so ask when it matters, such as just before a wave is sent.

## Posts

```json
"posts": { "east_command": { "side": "east", "held_by": ["riker", "voss"], "takes": "0:20", "leads": ["guards"], "while_vacant": "hold" } }
```

A post is a command that somebody takes over. The first of `held_by` who can has it at the start. Whoever is dead, has given up or isn't on the field is out at once, and whoever is badly wounded after `takes`. After another `takes`, the next one who can has it. Nobody gets a post back. If nobody is left, it stays vacant.

With `"while_vacant": "hold"`, the groups of `leads` that the AI leads stop where they are, and go on when somebody takes over. Each stops only once for a gap, so the story can order it about in the meantime and then keeps it. `vacant` and `held` ask about a post.

## Ready-made steps

The Box comes with some own steps, such as `take_a_look` and `counter_attack`: [words.md](words.md) lists them. A scenario uses them like its own, `{ "use": "fall_back", "who": "guards", "to": "ridge" }`. If it has one with the same name, that one counts.

## Noticing

- `notices` asks what soldiers know: `seen` is in sight, `heard` also what they only know roughly. They forget it after some seconds, so an event that needs them to be sure has `stays_true`.
- In an event whose `when` has `notices` (not inside of a `not`), the steps know `$seen`, the group that was noticed, and `$seen_at`, where. That spot stays where it is, and stands wherever a step wants a place. If the event came about in another way, a step with `$seen` is left out, and the log says so.
- `$it` is the group that noticed. `warn` tells the others what `$it` knows, so it needs an event that a group set off.
- `resume` gives a group the order back that it had before the last one, once.
- `nearest` and `pick` give nothing if no group fits. Ask with `if` before using the result.
- At most 60 groups and people are watched for what they notice. A side counts with all its groups.

## Goals

```json
"take_bridge": { "do": "take", "place": "bridge", "text": "@bridge.take" },
"hold_bridge": { "do": "hold", "place": "bridge", "for": "5:00", "after": "take_bridge", "text": "@bridge.hold" },
"save_orlov":  { "do": "keep_alive", "person": "orlov", "optional": true, "text": "@bridge.orlov" }
```

A goal opens at the start, or when the one in `after` is done, or with `"waits": true` when an event starts it. `heard_by` is a side or seat, if not the whole side of the players. `side` says whose goal it is, see [Players against each other](#players-against-each-other). The steps `start`, `finish`, `fail` and `drop` work with every goal. `drop` is for one that no longer matters: it leaves the list, and a goal that waits for it in `after` doesn't count either, unless a step starts it. A `story` goal with `"unless_failed": true` is for what players mustn't do or lose, such as "Stay unseen": an event fails it, and otherwise it is done when the battle ends. A `story` goal may have a `place`, which decides nothing: it puts the sign there while the goal is open.

## How it ends

- **`"ends_by": "goals"`**, the default: `won` when every goal that isn't `optional` is done (`keep_alive` counts as done while they live, and a `story` goal with `unless_failed` while nothing has failed it, if there is another goal; one with `once_open` counts only from the moment a step opens it), `lost` as soon as one has failed. An `end` step works too, and earlier.
- **`"ends_by": "events"`**: only an `end` step ends it.
- When the goals decide, the steps and talks that this set off are finished first, for at most a minute. So an event on the last goal can still say something, or choose another ending with `end`.
- In both, it is `lost` when no player has anyone left to lead and nobody is still to come, 10 seconds after the last steps are finished. A group that the story or the AI leads doesn't keep a player in the battle, unless an event can still hand it to them. An event that waits for something that can't happen any more, such as a goal only the dead could reach, doesn't count. `"wiped_out": "goes_on"` turns all of this off. If the host of Gods Eye View took them away, it waits until the host goes back to their team.
- `won` and `lost` always exist. Others are declared:

```json
"endings": { "won_at_a_price": { "result": "won", "title": "@end.price.title", "text": "@end.price" } }
```

The `why` of an `end` step is shown instead of the ending's own `text`.

## Players against each other

If two or more sides have `"led_by": "players"`, people play against each other. Nothing changes for scenarios with one such side. Six sides is the most the game can carry, and each fights all others, so there are teams, up to six people who play everyone for themselves, or anything in between. More people than six can't be against each other one by one. Sides that aren't led by people (`ai`, `story`) count among the six.

A scenario needs no enemy: with one side in `sides` it is only about its goals and triggers.

```json
"sides": { "west": { "led_by": "players" }, "east": { "led_by": "players" } },
"goals": {
  "west_holds": { "do": "hold", "side": "west", "place": "mill", "for": "3:00", "text": "@mill.west" },
  "east_holds": { "do": "hold", "side": "east", "place": "mill", "for": "3:00", "text": "@mill.east" }
}
```

- **Every goal has a `side`.** `take`, `hold`, `reach` and `survive` ask about this side, and only its players see the goal.
- **With `ends_by: goals`** a side wins when all of its goals are done. If one of them fails, the other side wins, or with more than two this side is out. So one side may also have no goal that counts, and win by stopping the others.
- **A side without anybody left to lead has lost,** by the same rules as with one side.
- **With more than two sides that people lead, the last one that is left wins,** or the first with all its goals done. A side that is out keeps its men on the field, led by the AI, its open goals have failed, and its players watch the rest. Everybody reads who is out. For "Be the last one left" give each side a goal with `"do": "story"` that no event finishes: whoever wins has done it.
- **Nobody wins** if several sides reach this at the same moment, or if none has anybody left.
- **An `end` step names the side:** `{ "end": "won", "side": "west" }`. The others get the opposite. With more than two sides left, `{ "end": "lost", "side": "west" }` only puts that one out, and the battle goes on. `{ "end": "lost" }` without a side: nobody wins. An entry in `endings` can have a `side` as well; the one in the step goes before it.
- Each player reads their own `won` or `lost`, with the title and text from `endings`. An ending with another name has one title and text for everybody.
- **Say who sees what.** `card`, `mark` and `look` take `"to"`, talks `heard_by`: a side, a seat or `"everyone"`. Without it every side gets it, and the checker warns. A question needs `asked`.
- There is one line of talks for the whole battle. While one side is asked something, the talks of the others wait. So keep `within` short.
- All texts are on every player's computer, and the host's computer knows everything. So nothing is secret from somebody who looks for it.
- A mission of a campaign has only one side led by players.
- In a dry run, `"expect": { "winner": "west" }` or `"nobody"`.

`dev/tests/two_sides` is a small example. None of this was tried in the real game yet (December 2026).

## Talks

```json
"bridge_taken": {
  "kind": "story",
  "heard_by": "west",
  "lines": [
    { "who": "orlov", "say": "@talk.taken.1", "by": "radio" },
    { "who": "hale", "say": "@talk.taken.2", "by": "radio", "look": "ridge", "voice": "media/taken_2.ogg" }
  ],
  "then_ask": {
    "text": "@ask.charges", "within": "0:30", "asked": "west",
    "choices": [
      { "say": "@ask.charges.yes", "set": { "bridge_blown": true } },
      { "say": "@ask.charges.no", "set": { "bridge_blown": false }, "otherwise": true }
    ]
  }
}
```

- `kind`: `story` waits its turn and is never dropped. `battle` goes before chatter and is dropped when it is 10 seconds late. `chatter` is only said when nobody else speaks, and is dropped otherwise.
- `by`: `radio`, `near`, `shout` or `thought`.
- One person speaks at a time. A line stays for the length of its recording, or for text alone 1.5 seconds and 0.06 for each letter. A Chinese, Japanese or Korean sign counts as two.
- `asked` is a seat, or a side that votes. If nobody has this seat, whoever leads its groups is asked, as `if_empty` says. The same goes for everything else that is meant for one seat: talks, `card`, `mark`, `look`, `show` and `called`. `otherwise` marks the answer that counts when nobody chooses or it's a tie without the host.
- A line's fixed name is its talk and number: `bridge_taken` 2.

## Sound and pictures

Everything to hear and see lies in `media/`. None of it was tried in the real game yet (December 2026).

```json
"music": {
  "night":  { "file": "media/night.ogg", "for": ["briefing", "battle"], "loudness": 60 },
  "attack": { "file": "media/attack.ogg" },
  "home":   { "file": "media/home.ogg", "for": "won", "once": true },
  "march":  { "files": ["media/a.ogg", "media/b.ogg", "media/c.ogg"], "shuffle": true, "pause": "1:00" }
}
```

- **Recordings:** `"voice": "media/taken_2.ogg"` in a line of a talk or of the briefing. A recording lasts at most 3 minutes. With `"by": "radio"` it sounds like a radio, so record it plainly. If somebody else says the line because its speaker is dead, only the text is there.
- **Noises, as in an old game:** `"talking"` says how lines are heard, at the top level of the scenario, for a person, or in a line of a talk or the briefing. The line counts first, then whoever speaks, then the scenario.

  | `talking` | What is heard |
  | --- | --- |
  | `voices` | The recording of the line. Without one it is only read. This counts when nothing is said. |
  | `noises` | A short noise for each syllable, while the text types itself. A recording isn't played. |
  | `mixed` | The recording where there is one, noises everywhere else |
  | `text` | Nothing |

  A person can have `"noise"` (`mumble`, `gruff`, `squeak`, `whisper`, `soft`, `blip`, `robot` or `teletype`) and `"noise_pitch"` (50 to 200, in percent). Left out, both are worked out from the person's short name, and nobody gets noises like those of somebody else as long as there are others left, which is for sixteen people. People of the pack come first, so they sound the same in all its missions. The Box makes the noises itself, so a pack needs no file for them. They don't change how long a line stays. If somebody else says the line because its speaker is dead, the noises are theirs.
- **In the briefing** the recordings play one after the other. The player can stop them or begin before the end.
- **An ending** can have a `voice`, too, which reads its `text` aloud. It stays silent when the `end` step gave another `why`.
- **Music:** `for` lets it begin by itself, for the `briefing`, the `battle` or an ending. The step `{ "music": "attack", "fade": "0:04" }` changes it, and `{ "music": "none" }` ends it. It begins again when it is over, unless it has `once`, and gets softer while somebody speaks. What plays in the battle ends with it.
- **A queue:** `files` in place of `file`, 1 to 20 of them, which play one after the other and then from the start again. `shuffle` gives them another order each round, never the same track twice running, and the same for all players. Between two tracks there is nothing, a `fade` in which one goes over into the next (at most 20 seconds), or a `pause` (at most 10 minutes). A file that is missing on somebody's computer is left out there. `once` ends it after the last track. A queue that begins once more, such as after a fight, does so with its next track, unless it has `once`.
- **Changing it from a trigger:** the step `music` changes at once. With `"after": true` it waits for the end of the track that plays, not of the whole queue, and several of them line up. With `"back": true` it plays once, and then what was there before goes on where it was. `{ "next_track": true }` goes on to the next one. `{ "music_loudness": 40 }` makes all music softer until another such step.
- **Joining late and loading:** whoever comes later is at about the same place of the same track. Music goes on in a pause of the battle, so it can be off by as long as the pauses were.
- **Faces:** `"picture": "media/orlov.png"` for a person or a [role](#roles). The frame is a little higher than wide, and what sticks out is cut off. 512 pixels are enough: larger ones are made smaller, and more than 2048 isn't allowed.
- **The text always counts.** Players may turn voices off, wait for the files, or not hear well. So never let somebody say something that isn't in the text.
- **Louder, softer, shorter:** `clips` in `pack.json` says how a sound is played, without changing the file:

  ```json
  "clips": { "media/taken_2.ogg": { "gain": 3.5, "from": 0.4, "to": 5.2 } }
  ```

  `gain` is how much louder (or, below 0, softer) it gets, from -24 to 12 decibels, and counts wherever the sound is used. `from` and `to` are seconds of the file and cut off silence. They count for recordings, not for music. All three are optional. What makes no sense there is left out, and the maker gets a warning. The editor writes this by itself for recordings that come in.
- **Files:** `.png` for pictures. Sounds are Ogg Vorbis (`.ogg`), `.mp3`, `.wav` or `.qoa` ([Quite OK Audio](https://qoaformat.org)), with one or two channels, up to 20 MB each. The ending has to fit what is inside: an Opus sound called `.ogg` doesn't work. A `.wav` holds plain samples with 8, 16, 24 or 32 bits, and is about ten times larger than an `.ogg` or `.mp3`. A `.qoa` is about a fifth of a `.wav`, in an open format that few programs for sounds know: `box.gd -- wav <pack folder> <folder>` turns those of a pack back into `.wav`, to work on them. The editor also takes `.m4a`, `.flac` and `.aiff`, and turns these and every `.wav` into a `.qoa`. For joining players, a sound may have 4 MB and a picture 2 MB, see [Sending it](#sending-it-to-joining-players).
- **Only use what you may pass on:** your own recordings, or files whose licence allows it. Name the source in a `.txt` in the pack.

### The player's radio

Whoever has the mod Defilade - Radio hears music of their own. A mission can ask to play its music in its place. All of this may be left out:

```json
"radio": { "take_over": true, "hide_widget": false, "station": "night", "name": "Night watch", "dial": 54.5 }
```

- `take_over`: whether the mission's `music` may play there. Left out, a mission with music asks. With `false` nobody who has the radio hears its music.
- `hide_widget`: the radio is off the screen from the beginning.
- `station`: one entry of `music` that players find on their dial while the mission runs. `name` is at most 40 letters, and the mission's title without one. `dial` is a wish from 30 to 87.5 in steps of 0.5.
- **From a trigger:** `{ "music": "radio" }` lets the player's own radio go on until the next music. `{ "radio_widget": "hidden" }` hides the radio, `"shown"` brings it back, `"locked"` shows it without the button for the next song. Both take `to`.
- **The player decides.** They are asked once for all of it, no answer is a no, and they can take the radio back at any time. After a no only the music is silent. No condition can ask for the answer, because everybody in a match answers for themselves.

Tried outside the game only (December 2026).

## Sounds of the surroundings

Rain, a siren in the town, guns behind the hills: many can play at the same time, beside music and voices. Not tried in the real game yet, and nobody has listened to it (December 2026).

```json
"sounds": {
  "rain":    { "file": "media/rain.ogg", "loudness": 40, "repeat": true, "for": ["briefing", "battle"] },
  "thunder": { "files": ["media/thunder_1.ogg", "media/thunder_2.ogg"], "shuffle": true, "repeat": true, "pause": "0:20", "pause_up_to": "0:50", "for": "battle" },
  "siren":   { "file": "media/siren.ogg", "at": "town", "reach": 400, "repeat": 3 }
}
```

- **By itself or by an event:** `for` as for music. The step `{ "sound": "siren", "delay": "0:03" }` plays one, and the next step doesn't wait for it. `{ "stop_sound": "siren", "fade": "0:04" }` ends it, `{ "stop_sound": "all" }` ends everything.
- **A queue:** `files` holds up to 12, played one after the other. `shuffle` mixes them, `one` plays only one of them each time, picked at random. `repeat` begins from the front again: `true` until it is stopped, or a number of times. `pause` is the silence between two, and with `pause_up_to` a random time between both. One file with `repeat` and no pause goes on without a gap, if the recording itself fits together at its ends.
- **At a place:** with `at` it comes from there. It is loudest inside of the place and can't be heard any more `reach` metres away from its edge (200 unless you say otherwise). What counts is where the player looks, and from high above it is softer. `at` in the step goes before that of the entry, so one sound can play in several places. From a place that goes along with somebody, the sound goes along, too.
- **Louder and softer:** the step for a sound that is already going on without end at this place only changes its loudness: `{ "sound": "rain", "loudness": 90, "fade": "0:20" }`.
- **In the battle's time:** delays and pauses go by the battle's clock, and everything waits while it stands still. After loading, and for somebody who joins late, it goes on where it is.
- **The same for everybody:** what is random comes from one number that the host tells, so all players hear the same thunder. `to` lets only one side or seat hear it.
- **In a briefing and at the end** there is no battlefield to listen on, so sounds are heard without their place.
- At most 16 can be heard at once. If there are more, the softest wait. Players have a volume of their own for them, so no event may count on somebody hearing a sound.

### Kinds of sounds

Steps, shots, a door, breaking glass: such sounds come from many places and at any moment, often from files that were recorded very differently. `kind` brings them all into one form. Not tried in the real game yet, and nobody has listened to it (December 2026).

```json
"window": { "files": ["media/glass_1.wav", "media/glass_2.wav"], "kind": "breaking", "at": "house" }
```

- **What a kind fills in:** `loudness`, `reach` and `vary`, each only where the entry leaves it out. The kinds and their numbers are in [words.md](words.md#kinds-of-sounds).
- **Never the same twice:** each time one of the `files` is played, and never the one from before if there are several. `"one": false` or `shuffle` plays all of them, as without a kind. `vary` makes each up to so many percent softer, and up to so many higher or lower (never by more than a fifth lower or a quarter higher).
- **Never too many:** of each kind only a few are heard at once. If there are more, the softest for this player goes. The same sound from the same spot in the same moment counts as one.
- **Files that fit:** `box.gd -- even <pack folder>` cuts the silence off the files and makes them as loud as others of their kind. The editor does it by itself. It is written under `clips` in `pack.json`, so the files never change, and what stands there already stays (`--again` works it out anew). A file that something else plays, too, is left alone.
- One that goes on until it is stopped, such as an engine with `repeat`, keeps its ends, or the loop would have a gap. Limits and changes don't count for it.
- What a player hears differs with where they look. So no event may count on a sound having been heard.

A sound without a `kind` is played as it always was.

**Who in the battle hears it:** `carries` says how many metres from there people notice a sound, and the condition `{ "hears": "guards", "sound": "window" }` asks for it. The kind fills it in, and a sound without a kind can have it, too. It goes by the distance alone: walls and noise don't count, and whether a player heard it doesn't matter. The guards do nothing by themselves, that is what the event is for. The game's own soldiers and shots make no such sounds.

### Hearing as one's own character

`"hear_from": "own"` in the scenario: each player hears the sounds at places from where the person of their role stands, and no longer from where they look. That is the `person` of their [seat](#roles), or else the first in `people` of a group with that seat. Marks around this person show from which side a sound with a `kind` comes. Not tried in the real game yet (December 2026).

- There are six signs: steps, a voice, a creature, something that breaks, a shot and an engine. Up to six marks stand there at once, and the same sign from the same side is one. The louder it arrives, the clearer the mark. The farther away, the wider, because then the side is less certain.
- Whoever plays without sound sees the marks all the same. A mark shows where something is, also behind a wall, so give no `kind` to a sound that shouldn't give it away.
- The setting "Hear from your character" (on at first) turns off both for a player: then the camera counts again and there are no marks. So nothing in a mission may depend on them.
- While that person isn't there, or without one, the camera counts. On the PC of a joined player the person has to have a `sign` that they see, because otherwise that PC doesn't know where they are.
- Other mods can use all of it: [sounds-for-mods.md](sounds-for-mods.md).

## Dry runs

`dry/<name>.json` plays the events without a battle. Groups do what they are ordered and nobody fights, so you say who dies and when.

```json
{
  "scenario": "bridge", "seed": 1, "minutes": 20, "travel": "0:30",
  "then": [
    { "at": "3:00", "kill": "guards" },
    { "at": "4:00", "kill": "platoon", "leave": 5 },
    { "at": "5:00", "put": "platoon", "place": "bridge" },
    { "at": "6:00", "die": "orlov" }
  ],
  "answers": { "bridge_taken": 2 },
  "expect": { "ending": "won", "ran": ["counterattack"], "never": ["they_break"] }
}
```

Nobody notices, shoots, gives up or calls for something by themselves either. For that there are `{ "at": "2:00", "notice": "lookout", "what": "platoon", "how": "seen", "count": 3 }` (`"how": "no"` when they lose sight), `{ "at": "2:10", "shoot_at": "orlov", "for": "0:05" }`, `{ "at": "3:00", "wound": "orlov" }` `{ "at": "3:10", "capture": "guards" }`, `{ "at": "3:30", "run_low": "platoon" }` (until a `resupply`), `{ "at": "3:40", "ruin": "depot" }` (the buildings in that place come down) and `{ "at": "4:00", "call": "smoke" }`, with the name of the event that waits for the call.

**Somebody above** with [limits](#limits) does something and pays for it: `{ "at": "2:00", "above": "squads", "by": "god", "units": ["rifles"], "place": "wall", "as": "helpers" }`. `above` is a name under `can`, `by` the role. Without `by` the limits of the scenario count, or else those of the only role that has such an entry. `units`, `group` and `place` are what the action needs, `side` is somebody else's side, and `as` names the group that comes, so that later lines can speak of it. What the limits don't allow at that moment doesn't happen, and the dry run fails. `"refused": true` expects exactly that. Prices and answers come from `gods_eye/limits.gd`, as in the battle.

A mission of a campaign can be tried with what happened before: `"remember": { "trucks_saved": 2 }` and `"gone": ["orlov"]`. Under `expect`, `remember` says what it has to leave behind. `"achieved": ["clean_hands"]` names achievements that have to be earned by then.

`{ "at": "1:00", "walk": "platoon", "to": "bridge" }` is somebody whom a player leads there, evenly at 2.5 metres in a second, vehicles at 7 (both guessed). `to` is a place, a group or `[x, z]`, and what they pass on the way counts. `put` sets them down there at once.

`story/play_through.gd` writes such a plan by itself: it goes from goal to goal the straight way, presses what triggers wait for, and never lets one of the players' own fall. `box.gd -- through <pack folder>` plays all scenarios so, and "Play it through" in the editor the open one.

`travel` is how long an order takes, 0:30 if nothing is said. With `"distance"` it takes as long as its way: 2.2 metres in a second on foot, 5.6 on wheels and tracks (between hurrying and walking on the editor's ruler, all of it guessed). The editor starts new dry runs like that and also leads everybody around water and cliffs there; `box.gd` does so by what is drawn in the scenario, without the land that the map's code makes. A question without an entry in `answers` gets no answer, so `otherwise` counts.
