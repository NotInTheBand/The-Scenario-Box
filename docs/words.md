# Every word a scenario may use

Made from `scenario_box/format/words.json` by `dev/words_page.py`. Change it there. How the files fit together is in [format.md](format.md).

A `?` marks what can be left out.

## Conditions

Used in `when`, `wait_until`, `if`, `while` and `expect`.

### Time

#### `after`

This much battle time has passed since the start, or since an event last ran. With `since`, it isn't true as long as that event has never run.

| | What goes in | Meaning |
| --- | --- | --- |
| `after` | time | How much battle time. A pause doesn't count. |
| `since`? | event | The event from whose last run the time counts. Left out: from the start of the battle. |

```json
{"after": "0:30", "since": "ambush"}
```
```lua
after(30, "ambush")
```

Noticed: exactly when the time has come.

- **Not:** `after` in the steps, to pause between two of them. **But:** The step `wait`. `after` is a question, not a pause.

### Places

#### `enters`

Men of a group or side are in the place, or this person is. One man is enough unless `share` or `at_least` asks for more. `share` is of those still left. Not true for a group that isn't on the field. If the place goes along with somebody, their own group doesn't count for its side.

| | What goes in | Meaning |
| --- | --- | --- |
| `enters` | place | The place. |
| `who` | who or list | The group, side or person. |
| `share`? | `any` or `half` or `all` (usually `"any"`) | How much of the group has to be there: `any` (one man, the usual), `half` or `all`. Only for a group. |
| `at_least`? | number (1 to 600, usually `1`) | How many men have to be there, instead of `share`. |

```json
{"enters": "bridge", "who": "column", "share": "half"}
```
```lua
enters("bridge", "column", "half")
```

Noticed: within a quarter of a second.

- **Not:** `share` with a side. **But:** `at_least` with a number: nobody knows how many a side will still get.
- **Not:** A place with a radius under 15 metres. **But:** 30 to 60 metres. In a small one, men may never quite stand inside.

#### `holds`

This side has men in the place and no other side does.

| | What goes in | Meaning |
| --- | --- | --- |
| `holds` | place | The place. |
| `side` | side | The side that has it to itself. |

```json
{"holds": "bridge", "side": "west"}
```
```lua
holds("bridge", "west")
```

Noticed: within a quarter of a second.

- **Not:** Only `holds`, for a place that was fought over. **But:** Add `stays_true` beside `when`, such as `"0:15"`. Otherwise one man running through is enough.

#### `ruined`

There are buildings in this place, and none of them stands any more. Buildings of the map count like your own. One of which a part still stands isn't down yet.

| | What goes in | Meaning |
| --- | --- | --- |
| `ruined` | place | The place, such as a small area around the building. |

```json
{"ruined": "depot"}
```
```lua
ruined("depot")
```

Noticed: usually within a quarter of a second.

- **Not:** A place that also reaches the houses next door. **But:** A small area around the one building, or it only comes true when all of them are down.

### Groups

#### `gone`

The group was on the field and has nobody left who can fight. Not true for a group that hasn't been sent yet, or that was removed.

| | What goes in | Meaning |
| --- | --- | --- |
| `gone` | group or side or list | The group. With a side: all of its groups that have come so far. |

```json
{"gone": "guards"}
```
```lua
gone("guards")
```

Noticed: within a quarter of a second.

- **Not:** The story only goes on when a big group is `gone`. **But:** `half`, or `men` with `at_most`. A single man who hides would hold everything up.

#### `half`

Half of the group or less is left, compared with what it had at the start. Stays true when it is gone. Not true for a group that isn't on the field.

| | What goes in | Meaning |
| --- | --- | --- |
| `half` | group or side or list | The group, or a side. |

```json
{"half": "column"}
```
```lua
half("column")
```

Noticed: within a quarter of a second.

#### `alive`

The group is on the field and has somebody left.

| | What goes in | Meaning |
| --- | --- | --- |
| `alive` | group or side or list | The group, or a side. A person's death is asked with `dead`. |

```json
{"alive": "column"}
```
```lua
alive("column")
```

Noticed: within a quarter of a second.

- **Not:** `alive` with a person. **But:** `{"not": {"dead": "riker"}}`, in the script `not dead("riker")`.

#### `men`

The group is on the field and has this many men who can fight.

| | What goes in | Meaning |
| --- | --- | --- |
| `men` | group or side or list | The group, or a side: all of its men together. |
| `at_least`? | number (0 to 600) | This many or more. |
| `at_most`? | number (0 to 600) | This many or fewer. |

```json
{"men": "platoon", "at_most": 6}
```
```lua
men("platoon") <= 6
```

Noticed: within a quarter of a second.

- **Not:** `at_most`: 0 for a group that was never sent. **But:** It isn't true for a group that isn't on the field. Ask for `gone` after sending it.

#### `vehicles`

The group is on the field and has this many vehicles that work.

| | What goes in | Meaning |
| --- | --- | --- |
| `vehicles` | group or side or list | The group, or a side: all of its vehicles together. |
| `at_least`? | number (0 to 600) | This many or more. |
| `at_most`? | number (0 to 600) | This many or fewer. |

```json
{"vehicles": "trucks", "at_least": 3}
```
```lua
vehicles("trucks") >= 3
```

Noticed: within a quarter of a second.

#### `arrived`

The group has carried out the last order it got: it is there, or it has taken the place. A new order makes it untrue until that one is done.

| | What goes in | Meaning |
| --- | --- | --- |
| `arrived` | group | The group. |

```json
{"arrived": "column"}
```
```lua
arrived("column")
```

Noticed: at once.

- **Not:** `arrived` for a player's group. **But:** `enters`. Players go where they like, without orders of yours.

#### `gave_up`

The group couldn't carry out the last order it got. It found no way, took too long, or nobody was left.

| | What goes in | Meaning |
| --- | --- | --- |
| `gave_up` | group | The group. |

```json
{"gave_up": "column"}
```
```lua
gave_up("column")
```

Noticed: at once.

#### `notices`

This group, side or person has noticed an enemy. `seen`: one of them has the enemy in sight. `heard`: they know roughly where one is, from a sound, a shot or a warning, or they saw one a moment ago. Somebody who isn't on the field notices nothing.

| | What goes in | Meaning |
| --- | --- | --- |
| `notices` | who or list | Who notices: a group, a side or a person. |
| `what`? | who or list | Who is noticed: a group, side or person. Left out: any enemy. With one of `lists`, those count that the one group sees that sees the most. |
| `how`? | `heard` or `seen` (usually `"seen"`) | `seen` (the usual) or `heard`, which counts what was seen as well. |
| `at_least`? | number (1 to 20, usually `1`) | How many different enemies they know of. Usually 1. |
| `kind`? | `any` or `men` or `vehicles` (usually `"any"`) | `men`, `vehicles` or `any` (the usual). |

```json
{"notices": "lookout", "what": "west", "how": "seen", "at_least": 3}
```
```lua
notices("lookout", "west", { how = "seen" }) >= 3
```

Noticed: when what they know has changed: usually within a quarter of a second, up to about 1.5 seconds in a very big fight. Seconds of silence make them forget.

- **Not:** `notices` with the enemy's name first. **But:** First who notices, then who is noticed: `notices("lookout", "west")`.
- **Not:** A lookout far from where the enemy comes by. **But:** Soldiers don't see across the map, and walls, woods, smoke and darkness hide people. Put them close.
- **Not:** `notices` for a `frozen` group. **But:** They don't look around. Give it to the story, with the order `hold`.

#### `shot_at`

Bullets hit them or passed close by in the last 3 seconds, whether they know the shooter or not.

| | What goes in | Meaning |
| --- | --- | --- |
| `shot_at` | who or list | A group, a side or a person. |

```json
{"shot_at": "patrol"}
```
```lua
shot_at("patrol")
```

Noticed: usually within a quarter of a second, and again 3 seconds after the last shot.

- **Not:** `shot_at` to find out who shoots. **But:** `notices` tells that, with `$seen`.

#### `warned`

A `warn` step has reached this group. Stays true.

| | What goes in | Meaning |
| --- | --- | --- |
| `warned` | group | The group. |

```json
{"warned": "reserve"}
```
```lua
warned("reserve")
```

Noticed: at once.

#### `hears`

Somebody of them is within `carries` of a sound at a place, for 3 seconds or while it repeats.

| | What goes in | Meaning |
| --- | --- | --- |
| `hears` | who or list | A group, a side or a person. |
| `sound`? | sound | Left out: any. |

```json
{"hears": "guards", "sound": "window"}
```
```lua
hears("guards", "window")
```

Noticed: usually within a quarter of a second.

#### `low_ammo`

Their men together have less than a quarter of their ammunition left. Shells and rounds of vehicles don't count.

| | What goes in | Meaning |
| --- | --- | --- |
| `low_ammo` | who or list | A group, a side or a person. Of a side or list, one group is enough. |

```json
{"low_ammo": "platoon"}
```
```lua
low_ammo("platoon")
```

Noticed: usually within a quarter of a second.

### People

#### `dead`

This person has died. Somebody who lies wounded isn't dead yet.

| | What goes in | Meaning |
| --- | --- | --- |
| `dead` | person | The person. They need `soldier`: true and a place in a group's `people`. |

```json
{"dead": "orlov"}
```
```lua
dead("orlov")
```

Noticed: at once.

- **Not:** `dead` with a group. **But:** `gone`.
- **Not:** `dead` for somebody who is only a voice. **But:** They can't die. Make them a soldier in a group.

#### `wounded`

This person lies on the ground badly wounded. A medic can bring them back; without help they die.

| | What goes in | Meaning |
| --- | --- | --- |
| `wounded` | person | The person. |

```json
{"wounded": "riker"}
```
```lua
wounded("riker")
```

Noticed: at once.

#### `captured`

This person has given up, or everybody who is left of the group or side has.

| | What goes in | Meaning |
| --- | --- | --- |
| `captured` | who or list | A person, a group or a side. |

```json
{"captured": "riker"}
```
```lua
captured("riker")
```

Noticed: usually within a quarter of a second.

#### `vacant`

Whoever held this post is out, and nobody has taken over yet. Stays true when nobody is left who could.

| | What goes in | Meaning |
| --- | --- | --- |
| `vacant` | post | The post, from `posts`. |

