# The map editor without the game

A small Godot project that opens the editor's window, clicks, drags and types as a maker would, and checks what ends up in the scenario. It loads the scripts from `scenario_box/` as text, as DefiladeSE does. Needs Godot 4.7.1.

```
godot --path dev/editor -- --play                    # use the editor yourself
godot --path dev/editor                              # all tries, about 20 minutes
godot --headless --path dev/editor -- --only=land    # one part of them, or one of five heaps: first_half, second_half, with_sounds, own_missions, more_missions
godot --path dev/editor -- --shots=/some/folder      # also save pictures (the folder has to be there)
```

It ends with "All tries passed." or names what failed, and the exit code says the same. A mistake inside a script counts as a failure. On a computer without a screen, put `xvfb-run -a` in front, or use `--headless`, which takes no pictures.

- The parts are the functions in `tries.gd`. Each can run alone with `--only=`, so several can run side by side; `first_half`, `second_half`, `with_sounds`, `own_missions` and `more_missions` (those that begin a mission of their own) are all of them. `undo_everything` needs all that came before it. `at_random` clicks, pulls and presses keys at random for a minute, and isn't in the halves. After joining work of several people, run it with a few numbers: `SEED=3 godot --path dev/editor -- --only=at_random`.
  - `moving_the_view`
  - `draw_works`
  - `choose_and_move`
  - `bend_and_turn`
  - `buildings_and_craters`
  - `copies_and_pieces`
  - `land`
  - `hills`
  - `fords`
  - `lakes`
  - `fields`
  - `rivers`
  - `ready_land` (the ready-made pieces of land)
  - `layers_and_details`
  - `looks` (the looks of the land, a picture of the battlefield with changed land over it, and height lines)
  - `another_size` (a map of any width, new or already open)
  - `sight` (what lies open to a group or a trench)
  - `what_lies_below` (things on top of each other)
  - `problems`
  - `files`
  - `nothing_lost` (safety copies, open fields, keys while dragging, land that isn't known yet)
  - `kept_safe` (unfinished scripts and dry runs, a full disk, what other programs do, a mission taken out of the list while it is open)
  - `walk`
  - `large`
  - `strangers`
  - `the_players_radio` (what a mission wishes of the radio mod)
  - `damaged_things` (every field of every thing on the map with a wrong value)
  - `hostile`
  - `assistant`
  - `letterbox_troubles` (with a window manager such as openbox also a minimised window)
  - `names_apart` (no name on the map lies on another)
  - `mission` (a first mission with mouse and keys)
  - `first_steps` (what somebody meets who has never built anything)
  - `beginnings` (every way to begin, starters on a map, another map afterwards)
  - `guided` (the guided first mission, pressing only what the ring shows)
  - `handbook` (the guide and its chapter for each row)
  - `next_and_play` (the list of what comes next, "Play it" and the way back)
  - `aim_by_keys` (a cross on the map, led by the arrow keys)
  - `panels_by_keys` (F4 leads into the panels, Tab and the arrows through them)
  - `never_stuck` (what goes wrong for somebody who builds for the first time: a click beside the map, playing too early, a goal that can't be reached)
  - `achievements` (extras for players: by an ending, by a goal and by a trigger)
  - `signs` (every row, condition and step has a sign, and the old look without pictures; with `--shots` one picture of each row)
  - `views` (one trigger as sentences, nodes and script)
  - `writing_a_script` (text that isn't finished, or was changed elsewhere meanwhile)
  - `parts_of_a_trigger` (conditions, wires and blanks)
  - `side_by_side` (the maker and an assistant at the same trigger)
  - `sounds_around` (what the world sounds like: its tab, its panel, listening, and a trigger that plays it)
  - `how_they_talk` (recordings, noises or only text, for the mission, a person and a line)
  - `sounds_and_faces` (files from the maker's PC, recordings that find their lines, and music)
  - `voices` (lines out to a voice program, and its clips back on their lines)
  - `voices_by_keys` (the same for 40 lines without a mouse and in large letters, then ten changed ones)
  - `music_queue` (music of several tracks, put together and heard)
  - `roles`
  - `unit_types`
  - `posts_and_orders` (orders with the right mouse button)
  - `quick_ways` (goals, triggers and ways of several places straight from the map)
  - `a_convoy`
  - `counterattack` (enemies who come once a goal is reached, and whether that is too late)
  - `ground_stays` (the map doesn't move under the mouse)
  - `a_raid` (a charge, staying unseen, losing nobody)
  - `three_fires` (a group for an answer, a post for a squad without names, a counter, a goal that opens later)
  - `the_old_guard` (stages, a unit type of one's own, one more group on hard)
  - `by_itself` (the dry run plays the players' part)
  - `written_line_by_line` (a new talk from its first line on)
  - `broken_silence` (words put on the players' way where a dry run was silent)
  - `opened_by_answer` (a question to the players, and the goal that an answer opens)
  - `long_ways` (a dry run whose groups go around water, or have no way)
  - `lessons` (what stands beside a copy of each Demo Mission, and where it leads)
  - `mended`, `gone_mended` and `advised` (what is said about a problem, and the buttons under it)
  - `asked_on_the_page` (a question typed on the page of talks)
  - `rescue` (a group in a vehicle by right click, bringing somebody somewhere, somebody comes near)
  - `right_there` (a right click on empty ground)
  - `newcomer` (where somebody stopped who built with only the guide)
  - `answers` (a talk, a question and what follows from each answer, all beside the trigger)
  - `sent_before_ordered` (an order to a group that comes later sends it in first, and "lost if they get there" in two picks)
  - `what_leads_here` (which triggers belong together, and how late each step comes)
  - `by_typing` (a new trigger from nothing, only by typing)
  - `against_each_other` (a side goes from the AI to a player and back, and up to six sides)
  - `wave_after_wave` (waves from the list at T, one more later, towns as places)
  - `campaign` (three missions, what goes from one to the next)
  - `change_of_mind` (a finished mission: all triggers at once, long lines, deleting with what needs it)
  - `ready_made` (every ready-made trigger filled in and made)
  - `carried` (parts of a mission through the clipboard into another one)
  - `own_ones` (copy and remove on the first page)
  - `anything` (Ctrl+K, and several groups changed at once)
  - `what_they_say` (a talk from the map and what each answer leads to)
  - `dry_run` (the triggers played on the map, and saved tests)
  - `dry_calls` (what a player calls for in it, and what somebody above with limits pays for)
  - `rest_of_the_format` (briefing, endings, questions, stages, names for several groups, areas that move, groups that ride, difficulty)
- `made_up_land.gd` and `made_up_game.gd` stand in for the game: they answer the messages of [`docs/map.md`](../../docs/map.md) with a land of their own. The walk view is an empty grey middle here.
- `--play --assistant=/some/folder` opens a new mission with the letterbox for an assistant in that folder ([`docs/assistant.md`](../../docs/assistant.md)). With `claude_helper/server.js` copied in there, `node server.js look` asks by hand.
- `--language=de` shows the editor in that language, for looking at it. Many tries look for the English words, so they fail then.
- `--soon` treats the words marked `soon` in `words.json` as if they were built, to see how they will look in the editor.
- Files go into a folder of their own and are removed at the end. With `--play` they stay in the temporary folder, or in one of yours with `--files=/some/folder`. The same folder the next time shows how it goes on the next day.

**Nothing here says how the editor behaves in the real game.** To try there: whether keys and mouse reach only the window, whether the game's menu stays hidden behind it, and whether the way to the walk view and back holds.
