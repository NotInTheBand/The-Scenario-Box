# Sending a scenario to a joining player

A player who joins without the host's scenario gets it from the host's computer, after saying yes. **Not in use yet:** the parts are in `scenario_box/send/` and tested with a made-up line (`dev/tests/send.gd`). They wait for the Box's own lobbies, and have never run with the real Steam.

## The rules

- Only people in our own lobby who have the Box, and whom the game itself lets in, are ever contacted. The game's password, removal and block come first.
- Nothing is sent before the player says yes, and nothing but `.json`, `.ogg` and `.png`. Never a script, `mod.json` or another mod.
- The host may start at any time. Who isn't ready yet joins once they are. The Box advises, it refuses nobody.
- Only through Steam's relays, so that players don't see each other's internet address through us.
- The receiver trusts nothing: names, sizes, fingerprints (SHA-256) and the Box's own checker, before a file is used.
- What came lies in `user://scenario_box/received`, never in a `mods` folder, for 30 days after it was last played, 500 MB together. **Keep** stops that. The Scenarios page lists it under "From other players", with Keep and Delete, and cleans up when it opens (`main.gd`).

## The scripts

| Script | Does |
| --- | --- |
| `parcel.gd` | `list_of(reader, scenario)` makes the list. `why_not(list)` judges one from another computer. `why_not_send(reader, list)` for the host |
| `letters.gd` | Messages as bytes |
| `giver.gd` | The host's side, at a set pace |
| `taker.gd` | The joining side: asks, saves, checks |
| `store.gd` | What came: `list()` for the page, `keep`, `delete`, `delete_all`, `played`, `clean_up` |
| `steam_line.gd` | Carries the bytes through Steam |

## Versions

Compared by fingerprint, never by number: SHA-256 over the pack's id, the mods it needs, and name, size and SHA-256 of every `.json`. Voices and pictures aren't in it, because a match works without them.

## Messages

First byte 1: JSON in plain letters, others written as `\u....`, at most 128 KB. First byte 2: a piece of a file.

| From | Message | When |
| --- | --- | --- |
| Host | `{"m": "offer", "print", "parcel": {"parcel": 1, "id", "scenario", "title", "version", "needs", "files": [[path, size, sha256]], "print"}}` | On entering, and after each change |
| Player | `{"m": "want", "print", "ask": 1 to 255, "files": [numbers in the list]}` | After yes. A new one replaces the old one |
| Host | piece: 2, `ask` (1 byte), file (2), offset (4), at most 16 KB. Lowest byte first | |
| Player | `{"m": "got", "print", "ask", "bytes"}` | Every 32 KB and after each file |
| Player | `{"m": "state", "print", "state"}` | `asked`, `ready`, `no`, `refused` |

## Marks in the lobby

All are text, and everything read from them is checked.

| Where | Key | Value |
| --- | --- | --- |
| Lobby, by the host | `sbx` | `1`, the version of these rules |
| | `sbx_id`, `sbx_title`, `sbx_print` | id, title (80 letters), first 16 letters of the fingerprint |
| Each member | `sbx` | `1:0.3.0`: these rules and the Box's version. Only people with this mark are contacted |
| | `sbx_state` | `asked`, `getting`, `ready`, `no`, `refused`, for the others to see. The host goes by the message |

## What the lobby has to do

It doesn't exist yet. The scripts expect this from it:

1. **Marks.** Set and read those above.
2. **Who may talk.** `steam_line.may_talk(id)` answers whether this person is in our lobby, has the mark and is let in by the game. It is asked again for every message, so it has to be quick and always current.
3. **Host.** `list_of`, then `why_not_send`. If that gives a text, show it to the host and offer nothing. Otherwise `giver.setup(list)`. For each member with the mark: `giver.offer(id)` and `line.call_player(id)`, and both `leave(id)` when they go. After every change of the scenario, `setup` again. Before the battle starts, make the list again.
4. **Player.** `taker.host` is the lobby's owner as Steam says it. `line.open(steam, true)`. If the owner changes: `taker.leave()`, then set the new one. `have` is `{fingerprint: folder}` of the player's own packs with the offered id.
5. **`check`.** The Box's checker for one scenario, with `reader.absent`. In the menu only, never during a battle.
6. **Each frame.** `line.tick`, then `giver.tick` or `taker.tick`. `giver.in_battle` while a battle runs: 32 KB/s for everybody together, and no voices.
7. **Holding back.** The player's side joins the match only once `taker.state` is `ready`.
8. **Without Steam's functions.** If `steam_line.missing(steam)` isn't empty, nothing is sent. The player reads name and version instead.
9. **Text from others** goes through `parcel.shown` into plain labels.
10. **At the end.** `line.close()`, `taker.leave()`. `store.clean_up([key of the scenario in use])` only when the page opens.