```json
{"vacant": "east_command"}
```
```lua
vacant("east_command")
```

Noticed: at once.

- **Not:** `vacant` for "the commander is dead". **But:** `dead` with the person. `vacant` ends as soon as the next one takes over.

#### `held`

Somebody holds this post, or this person does.

| | What goes in | Meaning |
| --- | --- | --- |
| `held` | post | The post, from `posts`. |
| `by`? | person | Who holds it. Left out: anybody. |

```json
{"held": "east_command", "by": "voss"}
```
```lua
held("east_command", "voss")
```

Noticed: at once.

### Players

#### `played`

A player has this seat or role now. Not true if nobody took it, or if its player has left.

| | What goes in | Meaning |
| --- | --- | --- |
| `played` | seat | The seat. |

```json
{"played": "medic"}
```
```lua
played("medic")
```

Noticed: at once.

- **Not:** `played` to ask who leads the groups of an empty seat. **But:** That is said by `if_empty` of the seat.

#### `called`

Gives the player something to call for, such as smoke or help, and is true at the moment they press it. It only stands in the `when` of an event. The player can press it whenever the event listens and everything else in its `when` is true, so `repeat` says how often and how soon again. Turning the event off with `event` takes it away.

| | What goes in | Meaning |
| --- | --- | --- |
| `called` | text | What stands on the button, such as `"@well.smoke"`. |
| `to`? | hearer | Who can press it. Left out: every side that players lead. |

```json
{"called": "@well.smoke"}
```
```lua
called("@well.smoke")
```

Noticed: within a quarter of a second.

- **Not:** `called` in `wait_until` or `if`. **But:** An event of its own that begins with the call.

#### `players`

How many players a side has now.

| | What goes in | Meaning |
| --- | --- | --- |
| `players` | side | The side. |
| `at_least`? | number (0 to 12) | This many or more. |
| `at_most`? | number (0 to 12) | This many or fewer. |

```json
{"players": "west", "at_least": 2}
```
```lua
players("west") >= 2
```

Noticed: at once.

### Goals

#### `started`

The goal was opened. Stays true after it is done or has failed.

| | What goes in | Meaning |
| --- | --- | --- |
| `started` | goal | The goal. |

```json
{"started": "hold_bridge"}
```
```lua
started("hold_bridge")
```

Noticed: at once.

- **Not:** `started` for "open and not done yet". **But:** `all` of `started` and not `done`.

#### `done`

The goal is done.

| | What goes in | Meaning |
| --- | --- | --- |
| `done` | goal | The goal. |

```json
{"done": "take_bridge"}
```
```lua
done("take_bridge")
```

Noticed: at once.

#### `failed`

The goal has failed.

| | What goes in | Meaning |
| --- | --- | --- |
| `failed` | goal | The goal. |

```json
{"failed": "save_orlov"}
```
```lua
failed("save_orlov")
```

Noticed: at once.

### Talks

#### `said`

The talk is over, with the answer to its question. Which answer it was stands in the switches that the choices set.

| | What goes in | Meaning |
| --- | --- | --- |
| `said` | talk | The talk. |

```json
{"said": "bridge_taken"}
```
```lua
said("bridge_taken")
```

Noticed: at once.

- **Not:** `said` with the answer that was given. **But:** Give each choice a `set` of its own, and ask for that switch with `value`.

### Switches

#### `value`

A switch is on, or a number or word is what you ask for.

| | What goes in | Meaning |
| --- | --- | --- |
| `value` | value | The name of the switch, number or word, from `values`. |
| `equals`? | anything | Exactly this. For a switch, leave it out to ask whether it is on. |
| `at_least`? | number | This number or more. |
| `at_most`? | number | This number or less. |

```json
{"value": "waves", "at_least": 2}
```
```lua
waves >= 2
```

Noticed: at once.

- **Not:** An event on a switch being off, when it is off from the start. **But:** It runs at once. Use a second switch, or join it with something later.

#### `ran_out`

The countdown of this number has reached 0. Not true before a countdown has begun, and not any more once it begins anew.

| | What goes in | Meaning |
| --- | --- | --- |
| `ran_out` | value | The number that counts down. |

```json
{"ran_out": "time_left"}
```
```lua
ran_out("time_left")
```

Noticed: within a quarter of a second.

#### `is`

A sum or comparison comes true, or a step before gave a result. For what can stand in it, see Sums. 0, `false` and an empty result count as no.

| | What goes in | Meaning |
| --- | --- | --- |
| `is` | sum | The sum, as text that begins with `=`. |

```json
{"is": "=men(\"platoon\") > waves + 1"}
```
```lua
men("platoon") > waves + 1
```

Noticed: when a value or group in it changes.

- **Not:** A number alone, such as `"=waves"`. **But:** `"=waves > 0"`.

### Together

#### `chance`

True this many times out of a hundred. The dice are thrown once for each run of the event.

| | What goes in | Meaning |
| --- | --- | --- |
| `chance` | percent (0 to 100) | 0 is never, 100 is always. |

```json
{"chance": 30}
```
```lua
chance(30)
```

Noticed: doesn't change by itself. It counts when something beside it does.

- **Not:** `chance` alone in `when`. **But:** It is thrown once, at the start. Join it with what has to happen first, in an `all`.

#### `all`

Every one of these is true.

| | What goes in | Meaning |
| --- | --- | --- |
| `all` | conditions | A list of conditions. |

```json
{"all": [{"gone": "guards"}, {"after": "2:00"}]}
```
```lua
gone("guards") and after(120)
```

Noticed: when one of them does.

#### `any`

At least one of these is true.

| | What goes in | Meaning |
| --- | --- | --- |
| `any` | conditions | A list of conditions. |

```json
{"any": [{"gone": "guards"}, {"after": "2:00"}]}
```
```lua
gone("guards") or after(120)
```

Noticed: when one of them does.

#### `not`

This isn't true.

| | What goes in | Meaning |
| --- | --- | --- |
| `not` | condition | One condition. |

```json
{"not": {"gone": "platoon"}}
```
```lua
not gone("platoon")
```

Noticed: when it does.

- **Not:** An event on something that isn't so at the start, such as "no enemy in the farm". **But:** The same. Join it with a goal, a switch or `after`.

## Steps

Used in `do`, one after the other. `"meanwhile": true` lets the next step begin without waiting for this one.

### On the way

#### `wait`

Waits before the next step. With `up_to`, a random time between the two.

| | What goes in | Meaning |
| --- | --- | --- |
| `wait` | time | How long. |
| `up_to`? | time | The longest, for a random time. |

```json
{"wait": "0:05", "up_to": "0:10"}
```
```lua
wait(5, 10)
```

- **Not:** `{"wait": 40}`. **But:** `{"wait": "0:40"}`. In the script it is `wait(40)`.

#### `wait_until`

Waits until this is true, or until `give_up` has passed. If it is true already, the next step begins at once.

| | What goes in | Meaning |
| --- | --- | --- |
| `wait_until` | condition | The condition. |
| `give_up`? | time | The longest wait. Left out: for ever. |

```json
{"wait_until": {"gone": "guards"}, "give_up": "2:00"}
```
```lua
wait_until(gone("guards"), 120)
```

- **Not:** No `give_up` when something can go wrong. **But:** Give it one, or the event may hang for the rest of the battle.

#### `music`

Plays an entry of `music` in place of the one before, or `none`. The next step doesn't wait. If it plays already, it just goes on. Heard only by players who let the mission use their radio.

| | What goes in | Meaning |
| --- | --- | --- |
| `music` | music | The name of the music, `none` for silence, or `radio`: the player's own radio goes on where it was. |
| `fade`? | time (usually `"0:02"`) | How long the change takes. |
| `to`? | hearer | Who hears it. Left out: everybody. |
| `after`? | yes no (usually `false`) | Begins when the track that plays now is over. Several of them line up. |
| `back`? | yes no (usually `false`) | Plays it once, then what played before goes on where it was. For a fanfare or an alarm. |

```json
{"music": "attack", "fade": "0:04"}
```
```lua
music("attack", 4)
```

#### `sound`

Plays a sound of the surroundings. The next step doesn't wait. If it already plays there without end, only its loudness changes.

| | What goes in | Meaning |
| --- | --- | --- |
| `sound` | sound | The sound. |
| `at`? | place | In place of its own `at`. It can play at several places. |
| `loudness`? | number (1 to 100) | In percent, in place of its own. |
| `delay`? | time (usually `"0:00"`) | How long until it begins. |
| `fade`? | time (usually `"0:00"`) | How long it takes to reach its loudness. |
| `to`? | hearer | Who hears it. Left out: everybody. |

```json
{"sound": "siren", "at": "town", "delay": "0:03"}
```
```lua
sound("siren", "town", { delay = 3 })
```

- **Not:** The file in `sound`. **But:** The name of an entry in `sounds`.
- **Not:** A thunderstorm made of ten steps `sound` and `wait`. **But:** One entry with `files`, `shuffle`, `repeat` and `pause`.

#### `stop_sound`

Ends a sound everywhere, or all of them.

| | What goes in | Meaning |
| --- | --- | --- |
| `stop_sound` | sound or all | The sound, or `all`. |
| `at`? | place | Only the one at this place. |
| `fade`? | time (usually `"0:02"`) | How long it takes to fall silent. |
| `to`? | hearer | For whom. Left out: for everybody. |

```json
{"stop_sound": "siren", "fade": "0:04"}
```
```lua
stop_sound("siren", { fade = 4 })
```

#### `next_track`

Goes on to the next track, or to what waits for the end of this one. A single file begins again.

| | What goes in | Meaning |
| --- | --- | --- |
| `next_track` | yes no | Always `true`. |
| `fade`? | time (usually `"0:02"`) | How long the change takes. |
| `to`? | hearer | Who hears it. Left out: everybody. |

```json
{"next_track": true}
```
```lua
next_track(true)
```

#### `music_loudness`

Makes all music softer or louder from now on.

| | What goes in | Meaning |
| --- | --- | --- |
| `music_loudness` | number (0 to 100) | In percent: 100 is as usual, 0 silent. |
| `fade`? | time (usually `"0:02"`) | How long the change takes. |
| `to`? | hearer | Who hears it. Left out: everybody. |

