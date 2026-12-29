# The way between windows and the battle

**Not switched on (December 2026).** Nothing uses it yet, and it was only tried outside the game: over a made-up line, and over a real connection of the engine inside one computer. This page is for people who change this part.

One computer has the battle. What a player sees and presses is a **window**: beside the battle in the same process, at a friend's, or later beside a battle in a second process. A window asks, the battle checks and does it, and one answer comes back. Whoever uses the way can't tell which of these windows they are in.

| File | |
| --- | --- |
| `online/way_battle.gd` | The battle's end: doors, boards, news |
| `online/way_window.gd` | A window's end: `ask`, `want`, `board` |
| `online/way_line.gd` | One line between them: pieces, order, how much is on its way. Nobody else needs it |
| `online/way_switch.gd` | `ON`, off. The only switch for all that uses the way |
| `game/wire.gd` | The cable: the game's own connection of a match, with a `kind` of its own (`WAY`) |

They know neither the game nor Steam, except the cable.

## A window

```
way.ask("eye.act", {"action": {...}}, done) -> int     # number of the request. done(answer) comes exactly once, never within ask
way.want("eye", true)                                  # this board from now on. false: not any more
way.board("eye") -> {key: {field: value}}              # as last heard. Never change it
way.care("eye", ["alpha 2"])                           # these entries first when the line is slow, 64 at most
way.has_board("eye")   way.may_see("eye")              # whether it has come; whether the battle lets us
way.has_in("eye", n) -> bool                           # whether what request n did is on this board already
way.hint("eye.pointer", {...})                         # may get lost, only the newest counts, at most 900 bytes
way.state() -> {"open", "slow", "delay", "waiting"}
signals: board_changed(board, keys)  news(what, with)  hinted(what, with)  opened  closed(why)     # why "": it tries again by itself
```

## The battle

```
way.door("eye", func(who, what, with, ticket))         # all that begins with "eye.". Gives the answer, or null and later:
way.answer(ticket, answer)                             # within a minute
way.ear("eye", func(who, what, with))                  # hints
way.put_board("eye", {"from": func(who) -> Dictionary, "may": func(who) -> bool, "every": 0.25})
way.look_soon("eye")                                   # something has changed
way.tell(to, "eye.called", {...})   way.hint(to, ...)  # `to`: a number, {"seat": ...}, {"side": ...} or "everyone"
way.windows() -> {number: who}
way.person(who) -> id    way.number_of(id) -> who      # to and from the ids that `who_is` knows. 0 and -1: nobody
way.no("gone", "That unit isn't there any more.")      # an answer that says no
```

`who` is `{"who", "seat", "side", "name", "leader", "own"}`. The battle makes it anew for each request, from the connection and never from the message. The number `who` stays the same when somebody comes back, also with the game started anew, and 0 is the window in the battle's own process. `leader` is the one who decides for the match.

An answer is `{"ok": true, ...}` or `{"ok": false, "code", "why"}`. `why` is for the player, `code` for programs: `wrong`, `not_yours`, `gone`, `no`, `busy` (nothing was done), `no_door`, `lost` (the line broke), `over`.

## What holds

