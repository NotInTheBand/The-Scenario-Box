# Playing together

Lobbies of our own for scenarios, apart from the game's normal ones. This page is for people who change this part. How a scenario gets to those who join is in [sending.md](sending.md).

**Not for use yet. Not tried with the real Steam or in the real game (December 2026).** Don't play with a second person before it was tried. Everything below was tried with a made-up Steam and a made-up game.

## Rules

- The game decides who gets in. Its passwords, removed and blocked players, versions and seats stay its own work. Our window leads to the game's page for passwords and never asks for one itself. "Remove" beside a player calls the game's own function, after a second press. It works only before the match: the game has no way to take one player out of a running battle. Who was removed can't come back to this lobby.
- A normal lobby afterwards is exactly as without this mod. Whatever `game/lobby.gd` switches for one of ours, `_give_back` switches back on every way out.
- We advise and never refuse. The host can start at any time, with anybody.
- Everything runs on the host. The others get what to show and send back answers.
- Somebody without the Box is never contacted, apart from one line in the lobby's own chat.
- **Our own connection is never open during a match.** Steam tells the whole game about every connection, and whether one of ours could throw somebody out of a match isn't known. So the host closes it before the match starts, and everybody else as soon as the lobby says that it starts. It opens again 3 seconds after a match, and the host calls only those whose `sbx_line` says `1`.

## Parts

| File | |
| --- | --- |
| `game/lobby.gd` | The only one that touches the game's lobby: finding, opening, joining, seats, the way into the match |
| `game/joined.gd` | A match on somebody else's computer: in, out, the copy of the saved war |
| `online/room.gd` | What happens in a lobby: marks, sending, seats, ready, what the window shows. Knows neither the game nor Steam |
| `online/story.gd` | The story for everybody in the battle, and their answers |
| `online/notes.gd` | Carries both during a match, as notes in the lobby |
| `online/same.gd` | Which mods run, as fingerprints |
| `online/online.gd` | Puts them together. `main.gd` talks only to this one |
| `screens/together.gd` | The window |

## Marks

Short texts that Steam keeps with the lobby and with everybody in it. Strangers write them, so they are cut and cleaned before they are shown.

| On the lobby | |
| --- | --- |
| `sbx` | Version of these rules, now `1` |
| `sbx_id`, `sbx_scenario`, `sbx_title`, `sbx_print` | Pack, scenario, title, and the first 16 letters of the parcel's fingerprint. All scenarios of a pack have the same fingerprint |
| `sbx_seats`, `sbx_kind` | Number of seats, and `versus` or `together` |
| `sbx_about`, `sbx_minutes` | First 300 letters about the scenario, and how long it takes, for the list |
| `sbx_needs` | The mods the scenario needs, such as `winter:57,roads`, with the number of the page on Nexus Mods if it is known. At most 10 mods and 700 letters |
| `sbx_run` | A new word for each match, so that notes of an older one don't count |
| `sbx_open` | `invited`: our list leaves it out. That hides it, but it is no lock. A password is one |

| On a player | |
| --- | --- |
| `sbx` | `1:` and the version of their Box |
| `sbx_state` | `asked`, `getting`, `ready`, `no`, `refused`, `missing` |
| `sbx_have` | Which scenario `ready` is about: fingerprint, `.` and name, as on the lobby. `ready` for another one doesn't count |
| `sbx_ready` | `1` when they want to begin. The game's own mark is always given, because the game starts only when everybody has it |
| `sbx_line` | `1` while their own connection waits for the host |
| `sbx_clock` | On the host: word of the match, battle time, and how fast it runs |
| `sbx_note`, `sbx_note` and a number | Notes during a match: a guest's for the host, and the host's for the guest with this number |
| `sbx_mods`, `sbx_share` | One short code for all mods, and `1` once they agree to compare |

## Messages between computers

As JSON, only between the host and one other player. `mods` goes over the connection of `send/steam_line.gd`, beside the messages in sending.md. `story` and `answer` go through the notes.

| `m` | From | |
| --- | --- | --- |
| `mods` | both | `list`: id, name, version and code of each mod. Only once both agreed |
| `story` | host | `show`: a message for the screens from [messages.md](messages.md) |
| `answer` | player | `do`: `"here"`, or `"choice"` with `ask` and `choice`. The host fills in the seat |

`story.gd` lets only known messages with values of the right kind through. What `to` in a message doesn't allow somebody to see isn't sent to them. What the host's own files say, such as campaign progress, never goes along.

### Notes

A note holds every message that the other side hasn't confirmed yet, so nothing is lost when Steam skips a version. First line: the guest's name for this visit (`<sbx_run>.<random>`), the number of the last part that came from the other side, and the number of the first part below. Then one part a line: `.` and the last or only part of a message, or `+` and one that goes on. At most 7,000 letters, which the host's notes for several guests share, because Steam takes 8,192 bytes and it isn't clear whether that is for one mark or for all of a player's. One version every half second. What doesn't fit waits.

The host writes its battle time only when the others' clocks would be more than half a second wrong, or after 10 seconds.

Everybody in the lobby could read these notes with a tool of their own. The Box shows nobody what isn't for them, but between opponents it is no secret. Never put anything private in a note.

How often Steam takes a new version of a note, and what the game does when one comes, hasn't been tried.

Names above people work for everyone: a `sign` carries the number the game gave the man, which is the same on every computer, and `joined.gd` finds him by it. Names can't be used for that, because each player may have another language.

## From the start to the end of a match

1. The host presses Start. The Box makes the list of files again. If something has changed, the others get it first.
2. The host's map loads. Then the game opens the match and waits, two minutes at most, for those who have the scenario. Nothing is placed on the map before that, because the game compares the maps.
3. Each of the others gets their own copy of the drawn land ready, copies their saved war and goes in by the game's own way. Who has the scenario from another day can come in later. Who doesn't have it gets it after the match.
4. Trenches, buildings and groups are placed. Then the battle begins.
5. Whoever is in says `here` and gets the whole picture, then all that follows. A seat whose player isn't there after 30 seconds, or leaves, counts as empty, and `if_empty` in the scenario says who leads its groups.
6. A guest who leaves the battle, or loses it, is back in the lobby and can go in again with "Join the battle". They get the whole picture anew, but not what was said meanwhile. Until then their seat counts as empty.
7. "Play again" leads back to the lobby, for the host to start once more.

If the host leaves, the lobby closes for all: nobody else's computer has the story. If only the lobby is gone and the host's battle goes on, everybody else's seat counts as empty.

## Between window and `online.gd`

The window says `find`, `open` (`pack`, `scenario`, `kind`), `join` (`lobby`), `leave_lobby`, `invite`, `choose`, `sit` (`seat`), `ready_mark` (`on`), `say`, `start_together`, `go_in`, `remove` (`number`, from the view), `get` (`media`), `get_not`, `get_media`, `compare_mods`, and to `main.gd` `together_closed`, `game_page`, `copy_mods` (`name`, `list`) and `tips` (`on`). It is told `lobbies` (`list`), `room` (`view`, all it shows), `out` and `note` (`text`).

## What isn't there yet

- More than three players a side. The game has no seats for them in this kind of match.
- Whether those who join see added buildings is unknown.
- On a joined computer nothing stops a player from giving orders to somebody else's groups, if the game allows it.
- Campaigns together, and saving in the middle.
