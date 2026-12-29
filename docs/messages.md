# Messages between engine, game layer and screens

Version 1. This page fixes what the three parts of the mod say to each other, so that they can be built apart. The words inside a scenario are in [format.md](format.md) and [words.md](words.md). Change this page only by pull request.

```
              facts, happenings                  what to show
 Game layer  ------------------->  Story engine  ------------>  Screens
             <-------------------                <------------
                   orders                       answers, skips
      <------------------ start, pause, leave ------------------
```

- **Story engine** (`story/`): decides what happens. Knows nothing about Defilade. Runs only on the host.
- **Game layer** (`game/`): the only part that touches Defilade. It also owns the clock: it holds the engine and calls it.
- **Screens** (`screens/`): show things and pass on what a player does. They decide nothing.

## Rules for every message

1. A message is a Dictionary that survives JSON: text, whole and decimal numbers, true or false, lists, Dictionaries. No objects, no `Vector3`. JSON turns `2` into `2.0`, so read numbers with `int()` where they count something.
2. `"m"` says which message it is. `"t"` is battle time in seconds, on everything the engine sends.
3. Things are named as in the scenario file: `"group": "column"`. Everyone has the pack, so **words aren't sent**. A text is the entry from the file, such as `"@bridge.title"`, and each computer looks it up in its own language.
4. `"to"`, on what the screens get, says who sees it: `"everyone"`, a side or a seat. The game layer sends it only there. Whoever plays alone has every seat of their side, so they get everything except what is only for the other side. (The checker refuses a seat and a side with the same name.)
5. Whoever gets a message it doesn't know leaves it out and logs that once. New messages and new entries may be added. Changing what one means raises the version.
6. What comes from another computer is checked by the host. It fills in `"seat"` itself and never believes the sender.

## Calling the engine

```gdscript
engine.setup(scenario, facts, start)  # start: {"seed": 7, "stage": "", "remember": {}, "seats": {"assault": "player"}, "host": "assault", "chosen": {"brings": "medic"}, "pace": 1.0, "test": false}
engine.hear(message)      # from the game layer or the screens; kept until the next tick
engine.tick(seconds)      # battle time since the last tick. Paused: don't call it, except with 0 to have a change by the host carried out at once
engine.for_game()         # Array of orders since the last call, oldest first
engine.for_screens()      # Array of what to show since the last call, oldest first
engine.picture()          # Array that brings an empty screen up to date: after loading, or for someone who joins late
engine.save()             # Dictionary, at any moment between two ticks
engine.load_state(saved)  # after setup. Orders still under way are given again with the same id
engine.load_state(saved, true)  # the same, but the seats stay as setup was told: others may play now
engine.what_happened()    # the log: {"t", "event", "step", "text"} for each entry
engine.why_not(event)     # each condition with what it has and what it needs
engine.report()           # how it ended, what a test expected, events that never ran
engine.ended()            # true once `end` was sent
engine.let_go()           # when the battle is over for good: engine and game layer hold each other, and would never be freed
```

`host` is the seat of the host, `""` if they have none: their answer decides a tied vote. Without it, the first seat with a player counts.

The engine only fills its two lists. It never calls the game layer or a screen, apart from asking `facts`.

## Facts: the engine asks the game layer

`facts` is an object of the game layer with these functions. They must be quick and change nothing. The engine asks at most four times a second for each fact and keeps the answer in between. `null` means "can't tell": the condition counts as not met, and the log says so.

| Function | Answer |
| --- | --- |
| `group(name)` | `{"men": 14, "vehicles": 1, "men_at_start": 20, "vehicles_at_start": 1}`. Men who can fight, crews included. Vehicles that still work. All 0 before the group is sent. The numbers may go up again, when a wounded man is helped |
| `inside(group, place)` | How many of these men are in the place. For a group that has only vehicles: how many of the vehicles |
| `side_inside(side, place)` | How many men of this side are in the place, crews included |
| `person(name)` | `"well"`, `"wounded"`, `"dead"`, or `"away"` if they aren't in this battle |
| `where(name)` | `[x, z]` of a group, a person or a place, also of a place that moves. `null` while it is nowhere |