- **Requests of one window are done in the order in which they were asked,** between two steps of the battle and also in a pause. If more comes than a frame can do, people take turns.
- **Never twice.** After a break the window asks again under the old numbers, and the battle repeats its answer. One that is older than 5 seconds by then isn't done any more, also if the line only stood still and never broke.
- **Always one answer,** also when the line breaks (after 30 seconds at the latest) or the battle ends.
- **Boards show the newest state, not each one in between.** Only what changed is sent. On a slow line there are fewer, and none is made before the last one is out, so nothing old waits anywhere.
- **A large board comes in parts,** first what the window cares for, then the rest in turn. `has_board` and `has_in` say yes only once all of it is there.
- **Busy is asked once more.** If a door answers `busy`, it has done nothing. The window tries again after a second, and what was asked meanwhile waits behind it. Whoever asked hears `busy` only if that fails too, or if a newer request has gone through already. So no screen needs to do this itself.
- **Answers and news don't stand behind boards.** So an answer can be there before the board shows it: ask `has_in`.
- **One limit for each player,** 32 KB a second for all of ours together, and 96 for all friends together (24 each with four). Answers and news go first, then what mods send (`carrier.gd` tells `spent`), and boards get the rest, but at least 4 KB. If the line itself is slow, boards give way by themselves.
- **Boards make way for the match.** In large battles it leaves out pictures while too much waits for a player. As soon as always something waits for them, their boards go down to 4 KB a second, and come back slowly afterwards (`waits` in `way_line.gd`). A board that somebody has only just asked for still comes at once, up to 48 KB, because a screen waits for it. That is known from the game's own count (`waits` in `wire.gd`), which is only read. It doesn't notice a home line that is slower than the game takes it for, and nothing is known in versions without that count. Answers, news and what mods send don't make way.
- **After a break the boards stand as they were** until all of the new ones is here. Then `board_changed` comes once and names everything that is different, also what is gone.
- **Leaving isn't dropping out.** `left(who)` comes before `went(who)` if a window went by its own will (`end`). `went` alone means that the line broke, or the game.
- **News reach whoever is there.** Whoever comes later, or was away, gets the boards. So what stays belongs on a board.
- **Everything comes as out of a file:** whole numbers as 5.0, also for the window beside the battle. Only plain data gets through (`is_plain`).

## The player's own window beside a second program

The battle in a second program has to know which window is the player's own, because that one may decide everything.

1. Before each start the window makes a secret (`seal` in `way_window.gd`). It stays in the window's memory. What is handed to the second program is only its seal, a SHA-256. Whoever reads that can do nothing with it.
2. The window shows the secret with its first word (`begin(null, true)`). The battle compares it with the seal (`beside` in `way_battle.gd`) and asks `beside.who` who that is. Everybody else goes through `who_is`: friends as always, and nobody if it gives `{}`.
3. The first window that knows the secret is the one for this battle. Another one is refused, also after the first has gone. The same window gets in again after a break.

So nobody else becomes the player's own window.

**Friends** reach a second program through the host's window, and what is connected there says itself which friend it is. So the battle asks for more there: `who_is` gives a `seal` with each friend, also an empty one.

1. The battle answers the first knock with "show yourself" (`SHOW`). In one program that never comes, because the game has asked Steam who somebody is.
2. The friend's window makes a secret and gives its seal to `show_seal`, which puts it as a mark beside this player in the lobby (`online.gd`). Only the player can set their own mark, and everybody may read it.
3. The host's window reads the mark and hands it over with the list of people. The friend knocks with the secret, once a second, until both fit. Meanwhile requests end as they do without a line.

None of this keeps anybody out of the game's own part of a second program, where another program on the same PC can still say that it is a player. It can't keep out a program or mod that reads the memory of the game or changes its files: that one has the player's rights already.

## What it doesn't do

- **It doesn't ask whether somebody may do something.** Each door does, for each request, at the moment when it is done.
- **It doesn't count how much work somebody makes.** A door does that and answers `busy`. The way only limits bytes, and how many requests wait.
- **It doesn't look into messages.** Whatever a door, a board or news brings comes from another computer, for a window, too. Look at type and range first (of an answer only `ok`, `code` and `why` are sure to be what they should), and show text only through `parcel.shown`.
- Whatever reaches a window can be read there. So `may` and `from` of a board decide what somebody knows.

All limits belong to the player, not to a window or a line, so nobody gets past them by beginning anew. A player gets one new line a second at most.

Whoever sends what our windows never send isn't heard any more in this battle. How much one may send stands at the top of each file. The numbers are guesses, made without a real line.

After a change run `dev/tests/way.gd`. It has a line that is slow, loses, breaks and comes back, a random evening, and hostile windows.
