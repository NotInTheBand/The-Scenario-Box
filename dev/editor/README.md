# The map editor without the game

A small Godot project that opens the editor's window, clicks, drags and types as a maker would, and checks what ends up in the scenario. It loads the scripts from `scenario_box/` as text, as DefiladeSE does. Needs Godot 4.7.1.

```
godot --path dev/editor -- --play                    # use the editor yourself
godot --path dev/editor                              # all tries, about 6 minutes
godot --headless --path dev/editor -- --only=land    # one part of them, or one half: first_half, second_half
godot --path dev/editor -- --shots=/some/folder      # also save pictures (the folder has to be there)
```

It ends with "All tries passed." or names what failed, and the exit code says the same. A mistake inside a script counts as a failure. On a computer without a screen, put `xvfb-run -a` in front, or use `--headless`, which takes no pictures.

- The parts are the functions in `tries.gd`: `moving_the_view`, `draw_works`, `choose_and_move`, `bend_and_turn`, `buildings_and_craters`, `copies_and_pieces`, `land`, `layers_and_details`, `problems`, `files`, `nothing_lost` (safety copies, open fields, keys while dragging, land that isn't known yet), `kept_safe` (unfinished scripts, a full disk, what other programs do), `walk`, `large`, `strangers`, `hostile`, `assistant`, `letterbox_troubles` (with a window manager such as openbox also a minimised window), `names_apart` (no name on the map lies on another), `mission` (a first mission with mouse and keys), `first_steps` (what somebody meets who has never built anything), `beginnings` (every way to begin, starters on a map, another map afterwards), `guided` (the guided first mission, pressing only what the ring shows), `handbook` (the guide and its chapter for each row), `next_and_play` (the list of what comes next, "Play it" and the way back), `never_stuck` (what goes wrong for somebody who builds for the first time: a click beside the map, playing too early, a goal that can't be reached), `views` (one trigger as sentences, nodes and script) and `writing_a_script` (text that isn't finished, or was changed elsewhere meanwhile), `parts_of_a_trigger` (conditions, wires and blanks), `side_by_side` (the maker and an assistant at the same trigger), `sounds_and_faces` (files from the maker's PC, recordings that find their lines, and music), `roles`, `unit_types`, `posts_and_orders` (orders with the right mouse button), `quick_ways` (goals, triggers and ways of several places straight from the map), `ready_made` (every ready-made trigger filled in and made), `carried` (parts of a mission through the clipboard into another one), `own_ones` (copy and remove on the first page), `anything` (Ctrl+K, and several groups changed at once), `dry_run` (the triggers played on the map, and saved tests), `dry_calls` (what a player calls for in it) and `rest_of_the_format` (briefing, endings, questions, stages, names for several groups, areas that move, groups that ride, difficulty). Each can run alone with `--only=`, so several can run side by side; `first_half` and `second_half` are all of them. `undo_everything` needs all that came before it.
- `made_up_land.gd` and `made_up_game.gd` stand in for the game: they answer the messages of [`docs/map.md`](../../docs/map.md) with a land of their own. The walk view is an empty grey middle here.
- `--play --assistant=/some/folder` opens a new mission with the letterbox for an assistant in that folder ([`docs/assistant.md`](../../docs/assistant.md)). With `claude_helper/server.js` copied in there, `node server.js look` asks by hand.
- `--language=de` shows the editor in that language, for looking at it. Many tries look for the English words, so they fail then.
- `--soon` treats the words marked `soon` in `words.json` as if they were built, to see how they will look in the editor.
- Files go into a folder of their own and are removed at the end. With `--play` they stay in the temporary folder.

**Nothing here says how the editor behaves in the real game.** To try there: whether keys and mouse reach only the window, whether the game's menu stays hidden behind it, and whether the way to the walk view and back holds.
