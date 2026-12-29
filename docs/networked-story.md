# The story of a battle in every window

**Not switched on (December 2026).** In a match the story goes through `online/story.gd` and the lobby's notes, as `together.md` says. Tried only outside the game: every mission that comes with the mod, over a made-up connection, and whole matches of three windows in a made-up game.

A battle and the window that shows it may be in two programs, or on two PCs. The story then has to reach each window, also one that comes late or was cut off for a while. Two files do that:

- `online/story_battle.gd` stands beside the battle. It gets everything that the engine says to the screens (`pass_on`) and hands on what the players do (`to_engine`).
- `online/story_window.gd` stands in each window. It gives the screens the same messages that they get today (`show`), and asks for what the player does (`choose`, `call_for`, `skip`, `set_pace`).

Neither knows what the messages travel on. They are given a `way` with doors, boards and news. The engine's messages stay as they are in `messages.md`, and a window needs the scenario's files, as today.

## Two kinds of messages

| | Which | How they travel |
| --- | --- | --- |
| What stands until it is taken away | `goal`, `counter`, `call`, `mark`, `sign` | on the board `story`, one entry for each, such as `goal take_the_bridge`. On a slow line only the newest state goes out, so an old number never arrives late |
| What is over in a moment | everything else: lines, cards, questions, sounds, music, the end | as news, `story.show` with `{n, show}`. `n` counts up, and somebody may see gaps, because they don't get what isn't meant for them |

The board also has `you`, `{soldier}`: the match number of the soldier whom this window's player leads as their person.

Everybody gets only what is meant for them, by their role and side. Whoever plays alone has every role of their side. The leader (the host, or whoever plays alone) also gets `trouble`, and with the end what their campaign keeps.

## Coming in, and coming back

1. The window asks `story.here`. The answer has `now` (what is under way, from the engine's `picture`), `n` (the last news that is in it already) and `said` (what was said before, for the pause page).
2. News that came earlier than this answer wait. Those up to `n` are dropped, the others are shown.
3. After a break it does the same. A line, a question or a sound that is over by now is closed first. What still goes on doesn't begin anew. What the board doesn't have any more goes from the screen.

A picture from before the break doesn't count, because news after it may be lost. Words that stood on the map before a window was there come with `known`, so that the screen needn't announce them.

Somebody whose line breaks keeps their role for 15 seconds of battle. Only then does the engine hear that the seat is empty.

## Requests

| Request | Who may | Answer |
| --- | --- | --- |
| `story.here` `{music}` | everybody in the battle. `music`, only from the leader: how long the briefing's music has run | `n`, `now`, `said` |
| `story.choose` `{ask, choice}` | whose role may answer the question that is open | `ok`, or why not |
| `story.call` `{call}` | to whom it is offered, once it is ready | the same |
| `story.skip` `{talk, line}` | whoever plays alone | the same |
| `story.pace` `{times}` | the leader, 1 to 5 | the same |

Who asks comes from the connection, never from the message. If an answer to a question gets lost, the question is shown again, and the engine counts only the first answer. Everything that arrives in a window goes through the sieve of `story.gd`, because the other computer may have a changed copy.

## Saving

`story_battle.gd` keeps what was said, so a save doesn't need a window any more: `said` and `take_said`. After loading, `continued` makes it work out everything anew from the engine's picture.

## In a match

`STORY` in `online/way_switch.gd` chooses the road, for a whole match and for everybody in it. It only counts together with `ON`, and only tests set it. With it, `online/story_road.gd` puts the two files in their places as a part of `joining.gd`:

- The notes still say who is in the battle and what time it is there, and carry what concerns Gods Eye View (`eye`, `reins`, calls for the host). `by_way` in `story.gd` keeps everything else off them, so nothing arrives twice.
- Only one of the two tells the engine whose seat is taken. By the way, whoever leaves is gone at once, and whoever drops out after 15 seconds of battle.
- The host's own window hears the story directly, as before.
- A joined player who comes late or comes back can read on the pause page what was said before. By the notes they can't.
- Whoever is on no side sees what any side sees, as in `story.gd`.

## Before it is switched on

- It has to be seen between two real PCs. Until then matches stay with the notes.
- `own_soldier` isn't used yet: neither `battle.gd` fills it in nor do the screens take it.
- After a match goes on from a save, a joined player reads only what was said since then.

After a change run `dev/tests/windows.gd`. It plays every mission and compares what stands in each window, by both ways. With `-- real` it goes over `online/way_*.gd` instead of the made-up way.
