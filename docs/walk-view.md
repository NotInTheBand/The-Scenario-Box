# The walk view

The part of the map editor where the maker flies through the built map and digs, builds and breaks there. It is in `scenario_box/game/`: `walk.gd` holds it together and has the mouse for the camera, `eye.gd` is the camera (looking flat over the ground, it lets the far ground fade into the game's background colour), `above.gd` turns the camera into a map, `land.gd` changes the map, `troops.gd` shows who stands where. The same `land.gd` applies a scenario's changes when a battle starts.

What ran in the real game and what didn't is at the end.

## Two ways in

- **Editor:** `walk.use(edits, stage)`, then messages through `walk.hear(message)`, and answers through the signal `walk.told(message)`. The map window and the walk view share one `edits`. Both change things only through it, and both listen to its `changed`.
- **Battle:** `land.lay(map, teams, progress)` before the groups are placed, `land.give_back()` when it is over.

## Map and Mission

The switch **Map | Mission** at the top works in the walk view too. "Play it" and "Dry run" work from here as well: the way back is taken first, and after the battle the maker is here again, with the same picture. Going to the flat map and back keeps the picture, too, unless they moved the map.

- **One hand for everything.** `walk.gd` only moves the camera and hands the left button, short right clicks and the pointer to `stage`, which is `screens/editor/view_3d.gd`. That has the same functions as the flat map (`map_view.gd`), so `hand.gd` works on both without knowing which one it is: snapping, the right-click menu, turning several things, copies, keys. **A new thing the hand needs from the map belongs in both files.**
- **Map, what stands on the land:** trenches, buildings, trees, walls, cars and craters are really there, so a line is drawn only around what is chosen, under the pointer, not built yet, or couldn't be built (red, with the reason under the pointer). What is about to be placed is red with the reason, too, where it doesn't fit (`fits` in `land.gd`).
- **Things stand up.** A building is met before the ground behind it (`sign_at`, `house_at`). While something is held, the pointer moves over the level at which it was taken (`grab`), so a house pulled by its wall stays under the pointer.
- **Map, the land:** towns, roads, rivers, woods, high ground and starting places are lines on the ground. Only those of the layer that is worked on, chosen or under the pointer are drawn, because the ground shows the rest (`working_on`); towns keep their names. While roads are in hand, their lines are faint inside towns (`_draw_road` in `view_3d.gd`): a road leads to the middle of a town, but the ground turns it into streets of its own there. The hand first copies what the map's code made (`own` in `desk.gd`), so a drawn road doesn't take the place of all others. `game/surface.gd` changes roads and trees on the standing ground while they are drawn, as a preview that a battle never sees. Hills rise there, too: `shape` in `maps.gd` and `remake` in `hills.gd` raise the ground anew at each pause of the hand. Trees go up and down with them (`before_hills` and `after_hills` in `surface.gd`), and those outside of a wood are left out there, as on the built map. While the row Hills is chosen, height lines lie on the slopes (`show_lines` in `view_3d.gd`, `lines` in the editor's `hills.gd`). The rest of the land can't change there: as soon as what is drawn differs from what was built, "Build the map again" is there (`build_again` in `window.gd`), which leaves, builds the map anew and comes back to the same spot. Until then `plan.gd` shows the difference in the world, see-through: rivers, woods with trees, high ground with its ramps, towns, and red where something was that isn't drawn like that any more. Where the trees and houses will stand is a guess, because only the game knows. Before every way in, the window waits for the newest look of the map (`_look_first`), because undrawn land moves when something else is drawn.
- **Mission:** groups, areas, routes, arrows of the triggers, and the lists and trigger sheets of the window. A sign hangs above each group; click or pull that.
- A trigger's blank for a group, area or route can be filled by clicking it on the battlefield, like on the flat map.
- **View** at the foot opens a small list of ways to look at the ground. **Overview** there shows the whole map, small, in the corner (`screens/editor/overview.gd`), with where the camera looks. A click or pull on it flies there. It is there by itself where the window has room.
- **H**, or "Panels" at the bottom, hides the lists and tools, so that nearly the whole window shows the battlefield. A list or trigger that is open always keeps its panel.
- In both, see-through men and vehicles (`troops.gd`, `ghosts.gd`) stand where the groups will stand, for the nearest groups. Those at the pointer that nobody has put down yet stand there, too (`in_hand` in `view_3d.gd`), and a building in the hand has walls and a roof. Trees, walls, cars and pieces show their shape and height the same way (`_draw_upright`). They are pictures only. The World Editor program has no game to take them from, so it shows the signs alone.

## The battlefield as a map

**Tab**, or "From above" below the map, changes between 3D and the flat map over the same battlefield (`look_flat` in `window.gd`). The map (`map_view.gd` with `on_ground`) then draws no land of its own, only what is chosen, thin lines around the parts of the layer that is worked on, and works, groups, areas, routes and names. Behind it the walk view's camera looks straight down without depth (`above.gd`), and in every frame it takes its place from the map. So the two never drift apart, and there is no second picture to pay for.

- The flat map has the mouse and the keys, for every layer. `walk.gd` only builds what has changed.
- Place, size, tool and what is chosen stay on every change. The 3D camera keeps its direction and how steeply it looks.
- The choice below the map (`land_look.gd`) switches to the drawn map and back while the battlefield stays loaded.
- Close up, the see-through men and vehicles of the groups stand there as in 3D.
- What the camera would only see as snow in the air is hidden meanwhile.
- Esc lets go of a line, the tool and what is chosen, one after the other, and then leads back into 3D.
- "Back to the map" and Tab from the flat map without a battlefield are the usual way out and in.

## Map and 3D side by side

**U**, or "Side by side" below the map, shows the flat map on the left and the 3D view on the right (`show_beside` in `window.gd`), where the window has at least 940 pixels between the panels. Narrower, everything is as without it, and the button isn't there. It is remembered in the setting `map_beside`. The line between the two can be pulled, and a double click puts it back in the middle.

- **Both show the same scenario,** so whatever changes in one is in the other with the next picture. What is chosen, drawn, held or measured is drawn in both, and a ring shows where the mouse is in the other one.
- **One hand for both.** `hand.view` is the one that the mouse was over last (`_work_in`), and a blue line on top marks it. It never changes in the middle of a pull. A line begun in one can be finished in the other, because it lies on the ground.
- `shows_3d()` asks whether the 3D view is there, `is_in_3d()` whether the hand is at work in it. The arrow keys belong to the side with the hand, W A S D always to the camera.
- **The battlefield still fills the window,** and the map covers its left part. `aside` in `eye.gd` moves the lens for it, so that whatever the camera looks at is in the middle of the free part. Godot's `project_ray_normal` forgets that (4.7.1): use `ray` in `eye.gd` for everything under the mouse. `unproject_position` is right.
- **They stay together** (`_keep_together`): the map shows a blue wedge where the camera is. Once the middle of the 3D picture has left the map, the one that wasn't moved comes along, and not before, or it would never be still. "Look here in 3D" in the map's right-click menu sends the camera there.
- Tab leads from both to the battlefield from above, which has the whole width, and back to both.
- What it costs outside the game, on a map with 400 works, 300 craters and 105 groups: 9.2 ms of our own work a picture instead of 7.5 while the camera turns, and 22 instead of 17 for a step while a group is pulled on the flat map. The game draws the covered part, too.

## To the walk view

| `m` | Also in it | Meaning |
| --- | --- | --- |
| `walk` | `at`, `facing`, `away`?, `tilt`?, `survey` | Build the map of `edits.scenario` and go there. How far away and how steep, as `left` gave them |
| `go` | `at`, `as_high`? | Move the camera. `as_high`: fly, and keep the distance |
| `lens` | `game` | Look as the game itself does (narrow lens, the players' angle), or as before |
| `foot` | `on`, `at`?, `facing`?, `into`? | Stand on the ground there with a soldier's eyes (`into`: down in the trench beside it), or go back to where the camera was |
| `show` | `ids` | Build these anew. Changes made through `edits` are noticed without it |
| `flat` | `on`, and on the way back `at`, `tall` | The map lies over the battlefield, or 3D again: around this spot, with so many metres from top to bottom |
| `back` | | Leave and clean up |

## From the walk view

| `m` | Also in it | Meaning |
| --- | --- | --- |
| `loading` | `part`: `"map"`, `"works"`; `share` | |
| `walking` | `half`, `follows` | Ready. `follows`: the ground shows drawn land at once, as in the World Editor program |
| `foot` | `on` | The camera went on foot or left it by itself |
| `built` | `id`, `state`, `why`, `like`? | `there`, `later` (only after the map is built again) or `refused`. `like`: a house of the map was taken back, and one much like it stands there until the map is built again. Not said for a small house of a village, which comes back as it was |
| `problem` | `text` | In words for the maker |
| `left` | `at`, `facing`, `away`, `tilt`, `warning`? | Gone, and everything is switched back |

## Keys and mouse

| | |
| --- | --- |
| W A S D or arrows, Shift | Fly, faster |
| Q, E | Down, up |
| Right button held | Look around |
| Alt and right button held, or Alt and arrows | Go around what is in the middle |
| Middle button held | Pull the ground along |
| Home, or "As in battle" under View | Look at the ground the way players will, and back |
| B, or "On foot" under View | Stand at what is chosen, else under the mouse. W A S D walk, Q kneels and lies down, E gets up. B, Esc or the wheel backwards lead back up. It goes down into trenches, and walks through walls |
| J, or "Marks" under View | Signs, names, arrows and outlines, or only those of what is chosen or under the pointer. They rest on foot, because they would show through walls |
| I | Another like the one under the pointer or the chosen one, on the flat map too (`more_like` in `desk.gd`) |
| Ctrl and arrows, Shift | Move what is chosen by 1 m, 10 m, as the camera looks (`way_of` in `view_3d.gd`) |
| N | Measure: each click sets a point, Esc or a right click ends it. The same on the flat map (`measure` in `hand.gd`) |
| F | Fly to what is chosen |
| Wheel | Closer, further. With Shift or Ctrl, the brush for hills |
| Click | Choose, or place. Pull before letting go, and it looks there |
| Drag from empty ground | A frame: chooses everything in it |
| Drag a thing, a point, or the round handle | Move it, bend the line, turn it |
| R, Shift+R | Turn by 15 degrees, buildings by 90 |
| Enter, double click, right click, or the first point again | Finish a line. So does leaving, by a button or by "Play it" |
| Backspace | Take the last point back |
| U | The flat map beside the 3D view, where the window is wide enough |

Clicks on the window's own parts don't reach the map. The middle of the window has to let the mouse through (`MOUSE_FILTER_IGNORE`).

## How things are built

- Order at a start: changed buildings, new buildings, trees and things, works with trenches first, craters. Ways and cover are worked out once, at the end.
- In the editor only what changed is taken away and built again, together with what stands in or beside a changed trench.
- **While something is dragged:** a building is picked up as it is and goes along (`carry` in `land.gd`). It is built when the hand lets go, because it clears away the trees where it stands. Everything else is built again and again on the way, with pauses of six times what it took (`BREATH` in `walk.gd`), so that a slow computer isn't kept busy.
- Whatever doesn't fit is `refused` with a reason. It stays in the file and is tried again when something near it changes.
- A building of the map that was brought down or taken away can't stand up again on the standing map. Undo then says `later`.
- `game/houses.gd` finds the building that an entry of `changes` means, and takes one away: what it is made of, its floors and windows for men, its fences and its smoke.
- `game/props.gd` builds trees, hedges, walls, fences, cars, hay and crates. All plants are one node, made anew after each change (`finish`), because the game draws them that way. A clearing takes the map's own trees away and remembers them, so that undo lets them stand again (`_grow_again`). If an update took away something it needs, only these are off. It also builds bridges and causeways, which have a list of needs of their own (`CROSS_NEEDS`), and what stands in the yard of a building (`lay_yard`). `land.gd` lays yards after everything else (`_yards`), and anew when something in one is gone. Bridges were tried with the game's own water outside the game, not in the real game yet (December 2026).
- Every value of an entry is checked here once more, although the checker has seen it.

## A picture for later

Between the finished map and our own works, `photo.gd` takes a picture of the whole battlefield from above, in nine squares, if `wants_picture` says that there is none yet. `pictured` hands it to `main.gd`, which keeps it for the flat map (docs/map.md, "How the flat map looks").

## In the real game

On December 24, 2026, with DefiladeSE 1.2.1: the view, the camera, digging, filling in, houses put up, moved and taken away, ways and cover ran by a script that called the code directly. A trench or wire took up to 61 ms, a house about 2 seconds. Most of that was a slow search of ours, which is gone since, but nobody has measured it there again.

Not there yet: the battlefield from straight above (to look at: shadows, trees in a large picture, speed), the map beside the 3D view (to look at: sky, shadows and smoke with the moved lens, speed), the one hand with the real mouse, buildings that go along, trenches that follow the pointer, and whether the see-through men and vehicles look right (a vehicle may show parts that the game hides).