```json
{"music_loudness": 40, "fade": "0:03"}
```
```lua
music_loudness(40, 3)
```

#### `radio_widget`

Shows or hides the radio on the player's screen, or keeps it from skipping songs. Only for players who let the mission use their radio. They can bring it back and take it back at any time.

| | What goes in | Meaning |
| --- | --- | --- |
| `radio_widget` | `shown` or `hidden` or `locked` | `shown`, `hidden`, or `locked`: shown, but without the button for the next song. |
| `to`? | hearer | For whom. Left out: everybody. |

```json
{"radio_widget": "hidden"}
```
```lua
radio_widget("hidden")
```

#### `event`

Turns another event on or off. One that is under way goes on.

| | What goes in | Meaning |
| --- | --- | --- |
| `event` | event | The event. |
| `on` | yes no | `true` or `false`. |

```json
{"event": "pressure", "on": false}
```
```lua
switch_event("pressure", false)
```

- **Not:** `event` to start another event. **But:** It only lets it listen. For steps you need in two places, make an own step and `use` it.

#### `cancel`

Ends the steps that an event has under way, wherever they are. The event can run again if it has a `repeat`. A talk that has begun is still said, and orders that were given go on.

| | What goes in | Meaning |
| --- | --- | --- |
| `cancel` | event | The event. In its own steps, only the others that it has under way end. |

```json
{"cancel": "countdown"}
```
```lua
cancel("countdown")
```

- **Not:** `cancel` to keep an event from running at all. **But:** `event` with `"on": false`. To end it for good, use both.

#### `stage`

Goes to another stage. Events of the old one stop listening; steps that are under way go on.

| | What goes in | Meaning |
| --- | --- | --- |
| `stage` | stage | The stage, from `stages`. |

```json
{"stage": "attack"}
```
```lua
stage("attack")
```

#### `expect`

Only counts in a test: passes if this becomes true in time. It changes nothing in the battle.

| | What goes in | Meaning |
| --- | --- | --- |
| `expect` | condition | The condition. |
| `within`? | time (usually `"0:00"`) | The time it has. Left out: it has to be true now. |

```json
{"expect": {"alive": "column"}, "within": "0:20"}
```
```lua
expect(alive("column"), 20)
```

#### `end`

The battle is over.

| | What goes in | Meaning |
| --- | --- | --- |
| `end` | ending | `won`, `lost` or one of your `endings`. |
| `why`? | text | One sentence for the closing screen. |
| `side`? | side | Only if people lead several sides: whose ending this is. The others get the opposite. `lost` without it: nobody wins. With more than two sides, `lost` only puts this one out while two others are left. |

```json
{"end": "won_at_a_price", "why": "@end.price"}
```
```lua
end_battle("won_at_a_price", "@end.price")
```

- **Not:** `end` right after a `card` or a `mark`. **But:** They don't hold up the next step. Put a `wait` between them. After a `talk` none is needed.

#### `if`

Goes one way or the other, once, now. It doesn't wait.

| | What goes in | Meaning |
| --- | --- | --- |
| `if` | condition | The condition. |
| `then` | steps | The steps if it is true. |
| `else`? | steps | The steps if it isn't. Left out: nothing. |

```json
{"if": {"alive": "lookout"}, "then": [{"set": "alarm", "to": true}], "else": [{"wait": "0:30"}]}
```
```lua
if alive("lookout") then
  alarm = true
else
  wait(30)
end
```

- **Not:** `if` for something that happens later. **But:** An event of its own, or `wait_until` before it.

#### `repeat`

Does these steps this many times. With `as`, the steps can use the number of the round, from 1.

| | What goes in | Meaning |
| --- | --- | --- |
| `repeat` | steps | The steps. |
| `times` | number (0 to 100) | How often. May be a sum. |
| `as`? | name | A name for the number of the round: with `"as": "i"` it is `$i`. |

```json
{"repeat": [{"add": "waves", "by": 1}, {"wait": "1:00"}], "times": 5}
```
```lua
for _ = 1, 5 do
  waves = waves + 1
  wait(60)
end
```

- **Not:** `repeat` in the steps, for an event that should run again. **But:** The `repeat` beside `when`, in the script `again`.

#### `each`

Does these steps for each group in turn.

| | What goes in | Meaning |
| --- | --- | --- |
| `each` | groups | A list of groups, `{"list": "trucks"}` for one of `lists`, or `{"of": "east"}` for all groups of a side. The last two take only groups that have somebody left. |
| `as` | name | The name for the group it is about: with `"as": "g"` it is `$g`. |
| `do` | steps | The steps. |

```json
{"each": ["guards", "reserve"], "as": "g", "do": [{"order": "$g", "do": "withdraw", "place": "forest_road"}]}
```
```lua
for _, g in ipairs({ "guards", "reserve" }) do
  order(g, "withdraw", "forest_road")
end
```

#### `while`

Does these steps again and again as long as this is true. It rests at least a quarter of a second between two rounds, and ends after 1,000.

| | What goes in | Meaning |
| --- | --- | --- |
| `while` | condition | The condition, asked before each round. |
| `do` | steps | The steps. Put a `wait` among them. |

```json
{"while": {"alive": "guards"}, "do": [{"fire": "bridge"}, {"wait": "1:00"}]}
```
```lua
while alive("guards") do
  fire("bridge")
  wait(60)
end
```

- **Not:** `while` to wait for something. **But:** `wait_until`.

#### `return`

Leaves this event or own step. No step stands after it.

| | What goes in | Meaning |
| --- | --- | --- |
| `return` | yes no | Always `true`. |

```json
{"return": true}
```
```lua
return
```

#### `break`

Leaves the nearest `repeat`, `each` or `while`. No step stands after it.

| | What goes in | Meaning |
| --- | --- | --- |
| `break` | yes no | Always `true`. |

```json
{"break": true}
```
```lua
break
```

#### `aside`

Steps that are set aside. They never run.

| | What goes in | Meaning |
| --- | --- | --- |
| `aside` | steps | The steps. |

```json
{"aside": [{"smoke": "ridge"}]}
```
```lua
if false then
  smoke("ridge")
end
```

### People speak

#### `talk`

People speak. The next step waits until they are finished, and until a question at the end is answered.

| | What goes in | Meaning |
| --- | --- | --- |
| `talk` | talk | The talk, from `talks`. |

```json
{"talk": "bridge_taken"}
```
```lua
talk("bridge_taken")
```

- **Not:** The line itself in `talk`. **But:** Its name. The lines stand in `talks`.
- **Not:** A step `ask`. **But:** There is none. A question is the `then_ask` of a talk, and each answer sets a switch.

### On the map

#### `card`

A title across the screen, for 5 seconds unless you say otherwise.

| | What goes in | Meaning |
| --- | --- | --- |
| `card` | text | The title, such as `"@bridge.title"`. |
| `sub`? | text | A smaller line below it. |
| `for`? | time (usually `"0:05"`) | How long it stays. |
| `to`? | hearer | Who sees it. Left out: everybody. |

```json
{"card": "@bridge.title", "sub": "@bridge.time"}
```
```lua
card("@bridge.title", "@bridge.time")
```

#### `mark`

Words on the map that stay. New ones at the same place, for the same people, take the place of the old ones.

| | What goes in | Meaning |
| --- | --- | --- |
| `mark` | text | The words. |
| `place` | place | Where. |
| `ink`? | ink (usually `"blue"`) | `blue` (the usual), `red` or `black`. |
| `to`? | hearer | Who sees it. Left out: every side that players lead. |

```json
{"mark": "@mark.column", "place": "ridge", "ink": "red"}
```
```lua
mark("@mark.column", "ridge", "red")
```

#### `look`

A marker, and a key to look there. The camera stays with the player.

| | What goes in | Meaning |
| --- | --- | --- |
| `look` | place | The place. |
| `text`? | text | A few words at the marker. |
| `to`? | hearer | Who sees it. Left out: every side that players lead. |

```json
{"look": "ridge"}
```
```lua
look("ridge")
```

#### `explode`

One explosion.

| | What goes in | Meaning |
| --- | --- | --- |
| `explode` | place | The place. |
| `size`? | size (usually `"medium"`) | `small`, `medium` (the usual) or `large`. |

```json
{"explode": "bridge", "size": "large"}
```
```lua
explode("bridge", "large")
```

#### `fire`

Artillery on the place, for 20 seconds unless you say otherwise.

| | What goes in | Meaning |
| --- | --- | --- |
| `fire` | place | The place. |
| `size`? | size (usually `"medium"`) | `small`, `medium` (the usual) or `large`. |
| `for`? | time (usually `"0:20"`) | How long. |

```json
{"fire": "bridge", "for": "0:30"}
```
```lua
fire("bridge", { seconds = 30 })
```

#### `collapse`

The buildings in the place come down. They shake for a moment first, and soldiers inside run out if they can. At most 40 at once.

| | What goes in | Meaning |
| --- | --- | --- |
| `collapse` | place | The place, such as a small area around the building. |

```json
{"collapse": "depot"}
```
```lua
collapse("depot")
```

- **Not:** `explode` to bring a house down. **But:** `collapse`, with an `explode` before it for the bang. One explosion often leaves a house standing.

#### `lay_mines`

Mines lie in the place from now on, spread by chance. They go off under men and vehicles of every other side. None is laid where somebody stands, on a building, in a trench or in water, so fewer may find room. With 1000 mines on the field no more are laid.

| | What goes in | Meaning |
| --- | --- | --- |
| `lay_mines` | place | The place. The smaller it is, the closer they lie. One mine takes 3.6 m, so a place of 10 m has room for about 20. |
| `side` | side | Whose mines they are. Men and vehicles of this side cross them unharmed. |
| `count`? | number (1 to 60, usually `12`) | How many. |

```json
{"lay_mines": "forest_road", "side": "east", "count": 20}
```
```lua
lay_mines("forest_road", "east", 20)
```

- **Not:** Mines that should lie there from the start, laid by an event. **But:** A minefield on the map, `works` with the kind `mines`.

#### `smoke`

Smoke on the place. Soldiers don't see through it.

| | What goes in | Meaning |
| --- | --- | --- |
| `smoke` | place | The place. |
| `for`? | time (usually `"0:20"`) | How long new smoke comes. |

