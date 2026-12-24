# Gods Eye View

The host presses a key and goes from leading their team to changing the running battle from above: placing units, sending them, handing them to the AI, giving them triggers. This page is for people who change this part.

**Being built. Not tried in the real game (December 2026).**

## What everything follows from

- **What the host does is written in the scenario's own words.** A squad placed live is an entry as in `groups`, a trigger one as in `events`, an order or a shell a step as in `do`. So checker, story engine and editor understand it, and what was built can be kept as a scenario.
- **One door.** Every change is an action, given to `act` in `gods_eye/mode.gd`. Screen, view and network change the battle in no other way.
- **Host only.** Nothing that another player sends ever becomes an action.
- **It's a right that is asked for anew each time.** `rights.now()` is asked before every action and once a second. When it ends, the mode closes at once.

## Parts

| File | |
| --- | --- |
| `gods_eye/mode.gd` | In and out, `act`, taking back, the picture for the screen |
| `gods_eye/actions.gd` | The list of actions, their shape, and which right each needs |
| `gods_eye/units.gd` | Placing, moving, healing, removing |
| `gods_eye/control.gd` | Orders, queues, who leads whom, the host's own team meanwhile |
| `gods_eye/live_story.gd` | Triggers, steps and messages in the running story |
| `gods_eye/keep.gd` | Keeping what the host built as a scenario, and a diary of what they did |
| `gods_eye/rights.gd` | Whether it may be used now, and for what |
| `game/live_view.gd` | The camera and what is under the mouse |
| `screens/gods_eye/panel.gd` | The screen |

A part that is missing, or misses something in the game (`missing()`), switches off only its own actions. `off` in the picture says why.

## Actions

`{"a": "place", ...}`: a Dictionary that survives JSON. `actions.gd` has every field. A part answers in `act_<name>`:

```
{"ok": true, "made": ["eye_group_1"], "undo": [actions], "text": "Rifle squad placed"}
{"ok": false, "why": "in words for the host"}
```

- `undo` is a list of ordinary actions, in the order in which they have to be done. Doing them again answers with their own `undo`, and that is how "again" works. `null` for what can't be taken back.
- `text` is what happened. It stands in the log and beside the undo button. An empty one leaves no trace.
- A part doesn't call `act` for its own work. It uses the functions of the others: `mode.story.do(steps)`, and `mode.battle.nudge()` to have it carried out at once.
- `many` is several as one step.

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
| `go` (`at` or `who`, `stay`) | `stay` goes along with them. While the player leads their team, it moves the game's own camera |
| `keys` (`on`), `hands` (`on`) | Off while somebody writes, and while they are in another window of ours |
| `drop`, `glance` | Lets go of what is being dragged; from above and back |

- `game/aside.gd` switches off the game's own keys, screen, camera and fog of war, for this player's picture only, and puts them back in the same moment. Whatever else has to rest goes there. The walk view of the editor uses it, too.
- `open` and `close` may come many times in one battle.
- The game's camera follows ours, because the game draws grass, snow and shadows around it.
- Everything here costs something in every frame. With 450 men it was about 2.5 ms on a slow computer. So where everybody is gets looked up about 16 times a second (`_look_who_is_here`), and rings are drawn in one go (`rings` in `marks.gd`).

`dev/tests/gods_eye_view.gd` tries it with a made-up battle.

## In a battle

- The battle goes on. Alone, the host can pause it from here (`time`), and changes still work.
- `battle.gd` keeps the scenario as it was written and gives each battle a copy, so "again" begins without what the host added.
- `meanwhile` says what the host's own team does: `go_on`, `ai` or `hold`. The mode gives these orders through `control` like any other and keeps what takes them back for the way out. Whatever the host ordered by hand meanwhile stays.
- A win with it counts, but never beats an earlier best time.
- `begin()` of a part is called when a battle is ready, `control.tick(seconds)` for every step of the battle, also while the mode is closed.

`dev/tests/gods_eye.gd` tries the door with a made-up battle.
