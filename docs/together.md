# Playing together

Lobbies of our own for scenarios, apart from the game's normal ones. This page is for people who change this part. How a scenario gets to those who join is in [sending.md](sending.md).

**Not for use yet. Not tried with the real Steam or in the real game (December 2026).** Don't play with a second person before the connection was tried: whether our line through Steam and the match can run beside each other isn't known. Everything below was tried with a made-up Steam and a made-up game.

## Rules

- The game decides who gets in. Its passwords, removed and blocked players, versions and seats stay its own work. Our window leads to the game's page for them and never asks for a password itself.
- A normal lobby afterwards is exactly as without this mod. Whatever `game/lobby.gd` switches for one of ours, `_give_back` switches back on every way out.
- We advise and never refuse. The host can start at any time, with anybody.
- Everything runs on the host. The others get what to show and send back answers.
- Somebody without the Box is never contacted, apart from one line in the lobby's own chat.

## Parts

| File | |
| --- | --- |
| `game/lobby.gd` | The only one that touches the game's lobby: finding, opening, joining, seats, the way into the match |
| `game/joined.gd` | A match on somebody else's computer: in, out, the copy of the saved war |
| `online/room.gd` | What happens in a lobby: marks, sending, seats, ready, what the window shows. Knows neither the game nor Steam |
| `online/story.gd` | The story for everybody in the battle, and their answers |
| `online/same.gd` | Which mods run, as fingerprints |
| `online/online.gd` | Puts them together. `main.gd` talks only to this one |
| `screens/together.gd` | The window |

## Marks

Short texts that Steam keeps with the lobby and with everybody in it. Strangers write them, so they are cut and cleaned before they are shown.

| On the lobby | |
| --- | --- |
| `sbx` | Version of these rules, now `1` |
| `sbx_id`, `sbx_title`, `sbx_print` | Pack, title, and the first 16 letters of the parcel's fingerprint |
| `sbx_seats`, `sbx_kind` | Number of seats, and `versus` or `together` |
| `sbx_open` | `invited`: our list leaves it out. That hides it, but it is no lock. A password is one |

| On a player | |
| --- | --- |
| `sbx` | `1:` and the version of their Box |
| `sbx_state` | `asked`, `getting`, `ready`, `no`, `refused`, `missing` |
| `sbx_ready` | `1` when they want to begin. The game's own mark is always given, because the game starts only when everybody has it |
| `sbx_mods`, `sbx_share` | One short code for all mods, and `1` once they agree to compare |

## Messages between computers

As JSON over the connections of `send/steam_line.gd`, beside those in sending.md. Only between the host and one other player.

| `m` | From | |
| --- | --- | --- |
| `mods` | both | `list`: id, name, version and code of each mod. Only once both agreed |
| `story` | host | `show`: a message for the screens from [messages.md](messages.md), or `time`: the battle time, twice a second |
| `answer` | player | `do`: `"here"`, or `"choice"` with `ask` and `choice`. The host fills in the seat |

`story.gd` lets only known messages with values of the right kind through. What `to` in a message doesn't allow somebody to see isn't sent to them. What the host's own files say, such as campaign progress, never goes along.

Names above people work for everyone: a `sign` carries the number the game gave the man, which is the same on every computer, and `joined.gd` finds him by it. Names can't be used for that, because each player may have another language.

## From the start to the end of a match

1. The host presses Start. The Box makes the list of files again. If something has changed, the others get it first.
2. The host's map loads. Then the game opens the match and waits, two minutes at most, for those who have the scenario. Nothing is placed on the map before that, because the game compares the maps.
3. Each of the others gets their own copy of the drawn land ready, copies their saved war and goes in by the game's own way. Who doesn't have the scenario yet comes in later.
4. Trenches, buildings and groups are placed. Then the battle begins.
5. Whoever is in says `here` and gets the whole picture, then all that follows. A seat whose player isn't there after 30 seconds, or leaves, counts as empty, and `if_empty` in the scenario says who leads its groups.
6. "Play again" leads back to the lobby, for the host to start once more.

If the host leaves, the lobby closes for all: nobody else's computer has the story.

## Between window and `online.gd`

The window says `find`, `open` (`pack`, `scenario`, `kind`), `join` (`lobby`), `leave_lobby`, `invite`, `choose`, `sit` (`seat`), `ready_mark` (`on`), `say`, `start_together`, `get` (`media`), `get_not`, `get_media`, `compare_mods`, and to `main.gd` `together_closed` and `game_page`. It is told `lobbies` (`list`), `room` (`view`, all it shows), `out` and `note` (`text`).

## What isn't there yet

- More than three players a side. The game has no seats for them in this kind of match.
- Whether those who join see added buildings is unknown.
- On a joined computer nothing stops a player from giving orders to somebody else's groups, if the game allows it.
- Campaigns together, and saving in the middle.