```json
{"smoke": "ridge"}
```
```lua
smoke("ridge")
```

#### `show`

Shows a number beside the goals until `hide`, and keeps it up to date.

| | What goes in | Meaning |
| --- | --- | --- |
| `show` | value | The number, from `values`. |
| `text` | text | What stands beside it, such as `"@well.time_left"`. |
| `like`? | `number` or `time` (usually `"number"`) | `number` (the usual) or `time`, for seconds as minutes and seconds. |
| `of`? | number (1 to 1000000) | How much it can be at most, for "3 of 12". |
| `to`? | hearer | Who sees it. Left out: every side that players lead. |

```json
{"show": "time_left", "text": "@well.time_left", "like": "time"}
```
```lua
show("time_left", "@well.time_left", "time")
```

#### `hide`

Takes a number off the screen that `show` put there. It goes on counting.

| | What goes in | Meaning |
| --- | --- | --- |
| `hide` | value | The number. |

```json
{"hide": "time_left"}
```
```lua
hide("time_left")
```

### Groups

#### `send`

A group that waits comes onto the field, and its first order begins. The next step waits until it is there. A second time does nothing, unless `anew` is set: then a group that has nobody left comes once more, as fresh as the first time.

| | What goes in | Meaning |
| --- | --- | --- |
| `send` | group | The group. It needs `"waits": true`, unless it is only sent `anew`. |
| `by`? | `appear` or `walk` (usually `"appear"`) | Not built yet. `appear` (the usual) or `walk`. |
| `at`? | place | Another place than its own `at`. A group that rides comes on foot then. |
| `anew`? | yes no (usually `false`) | Also when it was there before, once nobody of it is left. While somebody is, nothing happens. Not for groups with `people`: whoever has a name comes only once. |

```json
{"send": "column"}
```
```lua
send("column")
```

- **Not:** `send` to move a group that is on the field. **But:** `order` with `move`, or `put` to have it there at once.
- **Not:** The first order as a step after `send`. **But:** The `order` of the group itself. A step would replace it.
- **Not:** Ten copies of one group for ten waves. **But:** One group and an event with `gone`, `repeat` and `send` with `"anew": true`.

#### `order`

Gives an order, which replaces the one before. The next step begins at once, unless `and_wait` is true: then it waits until the order is done or has failed. Does nothing for a group that isn't on the field. Not for a group that a player leads. One that the AI leads takes the place of `move`, `attack` or `hold` as its aim, and goes for enemies it knows of first. With any other order it changes over to the story.

| | What goes in | Meaning |
| --- | --- | --- |
| `order` | group | The group. |
| `do` | order | What to do, see Orders. |
| `place`? | place | Where. |
| `along`? | path | A path instead of a place. |
| `vehicle`? | group | For `ride`: the group with the vehicles. |
| `forced`? | yes no (usually `false`) | Not built yet. Don't stop to fight. |
| `spread`? | number (0 to 1000) | Not built yet. For `hold`: how far they may go from the middle, in metres. |
| `and_wait`? | yes no (usually `false`) | Wait for the end of the order. Its result is then true if it was done. |
| `give_up`? | time (usually `"3:00"`) | The longest wait with `and_wait`. |
| `for`? | time (usually `"0:45"`) | For `search`: how long they look around. |
| `rounds`? | number (1 to 100) | For `patrol`: how often. Left out: without end. |
| `quiet`? | yes no (usually `false`) | For `hold`: once there, men lie in wait. They hold their fire until an enemy is about 20 m away or shoots at them. Vehicles fire as always. |

```json
{"order": "column", "do": "attack", "place": "bridge"}
```
```lua
order("column", "attack", "bridge")
```

Gives a result: yes no. `as` names it.

- **Not:** An order to a group with the owner `player`, or an exact one to a group with `ai`. **But:** First `owner` with `story`, then the order.
- **Not:** Two orders one after the other. **But:** The second replaces the first at once. Give the first one `and_wait`.
- **Not:** `order_and_wait(...)`. **But:** `order("a", "move", "mill", { and_wait = true })`.

#### `owner`

Hands the group to the story, the AI, its player, or freezes it. Does nothing if it isn't on the field.

| | What goes in | Meaning |
| --- | --- | --- |
| `owner` | group | The group. |
| `to` | owner | `story`, `ai`, `player` or `frozen`. |
| `place`? | place | For the AI: what it should take. It fights enemies it knows of first and goes there once they are dealt with. Whoever has to get there in any case needs the owner `story` and an order. |
| `seat`? | seat | For `player`: whose it is from now on. Usually the `seat` of the group. |
| `lend`? | yes no | Not for `player`: whoever led it may take it back with an order. |

```json
{"owner": "column", "to": "ai", "place": "bridge"}
```
```lua
owner("column", "ai", "bridge")
```

- **Not:** `player` for a group without a seat. **But:** Name a `seat` in the step, or give the group one and start it with `"owner": "story"`.

#### `may_lead`

Whether players of its side may give this group orders, whoever leads it now. Their first order takes it over. Does nothing if it isn't on the field.

| | What goes in | Meaning |
| --- | --- | --- |
| `may_lead` | group | The group. |
| `on` | yes no | `false`: nobody, even if it is a player's. |

```json
{"may_lead": "column", "on": false}
```
```lua
may_lead("column", false)
```

#### `put`

The group stands somewhere else at once, without going there. Whoever rides in it comes along, and whoever rides in a vehicle of another group gets out. It forgets the order it had and stays; one that the AI leads goes on for its aim from there. Does nothing if it isn't on the field, or if there is no room.

| | What goes in | Meaning |
| --- | --- | --- |
| `put` | group | The group. |
| `at` | place | Where. They stand around its middle, at most 25 m from it. |
| `facing`? | number (0 to 359) | Where they look: 0 is north, 90 east. As they stood before, unless you say otherwise. |

```json
{"put": "platoon", "at": "forest_road", "facing": 90}
```
```lua
put("platoon", "forest_road", 90)
```

- **Not:** `put` for a group that still waits. **But:** `send`, with `at` for another place than its own.
- **Not:** `put` where players can see it. **But:** `order` with `move`, or a `card` or a `talk` that says that time has passed.
- **Not:** The order before the `put`. **But:** The `order` after it, because they forget the one before.

#### `remove`

Takes the group off the field. Nobody counts as dead, and it doesn't count as `gone`.

| | What goes in | Meaning |
| --- | --- | --- |
| `remove` | group | The group. |

```json
{"remove": "column"}
```
```lua
remove("column")
```

#### `warn`

Tells these groups where that enemy is, as far as the group that set off the event knows it. They know it as if they had heard it, and `warned` is true for them from then on. They forget it after some seconds, like everything they hear.

| | What goes in | Meaning |
| --- | --- | --- |
| `warn` | groups or list | The groups that are told. |
| `about` | who | The enemy. Usually `$seen`. |

```json
{"warn": ["guards", "reserve"], "about": "$seen"}
```
```lua
warn({ "guards", "reserve" }, e.seen)
```

- **Not:** `warn` alone, to make them come. **But:** They only turn to the enemy. Give them an `order` too.
- **Not:** The one who saw it warns although dead by then. **But:** `wait` a few seconds, then `if` they are `alive`, `warn`.

#### `resume`

Goes on with the order it had before the last one. A patrol goes on from the nearest point of its path. Does nothing if there was none.

| | What goes in | Meaning |
| --- | --- | --- |
| `resume` | group | The group. |

```json
{"resume": "patrol"}
```
```lua
resume("patrol")
```

#### `nearest`

Finds the group of these that is closest to the place. With `calm`, only one that isn't being shot at. Gives an empty result if none fits. `as` names the result: with `"as": "helper"` the steps after it write `$helper`.

| | What goes in | Meaning |
| --- | --- | --- |
| `nearest` | groups or list | The groups to choose from. Only those on the field count. |
| `to` | place | The place. |
| `at_least`? | number (1 to 600, usually `1`) | How many men it must still have. |
| `calm`? | yes no (usually `false`) | Only one that isn't being shot at. |

```json
{"nearest": ["reserve_1", "reserve_2"], "to": "bridge", "at_least": 6, "calm": true, "as": "helper"}
```
```lua
local helper = nearest({ "reserve_1", "reserve_2" }, "bridge", 6, { calm = true })
```

Gives a result: group. `as` names it.

- **Not:** Using the result without asking whether there is one. **But:** `if` with `{"is": "=helper"}`, in the script `if helper then`.

#### `pick`

Takes one of these groups by chance. Gives an empty result if none fits. `as` names the result: with `"as": "wave"` the steps after it write `$wave`.

| | What goes in | Meaning |
| --- | --- | --- |
| `pick` | groups or list | The groups to choose from. |
| `only`? | `there` or `waiting` or `away` (usually `"there"`) | `there` (the usual): on the field with somebody left. `waiting`: not sent yet. `away`: not sent yet, or nobody of it is left, for `send` with `anew`. |

```json
{"pick": ["wave_north", "wave_south"], "only": "waiting", "as": "wave"}
```
```lua
local wave = pick({ "wave_north", "wave_south" }, "waiting")
```

Gives a result: group. `as` names it.

- **Not:** Picking a group to `send` without `only`. **But:** `"only": "waiting"`. Otherwise only groups that are there already are looked at.

#### `pick_place`

Takes one of these places by chance. `as` names the result: with `"as": "where"` the steps after it write `$where`.

| | What goes in | Meaning |
| --- | --- | --- |
| `pick_place` | places | The places to choose from. A place that stands there twice is taken twice as often. |

```json
{"pick_place": ["north_road", "south_road"], "as": "where"}
```
```lua
local where = pick_place({ "north_road", "south_road" }, {})
```

Gives a result: place. `as` names it.

#### `protect`

Changes how well this person is protected.

| | What goes in | Meaning |
| --- | --- | --- |
| `protect` | person | The person. |
| `how` | protection | `no`, `wounded_only` or `full`, see People. |

```json
{"protect": "riker", "how": "no"}
```
```lua
protect("riker", "no")
```

#### `resupply`

Their men get all their ammunition, grenades and smoke back, wherever they are. Not for vehicles.

| | What goes in | Meaning |
| --- | --- | --- |
| `resupply` | who | A group, a side or a person. |