`inside` takes a person or a side as well.

### Watching instead of asking

Asking for everything four times a second costs time in a big battle. So the engine says once, in `setup`, what it wants to know. The game layer looks at those things about four times a second, spread over the ticks, and speaks up when an answer is another one. Noticing an enemy exists only this way.

| Function | |
| --- | --- |
| `watch(list)` | A list of questions. The position in the list is the number of the question. The same question twice costs nothing |
| `watched(number)` | The answer as it is now |

| Question | Answer |
| --- | --- |
| `{"what": "notices", "who", "of", "how", "kind"}` | `{"count": 3, "by": "lookout", "seen": "platoon", "at": [x, z]}`. How many different enemies, which group noticed the last one, which group that one belongs to, and where. With `count` 0 there is nothing else in it. `of` can be left out for any enemy. `how`: `"seen"` (default) or `"heard"`, which includes seen. `kind`: `"any"` (default), `"men"`, `"vehicles"` |
| `{"what": "shot_at", "who"}` | true or false |
| `{"what": "low_ammo", "who"}` | true or false |
| `{"what": "hears", "who", "sound"}` | true while somebody of them is near enough to one of the engine's `noises()`. Without `sound`, to any of them |
| `{"what": "captured", "who"}` | true when they gave up and none of them can still fight |
| `{"what": "ruined", "place"}` | true when buildings are there and none of them stands. Without `watch`, the engine asks `ruined(place)`, if the game layer has that |
| `{"what": "inside", "place", "who"}` | A number, as from `inside` |
| `{"what": "group", "who"}`, `{"what": "person", "who"}` | As from `group` and `person` |

`who` and `of` are a group, a person or a side. Anything else gets `null`. `changed` for `notices` comes when the count changes, not when they only move. What isn't 0 or false at the start is told once.

The message is `{ "m": "changed", "watch": 4 }`, with `hear`. The engine then forgets the old answer and looks at the events that ask about it, so a change that isn't told is never noticed. A game layer without `watch` still works: the engine then asks `group`, `inside`, `side_inside` and `person` itself, and nobody notices anything.

Whether a side *holds* a place, for how long, and what "half of them" means is worked out by the engine.

## Engine to game layer: orders

Every order has an `"id"`, a number that only rises. The game layer answers each one with `done` or `failed`, once. An order with an id it already has is the same order, not a second one.

