# Gods Eye View

The host presses a key and goes from leading their team to changing the running battle from above: placing units, sending them, handing them to the AI, giving them triggers. This page is for people who change this part.

**Tried in the real game (0.1.261) alone, by a script: in a skirmish against the AI and in a scenario (December 2026).** With others, on two monitors by hand and over a whole evening it was only tried outside the game.

## What everything follows from

- **What the host does is written in the scenario's own words.** A squad placed live is an entry as in `groups`, a trigger one as in `events`, an order or a shell a step as in `do`. So checker, story engine and editor understand it, and what was built can be kept as a scenario.
- **One door.** Every change is an action, given to `act` in `gods_eye/mode.gd`. Screen, view and network change the battle in no other way.
- **Host only.** Nothing that another player sends ever becomes an action.
- **It's a right that is asked for anew each time.** `rights.now()` is asked before every action and once a second. When it ends, the mode closes at once.

## Parts

| File | |
| --- | --- |
| `gods_eye/mode.gd` | In and out, the picture for the screen, and `act` for the window at the battle |
| `gods_eye/battle_desk.gd` | The one door itself: rights, doing, taking back, the log. See "Several people" |
| `gods_eye/limits.gd` | Where a scenario limits the mode: what an action costs, and whether it is allowed. For battle, screen and dry run |
| `gods_eye/counting.gd` | What is left of those limits in this battle. See "Limits" |
| `gods_eye/history.gd` | Who did what, what takes it back, and who has changed the same thing since |
| `gods_eye/actions.gd` | The list of actions, their shape, and which right each needs. A trigger needs the rights of its steps, too, or shells would come through one where only triggers are allowed. Taking back brings one back without that |
| `gods_eye/units.gd` | Placing, moving, healing, removing |
| `gods_eye/control.gd` | Orders, queues, who leads whom, the host's own team meanwhile |
| `gods_eye/live_story.gd` | Triggers, steps and messages in the running story |
| `gods_eye/quick.gd` | Triggers in a few clicks: the ready-made ones, and drafts with blanks |
| `gods_eye/keep.gd` | Keeping what the host built as a scenario, and a diary of what they did |
| `gods_eye/skirmish.gd` | Whether it may be used in a skirmish of the game's own, and the host's wish for it. See "A normal skirmish with others" |
| `gods_eye/rights.gd` | Whether it may be used now, and for what |
| `gods_eye/limits.gd` | With limits ([format.md](format.md#limits)): what an action falls under, what it costs and what is missing. For battle, screen and dry run alike. It counts nothing |
| `gods_eye/agreement.gd` | With others: who has agreed ([together.md](together.md#gods-eye-view)) |
| `assistant/commander.gd` | An AI program that commands for the host ([commander.md](commander.md)). Its steps come with a name in `by`, so they don't go into the host's Undo, and `attend` keeps the mode on while it works, whatever the screens show |
| `gods_eye/pieces.gd`, `gods_eye/far.gd` | The same screens in a window that doesn't hold the battle. Not switched on, see "In a window without the battle" |
| `game/live_view.gd` | The camera and what is under the mouse |
| `game/spare.gd` | Keeps the view from above quick |
| `screens/gods_eye/panel.gd` | The screen |
| `screens/gods_eye/triggers.gd` | Its Triggers tab |
| `screens/gods_eye/mission.gd` | Its Mission tab: what the maker of the mission has for this player |
| `screens/gods_eye/allowance.gd` | What a mission lets this player spend, in words: prices, what is left, why not now. See "Limits on the screen" |
| `online/gods_eye.gd` | What the others in a match have to hear of it |

A part that is missing, or misses something in the game (`missing()`), switches off only its own actions. `off` in the picture says why.

## Actions

`{"a": "place", ...}`: a Dictionary that survives JSON. `actions.gd` has every field. A part answers in `act_<name>`:

```
{"ok": true, "made": ["eye_group_1"], "undo": [actions], "text": "Rifle squad placed"}
{"ok": false, "why": "in words for the host"}
```

- Every step for the story makes it look through the whole scenario. So whoever tells many groups something does it inside `at_once` in `control.gd`, which hands over all steps together, also when something is taken back.
- `undo` is a list of ordinary actions, in the order in which they have to be done. Doing them again answers with their own `undo`, and that is how "again" works. `null` for what can't be taken back.
- `text` is what happened. It stands in the log and beside the undo button. An empty one leaves no trace.
- A part doesn't call `act` for its own work. It uses the functions of the others: `mode.story.do(steps)`, and `mode.battle.nudge()` to have it carried out at once.
- `many` is several as one step.

## The screen

`screens/gods_eye/` has one file for each panel. `panel.gd` is the door: `setup(mode, look)`, `show_message(message)` and the signal `said`. `desk.gd` is one set of all panels. There can be two at once: over the battle in 3D, and in the map window. Both share the hand and what is chosen.

- The view only says what the hand did (`clicked`, `boxed`, `dragged`). `hand.gd` decides what that means, from what is held and chosen.
- Nothing is changed before the mode has answered. The panels show the picture, which comes four times a second, never what they hope for.
- `kit.gd` has what all panels share: buttons, sides, kinds of units, names, and why something can't be done.
- Whatever can't be taken back (`FOR_GOOD`, removing goals) asks for a second press or offers no Undo.
- The camera has W A S D, the arrows, Q, E and Shift, and hears them only while nothing in the panels has the focus. All other keys belong to `desk.gd`, and the list under F1 is in `help.gd`.
- An order put down on a unit is about that unit (`near`): attack and search hunt an enemy, hold stays with a friend.
- Where the two panels would leave no room between them, only one is open (`_arrange` in `desk.gd`): whoever is chosen, or the left one after a press on a tab.
- Groups with the same name on one side get a number (`called` in `units.gd`). Use that name in every line for the host, or nobody knows which one is meant.
- `unqueue` takes one waiting order out, counted from the end of the queue, because the first ones may begin while the host still points at them.
- "Tidy up" comes beside the number of men once it is yellow. It asks `units.idle()` when it is pressed, never by itself, and removes nobody without a yes.
- Whoever was just placed or copied is chosen, unless more of it is still in the hand. A panel is never built anew while the mouse is pressed on it, or the button would be gone under the click.
- While the host is in the view from above, the players' own list of goals is hidden (`covers_goals`). The host has it in the tab "Story".
- What the mission's maker has for this player, its numbers and what can be called for, stands in the tab "Mission" (`mission.gd`), which is only there while there is any. It is open at first if there is something to call for. `for_above` in `talk.gd` says what stands there, and a press goes to the button beside the goals (`call_for`), so there is one way only. F6 leads to it. In a window with room the numbers stay below the tabs whatever is open.
- What can be changed about the chosen ones (skill, name, ammunition, protection) is folded away under "More ...".
- In a low window, or with large text, messages stand under the top bar instead of above the orders.
- Favourites (`eye_favourites`) and the first steps (`eye_first_steps`) are kept in the player's settings, nothing else.

### Limits on the screen

A scenario can limit what somebody in the mode may do and spend (`gods_eye/limits.gd` has the rules). Without limits nothing on the screen is different.

- The screens read `allowance` in the picture: `limits` with names in the player's words, `resources` (what is left) and `can` (for each entry the times left, -1 for any number, and `ready_at` in battle time). `allowance` in `pieces.gd` makes it, for the window at the battle and for any other.
- `allowance.gd` in the screens is the only one that turns this into words. It asks `bill` and `lacks` of `limits.gd`, so a price on the screen is the price that the battle takes. **The battle decides,** and the screen only saves the player the way there.
- What the mission doesn't have isn't shown: a unit, an effect, a tab, or a formation of more tanks than it ever gives. What it has but can't be paid now stays there, pale, and says why and when it can.
- Below the tabs stands what is left. While something is in the hand, the ground shows where it may go.
- With nothing left, the screen says so and what still works. Looking around always does.
- Colour is never the only sign: a price that is too high also says what is missing.

After a change run `gods_eye.tscn` in `dev/screens` with `--try`, and `dev/tests/gods_eye_far.gd`. Tried outside the game only (December 2026).

### The small map

`M` shows the whole battle small in the corner of the 3D view, for hosts with one monitor. It is `overview.gd` of the editor with what `ground.gd` puts on it, which the map window uses as well. It makes way for the chosen ones.

### The map window

The battle in 3D is the main thing. For a second monitor, `second.gd` shows the same battle on the editor's map, in a window of the system. It can be open beside the 3D view, and also while the host leads their team (`beside` in the mode).

- It opens on another monitor than the game's, best on the right, and remembers its place (`eye_window`). If that monitor is gone, it begins anew where it can be seen. `place` decides that.
- It says what the mouse did in the same messages as the 3D view, so `hand.gd` decides for both.
- Godot's `Input` is shared by all windows. So `hands` tells the view to switch the game's own keys and mouse off while the map window has the focus.
- While the host leads their team, it leaves out enemies that team doesn't see, until the host presses otherwise. This needs `seen` in the picture.
- The land comes from `mode.land()`, once when the window opens. The game draws it from what it has loaded, so nothing is made anew.
- It doesn't wait for its monitor (no V-Sync), because two waiting windows could slow the game down.

Try both with `dev/screens/gods_eye.tscn`.

## Units

`gods_eye/units.gd` decides and says it in words, `game/hand_of_host.gd` does it.

| Action | |
| --- | --- |
| `place` | A group of the scenario that waits, sent at once. Looks at the nearest enemy unless `facing` says otherwise |
| `put` | Sets down at once. What they were ordered goes on from there. Men who go more than 60 m away from the rest of their group become one of their own |
| `turn`, `copy`, `split`, `join` | A copy of a whole group comes in full, as it is written. Men of several groups split off together become one new group. When two groups with a named leader join, the second one follows, and leads again once he is out |
| `heal`, `refill`, `change` | `refill` brings those who fell. `change`: `skill`, `safe` (nothing can kill them), `ammo`, `name` |
| `arrive` | Men who ride in from the edge of the map (`by` truck, apc or ifv), get out at the place and are led like the others of their side. The vehicles drive back, or `stay`. A group of vehicles drives in by itself, and `made` has only its name. An `order` with `queue` waits until the men are out, and `own` and `players` say who leads them then. Whatever else the host decides about them or the vehicles (`ENDS_RIDES` in `mode.gd`) ends the ride: they stop there, and whoever would have got them leads them |
| `board` | Seats men in a vehicle at once |
| `person` | Gives one man a `name`, so that triggers and goals can be about him. Of a group it is the first who can fight. Without a name he is nobody of the story again |
| `kill`, `remove` | Removed units come back with undo, man by man, with their seats, wounds and names. They are chosen then, if nothing else is |

`units.idle()` proposes whom to take away when the battle gets heavy: groups far from any enemy that have nothing to do, aren't led or seen by a player, have nobody with a name in them, and aren't named in the mission. An ordinary `remove` with these names does it.

- `who` holds groups, `"#412"` for a man and `"#v7"` for a vehicle. Who comes back has a new number, and the old one still finds them.
- **Read which vehicle came, never what was asked for.** A side may get its own of the kind. `field.asked_as` and `field.word_for` translate.
- Every change of a group's entry goes through `mode.story`, which checks the whole mission each time. So do many at once.
- What more than one part needs to know about a unit goes into `about`, which the picture asks four times a second.
- After a change run `dev/tests/gods_eye_units.gd`. Placing itself is tried outside the repository, also with thousands of random actions, each taken back and compared.

## Changing the running story

`mode.story` is `live_story.gd`. Each function answers `""` or why not, in words for the host. A mistake changes nothing.

```
story.add("groups", "eye_group_1", {...})     # an entry as in a scenario. A group needs "waits": true, and the step "send" brings it
story.take_out("events", "eye_event_2")       # refused while something else names it
story.add_all({"groups": {"eye_group_1": {...}}, "events": {"eye_event_2": null}})     # all or none
story.do([{"send": "eye_group_1"}], {"places": {...}})     # steps, once and now. The second is what they need besides
story.scenario()                              # the whole scenario as a file, with everything the host added
story.used_by("groups", "eye_group_1")        # who names it, in words
story.why_not("eye_event_2")                  # each condition of a trigger, and how far it is
```

- Parts that can change: `groups`, `places`, `events`, `goals`, `talks`, `people`, `values`. `sides`, `seats`, the map and the endings stay.
- Wherever a place is asked for, a point `[x, z]` or `[x, z, radius]` will do. In a trigger it becomes a place with a name, which goes when the trigger goes.
- What is on its way isn't disturbed. An event that comes back exactly as it was keeps what it has done, so taking back and doing again changes nothing.
- A trigger of the host that asks too much is turned off by itself. It never stops the mission.
- Players who joined don't have entries the host added. So the messages for the screens carry a point or a text in their place.
- A change among 200 triggers took 3 to 18 ms on a slow computer.

- "Set off now" (`live_run`) of a trigger that only waits for a time ends that wait. Any other one begins at its first step.
- What a save says about the host's changes goes through `check_saved` first, because anybody can write a save. It answers with what the engine may have, or why it gets nothing.

### Triggers in a few clicks

- `quick.gd` knows neither window nor battle. A **draft** is `when`, `do`, `again` (how often), `who` (the units it was begun with) and `lead`. A blank is `null`, and `missing` names those that are left. `action` makes the real action of it: one trigger, or one for each unit.
- A draft has words that the scenario format doesn't have, because there they take several entries: `bring` (units, `send` and their order), `say` (a person, a talk and its step), `goal`, and `in` (a time from now). `draft_of` with the scenario turns them back, so that a message or a wave can be changed or copied later. A new word of this kind needs both ways, and its line in `test_what_was_made_for_a_trigger_can_be_changed`.
- A goal that the host adds is `optional`, so it never ends the battle by itself. `ends` in `goals()` says whether settling a goal of the mission would, and the button in the tab "Story" warns of it.
- `went_off` in `live_story.gd` tells the host, while they look from above, that one of their own triggers went off without their press: once, and of one that repeats again after a minute at the earliest. A note (`{"m": "note", "text", "who"}`) with units or places in `who` gets a button that leads there.
- `again` is the time between two runs and `most` how many there may be. `in` is a pause at the beginning of each run, so where it is longer than `again`, the trigger asks for the time of the battle instead (`after`), or every run would wait as long as the first.
- A click on units as the target of a step means them (`NEAR` and the group in the draft). It becomes a place `around` that group, so the order goes wherever they are by then.
- A trigger that tells a player's group something borrows it (`owner` with `lend`), so that the player's next order counts. With `lead` false it isn't on loan, and only the host gives it back.
- What was made only for a trigger goes with it, and what a change leaves over goes at once. What has already come into the battle stays.
- The panel never shows a name like `eye_place_3` or two numbers for a place. `_called` in `live_story.gd` says "Bridge", "a place near Bridge" or "the marked place". While somebody makes a trigger, the battlefield shows its places (message `spots`).
- `dev/tests/gods_eye_story.gd` presses every ready-made one for every kind of group in every mission of this repository.

## Orders, and who leads whom

`gods_eye/control.gd`. It says everything in steps of the story (`order`, `owner`, `may_lead`) through `mode.story.do`, so the engine always knows who leads a group.

- **The last word counts.** A player's order goes before the story's, a trigger's and the AI's, and it ends the queue of the host. The exception is a group with the box "players can't command this" ticked (`players` is `false`): nobody can choose it, and an order that comes anyway is taken back.
- **On loan.** When the host orders a group that a player leads, the story leads it meanwhile (`lent` in `battle.gd`), the player can still choose it, and it goes back to them once the orders are done. After `hold` it stays, because holding has no end. The same goes for a group that the AI led: it does exactly what the host said, and then the AI leads it again, around the place it was sent to.
- **The queue** is ours, not the engine's. The next order goes out when the engine says that the last one has arrived. One that fails is passed over and the host is told. A trigger's new order ends the queue. `patrol` without an end lets nothing follow it. `wait` works only in a queue.
- **Another unit instead of a point:** `order` with `near` (a group) and `attack`, `search`, `hold` or `move`. It makes the place `eye_near_<group>` around that group, and the game layer follows places that move. `hold` is following somebody for good.
- **Patrol** with a point or a place goes there and back to where they stand now, without end unless `rounds` says so.
- **Lying in wait** is `hold` with `quiet`: once there, men hold their fire until an enemy is about 20 m away or shoots at them. Then their whole squad fires. `hold` without a place means where each group holds or stands, which is what the panel's button uses. `lie_in_wait` in `field.gd` gives each a hide of his own near there (`share_hides`) and sets it on the men, and `_rise` in `battle.gd` takes it back with every new order, so nobody goes on holding their fire by accident. `ambushes` in `battle.gd` says who has opened fire, which the host reads once and the panel shows. As far as we read, men in cover hide again by themselves when it is quiet, and those in the open go on firing at whoever they see. So the button offers `Lie in wait` anew then.
- **A trigger of the host borrows** a player's group: `{"owner": n, "to": "story", "lend": true}`. The player's next order takes it back, unless the box says no at that moment. So never open the box in a trigger for this.
- **Several groups to one point** get places beside each other, across the way they come. `together` turns that off. With `cover`, each goes to the best cover within 40 m, on the far side of `against` if that is given.
- **The AI for a side** (`side_ai`) takes the groups that a player leads on this side, those they may take over, and what the host placed, also what comes later. It leaves alone whom the host is giving orders by hand or has given to somebody, whom the scenario's story leads for itself, frozen ones, and what belongs to another player. Every 6 seconds it looks where each should go: `goals` (the open goals, each group the nearest that fewest go to), `enemies` or `here`. Switched off, everybody goes back to who had them, with their old order.
- `about(group)` has all of it for the screen: `owner`, `seat`, `players`, `order` and `queue` with `to` (a point for a line on the map), `ai_by`, `aim` (where the AI of its side sends it) and `why`. Whoever has got to where they hold still has that order here (`holds` in `about_group`), because they stay there.
- `own` with a `seat` gives a group to one player (the field `seat` of the step `owner`).
- What the host should hear without having asked goes out as `{"m": "note", "text"}` through `mode.told`, perhaps with `who`: an order that came to nothing, a player who took a group over, and groups of the own side that lose people while the host is up here (each at most every 30 seconds).

How a player's order is noticed: `game/reins.gd` reads what each unit was last told, `_listen_to_players` in `battle.gd` compares. Groups chosen on this computer and those the AI leads are looked at in every frame, the rest in turn, within 0.1 ms. This comes before the AI's next thought, or the AI would send them elsewhere first. On a joined computer `keep_off` takes out of the selection what that player may not lead; the numbers come from the host (`not_theirs`).

In a normal skirmish every squad and vehicle has a group of its own. On a side with people the AI works the same way there. A side without people has the game's own general, so `to_ai` only hands the group back to it, and an aim changes nothing.

`dev/tests/gods_eye_control.gd` tries it with the real story engine and a made-up battle.

## The 3D view

`game/live_view.gd` shows the real battle through a camera of its own. It says what the hand did, and the screen decides what that means, so it never changes the battle.

| Says | |
| --- | --- |
| `pointed` (`at`, `who`, `man`, `house`, `spot`, `seen`) | When something else is under the pointer, at most 10 times a second. `at` is null where there is no ground. `seen`: with something in hand, a player of another side is near enough to notice it appear there |
| `clicked` (`at`, `who`, `man`, `button`, `shift`, `ctrl`, `alt`, `double`, `facing`) | `facing` only if the hand pulled before letting go, with something in hand |
| `boxed` (`who`, `shift`, `ctrl`, `alt`) | Groups inside of a frame. With `alt` single men |
| `dragged` (`who`, `at` or `facing`, `done`, `cancel`) | Only what is chosen can be dragged. Until `done` nothing has happened |

| Hears | |
| --- | --- |
| `picture`, `chosen` (`who`) | |
| `hold` (`action`, `text`, `radius`, `good`, `why`) | What the pointer carries. Without `action` nothing |
| `go` (`at` or `who`, `stay`) | `stay` goes along with them, and so does the same `who` twice in a row. While the player leads their team, it moves the game's own camera |
| `keys` (`on`), `hands` (`on`) | Off while somebody writes, and while they are in another window of ours |
| `drop`, `glance` | Lets go of what is being dragged; from above and back |

- `game/aside.gd` switches off the game's own keys, screen, camera and fog of war, for this player's picture only, and puts them back in the same moment. Every part of the game's screen rests, wherever it hangs, and so does what comes up later. The game's own switch for its screen is off meanwhile, and put off again if the game turns it on. A layer is moved far out of the picture and keeps its `visible`, because the game goes on showing and hiding its parts by itself. What takes the player's orders is searched first and by itself: a big battle has more nodes than a search looks at, and orders that go on listening would hear the host's clicks. Whole pages (layer 40 and up) can still open, and only their small buttons are gone, like that of the mod loader. In a match, who is in which team hangs beside the game and drops down by itself, so all of it rests (`OF_MATCH`). Of the chat only the button does: lines still come up, and Enter still opens it. Whatever else has to rest goes there. It also lets the roofs come off over everybody's men and not only the player's own, so that the host sees who is in a house. The walk view of the editor uses it, too.
- Without a mouse: while somebody flies with the keys and the mouse points at nothing (it lies on a panel, say), the middle of the picture points, with a white cross there. Enter does what a click would do with what is in hand. Whoever takes something in hand from a panel can fly at once, because the panel gives the keys back.
- `open` and `close` may come many times in one battle. On the way in the picture glides from the player's own to ours, and back on the way out (`arrive` and `leave` in `eye.gd`). Keys, screen and fog are the game's again at once, only the picture takes a third of a second more. A click cuts that short, and somebody who wants no motion never sees it. `close(true)` skips it, for every way out on which the battle or the mod goes. Coming back up, the view is where the host left it, unless they have gone elsewhere with their team since: then it begins there.
- A sign shows a group's kind, side and number of men, how much of it is left (a bar, from the first loss on) and a burst for four seconds after it lost somebody. The way of a group is drawn when it's chosen or under the pointer.
- A hollow burst says that a group is being shot at.
- Whoever comes from a scope, a unit's eyes or a drone leaves that first, by the game's own way out.
- Whoever loses somebody or is shot at outside of the picture gets a sign with an arrow, red for a loss and orange for shots, on an oval around the middle where no panel hides it. A click on it, or **B**, flies there, and B again goes on to the next fight. Over empty ground, the nearest group has such a sign in white, unless something is about to be placed.
- What is held or dragged is shown as see-through men and vehicles from the game's own models (`ghosts.gd`), with rings under them that say whether it fits.
- The game's camera follows ours, because the game draws grass, snow and shadows around it.
- Everything here costs something in every frame. With 450 men it was about 2.5 ms on a slow computer. So where everybody is gets looked up about 16 times a second (`_look_who_is_here`), and rings are drawn in one go (`rings` in `marks.gd`).

- `game/spare.gd` keeps the view quick. Shadows reach only as far as one sees. Men move as always. Only with "Gods Eye View: fewer movements" in the options (`eye_fewer`, off at first) those who look very small move their arms and legs in every second or fourth step of the battle, and with more than 90 men in the picture larger ones beyond the nearest 90, too. Visible movements never go without the player's choice. Where men are, what they see and how they fight doesn't change, and on the way out everything is as before. If a version of the game lacks what this needs, the view works as well, only slower, and the log says so.
- What `spare.gd` saves wasn't measured in the real game yet (December 2026). Before it, with 300 men, a picture took 14 to 36 ms from low down and from high up, against 4 to 11 from the usual height.

`dev/tests/gods_eye_view.gd` tries it with a made-up battle, `dev/tests/spare.gd` what keeps it quick.

## In, out and in between

| | `is_open()` | `is_inside()` | The main screen | Changes |
| --- | --- | --- | --- | --- |
| Playing | no | no | the player's team | no |
| Inside | yes | yes | the battle in 3D, from above | yes |
| Beside | yes | no | the player's team | through the map in its own window |

- The 3D view is the heart of the mode. The flat map is an extra, for people with a second monitor.
- The key goes in and out. With Shift it opens or closes the map's window, also while playing. With that window open, going out leads to "beside", and closing the window there ends the mode.
- The screen hears `opened` (`inside`, `window`), `inside` (`on`), `window` (`on`) and `closed` (`why`). It may say `window` (`on`), `inside` and `close` (one step out, or with `all` out of the mode).
- For the others in a match both count as Gods Eye View: they see the same sign, and it needs the same yes.
- `meanwhile` only holds while the host is inside, because beside they lead their team themselves.
- Which key it is: what the player chose, or with "Any free" the first of F7, Insert, F5, Home and F10 that no other mod has registered with DefiladeSE. Home and F10 come last, because the game uses them itself. F6 is never one of them, because it answers questions of the story, also up here. After a minute and a half in a scenario a line names it once, because before that the goal matters more. Until the player has seen the end of a scenario, it doesn't come at all.

## A normal skirmish

`battle.adopt()` takes over a skirmish that the Box didn't start: a scenario with two sides and nothing else, in which every squad and vehicle becomes a group (`was_1`, ...). It goes on as it was, its own rules end it, and `release()` lets go. Our goals stand at the left there, because the game's build panel is at the right (`builds` in what `begin_scenario` gets). `skirmish.gd` decides whether that may be.

- Units come and go by the game's own way there, because the tools of our own battles don't exist.
- The game's own general goes on leading its sides. A group that the host or a trigger tells something is kept away from it (`keep_from_general`) until it is handed back.
- It is refused where the window only shows a battle that runs elsewhere.

## In a battle

- The battle goes on. Alone, the host can pause it from here (`time`), and changes still work.
- `battle.gd` keeps the scenario as it was written and gives each battle a copy, so "again" begins without what the host added.
- `meanwhile` says what the host's own team does: `go_on`, `ai` or `hold`. The mode gives these orders through `control` like any other and keeps what takes them back for the way out. Whatever the host ordered by hand meanwhile stays.
- A win with it counts, but never beats an earlier best time.
- `begin()` of a part is called when a battle is ready, `control.tick(seconds)` for every step of the battle, also while the mode is closed.

## In a save

A battle that was changed from above can be saved and goes on with all of it: units, triggers, goals, orders in a queue, sides led by the AI, and the list of what the host did. Steps back are the one thing that isn't kept. "Again" starts what the maker wrote. How it is stored is in `messages.md`, "A save".

Whoever adds something that `battle.gd` or `control.gd` remembers of a group puts it into `_story` or `save`, too. After loading, the engine gives every order under way once more, and `_given` in `battle.gd` keeps those from being carried out twice: the engine would take the second for a new one that pushed out the first.

## With others

Only the host's computer runs the mode. As far as we know from reading, the game itself brings placed, moved, healed and removed units, orders and explosions to everybody, so none of that is sent a second time. `online/gods_eye.gd` sends the rest, through `online/story.gd` like the story:

- **That it is in use** (`eye`): when the host goes in or out, and from the first change on that the battle was changed. Whoever comes in later hears it too.
- **Whose groups a player can't lead now** (`reins`), as the numbers the game gave the men and vehicles. It goes to one player, only when it has changed, and the newest list replaces one that still waits. The host's computer decides; the list only keeps a guest from giving orders that wouldn't count.
- **That the host leads units of theirs for now** (`eye_led`), because otherwise men seem to walk off by themselves or not to shoot any more. It goes to the player whose units they are, at most every 20 seconds, and says that an order of theirs takes them back.
- **What the others' files don't have.** They hold the scenario as it was before the battle. So messages about a place that was added or moved carry the point itself, and those about a person who was added carry name and side. Names of goals and people that the host adds begin with `eye_`. A guest's screen takes at most 40 of each, because each of them stays there.
- **The closing screen** says for everyone that the host changed the battle.

For joined players to have the mode themselves, the lobby's part is built and switched off ([together.md](together.md#in-anybodys-hands-not-switched-on-yet)). Until it is switched on, this holds: nothing that a guest sends leads to `act`. They can say `here`, answer a question and call the host. A guest who presses the key in a match without the mode reads that only the host can use it.

**Somebody calls the host.** A joined player who agreed presses the key twice, or once and then the button. The host reads who it is, with what they were looking at, and `Go there` moves the view. While the host leads their team, one line says so, and for 30 seconds the key leads straight there. The player reads that the host is having a look.

- `online/gods_eye.gd` takes one call from a player in 20 seconds, whatever their Box sends, and only while everybody agrees. A point that makes no sense is left out. "No more calls" holds for this battle, and that player isn't told.
- The mode says `called` (`who`, `name`, `role`, `at`, `key`). `others.calls` in the picture has those of the last minute with `ago`, and `others.muted` whom the host doesn't want to hear. The screen says `call_go` (`who`, and `stay` to put it away without going) and `call_mute` (`who`, `on`). `who` is a number for this lobby, never Steam's.
- `screens/gods_eye/calls.gd` shows them, and a sign stands where they were looking: in the 3D view, in the map window and on the small map (`draw_calls` in `ground.gd`).

`mode.picture.others` tells the host who is in the battle, who hears the story late, and when there are so many units that a slow line could fall behind. It only advises.

`dev/tests/gods_eye.gd` tries the door with a made-up battle, `dev/tests/online.gd -- eye` the way to the others with a made-up Steam. Never tried between two real computers (December 2026).

## In a window without the battle

**Not switched on, and tried only with a made-up battle and a made-up line** (`dev/tests/gods_eye_far.gd`, December 2026). It is there for joined players who get the mode, and for a battle in a second program. Until then everything above holds: only the host has the mode.

- `far.gd` stands where `mode.gd` stands: the same `hear` and `told`, and the same names for what the screens ask past the door (`units`, `battle`, `field`). So panel and 3D view don't know the difference.
- It decides nothing. An action goes to the battle as the request `eye.act`, and the battle checks all of it again. `far.gd` only looks beforehand at shape and rights, to save the player the way.
- **What it knows comes from two boards.** `eye` is the picture, cut into entries by `cut` in `pieces.gd`: `groups.alpha`, `events.bell`, `places.bridge` and so on, with `all`, `now` and `log`. `eye.mine` has one's own: `rights`, and `undo` and `redo` as `{"text", "step"}`.
- **Where units are isn't sent.** Every window of a match has all men and vehicles in its own game. An entry of a group has `ids`, their numbers in the match, and `find` in `far.gd` marks them with their group. Somebody who isn't there yet is found a moment later.
- **A single man is `"#55"` in this window and `"@55"` on the way,** with the number of the match, because the window at the battle has numbers of its own behind `#`.
- **Nothing is shown as done before it is.** The answer `ok` waits until the board shows what it says, at most 3 seconds. A refusal is said at once. `waits` tells screen and view at once what is on its way (`of`), and after 0.4 s how much of it is still waiting (`count`), whether the line is slow or gone, and whether this window's own game still lacks somebody.
- **A broken line** leaves the mode open with what was known last. The way says of each request whether it was done, wasn't, or that nobody knows, and `far.gd` never sends one again by itself. The way itself asks once more after `busy`, so whoever reads it here has waited already.
- **Undo** names the step that stands on the button. If somebody has changed the same thing since, the battle says so, and a second press within 10 seconds takes it back all the same.
- Whatever comes in was made by another computer. `one` in `pieces.gd` lets through only fields it knows, in their shape. A new field of the picture needs its line in `FIELDS`, or it doesn't cross.
- For a role without soldiers, `open_by_itself()` is called once the briefing is over. It asks again for 20 s while somebody still loads, begins above the first group that players lead, and a key press goes first. Leaving it says `watch` in `closed`, and the panel tells how to come back up.
- **Triggers** need the mission, and this window has only its own copy from the start. `OurStory` in `far.gd` answers what the tab asks of `live_story.gd`: from that copy, and from what `of_story` in `pieces.gd` adds to the board (`people`, `waiting`, and in each trigger from above the trigger itself and what was made for it, `with`). Why a trigger still waits comes as a request, once a second while its row is open.
- Somebody calls: the calls stand on the board, and `eye.call_go` asks the battle where that is. Muting stays with the host.

## Limits

**Not switched on yet.** A scenario can say what may be done from above, what it costs, how often and where. Without that, nothing here counts, and `dev/tests/gods_eye_limits.gd` compares both.

- `battle_desk.gd` asks `counting.look` right before it does something, after the rights, and says `did` right after it. A resource is an ordinary value of the mission, paid through the story engine. What fails costs nothing. Replacing losses (`refill`) is paid for those who really come, not for those who are still there.
- **Uses and waits belong to the role,** and to `""` for everybody who has the mode from the scenario, all together. Leaving, coming back or a new person in the role changes nothing, and a save keeps them. A host who stands in for somebody has the limits of that role (`seat` in what `rights.now` answers) and uses up what is left to it.
- **`many` is done as a whole or not at all.** What nothing takes back (effects, messages, healing, filling up, taking away) therefore can't be in it.
- **Taking back** gives the whole price back, but no use and no wait, and only in the first 10 seconds of battle, while all who came are as healthy as when they came and nobody has fired. Without the 10 seconds, a squad that only holds a place, a medic or a mortar would cost nothing. Nobody does it again for nothing, and what was set down, healed, filled up or taken away stays so.
- **Orders** go only to those whom the role brought in for itself or told something before, and to the player's own men.
- Whose a squad is, `led_by` decides, never the window. For somebody who leads no soldiers, "me" means that the story holds them until an order comes from above.
- Tried in a made-up battle and in our stand-in for the game, not in the real one (December 2026).

## Several people

**Not switched on. Nothing leads here from another window yet, so "host only" above is still true.** Tried in a made-up battle only (December 2026).

`gods_eye/battle_desk.gd` lies beside the battle and does all changes, for whoever asks. It knows no line and no window: `hear(who, what, with)` gets a number that somebody else has made sure of, 0 for the window at the battle.

- **Rights** are `rights.now(who)`, asked when something is done. Whoever loses them is out at once, and what they led goes back after three looks (`lost(who)`: at once). While `desk.waits` says that somebody has only just dropped out, it stays theirs. What they placed stays, and so do their steps, in case they come back. A save knows no persons, so it names the seat of whoever led something. After loading it goes to whoever has that seat and may lead from above, or after 15 seconds back to its player.
- **Everybody takes back their own steps.** If somebody else has changed the same thing since, the first answer says who (`since`), and nothing is done without `anyway` or a second press. It is never forbidden. `take_back` is for the leader of the battle: any step, from the list.
- **No locks.** The later order counts, and a note about a group goes to whoever told it something last (`_by` in `control.gd`).
- **From another window** every request goes through `gate.gd` first ([gods-eye-requests.md](gods-eye-requests.md)): no fields that only undo uses, no `keep`, no `time`, and no more of the battle's time than one's purse has. What takes a step back never leaves the battle.
- `mode.act(action, "AI commander")` stays as it was: a helper of the host, with steps of its own.
- `mode.picture(true, who)` is the picture for one person. Only rights, side, undo and redo differ.

`gods_eye/at_battle.gd` puts the desk on the way (`online/joining.gd`): door, both boards, and `absent.gd`, which waits for somebody who dropped out. It only turns the desk's words into those that `far.gd` expects, so a new field of the picture belongs into the desk and into `FIELDS`, not there.

After a change run `dev/tests/gods_eye_desk.gd` and `dev/tests/gods_eye_history.gd` beside the others.

After a change run `dev/tests/gods_eye_desk.gd`, `dev/tests/gods_eye_limits.gd` and `dev/tests/gods_eye_history.gd` beside the others.

## A normal skirmish with others

This is the one part of the Box that works in the game's own matches. Alone it just works, over any skirmish with two sides (`battle.adopt()`). Not in the saved war, in replays, in the tutorial, with three sides or in quick matches.

**With others it is held back like every mod for one player:** the mode asks DefiladeSE whether the match is online (`api.is_online_mp()`), and stays shut if it is. We have no lock of our own beside that. After a yes from everybody, a mod manager can have DefiladeSE answer this mod with "not online". Our manager does that in a version that isn't out yet (December 2026). Whatever else the Box wants to know goes to `api.get_se().is_online_mp()` (`_online` in `main.gd`), which is true to fact.

`gods_eye/skirmish.gd` decides, `game/normal.gd` is the only file that looks at the game's own lobby, and `screens/gods_eye/skirmish_card.gd` is the switch in it. Only the one who leads the lobby sees it, as a small button at the right that opens a card. The key for Gods Eye View opens it, too.

What the Box and whoever asks the others say to each other, as events of DefiladeSE:

| Event | From | |
| --- | --- | --- |
| `lobby_part` `{mod, part, on}` | the Box | The host wants the mode in the match of this lobby, or not. `mod` is `scenario_box`, `part` is `gods_eye` |
| `lobby_part_is` `{mod, part, state, why, yes, all}` | the manager | After every wish and whenever something changes. `state`: `none`, `wait`, `yes`, `no`, and in a match `on` or `off` |
| `lobby_part_use` `{mod, part, on}` | the Box | The host has gone up, or has come back, so that the others can see a sign |

- **Nobody is asked before the host wants it.** A wish counts for one lobby and can't change once START was pressed.
- No answer to `lobby_part` for a few seconds: nobody is there who could ask, and the card says so. `lobby_parts` in `mod.json` tells the manager the mode's name before the game starts.
- **Somebody comes in who wasn't asked:** DefiladeSE says "online" again, and the mode closes within a second. What was placed stays.
- **Alone, too, the battle has to run in the window.** See the next part.
- **One window.** The game runs a match with others in a second program beside the host's window, and no key reaches it. Once everybody has agreed, `one_window` lets the next match run in the window, and gives the game its way back when the match runs, the lobby is left or somebody new comes in. Big battles can look less smooth for the host then, and the card says so.
- The others see units, orders and shells, because the game tells them. What the host says to everyone goes into the game's own chat (`tell` in `skirmish.gd`), so everybody reads it, with or without the Box. Goals, signs and what a trigger says stay on the host's screen.

With other players it wasn't tried in the real game (December 2026).

## Alone, in the window or in a second program

Since DefiladeSE 1.3.0 a skirmish against the AI can run in a second program beside the window. Big battles look smoother that way, but no key and no mod in the window reaches the battle. Under F9 it is called "Solo Battle Mode". On "Auto", a battle goes there only if every mod says that it copes with that.

**The player always knows beforehand.** On the page where a skirmish alone is started, a card at the right says whether the key is going to work, and one button changes it (`screens/gods_eye/skirmish_card.gd`, `gods_eye/solo.gd`). What the page is and what the game would do comes from `page()` in `game/normal.gd`.

| `state` | |
| --- | --- |
| `window` | It works, the battle runs in the window. Without a choice of the player it is always this, because our `mod.json` doesn't say that the Box copes with a second program |
| `held` | The player chose the second program, but other mods keep the battle in the window. The card names them |
| `second`, `second_old` | It doesn't work. With a DefiladeSE that offers no choice, the card names F9 |
| `three`, `changed` | More than two sides, or an update of the game |

- **The choice is DefiladeSE's own, the one it keeps for each mod.** So its F9 menu shows the same, and it holds until the player chooses again. "Always One Process" and "Always Two Processes" go over all mods there. If one of them is in the way, our button sets it to "Auto". "Always two" comes back with the other choice (`eye_solo_two` in the settings).
- We decide only for the Box and for scenarios that are nothing but data. Other mods are named, never changed.
- **In a battle in the second program** the key says why it doesn't work, and offers Gods Eye View for the next one. This battle can come into the window too: saved and loaded again, it runs there, until it is restarted.
- Scenarios always run in the window, whatever was chosen. The choice is only about normal skirmishes.
- With `"battle_process": "works"` in our `mod.json`, a player who never chose anything would get the second program, and the key wouldn't work. Whoever adds it changes what new players get first.

**Why the mode doesn't reach the second program.** It would be possible, because its screen and its door (`act`) already speak in plain messages. But the window only gets a picture of the battle, and the mode works on the battle itself. So it would take:

- the whole mode and `battle.gd` in the second program, and only the screen in the window, with a new way for every action and every answer between the two;
- units that both sides know by the same number, for choosing, rings, signs and the view from above;
- a way of its own for all that the game doesn't bring over: goals, words, signs, smoke, changed unit types, pausing, and that a player's order goes first;
- a second set of tries for all of it, because each part would then run in two ways.

That is more than a thousand lines through nearly every part of the mode (a guess), so that solo battles look smoother while someone looks down on them. One click before the battle gives the same for nothing. It is worth another look if DefiladeSE brings a way for mods to talk in both directions, or if many players ask for it.

`dev/tests/gods_eye_skirmish.gd` tries when it may be used and what the card says beforehand, `godot --path dev/screens skirmish.tscn` the card with mouse and keys. The choice was tried with the real DefiladeSE 1.3.0 outside the game, not yet in the real one (December 2026).