```json
{"resupply": "platoon"}
```
```lua
resupply("platoon")
```

#### `revive`

Whoever of them lies badly wounded gets up again, as if a medic had helped. The dead stay dead.

| | What goes in | Meaning |
| --- | --- | --- |
| `revive` | who | A group, a side or a person. |

```json
{"revive": "platoon"}
```
```lua
revive("platoon")
```

#### `surrender`

They give up. Does nothing for vehicles, and for a person who lies badly wounded.

| | What goes in | Meaning |
| --- | --- | --- |
| `surrender` | who | A person or a group. |

```json
{"surrender": "riker"}
```
```lua
surrender("riker")
```

- **Not:** `surrender` when somebody is `wounded`. **But:** They can't any more. Ask for `not` `wounded` first.

#### `kill`

This person dies now, protected or not.

| | What goes in | Meaning |
| --- | --- | --- |
| `kill` | person | The person. |

```json
{"kill": "riker"}
```
```lua
kill("riker")
```

### Goals

#### `start`

Opens a goal that waits. Does nothing if it is open already.

| | What goes in | Meaning |
| --- | --- | --- |
| `start` | goal | The goal. It needs `"waits": true`. |

```json
{"start": "hold_bridge"}
```
```lua
start("hold_bridge")
```

#### `finish`

Players see the goal ticked off. Does nothing if it is done or has failed already.

| | What goes in | Meaning |
| --- | --- | --- |
| `finish` | goal | The goal. |

```json
{"finish": "warn_hale"}
```
```lua
finish("warn_hale")
```

#### `fail`

Players see the goal crossed out. Does nothing if it is done or has failed already.

| | What goes in | Meaning |
| --- | --- | --- |
| `fail` | goal | The goal. |

```json
{"fail": "warn_hale"}
```
```lua
fail("warn_hale")
```

#### `drop`

Takes away a goal that no longer matters. It counts neither as done nor as failed, nor do goals that only wait for it. Does nothing if it is done or has failed already.

| | What goes in | Meaning |
| --- | --- | --- |
| `drop` | goal | The goal. |

```json
{"drop": "warn_hale"}
```
```lua
drop("warn_hale")
```

#### `award`

Players earn an achievement. Does nothing for those who have it from this battle already. `within`, `level` and `lost_at_most` of the achievement count here, too.

| | What goes in | Meaning |
| --- | --- | --- |
| `award` | achievement | The achievement. |
| `to`? | hearer | Who earns it. Left out: everybody. |

```json
{"award": "old_well"}
```
```lua
award("old_well")
```

### Switches

#### `countdown`

A number counts down by one each second until it is 0. The steps after it go on at once. `ran_out` says when it is over, and `show` puts it on the screen.

| | What goes in | Meaning |
| --- | --- | --- |
| `countdown` | value | The number, from `values`. |
| `for`? | time | Where it starts. Left out: at the number it has now. |
| `on`? | yes no (usually `true`) | `false` stops it where it is, `true` lets it go on. |

```json
{"countdown": "time_left", "for": "5:00"}
```
```lua
countdown("time_left", 300)
```

- **Not:** Waiting for the number with `value` and `"at_most": 0`. **But:** `ran_out`. A number that starts at 0 would meet that before the countdown has begun.

#### `set`

Set a switch, number or word.

| | What goes in | Meaning |
| --- | --- | --- |
| `set` | value | The name, from `values`. |
| `to` | anything | `true` or `false` for a switch, or a number, or one of its words. |

```json
{"set": "alarm", "to": true}
```
```lua
alarm = true
```

#### `add`

Add to a number. It stays within its limits.

| | What goes in | Meaning |
| --- | --- | --- |
| `add` | value | The name of a number, from `values`. |
| `by` | number | How much. A number below 0 takes away. |

```json
{"add": "waves", "by": 1}
```
```lua
waves = waves + 1
```

- **Not:** `{"set": "waves", "to": "+1"}`. **But:** `{"add": "waves", "by": 1}`, in the script `waves = waves + 1`.

#### `let`

Notes a result for the steps after it. It can't be changed later, and other events don't see it.

| | What goes in | Meaning |
| --- | --- | --- |
| `let` | name | The name: with `"let": "left"` it is `$left`. |
| `to` | anything | What it is, usually a sum. |

```json
{"let": "left", "to": "=3 - lost_posts"}
```
```lua
local left = 3 - lost_posts
```

- **Not:** `let` for something that changes or that other events need. **But:** A number or switch in `values`.

### Your own steps

#### `use`

Runs one of your own steps, with its blanks filled in. The next step waits until it is through.

| | What goes in | Meaning |
| --- | --- | --- |
| `use` | own step | The own step. Each of its blanks is a field here. |

```json
{"use": "fall_back", "who": "column", "to": "ridge"}
```
```lua
fall_back("column", "ridge")
```

## Kinds

What goes into a field.

| Kind | |
| --- | --- |
| group | The name of a group, from `groups`. Also `$it`, `$seen` or another blank for a group. |
| groups | A list of names of groups: `["guards", "reserve"]`. In `each` also `{"of": "east"}` for all groups of a side, and `{"list": "trucks"}` for one of `lists`. |
| group or side | A group. Or a side, for all of its groups together. |
| list | The name of one of `lists`: several groups under one name. |
| who | A group, a side or a person. |
| person | The short name of a person, from `people`. |
| post | The name of a post, from `posts`. |
| side | `west` or `east`, or what the scenario calls its sides. |
| hearer | `everyone`, a side or a seat. |
| place | The name of a place with a middle, from `places`. Also `$seen_at`. |
| places | A list of names of places: `["north", "south"]`. |
| path | The name of a place that is a path. |
| time | Minutes and seconds in quotes: `"2:30"`, `"0:05"`. In the script, seconds: `150`. Or a sum in seconds: `"=30 + 10 * wave"`. |
| text | What players read. `"@bridge.title"` is looked up in `text/en.json`. During the battle, `{waves}` in it becomes the number of that value, and `{time_left:time}` minutes and seconds. |
| number | A number, or a sum such as `"=waves + 1"`. |
| percent | A number from 0 to 100. |
| yes no | `true` or `false`, without quotes. |
| anything | `true`, `false`, a number or a word, or a sum. |
| sum | Text that begins with `=`, see Sums. |
| name | A name of your own for a result, in small letters. Used later with `$` before it. |
| value | The name of a switch, number or word, from `values` or the campaign's `remember`. |
| event | The name of an event. |
| goal | The name of a goal. |
| achievement | The name of one of `achievements`. |
| talk | The name of a talk. |
| seat | The name of a seat, from `seats`. Roles are seats, too. |
| stage | One of `stages`. |
| music | The name of an entry in `music`, or `none`, or `radio`. |
| sound | The name of an entry in `sounds`. |
| sound or all | The name of an entry in `sounds`, or `all`. |
| ending | `won`, `lost` or the name of one of `endings`. |
| own step | The name of one of `own_steps`. |
| condition | One condition, `{ ... }`. |
| conditions | A list of conditions, `[ ... ]`. |
| steps | A list of steps, `[ ... ]`. |
| order | One of the orders. |
| owner | One of the owners. |
| size | One of the sizes. |
| ink | One of the inks. |
| protection | One of the protections. |
| skill | One of the skills. |
| temper | One of the tempers. |
| sign | One of the signs. |
| noise | One of the noises. |
| sound kind | One of the kinds of sounds. |
| talking | One of the ways to talk. |
| people | A list of short names of people: `["riker", "voss"]`. |

## Sums

A text that begins with `=` can stand wherever a number, a time or true/false is expected. In the script it is written without quotes and `=`.

| | |
| --- | --- |
| `1.5` | Numbers, texts in quotes, `true` and `false`. |
| `waves` | The name of a value. A result of a step or a counter as well, without `$`. |
| `+ - * / %` | Dividing by zero gives 0. |
| `== ~= < <= > >=` | Comparing. `~=` is "not the same". |
| `and or not` | Joining. |
| `men("platoon")` | How many men the group has. 0 if it isn't on the field. This and the next five also take a side or a list, for all of its groups together. |
| `vehicles("trucks")` | How many vehicles. |
| `men_at_start("platoon")` | How many men it had when it came onto the field. 0 before that. More than half are lost: `men("platoon") < men_at_start("platoon") / 2`. |
| `vehicles_at_start("trucks")` | How many vehicles it had then. |
| `men_lost("east")` | How many men it has lost so far, also before it was sent `anew`. |
| `vehicles_lost("trucks")` | How many vehicles it has lost. |
| `players("west")` | How many players a side has. |
| `notices("lookout", "west")` | How many enemies they have in sight. |
| `math.min(a, b)` | The smaller one. |
| `math.max(a, b)` | The bigger one. |
| `math.floor(a)` | Rounded down. |
| `math.abs(a)` | Without a minus. |
| `math.random(1, 6)` | By chance, a whole number from the first to the second. |

- **Not:** Names put together, such as `"wave_" .. i`. **But:** Write the names out in a list and go through it with `each`. The checker has to know every name.

## Blanks that are filled in for you

- `$it`: The group that set the event off. For `notices`, the one that noticed. Empty if it was no group.
- `$seen`: The group that was noticed. Only in an event with `notices`.
- `$seen_at`: Where it was noticed. This place stays where it is, also when they move on. Only in an event with `notices`.

## People

In `people`, of the pack or of one scenario. Someone who is only heard needs nothing but `name` and `side`.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `name` | text | What players read, up to 48 letters, with the rank as you like it. For a soldier only letters, digits, spaces, dots, hyphens and apostrophes. |
| `side` | side | Whose side they are on. |
| `soldier` | yes no, usually `false` | A man on the field is this person. Name them in the `people` of a group. |
| `class` | text | A unit type of your own or a word from the list of units: the first man of that type. Left out: one of the men in the group's `units`. |
| `if_dead` | person | Who says their lines when they are dead: another person or `nobody`. `protected` is the old way of writing `"protected": "full"`. |
| `voice` | text | Not used yet. The recording of a line stands in the line itself. |
| `talking` | talking | How their lines are heard: noises like in an old game, recordings, or neither. Left out: as `talking` of the scenario says. One line can say something else. |
| `noise` | noise | What their noises sound like. Left out: made from their short name, and unlike the others in the mission. |
| `noise_pitch` | number (50 to 200) | How high their noises are, in percent of the usual. Left out: like `noise`. |
| `picture` | text | Their face in talks and in the briefing, such as `"media/riker.png"`: upright, 512 pixels high is enough. Goes before `face`. |
| `face` | number (0 to 9999) | Which drawn face they have in talks. Left out: made from their short name. Not built yet. |
| `skill` | skill | How well they shoot, see and keep their head. Goes before the skill of their `class`. Left out: like the others of their group. |
| `temper` | temper | What they are like in a fight. Left out: by chance. |
| `protected` | protection, usually `"no"` | Whether they can be killed. |
| `leader` | yes no, usually `false` | Leads their squad from the start. One in each group. |
| `sign` | sign, usually `"own_side"` | Who sees their name above them. |