| `m` | Also in it | `done` means |
| --- | --- | --- |
| `send` | `group`, `by`: `"appear"` (`"walk"` isn't built yet), perhaps `place` (or `at` with `radius`) instead of the group's own place | They are on the field. The engine then gives their first order as a message of its own. It may send a group again whose people have all fallen or were removed: then new ones stand there, and its numbers at the start are theirs |
| `order` | `group`, `do`, and by kind `place`, `along` (a path), `vehicle` (a group), `forced`, `spread`, `rounds`, `quiet` (for `hold`: lie in wait) | See below |
| `owner` | `group`, `who`: `"story"`, `"ai"`, `"player"`, `"frozen"`; for `ai` perhaps `place` (or `at` with `radius`), for `player` the `seat`; `lent`: true if its player may take it back with an order | Handed over. The AI doesn't lead whoever sits in a vehicle until they are out |
| `may_lead` | `group`, `on` | Players may choose this group from now on, or not |
| `remove` | `group` | Gone, without counting as dead |
| `put` | `group`, `place` (or `at` with `radius`), perhaps `facing` | They stand there. An order they had is answered with `failed` and `"why": "replaced"`. `failed` with `no_room` if there is none |
| `lay_mines` | `place` (or `at` with `radius`), `side`, `count` | At least one of them lies there. `failed` if none found room |
| `warn` | `group`, `about`, `from` | Told. The group knows what `from` knows about these enemies, as if it had heard them |
| `protect` | `who`: a person, `how`: `"no"`, `"wounded_only"`, `"full"` | It holds |
| `kill` | `who`: a person | They are dead |
| `surrender` | `who`: a person, a group or a side | At least one of them gave up |
| `resupply` | `who`: a person, a group or a side | At least one of them is there |
| `revive` | `who`: a person, a group or a side | At least one of them got up |
| `collapse` | `place` (or `at` with `radius`) | The buildings there begin to fall, which takes a few seconds, and longer for a church, which falls in parts. `failed` if none stands there |
| `explode`, `fire`, `smoke` | `place`, `size`: `"small"`, `"medium"`, `"large"`; `seconds` | The last shell has landed. With 100 of `fire` and `smoke` under way, or 100 explosions within a second, the next is `failed` |
| `end` | `result`: `"won"` or `"lost"`, `results`, `ending`, `why` | The battle has stopped. The last order there is |

| `do` | Done when |
| --- | --- |
| `move`, `withdraw` | Most of the group is in the place, or at the end of the path |
| `attack` | Most are there, and no enemy who can fight is. Or their middle is within 12 m of the place, no enemy who can fight is that close to it, and they have come no nearer for a minute |
| `hold` | They have reached it. They go on holding |
| `stop` | At once. They stop where they are and defend themselves. Whoever rides in a vehicle stays aboard; the vehicle is a group of its own |
| `ride` | Everyone who can is aboard `vehicle` (a group). Whoever finds no seat stays behind. Whoever sits in another vehicle gets out of it first |
| `unload` | Everyone is out, except a man who drives because the crew is dead |
| `search` | They were there and looked around for `seconds` (45), or they have an enemy in sight |
| `patrol` | They walked `along`, or to `at` or `place` and back to where they were, `rounds` times. Without `rounds`, or with 0, never. It begins at the nearest point |

An order with `along` begins at the stretch of the path that the group is nearest to, so the same order given again after a `stop` goes on from there.

In place of `place`, a message may have a point: `at`: `[x, z]`, with `radius`. A place that moves is followed: when it is more than 15 m from where the group was sent, the order is given again, at most every 3 seconds. A group that holds such a place says `done` once and goes on following. Where nobody was seen yet, such a place is nowhere, and an order to it is answered with `failed`.

In an `attack`, squads advance until they are 40 m from the middle of the place and then storm. A storm that comes to a halt begins again after about 12 seconds, for as long as the order runs. An advance that gains no ground for 30 seconds goes on man by man, unless a player may take the group over. Whoever gains none for 4 minutes with an enemy near, or for one minute without, is sent once more. If that doesn't help for 2 minutes, or one without an enemy near, the order has `failed` with `stuck`. If most of them are in the place and so are enemies, they are sent once more after 90 seconds without a loss on either side, and after another 90 the order has `failed`, too; such a fight lasts 15 minutes at most. So does following a place that moves without ever coming nearer. Every order has an end that way, apart from a `patrol` without `rounds` and a `hold` that was reached. Vehicles that stop on the way are sent on. A group with a player keeps whatever other order its player gave.

A new order for a group replaces the one before. The old one is answered with `failed` and `"why": "replaced"`.

Where groups stand at the start isn't an order. The game layer reads it from the scenario, places every group without `waits`, and says `placed`. The engine then gives their first orders and owners as messages, like all later ones.

## Game layer to engine: happenings

| `m` | Also in it | When |
| --- | --- | --- |
| `placed` | `missing`: names of groups that couldn't be placed in full | Before the first tick |
| `done` | `id` | See above |
| `failed` | `id`, `why`: `"replaced"`, `"group_gone"`, `"stuck"`, `"no_room"`, `"unknown"`; `text` for the log | `"replaced"` isn't giving up: neither `arrived` nor `gave_up` comes true with it |
| `changed` | `watch`: the number of the question | Its answer is another one. Ask `watched` |
| `seat` | `seat`, `state`: `"player"` or `"empty"` | Someone leaves or takes a seat, also while the battle is still made ready. After the first ten seconds the engine tells that side with a `card` who leads those men now |
| `taken` | `group` | A player gave an order to a group that somebody else led, and may do so. Its `owner` is `player` now, and its order is over without an end: it neither arrived nor gave up |
| `lent` | `group` | The host of Gods Eye View gave a player's group to the AI or leads it for a while. As long as it lives, the battle isn't lost for want of anybody to lead. Over as soon as the group is a player's again |

Deaths aren't reported one by one. The engine sees them in `facts`.

## Engine to screens: what to show

| `m` | Also in it | Meaning |
| --- | --- | --- |
| `stage` | `stage` | A new stage began |
| `card` | `text`, `sub`, `seconds`, `names` | Title across the screen. `names` is there in our own sentences about seats, such as `{_who} has left the battle`: `{"_who": "@mill.left"}`. Each screen looks these names up in its own language and fills them in after the sentence was translated |
| `line` | `talk`, `line` (from 1), `who`, `say`, `by`, `kind`, `seconds`, `gone`, `look`, `voice`, `noises` | Someone speaks. `who` is the person who really speaks, also when they stand in for someone dead. `seconds` is for the text; the engine doesn't know how long a voice is, see below. Only for whoever comes in the middle of a line, `gone` says how many seconds of it are over, and `seconds` how many are left |
| `line_end` | `talk`, `line`, `cut` | Take it away. `cut` is true if it was broken off |
| `ask` | `ask` (a number), `talk`, `text`, `choices` (texts, in order), `default` (the choice that counts when nobody answers, from 1), `until` (battle time), `seats` (who may answer) | A choice is open |
| `answered` | `ask`, `choice` (from 1), `by`: a seat, `"vote"` or `"nobody"` | It is closed |
| `goal` | `goal`, `state`: `"open"`, `"done"`, `"failed"`, or `"gone"` when the host took it away in Gods Eye View; `text`, `optional`, `have`, `need`, `unit` | A goal appeared or changed. Goals are listed in the order of the scenario file. `unit` is `"seconds"` for a time and `"count"` for how many. `have` and `need` only where there is something to count, at most once a second |
| `call` | `call` (the name of the event), `text`, `state`: `"ready"`, `"rests"` with `until` (battle time), `"busy"` (not now) or `"gone"`; `left`, how often it still works, if that is limited | Something the player can call for |
| `counter` | `counter` (the name of a value), `state`: `"open"` or `"gone"`; `text`, `have`, `need`, `unit` as with goals | A number or countdown on the screen appeared, changed or is gone. It comes once a second at most for a countdown |
| `music` | `music` (a name from the part `music`, `""` for silence, or `"radio"`: the player's own radio goes on), `fade` in seconds, `after`, `back`, `seed`, `turn` | Plays in place of what played before. `after`: once the track that plays is over. `back`: once, then what was there before goes on. `seed`: a number from which every screen makes the same order, if the entry has `shuffle`. `turn`: the track, from 0, with which a queue without it begins, because it has begun before |
| `next_track` | `fade` | The next track of the queue, or what waits for the end of this one |
| `music_loudness` | `loudness` from 0 to 100, `fade` | How loud all music is from now on |
| `radio_widget` | `is`: `"shown"`, `"hidden"` or `"locked"` | The player's radio on the screen, for those who let the mission use it, see below |
| `sound` | `sound` (a name from the part `sounds`), `n` (its number in this battle), `starts` (battle time), `seed`, `loudness`, `fade` in seconds, and with a place `place` or `at`, `radius` and `spot` | Plays beside everything else. Which file comes when is worked out on each screen from `seed` and `starts`. The same `n` again changes loudness and place of the one that is playing. With a place but no `spot` it is nowhere, and nothing is heard |
| `sound_moves` | `n`, `spot` | Once a second for a sound whose place goes along with somebody |
| `sound_end` | `sound` (`""` for all), `fade`, perhaps `n`, `place` or `at` | Ends those that all of it fits |
| `mark` | `mark` (a number), `text`, `place` (or a point: `at` with `radius`), `ink` | Words that stay on the map. The same number again brings new words in place of the old ones |
| `look` | `place` (or a point: `at` with `radius`), `text` | A marker for 20 seconds, and F5 to look there. The camera stays with the player |
| `end` | `result`, `results`, `ending`, `title`, `why`, `seconds`, `goals` (name and state), `people` (name and how they are), `remember`, `losses`: `{"west": {"men": 6, "vehicles": 0}}` | For the closing screen and the campaign. Groups that were removed aren't losses. `losses` is `{}` in a scenario that says `"losses": false` |
| `achievement` | `achievement`, `for`: `"everyone"`, a side or a seat, `text`, `sub` | Somebody earned one of the [achievements](format.md#achievements). Between sides only the side of whoever earned it hears of it. Each computer notes it for its own player (`earn` in `format/library.gd`), and not in a try from the editor. `end` has all that were earned under `achieved`, each with who has it: `{"old_well": "everyone"}` |
| `trouble` | `text`, `event`, `only` | The engine stopped events, for example because of an endless loop. The battle goes on. `only`: just this event, which the host made during the battle, and only the host is told |

- **Values in texts:** `{waves}` and `{time_left:time}` in a text stand for values, which only the engine knows. So every message whose texts have some brings them in `with`: `{"waves": 3, "time_left": 90}`. The screens fill them in after looking the text up. `:time` writes seconds as minutes and seconds. `end` has all those of goals and endings in it.
- **How it ended for each side:** `results` has every side that people lead: `{"west": "won", "east": "lost"}`. With one such side it says the same as `result`. With two, look only at `results`: both can be `"lost"`, then nobody has won. The endings `won` and `lost` then come without title and text, because each screen looks up those of its own side.
- **Noises:** `"noises": true` in a `line` means that it is said in noises unless its `voice` is there and can be played. `voice` stays away when the scenario wants noises or only text. Only this mark is sent: each screen works the noises out by itself from who speaks and from the text it shows, so they fit every language. The player's own setting decides whether they are heard. They last as long as the text and change no time.
- **Voices:** the reader finds out how long a voice file is and puts it into the scenario it hands to the engine, so `seconds` is right on the host for everyone. Each screen looks for the file itself: whoever doesn't have it reads the text. Who comes in the middle of a line has fewer `seconds` left and hears the rest. A recording waits while the clock of the battle stands still.
- **Music for the briefing and the endings** isn't a message: the screens find it in the scenario (`for`). If the ending has none, the closing screen gives the player their own radio back (`give_back` in `steer.gd`). For the battle the engine sends it.
- **Which track it is** only the screens know, because only they know how long a file is (`music_queue.gd`). So the engine's whole picture has all that was asked for since the last music that began at once, in its order, each with its own `fade`, because the length of a fade decides when the next track begins, and with `gone`: how many seconds ago. The game layer puts in the real seconds, because music goes on in a pause, and keeps them with a save (`music_since`). A screen goes through it without a sound and begins where it would be now.
- **The player's radio** (the mod Defilade - Radio): `screens/steer.gd` asks through Radio's public interface whether the mission may take it over, and hands on `music`, `next_track`, `music_loudness` and `radio_widget`. Everybody answers for themselves, on their own computer. No answer ever gets into a message, to the host or into the story. Until a yes and after a no the music goes on without being heard, so a later yes finds it at the right place. If the radio comes in the middle, it is told everything since the last music that began at once.
- **The question** stands in the briefing (`screens/radio_question.gd`). Without a briefing the radio asks by itself. Whoever begins the battle without an answer has said no. Starting over doesn't ask again.
- **The clock:** the game layer calls `screens.tick(battle_time)` in every step of the battle, also when there is nothing to show. In a pause it doesn't, so countdowns hold still.
- **Words:** the reader has `words("@bridge.title")` for the pack that is open.
- **Where is it?** Screens ask the game layer on their own computer: `where("place", "ridge")`, also `"group"` or `"person"`. The answer is `[x, y, z]` or `null`.
- **`spot`:** the game layer adds `spot`: `[x, y, z]` to an open `goal` with a place, a `mark` and a `look`, before they go to any screen, because those who joined don't know the places. A place that moves is where it was at that moment. Without `spot` it was nowhere, and the words are only said.

From the game layer comes one more: `sign`, with `who` (a person), `on` and `to`. The name of this person belongs above them, or not any more. `to` is a side, a seat or `"everyone"`, and the same person can have one sign for each. Without `to` it is for the player at this computer. `soldier` is the number the game gave this man, which is the same on every computer in a match. Where they are, the screens ask in every frame with `where("person", who)`, which `begin_scenario` gets.

Gods Eye View adds, all explained in [gods-eye.md](gods-eye.md), "With others":

| `m` | Also in it | Meaning |
| --- | --- | --- |
| `eye` | `on`, `used` | The host is in Gods Eye View now, and has changed something in this battle |
| `reins` | `men`, `vehicles`: numbers in short, such as `"12-19,40"` | What this player can't lead now. For the game layer of a guest, never shown |
| `eye_led` | `quiet` | The host leads some of this player's units for now. `quiet`: they hold their fire until an enemy is close |
| `ruins` | `fell` | Not for a screen: which added buildings have fallen since the start, as JSON, for somebody who comes in late (`let_fall` in `land.gd`) |

`line` and `sign` carry `name` and `side` if the person was only added during the battle, and `end` has `helped` if the host changed anything.

`end` has `nobody_left` if it ended because a side has nobody left: that side, or `"everyone"`. If the ending has no text of its own, the closing screen says so.

## Screens to engine: what a player does

| `m` | Also in it | |
| --- | --- | --- |
| `answer` | `ask`, `choice`, `seat` | Only the first answer of a seat counts, and only while the question is open |
| `pace` | `times` | From the settings of whoever runs the story: how much longer lines, title cards and questions stay than the maker thought, from 1 to 5. It counts from the next one on |
| `call` | `call`, `seat` | The player calls for it. Only counts while it is `"ready"` for this seat. The answer is a new `call` message; without one for 3 seconds the button works again |
| `look_at` | `spot` | Only for `main.gd`, on this player's own computer: turn the view there. The engine never hears of it |
| `skip` | `talk`, `line`, `seat` | Alone, the talk moves on. With others, only the player's own screen hides it, and nothing is sent |

## Screens and game layer: around the battle

The engine has no part in these.

| Screens say | | Game layer says | |
| --- | --- | --- | --- |
| `start` | `pack`, `scenario`, `seat`, perhaps `chosen` (what was picked inside of the roles, as value and word, and `difficulty`), and for tests `stage`, `seed`, `test`. `main.gd` adds `reader`: the pack as it was checked, so that nothing is read a second time. From the editor that is the open scenario, which may not be in a file | `loading` | `part`: `"checking"`, `"map"`, `"players"` (with others: waiting for them), `"second"` (a second program starts first), `"works"`, `"placing"`; `share` from 0 to 1. Starting over on a new map has `why`: `"wish"`, `"loaded"` or `"down"`, see `again` |
| `begin` | The briefing was read. The clock starts when all are ready | `ready` | Everything stands still. Show the briefing, which is in the scenario |
| `pause` | `on` | `paused` | `on` |
| `again` | The same scenario from the start, on the same ground. With `fresh: true` the map is built anew first. That also happens by itself after loading, and when a building or bridge that the story needs is down (`again_needs_map` in `battle.gd`). With `level` (`"easy"`, `"normal"`) on another difficulty | `left` | Everything is cleaned up. Show the page that `leave` or `again` asked for |
| `leave` | `then`: `"page"`, `"menu"`, `"next"`, `"editor"` | `problem` | `text`, and `found`: the checker's list, if that is why. Nothing was started |
| `together` | The player wants to play with others. What the window for that says is in [together.md](together.md) | | |
| `page_closed` | The player left the Scenarios page. Bring the menu back | | |
| `tips` | `on`: whether the player wants to see the lines about our mod manager ([manager.md](manager.md)) | | |
| `check` | `pack`: check it now, after `check_not` | | |
| `check_not` | `pack`: the player doesn't want to wait for its check. A start that waited for it is off | | |
| `keep` | `pack`, `on`: a scenario that came from another player stays, or no longer | | The page is shown anew |
| `delete` | `pack`: delete it. The page has asked before | | The page is shown anew |
| `keep_work` | The host wants to keep what they changed in Gods Eye View as a scenario, offered on the closing screen | `kept` | `good`, and `text` in plain words: under which name, or why not |
| `put_back` | The player wants the copy of the saved war back, offered on the closing screen | `war_back` | `good`, and `text` in plain words: whether it worked, and where the copy is if not |
| `save` | Alone, or as the host of a match in notes, while the battle runs: save it with its story. `new`: beside the ones that are there, else in the place of the one that was saved or loaded last | `saved` | `good`, `clock`: the battle time in it, `slot`: its place, and `text` in plain words if it didn't work |
| `together` | The player opens the window for playing together. With `pack`, `scenario` and `slot`: to open a lobby from that save. Only for `main.gd` | | |
| `saves` | The player opens "Your saves", with `pack` and `scenario` if it is for one of them. Only for `main.gd`, which answers with `show_saves` | | |
| `continue` | `pack`, `scenario`, and `slot` for a certain save, else the newest: go on from it. `main.gd` adds what `start` said when it was saved | `continued` | `clock`, and `said`: what the pause shows of the talks. The battle stands still. Then comes everything from `picture()` |
| `forget` | `pack`, `scenario`, `slot`: delete that save. Only for `main.gd` | | |

`problem` also names `pack` and `scenario`, so that the page can show it in the right place. With `found` the files are wrong and Play is off. Without it the start failed only this once: the reason stands under "It didn't start" and Play stays on.

The screens turn `loading` with `players` into a line at the top, so that nobody waits in silence. For `map` in a battle of our own (`hides`, from `main.gd`), `works` and `placing`, and `checking` while a page is open, they draw a curtain with the title and how far it is, so that nobody looks at half a battlefield, or at the page between two missions. `main.gd` adds `title`, `pack` and `scenario`. `ready` takes it away, once the briefing has come in, and so do `continued`, `problem`, `left` and `end`. What is told before, such as signs above people, does not. `join`, for a guest on the way to the host's match, draws the same curtain with `host` and a button that says `leave`. `main.gd` itself sends the part `host` to a guest who is in and has heard nothing from the host yet.

When the saved war isn't what it was before, the game layer adds a `warning` in plain words to `end` before it passes it on, and to `left` when the player leaves. The screens show both, each with a button for `put_back`, and `war_back` in the same place.

To `end` `main.gd` adds a few things for this player's own screen, which are never sent to others: with others `played` (who had which role), `record`, with the best time and the endings found, `next`, the title of the next mission (with others only what the scenario names itself, for the host), and `over`, if a campaign has come to its end. They come from `format/library.gd`. The button for it says `leave` with `then`: `"next"`. The game layer leaves the battle, and `main.gd` opens the page and starts the next mission from there, so that a reason why it can't start has its place. In a campaign `start` then has `campaign`, `mission` and `remember` as well, and `gone` if people whom it carries along have died: `{"orlov": "gone"}`. `for_play` in the reader takes them out of their groups.

If the host changed the battle in Gods Eye View, `end` also has `above`: what they did, as lines with the minute. Everybody gets those. `keep` is only for the host's own screen, and puts the button for `keep_work` there.

The screens show a briefing if the scenario has one and the player is alone. Otherwise they answer `ready` with `begin` at once: with others nobody is kept waiting, and after `again` it has just been read. Leaving from the briefing is `leave`, like from a battle.

`left` has `then`: `"loaded"` when the player loaded another battle on the game's own page. If one of our stories is in that battle, `loading`, `continued` and the rest follow. If it can't go on, `problem` says why, and the battle goes on without it. `"saved"` on the closing screen, after a defeat, leads to the save by way of the page. `main.gd` adds `saved` to `end`, the battle time of that save.

While the game's own pause menu is open, the screens show a bar above it. `main.gd` calls `screens.pause(open)` for that. Its buttons send the same `again` and `leave` as the closing screen, and only when the player is alone.

## One battle, from start to end

1. Screens `start` or `continue`. `main.gd` waits until the pack is checked and refuses a scenario with mistakes. The game layer loads the map and places the groups.
2. It calls `setup`, tells the engine `placed` and the screens `ready`.
3. Screens show the briefing, then `begin`.
4. For each step of the battle: `hear` what happened, `tick`, then pass on `for_game` and `for_screens`.
5. The engine sends `end` to both. The game layer stops the battle, the closing screen shows, and the engine stays silent from then on.
6. Screens `again` or `leave`. The game layer cleans up and says `left`.

If the player leaves in the middle, the game layer lets go of the engine. Nothing is won, lost or remembered.

## A save

The game saves the battle, and the story lies inside of that save as one text (`format/saves.gd`), on the node that the game takes along anyway. So the two always belong together, whether the battle was saved with our button or on the game's own page. The text is written each time the battle comes to a stop, before anybody can save.

- In it: `engine.save()`, what `start` said, how far each order has come, shells still to come, who leads which group, how people are protected, what was said, and the ground already seen. Men, vehicles and AI leaders carry a mark that says which group or person they are.
- `print` is a fingerprint of the scenario without its words. If the scenario was changed otherwise, the story can't go on, and the player is told.
- `version` is raised when an older story can't go on with a newer engine. Nothing in the text is trusted: `from_text`, `is_whole` in the engine and `_is_ours` in `battle.gd` look at its shape before anything is taken over.
- Our saves are in `user://scenario_box/saves`, away from the player's own. Each scenario has up to five places there (`PLACES` in `format/saves.gd`), each a folder of its own with a note beside it for the pages. The first has the name that the only one had before, so older saves are still there.
- What the host changed in Gods Eye View goes along: the changes to the mission in the engine's part (`live`), what the mode itself remembers in `above`. Before anything else is looked at, `check_saved` in `gods_eye/live_story.gd` puts the changes through the checker, like a scenario. `print` stays the one of the maker's scenario.
- Other mods that play along hand over their part (`states`), at most 1 MB of plain data each: see [companions.md](companions.md). If one can't, nothing is saved.
- A scenario with `"saved_as": "notes"` is saved without the game. `<place>.notes` has the story, a moment as `moment` in `story/dry_run.gd` gives one, the `states`, and `above` as in a save of the game. What was changed from above lies in the engine's part and goes through `check_saved` here, too, before anybody is placed. Going on from there is a start (`_take_notes` in `battle.gd`) that places everybody as they were then, by the same way as "Play from here" in the editor. So a new field there goes into both.
- With others only the host saves, and only a scenario in notes. A lobby goes on from such a save: [together.md](together.md#saving-a-match-and-going-on-with-it).
- In a try from the editor and in a skirmish that Gods Eye View took over there is no saving of ours.
