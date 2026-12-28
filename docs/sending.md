# Sending a scenario to a joining player

A player who joins without the host's scenario gets it from the host's computer, after saying yes. **Not in use yet:** the parts are in `scenario_box/send/` and tested with a made-up line (`dev/tests/send.gd`). They wait for the Box's own lobbies, and have never run with the real Steam.

## The rules

- Only people in our own lobby who have the Box, and whom the game itself lets in, are ever contacted. The game's password, removal and block come first.
- Nothing is sent before the player says yes, and nothing but `.json`, `.ogg`, `.mp3`, `.wav`, `.qoa` and `.png`. Never a script, `mod.json` or another mod.
- The host may start at any time. Who isn't ready yet gets the scenario after the match, and what had begun goes on then: nothing is sent during a match ([together.md](together.md) says why). The Box advises, it refuses nobody.
- Only through Steam's relays, so that players don't see each other's internet address through us.
- The receiver trusts nothing: names, sizes, fingerprints (SHA-256) and the Box's own checker, before a file is used.
- A pack that the player already has counts only if the checker finds nothing in it that would stop the scenario.
- Reading messages takes at most about 4 ms in a frame, plus the message it is at. The rest waits.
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

One sound may have 12 MB, which is a song of five minutes with 320 kbit/s, and all sounds and pictures together 64 MB. The player's computer asks for the scenario first and then for the smallest files, so that voices never wait for a song. The match can begin once the scenario is there. While something is still on its way, the host reads for whom, because nothing is sent during a match.

So a sound or picture that is too large doesn't keep the scenario at home. `left_out` in `parcel.gd` says which ones stay behind: each that is over its own limit, then the largest until the rest fits. They aren't on the list, the host is told in the lobby, and the maker by the checker.

## Messages

First byte 1: JSON in plain letters, others written as `\u....`, at most 128 KB. First byte 2: a piece of a file.

| From | Message | When |
| --- | --- | --- |
| Host | `{"m": "offer", "print", "parcel": {"parcel": 1, "id", "scenario", "title", "version", "needs", "files": [[path, size, sha256]], "print"}}` | On entering, after each change, and again every 20 seconds until the player's computer answers |
| Player | `{"m": "want", "print", "ask": 1 to 255, "files": [numbers in the list]}` | After yes. A new one replaces the old one |
| Host | piece: 2, `ask` (1 byte), file (2), offset (4), at most 16 KB. Lowest byte first | |
| Player | `{"m": "got", "print", "ask", "bytes"}` | Every 32 KB and after each file |
| Player | `{"m": "state", "print", "state"}` | `asked`, `ready`, `no`, `refused` |

## Marks in the lobby

All are text, and everything read from them is checked.

| Where | Key | Value |
| --- | --- | --- |
| Lobby, by the host | `sbx` | `1`, the version of these rules |
| | `sbx_id`, `sbx_scenario`, `sbx_title`, `sbx_print` | id, name of the scenario, title (80 letters), first 16 letters of the fingerprint |
| Each member | `sbx` | `1:0.3.0`: these rules and the Box's version. Only people with this mark are contacted |
| | `sbx_state` | `asked`, `getting`, `checking`, `ready`, `no`, `refused`, for the others to see. The host goes by the message |

## Who does what

`online/room.gd` does all of it: marks, who may talk, offers, seats and the way into the match. [together.md](together.md) says how. What to keep when changing it:

- `taker.check` reads files and runs the checker on a core of its own (`format/check_job.gd`), and answers some frames later. Meanwhile the state is `checking`: nothing of the scenario is used, pieces that come wait in `_early`, and the player can say "Not now". That also takes back an earlier yes to the pack, so the next offer is asked about again. Whatever makes the answer useless calls `_forget_check`.
- A yes belongs to the offer that was on the screen (`to`, its print). If the host changes it in that moment, the player is asked again.
- A check still costs time. So the taker looks at an offer only every 3 seconds, and only at the newest.
- `store.clean_up` gets the key of the scenario in use, and never runs during a match.