## Seats

In `seats` of a scenario. A seat is a role that a player takes in the lobby: a character, a class, a faction. Only `side` and `name` are needed, or `name` and `gods_eye`. The rest is what players read before they take it. A group belongs to a role with `"seat": "riker"`, and a role can have several groups.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `side` | side | Which side the role is on. It has to be led by `players`. All roles may be on one side. At most 10 people play in a match, and `if_empty` says what happens to the other roles. Left out, only together with `gods_eye`: a role without soldiers that is on no side, like a game master. The battle is won or lost without it. |
| `name` | text | The name of the role. |
| `kind` | text | What sort of role it is, in a word of your own: character, class, faction. Up to 24 letters. Only shown. |
| `about` | text | Who they are and what they are here for. A text, or a list of up to 6 texts, one for each paragraph. Everybody can read the texts of all roles, so don't put a secret here. |
| `person` | person | Whose face stands for the role. |
| `picture` | text | A picture from `media/`. Goes before `person`. |
| `troops` | text | What the player leads, in your words. Up to 300 letters. |
| `wins` | text | When this role has won. Up to 300 letters. Only a text: what counts are the goals. |
| `strong` | text | What the role is good at. Up to 300 letters. |
| `weak` | text | What the player has to watch out for. Up to 300 letters. |
| `if_empty` | `ai` or `leave_out` or `seat` | When nobody has the role: `ai` leads its groups, `leave_out` takes them out, or another role gets them. Left out: the player on the side whose role has the fewest groups gets them. |
| `choices` | {name: choice} | Up to 3 things the player picks inside of the role. Each has a `name`, a `value` of the type `word` that gets the answer before the battle, and `of`: the same words as in the value, each with a `name` and perhaps `about`. What the value has as `start` counts when nothing is picked. A group with `"with": {"brings": "medic"}` is only there after that answer, and events can ask for the value. |
| `gods_eye` | `yes` or `[part, ...]` or `limits` | Whoever has this role changes the running battle in Gods Eye View: `"yes"`, a list of parts, or limits, as in [Gods Eye View](#gods-eye-view). It goes before `gods_eye` of the scenario: with `"no"` there, only this role has it. |
| `host` | yes no, usually `false` | The role is meant for the host of a lobby: they get it first, and the others only from them. At most one role. |
| `join_late` | `never` or `back` or `free` | Who may come in once the battle runs. Not built yet. |

```json
{"riker": {"side": "west", "name": "Commander Riker", "kind": "Character", "about": "He held this ridge last winter and lost it.", "troops": "Two rifle squads and what he brings", "strong": "Holding ground", "weak": "Armour", "if_empty": "ai", "choices": {"brings": {"name": "Riker brings", "value": "brings", "of": {"medic": {"name": "A second medic"}, "engineers": {"name": "Engineers", "about": "They clear wire and mines."}}}}}, "god": {"name": "Game master", "about": "You lead nobody. You decide what the others meet.", "gods_eye": ["units", "messages"], "host": true}}
```

## Achievements

In `achievements` of a scenario. Extras for players to collect, earned by a goal, an ending or the step `award`. They decide nothing and aren't Steam's.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `title` | text | What it is called. |
| `about` | text | What to do for it, in one sentence. |
| `secret` | yes no, usually `false` | Until somebody has it, the Scenarios page only says that there is a secret one. |
| `goal` | goal | Earned when this goal is done, by the side whose goal it is. |
| `ending` | ending | Earned with this ending. `won` is every ending that is won, `lost` every one that is lost. |
| `within` | time | Only if it happens within this time of the battle. |
| `level` | `easy` or `normal` or `hard` | Only on this difficulty or a harder one. |
| `lost_at_most` | number | Only if the side has lost no more men than this until then. |

```json
{"clean_hands": {"title": "@bridge.all_home", "about": "@bridge.all_home_how", "ending": "won", "lost_at_most": 0}, "old_well": {"title": "@bridge.well", "about": "@bridge.well_how", "secret": true}}
```

## Posts

In `posts` of a scenario. A post is a command that somebody takes over when its holder is out.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `side` | side | Whose command it is. |
| `held_by` | people | The people who can hold it, in order. The first one who can has it at the start. Nobody gets it back. |
| `takes` | time, usually `"0:20"` | How long until the next one has taken over. Also how long somebody may lie wounded before they are out. |
| `leads` | groups | The groups under this command. Can be left out. |
| `while_vacant` | `go_on` or `hold`, usually `"go_on"` | `go_on`: nothing happens. `hold`: groups of `leads` that the AI leads stop and stay until somebody takes over. Those that the story leads take no notice. |

```json
{"east_command": {"side": "east", "held_by": ["riker", "voss"], "takes": "0:20", "leads": ["guards", "reserve"], "while_vacant": "hold"}}
```

## Places

In `places`. A place has `at` and `radius`, or `path`, or it moves.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `at` | [x, z] | The middle, in metres from the middle of the map. `x` grows to the east, `z` to the south. |
| `radius` | number | How far it reaches, in metres. |
| `path` | [[x, z], ...] | The points of a path. |
| `around` | who | Instead of `at`: goes where this group or person goes, and stays where they fell. With `hold` it makes a bodyguard. |
| `seen_by` | group | Instead of `at`: where this group last noticed an enemy. Doesn't exist before that. |

```json
{"riker_spot": {"around": "riker", "radius": 30}, "contact": {"seen_by": "lookout", "radius": 40}}
```

## Music

In `music`. The step `music` plays an entry, or `for` lets it begin by itself. One entry plays at a time, and it gets softer while somebody speaks. It has `file`, or `files` for a queue.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `file` | text | The sound file, such as `"media/night.ogg"`. |
| `files` | [file, ...] | Instead of `file`: 1 to 20 files that play one after the other. |
| `shuffle` | yes no, usually `false` | The files in another order each round, the same for all players. |
| `loudness` | number (1 to 100), usually `100` | In percent. The player's own volume comes on top. |
| `once` | yes no, usually `false` | Ends when it is over, with `files` after the last one. Otherwise it begins again. |
| `fade` | time | How long one track goes over into the next, up to `"0:20"`. Left out: one directly after the other. |
| `pause` | time | Silence between two tracks, up to `"10:00"`. Not together with `fade`. |
| `for` | ending | Begins by itself: `briefing`, `battle` (when the battle begins) or an ending. Several stand in a list. An ending without music of its own takes that of `won` or `lost`. |

```json
{"night": {"file": "media/night.ogg", "for": ["briefing", "battle"], "loudness": 60}, "fight": {"files": ["media/drums.ogg", "media/brass.ogg", "media/low.ogg"], "shuffle": true, "fade": "0:03"}}
```

## Sounds

In `sounds`: rain, a siren, distant guns. The step `sound` plays an entry, or `for` lets it begin by itself. The story has to be clear without them.

| Field | What goes in | Meaning |
| --- | --- | --- |
| `file` | text | The sound file, such as `"media/rain.ogg"`. |
| `files` | [text, ...] | Instead of `file`: up to 12, played one after the other. |
| `shuffle` | yes no, usually `false` | With `files`: in a random order, never the same twice in a row. |
| `one` | yes no, usually `false` | With `files`: only one of them each time, at random, such as for shots. Usual with a `kind`, unless there is `shuffle`. |
| `repeat` | yes no, usually `false` | `true`: from the front again, until a step stops it. A number: so many times. |
| `pause` | time | Silence before the next one. |
| `pause_up_to` | time | The longest silence. Then each is a random time between the two. |
| `loudness` | number (1 to 100), usually `100` | In percent. |
| `at` | place | Where it comes from. It is loudest inside of the place. Left out: heard everywhere. |
| `reach` | number (10 to 2000), usually `200` | With a place: how many metres from its edge it is heard. |
| `kind` | sound kind | Fills in `loudness`, `reach`, `vary` and `carries` where left out, and limits how many play at once. |
| `vary` | number (0 to 30) | With a `kind`: by how many percent it differs each time, so that it doesn't sound like a machine. |
| `carries` | number (1 to 1000) | Metres at which people hear it, for `hears`. |
| `for` | ending | Begins by itself: `briefing`, `battle` (when the battle begins) or an ending. Several stand in a list. In a briefing and at the end it is heard without a place. |

```json
{"rain": {"file": "media/rain.ogg", "repeat": true, "for": ["briefing", "battle"], "loudness": 40}, "thunder": {"files": ["media/thunder_1.ogg", "media/thunder_2.ogg"], "shuffle": true, "repeat": true, "pause": "0:20", "pause_up_to": "0:50", "for": "battle"}, "siren": {"file": "media/siren.ogg", "at": "town", "reach": 400, "repeat": 3}, "window": {"files": ["media/glass_1.wav", "media/glass_2.wav"], "kind": "breaking", "at": "house"}}
```

## Ready-made steps

Own steps that come with the Box. A scenario uses them like its own. One of its own with the same name goes before.

- `take_a_look` with `who` (group), `at` (place): They go and look, and return to what they did if they find nobody.
- `fall_back` with `who` (group), `to` (place): Smoke, back to the place, and hold it.
- `raise_alarm` with `who` (group), `other` (group), `enemy` (group), `after` (time): After some seconds the one who saw it warns another group, if still alive.
- `counter_attack` with `first` (group), `second` (group), `at` (place): The nearer of two groups that isn't under fire attacks the place, and holds it.
- `guard_person` with `who` (group), `near` (place): They stay around somebody, wherever that person goes. The place has to be one with `around`.

## Goals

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

## Orders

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

## Units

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

## Unit types

What an entry under `unit_types` may change, beside `from`, `name` and `about`. How they work is in [format.md](format.md#unit-types-in-packjson-or-in-a-scenario). In percent, 100 is the normal unit. What isn't written stays as in `from`.

| Field | Meaning | For | It can be | Such as |
| --- | --- | --- | --- | --- |
| `health` | How much it takes. More doesn't stop a shot that destroys a vehicle at once | men and vehicles | 25 to 250 percent | `150` |
| `speed` | How fast it moves | men and vehicles | 50 to 150 percent | `120` |
| `skill` | How experienced the men or the crew are. For men it already changes how they shoot, see and react, and the percentages below count from there | men and vehicles | a skill | `"veteran"` |
| `special` | Special forces: as skilled as anybody can be, and with more equipment. `skill` then does nothing | men | true or false | `true` |
| `men` | Who is in it, from the first to the last. If a group asks for more, the rest are riflemen | men | a list of roles, 1 to 12 men | `["gunner", "medic", "rifleman", "rifleman"]` |
| `uniform` | Which of the side's uniforms everybody wears. Without it, a mix as usual | men | 1 to 5 | `3` |
| `mark` | The sign on the map. Without it, the game chooses one | men | a mark | `"recon"` |
| `sight` | How far they see | men | 25 to 200 percent | `130` |
| `accuracy` | How closely they shoot | men | 50 to 400 percent | `150` |
| `fire_rate` | How fast they shoot | men | 40 to 250 percent | `120` |
| `damage` | How much their bullets do | men | 25 to 300 percent | `120` |
| `reaction` | How quickly they react | men | 25 to 400 percent | `150` |
| `nerve` | How well they bear being shot at | men | 50 to 300 percent | `150` |
| `aggression` | How eager they are to attack | men | 0 to 200 percent | `130` |
| `discipline` | How well they hold their fire and their place | men | 0 to 200 percent | `130` |
| `magazines` | Spare magazines for each man | men | 0 to 40 | `10` |
| `grenades` | Hand grenades for each man | men | 0 to 12 | `4` |
| `smokes` | Smoke grenades for each man | men | 0 to 6 | `2` |
| `rockets` | Rockets for each man with a launcher. Others can't get any | men | 1 to 12 | `4` |
| `model` | Which vehicle it is, for either side. It has to be of the same kind as `from` | vehicles | a vehicle | `"leopard"` |

- **Roles:** `rifleman`: Rifleman. `gunner`: Machine gunner. `marksman`: Marksman. `medic`: Medic. `support`: Support. `rocket`: Man with an anti-tank rocket launcher. `anti_air`: Man with an anti-aircraft launcher. `engineer`: Engineer. `drone`: Drone operator. `mortar`: Mortar, two men. `missile`: Anti-tank missile, two men. `sniper`: Sniper and spotter, two men.
- **Skills,** from the lowest: `green`: As new men are. `trained`: Knows the basics. `seasoned`: Has been in several fights. `veteran`: Has seen nearly everything. `elite`: The highest.
- **Marks:** `rifles`, `mg`, `at`, `recon`, `engineers`, `mortar`, `snipers`, `anti_air`, `missile`, `support`.
- **Vehicles:** `maxxpro` (from `truck`), `kozak` (from `truck`), `stryker` (from `apc`), `bradley` (from `ifv`), `bmp` (from `ifv`), `leopard` (from `tank`), `t90` (from `tank`).
- **An example:** `{"from": "rifles", "name": "Commander", "men": ["marksman"], "skill": "veteran", "health": 150}`
- **Common mistakes:** `"health": 1.5` is refused. Half as much again is `150`. `"men": 4` doesn't set how many come. `men` is a list of roles; how many come stands in the group, as in `"units": ["guard:4"]`. A type made from one with `"health": 150` doesn't add to it: `"health": 200` is twice the normal unit, not twice the other type.

## Things on the map

How they work is in [map.md](map.md). Metres, and degrees clockwise from north.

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
| `buildings` | `house` | House | `at`, `size` ([front, depth], 6 x 6.5 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (1 to 2), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `farm` | Farmhouse | `at`, `size` ([front, depth], 9 x 8 to 12 x 11 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `barn` | Barn | `at`, `size` ([front, depth], 11 x 7 to 13 x 8 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `church` | Church | `at`, `size` ([front, depth], 10 x 9 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `block` | Block of flats | `at`, `sections` (1 to 8), `facing`? (0, 90, 180 or 270), `floors`? (2 to 12), `seed`? (1 to 2147483647), `damage`? (0 to 100) |
| `changes` |  | Change to a building | `at`, `damage`? (0 to 100), `gone`? (true or false), `keep_yard`? (true or false) |
| `craters` |  | Crater | `at`, `radius` (1 to 12) |
| `props` | `tree` | Tree | `at`, `tall`? (3 to 14), `seed`? (1 to 2147483647) |
| `props` | `bush` | Bush | `at`, `seed`? (1 to 2147483647) |
| `props` | `hedge` | Hedge | `points`, `seed`? (1 to 2147483647) |
| `props` | `stone_wall` | Stone wall | `points`, `tall`? (0.8 to 2.5) |
| `props` | `fence` | Board fence | `points`, `tall`? (1 to 2.2) |
| `props` | `car` | Car | `at`, `facing`? (0, 90, 180 or 270), `burnt`? (true or false), `seed`? (1 to 2147483647) |
| `props` | `truck` | Truck | `at`, `facing`? (0, 90, 180 or 270), `burnt`? (true or false), `seed`? (1 to 2147483647) |
| `props` | `bale` | Bale of hay | `at`, `seed`? (1 to 2147483647) |
| `props` | `crates` | Stack of crates | `at`, `seed`? (1 to 2147483647) |
| `props` | `clearing` | Clear the trees | `outline` |
| `props` | `bridge` | Bridge | `points`, `look`? (`"stone"` or `"concrete"`) |
| `props` | `causeway` | Causeway | `points` |
| `country.starts` |  | Starting place | `at`, `side`? (a side) |
| `country.towns` | `town` | Town | `at`, `radius` (40 to 90), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `city` | City | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `industry` | Industrial town | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.roads` |  | Road | `points` |
| `country.rivers` |  | River | `points`, `width` (12 to 26), `mouth`? (12 to 26), `banks`? (`"usual"` or `"bare"` or `"reeds"` or `"stones"`) |
| `country.woods` |  | Wood | `outline`, `density`? (20 to 100) |
| `country.plateaus` |  | Plateau | `outline`, `level` (1 to 2), `ramps`? (list of `{ "at": [x, z], "width": 14 }`, 8 to 40 m wide) |
| `country.hills` | `hill` | Hill | `points`, `width` (30 to 600), `height` (1 to 30), `top`? (0 to 80) |
| `country.hills` | `hollow` | Hollow | `points`, `width` (20 to 400), `height` (1 to 30), `top`? (0 to 80) |
| `country.lakes` | `lake` | Lake | `points`, `width` (30 to 300), `banks`? (`"usual"` or `"bare"` or `"reeds"` or `"stones"`) |
| `country.lakes` | `marsh` | Marsh | `points`, `width` (30 to 300) |
| `country.fields` | `ploughed` | Ploughed field | `outline` |
| `country.fields` | `stubble` | Stubble field | `outline` |
| `country.fields` | `green` | Green field | `outline` |
| `country.fields` | `sunflowers` | Sunflowers | `outline` |
| `country.fields` | `fallow` | Fallow field | `outline` |
| `country.fords` |  | Ford | `at`, `width` (10 to 120) |

## The player's radio

Optional. What a mission wishes of the player's radio, the mod Defilade - Radio. The player is asked once, and only a yes lets the mission's music play in place of theirs. Without `radio`, a mission that has `music` asks to take over. Whoever says no hears their own music, and still every voice and every sound. So never let music alone tell something.

| Field in `radio` | It can be | Meaning |
| --- | --- | --- |
| `take_over`? | yes no | The mission's music plays in place of the player's. Left out: yes, if the scenario has `music`. |
| `hide_widget`? | yes no | The radio isn't on the screen while the mission runs. A key brings it back. |
| `station`? | music | An entry of `music` that everybody finds as a station on their radio while the mission runs, also after a no. |
| `name`? | text | What the station is called. Left out: the title of the scenario. |
| `dial`? | number, 30 to 87.5 | Where on the dial the station would like to be, in steps of 0.5. If that is taken, it gets the next free place. |

An example: `"radio": {"take_over": true, "hide_widget": false, "station": "night", "name": "Night watch", "dial": 54.5}`

## Who sits in a vehicle

Optional, off unless it says `"dismount": true`. Players then have the window of the mod Dismount: who sits where in the vehicles they lead, and buttons to let men out one by one or all at once. Otherwise neither the window nor its key does anything while the scenario runs. Never build a goal that needs it: without that mod the mission plays on, and men get out by the game's own keys.

## Gods Eye View

Gods Eye View: whoever plays alone, or the host of a lobby, can change the running battle from above. Every scenario allows it. `"gods_eye": "no"` forbids it, and a list allows only these parts. A role can have a `gods_eye` of its own. In a lobby the host switches it on, and everybody is asked before the match.

| Part | What the host can do with it |
| --- | --- |
| `units` | Bring in soldiers and vehicles, move them, heal them, take them away |
| `control` | Give orders to every unit, decide who leads it, and let the AI lead a side |
| `triggers` | Add events to the running mission, and start or stop them |
| `effects` | Shells, smoke, fire and explosions |
| `messages` | Messages, goals and marks for the players |

An example: `"gods_eye": ["units", "messages"]`

### Limits

**Not built yet.** Instead of `"yes"` or a list, `gods_eye` can be an object with limits, in a scenario or in a role. Whoever has it can do only what stands under `can`, for the price that stands there. Everything else isn't shown. Looking around is always possible. In a scenario the limits are for everybody together who has Gods Eye View without a role for it.

`resources`: what can run out, at most 4. The name of each is a number in `values`, with `least` 0: its `start` is there at first, and its `most` is all that can be had at once. So steps give and take with `add`, conditions ask for it, and texts show it.

| Field | It can be | Meaning |
| --- | --- | --- |
| `name` | text | What it is called on the screen. |
| `sign` | men or supplies or shells or star, usually `"supplies"` | The sign beside it. |
| `each_minute` | number, 0 to 1000, usually `0` | So many come back in each minute of battle, spread evenly. |

`can`: what may be done, at most 12 entries, each with a name of your own. Two entries may do the same for different units or sides, so that a squad costs 10 and a tank 40.

| Field | It can be | Meaning |
| --- | --- | --- |
| `do` | bring or order or move or heal or refill or remove or smoke or explode or fire or lay_mines or say | What it is. |
| `name` | text | What stands on the button. Left out: the usual name. |
| `costs` | {value: number} | What it costs, in one or several resources. Left out: nothing. |
| `for_each` | time or man or vehicle, usually `"time"` | What the price is for: each time, or each man or vehicle that is brought or helped. For `bring`, a time is one squad or vehicle. A vehicle costs as much as one man where the price is for each man, and the other way round, so that nothing is free by mistake. |
| `most` | number, 1 to 1000 | So many times in the battle. Left out: as often as wanted. |
| `rest` | time | The wait after each time. Left out: none. |
| `places` | [place, ...] | Only inside of one of these places. Left out: anywhere. |
| `enemy_at_least` | number, 0 to 500, usually `0` | Not closer than so many metres to an enemy. |
| `units` | [unit, ...] | Which units, also unit types of your own. Has to be there for `bring`. |
| `side` | side or [side, ...] | Whose units or mines. Left out: the role's own side. A role without a side has to say it for `bring` and `lay_mines`, and may otherwise do it with every side. |
| `led_by` | me or ai or seat or {place: me or ai or seat}, usually `"me"` | To whom they belong once they are there. A table names each of `places`. |
| `size` | size, usually `"medium"` | How large it is. The player can't change it. |
| `for` | time | How long it lasts. The player can't change it. |
| `count` | number, 1 to 60, usually `12` | How many mines. |

| `do` | What it is | Fields it has beside `name`, `costs`, `most` and `rest` |
| --- | --- | --- |
| `bring` | Bring in men and vehicles. | `for_each`, `places`, `enemy_at_least`, `units`, `side`, `led_by` |
| `order` | Give orders. | `for_each`, `side` |
| `move` | Set somebody down somewhere else. | `for_each`, `places`, `enemy_at_least`, `side` |
| `heal` | Heal somebody. Their magazines are full again, too. | `for_each`, `side` |
| `refill` | Bring new men and vehicles for those a group has lost. A price for each man or vehicle counts those who come. | `for_each`, `side` |
| `remove` | Take somebody off the field. | `for_each`, `side` |
| `smoke` | Smoke at a spot. | `places`, `enemy_at_least`, `for` |
| `explode` | An explosion at a spot. | `places`, `enemy_at_least`, `size` |
| `fire` | Artillery on a spot. | `places`, `enemy_at_least`, `size`, `for` |
| `lay_mines` | Mines around a spot. | `places`, `enemy_at_least`, `side`, `count` |
| `say` | Write to the players. |  |

An example: `"gods_eye": {"resources": {"infantry": {"name": "Infantry", "sign": "men"}}, "can": {"squads": {"do": "bring", "units": ["rifles", "mg"], "side": "west", "costs": {"infantry": 1}, "for_each": "man", "enemy_at_least": 30}, "smoke": {"do": "smoke", "for": "0:25", "most": 2, "rest": "1:00"}}}`

## Difficulty

The player, in a lobby the host, picks one of three levels. Every scenario has them, and a value `difficulty` that tells which it is. `difficulty` in a scenario says what easy and hard change, in percent, for `ours` (the side that players lead) and `theirs`: every field of a unit type that is a percentage. A level that isn't there changes what `usual` says. `normal` is the battle as made. `begins` names the first choice. `"difficulty": "none"` leaves only normal, and so do players on both sides.

| Level | Meaning | What it changes by itself |
| --- | --- | --- |
| `easy` | Our side takes more, and the enemy shoots worse and reacts later | `{"ours": {"health": 130, "nerve": 130}, "theirs": {"accuracy": 75, "reaction": 75}}` |
| `normal` | The battle as its maker built it | Nothing, ever |
| `hard` | The enemy shoots better, reacts faster and holds out longer | `{"theirs": {"accuracy": 130, "reaction": 130, "nerve": 120}}` |

An example: `{"easy": {"ours": {"health": 150}}, "hard": {"theirs": {"accuracy": 140, "health": 120}}, "says": {"hard": "Their guns are better, and a second truck comes"}}`

- A value of your own can't be called `difficulty`, and no step can change it.
- `"hard": {}` changes nobody. That is right if only groups and events differ, with `"with": { "difficulty": "hard" }` and `{ "value": "difficulty", "equals": "hard" }`.
- `says` tells the player what is different on a level. It changes nothing by itself.

## Kinds of sounds

The `kind` of an entry in `sounds`. It fills in what the entry leaves out.

| `kind` | Meaning | `loudness` | `reach` | `carries` | `vary` | Heard at once |
| --- | --- | --- | --- | --- | --- | --- |
| `steps` | Somebody walks, runs or crawls. | 45 | 30 | 4 | 8 | 4 |
| `voice` | A call or a scream, nothing that the story needs. | 80 | 60 | 15 | 0 | 4 |
| `creature` | An animal or a monster. | 75 | 80 | 10 | 10 | 5 |
| `door` | A door, a gate, a shutter. | 60 | 40 | 8 | 4 | 3 |
| `thing` | Something falls or clatters. | 55 | 50 | 8 | 6 | 4 |
| `breaking` | Glass, wood or a wall breaks. | 85 | 120 | 25 | 6 | 4 |
| `shot` | A shot or a burst. | 100 | 600 | 60 | 4 | 6 |
| `blast` | An explosion. | 100 | 1500 | 150 | 5 | 4 |
| `engine` | A car, a generator. | 70 | 200 | 40 | 0 | 4 |
| `alarm` | A siren, a horn, a bell. | 80 | 400 | 120 | 0 | 2 |

## Short lists

- **Protection of a person:** `no`: Like any other soldier. `wounded_only`: Can be badly wounded, but doesn't die of it. An explosion right beside them can still kill them. `full`: Nothing hurts them.
- **Skill:** `green`: As new men are `trained`: Knows the basics `seasoned`: Has been in several fights `veteran`: Has seen nearly everything `elite`: The highest
- **Temper:** `steady`: Keeps calm under fire. `cautious`: Stays back and in cover. `bold`: Goes forward early. `jumpy`: Shoots early and ducks for long. `patient`: Waits for a good shot.
- **Sign:** `own_side`: Only their own side sees it. `when_noticed`: Their own side always sees it, the enemy while they have them in sight. `always`: Everybody sees it. `never`: Nobody does.
- **How people talk, `talking`:** `voices`: The recording of a line is played. A line without one is only text. `noises`: Each line has noises, in time with its text. Recordings aren't used. `mixed`: The recording where there is one, and noises for every other line. `text`: Nothing is heard.
- **Where sounds are heard from, `hear_from`:** `camera`: From where the player looks, the usual. `own`: From the `person` of the player's seat, with marks around them for sounds with a `kind`. Players can switch it off.
- **Noise:** `mumble`: Somebody talks in an ordinary voice, without words. `gruff`: The same, deep and rough. `squeak`: The same, small and quick. `whisper`: The same, only breath. `soft`: Round, soft tones. `blip`: Short, hard tones, as from an old console. `robot`: A machine that talks, all on one note. `teletype`: Keys that strike paper.
- **Owner of a group:** `story`: Does what the events order, and defends itself. `ai`: The game's AI leads it. `player`: The player whose seat it has. `frozen`: Doesn't move or react.
- **Who leads a side, `led_by`:** `players`: People, by seat. `story`: The events. `ai`: The game's AI leads every group without another owner.
- **What a scenario `needs`:** `bases`: Bases and buying. `fog`: Fog of war.
- **Sizes:** small, medium, large. **Inks:** blue, red, black.

## Limits

A scenario from a stranger mustn't freeze the game, so there are upper limits.

| What | At most |
| --- | --- |
| file kb | 2048 |
| pack kb | 8192 |
| languages | 40 |
| campaigns | 20 |
| missions | 200 |
| scenarios | 100 |
| with mods | 8 |
| mod data kb | 64 |
| mod data values | 5000 |
| sides | 6 |
| seats | 12 |
| kind letters | 24 |
| role letters | 300 |
| paragraphs | 6 |
| choices in role | 3 |
| answers in choice | 6 |
| text letters | 600 |
| level letters | 90 |
| name letters | 48 |
| groups | 200 |
| units in group | 40 |
| men | 600 |
| places | 300 |
| path points | 100 |
| events | 1000 |
| stages | 100 |
| blanks | 200 |
| steps in list | 200 |
| talks | 500 |
| music | 20 |
| sounds | 40 |
| files in sound | 12 |
| sound times | 100 |
| tracks | 20 |
| track fade | 20 |
| track pause | 600 |
| voice seconds | 180 |
| lines in talk | 100 |
| choices | 4 |
| calls | 6 |
| own step depth | 8 |
| condition depth | 12 |
| values | 300 |
| goals | 60 |
| steps in moment | 500 |
| events in moment | 256 |
| waiting | 256 |
| works | 500 |
| buildings | 200 |
| changes | 400 |
| craters | 500 |
| props | 600 |
| props metres | 4000 |
| clearings | 24 |
| crossings | 16 |
| yards | 40 |
| line points | 64 |
| line metres | 1000 |
| map points | 16000 |
| eye resources | 4 |
| eye helps | 12 |
| eye units | 80 |
| towns | 25 |
| roads | 80 |
| rivers | 4 |
| woods | 500 |
| plateaus | 24 |
| hills | 60 |
| lakes | 24 |
| fields | 60 |
| fords | 24 |
| pieces | 100 |
| step depth | 8 |
| times | 100 |
| while rounds | 1000 |
| groups in list | 40 |
| lists | 60 |
| watched groups | 60 |
| sum letters | 1000 |
| people on field | 40 |
| posts | 20 |
| achievements | 50 |
| people in post | 6 |
| desk positions | 2000 |
| unit types | 60 |
| men in type | 12 |
